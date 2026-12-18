extends Node3D
## 3D-сцена боя. Логика боя (main.gd) считается на плоской карте 3600×2000,
## а здесь всё это показывается в 3D: 1 пиксель карты = 0.1 метра (S).
## Земля — одна плоскость с картинкой (снег, озёра, окопы, воронки),
## бойцы, танки, пули, взрывы, ёлки и прочее — через MultiMesh (много копий
## одной фигуры за одну команду рисования), чтобы на телефоне не было лагов.

const S := 0.1  # пиксели карты → метры
const TEX_SCALE := 4.0  # 1 пиксель картинки земли = 4 пикселя карты
const PITCH := deg_to_rad(52.0)  # наклон камеры
const US := 1.45  # бойцы рисуются крупнее, чтобы их было хорошо видно с телефона
const TS := 1.2  # и танки тоже
const DRONE_H := 14.0  # высота полёта дронов, м
const Models := preload("res://scripts/models3d.gd")

var main
var cam3: Camera3D
var env: Environment
var sun: DirectionalLight3D
var ground_img: Image
var ground_tex: ImageTexture
var ground_mat: StandardMaterial3D
var ground_dirty := false
var ground_t := 0.0
var craters_drawn := 0

var mm: Dictionary = {}  # имя → MultiMesh
var labels: Array = []
var deco_nodes: Array = []  # украшения на наших танках (по раскраске)
var snowmen_root: Node3D
var launchers_root: Node3D
var santa_node: Node3D
var drone_nodes: Array = []
var laser_mesh: MeshInstance3D
var ring: MeshInstance3D
var path_mesh: ImmediateMesh
var path_inst: MeshInstance3D
var path_mat: StandardMaterial3D
var weather: CPUParticles3D
var smoke_pool: Array = []
var overlay: Control
var overlay_layer: CanvasLayer
var garland_t := 0.0
var sh_n := 0  # сколько теней уже поставлено в этом кадре
var sky_mat: ProceduralSkyMaterial
var vc_mat: StandardMaterial3D  # материал «цвет из вершин» для составных моделей
var mm_nodes: Dictionary = {}
var blob_shadows := false  # простые тени-кружки вместо настоящих (низкая графика)
var weather_amount := 350
var soldier_mm: Dictionary = {}  # «команда_оружие» → MultiMesh верхней части бойца
var soldier_slot: Array = []  # для каждого бойца: [ключ, номер копии, команда, номер ноги]
var walk_prev: Array = []
var walk_phase: Array = []
var boom_pool: Array = []  # клубы дыма от взрывов
var boom_i := 0


func _ready() -> void:
	cam3 = Camera3D.new()
	cam3.fov = 50.0
	cam3.far = 1500.0
	cam3.near = 0.3
	add_child(cam3)
	cam3.make_current()
	# Небо с градиентом, мягкий свет от неба, дымка вдали, кинематографичная цветокоррекция.
	env = Environment.new()
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.ambient_light_sky_contribution = 0.5
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_density = 0.0025
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.97, 0.9)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 220.0
	sun.shadow_blur = 1.5
	add_child(sun)
	_make_ground()
	_make_multimeshes()
	_make_static_nodes()
	_make_border()
	# Полоски здоровья и имена героев рисуются поверх 3D обычной 2D-графикой.
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	overlay_layer = layer
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	layer.add_child(overlay)
	apply_quality()


# ================================================================ материалы и меши

func _mat(col: Color, unshaded: bool = false, vertex: bool = false, alpha: bool = false, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	m.metallic_specular = 0.25
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if vertex:
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true  # цвета заданы «как на экране», а не в линейном виде
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	return m


func _box(size: Vector3, mat: Material) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	return b


func _sphere(r: float, mat: Material, seg: int = 10) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = maxi(4, seg / 2)
	s.material = mat
	return s


func _cyl(top: float, bottom: float, h: float, mat: Material, seg: int = 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	c.material = mat
	return c


func _new_mm(name: String, mesh: Mesh, count: int) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.mesh = mesh
	m.instance_count = count
	m.visible_instance_count = 0
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = m
	add_child(inst)
	mm[name] = m
	mm_nodes[name] = inst
	return m


func _make_multimeshes() -> void:
	vc_mat = _mat(Color.WHITE, false, true)
	var vc := vc_mat
	var vc_unshaded := _mat(Color.WHITE, true, true)
	var vc_glow := _mat(Color.WHITE, true, true, true)
	# Танки: составные модели (корпус, ходовая, башня, ствол) — общие для всех танков.
	_new_mm("hull", Models.tank_hull(), 30)
	_new_mm("gear", Models.tank_running_gear(), 30)
	_new_mm("turret", Models.tank_turret(), 30)
	_new_mm("barrel", Models.tank_barrel(), 30)
	for n in ["hull", "gear", "turret", "barrel"]:
		(mm_nodes[n] as MultiMeshInstance3D).material_override = vc
	_new_mm("stripe", _box(Vector3(0.4, 0.2, 2.0), vc_unshaded), 30)
	# Снаряды и эффекты.
	_new_mm("bullet", _box(Vector3(1.0, 0.1, 0.1), _mat(Color(1.0, 0.9, 0.4), true)), 400)
	_new_mm("shell", _sphere(0.3, _mat(Color(0.15, 0.15, 0.15)), 6), 80)
	_new_mm("rocket", _box(Vector3(1.4, 0.3, 0.3), _mat(Color(1.0, 0.55, 0.15), true)), 80)
	_new_mm("boom", _sphere(1.0, vc_glow, 10), 120)
	_new_mm("fw", _sphere(0.6, vc_glow, 6), 400)
	_new_mm("bomb", _cyl(0.35, 0.35, 1.1, _mat(Color(0.15, 0.17, 0.13)), 8), 20)
	for n in ["bullet", "boom", "fw"]:
		(mm_nodes[n] as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Подарки.
	_new_mm("gift", _box(Vector3(2.2, 2.0, 2.2), vc), 40)
	_new_mm("ribbon", _box(Vector3(2.3, 2.05, 0.5), _mat(Color(1.0, 0.85, 0.2))), 80)
	_new_mm("chute", _cyl(0.0, 3.0, 1.6, _mat(Color(0.95, 0.95, 1.0)), 10), 40)
	_new_mm("glow", _sphere(1.0, vc_glow, 8), 40)
	# Новогоднее оформление.
	_new_mm("tier", _cyl(0.0, 1.0, 1.0, vc, 8), 200)
	_new_mm("trunk", _cyl(0.4, 0.5, 1.0, _mat(Color(0.4, 0.25, 0.12)), 6), 60)
	_new_mm("star", _sphere(0.6, _mat(Color(1.0, 0.85, 0.2), true), 6), 60)
	_new_mm("orn", _sphere(0.35, vc_unshaded, 6), 600)
	_new_mm("snow3", _sphere(1.0, _mat(Color(0.97, 0.98, 1.0)), 10), 60)
	_new_mm("nose", _cyl(0.0, 0.25, 1.2, _mat(Color(1.0, 0.5, 0.1)), 6), 20)
	_new_mm("hat", _cyl(0.7, 0.7, 1.0, _mat(Color(0.08, 0.08, 0.1)), 8), 20)
	_new_mm("sandbag", _box(Vector3(1.5, 0.9, 1.0), _mat(Color(0.75, 0.70, 0.58))), 500)
	_new_mm("garland", _sphere(0.4, vc_unshaded, 6), 300)
	# Лёд: гладкие блестящие диски поверх земли.
	var ice := _mat(Color.WHITE, false, true)
	ice.roughness = 0.12
	ice.metallic_specular = 1.0
	_new_mm("lake", _cyl(1.0, 1.0, 0.04, ice, 28), 160)
	(mm_nodes["lake"] as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Мягкие тени-кружки (только для низкой графики).
	_new_mm("shadow", _cyl(1.0, 1.0, 0.02, _mat(Color(0.1, 0.12, 0.2, 0.28), true, false, true), 12), 200)
	(mm_nodes["shadow"] as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_static_nodes() -> void:
	# Кольцо выбранного танка и линия маршрута.
	ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 4.6
	tor.outer_radius = 5.3
	tor.material = _mat(Color(1.0, 0.85, 0.2), true)
	ring.mesh = tor
	ring.visible = false
	add_child(ring)
	path_mesh = ImmediateMesh.new()
	path_inst = MeshInstance3D.new()
	path_inst.mesh = path_mesh
	add_child(path_inst)
	path_mat = _mat(Color(1.0, 0.85, 0.2), true)
	# Лазер дрона.
	laser_mesh = MeshInstance3D.new()
	laser_mesh.mesh = _cyl(0.15, 0.15, 1.0, _mat(Color(0.5, 0.9, 1.0), true), 6)
	laser_mesh.visible = false
	add_child(laser_mesh)
	snowmen_root = Node3D.new()
	add_child(snowmen_root)
	launchers_root = Node3D.new()
	add_child(launchers_root)
	_make_santa()
	# Снег / град: частицы над тем местом, куда смотрит камера.
	weather = CPUParticles3D.new()
	weather.local_coords = false
	weather.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	weather.emission_box_extents = Vector3(160.0, 2.0, 110.0)
	weather.mesh = _box(Vector3(0.35, 0.35, 0.35), _mat(Color.WHITE, true))
	weather.direction = Vector3(0, -1, 0)
	weather.spread = 10.0
	weather.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(weather)
	# Дым подбитых танков.
	for i in 24:
		var sm := CPUParticles3D.new()
		sm.emitting = false
		sm.amount = 14
		sm.lifetime = 2.2
		sm.local_coords = false
		sm.mesh = _sphere(1.0, _mat(Color(0.2, 0.2, 0.2, 0.55), true, false, true), 6)
		sm.direction = Vector3(0.2, 1, 0)
		sm.spread = 20.0
		sm.gravity = Vector3(0, 2.0, 0)
		sm.initial_velocity_min = 2.0
		sm.initial_velocity_max = 4.0
		sm.scale_amount_min = 0.8
		sm.scale_amount_max = 2.2
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sm)
		smoke_pool.append(sm)
	# Клубы дыма и снежной пыли от взрывов.
	var puff := _sphere(1.0, _mat(Color(0.42, 0.4, 0.38, 0.6), false, true, true), 7)
	for i in 10:
		var em := CPUParticles3D.new()
		em.emitting = false
		em.one_shot = true
		em.explosiveness = 0.9
		em.amount = 16
		em.lifetime = 2.4
		em.local_coords = false
		em.mesh = puff
		em.direction = Vector3(0, 1, 0)
		em.spread = 70.0
		em.gravity = Vector3(0.5, 1.0, 0)
		em.initial_velocity_min = 3.0
		em.initial_velocity_max = 8.0
		em.damping_min = 3.0
		em.damping_max = 5.0
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.4))
		curve.add_point(Vector2(0.3, 1.0))
		curve.add_point(Vector2(1, 1.3))
		em.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 0.9))
		grad.set_color(1, Color(1, 1, 1, 0.0))
		em.color_ramp = grad
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(em)
		boom_pool.append(em)


func _make_santa() -> void:
	# Сани Деда Мороза с упряжкой оленей.
	santa_node = Node3D.new()
	santa_node.visible = false
	add_child(santa_node)
	var red := _mat(Color(0.75, 0.08, 0.1))
	var gold := _mat(Color(1.0, 0.82, 0.25), true)
	var brown := _mat(Color(0.55, 0.36, 0.18))
	var parts := [
		[_box(Vector3(6.0, 1.6, 3.4), red), Vector3(0, 0, 0)],
		[_box(Vector3(6.6, 0.25, 0.3), gold), Vector3(0.2, -0.9, 1.5)],
		[_box(Vector3(6.6, 0.25, 0.3), gold), Vector3(0.2, -0.9, -1.5)],
		[_sphere(1.2, _mat(Color(0.85, 0.1, 0.12)), 10), Vector3(0.6, 1.4, 0)],
		[_sphere(0.7, _mat(Color(0.95, 0.8, 0.7)), 8), Vector3(0.6, 2.7, 0)],
		[_sphere(0.6, _mat(Color.WHITE), 8), Vector3(1.1, 2.4, 0)],
		[_sphere(1.3, _mat(Color(0.55, 0.35, 0.2)), 8), Vector3(-1.9, 1.2, 0)],
	]
	for pair in 2:
		for side in [-1.0, 1.0]:
			var x := 6.0 + pair * 4.0
			var z := float(side) * 1.2
			parts.append([_box(Vector3(2.4, 1.1, 0.9), brown), Vector3(x, 0.2, z)])
			parts.append([_sphere(0.5, brown, 6), Vector3(x + 1.5, 0.9, z)])
			parts.append([_box(Vector3(0.12, 1.0, 0.12), brown), Vector3(x + 1.3, 1.6, z)])
	parts.append([_sphere(0.25, _mat(Color(1.0, 0.1, 0.1), true), 6), Vector3(12.0, 0.9, -1.2)])
	parts.append([_sphere(0.25, _mat(Color(1.0, 0.1, 0.1), true), 6), Vector3(12.0, 0.9, 1.2)])
	for p in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		mi.position = p[1]
		santa_node.add_child(mi)
	var sparks := CPUParticles3D.new()
	sparks.amount = 40
	sparks.lifetime = 1.2
	sparks.local_coords = false
	sparks.mesh = _sphere(0.2, _mat(Color(1.0, 0.9, 0.5), true), 4)
	sparks.gravity = Vector3(0, -3.0, 0)
	sparks.initial_velocity_min = 0.5
	sparks.initial_velocity_max = 1.5
	sparks.position = Vector3(-3.5, 0, 0)
	santa_node.add_child(sparks)
	var lbl := Label3D.new()
	lbl.text = "Дед Мороз"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 64
	lbl.pixel_size = 0.03
	lbl.outline_size = 12
	lbl.position = Vector3(0, 4.5, 0)
	santa_node.add_child(lbl)


# ================================================================ земля

func _make_ground() -> void:
	var W: Vector2 = main.world_size
	var plane := PlaneMesh.new()
	plane.size = W * S
	ground_mat = StandardMaterial3D.new()
	ground_mat.roughness = 1.0
	ground_mat.albedo_color = Color(0.74, 0.77, 0.83)
	plane.material = ground_mat
	var gi := MeshInstance3D.new()
	gi.mesh = plane
	gi.position = Vector3(W.x * S / 2.0, 0.0, W.y * S / 2.0)
	add_child(gi)
	# Земля за краем карты.
	var outer := PlaneMesh.new()
	outer.size = Vector2(1400, 1200)
	outer.material = _mat(Color(0.75, 0.78, 0.82))
	var oi := MeshInstance3D.new()
	oi.mesh = outer
	oi.position = Vector3(W.x * S / 2.0, -0.05, W.y * S / 2.0)
	add_child(oi)
	ground_img = Image.create(int(W.x / TEX_SCALE), int(W.y / TEX_SCALE), false, Image.FORMAT_RGB8)
	ground_tex = ImageTexture.create_from_image(ground_img)
	ground_mat.albedo_texture = ground_tex


func _disc(img: Image, center: Vector2, r: float, col: Color) -> void:
	var c := center / TEX_SCALE
	var rr := r / TEX_SCALE
	var w := img.get_width()
	var h := img.get_height()
	for x in range(maxi(0, int(c.x - rr)), mini(w, int(c.x + rr) + 1)):
		for y in range(maxi(0, int(c.y - rr)), mini(h, int(c.y + rr) + 1)):
			if Vector2(x, y).distance_to(c) <= rr:
				img.set_pixel(x, y, col)


func rebuild_terrain() -> void:
	var th: Dictionary = main.theme
	var ground: Color = th["ground"]
	ground_img.fill(ground)
	for g in main.ground_spots:
		_disc(ground_img, g["p"], float(g["r"]) * 0.7, (g["c"] as Color))
	var swamp: Color = th["swamp"]
	var water: Color = th["water"]
	for b in main.swamp_blobs:
		_disc(ground_img, b["p"], float(b["r"]), swamp)
	for b in main.swamp_blobs:
		_disc(ground_img, b["p"], float(b["r"]) * 0.6, water)
	# Окопы — тёмные полосы.
	var trench: Color = th["trench"]
	var edge: Color = th["edge"]
	for team in 2:
		for x in main.trenches[team]:
			var r := Rect2i(Vector2i(int((float(x) - 26.0) / TEX_SCALE), int((main.trench_top - 26.0) / TEX_SCALE)),
				Vector2i(int(52.0 / TEX_SCALE), int((main.trench_bottom - main.trench_top + 52.0) / TEX_SCALE)))
			ground_img.fill_rect(r, edge)
			ground_img.fill_rect(r.grow(-2), trench)
	ground_tex.update(ground_img)
	craters_drawn = main.crater_count
	ground_mat.roughness = 0.35 if th["weather"] == "ice" else 1.0
	ground_mat.metallic_specular = 0.9 if th["weather"] == "ice" else 0.3
	_setup_weather(th)
	_build_decor()
	_build_launchers()
	_build_drones()


func _setup_weather(th: Dictionary) -> void:
	# Небо, свет и осадки под погоду миссии.
	var w: String = th["weather"]
	var top := Color(0.32, 0.52, 0.82)
	var hor := Color(0.78, 0.84, 0.92)
	var fog_c := Color(0.82, 0.86, 0.92)
	var fog_d := 0.0022
	match w:
		"snow":
			top = Color(0.42, 0.55, 0.75)
			hor = Color(0.82, 0.86, 0.92)
			env.ambient_light_energy = 0.45
			sun.light_energy = 1.0
			weather_amount = 350
			weather.lifetime = 6.0
			weather.gravity = Vector3(0.5, -4.0, 0)
			weather.initial_velocity_min = 2.0
			weather.initial_velocity_max = 4.0
		"blizzard":
			top = Color(0.62, 0.66, 0.74)
			hor = Color(0.88, 0.9, 0.94)
			fog_c = Color(0.88, 0.9, 0.95)
			fog_d = 0.009
			env.ambient_light_energy = 0.65
			sun.light_energy = 0.45
			weather_amount = 900
			weather.lifetime = 3.0
			weather.gravity = Vector3(22.0, -10.0, 4.0)
			weather.initial_velocity_min = 8.0
			weather.initial_velocity_max = 14.0
		"ice":
			top = Color(0.22, 0.45, 0.85)
			hor = Color(0.75, 0.85, 0.96)
			fog_c = Color(0.78, 0.86, 0.96)
			env.ambient_light_energy = 0.45
			sun.light_energy = 1.05
			weather_amount = 250
			weather.lifetime = 7.0
			weather.gravity = Vector3(0.3, -3.0, 0)
			weather.initial_velocity_min = 1.0
			weather.initial_velocity_max = 2.0
		"hail":
			top = Color(0.28, 0.31, 0.38)
			hor = Color(0.58, 0.62, 0.68)
			fog_c = Color(0.55, 0.58, 0.64)
			fog_d = 0.004
			env.ambient_light_energy = 0.45
			sun.light_energy = 0.5
			weather_amount = 600
			weather.lifetime = 1.6
			weather.gravity = Vector3(2.0, -40.0, 0)
			weather.initial_velocity_min = 20.0
			weather.initial_velocity_max = 30.0
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	sky_mat.ground_bottom_color = hor.darkened(0.2)
	sky_mat.sun_angle_max = 20.0
	env.fog_light_color = fog_c
	env.fog_density = fog_d
	env.fog_sky_affect = 0.0
	apply_quality()
	weather.emitting = true
	weather.restart()


func _build_decor() -> void:
	# Ёлки, снеговики, мешки с песком и гирлянды вдоль окопов.
	var dec: Dictionary = main.decor_positions()
	var tiers: MultiMesh = mm["tier"]
	var trunks: MultiMesh = mm["trunk"]
	var stars: MultiMesh = mm["star"]
	var orns: MultiMesh = mm["orn"]
	var ti := 0
	var oi := 0
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var orn_cols := [Color(1.0, 0.2, 0.2), Color(1.0, 0.85, 0.2), Color(0.3, 0.6, 1.0), Color(0.9, 0.4, 0.9)]
	var trees: Array = dec["trees"]
	for k in trees.size():
		var p: Vector2 = trees[k][0]
		var sc := float(trees[k][1]) * 1.4
		var base := Vector3(p.x * S, 0, p.y * S)
		trunks.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(sc, 1.2 * sc, sc)), base + Vector3(0, 0.6 * sc, 0)))
		for t in 3:
			var w := (2.6 - t * 0.6) * sc
			var hgt := 2.6 * sc
			tiers.set_instance_transform(ti, Transform3D(Basis.from_scale(Vector3(w, hgt, w)), base + Vector3(0, (1.6 + t * 1.6) * sc + hgt / 2.0, 0)))
			tiers.set_instance_color(ti, Color(0.08, 0.36 + t * 0.06, 0.16))
			ti += 1
		stars.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * sc), base + Vector3(0, 8.4 * sc, 0)))
		for j in 8:
			if oi >= orns.instance_count:
				break
			var a := r.randf_range(0, TAU)
			var hh := r.randf_range(2.0, 6.5) * sc
			var rad := (2.6 - (hh / sc - 1.6) * 0.38) * sc * 0.9
			orns.set_instance_transform(oi, Transform3D(Basis(), base + Vector3(cos(a) * rad, hh, sin(a) * rad)))
			orns.set_instance_color(oi, orn_cols[j % 4])
			oi += 1
	trunks.visible_instance_count = trees.size()
	stars.visible_instance_count = trees.size()
	tiers.visible_instance_count = ti
	orns.visible_instance_count = oi
	# Снеговики: три снежных кома, нос-морковка, цилиндр.
	var balls: MultiMesh = mm["snow3"]
	var noses: MultiMesh = mm["nose"]
	var hats: MultiMesh = mm["hat"]
	var men: Array = dec["men"]
	var bi := 0
	for k in men.size():
		var p: Vector2 = men[k][0]
		var sc := float(men[k][1]) * 1.3
		var base := Vector3(p.x * S, 0, p.y * S)
		var sizes := [1.6, 1.15, 0.8]
		var y := 0.0
		for j in 3:
			var rr := float(sizes[j]) * sc
			y += rr
			balls.set_instance_transform(bi, Transform3D(Basis.from_scale(Vector3.ONE * rr), base + Vector3(0, y, 0)))
			balls.set_instance_color(bi, Color.WHITE)
			bi += 1
			y += rr * 0.75
		var head_y := y - 0.8 * sc * 0.75
		noses.set_instance_transform(k, Transform3D(Basis(Vector3(0, 0, 1), -PI / 2.0), base + Vector3(0.9 * sc, head_y, 0)))
		hats.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(sc, sc, sc)), base + Vector3(0, head_y + 0.9 * sc, 0)))
	balls.visible_instance_count = bi
	noses.visible_instance_count = men.size()
	hats.visible_instance_count = men.size()
	# Мешки с песком перед окопами и гирлянды.
	var bags: MultiMesh = mm["sandbag"]
	var gar: MultiMesh = mm["garland"]
	var si := 0
	var gi := 0
	for team in 2:
		for x in main.trenches[team]:
			var front := float(x) + 34.0 * (1.0 if team == 0 else -1.0)
			var back := float(x) - 30.0 * (1.0 if team == 0 else -1.0)
			var yy: float = main.trench_top - 20.0
			while yy < main.trench_bottom + 20.0 and si < bags.instance_count:
				bags.set_instance_transform(si, Transform3D(Basis(), Vector3(front * S, 0.45, yy * S)))
				si += 1
				yy += 15.0
			yy = main.trench_top - 20.0
			while yy < main.trench_bottom + 20.0 and gi < gar.instance_count:
				gar.set_instance_transform(gi, Transform3D(Basis(), Vector3(back * S, 1.0 + sin(yy * 0.05) * 0.2, yy * S)))
				gi += 1
				yy += 36.0
	bags.visible_instance_count = si
	gar.visible_instance_count = gi


func _build_launchers() -> void:
	for c in launchers_root.get_children():
		c.queue_free()
	for team in 2:
		if team == 1 and float(main.cfg.get("grad", 0.0)) <= 0.0:
			continue
		var lp: Vector2 = main.launcher_pos[team]
		var root := Node3D.new()
		root.position = Vector3(lp.x * S, 0, lp.y * S)
		root.rotation.y = 0.0 if team == 0 else PI
		launchers_root.add_child(root)
		var green := _mat(Color(0.33, 0.38, 0.24))
		var dark := _mat(Color(0.18, 0.2, 0.14))
		for p in [[_box(Vector3(6.6, 1.4, 3.2), green), Vector3(-1.0, 1.2, 0)], [_box(Vector3(2.4, 2.2, 3.0), green), Vector3(3.4, 1.6, 0)],
				[_box(Vector3(5.0, 1.4, 2.6), dark), Vector3(-1.2, 2.6, 0)]]:
			var mi := MeshInstance3D.new()
			mi.mesh = p[0]
			mi.position = p[1]
			if p[1].y > 2.0:
				mi.rotation.z = 0.35
			root.add_child(mi)
		for wx in [-3.4, -1.8, 1.4, 3.4]:
			for wz in [-1.6, 1.6]:
				var w := MeshInstance3D.new()
				w.mesh = _cyl(0.6, 0.6, 0.4, _mat(Color(0.12, 0.12, 0.12)), 8)
				w.rotation.x = PI / 2.0
				w.position = Vector3(float(wx), 0.6, float(wz))
				root.add_child(w)


func _build_drones() -> void:
	for n in drone_nodes:
		var old_sh = (n as Node).get_meta("shadow", null)
		if old_sh != null:
			(old_sh as Node).queue_free()
		(n as Node).queue_free()
	drone_nodes.clear()
	var prop := Models.propeller()
	var blur := _mat(Color(0.75, 0.8, 0.88, 0.3), true, false, true)
	for d in main.drones:
		var info: Dictionary = main._drone_info(d["id"])
		var col: Color = info.get("color", Color.GRAY)
		var root := Node3D.new()
		add_child(root)
		var body := MeshInstance3D.new()
		body.mesh = Models.drone_body(col, String(d["id"]))
		body.material_override = vc_mat
		root.add_child(body)
		var rotors: Array = []
		for k in 4:
			var a := PI / 4.0 + k * PI / 2.0
			var rot := Node3D.new()
			rot.position = Vector3(cos(a) * 0.78, 0.24, sin(a) * 0.78)
			root.add_child(rot)
			var blades := MeshInstance3D.new()
			blades.mesh = prop
			blades.material_override = vc_mat
			rot.add_child(blades)
			var disc := MeshInstance3D.new()
			disc.mesh = _cyl(0.33, 0.33, 0.01, blur, 16)
			disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rot.add_child(disc)
			rotors.append(rot)
		root.set_meta("rotors", rotors)
		root.scale = Vector3.ONE * 2.4
		var sh := MeshInstance3D.new()
		sh.mesh = _cyl(1.0, 1.0, 0.02, _mat(Color(0.1, 0.12, 0.2, 0.3), true, false, true), 12)
		sh.scale = Vector3(3.0, 1.0, 3.0)
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sh)
		root.set_meta("shadow", sh)
		drone_nodes.append(root)


# ================================================================ камера и экран

func update_camera() -> void:
	var mode: String = main.view_mode
	if mode == "fp_tank" and not main.driven.is_empty():
		# Вид от первого лица: из командирской башенки танка, смотрим туда же, куда пушка.
		var t: Dictionary = main.driven
		var yaw := float(main.fp_yaw)
		var fwd := Vector3(cos(yaw), 0, sin(yaw))
		cam3.fov = 68.0
		cam3.position = _flat(t["pos"], 4.0 * TS) - fwd * 1.6
		cam3.rotation = Vector3(float(main.fp_pitch), -(yaw + PI / 2.0), 0)
	elif mode == "fp_drone" and main.manual_drone() != {}:
		# Вид с камеры дрона: сверху вперёд-вниз.
		var d: Dictionary = main.manual_drone()
		var yaw2 := float(main.fp_yaw)
		cam3.fov = 72.0
		cam3.position = _flat(d["pos"], DRONE_H) - Vector3(cos(yaw2), 0, sin(yaw2)) * 1.5
		cam3.rotation = Vector3(-0.62, -(yaw2 + PI / 2.0), 0)
	else:
		cam3.fov = 50.0
		var target2: Vector2 = main.cam.position
		var z := float(main.cam.zoom.x)
		var dist := 80.0 / z
		var target := Vector3(target2.x * S, 0.0, target2.y * S)
		cam3.position = target + Vector3(0.0, sin(PITCH) * dist, cos(PITCH) * dist)
		cam3.look_at(target, Vector3.UP)
	if mode != "top":
		main.fp_aim = screen_to_world(get_viewport().get_visible_rect().size / 2.0)


func screen_to_world(p: Vector2) -> Vector2:
	var o := cam3.project_ray_origin(p)
	var n := cam3.project_ray_normal(p)
	if n.y > -0.02:
		n.y = -0.02
	var hit := o + n * (-o.y / n.y)
	return Vector2(hit.x, hit.z) / S


func view_rect() -> Rect2:
	var vs := get_viewport().get_visible_rect().size
	var r := Rect2(screen_to_world(Vector2(0, vs.y)), Vector2.ZERO)
	for p in [Vector2(vs.x, vs.y), Vector2(0, vs.y * 0.25), Vector2(vs.x, vs.y * 0.25)]:
		r = r.expand(screen_to_world(p))
	var W: Vector2 = main.world_size
	return r.intersection(Rect2(Vector2(-400, -400), W + Vector2(800, 800)))


# ================================================================ кадр

func _process(delta: float) -> void:
	overlay_layer.visible = visible and main.in_battle
	if not visible or not main.in_battle:
		return
	update_camera()
	var t: float = main.t_total
	weather.position = cam3.position - Vector3(0, cam3.position.y, 0) + Vector3(0, 70.0, -40.0)
	if soldier_slot.size() != main.soldiers.size():
		on_battle_start()
	_update_soldiers(delta)
	_update_tanks(t)
	_boom_fx()
	_update_shots()
	_update_effects(t)
	_update_gifts(t)
	_update_santa(t)
	_update_drones(delta)
	_update_selection()
	_update_ground(delta)
	garland_t -= delta
	if garland_t <= 0.0:
		garland_t = 0.4
		_blink_garlands(t)
	overlay.size = get_viewport().get_visible_rect().size
	overlay.queue_redraw()


func _flat(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x * S, y, p.y * S)


func _update_soldiers(delta: float) -> void:
	var leg_mm := [_soldier_mm("leg_0"), _soldier_mm("leg_1")]
	var shadow: MultiMesh = mm["shadow"]
	sh_n = 0
	var scale := Basis.from_scale(Vector3.ONE * US)
	for i in mini(main.soldiers.size(), soldier_slot.size()):
		var s: Dictionary = main.soldiers[i]
		var slot: Array = soldier_slot[i]
		var upper: MultiMesh = soldier_mm[slot[0]]
		var li := int(slot[3])
		var lm: MultiMesh = leg_mm[int(slot[2])]
		var p: Vector2 = s["pos"]
		var a := float(s["ang"])
		var o: Vector3
		var b: Basis
		var swing := 0.0
		if not s["alive"]:
			# Лежит на снегу.
			b = Basis(Vector3.UP, -a + 1.3) * Basis(Vector3(0, 0, 1), PI / 2.0) * scale
			o = _flat(p, 0.28)
		else:
			var in_trench: bool = s["state"] == "trench"
			# Шаги: если боец сдвинулся — ноги качаются, тело чуть подпрыгивает.
			var prev: Vector2 = walk_prev[i]
			var spd := prev.distance_to(p) / maxf(delta, 0.001)
			walk_prev[i] = p
			if spd > 8.0:
				walk_phase[i] = float(walk_phase[i]) + delta * 10.0
				swing = sin(float(walk_phase[i])) * 0.55
			b = Basis(Vector3.UP, -a) * scale
			o = _flat(p, (-0.95 if in_trench else absf(swing) * 0.06))
			if blob_shadows and not in_trench and sh_n < shadow.instance_count:
				shadow.set_instance_transform(sh_n, Transform3D(Basis.from_scale(Vector3(0.6 * US, 1, 0.6 * US)), _flat(p + Vector2(4, 4), 0.03)))
				sh_n += 1
		upper.set_instance_transform(int(slot[1]), Transform3D(b, o))
		for k in 2:
			var side := -1.0 if k == 0 else 1.0
			var hip := o + b * Vector3(0, 0.98, side * 0.1)
			var lb := b * Basis(Vector3(0, 0, 1), swing * side)
			lm.set_instance_transform(li + k, Transform3D(lb, hip))


func _update_tanks(t: float) -> void:
	var hull: MultiMesh = mm["hull"]
	var gear: MultiMesh = mm["gear"]
	var turret: MultiMesh = mm["turret"]
	var barrel: MultiMesh = mm["barrel"]
	var stripe: MultiMesh = mm["stripe"]
	var shadow: MultiMesh = mm["shadow"]
	var skin: Dictionary = main.current_skin()
	var n := 0
	var smoke_i := 0
	var deco_i := 0
	var sc := Basis.from_scale(Vector3.ONE * TS)
	var fp_tank: bool = main.view_mode == "fp_tank"
	for tk in main.tanks:
		var p: Vector2 = tk["pos"]
		var a := float(tk["ang"])
		var tur := float(tk["tur"])
		var team := int(tk["team"])
		var alive: bool = tk["alive"]
		var col: Color = Color(0.46, 0.47, 0.40)
		if team == 0:
			col = main._skin_body(skin)
		if not alive:
			col = Color(0.12, 0.11, 0.1)
		elif float(tk["hurt"]) > 0.0:
			col = col.lerp(Color.WHITE, 0.45)
		var hb := Basis(Vector3.UP, -a) * sc
		var base := _flat(p, 0.0)
		hull.set_instance_transform(n, Transform3D(hb, base))
		hull.set_instance_color(n, col)
		gear.set_instance_transform(n, Transform3D(hb, base))
		gear.set_instance_color(n, Color.WHITE if alive else Color(0.4, 0.4, 0.4))
		if blob_shadows and sh_n < shadow.instance_count:
			shadow.set_instance_transform(sh_n, Transform3D(Basis(Vector3.UP, -a) * Basis.from_scale(Vector3(4.4 * TS, 1, 2.6 * TS)), _flat(p + Vector2(6, 6), 0.03)))
			sh_n += 1
		var tb := Basis(Vector3.UP, -tur) * sc
		var tpos := base + hb * Vector3(-0.3, 1.82, 0)
		turret.set_instance_transform(n, Transform3D(tb, tpos))
		turret.set_instance_color(n, col.lightened(0.04))
		var rk := float(tk["recoil"]) * 0.6
		var bcol := col
		if team == 0 and alive and skin.has("barrel") and skin.has("deco"):
			bcol = skin["barrel"]
		barrel.set_instance_transform(n, Transform3D(tb, tpos + tb * Vector3(1.6 - rk, 0.42, 0)))
		barrel.set_instance_color(n, bcol)
		var scol: Color = Color(0.9, 0.15, 0.1)
		if team == 0:
			scol = skin["stripe"]
		var st_b := tb
		if fp_tank and is_same(tk, main.driven):
			st_b = Basis.from_scale(Vector3.ONE * 0.001)  # не мешать обзору из люка
		stripe.set_instance_transform(n, Transform3D(st_b, tpos + tb * Vector3(-0.6, 0.78, 0)))
		stripe.set_instance_color(n, scol if alive else Color(0.1, 0.1, 0.1))
		if not alive and smoke_i < smoke_pool.size():
			var sm: CPUParticles3D = smoke_pool[smoke_i]
			sm.position = _flat(p, 2.0)
			if not sm.emitting:
				sm.emitting = true
			smoke_i += 1
		if team == 0 and alive:
			deco_i = _place_deco(deco_i, skin, tpos + Vector3(0, 0.35 * TS, 0), tb, t)
		n += 1
	for m in [hull, gear, turret, barrel, stripe]:
		(m as MultiMesh).visible_instance_count = n
	shadow.visible_instance_count = sh_n if blob_shadows else 0
	for k in range(smoke_i, smoke_pool.size()):
		(smoke_pool[k] as CPUParticles3D).emitting = false
	for k in range(deco_i, deco_nodes.size()):
		(deco_nodes[k] as Node3D).visible = false


func _place_deco(i: int, skin: Dictionary, tpos: Vector3, tb: Basis, t: float) -> int:
	# Украшения на башнях наших танков для новогодних раскрасок.
	var deco: String = skin.get("deco", "")
	if deco == "":
		return i
	while deco_nodes.size() <= i:
		var nd := Node3D.new()
		add_child(nd)
		deco_nodes.append(nd)
	var node: Node3D = deco_nodes[i]
	if node.get_meta("deco", "") != deco:
		for c in node.get_children():
			c.queue_free()
		node.set_meta("deco", deco)
		match deco:
			"tree":
				for k in 3:
					var mi := MeshInstance3D.new()
					mi.mesh = _cyl(0.0, 1.1 - k * 0.25, 1.2, _mat(Color(0.08, 0.42 + k * 0.06, 0.16)), 8)
					mi.position = Vector3(0, 0.9 + k * 0.7, 0)
					node.add_child(mi)
				var st := MeshInstance3D.new()
				st.mesh = _sphere(0.3, _mat(Color(1.0, 0.85, 0.2), true), 6)
				st.position = Vector3(0, 2.9, 0)
				node.add_child(st)
			"snowman":
				var hat := MeshInstance3D.new()
				hat.mesh = _cyl(0.8, 0.8, 1.4, _mat(Color(0.08, 0.08, 0.1)), 10)
				hat.position = Vector3(0, 1.2, 0)
				node.add_child(hat)
				var brim := MeshInstance3D.new()
				brim.mesh = _cyl(1.3, 1.3, 0.12, _mat(Color(0.08, 0.08, 0.1)), 12)
				brim.position = Vector3(0, 0.55, 0)
				node.add_child(brim)
			"santa":
				var cone := MeshInstance3D.new()
				cone.mesh = _cyl(0.0, 1.1, 2.0, _mat(Color(0.8, 0.08, 0.1)), 10)
				cone.position = Vector3(0, 1.5, 0)
				node.add_child(cone)
				var pom := MeshInstance3D.new()
				pom.mesh = _sphere(0.35, _mat(Color.WHITE), 6)
				pom.position = Vector3(0, 2.6, 0)
				node.add_child(pom)
				var fur := MeshInstance3D.new()
				fur.mesh = _cyl(1.2, 1.2, 0.3, _mat(Color.WHITE), 12)
				fur.position = Vector3(0, 0.6, 0)
				node.add_child(fur)
			"secret":
				var star := MeshInstance3D.new()
				star.mesh = _sphere(0.7, _mat(Color(1.0, 0.85, 0.2), true), 8)
				star.position = Vector3(0, 1.6, 0)
				node.add_child(star)
				var halo := MeshInstance3D.new()
				var tor := TorusMesh.new()
				tor.inner_radius = 1.0
				tor.outer_radius = 1.2
				tor.material = _mat(Color(1.0, 0.95, 0.6), true)
				halo.mesh = tor
				halo.position = Vector3(0, 1.6, 0)
				halo.rotation.x = PI / 2.0
				node.add_child(halo)
			"titan":
				for k in 6:
					var sp := MeshInstance3D.new()
					sp.mesh = _cyl(0.0, 0.35, 1.4, _mat(Color(0.85, 0.95, 1.0)), 6)
					var aa := k * TAU / 6.0
					sp.position = Vector3(cos(aa) * 1.4, 0.9, sin(aa) * 1.4)
					node.add_child(sp)
				var flake := MeshInstance3D.new()
				flake.mesh = _sphere(0.5, _mat(Color(0.3, 0.6, 1.0), true), 6)
				flake.position = Vector3(0, 1.0, 0)
				node.add_child(flake)
	node.visible = true
	node.position = tpos
	node.basis = tb
	if deco == "secret" or deco == "titan":
		node.rotate_y(t * 1.5)
	return i + 1


func _update_shots() -> void:
	var bullets: MultiMesh = mm["bullet"]
	var shells: MultiMesh = mm["shell"]
	var rockets: MultiMesh = mm["rocket"]
	var nb := 0
	var ns := 0
	var nr := 0
	for b in main.shots:
		var p: Vector2 = b["pos"]
		var v: Vector2 = b["vel"]
		var a := v.angle()
		var kind: String = b["kind"]
		var basis := Basis(Vector3.UP, -a)
		match kind:
			"bullet":
				if nb < bullets.instance_count:
					bullets.set_instance_transform(nb, Transform3D(basis, _flat(p, 1.3)))
					nb += 1
			"shell":
				if ns < shells.instance_count:
					shells.set_instance_transform(ns, Transform3D(basis, _flat(p, 2.0)))
					ns += 1
			_:
				if nr < rockets.instance_count:
					var h := 1.6
					if kind == "grad":
						var total := maxf(1.0, float(b.get("len", 1.0)))
						var k := clampf(1.0 - float(b["left"]) / total, 0.0, 1.0)
						h = 2.0 + sin(k * PI) * 35.0
					rockets.set_instance_transform(nr, Transform3D(basis, _flat(p, h)))
					nr += 1
	bullets.visible_instance_count = nb
	shells.visible_instance_count = ns
	rockets.visible_instance_count = nr


func _update_effects(t: float) -> void:
	var booms: MultiMesh = mm["boom"]
	var n := 0
	for e in main.booms:
		if n >= booms.instance_count:
			break
		var k := float(e["t"]) / 0.7
		var r := float(e["r"]) * S * (0.4 + k * 0.8)
		booms.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(r, r * 0.8, r)), _flat(e["pos"], r * 0.4)))
		booms.set_instance_color(n, Color(1.0, 0.55 + 0.3 * (1.0 - k), 0.15, 0.85 * (1.0 - k)))
		n += 1
	for f in main.flashes:
		if n >= booms.instance_count:
			break
		var r2 := float(f["r"]) * S * 0.8
		booms.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * r2), _flat(f["pos"], 1.4)))
		booms.set_instance_color(n, Color(1.0, 0.9, 0.4, 0.9))
		n += 1
	booms.visible_instance_count = n
	# Бомбы дронов.
	var bombs: MultiMesh = mm["bomb"]
	var nb := 0
	for b in main.bombs:
		if nb >= bombs.instance_count:
			break
		var kb := float(b["t"]) / 0.6
		bombs.set_instance_transform(nb, Transform3D(Basis(), _flat(b["pos"], 16.0 * (1.0 - kb * kb))))
		nb += 1
	bombs.visible_instance_count = nb
	# Салют высоко в небе.
	var fw: MultiMesh = mm["fw"]
	var nf := 0
	for f in main.fireworks:
		var ft := float(f["t"])
		if ft < 0.0:
			continue
		var to: Vector2 = f["to"]
		var top := _flat(to, 45.0)
		if ft < 0.8:
			if nf < fw.instance_count:
				fw.set_instance_transform(nf, Transform3D(Basis(), _flat(to, 45.0 * ft / 0.8)))
				fw.set_instance_color(nf, Color(1.0, 0.9, 0.6, 1.0))
				nf += 1
			continue
		var age := ft - 0.8
		var k := clampf(age / 1.6, 0.0, 1.0)
		var cnt := int(f["n"])
		var c1: Color = f["col"]
		var c2: Color = f["col2"]
		for i in cnt:
			if nf >= fw.instance_count:
				break
			var a := float(f["rot"]) + i * TAU / cnt
			var d := Vector3(cos(a), sin(a * 2.0) * 0.5, sin(a))
			var pos := top + d * 17.0 * sqrt(k) + Vector3(0, -6.0 * k * k, 0)
			var c := c1 if i % 2 == 0 else c2
			fw.set_instance_transform(nf, Transform3D(Basis.from_scale(Vector3.ONE * (1.2 * (1.0 - k) + 0.3)), pos))
			fw.set_instance_color(nf, Color(c.r, c.g, c.b, 1.0 - k))
			nf += 1
	fw.visible_instance_count = nf


func _update_gifts(t: float) -> void:
	var gift: MultiMesh = mm["gift"]
	var ribbon: MultiMesh = mm["ribbon"]
	var chute: MultiMesh = mm["chute"]
	var glow: MultiMesh = mm["glow"]
	var cols := [Color(0.85, 0.12, 0.12), Color(0.15, 0.45, 0.85), Color(0.15, 0.6, 0.25)]
	var n := 0
	var nc := 0
	var ng := 0
	var fall: float = main.gift_fall
	for g in main.gifts:
		if not g["alive"] or n >= gift.instance_count:
			continue
		var gt := float(g["t"])
		var k := clampf(gt / fall, 0.0, 1.0)
		var h := (1.0 - k) * 40.0 + 1.0
		var p := _flat(g["pos"], h)
		var spin := Basis(Vector3.UP, gt * 0.8)
		gift.set_instance_transform(n, Transform3D(spin, p))
		var col: Color = cols[int(g["col"]) % 3]
		if g.get("gold", false):
			col = Color(0.95, 0.75, 0.15)
		gift.set_instance_color(n, col)
		ribbon.set_instance_transform(n * 2, Transform3D(spin, p))
		ribbon.set_instance_transform(n * 2 + 1, Transform3D(spin * Basis(Vector3.UP, PI / 2.0), p))
		if k < 1.0:
			chute.set_instance_transform(nc, Transform3D(Basis(), p + Vector3(0, 4.5, 0)))
			nc += 1
		else:
			var pulse := 0.5 + 0.5 * sin(t * 5.0)
			glow.set_instance_transform(ng, Transform3D(Basis.from_scale(Vector3.ONE * (2.6 + pulse * 0.6)), p))
			glow.set_instance_color(ng, Color(1.0, 0.9, 0.3, 0.25 + 0.15 * pulse))
			ng += 1
		n += 1
	gift.visible_instance_count = n
	ribbon.visible_instance_count = n * 2
	chute.visible_instance_count = nc
	glow.visible_instance_count = ng


func _update_santa(t: float) -> void:
	var s: Dictionary = main.santa
	santa_node.visible = not s.is_empty()
	if s.is_empty():
		return
	var p: Vector2 = s["pos"]
	santa_node.position = _flat(p, 28.0 + sin(t * 2.0) * 1.0)
	santa_node.rotation.y = 0.0 if float(s["dir"]) > 0.0 else PI


func _update_drones(delta: float) -> void:
	laser_mesh.visible = false
	for i in mini(drone_nodes.size(), main.drones.size()):
		var d: Dictionary = main.drones[i]
		var node: Node3D = drone_nodes[i]
		var hidden: bool = d["state"] == "reload"
		var fpv: bool = main.view_mode == "fp_drone" and d.get("manual", false)
		node.visible = not hidden and not fpv
		var sh: Node3D = node.get_meta("shadow")
		sh.visible = not hidden and blob_shadows
		if hidden:
			continue
		var p: Vector2 = d["pos"]
		sh.position = _flat(p, 0.04)
		var hgt := DRONE_H + sin(float(d["t"]) * 2.0 + i) * 0.6
		if d["id"] == "kamikaze" and float(d["cd"]) <= 0.0 and not d.get("manual", false):
			hgt = 9.0
		node.position = _flat(p, hgt)
		# Дрон наклоняется туда, куда летит.
		var prev: Vector2 = node.get_meta("prev", p)
		var vel := (p - prev) / maxf(delta, 0.001)
		node.set_meta("prev", p)
		var heading := vel.angle() if vel.length() > 5.0 else float(node.get_meta("yaw", 0.0))
		node.set_meta("yaw", heading)
		var tilt := clampf(vel.length() / 400.0, 0.0, 0.3)
		node.basis = Basis(Vector3.UP, -heading) * Basis(Vector3(0, 0, 1), -tilt) * Basis.from_scale(Vector3.ONE * 2.4)
		for r in node.get_meta("rotors", []):
			(r as Node3D).rotate_y(delta * 45.0)
		var li := int(d.get("laser", -1))
		if li >= 0 and li < main.units.size():
			var u: Dictionary = main.units[li]
			if u["alive"]:
				var from := node.position
				var to := _flat(u["pos"], 1.5)
				var mid := (from + to) / 2.0
				var len := from.distance_to(to)
				laser_mesh.visible = true
				laser_mesh.position = mid
				var dir := (to - from).normalized()
				var basis := Basis()
				var axis := Vector3.UP.cross(dir)
				if axis.length() > 0.001:
					basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))
				laser_mesh.basis = basis * Basis.from_scale(Vector3(1.0, len, 1.0))


func _update_selection() -> void:
	path_mesh.clear_surfaces()
	var sel: Dictionary = main.selected
	ring.visible = not sel.is_empty()
	if sel.is_empty():
		return
	var sp: Vector2 = sel["pos"]
	ring.position = _flat(sp, 0.3)
	if sel["has_goal"]:
		var path: PackedVector2Array = sel["path"]
		var pts: Array = [_flat(sp, 0.5)]
		for i in range(int(sel["pi"]), path.size()):
			pts.append(_flat(path[i], 0.5))
		if pts.size() >= 2:
			path_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, path_mat)
			for q in pts:
				path_mesh.surface_add_vertex(q)
			path_mesh.surface_end()


func _update_ground(delta: float) -> void:
	# Новые воронки дорисовываются в картинку земли (не чаще 2 раз в секунду).
	var total: int = main.crater_count
	if total > craters_drawn:
		var list: Array = main.craters
		var fresh := mini(total - craters_drawn, list.size())
		var crater: Color = main.theme["crater"]
		for i in range(list.size() - fresh, list.size()):
			var c: Dictionary = list[i]
			_disc(ground_img, c["pos"], float(c["r"]) + 4.0, crater.lightened(0.15))
			_disc(ground_img, c["pos"], float(c["r"]), crater)
		craters_drawn = total
		ground_dirty = true
	ground_t -= delta
	if ground_dirty and ground_t <= 0.0:
		ground_dirty = false
		ground_t = 0.5
		ground_tex.update(ground_img)


func _blink_garlands(t: float) -> void:
	var gar: MultiMesh = mm["garland"]
	var cols := [Color(1.0, 0.2, 0.2), Color(1.0, 0.85, 0.2), Color(0.3, 0.7, 1.0), Color(0.3, 1.0, 0.4)]
	var phase := int(t * 2.5)
	for i in gar.visible_instance_count:
		var c: Color = cols[i % 4]
		gar.set_instance_color(i, c if (i + phase) % 3 != 0 else c.darkened(0.7))


# ================================================================ 2D поверх 3D: здоровье и имена

func _draw_overlay() -> void:
	if not main.in_battle:
		return
	var font := ThemeDB.fallback_font
	var vs := overlay.size
	for tk in main.tanks:
		if not tk["alive"]:
			continue
		if main.view_mode == "fp_tank" and is_same(tk, main.driven):
			continue
		var wp := _flat(tk["pos"], 5.5)
		if cam3.is_position_behind(wp):
			continue
		var sp := cam3.unproject_position(wp)
		if sp.x < -50 or sp.y < -50 or sp.x > vs.x + 50 or sp.y > vs.y + 50:
			continue
		var k := float(tk["hp"]) / float(tk["max_hp"])
		if k < 0.999:
			var w := 46.0
			overlay.draw_rect(Rect2(sp - Vector2(w / 2.0, 3), Vector2(w, 6)), Color(0, 0, 0, 0.6))
			overlay.draw_rect(Rect2(sp - Vector2(w / 2.0, 3), Vector2(w * clampf(k, 0.0, 1.0), 6)), Color(0.3, 0.9, 0.3) if k > 0.4 else Color(0.95, 0.3, 0.2))
		if tk["hero"] != "":
			overlay.draw_string(font, sp + Vector2(-60, -10), tk["hero"], HORIZONTAL_ALIGNMENT_CENTER, 120, 20, Color.WHITE)
	for s in main.soldiers:
		if not s["alive"] or s["hero"] == "":
			continue
		var wp2 := _flat(s["pos"], 3.0)
		if cam3.is_position_behind(wp2):
			continue
		var sp2 := cam3.unproject_position(wp2)
		overlay.draw_string(font, sp2 + Vector2(-60, -6), s["hero"], HORIZONTAL_ALIGNMENT_CENTER, 120, 18, Color.WHITE)
		var k2 := float(s["hp"]) / float(s["max_hp"])
		if k2 < 0.999:
			overlay.draw_rect(Rect2(sp2 + Vector2(-14, 0), Vector2(28 * clampf(k2, 0.0, 1.0), 4)), Color(0.3, 0.9, 0.3) if k2 > 0.4 else Color(0.95, 0.3, 0.2))



func apply_quality() -> void:
	# Высокая графика — настоящие тени от солнца; низкая — простые круглые тени (быстрее).
	var high: bool = main.save_data.get("gfx", "high") == "high"
	sun.shadow_enabled = high
	if mm.has("shadow"):
		(mm["shadow"] as MultiMesh).visible_instance_count = 0
	blob_shadows = not high
	if weather != null:
		weather.amount = int(weather_amount * (1.0 if high else 0.5))


func _make_border() -> void:
	# Вокруг поля — заснеженный лес и горы на горизонте, чтобы не было «края мира».
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	var W: Vector2 = main.world_size * S
	var pines := MultiMesh.new()
	pines.transform_format = MultiMesh.TRANSFORM_3D
	pines.mesh = Models.pine()
	pines.instance_count = 260
	var k := 0
	while k < pines.instance_count:
		var p := Vector3(r.randf_range(-70.0, W.x + 70.0), 0, r.randf_range(-70.0, W.y + 70.0))
		if p.x > -4.0 and p.x < W.x + 4.0 and p.z > -4.0 and p.z < W.y + 4.0:
			continue
		var sc := r.randf_range(0.8, 1.5)
		pines.set_instance_transform(k, Transform3D(Basis(Vector3.UP, r.randf_range(0, TAU)) * Basis.from_scale(Vector3.ONE * sc), p))
		k += 1
	var pi := MultiMeshInstance3D.new()
	pi.multimesh = pines
	pi.material_override = vc_mat
	add_child(pi)
	var mts := MultiMesh.new()
	mts.transform_format = MultiMesh.TRANSFORM_3D
	mts.mesh = Models.mountain()
	mts.instance_count = 36
	var center := Vector3(W.x / 2.0, 0, W.y / 2.0)
	for i in mts.instance_count:
		var a := i * TAU / mts.instance_count + r.randf_range(-0.05, 0.05)
		var dist := r.randf_range(330.0, 470.0)
		var w := r.randf_range(80.0, 150.0)
		var h := r.randf_range(45.0, 95.0)
		var pos := center + Vector3(cos(a) * dist * 1.25, 0, sin(a) * dist)
		mts.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r.randf_range(0, TAU)) * Basis.from_scale(Vector3(w, h, w)), pos))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mts
	mi.material_override = vc_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func on_battle_start() -> void:
	# Бойцы: отдельная модель на каждую пару «команда + оружие», ноги — свои (шагают).
	for key in soldier_mm.keys():
		(soldier_mm[key] as MultiMesh).instance_count = 0
	var counts := {}
	soldier_slot.clear()
	var leg_counts := [0, 0]
	for i in main.soldiers.size():
		var s: Dictionary = main.soldiers[i]
		var team := int(s["team"])
		var key := "%d_%s" % [team, s["kind"]]
		counts[key] = int(counts.get(key, 0)) + 1
		soldier_slot.append([key, int(counts[key]) - 1, team, leg_counts[team]])
		leg_counts[team] += 2
	for key in counts.keys():
		var m := _soldier_mm(key)
		m.instance_count = int(counts[key])
	for team in 2:
		var lm := _soldier_mm("leg_%d" % team)
		lm.instance_count = leg_counts[team]
	walk_prev.clear()
	walk_phase.clear()
	for i in main.soldiers.size():
		walk_prev.append((main.soldiers[i]["pos"] as Vector2))
		walk_phase.append(randf() * TAU)
	_build_drones()
	_build_lakes()


func _soldier_mm(key: String) -> MultiMesh:
	if soldier_mm.has(key):
		return soldier_mm[key]
	var mesh: Mesh
	if key.begins_with("leg_"):
		mesh = Models.soldier_leg(int(key.substr(4)))
	else:
		var parts := key.split("_")
		mesh = Models.soldier_upper(int(parts[0]), parts[1])
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.mesh = mesh
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = m
	inst.material_override = vc_mat
	add_child(inst)
	soldier_mm[key] = m
	return m


func _build_lakes() -> void:
	var lake: MultiMesh = mm["lake"]
	var swamp: Color = main.theme["swamp"]
	var water: Color = main.theme["water"]
	var n := 0
	for b in main.swamp_blobs:
		if n + 1 >= lake.instance_count:
			break
		var r := float(b["r"]) * S
		lake.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(r, 1, r)), _flat(b["p"], 0.03)))
		lake.set_instance_color(n, swamp.lightened(0.1))
		n += 1
	for b in main.swamp_blobs:
		if n >= lake.instance_count:
			break
		var r2 := float(b["r"]) * S * 0.6
		lake.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(r2, 1, r2)), _flat(b["p"], 0.05)))
		lake.set_instance_color(n, water)
		n += 1
	lake.visible_instance_count = n


func _boom_fx() -> void:
	# Новый взрыв — клубы дыма и снежная пыль (готовые излучатели частиц по кругу).
	for e in main.booms:
		if e.has("fx") or float(e["r"]) < 35.0:
			continue
		e["fx"] = true
		var em: CPUParticles3D = boom_pool[boom_i]
		boom_i = (boom_i + 1) % boom_pool.size()
		em.position = _flat(e["pos"], 0.5)
		em.scale_amount_min = float(e["r"]) * S * 0.25
		em.scale_amount_max = float(e["r"]) * S * 0.55
		em.restart()
		em.emitting = true

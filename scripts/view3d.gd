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


func _ready() -> void:
	cam3 = Camera3D.new()
	cam3.fov = 50.0
	cam3.far = 1200.0
	cam3.near = 0.5
	add_child(cam3)
	cam3.make_current()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.9, 1.0)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	add_child(sun)
	_make_ground()
	_make_multimeshes()
	_make_static_nodes()
	# Полоски здоровья и имена героев рисуются поверх 3D обычной 2D-графикой.
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	overlay_layer = layer
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	layer.add_child(overlay)


# ================================================================ материалы и меши

func _mat(col: Color, unshaded: bool = false, vertex: bool = false, alpha: bool = false, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if vertex:
		m.vertex_color_use_as_albedo = true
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
	return m


func _make_multimeshes() -> void:
	var vc := _mat(Color.WHITE, false, true)
	var vc_unshaded := _mat(Color.WHITE, true, true)
	var vc_glow := _mat(Color.WHITE, true, true, true)
	# Бойцы.
	var body := CapsuleMesh.new()
	body.radius = 0.5
	body.height = 1.7
	body.radial_segments = 8
	body.rings = 2
	body.material = vc
	_new_mm("body", body, 120)
	_new_mm("head", _sphere(0.4, vc, 8), 120)
	_new_mm("gun", _box(Vector3(1.2, 0.16, 0.16), vc), 120)
	_new_mm("dead", _box(Vector3(1.7, 0.45, 0.7), vc), 120)
	# Танки: корпус, гусеницы, башня, ствол — у всех танков общие.
	_new_mm("hull", _box(Vector3(7.0, 1.4, 3.4), vc), 30)
	_new_mm("track", _box(Vector3(7.8, 1.0, 1.0), vc), 60)
	_new_mm("turret", _cyl(1.4, 1.7, 1.0, vc, 12), 30)
	_new_mm("barrel", _box(Vector3(5.6, 0.38, 0.38), vc), 30)
	_new_mm("stripe", _box(Vector3(0.4, 0.2, 2.4), vc_unshaded), 30)
	# Снаряды и эффекты.
	_new_mm("bullet", _box(Vector3(1.0, 0.12, 0.12), _mat(Color(1.0, 0.9, 0.4), true)), 400)
	_new_mm("shell", _sphere(0.35, _mat(Color(0.15, 0.15, 0.15)), 6), 80)
	_new_mm("rocket", _box(Vector3(1.4, 0.3, 0.3), _mat(Color(1.0, 0.55, 0.15), true)), 80)
	_new_mm("boom", _sphere(1.0, vc_glow, 10), 120)
	_new_mm("fw", _sphere(0.6, vc_glow, 6), 400)
	_new_mm("bomb", _sphere(0.5, _mat(Color(0.1, 0.1, 0.1)), 6), 20)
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
	# Мягкие тени под бойцами и танками (тёмные полупрозрачные круги на земле).
	_new_mm("shadow", _cyl(1.0, 1.0, 0.02, _mat(Color(0.1, 0.12, 0.2, 0.28), true, false, true), 12), 200)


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
		add_child(sm)
		smoke_pool.append(sm)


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
	var w: String = th["weather"]
	env.fog_enabled = false
	match w:
		"snow":
			env.background_color = Color(0.70, 0.78, 0.88)
			env.ambient_light_energy = 0.6
			sun.light_energy = 1.0
			weather.amount = 350
			weather.lifetime = 6.0
			weather.gravity = Vector3(0.5, -4.0, 0)
			weather.initial_velocity_min = 2.0
			weather.initial_velocity_max = 4.0
		"blizzard":
			env.background_color = Color(0.84, 0.87, 0.92)
			env.ambient_light_energy = 0.75
			sun.light_energy = 0.6
			env.fog_enabled = true
			env.fog_light_color = Color(0.88, 0.9, 0.95)
			env.fog_density = 0.006
			weather.amount = 900
			weather.lifetime = 3.0
			weather.gravity = Vector3(22.0, -10.0, 4.0)
			weather.initial_velocity_min = 8.0
			weather.initial_velocity_max = 14.0
		"ice":
			env.background_color = Color(0.62, 0.75, 0.90)
			env.ambient_light_energy = 0.55
			sun.light_energy = 1.2
			weather.amount = 250
			weather.lifetime = 7.0
			weather.gravity = Vector3(0.3, -3.0, 0)
			weather.initial_velocity_min = 1.0
			weather.initial_velocity_max = 2.0
		"hail":
			env.background_color = Color(0.45, 0.50, 0.58)
			env.ambient_light_energy = 0.45
			sun.light_energy = 0.7
			weather.amount = 600
			weather.lifetime = 1.6
			weather.gravity = Vector3(2.0, -40.0, 0)
			weather.initial_velocity_min = 20.0
			weather.initial_velocity_max = 30.0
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
	for d in main.drones:
		var info: Dictionary = main._drone_info(d["id"])
		var col: Color = info.get("color", Color.GRAY)
		var root := Node3D.new()
		add_child(root)
		var body := MeshInstance3D.new()
		body.mesh = _box(Vector3(1.6, 0.5, 1.6), _mat(col))
		root.add_child(body)
		var light := MeshInstance3D.new()
		light.mesh = _sphere(0.3, _mat(col.lightened(0.3), true), 6)
		light.position = Vector3(0.9, 0, 0)
		root.add_child(light)
		var rotors: Array = []
		for k in 4:
			var a := PI / 4.0 + k * PI / 2.0
			var arm := MeshInstance3D.new()
			arm.mesh = _box(Vector3(2.6, 0.15, 0.25), _mat(Color(0.15, 0.15, 0.15)))
			arm.rotation.y = a
			root.add_child(arm)
			var rot := MeshInstance3D.new()
			rot.mesh = _cyl(1.0, 1.0, 0.05, _mat(Color(0.8, 0.85, 0.9, 0.45), true, false, true), 10)
			rot.position = Vector3(cos(a) * 1.3, 0.25, -sin(a) * 1.3)
			root.add_child(rot)
			rotors.append(rot)
		root.set_meta("rotors", rotors)
		root.scale = Vector3.ONE * 2.2
		var sh := MeshInstance3D.new()
		sh.mesh = _cyl(1.0, 1.0, 0.02, _mat(Color(0.1, 0.12, 0.2, 0.3), true, false, true), 12)
		sh.scale = Vector3(3.2, 1.0, 3.2)
		add_child(sh)
		root.set_meta("shadow", sh)
		drone_nodes.append(root)


# ================================================================ камера и экран

func update_camera() -> void:
	var target2: Vector2 = main.cam.position
	var z := float(main.cam.zoom.x)
	var dist := 80.0 / z
	var target := Vector3(target2.x * S, 0.0, target2.y * S)
	cam3.position = target + Vector3(0.0, sin(PITCH) * dist, cos(PITCH) * dist)
	cam3.look_at(target, Vector3.UP)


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
	_update_soldiers()
	_update_tanks(t)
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


func _update_soldiers() -> void:
	var body: MultiMesh = mm["body"]
	var head: MultiMesh = mm["head"]
	var gun: MultiMesh = mm["gun"]
	var dead: MultiMesh = mm["dead"]
	var shadow: MultiMesh = mm["shadow"]
	var n := 0
	var nd := 0
	sh_n = 0
	for s in main.soldiers:
		var p: Vector2 = s["pos"]
		var a := float(s["ang"])
		var basis := Basis(Vector3.UP, -a) * Basis.from_scale(Vector3.ONE * US)
		if not s["alive"]:
			if nd < dead.instance_count:
				dead.set_instance_transform(nd, Transform3D(Basis(Vector3.UP, -a + 1.3) * Basis.from_scale(Vector3.ONE * US), _flat(p, 0.3)))
				dead.set_instance_color(nd, Color(0.25, 0.23, 0.17))
				nd += 1
			continue
		if n >= body.instance_count:
			continue
		var team := int(s["team"])
		var in_trench: bool = s["state"] == "trench"
		var y0 := -0.8 if in_trench else 0.0  # в окопе боец стоит ниже
		var kind: String = s["kind"]
		var col := Color(0.36, 0.42, 0.25) if team == 0 else Color(0.38, 0.38, 0.34)
		if s["hero"] != "":
			col = col.lightened(0.15)
		body.set_instance_transform(n, Transform3D(basis, _flat(p, 0.85 * US + y0)))
		if not in_trench and sh_n < shadow.instance_count:
			shadow.set_instance_transform(sh_n, Transform3D(Basis.from_scale(Vector3(0.9 * US, 1, 0.9 * US)), _flat(p + Vector2(4, 4), 0.03)))
			sh_n += 1
		body.set_instance_color(n, col)
		var hcol := Color(0.85, 0.1, 0.12) if team == 0 else Color(0.25, 0.28, 0.2)
		if kind == "medic":
			hcol = Color.WHITE
		head.set_instance_transform(n, Transform3D(basis, _flat(p, 1.95 * US + y0)))
		head.set_instance_color(n, hcol)
		var gl := 1.8 if kind == "sniper" else (1.4 if kind == "bazooka" or kind == "mg" else 1.0)
		var gw := 2.0 if kind == "bazooka" else 1.0
		var fwd := Vector3(cos(a), 0, sin(a))
		gun.set_instance_transform(n, Transform3D(basis * Basis.from_scale(Vector3(gl, gw, gw)), _flat(p, 1.25 * US + y0) + fwd * 0.7 * US))
		gun.set_instance_color(n, Color(0.25, 0.32, 0.18) if kind == "bazooka" else Color(0.1, 0.1, 0.1))
		n += 1
	body.visible_instance_count = n
	head.visible_instance_count = n
	gun.visible_instance_count = n
	dead.visible_instance_count = nd


func _update_tanks(t: float) -> void:
	var hull: MultiMesh = mm["hull"]
	var track: MultiMesh = mm["track"]
	var turret: MultiMesh = mm["turret"]
	var barrel: MultiMesh = mm["barrel"]
	var stripe: MultiMesh = mm["stripe"]
	var skin: Dictionary = main.current_skin()
	var n := 0
	var smoke_i := 0
	var deco_i := 0
	for tk in main.tanks:
		var p: Vector2 = tk["pos"]
		var a := float(tk["ang"])
		var tur := float(tk["tur"])
		var team := int(tk["team"])
		var alive: bool = tk["alive"]
		var col: Color = Color(0.36, 0.36, 0.30)
		if team == 0:
			col = main._skin_body(skin)
		if not alive:
			col = Color(0.14, 0.13, 0.12)
		elif float(tk["hurt"]) > 0.0:
			col = col.lerp(Color.WHITE, 0.45)
		var hb := Basis(Vector3.UP, -a) * Basis.from_scale(Vector3.ONE * TS)
		hull.set_instance_transform(n, Transform3D(hb, _flat(p, 1.05 * TS)))
		var shadow: MultiMesh = mm["shadow"]
		if sh_n < shadow.instance_count:
			shadow.set_instance_transform(sh_n, Transform3D(Basis(Vector3.UP, -a) * Basis.from_scale(Vector3(4.6 * TS, 1, 2.8 * TS)), _flat(p + Vector2(6, 6), 0.03)))
			sh_n += 1
		hull.set_instance_color(n, col)
		var side := hb * Vector3(0, 0, 1)
		for k in 2:
			var sd := -1.0 if k == 0 else 1.0
			track.set_instance_transform(n * 2 + k, Transform3D(hb, _flat(p, 0.5 * TS) + side * 1.85 * sd))
			track.set_instance_color(n * 2 + k, Color(0.12, 0.12, 0.11))
		var tb := Basis(Vector3.UP, -tur) * Basis.from_scale(Vector3.ONE * TS)
		var tpos := _flat(p, 2.15 * TS) + hb * Vector3(-0.3, 0, 0)
		turret.set_instance_transform(n, Transform3D(tb, tpos))
		turret.set_instance_color(n, col.lightened(0.06))
		var rk := float(tk["recoil"]) * 0.6
		var bcol := col.darkened(0.25)
		if team == 0 and alive and skin.has("barrel") and skin.has("deco"):
			bcol = skin["barrel"]
		barrel.set_instance_transform(n, Transform3D(tb, tpos + tb * Vector3(3.6 - rk, 0.1, 0)))
		barrel.set_instance_color(n, bcol)
		var scol: Color = Color(0.9, 0.15, 0.1)
		if team == 0:
			scol = skin["stripe"]
		stripe.set_instance_transform(n, Transform3D(tb, tpos + tb * Vector3(-1.2, 0.55, 0)))
		stripe.set_instance_color(n, scol if alive else Color(0.1, 0.1, 0.1))
		if not alive and smoke_i < smoke_pool.size():
			var sm: CPUParticles3D = smoke_pool[smoke_i]
			sm.position = _flat(p, 2.0)
			if not sm.emitting:
				sm.emitting = true
			smoke_i += 1
		if team == 0 and alive:
			deco_i = _place_deco(deco_i, skin, tpos, tb, t)
		n += 1
	hull.visible_instance_count = n
	(mm["shadow"] as MultiMesh).visible_instance_count = sh_n
	track.visible_instance_count = n * 2
	turret.visible_instance_count = n
	barrel.visible_instance_count = n
	stripe.visible_instance_count = n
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
		node.visible = not hidden
		var sh: Node3D = node.get_meta("shadow")
		sh.visible = not hidden
		if hidden:
			continue
		sh.position = _flat(d["pos"], 0.04)
		var p: Vector2 = d["pos"]
		var hgt := 16.0 + sin(float(d["t"]) * 2.0 + i) * 0.8
		if d["id"] == "kamikaze" and float(d["cd"]) <= 0.0:
			hgt = 9.0
		node.position = _flat(p, hgt)
		for r in node.get_meta("rotors", []):
			(r as Node3D).rotate_y(delta * 40.0)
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

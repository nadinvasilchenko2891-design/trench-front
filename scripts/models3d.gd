extends RefCounted
## Сборка 3D-моделей из простых фигур (коробки, цилиндры, шары) в одну сетку.
## Цвета «запекаются» в вершины, поэтому вся модель рисуется одной командой.
## У частей, которые должны окрашиваться в цвет команды / раскраски, цвет белый
## или светло-серый: при рисовании он умножается на цвет конкретного танка.
## Ось «вперёд» у всех моделей — +X, вверх — +Y. Размеры в метрах.

const SKIN := Color(0.93, 0.78, 0.66)
const DARK := Color(0.12, 0.12, 0.12)


static func box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


static func cyl(top: float, bottom: float, h: float, seg: int = 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func sph(r: float, seg: int = 8) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = maxi(3, seg / 2)
	return s


static func at(p: Vector3, rot: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> Transform3D:
	# Положение, поворот (в радианах по X, Y, Z) и масштаб части.
	var b := Basis.from_euler(rot) * Basis.from_scale(sc)
	return Transform3D(b, p)


static func build(parts: Array) -> ArrayMesh:
	# parts: [[фигура, Transform3D, цвет], ...] → одна сетка с цветами вершин.
	if DisplayServer.get_name() == "headless":
		return ArrayMesh.new()  # проверка без экрана: модели не нужны
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for p in parts:
		var prim: PrimitiveMesh = p[0]
		var xf: Transform3D = p[1]
		var col: Color = p[2]
		var arr := prim.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var ii: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var base := verts.size()
		var nb := xf.basis.inverse().transposed()
		for k in v.size():
			verts.append(xf * v[k])
			norms.append((nb * n[k]).normalized())
			cols.append(col)
		for k in ii.size():
			idx.append(base + ii[k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


# ================================================================ солдат

static func soldier_upper(team: int, kind: String) -> ArrayMesh:
	# Верх бойца от пояса: туловище, бронежилет, рюкзак, руки с оружием, голова.
	# Ноги — отдельно (они шагают). Начало координат — земля между ступнями.
	var jacket := Color(0.36, 0.42, 0.25) if team == 0 else Color(0.40, 0.40, 0.35)
	var vest := jacket.darkened(0.25)
	var pants := jacket.darkened(0.1)
	var p: Array = []
	p.append([box(Vector3(0.26, 0.22, 0.38)), at(Vector3(0, 0.98, 0)), pants])
	p.append([box(Vector3(0.28, 0.56, 0.44)), at(Vector3(0, 1.35, 0)), jacket])
	p.append([box(Vector3(0.34, 0.42, 0.48)), at(Vector3(0.01, 1.34, 0)), vest])
	for z in [-0.14, 0.0, 0.14]:
		p.append([box(Vector3(0.08, 0.12, 0.1)), at(Vector3(0.2, 1.24, float(z))), vest.darkened(0.2)])
	p.append([box(Vector3(0.36, 0.06, 0.5)), at(Vector3(0, 1.07, 0)), Color(0.22, 0.2, 0.14)])
	# Рюкзак.
	p.append([box(Vector3(0.22, 0.44, 0.36)), at(Vector3(-0.27, 1.35, 0)), jacket.darkened(0.35)])
	p.append([cyl(0.08, 0.08, 0.36, 8), at(Vector3(-0.3, 1.62, 0), Vector3(PI / 2.0, 0, 0)), Color(0.3, 0.32, 0.22)])
	if kind == "medic":
		p.append([box(Vector3(0.02, 0.24, 0.24)), at(Vector3(-0.39, 1.38, 0)), Color.WHITE])
		p.append([box(Vector3(0.03, 0.16, 0.05)), at(Vector3(-0.395, 1.38, 0)), Color(0.85, 0.1, 0.1)])
		p.append([box(Vector3(0.03, 0.05, 0.16)), at(Vector3(-0.395, 1.38, 0)), Color(0.85, 0.1, 0.1)])
	# Голова и шея.
	p.append([cyl(0.06, 0.06, 0.12, 6), at(Vector3(0, 1.67, 0)), SKIN])
	p.append([sph(0.13, 10), at(Vector3(0.01, 1.8, 0)), SKIN])
	p.append([box(Vector3(0.02, 0.03, 0.12)), at(Vector3(0.12, 1.83, 0)), Color(0.15, 0.12, 0.1)])
	if team == 0:
		# Новогодняя шапка с белой опушкой и помпоном.
		p.append([cyl(0.15, 0.15, 0.07, 10), at(Vector3(0, 1.9, 0)), Color(0.97, 0.97, 1.0)])
		p.append([cyl(0.02, 0.14, 0.3, 10), at(Vector3(-0.05, 2.06, 0), Vector3(0, 0, 0.5)), Color(0.82, 0.08, 0.1)])
		p.append([sph(0.05, 6), at(Vector3(-0.17, 2.18, 0)), Color.WHITE])
	else:
		# Каска.
		p.append([sph(0.165, 10), at(Vector3(0.0, 1.86, 0), Vector3.ZERO, Vector3(1.05, 0.75, 1.0)), Color(0.28, 0.32, 0.22)])
		p.append([cyl(0.18, 0.18, 0.02, 10), at(Vector3(0, 1.83, 0)), Color(0.24, 0.27, 0.19)])
	# Руки: плечо → локоть → кисть у оружия.
	for side in [-1.0, 1.0]:
		var z := float(side) * 0.27
		p.append([box(Vector3(0.12, 0.34, 0.12)), at(Vector3(0.06, 1.42, z), Vector3(0, 0, -0.6)), jacket])
		p.append([box(Vector3(0.32, 0.1, 0.1)), at(Vector3(0.26, 1.27, z * 0.6), Vector3(0, float(side) * 0.4, 0)), jacket])
		p.append([sph(0.055, 6), at(Vector3(0.42, 1.27, z * 0.25)), SKIN])
	# Оружие.
	var metal := Color(0.1, 0.1, 0.1)
	match kind:
		"mg":
			p.append([box(Vector3(1.05, 0.11, 0.08)), at(Vector3(0.42, 1.3, 0.04)), metal])
			p.append([cyl(0.035, 0.035, 0.5, 6), at(Vector3(1.1, 1.3, 0.04), Vector3(0, 0, PI / 2.0)), metal])
			p.append([box(Vector3(0.14, 0.14, 0.16)), at(Vector3(0.32, 1.18, 0.04)), Color(0.25, 0.28, 0.18)])
			p.append([box(Vector3(0.02, 0.22, 0.02)), at(Vector3(0.85, 1.2, 0.08), Vector3(0.3, 0, 0)), metal])
			p.append([box(Vector3(0.02, 0.22, 0.02)), at(Vector3(0.85, 1.2, 0.0), Vector3(-0.3, 0, 0)), metal])
		"sniper":
			p.append([box(Vector3(1.0, 0.08, 0.06)), at(Vector3(0.38, 1.3, 0.04)), Color(0.32, 0.26, 0.16)])
			p.append([cyl(0.025, 0.025, 0.6, 6), at(Vector3(1.1, 1.31, 0.04), Vector3(0, 0, PI / 2.0)), metal])
			p.append([cyl(0.04, 0.04, 0.3, 8), at(Vector3(0.42, 1.4, 0.04), Vector3(0, 0, PI / 2.0)), metal])
		"bazooka":
			p.append([cyl(0.09, 0.09, 1.2, 10), at(Vector3(0.25, 1.62, 0.2), Vector3(0, 0, PI / 2.0)), Color(0.27, 0.33, 0.2)])
			p.append([cyl(0.12, 0.09, 0.14, 10), at(Vector3(-0.38, 1.62, 0.2), Vector3(0, 0, PI / 2.0)), metal])
			p.append([cyl(0.11, 0.11, 0.1, 10), at(Vector3(0.88, 1.62, 0.2), Vector3(0, 0, PI / 2.0)), metal])
			p.append([box(Vector3(0.12, 0.14, 0.05)), at(Vector3(0.36, 1.5, 0.2)), metal])
		_:
			p.append([box(Vector3(0.75, 0.08, 0.06)), at(Vector3(0.4, 1.3, 0.04)), metal])
			p.append([box(Vector3(0.06, 0.16, 0.04)), at(Vector3(0.42, 1.2, 0.04), Vector3(0, 0, -0.2)), metal])
			p.append([cyl(0.02, 0.02, 0.25, 6), at(Vector3(0.88, 1.31, 0.04), Vector3(0, 0, PI / 2.0)), metal])
			p.append([box(Vector3(0.2, 0.1, 0.05)), at(Vector3(0.05, 1.27, 0.04)), Color(0.3, 0.24, 0.15)])
	return build(p)


static func soldier_leg(team: int) -> ArrayMesh:
	# Одна нога с ботинком. Начало координат — тазобедренный сустав (нога качается вокруг него).
	var pants := (Color(0.36, 0.42, 0.25) if team == 0 else Color(0.40, 0.40, 0.35)).darkened(0.1)
	var p: Array = []
	p.append([box(Vector3(0.17, 0.46, 0.17)), at(Vector3(0, -0.23, 0)), pants])
	p.append([box(Vector3(0.15, 0.42, 0.15)), at(Vector3(0, -0.66, 0)), pants.darkened(0.08)])
	p.append([box(Vector3(0.16, 0.08, 0.17)), at(Vector3(0.02, -0.46, 0)), pants.darkened(0.25)])
	p.append([box(Vector3(0.28, 0.12, 0.16)), at(Vector3(0.05, -0.89, 0)), Color(0.12, 0.1, 0.08)])
	return build(p)


# ================================================================ танк

static func tank_hull() -> ArrayMesh:
	# Корпус: нижняя часть, наклонный лобовой лист, надгусеничные полки,
	# моторный отсек с решётками, выхлопные трубы, фары, ящики.
	var body := Color(1, 1, 1)
	var shade := Color(0.86, 0.86, 0.86)
	var p: Array = []
	p.append([box(Vector3(6.4, 0.9, 2.3)), at(Vector3(0, 0.85, 0)), shade])
	p.append([box(Vector3(4.2, 0.55, 3.3)), at(Vector3(-1.1, 1.55, 0)), body])
	p.append([box(Vector3(2.3, 0.16, 3.2)), at(Vector3(2.05, 1.45, 0), Vector3(0, 0, -0.32)), body])
	p.append([box(Vector3(0.16, 0.85, 2.3)), at(Vector3(3.25, 0.85, 0), Vector3(0, 0, 0.45)), shade])
	for z in [-1.45, 1.45]:
		p.append([box(Vector3(7.0, 0.08, 0.95)), at(Vector3(0, 1.32, float(z))), body])
		p.append([box(Vector3(6.6, 0.55, 0.05)), at(Vector3(0, 1.05, float(z) * 1.2)), shade])
		p.append([box(Vector3(0.9, 0.35, 0.7)), at(Vector3(-0.4, 1.53, float(z) * 0.95)), shade.darkened(0.2)])
	for x in [-2.0, -2.9]:
		p.append([box(Vector3(0.7, 0.05, 2.2)), at(Vector3(float(x), 1.84, 0)), Color(0.25, 0.25, 0.25)])
		for k in 5:
			p.append([box(Vector3(0.04, 0.06, 2.2)), at(Vector3(float(x) - 0.28 + k * 0.14, 1.87, 0)), Color(0.15, 0.15, 0.15)])
	for z in [-0.7, 0.7]:
		p.append([cyl(0.12, 0.12, 0.5, 8), at(Vector3(-3.3, 1.2, float(z)), Vector3(0, 0, PI / 2.0)), Color(0.2, 0.18, 0.16)])
	for z in [-1.0, 1.0]:
		p.append([sph(0.12, 6), at(Vector3(3.2, 1.35, float(z))), Color(1.0, 0.95, 0.6)])
	p.append([box(Vector3(0.5, 0.25, 1.6)), at(Vector3(2.6, 1.85, 0), Vector3(0, 0, -0.32)), Color(0.22, 0.22, 0.2)])
	return build(p)


static func tank_running_gear() -> ArrayMesh:
	# Гусеницы с траками, опорные катки, ведущее колесо и ленивец — обе стороны.
	var p: Array = []
	for side in [-1.0, 1.0]:
		var z := float(side) * 1.45
		p.append([box(Vector3(6.6, 0.22, 0.75)), at(Vector3(0, 0.11, z)), Color(0.14, 0.14, 0.13)])
		p.append([box(Vector3(6.0, 0.18, 0.75)), at(Vector3(0, 1.15, z)), Color(0.14, 0.14, 0.13)])
		for k in 22:
			p.append([box(Vector3(0.1, 0.05, 0.78)), at(Vector3(-3.1 + k * 0.3, 1.26, z)), Color(0.24, 0.24, 0.22)])
		for k in 6:
			p.append([cyl(0.4, 0.4, 0.5, 12), at(Vector3(-2.4 + k * 0.95, 0.5, z), Vector3(PI / 2.0, 0, 0)), Color(0.22, 0.22, 0.2)])
			p.append([cyl(0.18, 0.18, 0.54, 8), at(Vector3(-2.4 + k * 0.95, 0.5, z), Vector3(PI / 2.0, 0, 0)), Color(0.35, 0.35, 0.32)])
		p.append([cyl(0.5, 0.5, 0.55, 12), at(Vector3(3.15, 0.75, z), Vector3(PI / 2.0, 0, 0)), Color(0.18, 0.18, 0.17)])
		p.append([cyl(0.45, 0.45, 0.55, 12), at(Vector3(-3.2, 0.75, z), Vector3(PI / 2.0, 0, 0)), Color(0.18, 0.18, 0.17)])
		p.append([box(Vector3(0.75, 0.75, 0.75)), at(Vector3(3.3, 0.55, z), Vector3(0, 0, 0.8), Vector3(0.6, 0.6, 1.0)), Color(0.14, 0.14, 0.13)])
		p.append([box(Vector3(0.75, 0.75, 0.75)), at(Vector3(-3.3, 0.55, z), Vector3(0, 0, 0.8), Vector3(0.6, 0.6, 1.0)), Color(0.14, 0.14, 0.13)])
	return build(p)


static func tank_turret() -> ArrayMesh:
	# Башня: литой корпус, скулы, корма-ниша, маска пушки, командирская башенка,
	# люк, зенитный пулемёт, антенна, дымовые гранатомёты.
	var body := Color(1, 1, 1)
	var shade := Color(0.9, 0.9, 0.9)
	var p: Array = []
	p.append([cyl(1.15, 1.5, 0.75, 16), at(Vector3(0, 0.38, 0)), body])
	p.append([box(Vector3(1.2, 0.6, 2.4)), at(Vector3(0.8, 0.34, 0), Vector3(0, 0, -0.12)), shade])
	p.append([box(Vector3(1.1, 0.55, 1.9)), at(Vector3(-1.25, 0.36, 0)), shade])
	p.append([box(Vector3(0.45, 0.6, 0.85)), at(Vector3(1.48, 0.42, 0)), Color(0.8, 0.8, 0.8)])
	p.append([cyl(0.36, 0.38, 0.32, 12), at(Vector3(-0.25, 0.9, 0.45)), shade])
	p.append([cyl(0.33, 0.33, 0.06, 12), at(Vector3(-0.25, 1.08, 0.45)), Color(0.75, 0.75, 0.75)])
	p.append([cyl(0.28, 0.28, 0.08, 12), at(Vector3(-0.1, 0.8, -0.5)), Color(0.75, 0.75, 0.75)])
	p.append([box(Vector3(0.12, 0.18, 0.12)), at(Vector3(-0.25, 1.22, 0.45)), Color(0.15, 0.15, 0.15)])
	p.append([box(Vector3(0.95, 0.07, 0.07)), at(Vector3(0.15, 1.32, 0.45)), Color(0.12, 0.12, 0.12)])
	p.append([box(Vector3(0.18, 0.14, 0.12)), at(Vector3(-0.15, 1.32, 0.45)), Color(0.18, 0.18, 0.18)])
	p.append([cyl(0.02, 0.02, 2.0, 4), at(Vector3(-1.9, 1.6, -0.75)), Color(0.15, 0.15, 0.15)])
	for side in [-1.0, 1.0]:
		for k in 3:
			p.append([cyl(0.07, 0.07, 0.3, 6), at(Vector3(1.0 + k * 0.05, 0.75, float(side) * (0.9 + k * 0.13)), Vector3(0, 0, PI / 2.6)), Color(0.2, 0.2, 0.18)])
	p.append([box(Vector3(0.5, 0.35, 1.6)), at(Vector3(-1.85, 0.4, 0)), Color(0.5, 0.48, 0.4)])
	return build(p)


static func tank_barrel() -> ArrayMesh:
	# Ствол от маски вперёд: теплозащитный кожух, эжектор, дульный тормоз.
	var p: Array = []
	p.append([cyl(0.13, 0.15, 4.6, 10), at(Vector3(2.3, 0, 0), Vector3(0, 0, -PI / 2.0)), Color(0.85, 0.85, 0.85)])
	p.append([cyl(0.2, 0.2, 0.55, 10), at(Vector3(2.7, 0, 0), Vector3(0, 0, -PI / 2.0)), Color(0.7, 0.7, 0.7)])
	p.append([cyl(0.19, 0.19, 0.35, 10), at(Vector3(4.65, 0, 0), Vector3(0, 0, -PI / 2.0)), Color(0.35, 0.35, 0.35)])
	p.append([cyl(0.08, 0.08, 0.05, 8), at(Vector3(4.84, 0, 0), Vector3(0, 0, -PI / 2.0)), Color(0.05, 0.05, 0.05)])
	return build(p)


# ================================================================ дрон

static func drone_body(col: Color, kind: String) -> ArrayMesh:
	# Квадрокоптер: фюзеляж, четыре луча с моторами, шасси, камера на подвесе, огни
	# и «оснастка» по типу дрона (бомба, крест медика, боеголовка, лазер, подарок).
	var dark := Color(0.13, 0.13, 0.14)
	var p: Array = []
	p.append([box(Vector3(0.95, 0.22, 0.5)), at(Vector3(0, 0, 0)), col])
	p.append([sph(0.36, 10), at(Vector3(0.05, 0.1, 0), Vector3.ZERO, Vector3(1.35, 0.45, 0.85)), col.lightened(0.12)])
	p.append([box(Vector3(0.3, 0.12, 0.3)), at(Vector3(-0.2, 0.2, 0)), dark])
	for k in 4:
		var a := PI / 4.0 + k * PI / 2.0
		var tip := Vector3(cos(a), 0, sin(a)) * 0.78
		p.append([box(Vector3(1.0, 0.07, 0.1)), at(tip * 0.5 + Vector3(0, 0.03, 0), Vector3(0, -a, 0)), dark])
		p.append([cyl(0.1, 0.1, 0.16, 10), at(tip + Vector3(0, 0.08, 0)), Color(0.25, 0.25, 0.27)])
		p.append([cyl(0.03, 0.03, 0.06, 6), at(tip + Vector3(0, 0.19, 0)), Color(0.6, 0.6, 0.6)])
	for z in [-0.22, 0.22]:
		p.append([box(Vector3(0.04, 0.3, 0.04)), at(Vector3(0.2, -0.24, float(z)), Vector3(float(z) * 1.5, 0, 0)), dark])
		p.append([box(Vector3(0.04, 0.3, 0.04)), at(Vector3(-0.2, -0.24, float(z)), Vector3(float(z) * 1.5, 0, 0)), dark])
		p.append([box(Vector3(0.6, 0.04, 0.05)), at(Vector3(0, -0.38, float(z) * 1.35)), dark])
	p.append([sph(0.12, 8), at(Vector3(0.38, -0.16, 0)), dark])
	p.append([sph(0.05, 6), at(Vector3(0.48, -0.16, 0)), Color(0.2, 0.45, 0.9)])
	p.append([sph(0.04, 4), at(Vector3(-0.45, 0.0, 0.22)), Color(1.0, 0.15, 0.1)])
	p.append([sph(0.04, 4), at(Vector3(-0.45, 0.0, -0.22)), Color(0.1, 1.0, 0.2)])
	match kind:
		"bomber":
			p.append([cyl(0.1, 0.1, 0.55, 10), at(Vector3(0, -0.3, 0), Vector3(0, 0, PI / 2.0)), Color(0.2, 0.22, 0.18)])
			p.append([cyl(0.0, 0.1, 0.15, 10), at(Vector3(0.35, -0.3, 0), Vector3(0, 0, -PI / 2.0)), Color(0.2, 0.22, 0.18)])
		"medic":
			p.append([box(Vector3(0.36, 0.02, 0.36)), at(Vector3(0, 0.27, 0)), Color.WHITE])
			p.append([box(Vector3(0.26, 0.03, 0.08)), at(Vector3(0, 0.285, 0)), Color(0.85, 0.1, 0.1)])
			p.append([box(Vector3(0.08, 0.03, 0.26)), at(Vector3(0, 0.285, 0)), Color(0.85, 0.1, 0.1)])
		"kamikaze":
			p.append([cyl(0.0, 0.16, 0.45, 10), at(Vector3(0.65, 0, 0), Vector3(0, 0, -PI / 2.0)), Color(0.75, 0.15, 0.1)])
		"laser":
			p.append([cyl(0.08, 0.1, 0.5, 10), at(Vector3(0.3, -0.25, 0), Vector3(0, 0, -PI / 2.0)), Color(0.3, 0.3, 0.35)])
			p.append([sph(0.07, 6), at(Vector3(0.56, -0.25, 0)), Color(0.5, 0.95, 1.0)])
		"santa":
			p.append([box(Vector3(0.36, 0.3, 0.36)), at(Vector3(0, -0.32, 0)), Color(0.85, 0.12, 0.12)])
			p.append([box(Vector3(0.37, 0.31, 0.08)), at(Vector3(0, -0.32, 0)), Color(1.0, 0.85, 0.2)])
			p.append([box(Vector3(0.08, 0.31, 0.37)), at(Vector3(0, -0.32, 0)), Color(1.0, 0.85, 0.2)])
		"scout":
			p.append([cyl(0.015, 0.015, 0.5, 4), at(Vector3(-0.3, 0.45, 0)), dark])
			p.append([sph(0.05, 4), at(Vector3(-0.3, 0.72, 0)), Color(1.0, 0.2, 0.1)])
	return build(p)


static func propeller() -> ArrayMesh:
	# Две лопасти винта.
	var p: Array = []
	p.append([box(Vector3(0.62, 0.015, 0.07)), at(Vector3.ZERO, Vector3(0.15, 0, 0)), Color(0.15, 0.15, 0.16)])
	p.append([box(Vector3(0.07, 0.015, 0.62)), at(Vector3.ZERO, Vector3(0, 0, 0.15)), Color(0.15, 0.15, 0.16)])
	return build(p)


# ================================================================ природа вокруг поля

static func pine() -> ArrayMesh:
	# Ель в снегу: ствол, четыре яруса хвои, снежные шапки.
	var p: Array = []
	p.append([cyl(0.25, 0.35, 2.0, 6), at(Vector3(0, 1.0, 0)), Color(0.35, 0.22, 0.12)])
	for t in 4:
		var w := 2.4 - t * 0.5
		var y := 1.8 + t * 1.5
		p.append([cyl(0.0, w, 2.4, 8), at(Vector3(0, y + 1.2, 0)), Color(0.08, 0.3 + t * 0.04, 0.15)])
		p.append([cyl(0.0, w * 0.55, 0.7, 8), at(Vector3(0, y + 1.9, 0)), Color(0.95, 0.97, 1.0)])
	return build(p)


static func mountain() -> ArrayMesh:
	# Гора со снежной вершиной.
	var p: Array = []
	p.append([cyl(0.0, 1.0, 1.0, 9), at(Vector3(0, 0.5, 0)), Color(0.48, 0.5, 0.56)])
	p.append([cyl(0.0, 0.42, 0.42, 9), at(Vector3(0, 0.79, 0)), Color(0.96, 0.97, 1.0)])
	return build(p)

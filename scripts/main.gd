extends Node2D
## «Окопный фронт» — бой на большой карте.
## Игрок управляет нашей стороной (жёлтые повязки):
##   • нажать на свой танк → выбрать, нажать на карту → танк едет туда;
##   • «В АТАКУ» — вся пехота идёт на врага, «ПЕХОТА СЮДА» — пехота идёт в точку,
##     «В ОКОП» — пехота возвращается в окопы;
##   • «БАЗУКА» — гранатомётчик стреляет ракетой в выбранную точку;
##   • «РАКЕТЫ» — залп ракетной установки (12 ракет) по выбранной точке.
## На нейтральной полосе спрятаны мины: кто наступит — взрыв.
## Карту двигают пальцем, масштаб — щипком двумя пальцами.
## Сашей (танкист) можно управлять напрямую: джойстик и кнопка ОГОНЬ.
## Миссии дают монеты, за монеты покупается прокачка (сохраняется в телефоне).
## Всё рисуется кодом, картинки не нужны.

const WORLD := Vector2(3600, 2000)
const SOLDIERS_PER_TRENCH := 10
const TANKS_PER_SIDE := 5
const TRENCHES := [[300.0, 450.0], [3300.0, 3150.0]]  # [наши], [враги]
const TRENCH_TOP := 300.0
const TRENCH_BOTTOM := 1700.0
const TRENCH_WIDTH := 40.0
const LAUNCHER_POS := [Vector2(150, 1000), Vector2(3450, 1000)]
const GRAD_RELOAD := 20.0
const GRAD_ROCKETS := 12
const BAZOOKA_RELOAD := 5.0
const SOLDIER_RADIUS := 12.0
const TANK_RADIUS := 34.0
const SOLDIER_SPEED := 80.0
const NAV_CELL := 50.0
const SAVE_PATH := "user://save.json"
const MAX_LEVEL := 10

# Первые 8 миссий заданы вручную, остальные 24 строятся в _make_missions().
# Миссии: сколько у врага бойцов и танков, сколько мин, есть ли у врага
# ракетная установка (grad — перезарядка в секундах, 0 — нет), награда в монетах.
const BASE_MISSIONS := [
	{"name": "Первый бой", "soldiers": 10, "tanks": 1, "mines": 15, "grad": 0.0, "snipers": 0, "mg": 0, "bazookas": 1, "wave": 2, "reward": 150},
	{"name": "Болотная засада", "soldiers": 16, "tanks": 2, "mines": 25, "grad": 0.0, "snipers": 1, "mg": 1, "bazookas": 2, "wave": 3, "reward": 200},
	{"name": "Танковый прорыв", "soldiers": 12, "tanks": 5, "mines": 30, "grad": 0.0, "snipers": 1, "mg": 1, "bazookas": 2, "wave": 3, "reward": 250},
	{"name": "Минное поле", "soldiers": 20, "tanks": 3, "mines": 80, "grad": 40.0, "snipers": 1, "mg": 1, "bazookas": 3, "wave": 3, "reward": 300},
	{"name": "Снайперская дуэль", "soldiers": 20, "tanks": 3, "mines": 45, "grad": 35.0, "snipers": 4, "mg": 1, "bazookas": 3, "wave": 3, "reward": 350},
	{"name": "Огненный вал", "soldiers": 20, "tanks": 5, "mines": 45, "grad": 22.0, "snipers": 1, "mg": 2, "bazookas": 3, "wave": 4, "reward": 400},
	{"name": "Последний окоп", "soldiers": 30, "tanks": 6, "mines": 50, "grad": 25.0, "snipers": 2, "mg": 3, "bazookas": 4, "wave": 4, "reward": 500},
	{"name": "Генеральное сражение", "soldiers": 40, "tanks": 8, "mines": 60, "grad": 18.0, "snipers": 3, "mg": 4, "bazookas": 5, "wave": 5, "reward": 700},
]

const EXTRA_MISSION_NAMES := [
	"Ночной штурм", "Переправа", "Высота 112", "Стальной кулак", "Туман над болотом",
	"Железный рубеж", "Котёл", "Контрудар", "Разведка боем", "Огненная дуга",
	"Прорыв обороны", "Танковое кладбище", "Минная западня", "Ракетный дождь", "Северный фланг",
	"Южный фланг", "Штурм окопов", "Броневой вал", "Последний резерв", "Буря",
	"Стальной шторм", "Неприступный рубеж", "Решающий бой", "Победа",
]

# Прокачка за монеты: цена уровня = 100 × (уровень + 1), максимум 10 уровней.
const UPGRADES := [
	{"id": "hp", "name": "Здоровье бойцов", "desc": "+20% за уровень"},
	{"id": "dmg", "name": "Урон бойцов", "desc": "+15% за уровень"},
	{"id": "rate", "name": "Скорострельность", "desc": "+8% за уровень"},
	{"id": "speed", "name": "Скорость пехоты", "desc": "+6% за уровень"},
	{"id": "heal", "name": "Аптечки доктора", "desc": "+30% лечения за уровень"},
	{"id": "tank", "name": "Броня танков", "desc": "+20% за уровень"},
	{"id": "tank_dmg", "name": "Урон танков", "desc": "+15% за уровень"},
	{"id": "tank_reload", "name": "Перезарядка танков", "desc": "−6% за уровень"},
	{"id": "tank_speed", "name": "Скорость танков", "desc": "+6% за уровень"},
	{"id": "sasha", "name": "Броня танка Саши", "desc": "+25% за уровень"},
	{"id": "bazooka", "name": "Урон базуки", "desc": "+20% за уровень"},
	{"id": "grad", "name": "Перезарядка ракет", "desc": "−6% за уровень"},
	{"id": "grad_power", "name": "Сила ракетного залпа", "desc": "+15% за уровень"},
	{"id": "mines", "name": "Сапёры", "desc": "−7% мин на поле за уровень"},
	{"id": "coins", "name": "Трофеи", "desc": "+10% монет за бой за уровень"},
]

const COL_GROUND := Color(0.42, 0.33, 0.22)
const COL_SWAMP := Color(0.25, 0.30, 0.17)
const COL_SWAMP_WATER := Color(0.19, 0.25, 0.20)
const COL_REED := Color(0.45, 0.50, 0.25)
const COL_TRENCH := Color(0.22, 0.16, 0.10)
const COL_TRENCH_EDGE := Color(0.34, 0.26, 0.17)
const COL_SANDBAG := Color(0.62, 0.55, 0.40)
const COL_CRATER := Color(0.27, 0.21, 0.14)
const COL_UNIFORM := Color(0.36, 0.40, 0.25)
const COL_VEST := Color(0.27, 0.31, 0.19)
const COL_PACK := Color(0.30, 0.27, 0.18)
const COL_HELMET := Color(0.29, 0.33, 0.21)
const COL_HELMET_RIM := Color(0.20, 0.23, 0.14)
const COL_GUN := Color(0.12, 0.12, 0.12)
const COL_TUBE := Color(0.24, 0.30, 0.18)
const COL_DEAD := Color(0.22, 0.20, 0.14)
const COL_TEAM := [Color(1.0, 0.8, 0.2), Color(0.85, 0.2, 0.2)]
const COL_TANK := Color(0.33, 0.38, 0.24)
const COL_TANK_LIGHT := Color(0.39, 0.44, 0.28)
const COL_TANK_DARK := Color(0.20, 0.23, 0.15)
const COL_TRACK := Color(0.15, 0.15, 0.13)
const COL_WRECK := Color(0.16, 0.15, 0.13)

var world_size := WORLD
var missions: Array = []
var upgrades := UPGRADES
var max_level := MAX_LEVEL

var cam: Camera2D
var hud
var rng := RandomNumberGenerator.new()
var astar := AStarGrid2D.new()
var smoke := false
var smoke_steps: Dictionary = {}

var ground_spots: Array = []
var swamp_groups: Array = []
var swamp_blobs: Array = []
var reeds: Array = []
var mines: Array = []
var craters: Array = []

var soldiers: Array = []
var tanks: Array = []
var units: Array = []
var shots: Array = []
var booms: Array = []
var flashes: Array = []
var grad_queue: Array = []
var grad_cd: Array = [0.0, 25.0]
var enemy_wave_t := 8.0

var winner := -1
var end_timer := 0.0
var battles := 0
var battle_time := 0.0
var t_total := 0.0

var mode := ""  # "", "squad", "bazooka", "grad"
var selected: Dictionary = {}
var message := ""
var message_t := 0.0

var touches: Dictionary = {}
var drag_moved := false
var pinch_dist := 0.0
var press_pos := Vector2.ZERO

var menu
var in_battle := false
var mission_idx := 0
var cfg: Dictionary = {}
var save_data: Dictionary = {}
var battle_coins := 0
var result_text := ""

# Прямое управление танком Саши.
var drive := false
var driven: Dictionary = {}
var joy := Vector2.ZERO
var joy_index := -1
var aim_point := Vector2.ZERO
var aim_t := 0.0
var fire_pending := false


func _ready() -> void:
	smoke = "--smoke" in OS.get_cmdline_user_args()
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = preload("res://scripts/hud.gd").new()
	hud.main = self
	layer.add_child(hud)
	_make_missions()
	_load_save()
	var menu_layer := CanvasLayer.new()
	menu_layer.layer = 2
	add_child(menu_layer)
	menu = preload("res://scripts/menu.gd").new()
	menu.main = self
	menu_layer.add_child(menu)
	_make_ground()
	if smoke:
		save_data = _new_save()
		save_data["coins"] = 5000
		for u in UPGRADES:
			buy_upgrade(u["id"])
		buy_upgrade("hp")
		print("SMOKE: прокачка ", save_data["up"], " монет ", save_data["coins"])
		menu.open_current()
		menu._turn("m", 3)
		menu._turn("u", 2)
		menu._turn("u", -1)
		print("SMOKE: меню ок, миссий ", missions.size(), ", прокачек ", UPGRADES.size())
		start_mission(0)
	else:
		go_menu()


# ================================================================ сохранение, меню, миссии, прокачка

func _make_missions() -> void:
	missions = BASE_MISSIONS.duplicate(true)
	for k in range(1, EXTRA_MISSION_NAMES.size() + 1):
		missions.append({
			"name": EXTRA_MISSION_NAMES[k - 1],
			"soldiers": mini(50, 24 + k),
			"tanks": mini(12, 5 + k / 3),
			"mines": mini(120, 50 + 3 * k),
			"grad": maxf(10.0, 22.0 - k * 0.5),
			"snipers": 2 + k / 5,
			"mg": 3 + k / 5,
			"bazookas": 4 + k / 4,
			"wave": mini(8, 4 + k / 4),
			"reward": 700 + 60 * k,
		})


# Насколько вражеские танки сильнее наших базовых: растёт с каждой миссией.
func enemy_tank_hp_k(i: int) -> float:
	return 1.3 + 0.06 * i


func enemy_tank_dmg_k(i: int) -> float:
	return 1.2 + 0.04 * i


func _new_save() -> Dictionary:
	var up := {}
	for u in UPGRADES:
		up[u["id"]] = 0
	return {"coins": 0, "up": up, "done": {}}


func _load_save() -> void:
	save_data = _new_save()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary):
		return
	save_data["coins"] = int(d.get("coins", 0))
	var up_in = d.get("up", {})
	if up_in is Dictionary:
		for u in UPGRADES:
			save_data["up"][u["id"]] = clampi(int(up_in.get(u["id"], 0)), 0, MAX_LEVEL)
	var done_in = d.get("done", {})
	if done_in is Dictionary:
		for k in done_in.keys():
			save_data["done"][str(k)] = true


func write_save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(save_data))


func coins() -> int:
	return int(save_data["coins"])


func level(id: String) -> int:
	return int(save_data["up"].get(id, 0))


func upgrade_cost(id: String) -> int:
	return 100 * (level(id) + 1)


func buy_upgrade(id: String) -> bool:
	if level(id) >= MAX_LEVEL or coins() < upgrade_cost(id):
		return false
	save_data["coins"] = coins() - upgrade_cost(id)
	save_data["up"][id] = level(id) + 1
	write_save()
	return true


func mission_done(i: int) -> bool:
	return save_data["done"].has(str(i))


func mission_open(i: int) -> bool:
	return i == 0 or mission_done(i - 1)


func start_mission(i: int) -> void:
	mission_idx = clampi(i, 0, missions.size() - 1)
	cfg = missions[mission_idx]
	in_battle = true
	menu.visible = false
	hud.visible = true
	_start_battle()


func retry() -> void:
	start_mission(mission_idx)


func go_menu() -> void:
	in_battle = false
	drive = false
	driven = {}
	hud.visible = false
	menu.visible = true
	menu.open_current()
	menu.rebuild()


# ================================================================ подготовка

func _make_ground() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in 320:
		ground_spots.append({
			"p": Vector2(r.randf_range(0, WORLD.x), r.randf_range(0, WORLD.y)),
			"r": r.randf_range(20.0, 70.0),
			"c": COL_GROUND.darkened(r.randf_range(-0.08, 0.12)),
		})
	for i in 16:
		var c := Vector2(r.randf_range(750.0, 2850.0), r.randf_range(250.0, 1750.0))
		var group: Array = []
		for j in 5:
			var bp := c + Vector2(r.randf_range(-90.0, 90.0), r.randf_range(-50.0, 50.0))
			var br := r.randf_range(40.0, 90.0)
			var blob := {"p": bp, "r": br}
			group.append(blob)
			swamp_blobs.append(blob)
			for k in 4:
				var a := r.randf_range(0, TAU)
				reeds.append(bp + Vector2.from_angle(a) * br * r.randf_range(0.6, 0.95))
		swamp_groups.append(group)
	_build_nav()


func _start_battle() -> void:
	if smoke:
		rng.seed = 1 + battles
	else:
		rng.randomize()
	soldiers.clear()
	tanks.clear()
	shots.clear()
	booms.clear()
	flashes.clear()
	craters.clear()
	grad_queue.clear()
	mines.clear()
	smoke_steps.clear()
	winner = -1
	end_timer = 0.0
	battle_time = 0.0
	battle_coins = 0
	result_text = ""
	enemy_wave_t = 8.0
	mode = ""
	selected = {}
	message_t = 0.0
	drive = false
	driven = {}
	joy = Vector2.ZERO
	joy_index = -1
	fire_pending = false
	aim_t = 0.0
	touches.clear()
	var enemy_grad := float(cfg.get("grad", 0.0))
	grad_cd = [0.0, enemy_grad if enemy_grad > 0.0 else INF]

	var hp_k := 1.0 + 0.2 * level("hp")
	var dmg_k := 1.0 + 0.15 * level("dmg")
	var tank_hp_k := 1.0 + 0.2 * level("tank")
	var tank_dmg_k := 1.0 + 0.15 * level("tank_dmg")

	# Наши: 20 бойцов (по 10 в окопе) и 5 танков.
	var step := (TRENCH_BOTTOM - TRENCH_TOP) / SOLDIERS_PER_TRENCH
	for x in TRENCHES[0]:
		for i in SOLDIERS_PER_TRENCH:
			soldiers.append(_make_soldier(Vector2(x, TRENCH_TOP + step * (i + 0.5)), 0))
	# Наши солдаты — индексы 0..19 (0..9 — окоп x=300, 10..19 — окоп x=450).
	_set_kind(soldiers[3], "sniper", "Артём")
	_set_kind(soldiers[14], "mg", "Максим")
	_set_kind(soldiers[16], "medic", "Андрей")
	for i in [6, 11, 18]:
		_set_kind(soldiers[i], "bazooka", "")
	for s in soldiers:
		s["hp"] = float(s["hp"]) * hp_k
		s["max_hp"] = float(s["max_hp"]) * hp_k
		s["dmg"] = float(s["dmg"]) * dmg_k
		s["rate"] = float(s["rate"]) / (1.0 + 0.08 * level("rate"))
		s["spd"] = float(s["spd"]) * (1.0 + 0.06 * level("speed"))

	# Враги: количество из миссии, делим на два окопа.
	var n_enemy := int(cfg.get("soldiers", 20))
	var first_half := int(ceil(n_enemy / 2.0))
	var enemy_list: Array = []
	for ti in 2:
		var cnt := first_half if ti == 0 else n_enemy - first_half
		if cnt <= 0:
			continue
		var x: float = TRENCHES[1][ti]
		var st := (TRENCH_BOTTOM - TRENCH_TOP) / cnt
		for i in cnt:
			var s := _make_soldier(Vector2(x, TRENCH_TOP + st * (i + 0.5)), 1)
			soldiers.append(s)
			enemy_list.append(s)
	var pool := enemy_list.duplicate()
	pool.shuffle()
	var kinds: Array = []
	for i in int(cfg.get("snipers", 0)):
		kinds.append("sniper")
	for i in int(cfg.get("mg", 0)):
		kinds.append("mg")
	for i in int(cfg.get("bazookas", 0)):
		kinds.append("bazooka")
	kinds.append("medic")
	for i in mini(kinds.size(), pool.size()):
		_set_kind(pool[i], kinds[i], "")

	for team in 2:
		var n_tanks := TANKS_PER_SIDE if team == 0 else int(cfg.get("tanks", 5))
		for i in n_tanks:
			var tx := 650.0 if team == 0 else 2950.0
			var a := 0.0 if team == 0 else PI
			var hp := 300.0 * (tank_hp_k if team == 0 else enemy_tank_hp_k(mission_idx))
			tanks.append({
				"pos": Vector2(tx, TRENCH_TOP + (TRENCH_BOTTOM - TRENCH_TOP) * (i + 0.5) / n_tanks),
				"team": team,
				"tank": true,
				"hp": hp,
				"max_hp": hp,
				"dmg": 65.0 * (tank_dmg_k if team == 0 else enemy_tank_dmg_k(mission_idx)),
				"spd_k": (1.0 + 0.06 * level("tank_speed")) if team == 0 else 1.0,
				"reload_k": (1.0 - 0.06 * level("tank_reload")) if team == 0 else maxf(0.6, 1.0 - 0.012 * mission_idx),
				"cd": rng.randf_range(1.0, 3.0),
				"mg_cd": 0.0,
				"alive": true,
				"hero": "",
				"state": "tank",
				"has_goal": false,
				"goal": Vector2.ZERO,
				"path": PackedVector2Array(),
				"pi": 0,
				"manual": false,
				"hold_t": 0.0,
				"replan_t": 0.0,
				"ang": a,
				"tur": a,
			})
	var sasha: Dictionary = tanks[2]
	sasha["hero"] = "Саша"
	var sasha_k := tank_hp_k * (1.0 + 0.25 * level("sasha"))
	sasha["hp"] = 450.0 * sasha_k
	sasha["max_hp"] = 450.0 * sasha_k
	units = soldiers + tanks

	var n_mines := int(round(int(cfg.get("mines", 45)) * maxf(0.2, 1.0 - 0.07 * level("mines"))))
	for i in n_mines:
		mines.append({
			"pos": Vector2(rng.randf_range(800.0, 2800.0), rng.randf_range(260.0, 1740.0)),
			"alive": true,
		})

	cam.zoom = Vector2.ONE * 0.6
	cam.position = Vector2(1000, 1000)
	_say("Миссия %d: %s" % [mission_idx + 1, cfg.get("name", "")])


func grad_reload() -> float:
	return GRAD_RELOAD * (1.0 - 0.06 * level("grad"))


func _make_soldier(p: Vector2, team: int) -> Dictionary:
	return {
		"pos": p,
		"home": p,
		"goal": p,
		"team": team,
		"tank": false,
		"hp": 100.0,
		"max_hp": 100.0,
		"cd": rng.randf_range(0.5, 2.5),
		"bz_cd": rng.randf_range(1.0, 3.0),
		"alive": true,
		"state": "trench",
		"hero": "",
		"kind": "rifle",
		"range": 450.0,
		"dmg": 10.0,
		"rate": 1.3,
		"spread": 0.10,
		"ang": 0.0 if team == 0 else PI,
		# Чтобы бойцы шли вразнобой: своя скорость, своё покачивание,
		# своя задержка старта и своё место в цепи.
		"spd": rng.randf_range(0.8, 1.25),
		"phase": rng.randf_range(0.0, TAU),
		"delay": 0.0,
		"off": Vector2(rng.randf_range(-70.0, 70.0), rng.randf_range(-90.0, 90.0)),
		"stop": rng.randf_range(160.0, 280.0),
	}


func _set_kind(s: Dictionary, kind: String, hero_name: String) -> void:
	s["kind"] = kind
	s["hero"] = hero_name
	if hero_name != "":
		s["hp"] = 160.0
		s["max_hp"] = 160.0
	match kind:
		"mg":
			s["rate"] = 0.2
			s["dmg"] = 7.0
			s["spread"] = 0.16
		"sniper":
			s["rate"] = 2.4
			s["dmg"] = 75.0
			s["range"] = 1000.0
			s["spread"] = 0.01
		"medic":
			s["rate"] = 0.55
			s["dmg"] = 9.0


# ================================================================ кадр

func _process(delta: float) -> void:
	var dt := 0.05 if smoke else minf(delta, 0.05)
	t_total += dt
	if not in_battle:
		queue_redraw()
		return
	if smoke:
		_smoke_script()
	if winner == -1:
		battle_time += dt
		aim_t -= dt
		_enemy_ai(dt)
		_update_soldiers(dt)
		_update_tanks(dt)
		_update_grad(dt)
		_check_mines()
	_update_shots(dt)
	_update_fx(dt)
	if winner == -1:
		_check_winner()
	else:
		end_timer += dt
		if smoke and end_timer > 3.0:
			battles += 1
			start_mission(missions.size() - 1 if mission_idx == 0 else 0)
	if message_t > 0.0:
		message_t -= dt
	if drive and not driven.is_empty():
		var dp: Vector2 = driven["pos"]
		cam.position = cam.position.lerp(dp, minf(1.0, 4.0 * dt))
	_clamp_camera()
	queue_redraw()
	hud.queue_redraw()


func _smoke_script() -> void:
	# Автопроверка на GitHub: нажимаем все кнопки по очереди.
	var plan := [
		[1.0, "tank"], [2.0, "squad"], [3.0, "grad"], [4.0, "bazooka"],
		[5.0, "drive"], [6.0, "fire"], [7.0, "tapfire"], [9.0, "undrive"],
		[10.0, "attack"], [14.0, "return"], [16.0, "attack"], [30.0, "grad"],
	]
	for p in plan:
		var key := "%s_%s" % [p[0], p[1]]
		if battle_time < float(p[0]) or smoke_steps.has(key):
			continue
		smoke_steps[key] = true
		match String(p[1]):
			"tank":
				_tap_world(tanks[0]["pos"])
				_tap_world(Vector2(1800, 600))
			"squad":
				set_mode("squad")
				_tap_world(Vector2(1200, 1000))
			"grad":
				set_mode("grad")
				_tap_world(Vector2(3200, 1000))
			"bazooka":
				set_mode("bazooka")
				_tap_world(Vector2(2500, 1000))
			"drive":
				toggle_drive()
				joy = Vector2(0.9, -0.3)
			"fire":
				sasha_fire()
			"tapfire":
				_tap_world(Vector2(2000, 900))
			"undrive":
				joy = Vector2.ZERO
				toggle_drive()
			"attack":
				order_attack()
			"return":
				order_return()
		print("SMOKE: шаг ", key)


# ================================================================ команды игрока

func set_mode(m: String) -> void:
	if winner != -1:
		return
	if m == "grad" and float(grad_cd[0]) > 0.0:
		_say("Ракеты перезаряжаются: %d с" % ceili(float(grad_cd[0])))
		return
	mode = "" if mode == m else m
	selected = {}


func order_attack() -> void:
	if winner != -1:
		return
	mode = ""
	for s in soldiers:
		if s["alive"] and s["team"] == 0 and s["kind"] != "sniper":
			s["state"] = "attack"
			s["delay"] = rng.randf_range(0.0, 1.5)
	_say("Пехота, в атаку!")


func order_return() -> void:
	if winner != -1:
		return
	mode = ""
	for s in soldiers:
		if s["alive"] and s["team"] == 0 and s["state"] != "trench":
			s["goal"] = s["home"]
			s["state"] = "return"
			s["delay"] = rng.randf_range(0.0, 0.8)
	_say("Все в окопы!")


func order_squad_to(p: Vector2) -> void:
	var squad: Array = []
	for s in soldiers:
		if s["alive"] and s["team"] == 0 and s["kind"] != "sniper":
			squad.append(s)
	var n := squad.size()
	for i in n:
		var g := p + Vector2(rng.randf_range(-70.0, 70.0), (i - (n - 1) / 2.0) * 38.0 + rng.randf_range(-15.0, 15.0))
		squad[i]["goal"] = g.clamp(Vector2(30, 30), WORLD - Vector2(30, 30))
		squad[i]["state"] = "move"
		squad[i]["delay"] = rng.randf_range(0.0, 1.2)
	_say("Пехота выдвигается")


func toggle_drive() -> void:
	if winner != -1:
		return
	if drive:
		drive = false
		driven = {}
		joy = Vector2.ZERO
		joy_index = -1
		_say("Командование войсками")
		return
	for t in tanks:
		if t["alive"] and t["team"] == 0 and t["hero"] == "Саша":
			drive = true
			driven = t
			t["has_goal"] = false
			selected = {}
			mode = ""
			cam.zoom = Vector2.ONE * 0.75
			_say("Ты ведёшь танк Саши!")
			return
	_say("Танк Саши подбит")


func sasha_fire() -> void:
	if drive and not driven.is_empty():
		fire_pending = true


func get_hint() -> String:
	if drive:
		return "Джойстик — ехать, ОГОНЬ — выстрел, нажми на врага — прицелиться и выстрелить"
	match mode:
		"squad":
			return "Нажми на карту — куда идти пехоте"
		"bazooka":
			return "Нажми на цель — выстрел из базуки"
		"grad":
			return "Нажми на карту — куда ударить ракетами"
	if not selected.is_empty():
		return "Танк выбран: нажми, куда ехать. Нажми на танк ещё раз — отменить"
	return "Нажми на свой танк, чтобы управлять. Карта — пальцем, масштаб — двумя пальцами"


func get_view_rect() -> Rect2:
	var half := get_viewport_rect().size * 0.5 / cam.zoom.x
	return Rect2(cam.position - half, half * 2.0)


func _tap_world(p: Vector2) -> void:
	if drive:
		aim_point = p
		aim_t = 2.5
		fire_pending = true
		return
	match mode:
		"squad":
			mode = ""
			order_squad_to(p)
			return
		"bazooka":
			mode = ""
			_player_bazooka(p)
			return
		"grad":
			mode = ""
			if _fire_grad(0, p):
				_say("Ракетный залп!")
			return
	var tol := 60.0 / cam.zoom.x
	for t in tanks:
		if t["alive"] and t["team"] == 0 and p.distance_to(t["pos"]) < tol:
			if is_same(t, selected):
				selected = {}
			else:
				selected = t
			return
	if not selected.is_empty():
		selected["manual"] = true
		selected["hold_t"] = 10.0
		_plan_path(selected, p.clamp(Vector2(40, 40), WORLD - Vector2(40, 40)))


func _player_bazooka(p: Vector2) -> void:
	var best: Dictionary = {}
	var best_d := INF
	var has_bz := false
	for s in soldiers:
		if not s["alive"] or s["team"] != 0 or s["kind"] != "bazooka":
			continue
		has_bz = true
		if float(s["bz_cd"]) > 0.0:
			continue
		var d := p.distance_to(s["pos"])
		if d < best_d:
			best_d = d
			best = s
	if best.is_empty():
		_say("Базуки перезаряжаются" if has_bz else "Гранатомётчиков не осталось")
		return
	_fire_rocket(best, p)


func _say(text: String) -> void:
	message = text
	message_t = 2.5


# ================================================================ ввод

func _unhandled_input(event: InputEvent) -> void:
	if not in_battle:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.index == joy_index and not st.pressed:
			joy_index = -1
			joy = Vector2.ZERO
			return
		if st.pressed and drive and winner == -1:
			if joy_index == -1 and hud.joy_hit(st.position):
				joy_index = st.index
				_joy_update(st.position)
				return
			if hud.fire_hit(st.position):
				sasha_fire()
				return
		if st.pressed:
			if touches.is_empty() and hud.is_over_ui(st.position):
				return
			touches[st.index] = st.position
			if touches.size() == 1:
				press_pos = st.position
				drag_moved = false
			elif touches.size() == 2:
				pinch_dist = _pinch_distance()
				drag_moved = true
		elif touches.has(st.index):
			touches.erase(st.index)
			if touches.is_empty() and not drag_moved:
				_on_tap(st.position)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == joy_index:
			_joy_update(sd.position)
			return
		if not touches.has(sd.index):
			return
		touches[sd.index] = sd.position
		if touches.size() == 1:
			if sd.position.distance_to(press_pos) > 14.0:
				drag_moved = true
			if drag_moved and not drive:
				cam.position -= sd.relative / cam.zoom.x
		else:
			var nd := _pinch_distance()
			if pinch_dist > 0.0:
				_zoom_by(nd / pinch_dist)
			pinch_dist = nd
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.1)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1.0 / 1.1)


func _joy_update(pos: Vector2) -> void:
	var c: Vector2 = hud.joy_center()
	var v := (pos - c) / float(hud.joy_radius())
	joy = v.limit_length(1.0)


func _pinch_distance() -> float:
	var vals := touches.values()
	if vals.size() < 2:
		return 0.0
	var a: Vector2 = vals[0]
	var b: Vector2 = vals[1]
	return a.distance_to(b)


func _zoom_by(f: float) -> void:
	cam.zoom = Vector2.ONE * clampf(cam.zoom.x * f, 0.3, 1.6)


func _on_tap(screen_pos: Vector2) -> void:
	if winner != -1:
		return
	if hud.minimap_hit(screen_pos):
		cam.position = hud.minimap_to_world(screen_pos)
		return
	var world: Vector2 = get_canvas_transform().affine_inverse() * screen_pos
	_tap_world(world)


func _clamp_camera() -> void:
	var half := get_viewport_rect().size * 0.5 / cam.zoom.x
	var p := cam.position
	p.x = WORLD.x / 2.0 if half.x * 2.0 >= WORLD.x else clampf(p.x, half.x, WORLD.x - half.x)
	p.y = WORLD.y / 2.0 if half.y * 2.0 >= WORLD.y else clampf(p.y, half.y, WORLD.y - half.y)
	cam.position = p


# ================================================================ ИИ и движение

func _enemy_ai(dt: float) -> void:
	enemy_wave_t -= dt
	if enemy_wave_t > 0.0:
		return
	enemy_wave_t = rng.randf_range(8.0, 11.0)
	var pool: Array = []
	for s in soldiers:
		if s["alive"] and s["team"] == 1 and s["state"] == "trench" and s["kind"] != "sniper" and s["kind"] != "mg":
			pool.append(s)
	pool.shuffle()
	var n := int(cfg.get("wave", 3)) if battle_time < 120.0 else pool.size()
	for i in mini(n, pool.size()):
		pool[i]["state"] = "attack"
		pool[i]["delay"] = rng.randf_range(0.0, 1.5)


func _update_soldiers(dt: float) -> void:
	for s in soldiers:
		if not s["alive"]:
			continue
		var pos: Vector2 = s["pos"]
		var team: int = s["team"]
		var state: String = s["state"]
		var kind: String = s["kind"]
		var target: Dictionary = _nearest_enemy(pos, team, float(s["range"]), false)
		var move_to := pos
		var moving := false
		if state == "move" or state == "return":
			move_to = s["goal"]
			moving = true
		elif state == "attack":
			var far: Dictionary = _nearest_enemy(pos, team, INF, false)
			if not far.is_empty():
				var fp: Vector2 = far["pos"]
				if pos.distance_to(fp) > float(s["stop"]):
					var off: Vector2 = s["off"]
					move_to = fp + off
					moving = true
		if moving and float(s["delay"]) > 0.0:
			s["delay"] = float(s["delay"]) - dt
			moving = false
		if moving:
			var speed := SOLDIER_SPEED * float(s["spd"]) * (0.45 if _in_swamp(pos) else 1.0)
			var d := move_to - pos
			var dist := d.length()
			if dist <= speed * dt + 1.0:
				pos = move_to
				if state == "move":
					s["state"] = "hold"
				elif state == "return":
					s["state"] = "trench"
			else:
				# Каждый боец немного виляет по-своему — цепь идёт вразнобой.
				var wob := sin(battle_time * 2.2 + float(s["phase"])) * 0.45 if dist > 60.0 else 0.0
				var dir := (d / dist).rotated(wob)
				pos += dir * speed * dt
				s["ang"] = dir.angle()
			pos = pos.clamp(Vector2(20, 20), WORLD - Vector2(20, 20))
			s["pos"] = pos
		if kind == "medic":
			_heal_around(pos, team, dt)
		if kind == "bazooka":
			s["bz_cd"] = float(s["bz_cd"]) - dt
			var armor: Dictionary = _nearest_enemy(pos, team, 600.0, true)
			if not armor.is_empty() and float(s["bz_cd"]) <= 0.0:
				_fire_rocket(s, armor["pos"])
				continue
		s["cd"] = float(s["cd"]) - dt
		if target.is_empty():
			continue
		var tp: Vector2 = target["pos"]
		if not moving:
			s["ang"] = (tp - pos).angle()
		if float(s["cd"]) <= 0.0:
			s["cd"] = float(s["rate"]) * rng.randf_range(0.8, 1.2)
			var muzzle := pos + Vector2.from_angle(float(s["ang"])) * 22.0
			_spawn_shot(muzzle, tp, team, float(s["dmg"]), float(s["spread"]), 900.0, "bullet")
			_flash(muzzle, 5.0)


func _update_tanks(dt: float) -> void:
	for t in tanks:
		if not t["alive"]:
			continue
		if is_same(t, driven):
			_update_driven(t, dt)
			continue
		var pos: Vector2 = t["pos"]
		var team: int = t["team"]
		# Приказ игрока главнее. Доехал — постоит немного и снова воюет сам.
		if t["manual"] and not t["has_goal"]:
			t["hold_t"] = float(t["hold_t"]) - dt
			if float(t["hold_t"]) <= 0.0:
				t["manual"] = false
		if not t["manual"]:
			_tank_ai(t, dt)
		if t["has_goal"]:
			_follow_path(t, dt)
			pos = t["pos"]
		t["cd"] = float(t["cd"]) - dt
		t["mg_cd"] = float(t["mg_cd"]) - dt
		var target: Dictionary = _nearest_enemy(pos, team, 600.0, false)
		if target.is_empty():
			continue
		var tp: Vector2 = target["pos"]
		var want_t := (tp - pos).angle()
		t["tur"] = rotate_toward(float(t["tur"]), want_t, 2.5 * dt)
		var aimed := absf(angle_difference(float(t["tur"]), want_t)) < 0.15
		if aimed and float(t["cd"]) <= 0.0:
			t["cd"] = rng.randf_range(2.3, 3.2) * float(t["reload_k"])
			var muzzle := pos + Vector2.from_angle(float(t["tur"])) * 66.0
			_spawn_shot(muzzle, tp, team, float(t["dmg"]), 0.04, 800.0, "shell")
			_flash(muzzle, 14.0)
		if not target["tank"] and float(t["mg_cd"]) <= 0.0 and pos.distance_to(tp) < 450.0:
			t["mg_cd"] = 0.25
			_spawn_shot(pos, tp, team, 6.0, 0.12, 900.0, "bullet")


func _tank_ai(t: Dictionary, dt: float) -> void:
	# Танк сам едет к ближайшему врагу и останавливается на дистанции стрельбы.
	var pos: Vector2 = t["pos"]
	var near: Dictionary = _nearest_enemy(pos, int(t["team"]), INF, false)
	if near.is_empty():
		t["has_goal"] = false
		return
	var np: Vector2 = near["pos"]
	if pos.distance_to(np) <= 380.0:
		t["has_goal"] = false
		return
	t["replan_t"] = float(t["replan_t"]) - dt
	var old_goal: Vector2 = t["goal"]
	if not t["has_goal"] or float(t["replan_t"]) <= 0.0 or old_goal.distance_to(np) > 150.0:
		t["replan_t"] = rng.randf_range(1.5, 2.5)
		_plan_path(t, np)


# ================================================================ объезд болот

func _build_nav() -> void:
	# Карта делится на клетки 50×50. Клетки в болоте (с запасом под ширину танка)
	# закрыты, и маршрут танка прокладывается только по сухой земле.
	astar.region = Rect2i(0, 0, int(WORLD.x / NAV_CELL), int(WORLD.y / NAV_CELL))
	astar.cell_size = Vector2(NAV_CELL, NAV_CELL)
	astar.offset = Vector2(NAV_CELL, NAV_CELL) * 0.5
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for x in astar.region.size.x:
		for y in astar.region.size.y:
			var c := (Vector2(x, y) + Vector2(0.5, 0.5)) * NAV_CELL
			for b in swamp_blobs:
				if c.distance_to(b["p"]) < float(b["r"]) + 38.0:
					astar.set_point_solid(Vector2i(x, y), true)
					break


func _nav_cell(p: Vector2) -> Vector2i:
	var size := astar.region.size
	return Vector2i(clampi(int(p.x / NAV_CELL), 0, size.x - 1), clampi(int(p.y / NAV_CELL), 0, size.y - 1))


func _free_cell(c: Vector2i) -> Vector2i:
	if not astar.is_point_solid(c):
		return c
	var size := astar.region.size
	for r in range(1, 12):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
					continue
				if astar.is_point_solid(n):
					continue
				var d := Vector2(dx, dy).length()
				if d < best_d:
					best_d = d
					best = n
		if best.x >= 0:
			return best
	return c


func _plan_path(t: Dictionary, goal: Vector2) -> void:
	var pos: Vector2 = t["pos"]
	var from := _free_cell(_nav_cell(pos))
	var to_cell := _nav_cell(goal)
	var goal_dry := not astar.is_point_solid(to_cell)
	var to := _free_cell(to_cell)
	var path := astar.get_point_path(from, to)
	if path.is_empty():
		path = PackedVector2Array([goal])
	elif goal_dry:
		path[path.size() - 1] = goal
	t["goal"] = goal
	t["path"] = path
	t["pi"] = 1 if path.size() > 1 else 0
	t["has_goal"] = true


func _follow_path(t: Dictionary, dt: float) -> void:
	var path: PackedVector2Array = t["path"]
	var pi: int = t["pi"]
	var pos: Vector2 = t["pos"]
	var speed := 55.0 * float(t["spd_k"]) * (0.35 if _in_swamp(pos) else 1.0)
	# Пропускаем точки, которые уже рядом.
	while pi < path.size() - 1 and pos.distance_to(path[pi]) < 35.0:
		pi += 1
	t["pi"] = pi
	if pi >= path.size():
		t["has_goal"] = false
		return
	var wp := path[pi]
	var d := wp - pos
	if pi == path.size() - 1 and d.length() <= speed * dt + 1.0:
		t["pos"] = wp
		t["has_goal"] = false
		return
	var want := d.angle()
	t["ang"] = rotate_toward(float(t["ang"]), want, 1.8 * dt)
	if absf(angle_difference(float(t["ang"]), want)) < 0.6:
		pos += Vector2.from_angle(float(t["ang"])) * speed * dt
	t["pos"] = pos.clamp(Vector2(40, 40), WORLD - Vector2(40, 40))


func _update_driven(t: Dictionary, dt: float) -> void:
	# Танк Саши под управлением игрока.
	var pos: Vector2 = t["pos"]
	if joy.length() > 0.15:
		var want := joy.angle()
		t["ang"] = rotate_toward(float(t["ang"]), want, 2.4 * dt)
		if absf(angle_difference(float(t["ang"]), want)) < 0.9:
			var speed := 65.0 * float(t["spd_k"]) * minf(1.0, joy.length()) * (0.4 if _in_swamp(pos) else 1.0)
			pos += Vector2.from_angle(float(t["ang"])) * speed * dt
	pos = pos.clamp(Vector2(40, 40), WORLD - Vector2(40, 40))
	t["pos"] = pos
	t["cd"] = float(t["cd"]) - dt
	t["mg_cd"] = float(t["mg_cd"]) - dt
	var has_aim := false
	var aim := Vector2.ZERO
	if aim_t > 0.0:
		aim = aim_point
		has_aim = true
	else:
		var target: Dictionary = _nearest_enemy(pos, 0, 650.0, false)
		if not target.is_empty():
			aim = target["pos"]
			has_aim = true
			# Пулемёт Саши сам бьёт по пехоте рядом.
			if not target["tank"] and float(t["mg_cd"]) <= 0.0 and pos.distance_to(aim) < 450.0:
				t["mg_cd"] = 0.2
				_spawn_shot(pos, aim, 0, 7.0, 0.1, 900.0, "bullet")
	var aimed := true
	if has_aim:
		var want_t := (aim - pos).angle()
		t["tur"] = rotate_toward(float(t["tur"]), want_t, 3.5 * dt)
		aimed = absf(angle_difference(float(t["tur"]), want_t)) < 0.1
	if fire_pending and aimed and float(t["cd"]) <= 0.0:
		fire_pending = false
		t["cd"] = 1.6 * float(t["reload_k"])
		var dir := Vector2.from_angle(float(t["tur"]))
		var muzzle := pos + dir * 66.0
		var dist := 600.0
		if has_aim:
			dist = clampf(muzzle.distance_to(aim), 60.0, 750.0)
		_spawn_shot(muzzle, muzzle + dir * dist, 0, float(t["dmg"]) * 1.2, 0.0, 900.0, "shell")
		_flash(muzzle, 16.0)


func _update_grad(dt: float) -> void:
	for team in 2:
		grad_cd[team] = maxf(0.0, float(grad_cd[team]) - dt)
	if float(cfg.get("grad", 0.0)) > 0.0 and float(grad_cd[1]) <= 0.0:
		var targets: Array = []
		for u in units:
			if u["alive"] and u["team"] == 0:
				targets.append(u)
		if not targets.is_empty():
			var victim: Dictionary = targets[rng.randi() % targets.size()]
			_fire_grad(1, victim["pos"])
	var keep: Array = []
	for g in grad_queue:
		g["t"] = float(g["t"]) - dt
		if float(g["t"]) > 0.0:
			keep.append(g)
			continue
		var team: int = g["team"]
		var target: Vector2 = g["target"]
		target += Vector2(rng.randf_range(-110.0, 110.0), rng.randf_range(-110.0, 110.0))
		var from: Vector2 = LAUNCHER_POS[team]
		var gdmg := 70.0 * (1.0 + 0.15 * level("grad_power")) if team == 0 else 70.0
		_spawn_shot(from, target, team, gdmg, 0.0, 1100.0, "grad")
		_flash(from, 18.0)
	grad_queue = keep


func _fire_grad(team: int, target: Vector2) -> bool:
	if float(grad_cd[team]) > 0.0:
		return false
	grad_cd[team] = grad_reload() if team == 0 else float(cfg.get("grad", 30.0)) * rng.randf_range(0.9, 1.1)
	for i in GRAD_ROCKETS:
		grad_queue.append({"t": i * 0.12, "team": team, "target": target})
	if team == 1:
		_say("Враг бьёт ракетами!")
	return true


func _fire_rocket(s: Dictionary, target: Vector2) -> void:
	var pos: Vector2 = s["pos"]
	var d := target - pos
	if d.length() < 1.0:
		return
	var to := pos + d.normalized() * minf(d.length(), 750.0)
	s["ang"] = d.angle()
	s["bz_cd"] = BAZOOKA_RELOAD
	var bdmg := 140.0 * (1.0 + 0.2 * level("bazooka")) if int(s["team"]) == 0 else 140.0
	_spawn_shot(pos, to, int(s["team"]), bdmg, 0.03, 600.0, "rocket")
	_flash(pos + d.normalized() * 22.0, 9.0)


func _heal_around(pos: Vector2, team: int, dt: float) -> void:
	for s in soldiers:
		if s["alive"] and s["team"] == team and pos.distance_to(s["pos"]) < 120.0:
			var heal := 6.0 * (1.0 + 0.3 * level("heal")) if team == 0 else 6.0 + 0.3 * mission_idx
			s["hp"] = minf(float(s["max_hp"]), float(s["hp"]) + heal * dt)


func _check_mines() -> void:
	for m in mines:
		if not m["alive"]:
			continue
		var mp: Vector2 = m["pos"]
		for u in units:
			if not u["alive"] or u["state"] == "trench":
				continue
			var rad := 30.0 if u["tank"] else 16.0
			if mp.distance_to(u["pos"]) < rad:
				m["alive"] = false
				_explode(mp, -1, 160.0, 75.0, "mine")
				if u["team"] == 0:
					_say("Подрыв на мине!")
				break


# ================================================================ выстрелы и урон

func _spawn_shot(from: Vector2, to: Vector2, team: int, dmg: float, spread: float, speed: float, kind: String) -> void:
	var d := to - from
	if d.length() < 1.0:
		return
	var v := d.normalized().rotated(rng.randf_range(-spread, spread)) * speed
	shots.append({
		"pos": from,
		"vel": v,
		"team": team,
		"dmg": dmg,
		"kind": kind,
		"left": d.length() + (300.0 if kind == "bullet" else 0.0),
	})


func _update_shots(dt: float) -> void:
	var keep: Array = []
	for b in shots:
		var pos: Vector2 = b["pos"]
		var vel: Vector2 = b["vel"]
		var team: int = b["team"]
		var kind: String = b["kind"]
		var dmg := float(b["dmg"])
		pos += vel * dt
		b["pos"] = pos
		b["left"] = float(b["left"]) - vel.length() * dt
		var done := float(b["left"]) <= 0.0
		if kind == "grad":
			if done:
				_explode(pos, team, dmg, 60.0, "grad")
				continue
		elif kind == "bullet":
			var hit: Dictionary = _hit_test(pos, team)
			if not hit.is_empty():
				_damage(hit, dmg, "bullet")
				continue
			if done:
				continue
		else:
			var hit2: Dictionary = _hit_test(pos, team)
			if not hit2.is_empty() or done:
				_explode(pos, team, dmg, 55.0 if kind == "shell" else 40.0, kind)
				continue
		keep.append(b)
	shots = keep


func _explode(pos: Vector2, team: int, dmg: float, radius: float, kind: String) -> void:
	booms.append({"pos": pos, "t": 0.0, "r": radius})
	craters.append({"pos": pos, "r": radius * 0.45})
	if craters.size() > 160:
		craters.pop_front()
	for u in units:
		if not u["alive"]:
			continue
		if team != -1 and u["team"] == team:
			continue
		if pos.distance_to(u["pos"]) < radius:
			_damage(u, dmg, kind)


func _damage(u: Dictionary, dmg: float, kind: String) -> void:
	var k := 1.0
	if u["tank"]:
		if kind == "bullet":
			k = 0.1
		elif kind == "shell":
			k = 0.6
		elif kind == "grad":
			k = 0.5
	elif u["state"] == "trench":
		k = 0.4 if kind == "grad" else 0.5
	u["hp"] = float(u["hp"]) - dmg * k
	if float(u["hp"]) > 0.0:
		return
	u["hp"] = 0.0
	u["alive"] = false
	if int(u["team"]) == 1:
		battle_coins += 10 if u["tank"] else 2
	if is_same(u, driven):
		drive = false
		driven = {}
		joy = Vector2.ZERO
		joy_index = -1
	if u["tank"]:
		booms.append({"pos": u["pos"], "t": 0.0, "r": 90.0})
		if u["team"] == 0:
			_say("Наш танк подбит!" if u["hero"] == "" else "Танк Саши подбит!")
	if is_same(u, selected):
		selected = {}


func _update_fx(dt: float) -> void:
	var keep: Array = []
	for e in booms:
		e["t"] = float(e["t"]) + dt
		if float(e["t"]) < 0.7:
			keep.append(e)
	booms = keep
	var keep2: Array = []
	for f in flashes:
		f["t"] = float(f["t"]) + dt
		if float(f["t"]) < 0.08:
			keep2.append(f)
	flashes = keep2


func _flash(pos: Vector2, r: float) -> void:
	flashes.append({"pos": pos, "t": 0.0, "r": r})


func _check_winner() -> void:
	var alive := [0, 0]
	for u in units:
		if u["alive"]:
			alive[int(u["team"])] += 1
	if alive[0] == 0 or alive[1] == 0:
		winner = 1 if alive[0] == 0 else 0
		end_timer = 0.0
		mode = ""
		selected = {}
		drive = false
		driven = {}
		joy = Vector2.ZERO
		joy_index = -1
		var reward := battle_coins
		var bonus := 0
		if winner == 0:
			bonus = int(cfg.get("reward", 100))
			if mission_done(mission_idx):
				bonus = bonus / 3
			else:
				save_data["done"][str(mission_idx)] = true
		else:
			bonus = 20
		reward += bonus
		reward = int(round(reward * (1.0 + 0.1 * level("coins"))))
		save_data["coins"] = coins() + reward
		write_save()
		result_text = "+%d монет (за врагов %d, за миссию %d, с трофеями). Всего: %d" % [reward, battle_coins, bonus, coins()]
		if smoke:
			print("SMOKE: бой окончен, победили ", "наши" if winner == 0 else "враги")


# ================================================================ поиск

func _nearest_enemy(pos: Vector2, team: int, max_range: float, tanks_only: bool) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_range
	for u in (tanks if tanks_only else units):
		if not u["alive"] or u["team"] == team:
			continue
		var d := pos.distance_to(u["pos"])
		if d < best_d:
			best_d = d
			best = u
	return best


func _hit_test(pos: Vector2, team: int) -> Dictionary:
	for u in tanks:
		if u["alive"] and u["team"] != team and pos.distance_to(u["pos"]) < TANK_RADIUS:
			return u
	for u in soldiers:
		if u["alive"] and u["team"] != team and pos.distance_to(u["pos"]) < SOLDIER_RADIUS:
			return u
	return {}


func _in_swamp(pos: Vector2) -> bool:
	for b in swamp_blobs:
		if pos.distance_to(b["p"]) < float(b["r"]):
			return true
	return false


func count_alive(team: int, want_tanks: bool) -> int:
	var n := 0
	for u in (tanks if want_tanks else soldiers):
		if u["alive"] and u["team"] == team:
			n += 1
	return n


# ================================================================ рисование мира

func _draw() -> void:
	var view := get_view_rect().grow(160.0)
	draw_rect(Rect2(-2000, -2000, WORLD.x + 4000, WORLD.y + 4000), COL_GROUND.darkened(0.25))
	draw_rect(Rect2(Vector2.ZERO, WORLD), COL_GROUND)
	for g in ground_spots:
		if view.has_point(g["p"]):
			draw_circle(g["p"], g["r"], g["c"])

	for group in swamp_groups:
		for b in group:
			if view.has_point(b["p"]):
				draw_circle(b["p"], b["r"], COL_SWAMP)
		for b in group:
			if view.has_point(b["p"]):
				draw_circle(b["p"], float(b["r"]) * 0.6, COL_SWAMP_WATER)
	for rp in reeds:
		if view.has_point(rp):
			var p: Vector2 = rp
			draw_line(p, p + Vector2(-3, -10), COL_REED, 2.0)
			draw_line(p, p + Vector2(2, -12), COL_REED, 2.0)
			draw_line(p, p + Vector2(5, -8), COL_REED, 2.0)

	for c in craters:
		if view.has_point(c["pos"]):
			draw_circle(c["pos"], float(c["r"]) + 4.0, COL_GROUND.darkened(0.15))
			draw_circle(c["pos"], c["r"], COL_CRATER)

	for team in 2:
		for x in TRENCHES[team]:
			_draw_trench(x, team)
		if team == 0 or float(cfg.get("grad", 0.0)) > 0.0:
			_draw_launcher(LAUNCHER_POS[team], team)

	for s in soldiers:
		if not s["alive"] and view.has_point(s["pos"]):
			_draw_dead(s)
	for t in tanks:
		if not t["alive"] and view.has_point(t["pos"]):
			_draw_tank(t, true)
	for t in tanks:
		if t["alive"] and view.has_point(t["pos"]):
			_draw_tank(t, false)
	for s in soldiers:
		if s["alive"] and view.has_point(s["pos"]):
			_draw_soldier(s)

	if not selected.is_empty():
		var sp: Vector2 = selected["pos"]
		draw_arc(sp, 50.0, 0.0, TAU, 40, Color(1, 0.85, 0.2), 3.0)
		if selected["has_goal"]:
			var gp: Vector2 = selected["goal"]
			var route := PackedVector2Array([sp])
			var path: PackedVector2Array = selected["path"]
			for i in range(int(selected["pi"]), path.size()):
				route.append(path[i])
			if route.size() >= 2:
				draw_polyline(route, Color(1, 0.85, 0.2, 0.6), 3.0)
			draw_arc(gp, 16.0, 0.0, TAU, 24, Color(1, 0.85, 0.2), 3.0)

	for b in shots:
		_draw_shot(b)
	for f in flashes:
		draw_circle(f["pos"], f["r"], Color(1.0, 0.85, 0.3, 0.9))

	for t in tanks:
		if not t["alive"] and view.has_point(t["pos"]):
			var p: Vector2 = t["pos"]
			for i in 3:
				var k := fmod(t_total * 0.5 + i / 3.0, 1.0)
				draw_circle(p + Vector2(10.0 * k, -40.0 * k), 10.0 + 18.0 * k, Color(0.25, 0.25, 0.25, 0.45 * (1.0 - k)))

	for e in booms:
		var k := float(e["t"]) / 0.7
		var r := float(e["r"]) * (0.4 + k * 0.7)
		draw_circle(e["pos"], r * 1.2, Color(0.3, 0.3, 0.3, 0.5 * (1.0 - k)))
		draw_circle(e["pos"], r, Color(1.0, 0.5, 0.1, 0.85 * (1.0 - k)))
		draw_circle(e["pos"], r * 0.5, Color(1.0, 0.9, 0.5, 0.9 * (1.0 - k)))

	for u in units:
		if u["alive"] and u["hero"] != "" and view.has_point(u["pos"]):
			var p: Vector2 = u["pos"]
			var dy := 56.0 if u["tank"] else 30.0
			_draw_label(p + Vector2(0, -dy), u["hero"])


func _draw_trench(x: float, team: int) -> void:
	var rect := Rect2(x - TRENCH_WIDTH / 2.0, TRENCH_TOP - 20.0, TRENCH_WIDTH, TRENCH_BOTTOM - TRENCH_TOP + 40.0)
	draw_rect(rect.grow(6.0), COL_TRENCH_EDGE)
	draw_rect(rect, COL_TRENCH)
	var front := x + (TRENCH_WIDTH / 2.0 + 8.0) * (1.0 if team == 0 else -1.0)
	var y := rect.position.y
	while y < rect.end.y:
		draw_circle(Vector2(front, y), 8.0, COL_SANDBAG)
		draw_arc(Vector2(front, y), 8.0, 0.0, TAU, 12, COL_SANDBAG.darkened(0.25), 1.0)
		y += 15.0


func _draw_launcher(pos: Vector2, team: int) -> void:
	var a := 0.0 if team == 0 else PI
	draw_set_transform(pos, a, Vector2.ONE)
	draw_rect(Rect2(-47, -23, 98, 46), Color(0, 0, 0, 0.25))
	for wx in [-34.0, -18.0, 14.0, 34.0]:
		var xx := float(wx)
		draw_rect(Rect2(xx - 6.0, -22.0, 12.0, 6.0), COL_TRACK)
		draw_rect(Rect2(xx - 6.0, 16.0, 12.0, 6.0), COL_TRACK)
	draw_rect(Rect2(-44, -17, 66, 34), COL_TANK)
	draw_rect(Rect2(24, -16, 22, 32), COL_TANK_LIGHT)
	draw_rect(Rect2(38, -13, 6, 26), Color(0.55, 0.65, 0.7))
	draw_rect(Rect2(-40, -14, 56, 28), COL_TANK_DARK)
	for i in 6:
		for j in 3:
			draw_circle(Vector2(-35 + i * 9.5, -8 + j * 8), 3.2, COL_TRACK)
	draw_rect(Rect2(26, -4, 4, 8), COL_TEAM[team])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if team == 0 and float(grad_cd[0]) > 0.0:
		_draw_bar(pos + Vector2(0, -34), 1.0 - float(grad_cd[0]) / grad_reload(), 70.0, Color(0.4, 0.7, 1.0))


func _draw_soldier(s: Dictionary) -> void:
	var p: Vector2 = s["pos"]
	var team: int = s["team"]
	var kind: String = s["kind"]
	draw_circle(p + Vector2(3, 4), 13.0, Color(0, 0, 0, 0.22))
	if s["hero"] != "":
		draw_arc(p, 18.0, 0.0, TAU, 24, Color(1, 1, 1, 0.75), 2.0)
	draw_set_transform(p, float(s["ang"]), Vector2.ONE)
	draw_rect(Rect2(-14, -7, 8, 14), COL_PACK)
	draw_rect(Rect2(-6, -11, 12, 22), COL_UNIFORM)
	draw_circle(Vector2(0, -11), 5.5, COL_UNIFORM)
	draw_circle(Vector2(0, 11), 5.5, COL_UNIFORM)
	draw_rect(Rect2(-5, -8, 10, 16), COL_VEST)
	draw_line(Vector2(0, -11), Vector2(13, -2), COL_UNIFORM, 4.0)
	draw_line(Vector2(0, 11), Vector2(11, 2), COL_UNIFORM, 4.0)
	match kind:
		"mg":
			draw_line(Vector2(2, 1), Vector2(30, 1), COL_GUN, 4.5)
			draw_rect(Rect2(6, 2, 6, 6), COL_GUN)
		"sniper":
			draw_line(Vector2(2, 1), Vector2(38, 1), COL_GUN, 2.5)
			draw_rect(Rect2(10, -2, 9, 3), COL_GUN)
		"bazooka":
			draw_line(Vector2(-14, -7), Vector2(24, -7), COL_TUBE, 7.0)
			draw_rect(Rect2(20, -11, 6, 8), COL_GUN)
		_:
			draw_line(Vector2(3, 1), Vector2(27, 1), COL_GUN, 3.0)
			draw_rect(Rect2(10, 2, 4, 5), COL_GUN)
	draw_circle(Vector2(1, 0), 7.5, COL_HELMET)
	draw_arc(Vector2(1, 0), 7.5, 0.0, TAU, 16, COL_HELMET_RIM, 1.5)
	draw_circle(Vector2(-1, 11), 3.2, COL_TEAM[team])
	if kind == "medic":
		draw_rect(Rect2(-13, -5, 7, 10), Color.WHITE)
		draw_rect(Rect2(-10.5, -4, 2, 8), Color(0.85, 0.1, 0.1))
		draw_rect(Rect2(-13, -1, 7, 2), Color(0.85, 0.1, 0.1))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_hp(p + Vector2(0, -20), s, 26.0)


func _draw_dead(s: Dictionary) -> void:
	var p: Vector2 = s["pos"]
	draw_set_transform(p, float(s["ang"]) + 1.3, Vector2.ONE)
	draw_rect(Rect2(-12, -6, 24, 12), COL_DEAD)
	draw_circle(Vector2(13, 0), 6.0, COL_DEAD.darkened(0.2))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tank(t: Dictionary, wreck: bool) -> void:
	var pos: Vector2 = t["pos"]
	var team: int = t["team"]
	var body := COL_WRECK if wreck else COL_TANK
	var light := COL_WRECK.lightened(0.05) if wreck else COL_TANK_LIGHT
	var dark := COL_WRECK.darkened(0.2) if wreck else COL_TANK_DARK
	draw_set_transform(pos, float(t["ang"]), Vector2.ONE)
	draw_rect(Rect2(-36, -26, 76, 56), Color(0, 0, 0, 0.25))
	for ty in [-28.0, 16.0]:
		var yy := float(ty)
		draw_rect(Rect2(-40.0, yy, 80.0, 12.0), COL_TRACK)
		var x := -38.0
		while x < 40.0:
			draw_line(Vector2(x, yy), Vector2(x, yy + 12.0), Color(0.3, 0.3, 0.27), 1.5)
			x += 6.0
	draw_rect(Rect2(-36, -17, 72, 34), body)
	draw_rect(Rect2(24, -17, 12, 34), light)
	for i in 5:
		draw_line(Vector2(-33 + i * 4, -12), Vector2(-33 + i * 4, 12), dark, 1.5)
	draw_circle(Vector2(-38, -10), 4.5, dark)
	draw_circle(Vector2(-38, 10), 4.5, dark)
	if not wreck:
		draw_rect(Rect2(-14, -17, 4, 34), COL_TEAM[team])
	# Усиленные вражеские танки (с 9-й миссии) — с бортовыми экранами и блоками брони.
	if team == 1 and mission_idx >= 8:
		for ty in [-30.0, 22.0]:
			draw_rect(Rect2(-36.0, float(ty), 72.0, 8.0), light)
		for i in 4:
			draw_rect(Rect2(26, -15 + i * 8, 7, 6), dark)
	draw_set_transform(pos, float(t["tur"]), Vector2.ONE)
	draw_line(Vector2(12, 0), Vector2(64, 0), dark, 6.0)
	draw_rect(Rect2(60, -4.5, 8, 9), dark)
	draw_rect(Rect2(-22, -12, 14, 24), light)
	draw_circle(Vector2.ZERO, 17.0, light)
	draw_arc(Vector2.ZERO, 17.0, 0.0, TAU, 24, dark, 1.5)
	draw_circle(Vector2(-4, 7), 5.0, dark)
	draw_line(Vector2(-4, 7), Vector2(10, 7), COL_GUN, 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not wreck:
		_draw_hp(pos + Vector2(0, -42), t, 60.0)


func _draw_shot(b: Dictionary) -> void:
	var p: Vector2 = b["pos"]
	var vel: Vector2 = b["vel"]
	var dir := vel.normalized()
	var kind: String = b["kind"]
	if kind == "bullet":
		draw_line(p, p - dir * 10.0, Color(1.0, 0.9, 0.5), 2.0)
	elif kind == "shell":
		draw_line(p, p - dir * 24.0, Color(0.8, 0.8, 0.7, 0.4), 4.0)
		draw_circle(p, 4.0, Color(0.15, 0.15, 0.15))
	else:
		draw_line(p - dir * 10.0, p - dir * 40.0, Color(0.7, 0.7, 0.7, 0.35), 6.0)
		draw_line(p - dir * 8.0, p - dir * 16.0, Color(1.0, 0.6, 0.1), 5.0)
		draw_line(p, p - dir * 10.0, Color(0.25, 0.28, 0.2), 4.0)


func _draw_hp(center: Vector2, u: Dictionary, width: float) -> void:
	var k := float(u["hp"]) / float(u["max_hp"])
	if k >= 0.999:
		return
	_draw_bar(center, k, width, Color(0.3, 0.9, 0.3) if k > 0.4 else Color(0.95, 0.3, 0.2))


func _draw_bar(center: Vector2, k: float, width: float, col: Color) -> void:
	var r := Rect2(center - Vector2(width / 2.0, 2.5), Vector2(width, 5.0))
	draw_rect(r, Color(0, 0, 0, 0.6))
	draw_rect(Rect2(r.position, Vector2(width * clampf(k, 0.0, 1.0), 5.0)), col)


func _draw_label(bottom_center: Vector2, text: String) -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, bottom_center + Vector2(-80, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 160, 22, Color.WHITE)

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
## Всё рисуется кодом, картинки не нужны.

const WORLD := Vector2(3600, 2000)
const SOLDIERS_PER_TRENCH := 10
const TANKS_PER_SIDE := 5
const MINE_COUNT := 45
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

var cam: Camera2D
var hud
var rng := RandomNumberGenerator.new()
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
	_make_ground()
	_start_battle()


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
	grad_cd = [0.0, 25.0]
	enemy_wave_t = 8.0
	mode = ""
	selected = {}
	message_t = 0.0

	var step := (TRENCH_BOTTOM - TRENCH_TOP) / SOLDIERS_PER_TRENCH
	for team in 2:
		for x in TRENCHES[team]:
			for i in SOLDIERS_PER_TRENCH:
				soldiers.append(_make_soldier(Vector2(x, TRENCH_TOP + step * (i + 0.5)), team))
		for i in TANKS_PER_SIDE:
			var tx := 650.0 if team == 0 else 2950.0
			var a := 0.0 if team == 0 else PI
			tanks.append({
				"pos": Vector2(tx, 500.0 + i * 250.0),
				"team": team,
				"tank": true,
				"hp": 300.0,
				"max_hp": 300.0,
				"cd": rng.randf_range(1.0, 3.0),
				"mg_cd": 0.0,
				"alive": true,
				"hero": "",
				"state": "tank",
				"has_goal": false,
				"goal": Vector2.ZERO,
				"ang": a,
				"tur": a,
			})
	# Наши солдаты — индексы 0..19 (0..9 — окоп x=300, 10..19 — окоп x=450), враги — 20..39.
	_set_kind(soldiers[3], "sniper", "Артём")
	_set_kind(soldiers[14], "mg", "Максим")
	_set_kind(soldiers[16], "medic", "Андрей")
	for i in [6, 11, 18]:
		_set_kind(soldiers[i], "bazooka", "")
	_set_kind(soldiers[23], "sniper", "")
	_set_kind(soldiers[34], "mg", "")
	_set_kind(soldiers[37], "medic", "")
	for i in [26, 29, 31]:
		_set_kind(soldiers[i], "bazooka", "")
	var sasha: Dictionary = tanks[2]
	sasha["hero"] = "Саша"
	sasha["hp"] = 450.0
	sasha["max_hp"] = 450.0
	units = soldiers + tanks

	for i in MINE_COUNT:
		mines.append({
			"pos": Vector2(rng.randf_range(800.0, 2800.0), rng.randf_range(260.0, 1740.0)),
			"alive": true,
		})

	cam.zoom = Vector2.ONE * 0.6
	cam.position = Vector2(1000, 1000)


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
	if smoke:
		_smoke_script()
	if winner == -1:
		battle_time += dt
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
			restart()
	if message_t > 0.0:
		message_t -= dt
	_clamp_camera()
	queue_redraw()
	hud.queue_redraw()


func _smoke_script() -> void:
	# Автопроверка на GitHub: нажимаем все кнопки по очереди.
	var plan := [
		[1.0, "tank"], [2.0, "squad"], [3.0, "grad"], [4.0, "bazooka"],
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
	_say("Пехота, в атаку!")


func order_return() -> void:
	if winner != -1:
		return
	mode = ""
	for s in soldiers:
		if s["alive"] and s["team"] == 0 and s["state"] != "trench":
			s["goal"] = s["home"]
			s["state"] = "return"
	_say("Все в окопы!")


func order_squad_to(p: Vector2) -> void:
	var squad: Array = []
	for s in soldiers:
		if s["alive"] and s["team"] == 0 and s["kind"] != "sniper":
			squad.append(s)
	var n := squad.size()
	for i in n:
		var g := p + Vector2(rng.randf_range(-30.0, 30.0), (i - (n - 1) / 2.0) * 34.0)
		squad[i]["goal"] = g.clamp(Vector2(30, 30), WORLD - Vector2(30, 30))
		squad[i]["state"] = "move"
	_say("Пехота выдвигается")


func restart() -> void:
	battles += 1
	_start_battle()


func get_hint() -> String:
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
		selected["goal"] = p.clamp(Vector2(40, 40), WORLD - Vector2(40, 40))
		selected["has_goal"] = true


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
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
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
		if not touches.has(sd.index):
			return
		touches[sd.index] = sd.position
		if touches.size() == 1:
			if sd.position.distance_to(press_pos) > 14.0:
				drag_moved = true
			if drag_moved:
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
	var n := 3 if battle_time < 120.0 else pool.size()
	for i in mini(n, pool.size()):
		pool[i]["state"] = "attack"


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
				if pos.distance_to(fp) > 220.0:
					move_to = fp
					moving = true
		if moving:
			var speed := 45.0 * (0.45 if _in_swamp(pos) else 1.0)
			var d := move_to - pos
			if d.length() <= speed * dt + 1.0:
				pos = move_to
				if state == "move":
					s["state"] = "hold"
				elif state == "return":
					s["state"] = "trench"
			else:
				pos += d.normalized() * speed * dt
				s["ang"] = d.angle()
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
		var pos: Vector2 = t["pos"]
		var team: int = t["team"]
		if team == 1:
			var near: Dictionary = _nearest_enemy(pos, 1, INF, false)
			t["has_goal"] = false
			if not near.is_empty():
				var np: Vector2 = near["pos"]
				if pos.distance_to(np) > 380.0:
					t["goal"] = np
					t["has_goal"] = true
		if t["has_goal"]:
			var goal: Vector2 = t["goal"]
			var d := goal - pos
			var speed := 55.0 * (0.35 if _in_swamp(pos) else 1.0)
			if d.length() <= speed * dt + 1.0:
				pos = goal
				t["has_goal"] = false
			else:
				var want := d.angle()
				t["ang"] = rotate_toward(float(t["ang"]), want, 1.6 * dt)
				if absf(angle_difference(float(t["ang"]), want)) < 0.6:
					pos += Vector2.from_angle(float(t["ang"])) * speed * dt
			pos = pos.clamp(Vector2(40, 40), WORLD - Vector2(40, 40))
			t["pos"] = pos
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
			t["cd"] = rng.randf_range(2.3, 3.2)
			var muzzle := pos + Vector2.from_angle(float(t["tur"])) * 66.0
			_spawn_shot(muzzle, tp, team, 65.0, 0.04, 800.0, "shell")
			_flash(muzzle, 14.0)
		if not target["tank"] and float(t["mg_cd"]) <= 0.0 and pos.distance_to(tp) < 450.0:
			t["mg_cd"] = 0.25
			_spawn_shot(pos, tp, team, 6.0, 0.12, 900.0, "bullet")


func _update_grad(dt: float) -> void:
	for team in 2:
		grad_cd[team] = maxf(0.0, float(grad_cd[team]) - dt)
	if float(grad_cd[1]) <= 0.0:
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
		_spawn_shot(from, target, team, 70.0, 0.0, 1100.0, "grad")
		_flash(from, 18.0)
	grad_queue = keep


func _fire_grad(team: int, target: Vector2) -> bool:
	if float(grad_cd[team]) > 0.0:
		return false
	grad_cd[team] = GRAD_RELOAD if team == 0 else rng.randf_range(30.0, 40.0)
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
	_spawn_shot(pos, to, int(s["team"]), 140.0, 0.03, 600.0, "rocket")
	_flash(pos + d.normalized() * 22.0, 9.0)


func _heal_around(pos: Vector2, team: int, dt: float) -> void:
	for s in soldiers:
		if s["alive"] and s["team"] == team and pos.distance_to(s["pos"]) < 120.0:
			s["hp"] = minf(float(s["max_hp"]), float(s["hp"]) + 6.0 * dt)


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
			draw_line(sp, gp, Color(1, 0.85, 0.2, 0.6), 2.0)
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
		_draw_bar(pos + Vector2(0, -34), 1.0 - float(grad_cd[0]) / GRAD_RELOAD, 70.0, Color(0.4, 0.7, 1.0))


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

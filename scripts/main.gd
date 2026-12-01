extends Node2D
## «Окопный фронт» — живой бой.
## Две стороны: по 20 бойцов (по 10 в двух окопах) и по 5 танков.
## Танки едут на врага и стреляют снарядами, бойцы стреляют из окопов,
## часть бойцов волнами идёт в атаку. Болота замедляют.
## Герои наших: Саша (танкист), Максим (пулемётчик), Артём (снайпер),
## Андрей (доктор и автоматчик — лечит своих рядом).
## Всё рисуется кодом, картинки не нужны.

const SOLDIERS_PER_TRENCH := 10
const TANKS_PER_SIDE := 5

const COL_GROUND := Color(0.42, 0.33, 0.22)
const COL_SWAMP := Color(0.24, 0.29, 0.17)
const COL_SWAMP_WATER := Color(0.20, 0.26, 0.20)
const COL_TRENCH := Color(0.23, 0.17, 0.11)
const COL_TRENCH_EDGE := Color(0.33, 0.25, 0.16)
const COL_UNIFORM := Color(0.33, 0.38, 0.24)
const COL_HELMET := Color(0.25, 0.29, 0.18)
const COL_DEAD := Color(0.2, 0.16, 0.1)
const COL_TEAM := [Color(1.0, 0.8, 0.2), Color(0.85, 0.2, 0.2)]  # жёлтые — наши, красные — враги
const COL_TANK := Color(0.31, 0.36, 0.23)
const COL_TANK_DARK := Color(0.22, 0.26, 0.16)
const COL_WRECK := Color(0.15, 0.14, 0.12)

const TRENCHES := [[150.0, 270.0], [1130.0, 1010.0]]  # [наши], [враги]
const TRENCH_TOP := 120.0
const TRENCH_BOTTOM := 620.0
const TRENCH_WIDTH := 36.0

const SOLDIER_RADIUS := 11.0
const TANK_RADIUS := 26.0

var swamp_groups: Array = []
var swamp_blobs: Array = []

var soldiers: Array = []
var tanks: Array = []
var bullets: Array = []
var booms: Array = []

var rng := RandomNumberGenerator.new()
var smoke := false
var attack_timer: Array = [5.0, 6.0]
var winner := -1
var end_timer := 0.0
var battles := 0


func _ready() -> void:
	smoke = "--smoke" in OS.get_cmdline_user_args()
	_make_swamps()
	_start_battle()


func _make_swamps() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in 7:
		var c := Vector2(r.randf_range(440.0, 840.0), r.randf_range(90.0, 650.0))
		var group: Array = []
		for j in 4:
			var blob := {
				"p": c + Vector2(r.randf_range(-45.0, 45.0), r.randf_range(-25.0, 25.0)),
				"r": r.randf_range(25.0, 50.0),
			}
			group.append(blob)
			swamp_blobs.append(blob)
		swamp_groups.append(group)


func _start_battle() -> void:
	if smoke:
		rng.seed = 1 + battles
	else:
		rng.randomize()
	soldiers.clear()
	tanks.clear()
	bullets.clear()
	booms.clear()
	winner = -1
	end_timer = 0.0
	attack_timer = [5.0, 6.0]
	var step := (TRENCH_BOTTOM - TRENCH_TOP) / SOLDIERS_PER_TRENCH
	for team in 2:
		for x in TRENCHES[team]:
			for i in SOLDIERS_PER_TRENCH:
				soldiers.append(_make_soldier(Vector2(x, TRENCH_TOP + step * (i + 0.5)), team))
		for i in TANKS_PER_SIDE:
			var tx := 380.0 if team == 0 else 900.0
			tanks.append({
				"pos": Vector2(tx, 160.0 + i * 100.0),
				"team": team,
				"tank": true,
				"hp": 300.0,
				"max_hp": 300.0,
				"cd": rng.randf_range(1.0, 3.0),
				"alive": true,
				"hero": "",
			})
	# Герои наших. Индексы 0–9 — передний окоп (x=150), 10–19 — второй (x=270).
	# Сначала идут наши солдаты, потом вражеские.
	_set_hero(soldiers[14], "Максим", "mg")
	_set_hero(soldiers[3], "Артём", "sniper")
	_set_hero(soldiers[16], "Андрей", "medic")
	var sasha: Dictionary = tanks[2]
	sasha["hero"] = "Саша"
	sasha["hp"] = 450.0
	sasha["max_hp"] = 450.0


func _make_soldier(p: Vector2, team: int) -> Dictionary:
	return {
		"pos": p,
		"team": team,
		"tank": false,
		"hp": 100.0,
		"max_hp": 100.0,
		"cd": rng.randf_range(0.5, 2.5),
		"alive": true,
		"state": "trench",
		"hero": "",
		"kind": "rifle",
		"range": 380.0,
		"dmg": 10.0,
		"rate": 1.3,
		"spread": 0.12,
	}


func _set_hero(s: Dictionary, hero_name: String, kind: String) -> void:
	s["hero"] = hero_name
	s["kind"] = kind
	s["hp"] = 160.0
	s["max_hp"] = 160.0
	match kind:
		"mg":  # пулемёт: часто, но разброс
			s["rate"] = 0.22
			s["dmg"] = 7.0
			s["range"] = 380.0
			s["spread"] = 0.18
		"sniper":  # снайпер: далеко, редко, мощно, точно
			s["rate"] = 2.4
			s["dmg"] = 75.0
			s["range"] = 900.0
			s["spread"] = 0.01
		"medic":  # автомат + лечение своих рядом
			s["rate"] = 0.55
			s["dmg"] = 9.0
			s["range"] = 380.0
			s["spread"] = 0.12


# ---------------------------------------------------------------- обновление

func _process(delta: float) -> void:
	var dt := 0.05 if smoke else minf(delta, 0.05)
	if winner == -1:
		_update_attacks(dt)
		_update_soldiers(dt)
		_update_tanks(dt)
	_update_bullets(dt)
	_update_booms(dt)
	if winner == -1:
		_check_winner()
	else:
		end_timer += dt
		if end_timer > 6.0:
			battles += 1
			_start_battle()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if winner != -1 and end_timer > 1.0 and event is InputEventScreenTouch and event.is_pressed():
		battles += 1
		_start_battle()


func _update_attacks(dt: float) -> void:
	for team in 2:
		attack_timer[team] = float(attack_timer[team]) - dt
		if float(attack_timer[team]) > 0.0:
			continue
		attack_timer[team] = rng.randf_range(7.0, 10.0)
		var pool: Array = []
		for s in soldiers:
			if s["alive"] and s["team"] == team and s["state"] == "trench" and s["hero"] == "":
				pool.append(s)
		pool.shuffle()
		for i in mini(3, pool.size()):
			pool[i]["state"] = "attack"


func _update_soldiers(dt: float) -> void:
	for s in soldiers:
		if not s["alive"]:
			continue
		var pos: Vector2 = s["pos"]
		var team: int = s["team"]
		var dir := 1.0 if team == 0 else -1.0
		var target: Dictionary = _nearest_enemy(pos, team, float(s["range"]))
		if s["state"] == "attack":
			var tpos: Vector2 = target["pos"] if not target.is_empty() else Vector2.ZERO
			if target.is_empty() or pos.distance_to(tpos) > 240.0:
				var speed := 36.0 * (0.45 if _in_swamp(pos) else 1.0)
				pos.x = clampf(pos.x + dir * speed * dt, 40.0, 1240.0)
				s["pos"] = pos
		if s["kind"] == "medic":
			_heal_around(pos, team, dt)
		s["cd"] = float(s["cd"]) - dt
		if not target.is_empty() and float(s["cd"]) <= 0.0:
			s["cd"] = float(s["rate"]) * rng.randf_range(0.8, 1.2)
			_shoot(pos, target["pos"], team, float(s["dmg"]), float(s["spread"]), 700.0, "bullet")


func _update_tanks(dt: float) -> void:
	for t in tanks:
		if not t["alive"]:
			continue
		var pos: Vector2 = t["pos"]
		var team: int = t["team"]
		var dir := 1.0 if team == 0 else -1.0
		var target: Dictionary = _nearest_enemy(pos, team, 420.0)
		var tpos: Vector2 = target["pos"] if not target.is_empty() else Vector2.ZERO
		if target.is_empty() or pos.distance_to(tpos) > 250.0:
			var speed := 28.0 * (0.35 if _in_swamp(pos) else 1.0)
			pos.x = clampf(pos.x + dir * speed * dt, 360.0, 920.0)
			t["pos"] = pos
		t["cd"] = float(t["cd"]) - dt
		if not target.is_empty() and float(t["cd"]) <= 0.0:
			t["cd"] = rng.randf_range(2.2, 3.2)
			_shoot(pos, tpos, team, 60.0, 0.05, 420.0, "shell")


func _heal_around(pos: Vector2, team: int, dt: float) -> void:
	for s in soldiers:
		if s["alive"] and s["team"] == team and pos.distance_to(s["pos"]) < 90.0:
			s["hp"] = minf(float(s["max_hp"]), float(s["hp"]) + 6.0 * dt)


func _shoot(from: Vector2, to: Vector2, team: int, dmg: float, spread: float, speed: float, kind: String) -> void:
	var d := to - from
	if d.length() < 1.0:
		return
	var v := d.normalized().rotated(rng.randf_range(-spread, spread)) * speed
	var dist := d.length()
	bullets.append({
		"pos": from,
		"vel": v,
		"team": team,
		"dmg": dmg,
		"kind": kind,
		"left": dist if kind == "shell" else dist + 250.0,
		"from_x": from.x,
	})


func _update_bullets(dt: float) -> void:
	var keep: Array = []
	for b in bullets:
		var pos: Vector2 = b["pos"]
		var vel: Vector2 = b["vel"]
		var team: int = b["team"]
		pos += vel * dt
		b["pos"] = pos
		b["left"] = float(b["left"]) - vel.length() * dt
		var hit: Dictionary = _hit_test(pos, team)
		if b["kind"] == "shell":
			if not hit.is_empty() or float(b["left"]) <= 0.0:
				_explode(pos, team, float(b["dmg"]))
				continue
		else:
			if not hit.is_empty():
				_damage(hit, float(b["dmg"]), "bullet")
				continue
			if float(b["left"]) <= 0.0:
				continue
		keep.append(b)
	bullets = keep


func _update_booms(dt: float) -> void:
	var keep: Array = []
	for e in booms:
		e["t"] = float(e["t"]) + dt
		if float(e["t"]) < 0.6:
			keep.append(e)
	booms = keep


func _explode(pos: Vector2, team: int, dmg: float) -> void:
	booms.append({"pos": pos, "t": 0.0, "r": 42.0})
	for u in soldiers + tanks:
		if u["alive"] and u["team"] != team and pos.distance_to(u["pos"]) < 48.0:
			_damage(u, dmg, "shell")


func _damage(u: Dictionary, dmg: float, kind: String) -> void:
	var d := dmg
	if u["tank"]:
		d *= 0.6 if kind == "shell" else 0.12  # пули почти не берут броню
	elif u["state"] == "trench":
		d *= 0.5  # окоп укрывает
	u["hp"] = float(u["hp"]) - d
	if float(u["hp"]) <= 0.0:
		u["hp"] = 0.0
		u["alive"] = false
		if u["tank"]:
			booms.append({"pos": u["pos"], "t": 0.0, "r": 70.0})


func _check_winner() -> void:
	var alive := [0, 0]
	for u in soldiers + tanks:
		if u["alive"]:
			alive[int(u["team"])] += 1
	if alive[0] == 0 or alive[1] == 0:
		winner = 1 if alive[0] == 0 else 0
		end_timer = 0.0
		if smoke:
			print("SMOKE: бой окончен, победили ", "наши" if winner == 0 else "враги")


# ---------------------------------------------------------------- поиск

func _nearest_enemy(pos: Vector2, team: int, max_range: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_range
	for u in soldiers + tanks:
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


func _count_alive(team: int, want_tanks: bool) -> int:
	var n := 0
	for u in (tanks if want_tanks else soldiers):
		if u["alive"] and u["team"] == team:
			n += 1
	return n


# ---------------------------------------------------------------- рисование

func _draw() -> void:
	draw_rect(Rect2(-1000, -1000, 3280, 2720), COL_GROUND)

	for group in swamp_groups:
		for b in group:
			draw_circle(b["p"], b["r"], COL_SWAMP)
		for b in group:
			draw_circle(b["p"], float(b["r"]) * 0.55, COL_SWAMP_WATER)

	for team in 2:
		for x in TRENCHES[team]:
			var rect := Rect2(x - TRENCH_WIDTH / 2.0, TRENCH_TOP, TRENCH_WIDTH, TRENCH_BOTTOM - TRENCH_TOP)
			draw_rect(rect.grow(5.0), COL_TRENCH_EDGE)
			draw_rect(rect, COL_TRENCH)

	# Сначала павшие, потом живые.
	for s in soldiers:
		if not s["alive"]:
			draw_circle(s["pos"], 8.0, COL_DEAD)
	for t in tanks:
		if not t["alive"]:
			_draw_tank(t, true)
	for t in tanks:
		if t["alive"]:
			_draw_tank(t, false)
	for s in soldiers:
		if s["alive"]:
			_draw_soldier(s)

	for b in bullets:
		var p: Vector2 = b["pos"]
		var v: Vector2 = b["vel"]
		if b["kind"] == "shell":
			draw_circle(p, 4.0, Color(0.1, 0.1, 0.1))
		else:
			draw_line(p, p - v.normalized() * 8.0, Color(1.0, 0.9, 0.5), 2.0)

	for e in booms:
		var k := float(e["t"]) / 0.6
		var r := float(e["r"]) * (0.4 + k * 0.6)
		draw_circle(e["pos"], r, Color(1.0, 0.55, 0.1, 0.8 * (1.0 - k)))
		draw_circle(e["pos"], r * 0.5, Color(1.0, 0.9, 0.4, 0.9 * (1.0 - k)))

	_draw_hud()


func _draw_soldier(s: Dictionary) -> void:
	var p: Vector2 = s["pos"]
	var team: int = s["team"]
	var is_hero: bool = s["hero"] != ""
	if is_hero:
		draw_circle(p, SOLDIER_RADIUS + 3.0, Color(1, 1, 1, 0.7))
	draw_circle(p, SOLDIER_RADIUS, COL_UNIFORM)
	draw_circle(p, 7.0, COL_HELMET)
	draw_circle(p + Vector2(0, 9), 3.5, COL_TEAM[team])
	if s["kind"] == "medic":
		draw_rect(Rect2(p + Vector2(-1.5, -5), Vector2(3, 10)), Color.WHITE)
		draw_rect(Rect2(p + Vector2(-5, -1.5), Vector2(10, 3)), Color.WHITE)
	_draw_hp(p + Vector2(0, -18), s, 22.0)
	if is_hero:
		_draw_label(p + Vector2(0, -24), s["hero"])


func _draw_tank(t: Dictionary, wreck: bool) -> void:
	var pos: Vector2 = t["pos"]
	var team: int = t["team"]
	var dir := 1.0 if team == 0 else -1.0
	var body := COL_WRECK if wreck else COL_TANK
	var dark := COL_WRECK if wreck else COL_TANK_DARK
	var hull := Rect2(pos - Vector2(30, 19), Vector2(60, 38))
	draw_rect(Rect2(hull.position - Vector2(0, 5), Vector2(60, 8)), dark)
	draw_rect(Rect2(hull.position + Vector2(0, 35), Vector2(60, 8)), dark)
	draw_rect(hull, body)
	draw_line(pos, pos + Vector2(48.0 * dir, 0), dark, 7.0)
	draw_circle(pos, 13.0, dark)
	if wreck:
		return
	draw_circle(pos, 4.0, COL_TEAM[team])
	_draw_hp(pos + Vector2(0, -30), t, 50.0)
	if t["hero"] != "":
		_draw_label(pos + Vector2(0, -36), t["hero"])


func _draw_hp(center: Vector2, u: Dictionary, width: float) -> void:
	var k := float(u["hp"]) / float(u["max_hp"])
	if k >= 0.999:
		return
	var r := Rect2(center - Vector2(width / 2.0, 2.0), Vector2(width, 4.0))
	draw_rect(r, Color(0, 0, 0, 0.6))
	draw_rect(Rect2(r.position, Vector2(width * k, 4.0)), Color(0.3, 0.9, 0.3) if k > 0.4 else Color(0.95, 0.3, 0.2))


func _draw_label(bottom_center: Vector2, text: String) -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, bottom_center + Vector2(-60, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color.WHITE)


func _draw_hud() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, 1280, 64), Color(0, 0, 0, 0.35))
	draw_string(font, Vector2(0, 42), "Окопный фронт", HORIZONTAL_ALIGNMENT_CENTER, 1280, 28, Color.WHITE)
	var ours := "Наши: %d бойцов, %d танков" % [_count_alive(0, false), _count_alive(0, true)]
	var theirs := "Враги: %d бойцов, %d танков" % [_count_alive(1, false), _count_alive(1, true)]
	draw_string(font, Vector2(20, 40), ours, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COL_TEAM[0])
	draw_string(font, Vector2(860, 40), theirs, HORIZONTAL_ALIGNMENT_RIGHT, 400, 18, COL_TEAM[1])
	if winner != -1:
		draw_rect(Rect2(-1000, -1000, 3280, 2720), Color(0, 0, 0, 0.5))
		var title := "ПОБЕДА!" if winner == 0 else "ПОРАЖЕНИЕ"
		draw_string(font, Vector2(0, 340), title, HORIZONTAL_ALIGNMENT_CENTER, 1280, 64, COL_TEAM[winner])
		draw_string(font, Vector2(0, 400), "Нажми на экран — новый бой", HORIZONTAL_ALIGNMENT_CENTER, 1280, 22, Color.WHITE)

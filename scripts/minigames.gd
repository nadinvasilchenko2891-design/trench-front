extends Control
## Новогодние мини-игры (10 штук). Награда — монеты, они сразу идут на прокачку.
## В двух последних играх («Минное поле» и «Сейф Деда Мороза») при победе
## показывается секретный код и надпись «Подойдите к Саше».

const SECRET_CODE := "4873"
const PRIZE_TEXT := "Подойдите к Саше"

const GAME_IDS := ["catch", "snowball", "memory", "flakes", "sled", "simon", "tanks", "stack", "mines", "safe"]
const GAMES := {
	"catch": {"name": "Поймай подарки", "desc": "Двигай мешок пальцем. Подарок +1, звезда +3, уголь — минус жизнь. 45 секунд.", "pay": "4 монеты за очко"},
	"snowball": {"name": "Снежки", "desc": "Нажимай на врагов, которые выглядывают из сугробов. Враг +1, снеговик −2. 30 секунд.", "pay": "5 монет за очко"},
	"memory": {"name": "Ёлочные игрушки", "desc": "Открывай карточки и находи пары одинаковых игрушек. Меньше ходов — больше монет.", "pay": "до 200 монет"},
	"flakes": {"name": "Снежинки", "desc": "Лови падающие снежинки пальцем. Белая +1, золотая +5. 30 секунд.", "pay": "3 монеты за очко"},
	"sled": {"name": "Сани Деда Мороза", "desc": "Нажимай слева или справа — сани едут в соседний ряд. Собирай подарки, объезжай ёлки. 40 секунд, 3 жизни.", "pay": "5 монет за подарок + 50 если доехал"},
	"simon": {"name": "Огоньки на ёлке", "desc": "Запомни, в каком порядке мигают шары, и повтори. Каждый раунд на один огонёк больше.", "pay": "15 монет за раунд"},
	"tanks": {"name": "Танковый тир", "desc": "Стреляй по вражеским танкам — нажимай на них, нужно 2 попадания. Танк с жёлтым флагом — свой, не стрелять! 35 секунд.", "pay": "8 монет за танк"},
	"stack": {"name": "Снежная башня", "desc": "Нажимай, чтобы опустить снежный блок точно на башню. Что свисает — отваливается.", "pay": "10 монет за этаж"},
	"mines": {"name": "Минное поле", "desc": "Открывай клетки, цифра — сколько мин рядом. Открой все клетки без мин. ПОБЕДА = СЕКРЕТНЫЙ КОД!", "pay": "150 монет за победу", "code": true},
	"safe": {"name": "Сейф Деда Мороза", "desc": "Угадай шестизначный код из разных цифр (0–9) за 12 попыток. Зелёный — цифра на месте, жёлтый — цифра есть, но не тут. ПОБЕДА = СЕКРЕТНЫЙ КОД!", "pay": "до 300 монет", "code": true},
}
const CATCH_TIME := 45.0
const SNOW_TIME := 30.0
const FLAKES_TIME := 30.0
const SLED_TIME := 40.0
const TANKS_TIME := 35.0
const MINES_W := 7
const MINES_H := 5
const MINES_N := 6
const SAFE_LEN := 6  # сколько цифр в коде сейфа
const SAFE_TRIES := 12  # сколько попыток
const SAFE_KEYS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 0]  # кнопки: два ряда по 5

var main
var game := ""
var state := "play"  # play / done
var won := false
var t := 0.0
var time_left := 0.0
var score := 0
var lives := 3
var reward := 0
var rng := RandomNumberGenerator.new()
var splashes: Array = []
var auto_t := 0.0  # для автопроверки

# «Поймай подарки»
var items: Array = []
var spawn_t := 0.0
var sack_x := 0.0
# «Снежки»
var holes: Array = []
var pop_t := 0.0
# «Ёлочные игрушки»
var cards: Array = []
var open_cards: Array = []
var moves := 0
var flip_back_t := 0.0
# «Снежинки»
var flakes: Array = []
# «Сани»
var lane := 1
var sled_x := 0.0
var obstacles: Array = []
var road_t := 0.0
# «Огоньки»
var seq: Array = []
var seq_pos := 0
var simon_phase := "show"
var simon_t := 0.0
var lit := -1
# «Танковый тир»
var targets: Array = []
# «Снежная башня»
var tower: Array = []
var cur_x := 0.0
var cur_w := 0.0
var cur_dir := 1.0
var falling: Array = []
# «Минное поле»
var cells: Array = []
var mines_ready := false
var boom_cell := -1
# «Сейф»
var secret: Array = []
var guess: Array = []
var attempts: Array = []

var exit_btn: Button
var again_btn: Button
var menu_btn: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	exit_btn = _button("ВЫЙТИ", Vector2(160, 64), Color(0.55, 0.12, 0.12))
	exit_btn.pressed.connect(func(): main.close_minigame())
	again_btn = _button("ЕЩЁ РАЗ", Vector2(240, 84), Color(0.12, 0.45, 0.2))
	again_btn.pressed.connect(func(): start(game))
	menu_btn = _button("В МЕНЮ", Vector2(240, 84), Color(0.55, 0.12, 0.12))
	menu_btn.pressed.connect(func(): main.close_minigame())


func _button(text: String, min_size: Vector2, col: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(func(): main.sfx("click", -10.0))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col if st == "normal" else (col.lightened(0.15) if st == "hover" else col.darkened(0.2))
		sb.set_corner_radius_all(16)
		sb.set_border_width_all(3)
		sb.border_color = Color(1.0, 0.85, 0.3)
		b.add_theme_stylebox_override(st, sb)
	add_child(b)
	return b


func game_ids() -> Array:
	return GAME_IDS


func get_info(id: String) -> Dictionary:
	return GAMES[id]


# ================================================================ запуск и итог

func start(id: String) -> void:
	game = id
	state = "play"
	won = false
	visible = true
	rng.randomize()
	t = 0.0
	score = 0
	lives = 3
	reward = 0
	auto_t = 0.0
	for arr in [items, splashes, holes, cards, open_cards, flakes, obstacles, seq, targets, tower, falling, cells, secret, guess, attempts]:
		arr.clear()
	moves = 0
	flip_back_t = 0.0
	spawn_t = 0.5
	pop_t = 0.8
	size = get_viewport_rect().size
	sack_x = size.x / 2.0
	time_left = 0.0
	match game:
		"catch":
			time_left = CATCH_TIME
		"snowball":
			time_left = SNOW_TIME
			for i in 6:
				holes.append({"up": false, "t": 0.0, "kind": "enemy"})
		"memory":
			var types: Array = []
			for k in 6:
				types.append(k)
				types.append(k)
			types.shuffle()
			for k in types:
				cards.append({"type": k, "open": false, "done": false})
		"flakes":
			time_left = FLAKES_TIME
		"sled":
			time_left = SLED_TIME
			lane = 1
			sled_x = _lane_x(1)
		"simon":
			seq.append(rng.randi() % 4)
			simon_phase = "show"
			simon_t = -0.6
			seq_pos = 0
			lit = -1
		"tanks":
			time_left = TANKS_TIME
		"stack":
			cur_w = 260.0
			tower.append({"x": size.x / 2.0 - cur_w / 2.0, "w": cur_w})
			cur_x = 0.0
			cur_dir = 1.0
		"mines":
			mines_ready = false
			boom_cell = -1
			for i in MINES_W * MINES_H:
				cells.append({"mine": false, "open": false, "n": 0})
		"safe":
			var digits := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
			digits.shuffle()
			secret = digits.slice(0, SAFE_LEN)


func _finish(win: bool) -> void:
	if state == "done":
		return
	state = "done"
	won = win
	match game:
		"catch":
			reward = maxi(0, score) * 4
		"snowball":
			reward = maxi(0, score) * 5
		"memory":
			reward = maxi(30, 200 - moves * 8)
		"flakes":
			reward = maxi(0, score) * 3
		"sled":
			reward = maxi(0, score) * 5 + (50 if win else 0)
		"simon":
			reward = score * 15
		"tanks":
			reward = maxi(0, score) * 8
		"stack":
			reward = score * 10
		"mines":
			reward = 150 if win else 20
		"safe":
			reward = maxi(80, 300 - (attempts.size() - 1) * 20) if win else 20
	main.finish_minigame(game, reward)
	main.sfx("win" if win else "coin", -3.0)
	if win and GAMES[game].get("code", false) and main.smoke:
		print("SMOKE: показан секретный код ", SECRET_CODE, " в игре ", game)


# ================================================================ кадр и ввод

func _process(delta: float) -> void:
	if not visible:
		return
	position = Vector2.ZERO
	size = get_viewport_rect().size
	var dt := 0.05 if main.smoke else minf(delta, 0.05)
	t += dt
	if state == "play":
		match game:
			"catch":
				_update_catch(dt)
			"snowball":
				_update_snowball(dt)
			"memory":
				_update_memory(dt)
			"flakes":
				_update_flakes(dt)
			"sled":
				_update_sled(dt)
			"simon":
				_update_simon(dt)
			"tanks":
				_update_tanks(dt)
			"stack":
				_update_stack(dt)
			"mines":
				_update_mines(dt)
			"safe":
				_update_safe(dt)
	var keep: Array = []
	for sp in splashes:
		sp["t"] = float(sp["t"]) + dt
		if float(sp["t"]) < 0.5:
			keep.append(sp)
	splashes = keep
	exit_btn.visible = state == "play"
	again_btn.visible = state == "done"
	menu_btn.visible = state == "done"
	exit_btn.size = exit_btn.get_combined_minimum_size()
	exit_btn.position = Vector2(size.x - exit_btn.size.x - 12.0, 8.0)
	again_btn.size = again_btn.get_combined_minimum_size()
	menu_btn.size = menu_btn.get_combined_minimum_size()
	var by := size.y - 110.0
	again_btn.position = Vector2(size.x / 2.0 - again_btn.size.x - 15.0, by)
	menu_btn.position = Vector2(size.x / 2.0 + 15.0, by)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if state != "play":
		return
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_tap(mb.position)
	elif event is InputEventMouseMotion and game == "catch":
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			sack_x = clampf(mm.position.x, 60.0, size.x - 60.0)


func _tap(p: Vector2) -> void:
	match game:
		"catch":
			sack_x = clampf(p.x, 60.0, size.x - 60.0)
		"snowball":
			for i in holes.size():
				if holes[i]["up"] and p.distance_to(_hole_pos(i) + Vector2(0, -40)) < 75.0:
					_hit_hole(i)
					return
			_splash(p)
		"memory":
			for i in cards.size():
				if _card_rect(i).has_point(p):
					_open_card(i)
					return
		"flakes":
			_tap_flake(p)
		"sled":
			lane = clampi(lane + (-1 if p.x < size.x / 2.0 else 1), 0, 2)
		"simon":
			for i in 4:
				if p.distance_to(_bulb_pos(i)) < 70.0:
					_simon_press(i)
					return
		"tanks":
			_tap_tank(p)
		"stack":
			_drop_block()
		"mines":
			for i in cells.size():
				if _cell_rect(i).has_point(p):
					_open_cell(i)
					return
		"safe":
			for d in SAFE_KEYS.size():
				if _key_rect(d).has_point(p):
					_safe_digit(SAFE_KEYS[d])
					return
			if _erase_rect().has_point(p) and not guess.is_empty():
				guess.pop_back()


func _splash(p: Vector2) -> void:
	splashes.append({"p": p, "t": 0.0})
	main.sfx("pop", -12.0)


# ================================================================ «Поймай подарки»

func _sack_y() -> float:
	return size.y - 100.0


func _update_catch(dt: float) -> void:
	time_left -= dt
	var progress := clampf(1.0 - time_left / CATCH_TIME, 0.0, 1.0)
	spawn_t -= dt
	if spawn_t <= 0.0:
		spawn_t = lerpf(0.75, 0.35, progress)
		var roll := rng.randf()
		var kind := "gift" if roll < 0.68 else ("star" if roll < 0.78 else "coal")
		items.append({
			"p": Vector2(rng.randf_range(50.0, size.x - 50.0), -30.0),
			"v": rng.randf_range(230.0, 320.0) * (1.0 + progress * 0.8),
			"k": kind, "c": rng.randi() % 3, "rot": rng.randf_range(-0.4, 0.4),
		})
	if main.smoke:
		var best_y := -1.0
		for it in items:
			var ip: Vector2 = it["p"]
			if it["k"] != "coal" and ip.y > best_y and ip.y < _sack_y():
				best_y = ip.y
				sack_x = move_toward(sack_x, ip.x, 900.0 * dt)
	var keep: Array = []
	var sy := _sack_y()
	for it in items:
		var ip: Vector2 = it["p"]
		ip.y += float(it["v"]) * dt
		it["p"] = ip
		if absf(ip.x - sack_x) < 70.0 and ip.y > sy - 50.0 and ip.y < sy:
			match String(it["k"]):
				"gift":
					score += 1
				"star":
					score += 3
				"coal":
					lives -= 1
			_splash(ip)
			continue
		if ip.y < size.y + 40.0:
			keep.append(it)
	items = keep
	if time_left <= 0.0 or lives <= 0:
		_finish(lives > 0)


# ================================================================ «Снежки»

func _hole_pos(i: int) -> Vector2:
	return Vector2(size.x * (0.25 + 0.25 * (i % 3)), size.y * (0.46 + 0.28 * (i / 3)))


func _update_snowball(dt: float) -> void:
	time_left -= dt
	var progress := clampf(1.0 - time_left / SNOW_TIME, 0.0, 1.0)
	pop_t -= dt
	if pop_t <= 0.0:
		pop_t = lerpf(0.8, 0.4, progress)
		var free: Array = []
		for i in holes.size():
			if not holes[i]["up"]:
				free.append(i)
		if not free.is_empty():
			var h: Dictionary = holes[free[rng.randi() % free.size()]]
			h["up"] = true
			h["t"] = lerpf(1.3, 0.7, progress)
			h["kind"] = "enemy" if rng.randf() < 0.75 else "friend"
	for i in holes.size():
		var h: Dictionary = holes[i]
		if not h["up"]:
			continue
		h["t"] = float(h["t"]) - dt
		if main.smoke and h["kind"] == "enemy" and float(h["t"]) < 0.5:
			_hit_hole(i)
			continue
		if float(h["t"]) <= 0.0:
			h["up"] = false
	if time_left <= 0.0:
		_finish(score > 0)


func _hit_hole(i: int) -> void:
	var h: Dictionary = holes[i]
	h["up"] = false
	score += 1 if h["kind"] == "enemy" else -2
	_splash(_hole_pos(i) + Vector2(0, -40))


# ================================================================ «Ёлочные игрушки»

func _card_rect(i: int) -> Rect2:
	var cw := 130.0
	var ch := 150.0
	var gap := 18.0
	var total := Vector2(4 * cw + 3 * gap, 3 * ch + 2 * gap)
	var origin := Vector2((size.x - total.x) / 2.0, maxf(95.0, (size.y - total.y) / 2.0 + 30.0))
	return Rect2(origin + Vector2((i % 4) * (cw + gap), (i / 4) * (ch + gap)), Vector2(cw, ch))


func _open_card(i: int) -> void:
	if flip_back_t > 0.0 or i < 0 or i >= cards.size():
		return
	var c: Dictionary = cards[i]
	if c["open"] or c["done"]:
		return
	c["open"] = true
	open_cards.append(i)
	if open_cards.size() < 2:
		return
	moves += 1
	var a: Dictionary = cards[open_cards[0]]
	var b: Dictionary = cards[open_cards[1]]
	if a["type"] == b["type"]:
		a["done"] = true
		b["done"] = true
		_splash(_card_rect(open_cards[0]).get_center())
		_splash(_card_rect(open_cards[1]).get_center())
		open_cards.clear()
	else:
		flip_back_t = 0.7


func _update_memory(dt: float) -> void:
	if flip_back_t > 0.0:
		flip_back_t -= dt
		if flip_back_t <= 0.0:
			for i in open_cards:
				cards[i]["open"] = false
			open_cards.clear()
	elif main.smoke and _auto(0.3, dt):
		for i in cards.size():
			if cards[i]["done"] or cards[i]["open"]:
				continue
			for j in range(i + 1, cards.size()):
				if not cards[j]["done"] and cards[j]["type"] == cards[i]["type"]:
					_open_card(i)
					_open_card(j)
					break
			break
	for c in cards:
		if not c["done"]:
			return
	score = moves
	_finish(true)


func _auto(period: float, dt: float) -> bool:
	auto_t -= dt
	if auto_t <= 0.0:
		auto_t = period
		return true
	return false


# ================================================================ «Снежинки»

func _update_flakes(dt: float) -> void:
	time_left -= dt
	spawn_t -= dt
	if spawn_t <= 0.0:
		spawn_t = rng.randf_range(0.25, 0.45)
		var gold := rng.randf() < 0.12
		flakes.append({
			"p": Vector2(rng.randf_range(40.0, size.x - 40.0), -30.0),
			"v": rng.randf_range(70.0, 140.0) * (1.6 if gold else 1.0),
			"r": rng.randf_range(22.0, 34.0) * (0.85 if gold else 1.0),
			"gold": gold, "ph": rng.randf_range(0.0, TAU),
		})
	var keep: Array = []
	for f in flakes:
		var fp: Vector2 = f["p"]
		fp.y += float(f["v"]) * dt
		fp.x += sin(t * 1.5 + float(f["ph"])) * 40.0 * dt
		f["p"] = fp
		if fp.y < size.y + 40.0:
			keep.append(f)
	flakes = keep
	if main.smoke and _auto(0.2, dt) and not flakes.is_empty():
		_tap_flake(flakes[flakes.size() - 1]["p"])
	if time_left <= 0.0:
		_finish(score > 0)


func _tap_flake(p: Vector2) -> void:
	for i in range(flakes.size() - 1, -1, -1):
		var f: Dictionary = flakes[i]
		if p.distance_to(f["p"]) < float(f["r"]) + 18.0:
			score += 5 if f["gold"] else 1
			_splash(f["p"])
			flakes.remove_at(i)
			return


# ================================================================ «Сани Деда Мороза»

func _lane_x(i: int) -> float:
	return size.x * (0.3 + 0.2 * i)


func _sled_y() -> float:
	return size.y - 130.0


func _update_sled(dt: float) -> void:
	time_left -= dt
	var progress := clampf(1.0 - time_left / SLED_TIME, 0.0, 1.0)
	var speed := lerpf(320.0, 620.0, progress)
	road_t += speed * dt
	sled_x = move_toward(sled_x, _lane_x(lane), 1400.0 * dt)
	spawn_t -= dt
	if spawn_t <= 0.0:
		spawn_t = lerpf(0.9, 0.45, progress)
		obstacles.append({"lane": rng.randi() % 3, "y": -60.0, "k": "gift" if rng.randf() < 0.4 else "tree", "c": rng.randi() % 3})
	var sy := _sled_y()
	var keep: Array = []
	for o in obstacles:
		o["y"] = float(o["y"]) + speed * dt
		var oy := float(o["y"])
		if int(o["lane"]) == lane and absf(oy - sy) < 50.0:
			if o["k"] == "gift":
				score += 1
			else:
				lives -= 1
			_splash(Vector2(_lane_x(int(o["lane"])), oy))
			continue
		if oy < size.y + 80.0:
			keep.append(o)
	obstacles = keep
	if main.smoke:
		# Автопроверка: уходим из ряда, где близко ёлка, и едем к подарку.
		var danger := [false, false, false]
		var want := lane
		for o in obstacles:
			var oy := float(o["y"])
			if oy > sy - 260.0 and oy < sy + 20.0:
				if o["k"] == "tree":
					danger[int(o["lane"])] = true
				elif want == lane:
					want = int(o["lane"])
		if danger[want]:
			for k in 3:
				if not danger[k]:
					want = k
		lane = want
	if lives <= 0:
		_finish(false)
	elif time_left <= 0.0:
		_finish(true)


# ================================================================ «Огоньки на ёлке»

const BULB_COLS := [Color(0.95, 0.2, 0.2), Color(1.0, 0.85, 0.2), Color(0.25, 0.55, 1.0), Color(0.25, 0.9, 0.35)]


func _bulb_pos(i: int) -> Vector2:
	var c := Vector2(size.x / 2.0, size.y * 0.55)
	var offs := [Vector2(-95, -70), Vector2(95, -70), Vector2(-150, 90), Vector2(150, 90)]
	return c + offs[i]


func _update_simon(dt: float) -> void:
	simon_t += dt
	if simon_phase == "show":
		# Огоньки по очереди: 0.45 с горит, 0.2 с пауза.
		var step := int(floor(simon_t / 0.65))
		var in_step := fmod(simon_t, 0.65)
		if simon_t < 0.0:
			lit = -1
		elif step < seq.size():
			lit = int(seq[step]) if in_step < 0.45 else -1
		else:
			lit = -1
			simon_phase = "input"
			seq_pos = 0
	elif simon_phase == "input":
		if simon_t > 0.0 and lit != -1 and simon_t > 0.25:
			lit = -1
		if main.smoke and _auto(0.3, dt):
			# Автопроверка: 4 раунда правильно, потом ошибка.
			var right: int = seq[seq_pos]
			_simon_press(right if seq.size() <= 4 else (right + 1) % 4)


func _simon_press(i: int) -> void:
	if simon_phase != "input":
		return
	lit = i
	simon_t = 0.0
	if i != int(seq[seq_pos]):
		_splash(_bulb_pos(i))
		_finish(score >= 5)
		return
	seq_pos += 1
	if seq_pos >= seq.size():
		score += 1
		if score >= 12:
			_finish(true)
			return
		seq.append(rng.randi() % 4)
		simon_phase = "show"
		simon_t = -0.8


# ================================================================ «Танковый тир»

func _update_tanks(dt: float) -> void:
	time_left -= dt
	var progress := clampf(1.0 - time_left / TANKS_TIME, 0.0, 1.0)
	spawn_t -= dt
	if spawn_t <= 0.0:
		spawn_t = lerpf(1.2, 0.6, progress)
		var row := rng.randi() % 3
		var dir := 1.0 if rng.randf() < 0.5 else -1.0
		targets.append({
			"x": -90.0 if dir > 0 else size.x + 90.0, "row": row, "dir": dir,
			"v": rng.randf_range(130.0, 230.0) * (1.0 + progress * 0.6),
			"hp": 2, "friend": rng.randf() < 0.18, "hurt": 0.0,
		})
	var keep: Array = []
	for tk in targets:
		tk["x"] = float(tk["x"]) + float(tk["v"]) * float(tk["dir"]) * dt
		tk["hurt"] = maxf(0.0, float(tk["hurt"]) - dt)
		var x := float(tk["x"])
		if x > -120.0 and x < size.x + 120.0:
			keep.append(tk)
	targets = keep
	if main.smoke and _auto(0.25, dt):
		for tk in targets:
			if not tk["friend"]:
				_tap_tank(_tank_pos(tk))
				break
	if time_left <= 0.0:
		_finish(score > 0)


func _tank_pos(tk: Dictionary) -> Vector2:
	return Vector2(float(tk["x"]), size.y * (0.38 + 0.2 * int(tk["row"])))


func _tap_tank(p: Vector2) -> void:
	for i in range(targets.size() - 1, -1, -1):
		var tk: Dictionary = targets[i]
		var tp := _tank_pos(tk)
		if absf(p.x - tp.x) < 70.0 and absf(p.y - tp.y) < 45.0:
			_splash(tp)
			if tk["friend"]:
				score -= 2
				targets.remove_at(i)
				return
			tk["hp"] = int(tk["hp"]) - 1
			tk["hurt"] = 0.15
			if int(tk["hp"]) <= 0:
				score += 1
				splashes.append({"p": tp, "t": 0.0, "boom": true})
				targets.remove_at(i)
			return
	_splash(p)


# ================================================================ «Снежная башня»

const BLOCK_H := 44.0


func _block_y(level: int) -> float:
	# Башня растёт вверх; когда высокая — «камера» поднимается.
	var base := size.y - 90.0
	var shift := maxf(0.0, (tower.size() - 7) * BLOCK_H)
	return base - level * BLOCK_H + shift


func _update_stack(dt: float) -> void:
	var speed := 260.0 + tower.size() * 18.0
	cur_x += cur_dir * speed * dt
	if cur_x + cur_w > size.x - 40.0:
		cur_dir = -1.0
	elif cur_x < 40.0:
		cur_dir = 1.0
	var keep: Array = []
	for f in falling:
		f["y"] = float(f["y"]) + 500.0 * dt
		if float(f["y"]) < size.y + 60.0:
			keep.append(f)
	falling = keep
	if main.smoke:
		var top: Dictionary = tower[tower.size() - 1]
		if absf(cur_x - float(top["x"])) < 12.0 or tower.size() > 9:
			_drop_block()


func _drop_block() -> void:
	var top: Dictionary = tower[tower.size() - 1]
	var tx := float(top["x"])
	var tw := float(top["w"])
	var left := maxf(cur_x, tx)
	var right := minf(cur_x + cur_w, tx + tw)
	var y := _block_y(tower.size())
	if right - left <= 6.0:
		falling.append({"x": cur_x, "w": cur_w, "y": y})
		_finish(score >= 8)
		return
	if cur_x < left:
		falling.append({"x": cur_x, "w": left - cur_x, "y": y})
	if cur_x + cur_w > right:
		falling.append({"x": right, "w": cur_x + cur_w - right, "y": y})
	cur_w = right - left
	tower.append({"x": left, "w": cur_w})
	score += 1
	_splash(Vector2(left + cur_w / 2.0, y))
	cur_x = 40.0 if cur_dir < 0.0 else size.x - 40.0 - cur_w
	if score >= 25:
		_finish(true)


# ================================================================ «Минное поле»

func _cell_rect(i: int) -> Rect2:
	var cs := minf(96.0, (size.y - 200.0) / MINES_H)
	var total := Vector2(MINES_W * cs, MINES_H * cs)
	var origin := Vector2((size.x - total.x) / 2.0, 110.0)
	return Rect2(origin + Vector2((i % MINES_W) * cs, (i / MINES_W) * cs), Vector2(cs, cs)).grow(-4.0)


func _neighbors(i: int) -> Array:
	var out: Array = []
	var cx := i % MINES_W
	var cy := i / MINES_W
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nx := cx + dx
			var ny := cy + dy
			if nx >= 0 and ny >= 0 and nx < MINES_W and ny < MINES_H:
				out.append(ny * MINES_W + nx)
	return out


func _place_mines(safe_cell: int) -> void:
	# Мины расставляются после первого нажатия — первая клетка всегда без мины.
	var forbidden := _neighbors(safe_cell)
	forbidden.append(safe_cell)
	var placed := 0
	while placed < MINES_N:
		var k := rng.randi() % cells.size()
		if k in forbidden or cells[k]["mine"]:
			continue
		cells[k]["mine"] = true
		placed += 1
	for i in cells.size():
		var n := 0
		for j in _neighbors(i):
			if cells[j]["mine"]:
				n += 1
		cells[i]["n"] = n
	mines_ready = true


func _open_cell(i: int) -> void:
	if not mines_ready:
		_place_mines(i)
	var c: Dictionary = cells[i]
	if c["open"]:
		return
	c["open"] = true
	if c["mine"]:
		boom_cell = i
		splashes.append({"p": _cell_rect(i).get_center(), "t": 0.0, "boom": true})
		for cc in cells:
			if cc["mine"]:
				cc["open"] = true
		_finish(false)
		return
	if int(c["n"]) == 0:
		for j in _neighbors(i):
			if not cells[j]["open"]:
				_open_cell(j)
	var left := 0
	for cc in cells:
		if not cc["mine"] and not cc["open"]:
			left += 1
	if left == 0:
		_finish(true)


func _update_mines(dt: float) -> void:
	if main.smoke and _auto(0.2, dt):
		if not mines_ready:
			_open_cell(17)
			return
		for i in cells.size():
			if not cells[i]["open"] and not cells[i]["mine"]:
				_open_cell(i)
				return


# ================================================================ «Сейф Деда Мороза»

func _key_rect(d: int) -> Rect2:
	# 10 кнопок цифр: два ряда по 5.
	var kw := 96.0
	var gap := 12.0
	var x0 := size.x / 2.0 + 40.0
	return Rect2(Vector2(x0 + (d % 5) * (kw + gap), size.y * 0.33 + (d / 5) * (kw + gap)), Vector2(kw, kw))


func _erase_rect() -> Rect2:
	var r := _key_rect(5)
	return Rect2(Vector2(r.position.x, r.end.y + 14.0), Vector2(5 * 96.0 + 4 * 12.0, 70.0))


func _safe_digit(d: int) -> void:
	if d in guess or guess.size() >= SAFE_LEN:
		return
	guess.append(d)
	if guess.size() < SAFE_LEN:
		return
	# st: 2 — цифра на своём месте (зелёная), 1 — цифра есть, но не тут (жёлтая), 0 — нет такой.
	var green := 0
	var yellow := 0
	var st: Array = []
	for i in SAFE_LEN:
		if guess[i] == secret[i]:
			green += 1
			st.append(2)
		elif guess[i] in secret:
			yellow += 1
			st.append(1)
		else:
			st.append(0)
	attempts.append({"g": guess.duplicate(), "green": green, "yellow": yellow, "st": st})
	guess.clear()
	if green == SAFE_LEN:
		_finish(true)
	elif attempts.size() >= SAFE_TRIES:
		_finish(false)


func _update_safe(dt: float) -> void:
	if main.smoke and _auto(0.3, dt):
		# Автопроверка: первая попытка наугад, вторая — правильная.
		if attempts.is_empty():
			# Те же цифры, но со сдвигом — заведомо неверный код.
			var wrong: Array = secret.slice(1)
			wrong.append(secret[0])
			_safe_digit(wrong[guess.size()])
		else:
			_safe_digit(secret[guess.size()])


# ================================================================ рисование: общее

func _draw() -> void:
	_draw_sky()
	match game:
		"catch":
			_draw_catch()
		"snowball":
			_draw_snowball()
		"memory":
			_draw_memory()
		"flakes":
			_draw_flakes()
		"sled":
			_draw_sled()
		"simon":
			_draw_simon()
		"tanks":
			_draw_tanks()
		"stack":
			_draw_stack()
		"mines":
			_draw_mines()
		"safe":
			_draw_safe()
	for sp in splashes:
		var k := float(sp["t"]) / 0.5
		if sp.get("boom", false):
			_glow(sp["p"], 30.0 + 60.0 * k, Color(1.0, 0.55, 0.1, 0.8 * (1.0 - k)))
			draw_circle(sp["p"], 20.0 + 30.0 * k, Color(1.0, 0.9, 0.5, 0.8 * (1.0 - k)))
		else:
			draw_circle(sp["p"], 10.0 + 30.0 * k, Color(1, 1, 1, 0.6 * (1.0 - k)))
			for a in 6:
				var d := Vector2.from_angle(a * TAU / 6.0 + float(sp["t"])) * (18.0 + 40.0 * k)
				draw_circle(sp["p"] + d, 4.0 * (1.0 - k), Color(1, 1, 1, 0.9 * (1.0 - k)))
	_draw_top_bar()
	if state == "done":
		_draw_result()


func _glow(p: Vector2, r: float, col: Color) -> void:
	for i in 4:
		var k := 1.0 - i * 0.22
		draw_circle(p, r * k, Color(col.r, col.g, col.b, col.a * 0.25))


func _draw_sky() -> void:
	# Ночное небо с градиентом, луна, звёзды, снежные холмы с домиками и снегопад.
	var w := size.x
	var h := size.y
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color(0.03, 0.05, 0.16), Color(0.05, 0.06, 0.2), Color(0.20, 0.16, 0.38), Color(0.14, 0.12, 0.32)]))
	for i in 50:
		var sp := Vector2(fmod(i * 233.7, w), fmod(i * 97.3, h * 0.55))
		var tw := 0.3 + 0.7 * absf(sin(t * 1.3 + i))
		draw_circle(sp, 1.2 + (i % 3) * 0.5, Color(1, 1, 1, tw))
	var moon := Vector2(w * 0.86, 140.0)
	_glow(moon, 110.0, Color(1.0, 0.95, 0.7, 0.35))
	draw_circle(moon, 44.0, Color(1.0, 0.96, 0.82))
	draw_circle(moon + Vector2(-12, -8), 8.0, Color(0.92, 0.88, 0.72))
	draw_circle(moon + Vector2(10, 12), 6.0, Color(0.92, 0.88, 0.72))
	# Дальние холмы.
	var far := PackedVector2Array([Vector2(0, h)])
	for i in 25:
		var x := w * i / 24.0
		far.append(Vector2(x, h * 0.72 + sin(i * 0.9) * 22.0 + cos(i * 0.37) * 18.0))
	far.append(Vector2(w, h))
	draw_colored_polygon(far, Color(0.62, 0.68, 0.86))
	# Домики с окнами.
	for i in 5:
		var hx := w * (0.08 + 0.21 * i)
		var hy := h * 0.72 + sin(i * 2.1) * 10.0
		draw_rect(Rect2(hx - 26, hy - 40, 52, 40), Color(0.22, 0.18, 0.28))
		draw_colored_polygon(PackedVector2Array([Vector2(hx - 34, hy - 40), Vector2(hx + 34, hy - 40), Vector2(hx, hy - 70)]), Color(0.92, 0.95, 1.0))
		var lamp := 0.75 + 0.25 * sin(t * 2.0 + i)
		draw_rect(Rect2(hx - 16, hy - 30, 12, 12), Color(1.0, 0.8, 0.35, lamp))
		draw_rect(Rect2(hx + 4, hy - 30, 12, 12), Color(1.0, 0.8, 0.35, lamp))
	# Ближние сугробы.
	var near := PackedVector2Array([Vector2(0, h)])
	for i in 25:
		var x := w * i / 24.0
		near.append(Vector2(x, h * 0.84 + sin(i * 1.3 + 1.0) * 16.0))
	near.append(Vector2(w, h))
	draw_colored_polygon(near, Color(0.90, 0.93, 1.0))
	# Снегопад одной командой.
	var snow := PackedVector2Array()
	for i in 90:
		var x := fmod(i * 131.7 + sin(t * 0.7 + i) * 25.0 + t * 15.0 + 1000.0, w)
		var y := fmod(i * 71.9 + t * 45.0, h)
		snow.append(Vector2(x, y))
		snow.append(Vector2(x + 4.0, y))
	draw_multiline(snow, Color(1, 1, 1, 0.8), 4.0)


func _draw_top_bar() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, size.x, 80), Color(0, 0, 0, 0.45))
	draw_line(Vector2(0, 80), Vector2(size.x, 80), Color(1.0, 0.85, 0.3, 0.6), 2.0)
	var info: Dictionary = GAMES[game]
	draw_string(font, Vector2(20, 52), info["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1.0, 0.85, 0.35))
	var line := ""
	var tl := ceili(maxf(0.0, time_left))
	match game:
		"catch", "sled":
			line = "Очки: %d   Жизни: %d   Время: %d" % [score, lives, tl]
		"snowball", "flakes", "tanks":
			line = "Очки: %d   Время: %d" % [score, tl]
		"memory":
			line = "Ходов: %d   Награда сейчас: %d монет" % [moves, maxi(30, 200 - moves * 8)]
		"simon":
			line = "Раунд: %d   %s" % [score + 1, "Смотри!" if simon_phase == "show" else "Повтори!"]
		"stack":
			line = "Этажей: %d" % score
		"mines":
			line = "Мин на поле: %d" % MINES_N
		"safe":
			line = "Попытка: %d из %d" % [mini(SAFE_TRIES, attempts.size() + 1), SAFE_TRIES]
	draw_string(font, Vector2(0, 52), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, Color.WHITE)


func _draw_result() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.65))
	var has_code: bool = won and GAMES[game].get("code", false)
	var cy := size.y / 2.0 - (90.0 if has_code else 40.0)
	var title := "ПОБЕДА!" if won else "Игра окончена!"
	draw_string(font, Vector2(0, cy - 40.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 50, Color(1.0, 0.85, 0.35))
	draw_string(font, Vector2(0, cy + 15.0), "Награда: +%d монет   (всего %d)" % [reward, main.coins()], HORIZONTAL_ALIGNMENT_CENTER, size.x, 30, Color(1.0, 0.85, 0.3))
	if game == "safe" and not won:
		var code_str := ""
		for dg in secret:
			code_str += str(dg)
		draw_string(font, Vector2(0, cy + 55.0), "Код сейфа был: %s" % code_str, HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Color.WHITE)
	if has_code:
		# Секретный код за победу.
		var panel := Rect2(Vector2(size.x / 2.0 - 300.0, cy + 40.0), Vector2(600.0, 190.0))
		_glow(panel.get_center(), 320.0, Color(1.0, 0.85, 0.3, 0.3))
		draw_rect(panel, Color(0.55, 0.08, 0.1))
		draw_rect(panel, Color(1.0, 0.85, 0.3), false, 5.0)
		draw_string(font, Vector2(panel.position.x, panel.position.y + 45.0), "СЕКРЕТНЫЙ КОД:", HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 28, Color.WHITE)
		draw_string(font, Vector2(panel.position.x, panel.position.y + 120.0), SECRET_CODE, HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 72, Color(1.0, 0.9, 0.4))
		draw_string(font, Vector2(panel.position.x, panel.position.y + 168.0), PRIZE_TEXT, HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 32, Color.WHITE)
		_draw_star(panel.position + Vector2(40, 40), 22.0, Color(1.0, 0.85, 0.3))
		_draw_star(panel.position + Vector2(panel.size.x - 40, 40), 22.0, Color(1.0, 0.85, 0.3))


# ================================================================ рисование: предметы

func _draw_gift_box(p: Vector2, s: float, col_idx: int) -> void:
	var cols := [Color(0.85, 0.12, 0.12), Color(0.15, 0.45, 0.85), Color(0.15, 0.6, 0.25)]
	var col: Color = cols[col_idx % 3]
	var ribbon := Color(1.0, 0.85, 0.2)
	draw_rect(Rect2(p + Vector2(-14, -10) * s, Vector2(32, 30) * s), Color(0, 0, 0, 0.2))
	draw_rect(Rect2(p - Vector2(16, 14) * s, Vector2(32, 30) * s), col)
	draw_rect(Rect2(p - Vector2(16, 14) * s, Vector2(32, 6) * s), col.lightened(0.2))
	draw_rect(Rect2(p - Vector2(4, 14) * s, Vector2(8, 30) * s), ribbon)
	draw_rect(Rect2(p - Vector2(16, 3) * s, Vector2(32, 7) * s), ribbon)
	draw_circle(p + Vector2(-7, -18) * s, 6.0 * s, ribbon)
	draw_circle(p + Vector2(7, -18) * s, 6.0 * s, ribbon)
	draw_circle(p + Vector2(0, -15) * s, 3.5 * s, ribbon.darkened(0.2))


func _draw_star(p: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(p + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, col)


func _draw_snowflake(p: Vector2, r: float, col: Color, rot: float) -> void:
	for a in 3:
		var d := Vector2.from_angle(rot + a * PI / 3.0) * r
		draw_line(p - d, p + d, col, maxf(2.0, r * 0.14))
		for sv in [-1.0, 1.0]:
			var sg: float = sv
			var tip: Vector2 = p + d * 0.6 * sg
			var br := Vector2.from_angle(rot + a * PI / 3.0 + 0.7) * r * 0.3
			var br2 := Vector2.from_angle(rot + a * PI / 3.0 - 0.7) * r * 0.3
			draw_line(tip, tip + br * sg, col, maxf(1.5, r * 0.1))
			draw_line(tip, tip + br2 * sg, col, maxf(1.5, r * 0.1))
	draw_circle(p, r * 0.18, col)


func _draw_xmas_tree(p: Vector2, s: float) -> void:
	draw_rect(Rect2(p + Vector2(-14, 40) * s, Vector2(28, 30) * s), Color(0.42, 0.26, 0.12))
	for i in 4:
		var w := (120.0 - i * 26.0) * s
		var y0 := p.y + (50.0 - i * 48.0) * s
		var tri := PackedVector2Array([Vector2(p.x - w, y0), Vector2(p.x + w, y0), Vector2(p.x, y0 - 80.0 * s)])
		draw_colored_polygon(tri, Color(0.08, 0.40 + i * 0.05, 0.18))
		draw_line(Vector2(p.x - w * 0.8, y0 - 4.0 * s), Vector2(p.x + w * 0.8, y0 - 4.0 * s), Color(0.9, 0.95, 1.0, 0.8), 5.0 * s)
	var top := p + Vector2(0, -170) * s
	_glow(top, 50.0 * s, Color(1.0, 0.85, 0.3, 0.5))
	_draw_star(top, 26.0 * s, Color(1.0, 0.85, 0.2))


func _draw_tank_side(p: Vector2, dir: float, body: Color, flag: Color, hurt: bool) -> void:
	# Танк сбоку: гусеница с катками, корпус, башня, ствол.
	var b := body.lerp(Color.WHITE, 0.5) if hurt else body
	draw_rect(Rect2(p + Vector2(-60, 8), Vector2(120, 26)), Color(0.12, 0.12, 0.12))
	for i in 6:
		draw_circle(p + Vector2(-50 + i * 20, 21), 9.0, Color(0.3, 0.3, 0.28))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-58, 8), p + Vector2(58, 8), p + Vector2(48, -14), p + Vector2(-52, -14)]), b)
	draw_rect(Rect2(p + Vector2(-28, -36), Vector2(50, 24)), b.darkened(0.1))
	draw_line(p + Vector2(10 * dir, -26), p + Vector2(78 * dir, -28), b.darkened(0.3), 8.0)
	draw_line(p + Vector2(-4, -36), p + Vector2(-4, -66), Color(0.2, 0.2, 0.2), 3.0)
	draw_rect(Rect2(p + Vector2(-4, -66), Vector2(26, 16)), flag)


func _draw_snowman_head(head: Vector2) -> void:
	draw_circle(head + Vector2(0, 34), 32.0, Color(0.97, 0.98, 1.0))
	draw_circle(head, 25.0, Color(0.97, 0.98, 1.0))
	draw_circle(head + Vector2(-8, -4), 3.5, Color(0.1, 0.1, 0.1))
	draw_circle(head + Vector2(8, -4), 3.5, Color(0.1, 0.1, 0.1))
	draw_colored_polygon(PackedVector2Array([head + Vector2(-2, 2), head + Vector2(-2, 9), head + Vector2(20, 5)]), Color(1.0, 0.5, 0.1))
	draw_rect(Rect2(head + Vector2(-20, 18), Vector2(40, 8)), Color(0.85, 0.1, 0.1))
	draw_colored_polygon(PackedVector2Array([head + Vector2(-20, -18), head + Vector2(20, -18), head + Vector2(4, -50)]), Color(0.85, 0.1, 0.1))
	draw_rect(Rect2(head + Vector2(-22, -22), Vector2(44, 8)), Color.WHITE)
	draw_circle(head + Vector2(4, -52), 7.0, Color.WHITE)


# ================================================================ рисование: игры

func _draw_catch() -> void:
	for it in items:
		var p: Vector2 = it["p"]
		match String(it["k"]):
			"gift":
				_glow(p, 34.0, Color(1.0, 0.9, 0.5, 0.25))
				_draw_gift_box(p, 1.1, int(it["c"]))
			"star":
				_glow(p, 40.0, Color(1.0, 0.85, 0.3, 0.5))
				_draw_star(p, 24.0, Color(1.0, 0.85, 0.2))
			"coal":
				draw_circle(p, 17.0, Color(0.1, 0.1, 0.1))
				draw_circle(p + Vector2(-5, -5), 6.0, Color(0.28, 0.28, 0.3))
				draw_circle(p + Vector2(6, 4), 3.0, Color(0.9, 0.3, 0.1, 0.7))
	var sp := Vector2(sack_x, _sack_y())
	draw_circle(sp + Vector2(6, 30), 60.0, Color(0, 0, 0, 0.25))
	draw_circle(sp + Vector2(0, 20), 58.0, Color(0.62, 0.08, 0.08))
	draw_circle(sp + Vector2(-8, 12), 50.0, Color(0.78, 0.12, 0.12))
	draw_circle(sp + Vector2(-24, 0), 14.0, Color(0.9, 0.3, 0.3, 0.5))
	draw_rect(Rect2(sp + Vector2(-62, -42), Vector2(124, 24)), Color(0.95, 0.95, 0.97))
	draw_rect(Rect2(sp + Vector2(-62, -24), Vector2(124, 5)), Color(0.8, 0.82, 0.88))
	_draw_star(sp + Vector2(0, 30), 16.0, Color(1.0, 0.85, 0.2))
	draw_line(sp + Vector2(30, -42), sp + Vector2(48, -70), Color(0.85, 0.7, 0.3), 5.0)


func _draw_snowball() -> void:
	for i in holes.size():
		var hp := _hole_pos(i)
		var h: Dictionary = holes[i]
		if h["up"]:
			var head := hp + Vector2(0, -50)
			if h["kind"] == "enemy":
				draw_rect(Rect2(head + Vector2(-30, 14), Vector2(60, 46)), Color(0.33, 0.38, 0.25))
				draw_rect(Rect2(head + Vector2(-20, 16), Vector2(40, 40)), Color(0.27, 0.31, 0.19))
				draw_circle(head, 26.0, Color(0.93, 0.79, 0.66))
				draw_circle(head + Vector2(0, -12), 29.0, Color(0.30, 0.34, 0.22))
				draw_rect(Rect2(head + Vector2(-29, -14), Vector2(58, 7)), Color(0.85, 0.2, 0.2))
				draw_circle(head + Vector2(-9, 4), 3.5, Color(0.1, 0.1, 0.1))
				draw_circle(head + Vector2(9, 4), 3.5, Color(0.1, 0.1, 0.1))
				draw_line(head + Vector2(-8, 15), head + Vector2(8, 15), Color(0.4, 0.2, 0.15), 3.0)
			else:
				_draw_snowman_head(head)
		# Снежная крепость.
		draw_circle(hp + Vector2(-38, 12), 42.0, Color(0.80, 0.86, 0.96))
		draw_circle(hp + Vector2(38, 12), 42.0, Color(0.80, 0.86, 0.96))
		draw_circle(hp + Vector2(0, 22), 52.0, Color(0.95, 0.97, 1.0))
		draw_circle(hp + Vector2(-14, 8), 14.0, Color(1, 1, 1, 0.8))


func _draw_ornament(p: Vector2, kind: int) -> void:
	match kind:
		0:
			_glow(p, 48.0, Color(1.0, 0.3, 0.3, 0.4))
			draw_circle(p, 32.0, Color(0.9, 0.15, 0.15))
			draw_arc(p, 24.0, 0.3, 2.8, 16, Color(1.0, 0.85, 0.3), 4.0)
			draw_circle(p + Vector2(-11, -11), 8.0, Color(1, 1, 1, 0.55))
			draw_rect(Rect2(p + Vector2(-7, -42), Vector2(14, 10)), Color(0.85, 0.75, 0.35))
		1:
			_glow(p, 48.0, Color(1.0, 0.85, 0.3, 0.5))
			_draw_star(p, 38.0, Color(1.0, 0.82, 0.15))
			_draw_star(p, 18.0, Color(1.0, 0.95, 0.6))
		2:
			draw_colored_polygon(PackedVector2Array([p + Vector2(-32, 24), p + Vector2(32, 24), p + Vector2(18, -22), p + Vector2(-18, -22)]), Color(0.2, 0.45, 0.9))
			draw_circle(p + Vector2(0, -24), 16.0, Color(0.2, 0.45, 0.9))
			draw_rect(Rect2(p + Vector2(-32, 18), Vector2(64, 6)), Color(1.0, 0.85, 0.3))
			draw_circle(p + Vector2(0, 30), 8.0, Color(1.0, 0.85, 0.2))
			draw_circle(p + Vector2(-8, -24), 5.0, Color(1, 1, 1, 0.5))
		3:
			_glow(p, 46.0, Color(0.6, 0.85, 1.0, 0.4))
			_draw_snowflake(p, 36.0, Color(0.75, 0.9, 1.0), 0.0)
		4:
			_draw_gift_box(p + Vector2(0, 6), 1.7, 2)
		5:
			draw_line(p + Vector2(10, 36), p + Vector2(10, -14), Color.WHITE, 13.0)
			draw_arc(p + Vector2(-6, -14), 16.0, PI, TAU, 16, Color.WHITE, 13.0)
			for k in 4:
				draw_line(p + Vector2(4, 28 - k * 13), p + Vector2(16, 22 - k * 13), Color(0.9, 0.1, 0.1), 5.0)


func _draw_memory() -> void:
	for i in cards.size():
		var r := _card_rect(i)
		var c: Dictionary = cards[i]
		draw_rect(Rect2(r.position + Vector2(5, 6), r.size), Color(0, 0, 0, 0.3))
		if c["open"] or c["done"]:
			draw_rect(r, Color(0.96, 0.97, 1.0) if not c["done"] else Color(0.86, 1.0, 0.86))
			_draw_ornament(r.get_center(), int(c["type"]))
		else:
			draw_rect(r, Color(0.62, 0.08, 0.10))
			draw_rect(r.grow(-8.0), Color(0.80, 0.16, 0.16))
			_draw_snowflake(r.get_center(), 30.0, Color(1, 1, 1, 0.35), t * 0.3)
			_draw_star(r.get_center(), 20.0, Color(1.0, 0.85, 0.3))
		draw_rect(r, Color(1.0, 0.85, 0.3), false, 3.0)


func _draw_flakes() -> void:
	for f in flakes:
		var p: Vector2 = f["p"]
		var r := float(f["r"])
		if f["gold"]:
			_glow(p, r * 1.8, Color(1.0, 0.85, 0.3, 0.5))
			_draw_snowflake(p, r, Color(1.0, 0.85, 0.3), t + float(f["ph"]))
		else:
			_glow(p, r * 1.5, Color(0.7, 0.85, 1.0, 0.25))
			_draw_snowflake(p, r, Color(0.92, 0.97, 1.0), t * 0.7 + float(f["ph"]))


func _draw_sled() -> void:
	# Снежная дорога с тремя рядами.
	var top := 90.0
	draw_rect(Rect2(_lane_x(0) - size.x * 0.12, top, size.x * 0.64, size.y - top), Color(0.88, 0.92, 1.0, 0.92))
	for k in 2:
		var lx := (_lane_x(k) + _lane_x(k + 1)) / 2.0
		var y := fmod(road_t, 80.0) + top - 80.0
		while y < size.y:
			draw_line(Vector2(lx, y), Vector2(lx, y + 40.0), Color(0.6, 0.7, 0.9), 4.0)
			y += 80.0
	for o in obstacles:
		var p := Vector2(_lane_x(int(o["lane"])), float(o["y"]))
		if o["k"] == "gift":
			_glow(p, 40.0, Color(1.0, 0.9, 0.5, 0.35))
			_draw_gift_box(p, 1.3, int(o["c"]))
		else:
			_draw_xmas_tree(p + Vector2(0, 10), 0.35)
	# Сани с Дедом Морозом.
	var sp := Vector2(sled_x, _sled_y())
	draw_rect(Rect2(sp + Vector2(-46, 30), Vector2(92, 6)), Color(0.85, 0.7, 0.3))
	draw_arc(sp + Vector2(46, 22), 10.0, -PI / 2.0, PI / 2.0, 10, Color(0.85, 0.7, 0.3), 5.0)
	draw_colored_polygon(PackedVector2Array([sp + Vector2(-44, 26), sp + Vector2(44, 26), sp + Vector2(36, -6), sp + Vector2(-48, -10)]), Color(0.75, 0.1, 0.1))
	draw_line(sp + Vector2(-44, 0), sp + Vector2(40, 0), Color(1.0, 0.85, 0.3), 4.0)
	draw_circle(sp + Vector2(-8, -22), 20.0, Color(0.8, 0.1, 0.1))
	draw_circle(sp + Vector2(-8, -48), 13.0, Color(0.95, 0.8, 0.7))
	draw_circle(sp + Vector2(-8, -38), 12.0, Color.WHITE)
	draw_colored_polygon(PackedVector2Array([sp + Vector2(-22, -54), sp + Vector2(6, -54), sp + Vector2(-16, -78)]), Color(0.8, 0.1, 0.1))
	draw_circle(sp + Vector2(-16, -78), 5.0, Color.WHITE)
	_draw_gift_box(sp + Vector2(24, -12), 0.8, 1)


func _draw_simon() -> void:
	var c := Vector2(size.x / 2.0, size.y * 0.55)
	_draw_xmas_tree(c + Vector2(0, 60), 1.3)
	for i in 4:
		var p := _bulb_pos(i)
		var col: Color = BULB_COLS[i]
		var on := lit == i
		if on:
			_glow(p, 110.0, Color(col.r, col.g, col.b, 0.8))
		draw_circle(p, 52.0, col if on else col.darkened(0.55))
		draw_circle(p + Vector2(-16, -16), 14.0, Color(1, 1, 1, 0.6 if on else 0.2))
		draw_rect(Rect2(p + Vector2(-12, -64), Vector2(24, 14)), Color(0.85, 0.75, 0.35))


func _draw_tanks() -> void:
	for row in 3:
		var y := size.y * (0.38 + 0.2 * row) + 36.0
		draw_rect(Rect2(0, y, size.x, 10), Color(0.85, 0.9, 1.0, 0.5))
	for tk in targets:
		var p := _tank_pos(tk)
		var friend: bool = tk["friend"]
		var body := Color(0.34, 0.40, 0.25) if friend else Color(0.38, 0.36, 0.32)
		var flag := Color(1.0, 0.85, 0.1) if friend else Color(0.85, 0.15, 0.1)
		_draw_tank_side(p, float(tk["dir"]), body, flag, float(tk["hurt"]) > 0.0)
		if not friend and int(tk["hp"]) < 2:
			_glow(p + Vector2(-20, -40), 22.0, Color(0.3, 0.3, 0.3, 0.6))


func _draw_stack() -> void:
	draw_rect(Rect2(0, _block_y(0) + BLOCK_H, size.x, 20), Color(0.95, 0.97, 1.0))
	for i in tower.size():
		var b: Dictionary = tower[i]
		_draw_snow_block(float(b["x"]), _block_y(i), float(b["w"]))
	for f in falling:
		_draw_snow_block(float(f["x"]), float(f["y"]), float(f["w"]))
	if state == "play":
		_draw_snow_block(cur_x, _block_y(tower.size()), cur_w)
	elif not tower.is_empty():
		# Снеговик на вершине готовой башни.
		var top: Dictionary = tower[tower.size() - 1]
		var hx := float(top["x"]) + float(top["w"]) / 2.0
		_draw_snowman_head(Vector2(hx, _block_y(tower.size() - 1) - 30.0))


func _draw_snow_block(x: float, y: float, w: float) -> void:
	var r := Rect2(x, y, w, BLOCK_H - 4.0)
	draw_rect(Rect2(r.position + Vector2(4, 5), r.size), Color(0, 0, 0, 0.2))
	draw_rect(r, Color(0.86, 0.91, 1.0))
	draw_rect(Rect2(r.position, Vector2(w, 10)), Color(1, 1, 1))
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 8), Vector2(w, 8)), Color(0.70, 0.78, 0.95))


func _draw_mines() -> void:
	var font := ThemeDB.fallback_font
	var num_cols := [Color.WHITE, Color(0.2, 0.5, 1.0), Color(0.1, 0.65, 0.2), Color(0.9, 0.2, 0.2), Color(0.5, 0.1, 0.7), Color(0.6, 0.3, 0.1), Color(0.1, 0.6, 0.6), Color.BLACK, Color.GRAY]
	for i in cells.size():
		var r := _cell_rect(i)
		var c: Dictionary = cells[i]
		if not c["open"]:
			draw_rect(r, Color(0.88, 0.93, 1.0))
			draw_rect(Rect2(r.position, Vector2(r.size.x, 8)), Color.WHITE)
			draw_rect(Rect2(r.position + Vector2(0, r.size.y - 8), Vector2(r.size.x, 8)), Color(0.70, 0.78, 0.92))
		elif c["mine"]:
			draw_rect(r, Color(0.7, 0.15, 0.1) if i == boom_cell else Color(0.45, 0.4, 0.38))
			var m := r.get_center()
			for a in 4:
				var d := Vector2.from_angle(a * PI / 4.0) * r.size.x * 0.32
				draw_line(m - d, m + d, Color(0.1, 0.1, 0.1), 4.0)
			draw_circle(m, r.size.x * 0.22, Color(0.12, 0.12, 0.12))
			draw_circle(m + Vector2(-5, -5), 4.0, Color(1, 1, 1, 0.6))
		else:
			draw_rect(r, Color(0.55, 0.45, 0.35))
			draw_rect(r.grow(-3.0), Color(0.62, 0.52, 0.40))
			var n := int(c["n"])
			if n > 0:
				draw_string(font, Vector2(r.position.x, r.get_center().y + 14.0), str(n), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 40, num_cols[n])


func _hint_text(st: Array) -> String:
	# Подсказка словами: какая по счёту цифра верная, какая «почти».
	var ok := PackedStringArray()
	var near := PackedStringArray()
	for i in st.size():
		if int(st[i]) == 2:
			ok.append(str(i + 1))
		elif int(st[i]) == 1:
			near.append(str(i + 1))
	if ok.size() == st.size():
		return "Все верно — открыто!"
	var parts := PackedStringArray()
	if not ok.is_empty():
		parts.append("%s-я верно" % ", ".join(ok))
	if not near.is_empty():
		parts.append("%s-я почти" % ", ".join(near))
	if parts.is_empty():
		return "Мимо — таких цифр нет"
	return ";  ".join(parts)


func _draw_safe() -> void:
	var font := ThemeDB.fallback_font
	# Сейф слева с попытками: цифры подсвечены, справа подсказка словами.
	var bw := minf(720.0, size.x / 2.0 + 10.0)
	var box := Rect2(Vector2(size.x / 2.0 + 20.0 - bw, 92.0), Vector2(bw, size.y - 104.0))
	draw_rect(Rect2(box.position + Vector2(8, 10), box.size), Color(0, 0, 0, 0.3))
	draw_rect(box, Color(0.35, 0.37, 0.42))
	draw_rect(box.grow(-10.0), Color(0.25, 0.27, 0.32))
	draw_rect(box, Color(1.0, 0.85, 0.3), false, 4.0)
	draw_string(font, Vector2(box.position.x, box.position.y + 34.0), "Попытки", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 24, Color(1.0, 0.85, 0.35))
	# Легенда цветов.
	var ly := box.position.y + 62.0
	draw_rect(Rect2(box.position + Vector2(24, 44), Vector2(22, 22)), Color(0.2, 0.75, 0.3))
	draw_string(font, Vector2(box.position.x + 52.0, ly), "верно", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	draw_rect(Rect2(box.position + Vector2(130, 44), Vector2(22, 22)), Color(0.9, 0.72, 0.1))
	draw_string(font, Vector2(box.position.x + 158.0, ly), "почти (цифра есть, но не тут)", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	draw_rect(Rect2(box.position + Vector2(430, 44), Vector2(22, 22)), Color(0.45, 0.45, 0.48))
	draw_string(font, Vector2(box.position.x + 458.0, ly), "нет такой", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	var top := box.position.y + 80.0
	var rh := minf(46.0, (box.end.y - 10.0 - top) / SAFE_TRIES)
	for i in attempts.size():
		var a: Dictionary = attempts[i]
		var y := top + i * rh
		var g: Array = a["g"]
		var st: Array = a.get("st", [])
		for k in st.size():
			var cell := Rect2(Vector2(box.position.x + 24.0 + k * (rh + 4.0), y + 3.0), Vector2(rh - 2.0, rh - 6.0))
			var c := Color(0.45, 0.45, 0.48)
			if int(st[k]) == 2:
				c = Color(0.2, 0.75, 0.3)
			elif int(st[k]) == 1:
				c = Color(0.9, 0.72, 0.1)
			draw_rect(cell, c)
			draw_string(font, Vector2(cell.position.x, cell.get_center().y + 9.0), str(g[k]), HORIZONTAL_ALIGNMENT_CENTER, cell.size.x, 26, Color.WHITE)
		var tx := box.position.x + 24.0 + SAFE_LEN * (rh + 4.0) + 12.0
		draw_string(font, Vector2(tx, y + rh * 0.62), _hint_text(st), HORIZONTAL_ALIGNMENT_LEFT, box.end.x - tx - 12.0, 17, Color.WHITE)
	# Текущий набор.
	var disp := Rect2(Vector2(size.x / 2.0 + 40.0, 110.0), Vector2(5 * 96.0 + 4 * 12.0, 90.0))
	draw_rect(disp, Color(0.08, 0.12, 0.1))
	draw_rect(disp, Color(1.0, 0.85, 0.3), false, 3.0)
	var shown := ""
	for k in SAFE_LEN:
		shown += (str(guess[k]) if k < guess.size() else "_") + " "
	draw_string(font, Vector2(disp.position.x, disp.position.y + 64.0), shown.strip_edges(), HORIZONTAL_ALIGNMENT_CENTER, disp.size.x, 52, Color(0.3, 1.0, 0.4))
	# Кнопки цифр 1–9 и 0.
	for d in SAFE_KEYS.size():
		var r := _key_rect(d)
		var digit: int = SAFE_KEYS[d]
		var used := digit in guess
		draw_rect(Rect2(r.position + Vector2(4, 5), r.size), Color(0, 0, 0, 0.3))
		draw_rect(r, Color(0.45, 0.47, 0.52) if not used else Color(0.3, 0.3, 0.33))
		draw_rect(r.grow(-6.0), Color(0.58, 0.6, 0.66) if not used else Color(0.35, 0.35, 0.38))
		draw_string(font, Vector2(r.position.x, r.get_center().y + 16.0), str(digit), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 46, Color.WHITE)
	var er := _erase_rect()
	draw_rect(er, Color(0.6, 0.15, 0.15))
	draw_string(font, Vector2(er.position.x, er.get_center().y + 11.0), "СТЕРЕТЬ", HORIZONTAL_ALIGNMENT_CENTER, er.size.x, 30, Color.WHITE)

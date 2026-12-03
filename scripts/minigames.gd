extends Control
## Новогодние мини-игры. Награда — монеты, они сразу идут на прокачку.
##   • «Поймай подарки» — двигай мешок пальцем, лови подарки и звёзды, не лови уголь.
##   • «Снежки» — вражеские бойцы выглядывают из сугробов, попади снежком (нажми).
##     Снеговиков не трогай — штраф.
##   • «Ёлочные игрушки» — найди пары одинаковых игрушек. Меньше ходов — больше монет.

const GAMES := {
	"catch": {"name": "Поймай подарки", "desc": "Двигай мешок пальцем. Подарок +1, звезда +3, уголь — минус жизнь. 45 секунд.", "pay": "4 монеты за очко"},
	"snowball": {"name": "Снежки", "desc": "Нажимай на врагов в сугробах. Враг +1, снеговик −2. 30 секунд.", "pay": "5 монет за очко"},
	"memory": {"name": "Ёлочные игрушки", "desc": "Открывай карточки и находи пары одинаковых игрушек.", "pay": "до 200 монет, меньше ходов — больше"},
}
const CATCH_TIME := 45.0
const SNOW_TIME := 30.0

var main
var game := ""
var state := "play"  # play / done
var t := 0.0
var time_left := 0.0
var score := 0
var lives := 3
var reward := 0
var rng := RandomNumberGenerator.new()

# «Поймай подарки»
var items: Array = []
var spawn_t := 0.0
var sack_x := 0.0
# «Снежки»
var holes: Array = []
var pop_t := 0.0
var splashes: Array = []
# «Ёлочные игрушки»
var cards: Array = []
var open_cards: Array = []
var moves := 0
var flip_back_t := 0.0

var exit_btn: Button
var again_btn: Button
var menu_btn: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	exit_btn = _button("ВЫЙТИ", Vector2(160, 64))
	exit_btn.pressed.connect(func(): main.close_minigame())
	again_btn = _button("ЕЩЁ РАЗ", Vector2(240, 84))
	again_btn.pressed.connect(func(): start(game))
	menu_btn = _button("В МЕНЮ", Vector2(240, 84))
	menu_btn.pressed.connect(func(): main.close_minigame())


func _button(text: String, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", 24)
	add_child(b)
	return b


func start(id: String) -> void:
	game = id
	state = "play"
	visible = true
	rng.randomize()
	t = 0.0
	score = 0
	lives = 3
	reward = 0
	items.clear()
	splashes.clear()
	holes.clear()
	cards.clear()
	open_cards.clear()
	moves = 0
	flip_back_t = 0.0
	spawn_t = 0.5
	pop_t = 0.8
	size = get_viewport_rect().size
	sack_x = size.x / 2.0
	match game:
		"catch":
			time_left = CATCH_TIME
		"snowball":
			time_left = SNOW_TIME
			for i in 6:
				holes.append({"up": false, "t": 0.0, "kind": "enemy"})
		"memory":
			time_left = 0.0
			var types: Array = []
			for k in 6:
				types.append(k)
				types.append(k)
			types.shuffle()
			for k in types:
				cards.append({"type": k, "open": false, "done": false})


func _finish() -> void:
	if state == "done":
		return
	state = "done"
	match game:
		"catch":
			reward = maxi(0, score) * 4
		"snowball":
			reward = maxi(0, score) * 5
		"memory":
			reward = maxi(30, 200 - moves * 8)
	main.finish_minigame(game, reward)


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
	again_btn.position = Vector2(size.x / 2.0 - again_btn.size.x - 15.0, size.y / 2.0 + 80.0)
	menu_btn.position = Vector2(size.x / 2.0 + 15.0, size.y / 2.0 + 80.0)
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
				var h: Dictionary = holes[i]
				if h["up"] and p.distance_to(_hole_pos(i) + Vector2(0, -40)) < 75.0:
					_hit_hole(i)
					return
			splashes.append({"p": p, "t": 0.0})
		"memory":
			for i in cards.size():
				if _card_rect(i).has_point(p):
					_open_card(i)
					return


# ---------------------------------------------------------------- «Поймай подарки»

func _sack_y() -> float:
	return size.y - 90.0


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
			"k": kind,
			"c": rng.randi() % 3,
		})
	if main.smoke:
		# Автопроверка: мешок едет к ближайшему подарку и уходит от угля.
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
		if absf(ip.x - sack_x) < 70.0 and ip.y > sy - 40.0 and ip.y < sy + 10.0:
			match String(it["k"]):
				"gift":
					score += 1
				"star":
					score += 3
				"coal":
					lives -= 1
			splashes.append({"p": ip, "t": 0.0})
			continue
		if ip.y < size.y + 40.0:
			keep.append(it)
	items = keep
	if time_left <= 0.0 or lives <= 0:
		_finish()


# ---------------------------------------------------------------- «Снежки»

func _hole_pos(i: int) -> Vector2:
	var c := i % 3
	var r := i / 3
	return Vector2(size.x * (0.25 + 0.25 * c), size.y * (0.48 + 0.28 * r))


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
		_finish()


func _hit_hole(i: int) -> void:
	var h: Dictionary = holes[i]
	h["up"] = false
	score += 1 if h["kind"] == "enemy" else -2
	splashes.append({"p": _hole_pos(i) + Vector2(0, -40), "t": 0.0})


# ---------------------------------------------------------------- «Ёлочные игрушки»

func _card_rect(i: int) -> Rect2:
	var cw := 130.0
	var ch := 150.0
	var gap := 18.0
	var total := Vector2(4 * cw + 3 * gap, 3 * ch + 2 * gap)
	var origin := Vector2((size.x - total.x) / 2.0, maxf(90.0, (size.y - total.y) / 2.0 + 30.0))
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
		splashes.append({"p": _card_rect(open_cards[0]).get_center(), "t": 0.0})
		splashes.append({"p": _card_rect(open_cards[1]).get_center(), "t": 0.0})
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
	elif main.smoke and fmod(t, 0.3) < 0.05:
		# Автопроверка: открываем пару с одинаковой игрушкой.
		for i in cards.size():
			if cards[i]["done"] or cards[i]["open"]:
				continue
			for j in range(i + 1, cards.size()):
				if not cards[j]["done"] and cards[j]["type"] == cards[i]["type"]:
					_open_card(i)
					_open_card(j)
					break
			break
	var all_done := true
	for c in cards:
		if not c["done"]:
			all_done = false
			break
	if all_done:
		score = moves
		_finish()


# ---------------------------------------------------------------- рисование

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.08, 0.18))
	draw_rect(Rect2(0, size.y * 0.6, size.x, size.y * 0.4), Color(0.08, 0.12, 0.25))
	var snow := PackedVector2Array()
	for i in 90:
		var x := fmod(i * 131.7 + sin(t * 0.7 + i) * 25.0 + t * 15.0 + 1000.0, size.x)
		var y := fmod(i * 71.9 + t * 45.0, size.y)
		snow.append(Vector2(x, y))
		snow.append(Vector2(x + 4.0, y))
	draw_multiline(snow, Color(1, 1, 1, 0.8), 4.0)
	match game:
		"catch":
			_draw_catch()
		"snowball":
			_draw_snowball()
		"memory":
			_draw_memory()
	for sp in splashes:
		var k := float(sp["t"]) / 0.5
		draw_circle(sp["p"], 10.0 + 30.0 * k, Color(1, 1, 1, 0.6 * (1.0 - k)))
	_draw_top_bar()
	if state == "done":
		_draw_result()


func _draw_top_bar() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(0, 0, size.x, 80), Color(0, 0, 0, 0.45))
	var info: Dictionary = GAMES[game]
	draw_string(font, Vector2(20, 50), info["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1.0, 0.85, 0.35))
	var line := ""
	match game:
		"catch":
			line = "Очки: %d   Жизни: %d   Время: %d" % [score, lives, ceili(maxf(0.0, time_left))]
		"snowball":
			line = "Очки: %d   Время: %d" % [score, ceili(maxf(0.0, time_left))]
		"memory":
			line = "Ходов: %d   Награда сейчас: %d монет" % [moves, maxi(30, 200 - moves * 8)]
	draw_string(font, Vector2(0, 50), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, Color.WHITE)


func _draw_result() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(0, size.y / 2.0 - 60.0), "Игра окончена!", HORIZONTAL_ALIGNMENT_CENTER, size.x, 48, Color(1.0, 0.85, 0.35))
	draw_string(font, Vector2(0, size.y / 2.0), "Награда: +%d монет" % reward, HORIZONTAL_ALIGNMENT_CENTER, size.x, 40, Color(1.0, 0.85, 0.3))
	draw_string(font, Vector2(0, size.y / 2.0 + 50.0), "Всего монет: %d" % main.coins(), HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Color.WHITE)


func _draw_gift_box(p: Vector2, s: float, col_idx: int) -> void:
	var cols := [Color(0.85, 0.12, 0.12), Color(0.15, 0.45, 0.85), Color(0.15, 0.6, 0.25)]
	var ribbon := Color(1.0, 0.85, 0.2)
	draw_rect(Rect2(p - Vector2(16, 16) * s, Vector2(32, 32) * s), cols[col_idx % 3])
	draw_rect(Rect2(p - Vector2(4, 16) * s, Vector2(8, 32) * s), ribbon)
	draw_rect(Rect2(p - Vector2(16, 4) * s, Vector2(32, 8) * s), ribbon)
	draw_circle(p + Vector2(-7, -19) * s, 6.0 * s, ribbon)
	draw_circle(p + Vector2(7, -19) * s, 6.0 * s, ribbon)


func _draw_star(p: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(p + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, col)


func _draw_catch() -> void:
	for it in items:
		var p: Vector2 = it["p"]
		match String(it["k"]):
			"gift":
				_draw_gift_box(p, 1.0, int(it["c"]))
			"star":
				_draw_star(p, 22.0, Color(1.0, 0.85, 0.2))
			"coal":
				draw_circle(p, 16.0, Color(0.12, 0.12, 0.12))
				draw_circle(p + Vector2(-5, -5), 5.0, Color(0.3, 0.3, 0.3))
	# Мешок Деда Мороза.
	var sy := _sack_y()
	var sp := Vector2(sack_x, sy)
	draw_circle(sp + Vector2(0, 18), 58.0, Color(0, 0, 0, 0.25))
	draw_circle(sp + Vector2(0, 10), 55.0, Color(0.75, 0.1, 0.1))
	draw_rect(Rect2(sp + Vector2(-60, -30), Vector2(120, 22)), Color(0.95, 0.95, 0.95))
	draw_circle(sp + Vector2(-35, 20), 14.0, Color(0.85, 0.2, 0.2))
	_draw_star(sp + Vector2(0, 25), 14.0, Color(1.0, 0.85, 0.2))


func _draw_snowball() -> void:
	for i in holes.size():
		var hp := _hole_pos(i)
		var h: Dictionary = holes[i]
		if h["up"]:
			var head := hp + Vector2(0, -45)
			if h["kind"] == "enemy":
				# Вражеский боец: каска с красной полосой.
				draw_rect(Rect2(head + Vector2(-26, 10), Vector2(52, 40)), Color(0.33, 0.38, 0.25))
				draw_circle(head, 26.0, Color(0.92, 0.78, 0.65))
				draw_circle(head + Vector2(0, -12), 28.0, Color(0.30, 0.34, 0.22))
				draw_rect(Rect2(head + Vector2(-28, -14), Vector2(56, 6)), Color(0.85, 0.2, 0.2))
				draw_circle(head + Vector2(-9, 4), 3.0, Color(0.1, 0.1, 0.1))
				draw_circle(head + Vector2(9, 4), 3.0, Color(0.1, 0.1, 0.1))
			else:
				# Снеговик — его не трогать.
				draw_circle(head + Vector2(0, 30), 30.0, Color(0.97, 0.98, 1.0))
				draw_circle(head, 24.0, Color(0.97, 0.98, 1.0))
				draw_circle(head + Vector2(-8, -4), 3.0, Color(0.1, 0.1, 0.1))
				draw_circle(head + Vector2(8, -4), 3.0, Color(0.1, 0.1, 0.1))
				draw_colored_polygon(PackedVector2Array([head + Vector2(-2, 2), head + Vector2(-2, 8), head + Vector2(18, 5)]), Color(1.0, 0.5, 0.1))
				draw_rect(Rect2(head + Vector2(-16, -36), Vector2(32, 14)), Color(0.85, 0.1, 0.1))
				draw_circle(head + Vector2(0, -38), 6.0, Color.WHITE)
		# Сугроб.
		draw_circle(hp + Vector2(-35, 10), 40.0, Color(0.88, 0.92, 0.98))
		draw_circle(hp + Vector2(35, 10), 40.0, Color(0.88, 0.92, 0.98))
		draw_circle(hp + Vector2(0, 20), 50.0, Color(0.95, 0.97, 1.0))


func _draw_ornament(p: Vector2, kind: int) -> void:
	match kind:
		0:  # красный шар
			draw_circle(p, 32.0, Color(0.9, 0.15, 0.15))
			draw_circle(p + Vector2(-10, -10), 8.0, Color(1, 1, 1, 0.5))
			draw_rect(Rect2(p + Vector2(-6, -40), Vector2(12, 8)), Color(0.8, 0.7, 0.3))
		1:  # золотая звезда
			_draw_star(p, 36.0, Color(1.0, 0.82, 0.15))
		2:  # синий колокольчик
			draw_colored_polygon(PackedVector2Array([p + Vector2(-30, 24), p + Vector2(30, 24), p + Vector2(16, -24), p + Vector2(-16, -24)]), Color(0.2, 0.45, 0.9))
			draw_circle(p + Vector2(0, -26), 14.0, Color(0.2, 0.45, 0.9))
			draw_circle(p + Vector2(0, 28), 7.0, Color(1.0, 0.85, 0.2))
		3:  # снежинка
			for a in 3:
				var d := Vector2.from_angle(a * PI / 3.0) * 34.0
				draw_line(p - d, p + d, Color(0.75, 0.9, 1.0), 6.0)
			draw_circle(p, 8.0, Color.WHITE)
		4:  # подарок
			_draw_gift_box(p, 1.6, 2)
		5:  # леденец-трость
			draw_line(p + Vector2(10, 34), p + Vector2(10, -16), Color.WHITE, 12.0)
			draw_arc(p + Vector2(-6, -16), 16.0, PI, TAU, 16, Color.WHITE, 12.0)
			for k in 4:
				draw_line(p + Vector2(4, 26 - k * 14), p + Vector2(16, 20 - k * 14), Color(0.9, 0.1, 0.1), 5.0)


func _draw_memory() -> void:
	for i in cards.size():
		var r := _card_rect(i)
		var c: Dictionary = cards[i]
		if c["open"] or c["done"]:
			draw_rect(r, Color(0.95, 0.96, 1.0) if not c["done"] else Color(0.85, 1.0, 0.85))
			_draw_ornament(r.get_center(), int(c["type"]))
		else:
			draw_rect(r, Color(0.7, 0.1, 0.12))
			draw_rect(r.grow(-8.0), Color(0.82, 0.18, 0.18))
			_draw_star(r.get_center(), 22.0, Color(1.0, 0.85, 0.3))
		draw_rect(r, Color(1.0, 0.85, 0.3), false, 3.0)

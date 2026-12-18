extends Control
## Интерфейс боя поверх карты: счёт, подсказки, кнопки, мини-карта,
## джойстик и кнопка огня для танка Саши, экран итогов боя.

const MM_SIZE := Vector2(260, 144)
const JOY_R := 110.0
const FIRE_R := 95.0

var main  # ссылка на главный скрипт боя (main.gd)
var buttons: Dictionary = {}
var view_btn: Button
var bar: HBoxContainer
var cmd_btn: Button
var end_box: HBoxContainer
var pause_btn: Button
var pause_box: VBoxContainer
var pause_buttons: Dictionary = {}
var mm_bg: Control  # мини-карта: местность (рисуется редко)
var mm_units: Control  # мини-карта: бойцы и танки
var mm_timer := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm_bg = Control.new()
	mm_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm_bg.draw.connect(_draw_mm_bg)
	add_child(mm_bg)
	mm_units = Control.new()
	mm_units.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm_units.draw.connect(_draw_mm_units)
	add_child(mm_units)
	bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	add_child(bar)
	_add_button("attack", "В АТАКУ", Callable(main, "order_attack"))
	_add_button("squad", "ПЕХОТА СЮДА", Callable(main, "set_mode").bind("squad"))
	_add_button("return", "В ОКОП", Callable(main, "order_return"))
	_add_button("bazooka", "БАЗУКА", Callable(main, "set_mode").bind("bazooka"))
	_add_button("grad", "РАКЕТЫ", Callable(main, "set_mode").bind("grad"))
	_add_button("drive", "САША", Callable(main, "toggle_drive"))
	_add_button("drone", "ДРОН", Callable(main, "toggle_drone_view"))

	cmd_btn = _make_button("КОМАНДИР")
	cmd_btn.pressed.connect(Callable(main, "exit_pilot"))
	add_child(cmd_btn)
	view_btn = _make_button("ВИД")
	view_btn.pressed.connect(Callable(main, "toggle_view"))
	add_child(view_btn)

	# Пауза: кнопка сверху справа и меню паузы.
	pause_btn = _make_button("II")
	pause_btn.custom_minimum_size = Vector2(84, 56)
	pause_btn.pressed.connect(Callable(main, "toggle_pause"))
	add_child(pause_btn)
	pause_box = VBoxContainer.new()
	pause_box.add_theme_constant_override("separation", 12)
	add_child(pause_box)
	for item in [["resume", "ПРОДОЛЖИТЬ", "toggle_pause"], ["speed", "", "toggle_speed"], ["sound", "", "toggle_sound"],
			["music", "", "toggle_music"], ["gfx", "", "toggle_gfx"], ["menu", "В МЕНЮ", "go_menu"]]:
		var pb := _make_button(item[1])
		pb.custom_minimum_size = Vector2(380, 74)
		pb.pressed.connect(Callable(main, item[2]))
		pause_box.add_child(pb)
		pause_buttons[item[0]] = pb

	end_box = HBoxContainer.new()
	end_box.add_theme_constant_override("separation", 30)
	add_child(end_box)
	var menu_btn := _make_button("В МЕНЮ")
	menu_btn.custom_minimum_size = Vector2(260, 90)
	menu_btn.pressed.connect(Callable(main, "go_menu"))
	end_box.add_child(menu_btn)
	var again_btn := _make_button("ЕЩЁ РАЗ")
	again_btn.custom_minimum_size = Vector2(260, 90)
	again_btn.pressed.connect(Callable(main, "retry"))
	end_box.add_child(again_btn)


func _make_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(140, 84)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(func(): main.sfx("click", -10.0))
	return b


func _add_button(id: String, text: String, action: Callable) -> void:
	var b := _make_button(text)
	b.pressed.connect(action)
	bar.add_child(b)
	buttons[id] = b


func terrain_changed() -> void:
	mm_bg.queue_redraw()


func _process(_delta: float) -> void:
	var new_size := get_viewport_rect().size
	if new_size != size:
		size = new_size
		mm_bg.queue_redraw()
	position = Vector2.ZERO
	var mr := minimap_rect()
	mm_bg.position = mr.position
	mm_bg.size = mr.size
	mm_units.position = mr.position
	mm_units.size = mr.size
	# Мини-карту с бойцами обновляем 10 раз в секунду — этого хватает глазу.
	mm_timer -= _delta
	if visible and mm_timer <= 0.0:
		mm_timer = 0.1
		mm_units.queue_redraw()
	var fighting: bool = main.winner == -1
	var driving: bool = main.pilot()
	var is_paused: bool = main.paused
	bar.visible = fighting and not driving and not is_paused
	cmd_btn.visible = fighting and driving and not is_paused
	view_btn.visible = cmd_btn.visible
	if main.view_mode == "fp_drone":
		view_btn.text = "ДРУГОЙ ДРОН"
	else:
		view_btn.text = "ВИД СВЕРХУ" if main.view_mode == "fp_tank" else "ВИД ИЗ ТАНКА"
	pause_btn.visible = fighting and not is_paused
	pause_btn.size = pause_btn.get_combined_minimum_size()
	pause_btn.position = Vector2(size.x - pause_btn.size.x - 8.0, 4.0)
	pause_box.visible = fighting and is_paused
	if pause_box.visible:
		pause_buttons["speed"].text = "СКОРОСТЬ БОЯ: ×%d" % main.game_speed
		pause_buttons["sound"].text = "ЗВУК: " + ("ВКЛ" if main.save_data.get("sound", true) else "ВЫКЛ")
		pause_buttons["music"].text = "МУЗЫКА: " + ("ВКЛ" if main.save_data.get("music", true) else "ВЫКЛ")
		pause_buttons["gfx"].text = "ГРАФИКА: " + ("ВЫСОКАЯ (тени)" if main.save_data.get("gfx", "high") == "high" else "БЫСТРАЯ")
		pause_box.size = pause_box.get_combined_minimum_size()
		pause_box.position = (size - pause_box.size) / 2.0 + Vector2(0, 30)
	end_box.visible = not fighting
	bar.size = bar.get_combined_minimum_size()
	bar.position = Vector2(12, size.y - bar.size.y - 12)
	cmd_btn.size = cmd_btn.get_combined_minimum_size()
	cmd_btn.position = Vector2(12, 110)
	view_btn.size = view_btn.get_combined_minimum_size()
	view_btn.position = Vector2(12, 206)
	end_box.size = end_box.get_combined_minimum_size()
	end_box.position = Vector2((size.x - end_box.size.x) / 2.0, size.y / 2.0 + 90.0)
	var cd := float(main.grad_cd[0])
	var grad_btn: Button = buttons["grad"]
	grad_btn.text = "РАКЕТЫ" if cd <= 0.0 else "РАКЕТЫ %d" % ceili(cd)
	for id in ["squad", "bazooka", "grad"]:
		var b: Button = buttons[id]
		b.modulate = Color(1.0, 0.85, 0.3) if main.mode == id else Color.WHITE


func is_over_ui(pos: Vector2) -> bool:
	var all: Array = buttons.values()
	all.append(cmd_btn)
	all.append(view_btn)
	all.append(pause_btn)
	for pb in pause_buttons.values():
		all.append(pb)
	for c in end_box.get_children():
		all.append(c)
	for b in all:
		var btn: Button = b
		if btn.is_visible_in_tree() and btn.get_global_rect().has_point(pos):
			return true
	return false


func joy_radius() -> float:
	return JOY_R


func joy_center() -> Vector2:
	return Vector2(40.0 + JOY_R, size.y - 40.0 - JOY_R)


func fire_center() -> Vector2:
	return Vector2(size.x - 40.0 - FIRE_R, size.y - 50.0 - FIRE_R)


func joy_hit(pos: Vector2) -> bool:
	return pos.distance_to(joy_center()) < JOY_R * 1.5


func fire_hit(pos: Vector2) -> bool:
	return pos.distance_to(fire_center()) < FIRE_R * 1.2


func minimap_rect() -> Rect2:
	return Rect2(Vector2(size.x - MM_SIZE.x - 12.0, 110.0), MM_SIZE)


func minimap_hit(pos: Vector2) -> bool:
	return minimap_rect().has_point(pos)


func minimap_to_world(pos: Vector2) -> Vector2:
	var r := minimap_rect()
	var world: Vector2 = main.world_size
	return (pos - r.position) / r.size * world


func _draw() -> void:
	var font := ThemeDB.fallback_font
	# Верхняя полоса со счётом.
	draw_rect(Rect2(0, 0, size.x, 64), Color(0, 0, 0, 0.45))
	var title := "Миссия %d: %s — %s" % [main.mission_idx + 1, main.cfg.get("name", ""), main.theme["name"]]
	draw_string(font, Vector2(0, 42), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, Color.WHITE)
	var ours := "Наши: %d бойцов, %d танков" % [main.count_alive(0, false), main.count_alive(0, true)]
	var theirs := "Враги: %d бойцов, %d танков" % [main.count_alive(1, false), main.count_alive(1, true)]
	draw_string(font, Vector2(20, 40), ours, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.8, 0.2))
	draw_string(font, Vector2(size.x - 610, 40), theirs, HORIZONTAL_ALIGNMENT_RIGHT, 500, 20, Color(0.95, 0.3, 0.3))
	if main.game_speed > 1:
		draw_string(font, Vector2(size.x - 160, 100), "×%d" % main.game_speed, HORIZONTAL_ALIGNMENT_RIGHT, 60, 28, Color(1.0, 0.85, 0.3))
	if main.paused and main.winner == -1:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
		draw_string(font, Vector2(0, size.y / 2.0 - 170.0), "ПАУЗА", HORIZONTAL_ALIGNMENT_CENTER, size.x, 56, Color(1.0, 0.85, 0.3))

	if main.winner == -1:
		var hint: String = main.get_hint()
		draw_rect(Rect2(0, 64, size.x, 34), Color(0, 0, 0, 0.3))
		draw_string(font, Vector2(0, 88), hint, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color(1, 1, 1, 0.9))
		if not main.pilot():
			draw_string(font, Vector2(20, 130), "Монеты в бою: +%d" % main.battle_coins, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.85, 0.3))
		if not main.pilot():
			var left: int = main.gift_every - main.tanks_killed % main.gift_every
			draw_string(font, Vector2(20, 190), "До подарка: %d танк(ов)" % left, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.6, 1.0, 0.6))
		if main.rage_t > 0.0:
			draw_string(font, Vector2(20, 225 if not main.pilot() else 300), "ЯРОСТЬ ×1.5: %d с" % ceili(main.rage_t), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1.0, 0.35, 0.2))
		if main.message_t > 0.0:
			var a := clampf(float(main.message_t), 0.0, 1.0)
			draw_string(font, Vector2(0, 170), main.message, HORIZONTAL_ALIGNMENT_CENTER, size.x, 32, Color(1, 0.9, 0.4, a))
		if main.view_mode != "top":
			_draw_crosshair(font)
		if main.pilot():
			_draw_drive_controls(font)

	draw_rect(minimap_rect().grow(3.0), Color(0, 0, 0, 0.6))

	if main.winner != -1:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
		var t := "ПОБЕДА!" if main.winner == 0 else "ПОРАЖЕНИЕ"
		var col := Color(1.0, 0.8, 0.2) if main.winner == 0 else Color(0.95, 0.3, 0.3)
		draw_string(font, Vector2(0, size.y / 2.0 - 20.0), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, 72, col)
		draw_string(font, Vector2(0, size.y / 2.0 + 40.0), main.result_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, Color.WHITE)


func _draw_drive_controls(font: Font) -> void:
	# Джойстик.
	var c := joy_center()
	draw_circle(c, JOY_R, Color(0, 0, 0, 0.3))
	draw_arc(c, JOY_R, 0.0, TAU, 48, Color(1, 1, 1, 0.5), 3.0)
	var j: Vector2 = main.joy
	draw_circle(c + j * JOY_R, 42.0, Color(1, 1, 1, 0.45))
	# Кнопка огня с индикатором перезарядки.
	var f := fire_center()
	var ready_k := 1.0
	var fire_text := "ОГОНЬ"
	if main.view_mode == "fp_drone":
		var d: Dictionary = main.manual_drone()
		if not d.is_empty():
			fire_text = main.drone_action_name(d["id"])
			ready_k = clampf(1.0 - float(d["cd"]) / float(main.drone_reload(d["id"])), 0.0, 1.0)
	elif not main.driven.is_empty():
		ready_k = clampf(1.0 - float(main.driven["cd"]) / 1.6, 0.0, 1.0)
	draw_circle(f, FIRE_R, Color(0.75, 0.15, 0.1, 0.55 + 0.3 * ready_k))
	draw_arc(f, FIRE_R, -PI / 2.0, -PI / 2.0 + TAU * ready_k, 48, Color(1, 0.9, 0.4), 5.0)
	draw_string(font, f + Vector2(-FIRE_R, 10), fire_text, HORIZONTAL_ALIGNMENT_CENTER, FIRE_R * 2.0, 26, Color.WHITE)


func _draw_mm_bg() -> void:
	var r := Rect2(Vector2.ZERO, MM_SIZE)
	var world: Vector2 = main.world_size
	var k := r.size / world
	var ground: Color = main.theme["ground"]
	var swamp: Color = main.theme["swamp"]
	mm_bg.draw_rect(r, ground)
	for b in main.swamp_blobs:
		var bp: Vector2 = b["p"]
		mm_bg.draw_circle(bp * k, float(b["r"]) * k.x, swamp.darkened(0.15))


func _draw_mm_units() -> void:
	var r := Rect2(Vector2.ZERO, MM_SIZE)
	var world: Vector2 = main.world_size
	var k := r.size / world
	for u in main.units:
		if not u["alive"]:
			continue
		var p: Vector2 = (u["pos"] as Vector2) * k
		var col := Color(1.0, 0.8, 0.2) if int(u["team"]) == 0 else Color(0.95, 0.25, 0.25)
		if u["tank"]:
			mm_units.draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), col)
		else:
			mm_units.draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), col)
	for d in main.drones:
		if d["state"] != "reload":
			mm_units.draw_circle((d["pos"] as Vector2) * k, 3.5, Color(0.4, 0.9, 1.0))
	if not main.santa.is_empty():
		# Дед Мороз на мини-карте — золотая точка.
		var sp: Vector2 = (main.santa["pos"] as Vector2) * k
		mm_units.draw_circle(sp, 5.0, Color(1.0, 0.85, 0.2))
	var view: Rect2 = main.get_view_rect()
	var vr := Rect2(view.position * k, view.size * k).intersection(r)
	mm_units.draw_rect(vr, Color.WHITE, false, 1.5)


func _draw_crosshair(font: Font) -> void:
	# Прицел в центре экрана для вида от первого лица.
	var c := size / 2.0
	var col := Color(1.0, 0.95, 0.5, 0.9)
	var sh := Color(0, 0, 0, 0.5)
	for k in 2:
		var cc := col if k == 1 else sh
		var o := Vector2.ZERO if k == 1 else Vector2(2, 2)
		draw_arc(c + o, 26.0, 0.0, TAU, 40, cc, 2.5)
		draw_line(c + o + Vector2(-48, 0), c + o + Vector2(-14, 0), cc, 2.5)
		draw_line(c + o + Vector2(14, 0), c + o + Vector2(48, 0), cc, 2.5)
		draw_line(c + o + Vector2(0, -48), c + o + Vector2(0, -14), cc, 2.5)
		draw_line(c + o + Vector2(0, 14), c + o + Vector2(0, 48), cc, 2.5)
	draw_circle(c, 3.0, col)
	var label := ""
	if main.view_mode == "fp_tank":
		label = "САША — ВИД ИЗ ТАНКА"
		var t: Dictionary = main.driven
		if not t.is_empty():
			label += "   броня %d%%" % int(100.0 * float(t["hp"]) / float(t["max_hp"]))
	else:
		var d: Dictionary = main.manual_drone()
		if not d.is_empty():
			label = "КАМЕРА ДРОНА: " + String(main._drone_info(d["id"]).get("name", "")).to_upper()
	var dist := 0.0
	if main.view_mode == "fp_tank" and not main.driven.is_empty():
		dist = (main.driven["pos"] as Vector2).distance_to(main.fp_aim) * 0.1
	elif not main.manual_drone().is_empty():
		dist = (main.manual_drone()["pos"] as Vector2).distance_to(main.fp_aim) * 0.1
	draw_string(font, c + Vector2(60, -30), "%d м" % int(dist), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, col)
	draw_rect(Rect2(size.x / 2.0 - 260.0, 104.0, 520.0, 36.0), Color(0, 0, 0, 0.4))
	draw_string(font, Vector2(size.x / 2.0 - 260.0, 130.0), label, HORIZONTAL_ALIGNMENT_CENTER, 520.0, 22, Color(0.7, 1.0, 0.75))

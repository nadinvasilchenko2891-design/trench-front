extends Control
## Интерфейс поверх карты: счёт, подсказки, кнопки, мини-карта, экран победы.

const MM_SIZE := Vector2(260, 144)

var main  # ссылка на главный скрипт боя (main.gd)
var buttons: Dictionary = {}
var bar: HBoxContainer
var restart_btn: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	add_child(bar)
	_add_button("attack", "В АТАКУ", Callable(main, "order_attack"))
	_add_button("squad", "ПЕХОТА СЮДА", Callable(main, "set_mode").bind("squad"))
	_add_button("return", "В ОКОП", Callable(main, "order_return"))
	_add_button("bazooka", "БАЗУКА", Callable(main, "set_mode").bind("bazooka"))
	_add_button("grad", "РАКЕТЫ", Callable(main, "set_mode").bind("grad"))
	restart_btn = _make_button("НОВЫЙ БОЙ")
	restart_btn.custom_minimum_size = Vector2(300, 90)
	restart_btn.pressed.connect(Callable(main, "restart"))
	restart_btn.visible = false
	add_child(restart_btn)


func _make_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150, 84)
	b.add_theme_font_size_override("font_size", 24)
	return b


func _add_button(id: String, text: String, action: Callable) -> void:
	var b := _make_button(text)
	b.pressed.connect(action)
	bar.add_child(b)
	buttons[id] = b


func _process(_delta: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	bar.size = bar.get_combined_minimum_size()
	bar.position = Vector2(12, size.y - bar.size.y - 12)
	restart_btn.position = Vector2((size.x - restart_btn.custom_minimum_size.x) / 2.0, size.y / 2.0 + 60.0)
	restart_btn.visible = main.winner != -1
	bar.visible = main.winner == -1
	var cd := float(main.grad_cd[0])
	var grad_btn: Button = buttons["grad"]
	grad_btn.text = "РАКЕТЫ" if cd <= 0.0 else "РАКЕТЫ %d" % ceili(cd)
	for id in ["squad", "bazooka", "grad"]:
		var b: Button = buttons[id]
		b.modulate = Color(1.0, 0.85, 0.3) if main.mode == id else Color.WHITE


func is_over_ui(pos: Vector2) -> bool:
	for b in buttons.values():
		var btn: Button = b
		if btn.is_visible_in_tree() and btn.get_global_rect().has_point(pos):
			return true
	if restart_btn.visible and restart_btn.get_global_rect().has_point(pos):
		return true
	return false


func minimap_rect() -> Rect2:
	return Rect2(Vector2(size.x - MM_SIZE.x - 12.0, 76.0), MM_SIZE)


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
	draw_string(font, Vector2(0, 42), "Окопный фронт", HORIZONTAL_ALIGNMENT_CENTER, size.x, 28, Color.WHITE)
	var ours := "Наши: %d бойцов, %d танков" % [main.count_alive(0, false), main.count_alive(0, true)]
	var theirs := "Враги: %d бойцов, %d танков" % [main.count_alive(1, false), main.count_alive(1, true)]
	draw_string(font, Vector2(20, 40), ours, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.8, 0.2))
	draw_string(font, Vector2(size.x - 520, 40), theirs, HORIZONTAL_ALIGNMENT_RIGHT, 500, 20, Color(0.95, 0.3, 0.3))

	if main.winner == -1:
		# Подсказка.
		var hint: String = main.get_hint()
		draw_rect(Rect2(0, 64, size.x, 34), Color(0, 0, 0, 0.3))
		draw_string(font, Vector2(0, 88), hint, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color(1, 1, 1, 0.9))
		# Сообщение.
		if main.message_t > 0.0:
			var a := clampf(float(main.message_t), 0.0, 1.0)
			draw_string(font, Vector2(0, 150), main.message, HORIZONTAL_ALIGNMENT_CENTER, size.x, 32, Color(1, 0.9, 0.4, a))

	_draw_minimap()

	if main.winner != -1:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
		var title := "ПОБЕДА!" if main.winner == 0 else "ПОРАЖЕНИЕ"
		var col := Color(1.0, 0.8, 0.2) if main.winner == 0 else Color(0.95, 0.3, 0.3)
		draw_string(font, Vector2(0, size.y / 2.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 72, col)


func _draw_minimap() -> void:
	var r := minimap_rect()
	var world: Vector2 = main.world_size
	var k := r.size / world
	draw_rect(r.grow(3.0), Color(0, 0, 0, 0.6))
	draw_rect(r, Color(0.42, 0.33, 0.22, 0.95))
	for b in main.swamp_blobs:
		var bp: Vector2 = b["p"]
		draw_circle(r.position + bp * k, float(b["r"]) * k.x, Color(0.22, 0.28, 0.18))
	for u in main.units:
		if not u["alive"]:
			continue
		var p: Vector2 = r.position + (u["pos"] as Vector2) * k
		var col := Color(1.0, 0.8, 0.2) if int(u["team"]) == 0 else Color(0.95, 0.25, 0.25)
		if u["tank"]:
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), col)
		else:
			draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), col)
	var view: Rect2 = main.get_view_rect()
	var vr := Rect2(r.position + view.position * k, view.size * k).intersection(r)
	draw_rect(vr, Color.WHITE, false, 1.5)

extends Control
## Главное меню: монеты, список миссий и прокачка за монеты.

var main  # ссылка на главный скрипт (main.gd)
var page := "missions"
var cal_msg := ""  # что выпало в последнем открытом окошке календаря
var mpage := 0  # страница миссий
var upage := 0  # страница прокачки
const MISSIONS_PER_PAGE := 8
const UPGRADES_PER_PAGE := 5
const MINIGAMES_PER_PAGE := 3
var gpage := 0  # страница мини-игр
var root: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	rebuild()


func _process(_delta: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	if root != null and is_instance_valid(root):
		root.size = root.get_combined_minimum_size()
		root.position = Vector2((size.x - root.size.x) / 2.0, maxf(4.0, (size.y - root.size.y) / 2.0))
	if visible:
		queue_redraw()  # снег и гирлянды в меню анимированы


func _draw() -> void:
	# Новогоднее меню: ночное небо, снег, гирлянда, ёлка и сугробы.
	var t := Time.get_ticks_msec() / 1000.0
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.08, 0.18))
	draw_rect(Rect2(0, size.y * 0.55, size.x, size.y * 0.45), Color(0.07, 0.11, 0.24))
	# Звёзды.
	for i in 40:
		var sp := Vector2(fmod(i * 233.7, size.x), fmod(i * 97.3, size.y * 0.5))
		var tw := 0.4 + 0.6 * absf(sin(t * 1.5 + i))
		draw_circle(sp, 1.6, Color(1, 1, 1, tw))
	# Сугробы.
	for i in 12:
		var x := size.x * i / 11.0
		draw_circle(Vector2(x, size.y + 20.0), 90.0 + (i % 3) * 25.0, Color(0.92, 0.95, 1.0))
	# Ёлка справа.
	_draw_tree(Vector2(size.x - 120.0, size.y - 150.0), 2.2, t)
	_draw_tree(Vector2(110.0, size.y - 120.0), 1.5, t + 1.0)
	# Гирлянда сверху.
	var cols := [Color(1.0, 0.2, 0.2), Color(1.0, 0.85, 0.2), Color(0.3, 0.7, 1.0), Color(0.3, 1.0, 0.4)]
	var prev := Vector2(0, 8)
	var phase := int(t * 3.0)
	var n := int(size.x / 40.0) + 1
	for i in n:
		var p := Vector2(i * 40.0, 10.0 + sin(i * 0.8) * 8.0 + 10.0)
		draw_line(prev, p, Color(0.15, 0.25, 0.15), 2.0)
		prev = p
		var col: Color = cols[i % 4]
		if (i + phase) % 3 != 0:
			draw_circle(p + Vector2(0, 7), 10.0, Color(col.r, col.g, col.b, 0.25))
			draw_circle(p + Vector2(0, 7), 5.0, col)
		else:
			draw_circle(p + Vector2(0, 7), 4.5, col.darkened(0.6))
	# Снег.
	for i in 120:
		var x := fmod(i * 131.7 + sin(t * 0.7 + i) * 25.0 + t * 15.0 + 1000.0, size.x)
		var y := fmod(i * 71.9 + t * 45.0, size.y)
		draw_circle(Vector2(x, y), 2.0 + (i % 3), Color(1, 1, 1, 0.85))


func _draw_tree(p: Vector2, s: float, t: float) -> void:
	draw_rect(Rect2(p + Vector2(-8, 22) * s, Vector2(16, 18) * s), Color(0.40, 0.25, 0.12))
	for i in 3:
		var w := (46.0 - i * 12.0) * s
		var y0 := p.y + (26.0 - i * 22.0) * s
		var tri := PackedVector2Array([Vector2(p.x - w, y0), Vector2(p.x + w, y0), Vector2(p.x, y0 - 38.0 * s)])
		draw_colored_polygon(tri, Color(0.10, 0.45 + i * 0.05, 0.20))
	var cols := [Color(0.95, 0.2, 0.2), Color(1.0, 0.85, 0.2), Color(0.3, 0.6, 1.0), Color(0.9, 0.4, 0.9)]
	for i in 12:
		var yy := p.y + (16.0 - (i % 3) * 21.0) * s
		var xx := p.x + sin(i * 2.3) * (28.0 - (i % 3) * 8.0) * s
		var on := 0.5 + 0.5 * sin(t * 4.0 + i)
		var col: Color = cols[i % 4]
		draw_circle(Vector2(xx, yy), 4.0 * s, col.lerp(Color.WHITE, on * 0.4))
	var star := p + Vector2(0, -60) * s
	draw_circle(star, (9.0 + sin(t * 3.0)) * s, Color(1.0, 0.85, 0.2))
	draw_circle(star, 4.0 * s, Color(1.0, 1.0, 0.8))


func _label(text: String, font_size: int, col: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	return l


func _button(text: String, min_size: Vector2, font_size: int = 22) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	return b


func open_current() -> void:
	# Открыть страницу с первой непройденной миссией.
	for i in main.missions.size():
		if main.mission_open(i) and not main.mission_done(i):
			mpage = i / MISSIONS_PER_PAGE
			return
	mpage = (main.missions.size() - 1) / MISSIONS_PER_PAGE


func _turn(which: String, delta: int) -> void:
	if which == "m":
		mpage = clampi(mpage + delta, 0, _pages(main.missions.size(), MISSIONS_PER_PAGE) - 1)
	elif which == "g":
		gpage = clampi(gpage + delta, 0, _pages(main.minigame.game_ids().size(), MINIGAMES_PER_PAGE) - 1)
	else:
		upage = clampi(upage + delta, 0, _pages(main.upgrades.size(), UPGRADES_PER_PAGE) - 1)
	rebuild()


func _pages(count: int, per_page: int) -> int:
	return maxi(1, (count + per_page - 1) / per_page)


func _pager(which: String, current: int, total: int) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	root.add_child(row)
	var back := _button("<  НАЗАД", Vector2(220, 64), 22)
	back.disabled = current <= 0
	back.pressed.connect(_turn.bind(which, -1))
	row.add_child(back)
	row.add_child(_label("Страница %d из %d" % [current + 1, total], 24))
	var fwd := _button("ДАЛЕЕ  >", Vector2(220, 64), 22)
	fwd.disabled = current >= total - 1
	fwd.pressed.connect(_turn.bind(which, 1))
	row.add_child(fwd)


func set_page(p: String) -> void:
	page = p
	rebuild()


func _buy(id: String) -> void:
	main.buy_upgrade(id)
	rebuild()


func rebuild() -> void:
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	var title := _label("ОКОПНЫЙ ФРОНТ", 44, Color(1.0, 0.85, 0.35))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	var sub := _label("С Новым годом, боец!  Подарок за каждый 5-й подбитый танк врага", 22, Color(1.0, 0.45, 0.45))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(sub)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(top)
	top.add_child(_label("Монеты: %d" % main.coins(), 30, Color(1.0, 0.85, 0.3)))
	var b_m := _button("МИССИИ", Vector2(170, 70), 24)
	b_m.modulate = Color(1.0, 0.85, 0.3) if page == "missions" else Color.WHITE
	b_m.pressed.connect(set_page.bind("missions"))
	top.add_child(b_m)
	var b_u := _button("ПРОКАЧКА", Vector2(170, 70), 24)
	b_u.modulate = Color(1.0, 0.85, 0.3) if page == "upgrades" else Color.WHITE
	b_u.pressed.connect(set_page.bind("upgrades"))
	top.add_child(b_u)
	var b_g := _button("МИНИ-ИГРЫ", Vector2(190, 70), 24)
	b_g.modulate = Color(1.0, 0.85, 0.3) if page == "minigames" else Color(0.75, 1.0, 0.75)
	b_g.pressed.connect(set_page.bind("minigames"))
	top.add_child(b_g)
	var b_c := _button("КАЛЕНДАРЬ", Vector2(190, 70), 24)
	b_c.modulate = Color(1.0, 0.85, 0.3) if page == "calendar" else Color(1.0, 0.7, 0.7)
	b_c.pressed.connect(set_page.bind("calendar"))
	top.add_child(b_c)

	if page == "missions":
		_build_missions()
	elif page == "calendar":
		_build_calendar()
	elif page == "minigames":
		_build_minigames()
	else:
		_build_upgrades()
	queue_redraw()


func _build_missions() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	root.add_child(grid)
	var total := _pages(main.missions.size(), MISSIONS_PER_PAGE)
	mpage = clampi(mpage, 0, total - 1)
	var first := mpage * MISSIONS_PER_PAGE
	for i in range(first, mini(first + MISSIONS_PER_PAGE, main.missions.size())):
		var m: Dictionary = main.missions[i]
		var status := ""
		if main.mission_done(i):
			status = "  [пройдена]"
		elif not main.mission_open(i):
			status = "  [закрыта]"
		var th: Dictionary = main.themes[int(m.get("theme", 0))]
		var text := "%d. %s (%s) — %d монет, танков %d%s" % [i + 1, m["name"], th["name"], m["reward"], m["tanks"], status]
		var b := _button(text, Vector2(620, 72), 20)
		b.disabled = not main.mission_open(i)
		b.pressed.connect(Callable(main, "start_mission").bind(i))
		grid.add_child(b)
	_pager("m", mpage, total)
	var note := _label("2 монеты за бойца, 10 за танк. Повторная победа — треть награды. Вражеские танки с каждой миссией крепче.", 18, Color(1, 1, 1, 0.7))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(note)


func _build_upgrades() -> void:
	var total := _pages(main.upgrades.size(), UPGRADES_PER_PAGE)
	upage = clampi(upage, 0, total - 1)
	var first := upage * UPGRADES_PER_PAGE
	for ui in range(first, mini(first + UPGRADES_PER_PAGE, main.upgrades.size())):
		var u: Dictionary = main.upgrades[ui]
		var id: String = u["id"]
		var lvl: int = main.level(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		root.add_child(row)
		var info := _label("%s — уровень %d из %d (%s)" % [u["name"], lvl, main.max_level, u["desc"]], 24)
		info.custom_minimum_size = Vector2(760, 0)
		row.add_child(info)
		var text := "МАКСИМУМ"
		if lvl < main.max_level:
			text = "УЛУЧШИТЬ: %d" % main.upgrade_cost(id)
		var b := _button(text, Vector2(300, 70), 22)
		b.disabled = lvl >= main.max_level or main.coins() < main.upgrade_cost(id)
		b.pressed.connect(_buy.bind(id))
		row.add_child(b)
	_pager("u", upage, total)


func _build_minigames() -> void:
	var head := _label("Новогодние мини-игры — награда монетами! В двух последних — секретный код", 20, Color(0.75, 1.0, 0.75))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(head)
	var ids: Array = main.minigame.game_ids()
	var total := _pages(ids.size(), MINIGAMES_PER_PAGE)
	gpage = clampi(gpage, 0, total - 1)
	# Листалка сверху, чтобы кнопки «НАЗАД» и «ДАЛЕЕ» всегда были видны.
	_pager("g", gpage, total)
	var first := gpage * MINIGAMES_PER_PAGE
	for gi in range(first, mini(first + MINIGAMES_PER_PAGE, ids.size())):
		var id: String = ids[gi]
		var info: Dictionary = main.minigame.get_info(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		root.add_child(row)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		col.custom_minimum_size = Vector2(820, 0)
		row.add_child(col)
		var name_col := Color(1.0, 0.55, 0.55) if info.get("code", false) else Color(1.0, 0.85, 0.35)
		col.add_child(_label("%d. %s" % [gi + 1, info["name"]], 26, name_col))
		var d := _label(info["desc"], 16, Color(1, 1, 1, 0.85))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(820, 0)
		col.add_child(d)
		col.add_child(_label("Награда: %s.  Лучшая: %d монет" % [info["pay"], main.minigame_best(id)], 16, Color(1.0, 0.85, 0.3)))
		var b := _button("ИГРАТЬ", Vector2(200, 76), 26)
		b.pressed.connect(Callable(main, "start_minigame").bind(id))
		row.add_child(b)


func go_back() -> bool:
	# Кнопка «Назад» телефона в меню: с прокачки и мини-игр — на миссии.
	if page != "missions":
		set_page("missions")
		return true
	return false


# ---------------------------------------------------------------- новогодний календарь

func _cal_button(text: String, col: Color, border: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(118, 66)
	b.add_theme_font_size_override("font_size", 28)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col if st != "pressed" else col.darkened(0.2)
		sb.set_corner_radius_all(12)
		sb.set_border_width_all(3)
		sb.border_color = border
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.45))
	return b


func _open_window(n: int) -> void:
	var got: String = main.open_calendar(n)
	if got != "":
		cal_msg = "%d декабря: %s" % [n, got]
	rebuild()


func _build_calendar() -> void:
	var d: Dictionary = main.calendar_today()
	var month := int(d["month"])
	var opened := 0
	for n in range(1, 32):
		if main.calendar_open(n):
			opened += 1
	var info := ""
	if month == 12:
		info = "Сегодня %d декабря. Открывай окошко каждый день! Открыто: %d из 31" % [int(d["day"]), opened]
	elif month == 1 and int(d["day"]) <= 14:
		info = "С Новым годом! Можно открыть все оставшиеся окошки до 14 января. Открыто: %d из 31" % opened
	else:
		info = "Календарь откроется 1 декабря. Открыто: %d из 31" % opened
	var head := _label(info, 20, Color(0.75, 1.0, 0.75))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(head)
	var legend := _label("Каждое окошко — подарок: монеты, каждый 7-й день — +1 уровень прокачки, 31 декабря — 1000 монет", 17, Color(1, 1, 1, 0.8))
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(legend)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	root.add_child(grid)
	for n in range(1, 32):
		var b: Button
		if main.calendar_open(n):
			b = _cal_button("%d" % n, Color(0.16, 0.42, 0.22), Color(0.4, 0.8, 0.45))
			b.disabled = true
			b.tooltip_text = main.calendar_prize_text(n)
		elif main.calendar_available(n):
			var special := n == 31 or n % 7 == 0
			b = _cal_button("%d" % n, Color(0.75, 0.12, 0.14) if not special else Color(0.80, 0.55, 0.05), Color(1.0, 0.85, 0.3))
			b.pressed.connect(_open_window.bind(n))
		else:
			b = _cal_button("%d" % n, Color(0.18, 0.2, 0.3), Color(0.35, 0.38, 0.5))
			b.disabled = true
		grid.add_child(b)
	var hint := "Красное окошко — можно открыть, золотое — особый подарок, зелёное — уже открыто, тёмное — ещё рано"
	var msg := _label(cal_msg if cal_msg != "" else hint, 24 if cal_msg != "" else 16, Color(1.0, 0.85, 0.3) if cal_msg != "" else Color(1, 1, 1, 0.7))
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(msg)

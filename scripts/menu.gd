extends Control
## Главное меню: монеты, список миссий и прокачка за монеты.

var main  # ссылка на главный скрипт (main.gd)
var page := "missions"
var apage := 0  # страница достижений
var spage := 0  # страница магазина
var shop_msg := ""
var shop_tab := "tanks"  # в магазине: «tanks» — раскраски танков, «drones» — дроны
# Колесо удачи: угол и анимация.
var wheel_ctrl: Control
var wheel_angle := 0.0
var spin_from := 0.0
var spin_to := 0.0
var spin_t := 0.0
var spinning := false
var wheel_note := ""
const ACH_PER_PAGE := 5
const SHOP_PER_PAGE := 4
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
	_update_spin(_delta)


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
	b.pressed.connect(func(): main.sfx("click", -10.0))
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
	elif which == "a":
		apage = clampi(apage + delta, 0, _pages(main.achievements.size(), ACH_PER_PAGE) - 1)
	elif which == "d":
		dpage = clampi(dpage + delta, 0, _pages(main.drone_list.size(), DRONES_PER_PAGE) - 1)
	elif which == "s":
		spage = clampi(spage + delta, 0, _pages(main.skins.size(), SHOP_PER_PAGE) - 1)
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

	var head_row := HBoxContainer.new()
	head_row.alignment = BoxContainer.ALIGNMENT_CENTER
	head_row.add_theme_constant_override("separation", 40)
	root.add_child(head_row)
	head_row.add_child(_label("ОКОПНЫЙ ФРОНТ", 40, Color(1.0, 0.85, 0.35)))
	head_row.add_child(_label("Монеты: %d" % main.coins(), 30, Color(1.0, 0.85, 0.3)))
	var snd := _button("ЗВУК: " + ("ВКЛ" if main.save_data.get("sound", true) else "ВЫКЛ"), Vector2(150, 50), 18)
	snd.pressed.connect(func():
		main.toggle_sound()
		rebuild())
	head_row.add_child(snd)
	var mus := _button("МУЗЫКА: " + ("ВКЛ" if main.save_data.get("music", true) else "ВЫКЛ"), Vector2(170, 50), 18)
	mus.pressed.connect(func():
		main.toggle_music()
		rebuild())
	head_row.add_child(mus)
	var sub := _label("С Новым годом, боец!  Подарок за каждый 5-й подбитый танк врага", 18, Color(1.0, 0.45, 0.45))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(sub)

	# Вкладки меню.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(top)
	var ready_n: int = main.ach_ready_count()
	var tabs := [
		["missions", "МИССИИ", Color.WHITE],
		["upgrades", "ПРОКАЧКА", Color.WHITE],
		["minigames", "МИНИ-ИГРЫ", Color(0.75, 1.0, 0.75)],
		["calendar", "КАЛЕНДАРЬ", Color(1.0, 0.7, 0.7)],
		["achievements", "ДОСТИЖЕНИЯ" + ((" (%d)" % ready_n) if ready_n > 0 else ""), Color(0.7, 0.85, 1.0)],
		["shop", "МАГАЗИН", Color(1.0, 0.8, 0.5)],
		["wheel", "КОЛЕСО", Color(1.0, 0.75, 1.0)],
	]
	for tb in tabs:
		var btn := _button(tb[1], Vector2(148, 60), 20)
		btn.modulate = Color(1.0, 0.85, 0.3) if page == tb[0] else tb[2]
		btn.pressed.connect(set_page.bind(tb[0]))
		top.add_child(btn)

	if page == "missions":
		_build_missions()
	elif page == "calendar":
		_build_calendar()
	elif page == "achievements":
		_build_achievements()
	elif page == "shop":
		_build_shop()
	elif page == "wheel":
		_build_wheel()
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
		main.sfx("gift", -3.0)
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


# ---------------------------------------------------------------- достижения

func _claim(id: String) -> void:
	if main.claim_achievement(id) > 0:
		main.sfx("coin", -3.0)
	rebuild()


func _build_achievements() -> void:
	var list: Array = main.achievements
	var total := _pages(list.size(), ACH_PER_PAGE)
	apage = clampi(apage, 0, total - 1)
	var done_n := 0
	for a in list:
		if main.ach_claimed(a["id"]):
			done_n += 1
	var head := _label("Получено достижений: %d из %d. Выполни цель — забери монеты!" % [done_n, list.size()], 20, Color(0.7, 0.85, 1.0))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(head)
	_pager("a", apage, total)
	var first := apage * ACH_PER_PAGE
	for i in range(first, mini(first + ACH_PER_PAGE, list.size())):
		var a: Dictionary = list[i]
		var have: int = main.stat(a["stat"])
		var goal := int(a["goal"])
		var claimed: bool = main.ach_claimed(a["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		root.add_child(row)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.custom_minimum_size = Vector2(800, 0)
		row.add_child(col)
		var name_col := Color(0.6, 1.0, 0.6) if claimed else Color(1.0, 0.85, 0.35)
		col.add_child(_label(str(a["name"]) + ("  — получено" if claimed else ""), 24, name_col))
		col.add_child(_label("%s — %d / %d   (награда %d монет)" % [a["desc"], mini(have, goal), goal, a["reward"]], 17, Color(1, 1, 1, 0.85)))
		var b: Button
		if claimed:
			b = _button("ПОЛУЧЕНО", Vector2(230, 62), 20)
			b.disabled = true
		elif have >= goal:
			b = _button("ЗАБРАТЬ %d" % int(a["reward"]), Vector2(230, 62), 22)
			b.modulate = Color(0.6, 1.0, 0.6)
			b.pressed.connect(_claim.bind(a["id"]))
		else:
			b = _button("%d%%" % int(100.0 * have / goal), Vector2(230, 62), 22)
			b.disabled = true
		row.add_child(b)


# ---------------------------------------------------------------- магазин

func _shop_action(id: String) -> void:
	shop_msg = main.buy_or_select_skin(id)
	main.sfx("coin", -4.0)
	rebuild()


func _draw_skin_preview(c: Control, sk: Dictionary, hidden: bool) -> void:
	# Маленький танк сверху в выбранной раскраске (секретный — силуэт со знаком вопроса).
	var p := c.size / 2.0
	var body: Color = sk["body"]
	if hidden:
		body = Color(0.08, 0.08, 0.12)
	c.draw_rect(Rect2(p + Vector2(-52, -26), Vector2(104, 52)), Color(0.13, 0.13, 0.12) if not hidden else Color(0.05, 0.05, 0.08))
	c.draw_rect(Rect2(p + Vector2(-46, -16), Vector2(92, 32)), body)
	if hidden:
		c.draw_circle(p + Vector2(-4, 0), 17.0, Color(0.12, 0.12, 0.18))
		c.draw_rect(Rect2(p + Vector2(8, -4), Vector2(56, 8)), Color(0.12, 0.12, 0.18))
		c.draw_string(ThemeDB.fallback_font, p + Vector2(-16, 14), "?", HORIZONTAL_ALIGNMENT_CENTER, 24, 40, Color(1.0, 0.85, 0.3))
		return
	if sk.has("spots"):
		for sp in [Vector2(-30, -6), Vector2(-10, 8), Vector2(14, -8), Vector2(30, 6)]:
			c.draw_circle(p + sp, 6.0, sk["spots"])
	var deco: String = sk.get("deco", "")
	if deco == "tree" or deco == "secret":
		var lights := [Color(1.0, 0.2, 0.2), Color(1.0, 0.85, 0.2), Color(0.3, 0.7, 1.0), Color(0.3, 1.0, 0.4)]
		for i in 10:
			c.draw_circle(p + Vector2(-42 + i * 9.3, -14), 3.0, lights[i % 4])
			c.draw_circle(p + Vector2(-42 + i * 9.3, 14), 3.0, lights[(i + 1) % 4])
	elif deco == "santa":
		c.draw_rect(Rect2(p + Vector2(-46, -16), Vector2(92, 5)), Color.WHITE)
		c.draw_rect(Rect2(p + Vector2(-46, 11), Vector2(92, 5)), Color.WHITE)
		c.draw_rect(Rect2(p + Vector2(10, -16), Vector2(6, 32)), Color(0.1, 0.08, 0.06))
	elif deco == "snowman":
		for i in 3:
			c.draw_circle(p + Vector2(-30 + i * 14, 0), 3.0, Color(0.1, 0.1, 0.1))
	var barrel: Color = sk["barrel"] if sk.has("barrel") else body.darkened(0.3)
	c.draw_rect(Rect2(p + Vector2(8, -4), Vector2(56, 8)), barrel)
	c.draw_circle(p + Vector2(-4, 0), 17.0, body.lightened(0.08))
	c.draw_line(p + Vector2(-16, -13), p + Vector2(-16, 13), sk["stripe"], 4.0)
	match deco:
		"titan":
			for i in 5:
				var x := -40.0 + i * 20.0
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(x - 4, -16), p + Vector2(x + 4, -16), p + Vector2(x, -26)]), Color(0.85, 0.95, 1.0))
				c.draw_colored_polygon(PackedVector2Array([p + Vector2(x - 4, 16), p + Vector2(x + 4, 16), p + Vector2(x, 26)]), Color(0.85, 0.95, 1.0))
			for k in 3:
				var d := Vector2.from_angle(k * PI / 3.0) * 11.0
				c.draw_line(p + Vector2(-4, 0) - d, p + Vector2(-4, 0) + d, Color(0.15, 0.45, 0.95), 3.0)
		"tree":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-16, 8), p + Vector2(8, 8), p + Vector2(-4, -16)]), Color(0.1, 0.5, 0.2))
			c.draw_circle(p + Vector2(-4, -17), 4.0, Color(1.0, 0.85, 0.2))
		"snowman":
			c.draw_circle(p + Vector2(-4, 0), 11.0, Color(0.08, 0.08, 0.1))
			c.draw_rect(Rect2(p + Vector2(-20, -3), Vector2(32, 5)), Color(0.85, 0.12, 0.12))
		"santa":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-14, -4), p + Vector2(6, -4), p + Vector2(-18, -24)]), Color(0.8, 0.08, 0.1))
			c.draw_circle(p + Vector2(-19, -25), 5.0, Color.WHITE)
		"secret":
			c.draw_circle(p + Vector2(-4, 0), 16.0, Color(1.0, 0.9, 0.4, 0.4))
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2.0 + i * PI / 5.0
				var rr := 13.0 if i % 2 == 0 else 5.5
				pts.append(p + Vector2(-4, 0) + Vector2(cos(a), sin(a)) * rr)
			c.draw_colored_polygon(pts, Color(1.0, 0.85, 0.2))


func _set_shop_tab(tab: String) -> void:
	shop_tab = tab
	shop_msg = ""
	rebuild()


func _build_shop() -> void:
	var tabs_row := HBoxContainer.new()
	tabs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs_row.add_theme_constant_override("separation", 16)
	root.add_child(tabs_row)
	for st in [["tanks", "ТАНКИ"], ["drones", "ДРОНЫ"]]:
		var tb := _button(st[1], Vector2(200, 54), 22)
		tb.modulate = Color(1.0, 0.85, 0.3) if shop_tab == st[0] else Color.WHITE
		tb.pressed.connect(_set_shop_tab.bind(st[0]))
		tabs_row.add_child(tb)
	if shop_tab == "drones":
		_build_drone_shop()
		return
	var list: Array = main.skins
	var total := _pages(list.size(), SHOP_PER_PAGE)
	spage = clampi(spage, 0, total - 1)
	var head := _label(shop_msg if shop_msg != "" else "Раскраски для твоих танков — видны в бою", 20, Color(1.0, 0.8, 0.5))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(head)
	_pager("s", spage, total)
	var cur: Dictionary = main.current_skin()
	var first := spage * SHOP_PER_PAGE
	for i in range(first, mini(first + SHOP_PER_PAGE, list.size())):
		var sk: Dictionary = list[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 24)
		root.add_child(row)
		var owned: bool = main.skin_owned(sk["id"])
		var hidden: bool = sk.get("secret", false) and not owned
		var prev := Control.new()
		prev.custom_minimum_size = Vector2(150, 70)
		prev.draw.connect(_draw_skin_preview.bind(prev, sk, hidden))
		row.add_child(prev)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.custom_minimum_size = Vector2(620, 0)
		row.add_child(col)
		var title := "СЕКРЕТНЫЙ ТАНК ???" if hidden else str(sk["name"])
		if sk.get("legend", false):
			title = "ЛЕГЕНДАРНЫЙ: " + title
		var title_col := Color(1.0, 0.55, 0.9) if sk.get("secret", false) else (Color(0.6, 1.0, 0.6) if sk.has("deco") else Color(1.0, 0.85, 0.35))
		if sk.get("legend", false):
			title_col = Color(0.45, 0.85, 1.0)
		col.add_child(_label(title, 26, title_col))
		var desc := ""
		if hidden:
			desc = "Новогодний секрет! Узнаешь, когда купишь. Даёт бонус всем танкам."
		elif sk.has("desc"):
			desc = str(sk["desc"])
		if desc != "":
			var dl := _label(desc, 15, Color(1, 1, 1, 0.75))
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dl.custom_minimum_size = Vector2(620, 0)
			col.add_child(dl)
		col.add_child(_label("Куплено" if owned else "Цена: %d монет" % int(sk["price"]), 17, Color(1.0, 0.85, 0.3)))
		var b: Button
		if cur["id"] == sk["id"]:
			b = _button("ВЫБРАНО", Vector2(230, 64), 22)
			b.disabled = true
		elif owned:
			b = _button("ВЫБРАТЬ", Vector2(230, 64), 22)
			b.pressed.connect(_shop_action.bind(sk["id"]))
		else:
			b = _button("КУПИТЬ %d" % int(sk["price"]), Vector2(230, 64), 22)
			b.disabled = main.coins() < int(sk["price"])
			b.pressed.connect(_shop_action.bind(sk["id"]))
		row.add_child(b)


# ---------------------------------------------------------------- колесо удачи

const WHEEL_COLS := [Color(0.80, 0.12, 0.14), Color(0.95, 0.70, 0.10), Color(0.15, 0.55, 0.25), Color(0.20, 0.40, 0.85),
	Color(0.80, 0.12, 0.14), Color(0.55, 0.20, 0.70), Color(0.15, 0.55, 0.25), Color(0.95, 0.70, 0.10)]


func start_spin() -> void:
	if spinning:
		return
	var k: int = main.spin_wheel()
	if k < 0:
		wheel_note = "Не хватает монет — нужно 300"
		rebuild()
		return
	var n: int = main.wheel.size()
	var seg := TAU / n
	var base := -PI / 2.0 - (k + 0.5) * seg + randf_range(-seg * 0.3, seg * 0.3)
	spin_from = wheel_angle
	spin_to = wheel_angle + 5.0 * TAU + fposmod(base - wheel_angle, TAU)
	spin_t = 0.0
	spinning = true
	main.sfx("bells", -5.0)
	wheel_note = ""
	rebuild()


func _update_spin(delta: float) -> void:
	if not spinning:
		return
	spin_t += delta / 3.5
	var p := minf(1.0, spin_t)
	var e := 1.0 - pow(1.0 - p, 3.0)
	wheel_angle = lerpf(spin_from, spin_to, e)
	if wheel_ctrl != null and is_instance_valid(wheel_ctrl):
		wheel_ctrl.queue_redraw()
	if p >= 1.0:
		spinning = false
		main.sfx("win", -4.0)
		wheel_angle = fposmod(wheel_angle, TAU)
		rebuild()


func _draw_wheel() -> void:
	var c := wheel_ctrl
	var font := ThemeDB.fallback_font
	var center := c.size / 2.0
	var R := minf(c.size.x, c.size.y) / 2.0 - 16.0
	var n: int = main.wheel.size()
	var seg := TAU / n
	c.draw_circle(center + Vector2(6, 8), R + 8.0, Color(0, 0, 0, 0.3))
	for k in n:
		var a0 := wheel_angle + k * seg
		var pts := PackedVector2Array([center])
		for j in 13:
			pts.append(center + Vector2.from_angle(a0 + seg * j / 12.0) * R)
		c.draw_colored_polygon(pts, WHEEL_COLS[k % WHEEL_COLS.size()])
		c.draw_line(center, center + Vector2.from_angle(a0) * R, Color(1, 1, 1, 0.8), 3.0)
		c.draw_set_transform(center, a0 + seg / 2.0, Vector2.ONE)
		c.draw_string(font, Vector2(R * 0.36, 9), str(main.wheel[k]["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 24 if k != 5 else 19, Color.WHITE)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	c.draw_arc(center, R, 0.0, TAU, 64, Color(1.0, 0.85, 0.3), 10.0)
	var tt := Time.get_ticks_msec() / 1000.0
	for j in 16:
		var on := (j + int(tt * 4.0)) % 2 == 0
		c.draw_circle(center + Vector2.from_angle(j * TAU / 16.0) * R, 5.0, Color(1, 1, 0.8) if on else Color(0.6, 0.45, 0.1))
	c.draw_circle(center, 30.0, Color(1.0, 0.85, 0.3))
	c.draw_circle(center, 22.0, Color(0.75, 0.12, 0.14))
	# Стрелка сверху.
	var tip := center + Vector2(0, -R + 18.0)
	var tri := PackedVector2Array([center + Vector2(-20, -R - 18.0), center + Vector2(20, -R - 18.0), tip])
	c.draw_colored_polygon(tri, Color(0.95, 0.95, 1.0))
	c.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.6, 0.1, 0.1), 3.0)


func _build_wheel() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 40)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(row)
	wheel_ctrl = Control.new()
	wheel_ctrl.custom_minimum_size = Vector2(400, 400)
	wheel_ctrl.draw.connect(_draw_wheel)
	row.add_child(wheel_ctrl)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.custom_minimum_size = Vector2(440, 0)
	row.add_child(col)
	col.add_child(_label("Колесо удачи", 34, Color(1.0, 0.75, 1.0)))
	var free_today: bool = main.wheel_free_today()
	var info := _label("Раз в день — бесплатно! Ещё раз — 300 монет. Призы: от 50 до 1000 монет или +1 уровень прокачки.", 18, Color(1, 1, 1, 0.85))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(440, 0)
	col.add_child(info)
	var b := _button("КРУТИТЬ БЕСПЛАТНО" if free_today else "КРУТИТЬ ЗА 300", Vector2(380, 84), 26)
	b.modulate = Color(0.7, 1.0, 0.7) if free_today else Color.WHITE
	b.disabled = spinning or (not free_today and main.coins() < 300)
	b.pressed.connect(start_spin)
	col.add_child(b)
	var msg := ""
	if spinning:
		msg = "Крутится..."
	elif wheel_note != "":
		msg = wheel_note
	elif str(main.save_data.get("wheel_msg", "")) != "":
		msg = "Последний приз: " + str(main.save_data["wheel_msg"])
	col.add_child(_label(msg, 26, Color(1.0, 0.85, 0.3)))


# ---------------------------------------------------------------- дроны в магазине

const DRONES_PER_PAGE := 3
var dpage := 0


func _drone_action(id: String) -> void:
	shop_msg = main.buy_or_toggle_drone(id)
	main.sfx("coin", -4.0)
	rebuild()


func _draw_drone_preview(c: Control, d: Dictionary) -> void:
	# Квадрокоптер сверху: корпус, четыре луча и винты.
	var p := c.size / 2.0
	var col: Color = d["color"]
	for k in 4:
		var a := PI / 4.0 + k * PI / 2.0
		var tip := p + Vector2(cos(a), sin(a)) * 26.0
		c.draw_line(p, tip, Color(0.15, 0.15, 0.15), 5.0)
		c.draw_circle(tip, 13.0, Color(0.75, 0.8, 0.88, 0.6))
		c.draw_arc(tip, 13.0, 0.0, TAU, 16, Color(0.3, 0.3, 0.35), 2.0)
	c.draw_rect(Rect2(p - Vector2(13, 13), Vector2(26, 26)), col)
	c.draw_rect(Rect2(p - Vector2(13, 13), Vector2(26, 26)), col.darkened(0.4), false, 2.0)
	c.draw_circle(p + Vector2(9, 0), 4.0, col.lightened(0.4))


func _build_drone_shop() -> void:
	var list: Array = main.drone_list
	var total := _pages(list.size(), DRONES_PER_PAGE)
	dpage = clampi(dpage, 0, total - 1)
	var head := _label(shop_msg if shop_msg != "" else "Дроны сами воюют в каждом бою. Сбить их нельзя. Купленного дрона можно оставить на базе.", 18, Color(0.6, 0.9, 1.0))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(head)
	_pager("d", dpage, total)
	var first := dpage * DRONES_PER_PAGE
	for i in range(first, mini(first + DRONES_PER_PAGE, list.size())):
		var d: Dictionary = list[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 24)
		root.add_child(row)
		var prev := Control.new()
		prev.custom_minimum_size = Vector2(110, 80)
		prev.draw.connect(_draw_drone_preview.bind(prev, d))
		row.add_child(prev)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.custom_minimum_size = Vector2(660, 0)
		row.add_child(col)
		col.add_child(_label(str(d["name"]), 26, Color(0.6, 0.9, 1.0)))
		var dl := _label(str(d["desc"]), 15, Color(1, 1, 1, 0.8))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(660, 0)
		col.add_child(dl)
		var owned: bool = main.drone_owned(d["id"])
		var on: bool = main.drone_enabled(d["id"])
		col.add_child(_label(("Куплен — " + ("в бою" if on else "на базе")) if owned else "Цена: %d монет" % int(d["price"]), 17, Color(1.0, 0.85, 0.3)))
		var b: Button
		if owned:
			b = _button("ОСТАВИТЬ НА БАЗЕ" if on else "В БОЙ", Vector2(250, 64), 20)
			b.modulate = Color(0.7, 1.0, 0.7) if not on else Color.WHITE
		else:
			b = _button("КУПИТЬ %d" % int(d["price"]), Vector2(250, 64), 22)
			b.disabled = main.coins() < int(d["price"])
		b.pressed.connect(_drone_action.bind(d["id"]))
		row.add_child(b)

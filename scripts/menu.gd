extends Control
## Главное меню: монеты, список миссий и прокачка за монеты.

var main  # ссылка на главный скрипт (main.gd)
var page := "missions"
var mpage := 0  # страница миссий
var upage := 0  # страница прокачки
const MISSIONS_PER_PAGE := 8
const UPGRADES_PER_PAGE := 5
var root: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	rebuild()


func _process(_delta: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	if root != null and is_instance_valid(root):
		root.size = root.get_combined_minimum_size()
		root.position = Vector2((size.x - root.size.x) / 2.0, maxf(10.0, (size.y - root.size.y) / 2.0))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.14, 0.10))
	# Простой фон: полоса окопа и силуэт танка.
	draw_rect(Rect2(0, size.y - 90, size.x, 90), Color(0.26, 0.20, 0.13))
	draw_rect(Rect2(0, size.y - 96, size.x, 10), Color(0.34, 0.27, 0.17))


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

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(top)
	top.add_child(_label("Монеты: %d" % main.coins(), 30, Color(1.0, 0.85, 0.3)))
	var b_m := _button("МИССИИ", Vector2(200, 70), 24)
	b_m.modulate = Color(1.0, 0.85, 0.3) if page == "missions" else Color.WHITE
	b_m.pressed.connect(set_page.bind("missions"))
	top.add_child(b_m)
	var b_u := _button("ПРОКАЧКА", Vector2(200, 70), 24)
	b_u.modulate = Color(1.0, 0.85, 0.3) if page == "upgrades" else Color.WHITE
	b_u.pressed.connect(set_page.bind("upgrades"))
	top.add_child(b_u)

	if page == "missions":
		_build_missions()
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

extends Node2D
## Первый вид поля боя «Окопный фронт».
## Пока это неподвижная картинка: земля, болота, по два окопа у каждой стороны,
## по 20 бойцов (по 10 в окопе) и по 5 танков. Всё рисуется кодом.

const SOLDIERS_PER_TRENCH := 10
const TANKS_PER_SIDE := 5

const COL_GROUND := Color(0.42, 0.33, 0.22)
const COL_SWAMP := Color(0.24, 0.29, 0.17)
const COL_SWAMP_WATER := Color(0.20, 0.26, 0.20)
const COL_TRENCH := Color(0.23, 0.17, 0.11)
const COL_TRENCH_EDGE := Color(0.33, 0.25, 0.16)
const COL_UNIFORM := Color(0.33, 0.38, 0.24)
const COL_HELMET := Color(0.25, 0.29, 0.18)
const COL_OURS := Color(1.0, 0.8, 0.2)    # жёлтая повязка — наши
const COL_ENEMY := Color(0.85, 0.2, 0.2)  # красная повязка — враги
const COL_TANK := Color(0.31, 0.36, 0.23)
const COL_TANK_DARK := Color(0.22, 0.26, 0.16)

# Окопы: x-координата центра. Слева — наши, справа — враги.
const OUR_TRENCHES := [150.0, 270.0]
const ENEMY_TRENCHES := [1010.0, 1130.0]
const TRENCH_TOP := 120.0
const TRENCH_BOTTOM := 620.0
const TRENCH_WIDTH := 36.0

var swamps: Array = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 7:
		var c := Vector2(rng.randf_range(420.0, 860.0), rng.randf_range(90.0, 650.0))
		var blobs: Array = []
		for j in 4:
			blobs.append({
				"p": c + Vector2(rng.randf_range(-45.0, 45.0), rng.randf_range(-25.0, 25.0)),
				"r": rng.randf_range(25.0, 50.0),
			})
		swamps.append(blobs)
	queue_redraw()
	# Проверка на GitHub: запуск с --smoke сразу закрывает игру.
	if "--smoke" in OS.get_cmdline_user_args():
		print("SMOKE OK: поле боя нарисовано")
		get_tree().quit.call_deferred()


func _draw() -> void:
	# Земля (с запасом, чтобы на широких экранах не было пустых краёв).
	draw_rect(Rect2(-1000, -1000, 3280, 2720), COL_GROUND)

	# Болота.
	for blobs in swamps:
		for b in blobs:
			draw_circle(b["p"], b["r"], COL_SWAMP)
		for b in blobs:
			draw_circle(b["p"], b["r"] * 0.55, COL_SWAMP_WATER)

	# Окопы и бойцы.
	for x in OUR_TRENCHES:
		_draw_trench(x, COL_OURS)
	for x in ENEMY_TRENCHES:
		_draw_trench(x, COL_ENEMY)

	# Танки: наши смотрят вправо, вражеские — влево.
	for i in TANKS_PER_SIDE:
		var y := 160.0 + i * 100.0
		_draw_tank(Vector2(380.0, y), 1.0, COL_OURS)
		_draw_tank(Vector2(900.0, y), -1.0, COL_ENEMY)

	# Заголовок.
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(0, 50), "Окопный фронт", HORIZONTAL_ALIGNMENT_CENTER, 1280, 34, Color.WHITE)
	draw_string(font, Vector2(0, 690), "20 бойцов и 5 танков с каждой стороны", HORIZONTAL_ALIGNMENT_CENTER, 1280, 18, Color(1, 1, 1, 0.8))


func _draw_trench(x: float, team: Color) -> void:
	var rect := Rect2(x - TRENCH_WIDTH / 2.0, TRENCH_TOP, TRENCH_WIDTH, TRENCH_BOTTOM - TRENCH_TOP)
	draw_rect(rect.grow(5.0), COL_TRENCH_EDGE)
	draw_rect(rect, COL_TRENCH)
	var step := (TRENCH_BOTTOM - TRENCH_TOP) / SOLDIERS_PER_TRENCH
	for i in SOLDIERS_PER_TRENCH:
		var p := Vector2(x, TRENCH_TOP + step * (i + 0.5))
		draw_circle(p, 11.0, COL_UNIFORM)  # бронежилет
		draw_circle(p, 7.0, COL_HELMET)    # каска
		draw_circle(p + Vector2(0, 9), 3.5, team)  # повязка


func _draw_tank(pos: Vector2, dir: float, team: Color) -> void:
	var hull := Rect2(pos - Vector2(30, 19), Vector2(60, 38))
	draw_rect(Rect2(hull.position - Vector2(0, 5), Vector2(60, 8)), COL_TANK_DARK)  # гусеница
	draw_rect(Rect2(hull.position + Vector2(0, 35), Vector2(60, 8)), COL_TANK_DARK) # гусеница
	draw_rect(hull, COL_TANK)
	draw_line(pos, pos + Vector2(48.0 * dir, 0), COL_TANK_DARK, 7.0)  # пушка
	draw_circle(pos, 13.0, COL_TANK_DARK)  # башня
	draw_circle(pos, 4.0, team)

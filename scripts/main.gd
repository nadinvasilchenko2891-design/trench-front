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
## Сашей (танкист) можно управлять напрямую: джойстик и кнопка ОГОНЬ.
## Миссии дают монеты, за монеты покупается прокачка (сохраняется в телефоне).
## Всё рисуется кодом, картинки не нужны.

const WORLD := Vector2(3600, 2000)
const SOLDIERS_PER_TRENCH := 20  # у игрока 40 бойцов: по 20 в двух окопах
const ENEMY_MAX_SOLDIERS := 44
const TANKS_PER_SIDE := 12  # у игрока 12 танков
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
const TANK_MIN_DIST := 84.0  # ближе танки друг к другу не подъезжают
const SOLDIER_SPEED := 80.0
const NAV_CELL := 50.0
const SW_CELL := 20.0
const GRID := 100.0
const TANK_S := 0.72  # масштаб рисунка танка
const SAVE_PATH := "user://save.json"
const MAX_LEVEL := 10

# Первые 8 миссий заданы вручную, остальные 24 строятся в _make_missions().
# Миссии: сколько у врага бойцов и танков, сколько мин, есть ли у врага
# ракетная установка (grad — перезарядка в секундах, 0 — нет), награда в монетах.
const BASE_MISSIONS := [
	{"name": "Первый бой", "soldiers": 10, "tanks": 1, "mines": 15, "grad": 0.0, "snipers": 0, "mg": 0, "bazookas": 1, "wave": 2, "reward": 150},
	{"name": "Болотная засада", "soldiers": 16, "tanks": 2, "mines": 25, "grad": 0.0, "snipers": 1, "mg": 1, "bazookas": 2, "wave": 3, "reward": 200},
	{"name": "Танковый прорыв", "soldiers": 12, "tanks": 5, "mines": 30, "grad": 0.0, "snipers": 1, "mg": 1, "bazookas": 2, "wave": 3, "reward": 250},
	{"name": "Минное поле", "soldiers": 20, "tanks": 3, "mines": 80, "grad": 40.0, "snipers": 1, "mg": 1, "bazookas": 3, "wave": 3, "reward": 300},
	{"name": "Снайперская дуэль", "soldiers": 20, "tanks": 3, "mines": 45, "grad": 35.0, "snipers": 4, "mg": 1, "bazookas": 3, "wave": 3, "reward": 350},
	{"name": "Огненный вал", "soldiers": 20, "tanks": 5, "mines": 45, "grad": 22.0, "snipers": 1, "mg": 2, "bazookas": 3, "wave": 4, "reward": 400},
	{"name": "Последний окоп", "soldiers": 30, "tanks": 6, "mines": 50, "grad": 25.0, "snipers": 2, "mg": 3, "bazookas": 4, "wave": 4, "reward": 500},
	{"name": "Генеральное сражение", "soldiers": 40, "tanks": 8, "mines": 60, "grad": 18.0, "snipers": 3, "mg": 4, "bazookas": 5, "wave": 5, "reward": 700},
]

const EXTRA_MISSION_NAMES := [
	"Ночной штурм", "Переправа", "Высота 112", "Стальной кулак", "Туман над болотом",
	"Железный рубеж", "Котёл", "Контрудар", "Разведка боем", "Огненная дуга",
	"Прорыв обороны", "Танковое кладбище", "Минная западня", "Ракетный дождь", "Северный фланг",
	"Южный фланг", "Штурм окопов", "Броневой вал", "Последний резерв", "Буря",
	"Стальной шторм", "Неприступный рубеж", "Решающий бой", "Победа",
]

# Прокачка за монеты: цена уровня = 100 × (уровень + 1), максимум 10 уровней.
const UPGRADES := [
	{"id": "hp", "name": "Здоровье бойцов", "desc": "+20% за уровень"},
	{"id": "dmg", "name": "Урон бойцов", "desc": "+15% за уровень"},
	{"id": "rate", "name": "Скорострельность", "desc": "+8% за уровень"},
	{"id": "speed", "name": "Скорость пехоты", "desc": "+6% за уровень"},
	{"id": "heal", "name": "Аптечки доктора", "desc": "+30% лечения за уровень"},
	{"id": "tank", "name": "Броня танков", "desc": "+20% за уровень"},
	{"id": "tank_dmg", "name": "Урон танков", "desc": "+15% за уровень"},
	{"id": "tank_reload", "name": "Перезарядка танков", "desc": "−6% за уровень"},
	{"id": "tank_speed", "name": "Скорость танков", "desc": "+6% за уровень"},
	{"id": "sasha", "name": "Броня танка Саши", "desc": "+25% за уровень"},
	{"id": "bazooka", "name": "Урон базуки", "desc": "+20% за уровень"},
	{"id": "grad", "name": "Перезарядка ракет", "desc": "−6% за уровень"},
	{"id": "grad_power", "name": "Сила ракетного залпа", "desc": "+15% за уровень"},
	{"id": "mines", "name": "Сапёры", "desc": "−7% мин на поле за уровень"},
	{"id": "coins", "name": "Трофеи", "desc": "+10% монет за бой за уровень"},
]

# Карты (погода). На всех картах только зима: снег, снежная буря, гололёд, град.
# Погода идёт по кругу: миссия 1 — снег, 2 — снежная буря, 3 — гололёд, 4 — град, 5 — снова снег...
# range_k — насколько далеко видят бойцы и танки, mud — скорость всех, turn_k — как быстро поворачивают танки.
const THEMES := [
	{"name": "Снег", "ground": Color(0.86, 0.88, 0.91), "swamp": Color(0.72, 0.83, 0.90), "water": Color(0.62, 0.77, 0.88),
		"reed": Color(0.55, 0.52, 0.42), "trench": Color(0.42, 0.40, 0.38), "edge": Color(0.95, 0.96, 0.98),
		"sand": Color(0.80, 0.80, 0.78), "crater": Color(0.50, 0.48, 0.45), "obstacle": "ice", "weather": "snow",
		"blobs": 14, "slow": 0.5, "mud": 0.9},
	{"name": "Снежная буря", "ground": Color(0.90, 0.92, 0.95), "swamp": Color(0.74, 0.84, 0.92), "water": Color(0.65, 0.79, 0.90),
		"reed": Color(0.55, 0.52, 0.42), "trench": Color(0.45, 0.43, 0.42), "edge": Color(0.97, 0.98, 1.0),
		"sand": Color(0.82, 0.82, 0.80), "crater": Color(0.55, 0.53, 0.50), "obstacle": "ice", "weather": "blizzard",
		"blobs": 16, "slow": 0.5, "mud": 0.8, "range_k": 0.75},
	{"name": "Гололёд", "ground": Color(0.78, 0.86, 0.92), "swamp": Color(0.62, 0.78, 0.90), "water": Color(0.55, 0.72, 0.88),
		"reed": Color(0.55, 0.55, 0.50), "trench": Color(0.40, 0.42, 0.46), "edge": Color(0.88, 0.93, 0.97),
		"sand": Color(0.78, 0.82, 0.86), "crater": Color(0.48, 0.52, 0.56), "obstacle": "ice", "weather": "ice",
		"blobs": 18, "slow": 0.5, "mud": 0.85, "turn_k": 0.55},
	{"name": "Град", "ground": Color(0.82, 0.84, 0.87), "swamp": Color(0.68, 0.78, 0.86), "water": Color(0.58, 0.72, 0.84),
		"reed": Color(0.52, 0.50, 0.42), "trench": Color(0.38, 0.37, 0.36), "edge": Color(0.92, 0.93, 0.95),
		"sand": Color(0.76, 0.76, 0.75), "crater": Color(0.46, 0.45, 0.43), "obstacle": "ice", "weather": "hail",
		"blobs": 15, "slow": 0.5, "mud": 0.9, "range_k": 0.85},
]
# Ещё 40 миссий (5 страниц): погода идёт по кругу из всех 11 видов,
# враги с 39-й миссии — «элита»: бойцы крепче и бьют сильнее.
const ELITE_MISSION_NAMES := [
	"Рассвет", "Стальная стена", "Огненный рубеж", "Танковый клин", "Северный ветер",
	"Красная высота", "Пылающий горизонт", "Железный дождь", "Тихая переправа", "Ледяной прорыв",
	"Чёрный лес", "Песчаный вал", "Ночные огни", "Громовой удар", "Дальний рубеж",
	"Крепость", "Мёртвая зона", "Броневой кулак", "Последний шанс", "Удар с фланга",
	"Окружение", "Прорыв блокады", "Высота 300", "Каменный мост", "Серая зона",
	"Кольцо", "Танковый марш", "Огненный шквал", "Тяжёлый рассвет", "Глубокий рейд",
	"Болотный край", "Дым над полем", "Седьмой рубеж", "Стальной дождь", "Линия фронта",
	"Зимний штурм", "Жаркий полдень", "Тёмная ночь", "Генеральный штурм", "Великая победа",
]
const BASE_THEME_COUNT := 4

const FINAL_MISSIONS := [
	["Туманное утро", 5], ["Ночная вылазка", 6], ["Листопад", 7],
	["Метель", 8], ["Песчаная буря", 9], ["Гроза над фронтом", 10],
]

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
var missions: Array = []
var upgrades := UPGRADES
var themes := THEMES
var theme: Dictionary = THEMES[0]
var bg: Node2D
var decals: Node2D
var decals_dirty := true
var decals_t := 0.0
var perf_us := 0
var perf_frames := 0
var gifts: Array = []
var rage_t := 0.0  # «новогодняя ярость» из подарка: урон ×1.5
var ice_glints: Array = []
var lod := false
var santa: Dictionary = {}
var santa_t := 25.0
var santa_trail: Array = []
var santa_flights := 0
var santa_dropped := 0
var fireworks: Array = []
var firework_t := 6.0
var tanks_killed := 0  # сколько вражеских танков подбито в этом бою
const GIFT_EVERY := 5  # подарок за каждый 5-й подбитый танк
var gift_every := GIFT_EVERY
var trees: Array = []
var swamp_grid := PackedByteArray()
var sw_w := 0
var sw_h := 0
var grid: Dictionary = {}
var mine_grid: Dictionary = {}
var tank_hull := PackedVector2Array()
var tank_turret := PackedVector2Array()
var max_level := MAX_LEVEL

var cam: Camera2D
var hud
var rng := RandomNumberGenerator.new()
var astar := AStarGrid2D.new()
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

var menu
var minigame
var audio
var view3d  # 3D-сцена боя (scripts/view3d.gd)
var use_3d := true
var test_args: Dictionary = {}  # ключи для проверки: --battle --mission=N --shot=путь --shot-time=сек
var shot_done := false
var trenches := TRENCHES
var launcher_pos := LAUNCHER_POS
var trench_top := TRENCH_TOP
var trench_bottom := TRENCH_BOTTOM
var gift_fall := GIFT_FALL
var crater_count := 0  # сколько воронок появилось за бой (для 3D-земли)
var paused := false
var game_speed := 1  # 1 — обычная скорость боя, 2 — ускорение
var in_battle := false
var mission_idx := 0
var cfg: Dictionary = {}
var save_data: Dictionary = {}
var battle_coins := 0
var result_text := ""

# Прямое управление танком Саши.
var drive := false
var driven: Dictionary = {}
var joy := Vector2.ZERO
var joy_index := -1
var aim_point := Vector2.ZERO
var aim_t := 0.0
var fire_pending := false
# Вид от первого лица: "top" — сверху, "fp_tank" — из танка Саши, "fp_drone" — с камеры дрона.
var view_mode := "top"
var fp_yaw := 0.0  # куда смотрит камера (угол на карте)
var fp_pitch := -0.12  # наклон камеры вверх/вниз
var fp_aim := Vector2.ZERO  # точка земли в центре прицела


func _ready() -> void:
	smoke = "--smoke" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		var parts: PackedStringArray = a.trim_prefix("--").split("=")
		test_args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	# Фон (земля, болота, окопы) рисуется один раз, следы боя — только при изменениях.
	bg = Node2D.new()
	bg.z_index = -10
	bg.draw.connect(_draw_bg)
	add_child(bg)
	decals = Node2D.new()
	decals.z_index = -5
	decals.draw.connect(_draw_decals)
	add_child(decals)
	_make_tank_shapes()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = preload("res://scripts/hud.gd").new()
	hud.main = self
	layer.add_child(hud)
	_make_missions()
	_load_save()
	var menu_layer := CanvasLayer.new()
	menu_layer.layer = 2
	add_child(menu_layer)
	menu = preload("res://scripts/menu.gd").new()
	menu.main = self
	menu_layer.add_child(menu)
	# Новогодние мини-игры — свой слой поверх меню.
	var mg_layer := CanvasLayer.new()
	mg_layer.layer = 3
	add_child(mg_layer)
	minigame = preload("res://scripts/minigames.gd").new()
	minigame.main = self
	mg_layer.add_child(minigame)
	# Звук и музыка.
	audio = preload("res://scripts/audio.gd").new()
	add_child(audio)
	audio.sound_on = bool(save_data.get("sound", true))
	audio.music_on = bool(save_data.get("music", true)) and not smoke
	# 3D-сцена боя. 2D-рисование мира выключается, интерфейс остаётся поверх.
	if use_3d:
		view3d = preload("res://scripts/view3d.gd").new()
		view3d.main = self
		add_child(view3d)
		view3d.visible = false
		bg.visible = false
		decals.visible = false
	if smoke:
		save_data = _new_save()
		save_data["coins"] = 5000
		for u in UPGRADES:
			buy_upgrade(u["id"])
		buy_upgrade("hp")
		print("SMOKE: прокачка ", save_data["up"], " монет ", save_data["coins"])
		menu.open_current()
		menu._turn("m", 3)
		menu._turn("u", 2)
		menu._turn("u", -1)
		print("SMOKE: меню ок, миссий ", missions.size(), ", прокачек ", UPGRADES.size())
		menu.set_page("minigames")
		menu._turn("g", 2)
		menu._turn("g", -2)

		menu.set_page("calendar")
		print("SMOKE: магазин: ", buy_or_select_skin("xmas"), "; ", buy_or_select_skin("gold"), "; раскраска ", current_skin()["name"])
		save_data["coins"] = coins() + 30000
		print("SMOKE: новогодние танки: ", buy_or_select_skin("ny_tree"), "; ", buy_or_select_skin("ny_snowman"), "; ", buy_or_select_skin("ny_santa"), "; ", buy_or_select_skin("ny_secret"))
		save_data["coins"] = coins() + 35000
		print("SMOKE: легендарный: ", buy_or_select_skin("ny_titan"))
		save_data["coins"] = coins() + 40000
		for dd in DRONES:
			print("SMOKE: дрон: ", buy_or_toggle_drone(dd["id"]))
		var spin1 := spin_wheel()
		var spin2 := spin_wheel()
		print("SMOKE: колесо: сектор ", spin1, ", ещё раз ", spin2, ", ", save_data["wheel_msg"], ", монет ", coins())
		add_stat("tanks", 3)
		print("SMOKE: достижения: готово ", ach_ready_count(), ", забрал ", claim_achievement("tanks_1"), " и ", claim_achievement("skin_1"), " монет")
		menu.set_page("achievements")
		menu._turn("a", 1)
		menu.set_page("shop")
		menu._set_shop_tab("drones")
		menu._turn("d", 1)
		menu.set_page("wheel")
		menu.start_spin()
		var td := calendar_today()
		if int(td["month"]) == 12:
			print("SMOKE: календарь, окошко 1: ", open_calendar(1), ", повторно: «", open_calendar(1), "»")
		else:
			print("SMOKE: календарь, сегодня не декабрь, окошко 1 доступно: ", calendar_available(1))
		if test_args.has("battle"):
			# Для проверки: сразу бой (и, если надо, снимок экрана).
			if test_args.has("skin"):
				save_data["skins"][test_args["skin"]] = true
				save_data["skin"] = test_args["skin"]
			start_mission(int(test_args.get("mission", "0")))
			if test_args.has("zoom"):
				cam.zoom = Vector2.ONE * float(test_args["zoom"])
			return
		start_minigame("catch")
	else:
		go_menu()


# ================================================================ сохранение, меню, миссии, прокачка

func _make_missions() -> void:
	missions = BASE_MISSIONS.duplicate(true)
	for k in range(1, EXTRA_MISSION_NAMES.size() + 1):
		missions.append({
			"name": EXTRA_MISSION_NAMES[k - 1],
			"soldiers": mini(ENEMY_MAX_SOLDIERS, 24 + k),
			"tanks": mini(12, 5 + k / 3),
			"mines": mini(120, 50 + 3 * k),
			"grad": maxf(10.0, 22.0 - k * 0.5),
			"snipers": 2 + k / 5,
			"mg": 3 + k / 5,
			"bazookas": 4 + k / 4,
			"wave": mini(8, 4 + k / 4),
			"reward": 700 + 60 * k,
		})
	for i in missions.size():
		missions[i]["theme"] = i % BASE_THEME_COUNT
	# Ещё 6 миссий, у каждой своя новая погода.
	var base_k := EXTRA_MISSION_NAMES.size()
	for j in FINAL_MISSIONS.size():
		var k := base_k + 1 + j
		missions.append({
			"name": FINAL_MISSIONS[j][0],
			"soldiers": ENEMY_MAX_SOLDIERS,
			"tanks": 12,
			"mines": mini(130, 50 + 3 * k),
			"grad": maxf(9.0, 22.0 - k * 0.5),
			"snipers": 2 + k / 5,
			"mg": 3 + k / 5,
			"bazookas": 4 + k / 4,
			"wave": 8,
			"reward": 700 + 60 * k,
			"theme": FINAL_MISSIONS[j][1],
		})
	for j in ELITE_MISSION_NAMES.size():
		var k := base_k + FINAL_MISSIONS.size() + 1 + j
		missions.append({
			"name": ELITE_MISSION_NAMES[j],
			"soldiers": ENEMY_MAX_SOLDIERS,
			"tanks": 12,
			"mines": mini(140, 50 + 3 * k),
			"grad": maxf(8.0, 22.0 - k * 0.5),
			"snipers": mini(8, 2 + k / 5),
			"mg": mini(8, 3 + k / 5),
			"bazookas": mini(10, 4 + k / 4),
			"wave": 8,
			"reward": 700 + 60 * k,
			"theme": 0,
		})
	# Погода у всех миссий по кругу: снег, снежная буря, гололёд, град.
	for i in missions.size():
		missions[i]["theme"] = i % THEMES.size()


# Элитные враги с 39-й миссии: +3% здоровья и урона бойцов за каждую миссию.
func enemy_elite_k(i: int) -> float:
	return 1.0 + 0.03 * maxi(0, i - 37)


# Насколько вражеские танки сильнее наших базовых: растёт с каждой миссией.
func enemy_tank_hp_k(i: int) -> float:
	return 1.3 + 0.06 * i


func enemy_tank_dmg_k(i: int) -> float:
	return 1.2 + 0.04 * i


func _new_save() -> Dictionary:
	var up := {}
	for u in UPGRADES:
		up[u["id"]] = 0
	return {"coins": 0, "up": up, "done": {}, "mg_best": {}, "cal": {}, "stats": {}, "ach": {},
		"skins": {"base": true}, "skin": "base", "spin_day": "", "wheel_msg": "", "sound": true, "music": true, "drones": {}}


func _load_save() -> void:
	save_data = _new_save()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary):
		return
	save_data["coins"] = int(d.get("coins", 0))
	var up_in = d.get("up", {})
	if up_in is Dictionary:
		for u in UPGRADES:
			save_data["up"][u["id"]] = clampi(int(up_in.get(u["id"], 0)), 0, MAX_LEVEL)
	var done_in = d.get("done", {})
	if done_in is Dictionary:
		for k in done_in.keys():
			save_data["done"][str(k)] = true
	for key in ["stats", "ach", "skins"]:
		var v = d.get(key, {})
		if v is Dictionary:
			for k in v.keys():
				save_data[key][str(k)] = v[k] if key == "stats" else true
	save_data["skin"] = str(d.get("skin", "base"))
	save_data["spin_day"] = str(d.get("spin_day", ""))
	save_data["wheel_msg"] = str(d.get("wheel_msg", ""))
	var dr_in = d.get("drones", {})
	if dr_in is Dictionary:
		for k in dr_in.keys():
			save_data["drones"][str(k)] = bool(dr_in[k])
	save_data["sound"] = bool(d.get("sound", true))
	save_data["music"] = bool(d.get("music", true))
	var cal_in = d.get("cal", {})
	if cal_in is Dictionary:
		for k in cal_in.keys():
			save_data["cal"][str(k)] = true
	var best_in = d.get("mg_best", {})
	if best_in is Dictionary:
		for k in best_in.keys():
			save_data["mg_best"][str(k)] = int(best_in[k])


func write_save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(save_data))


func coins() -> int:
	return int(save_data["coins"])


func level(id: String) -> int:
	return int(save_data["up"].get(id, 0))


func upgrade_cost(id: String) -> int:
	return 100 * (level(id) + 1)


func buy_upgrade(id: String) -> bool:
	if level(id) >= MAX_LEVEL or coins() < upgrade_cost(id):
		return false
	save_data["coins"] = coins() - upgrade_cost(id)
	save_data["up"][id] = level(id) + 1
	write_save()
	return true


func mission_done(i: int) -> bool:
	return save_data["done"].has(str(i))


func mission_open(i: int) -> bool:
	return i == 0 or mission_done(i - 1)


func start_mission(i: int) -> void:
	paused = false
	if view3d != null:
		view3d.visible = true
	mission_idx = clampi(i, 0, missions.size() - 1)
	cfg = missions[mission_idx]
	theme = THEMES[int(cfg.get("theme", 0))]
	in_battle = true
	menu.visible = false
	hud.visible = true
	_start_battle()


func retry() -> void:
	start_mission(mission_idx)


func _notification(what: int) -> void:
	# Кнопка «Назад» на телефоне: из мини-игры и из боя — в меню, в меню — на миссии.
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if minigame != null and minigame.visible:
		close_minigame()
	elif in_battle:
		if winner != -1:
			go_menu()
		else:
			toggle_pause()
	elif menu != null:
		menu.go_back()


# ================================================================ звук, пауза, скорость

func sfx(name: String, volume_db: float = -6.0) -> void:
	if audio != null:
		audio.play(name, volume_db)


func _sfx_at(name: String, pos: Vector2, volume_db: float) -> void:
	# Звуки боя слышно, только если это происходит на экране или рядом.
	if get_view_rect().grow(250.0).has_point(pos):
		sfx(name, volume_db)


func toggle_sound() -> void:
	save_data["sound"] = not bool(save_data.get("sound", true))
	audio.sound_on = save_data["sound"]
	write_save()


func toggle_music() -> void:
	save_data["music"] = not bool(save_data.get("music", true))
	audio.set_music(save_data["music"])
	write_save()


func toggle_pause() -> void:
	if not in_battle or winner != -1:
		return
	paused = not paused
	touches.clear()
	joy = Vector2.ZERO
	joy_index = -1


func toggle_gfx() -> void:
	save_data["gfx"] = "low" if save_data.get("gfx", "high") == "high" else "high"
	write_save()
	if view3d != null:
		view3d.apply_quality()


func pilot() -> bool:
	# Игрок сам управляет: танком Саши или дроном (джойстик + кнопка огня).
	return drive or view_mode == "fp_drone"


func manual_drone() -> Dictionary:
	for d in drones:
		if d.get("manual", false):
			return d
	return {}


func toggle_view() -> void:
	# В танке: вид сверху ↔ вид из танка. С дроном: переключиться на следующий дрон.
	if view_mode == "fp_drone":
		toggle_drone_view()
		return
	if not drive:
		return
	if view_mode == "fp_tank":
		view_mode = "top"
		_say("Вид сверху")
	else:
		view_mode = "fp_tank"
		fp_yaw = float(driven["tur"])
		fp_pitch = -0.12
		_say("Вид из танка: води пальцем по экрану — поворот башни")


func toggle_drone_view() -> void:
	# Кнопка ДРОН: берём управление следующим дроном; после последнего — обратно к командованию.
	if winner != -1:
		return
	var ready: Array = []
	for d in drones:
		if d["state"] != "reload":
			ready.append(d)
	if drones.is_empty():
		_say("Дронов нет — купи в магазине (вкладка ДРОНЫ)")
		return
	var cur := manual_drone()
	var start := 0
	if not cur.is_empty():
		cur["manual"] = false
		start = ready.find(cur) + 1
	if start >= ready.size() or ready.is_empty():
		view_mode = "top"
		if not cur.is_empty():
			cam.position = cur["pos"]
		_say("Командование войсками")
		return
	if drive:
		drive = false
		driven = {}
	joy = Vector2.ZERO
	joy_index = -1
	var d: Dictionary = ready[start]
	d["manual"] = true
	view_mode = "fp_drone"
	fp_yaw = 0.0
	fire_pending = false
	_say("Ты управляешь: " + String(_drone_info(d["id"]).get("name", "дрон")))


func exit_pilot() -> void:
	if view_mode == "fp_drone":
		var d := manual_drone()
		if not d.is_empty():
			d["manual"] = false
			cam.position = d["pos"]
		view_mode = "top"
		joy = Vector2.ZERO
		joy_index = -1
		_say("Командование войсками")
		return
	toggle_drive()


func drone_action_name(id: String) -> String:
	match id:
		"bomber":
			return "БОМБА"
		"santa":
			return "ПОДАРОК"
		"scout":
			return "СКАН"
		"medic":
			return "ЛЕЧИТЬ"
		"kamikaze":
			return "ТАРАН"
		"laser":
			return "ЛАЗЕР"
	return "ОГОНЬ"


func drone_reload(id: String) -> float:
	match id:
		"bomber":
			return 1.8
		"santa":
			return 10.0
		"scout":
			return 2.0
		"medic":
			return 3.0
		"laser":
			return 0.1
	return 1.0


func _manual_drone(d: Dictionary, dt: float) -> void:
	# Дрон под управлением игрока: джойстик — полёт (вперёд — куда смотрит камера),
	# палец по экрану — поворот, кнопка — действие в точку прицела.
	var fwd := joy.rotated(fp_yaw + PI / 2.0)
	var p: Vector2 = d["pos"]
	p += fwd * 300.0 * dt
	d["pos"] = p.clamp(Vector2(60, 60), WORLD - Vector2(60, 60))
	d["laser"] = -1
	var id := String(d["id"])
	if id == "laser":
		# Лазер бьёт сам — по врагу, который ближе всего к прицелу.
		var best: Dictionary = {}
		var bd := 260.0
		for u in units:
			if u["alive"] and int(u["team"]) == 1:
				var dd := fp_aim.distance_to(u["pos"])
				if dd < bd:
					bd = dd
					best = u
		if not best.is_empty():
			_damage(best, 34.0 * dt, "laser")
			d["laser"] = int(best["id"])
	if not fire_pending:
		return
	fire_pending = false
	if float(d["cd"]) > 0.0 or id == "laser":
		return
	d["cd"] = drone_reload(id)
	var aim := fp_aim.clamp(Vector2(40, 40), WORLD - Vector2(40, 40))
	match id:
		"bomber":
			bombs.append({"pos": aim, "t": 0.0})
			drone_stats["bombs"] += 1
			sfx("click", -6.0)
		"santa":
			_spawn_gift(aim)
			drone_stats["gifts"] += 1
		"scout":
			var found := 0
			for m in mines:
				if m["alive"] and (m["pos"] as Vector2).distance_to(aim) < 220.0:
					m["alive"] = false
					_explode(m["pos"], 0, 80.0, 70.0, "mine")
					drone_stats["mines"] += 1
					found += 1
			_say("Сканер: взорвано мин — %d" % found)
		"medic":
			var healed := 0.0
			for u in units:
				if u["alive"] and int(u["team"]) == 0 and aim.distance_to(u["pos"]) < 200.0:
					var before := float(u["hp"])
					u["hp"] = minf(float(u["max_hp"]), before + (60.0 if u["tank"] else 40.0))
					healed += float(u["hp"]) - before
			drone_stats["healed"] += healed
			_say("Аптечки сброшены: +%d здоровья" % int(healed))
		"kamikaze":
			_explode(aim, 0, 350.0, 55.0, "rocket")
			drone_stats["hits"] += 1
			d["state"] = "reload"
			d["cd"] = 14.0
			d["manual"] = false
			d["pos"] = d["home"]
			view_mode = "top"
			cam.position = aim
			joy = Vector2.ZERO
			_say("Таран! Дрон-камикадзе вернётся через 14 с")


func toggle_speed() -> void:
	game_speed = 2 if game_speed == 1 else 1
	_say("Скорость боя ×%d" % game_speed)


func start_minigame(id: String) -> void:
	in_battle = false
	if view3d != null:
		view3d.visible = false
	hud.visible = false
	menu.visible = false
	minigame.start(id)


func finish_minigame(id: String, reward: int) -> void:
	# Награда за мини-игру — монеты, сразу в копилку.
	save_data["coins"] = coins() + reward
	add_stat("mg")
	if minigame.won and minigame.get_info(id).get("code", false):
		add_stat("codes")
	if reward > minigame_best(id):
		save_data["mg_best"][id] = reward
	write_save()
	if smoke:
		print("SMOKE: мини-игра %s, награда %d монет" % [id, reward])
		var order: Array = minigame.game_ids()
		var next := order.find(id) + 1
		if next < order.size():
			call_deferred("start_minigame", order[next])
		else:
			minigame.visible = false
			call_deferred("start_mission", 0)


# ================================================================ статистика и достижения

# Каждое достижение: какой счётчик смотрим, сколько нужно и сколько монет даём.
const ACHIEVEMENTS := [
	{"id": "tanks_1", "name": "Первый трофей", "desc": "Подбей 1 вражеский танк", "stat": "tanks", "goal": 1, "reward": 100},
	{"id": "tanks_50", "name": "Танкобой", "desc": "Подбей 50 вражеских танков", "stat": "tanks", "goal": 50, "reward": 500},
	{"id": "tanks_200", "name": "Гроза брони", "desc": "Подбей 200 вражеских танков", "stat": "tanks", "goal": 200, "reward": 1500},
	{"id": "soldiers_100", "name": "Меткий стрелок", "desc": "Победи 100 вражеских бойцов", "stat": "soldiers", "goal": 100, "reward": 300},
	{"id": "soldiers_1000", "name": "Стена фронта", "desc": "Победи 1000 вражеских бойцов", "stat": "soldiers", "goal": 1000, "reward": 2000},
	{"id": "wins_1", "name": "Первая победа", "desc": "Выиграй 1 миссию", "stat": "wins", "goal": 1, "reward": 100},
	{"id": "wins_10", "name": "Ветеран", "desc": "Выиграй 10 миссий", "stat": "wins", "goal": 10, "reward": 600},
	{"id": "wins_30", "name": "Генерал", "desc": "Выиграй 30 миссий", "stat": "wins", "goal": 30, "reward": 2000},
	{"id": "done_78", "name": "Великая победа", "desc": "Пройди все 78 миссий", "stat": "done", "goal": 78, "reward": 10000},
	{"id": "gifts_10", "name": "Помощник Деда Мороза", "desc": "Открой 10 подарков с неба", "stat": "gifts", "goal": 10, "reward": 400},
	{"id": "mg_20", "name": "Игроман", "desc": "Сыграй 20 мини-игр", "stat": "mg", "goal": 20, "reward": 300},
	{"id": "codes_1", "name": "Взломщик", "desc": "Получи секретный код в мини-игре", "stat": "codes", "goal": 1, "reward": 500},
	{"id": "cal_10", "name": "Терпеливый", "desc": "Открой 10 окошек календаря", "stat": "cal", "goal": 10, "reward": 400},
	{"id": "spins_7", "name": "Везунчик", "desc": "Крутни колесо удачи 7 раз", "stat": "spins", "goal": 7, "reward": 300},
	{"id": "skin_1", "name": "Модник", "desc": "Купи раскраску танка в магазине", "stat": "skins", "goal": 1, "reward": 200},
	{"id": "drone_1", "name": "Пилот дронов", "desc": "Купи первого дрона", "stat": "drones", "goal": 1, "reward": 300},
	{"id": "upg_max", "name": "Максимум", "desc": "Прокачай любой навык до 10 уровня", "stat": "upg_max", "goal": 10, "reward": 1000},
]
var achievements := ACHIEVEMENTS


func add_stat(name: String, n: int = 1) -> void:
	save_data["stats"][name] = int(save_data["stats"].get(name, 0)) + n


func stat(name: String) -> int:
	match name:
		"done":
			return save_data["done"].size()
		"cal":
			return save_data["cal"].size()
		"skins":
			return maxi(0, save_data["skins"].size() - 1)
		"drones":
			return save_data["drones"].size()
		"upg_max":
			var best := 0
			for u in UPGRADES:
				best = maxi(best, level(u["id"]))
			return best
	return int(save_data["stats"].get(name, 0))


func ach_claimed(id: String) -> bool:
	return save_data["ach"].has(id)


func ach_ready(a: Dictionary) -> bool:
	return not ach_claimed(a["id"]) and stat(a["stat"]) >= int(a["goal"])


func ach_ready_count() -> int:
	var n := 0
	for a in ACHIEVEMENTS:
		if ach_ready(a):
			n += 1
	return n


func claim_achievement(id: String) -> int:
	for a in ACHIEVEMENTS:
		if a["id"] == id and ach_ready(a):
			save_data["ach"][id] = true
			save_data["coins"] = coins() + int(a["reward"])
			write_save()
			return int(a["reward"])
	return 0


# ================================================================ магазин раскрасок

# Раскраски для наших танков. spots — пятна камуфляжа, stripe — полоса на башне.
const SKINS := [
	{"id": "base", "name": "Армейская", "price": 0, "body": Color(0.34, 0.39, 0.25), "stripe": Color(1.0, 0.85, 0.1)},
	{"id": "winter", "name": "Зимний камуфляж", "price": 800, "body": Color(0.86, 0.89, 0.92), "spots": Color(0.55, 0.60, 0.62), "stripe": Color(1.0, 0.85, 0.1)},
	{"id": "desert", "name": "Песчаная", "price": 1000, "body": Color(0.80, 0.68, 0.45), "spots": Color(0.62, 0.50, 0.30), "stripe": Color(1.0, 0.85, 0.1)},
	{"id": "night", "name": "Ночная", "price": 1200, "body": Color(0.16, 0.17, 0.20), "spots": Color(0.25, 0.27, 0.32), "stripe": Color(0.3, 0.9, 1.0)},
	{"id": "xmas", "name": "Новогодняя", "price": 1500, "body": Color(0.75, 0.10, 0.12), "spots": Color(0.97, 0.97, 1.0), "stripe": Color(0.3, 0.9, 0.35)},
	{"id": "tiger", "name": "Тигровая", "price": 2500, "body": Color(0.90, 0.55, 0.12), "spots": Color(0.15, 0.10, 0.06), "stripe": Color(1.0, 1.0, 1.0)},
	{"id": "gold", "name": "Золотая", "price": 5000, "body": Color(0.92, 0.75, 0.25), "spots": Color(1.0, 0.92, 0.55), "stripe": Color(0.85, 0.15, 0.1)},
	# Новогодние танки — с украшениями (deco), они видны в бою.
	{"id": "ny_tree", "name": "Ёлочный", "price": 3000, "body": Color(0.12, 0.45, 0.20), "stripe": Color(1.0, 0.85, 0.2), "deco": "tree",
		"desc": "Зелёный, с мигающей гирляндой и ёлочкой на башне"},
	{"id": "ny_snowman", "name": "Снеговик", "price": 3500, "body": Color(0.95, 0.96, 1.0), "stripe": Color(0.85, 0.12, 0.12), "deco": "snowman",
		"barrel": Color(1.0, 0.5, 0.1), "desc": "Белый, ствол-морковка, шарф и цилиндр"},
	{"id": "ny_santa", "name": "Дед Мороз", "price": 4000, "body": Color(0.78, 0.10, 0.12), "stripe": Color(1.0, 1.0, 1.0), "deco": "santa",
		"desc": "Красный с белой опушкой, поясом, шапкой и подарком"},
	# Секретный новогодний танк: пока не куплен — скрыт. Даёт бонус всем нашим танкам.
	{"id": "ny_secret", "name": "Звезда Нового года", "price": 20000, "body": Color(0.45, 0.75, 0.95), "stripe": Color(1.0, 0.85, 0.2), "deco": "secret",
		"barrel": Color(1.0, 0.82, 0.25), "secret": true, "bonus": 0.25,
		"desc": "Переливается северным сиянием, ледяные кристаллы, сияющая звезда. Бонус: +25% брони и урона всем твоим танкам"},
	# Легендарный новогодний танк.
	{"id": "ny_titan", "name": "Ледяной Титан", "price": 35000, "body": Color(0.80, 0.92, 1.0), "spots": Color(0.55, 0.80, 0.98), "stripe": Color(0.3, 0.85, 1.0), "deco": "titan",
		"barrel": Color(0.45, 0.75, 1.0), "legend": true, "bonus": 0.4,
		"desc": "ЛЕГЕНДАРНЫЙ. Ледяная броня с шипами, вокруг кружат снежинки, на башне снежинка-эмблема. Бонус: +40% брони и урона всем твоим танкам"},
]
var skins := SKINS


func skin_owned(id: String) -> bool:
	return save_data["skins"].has(id)


func current_skin() -> Dictionary:
	for sk in SKINS:
		if sk["id"] == save_data.get("skin", "base"):
			return sk
	return SKINS[0]


func buy_or_select_skin(id: String) -> String:
	for sk in SKINS:
		if sk["id"] != id:
			continue
		if not skin_owned(id):
			if coins() < int(sk["price"]):
				return "Не хватает монет"
			save_data["coins"] = coins() - int(sk["price"])
			save_data["skins"][id] = true
		save_data["skin"] = id
		write_save()
		return "Выбрана раскраска «%s»" % sk["name"]
	return ""


# ================================================================ колесо удачи

# Секторы колеса по кругу. Кручение бесплатно раз в день, дальше — за 300 монет.
const WHEEL := [
	{"text": "50", "coins": 50},
	{"text": "200", "coins": 200},
	{"text": "100", "coins": 100},
	{"text": "500", "coins": 500},
	{"text": "150", "coins": 150},
	{"text": "Прокачка", "coins": 0},
	{"text": "300", "coins": 300},
	{"text": "1000", "coins": 1000},
]
const WHEEL_WEIGHTS := [20, 14, 18, 6, 16, 8, 12, 3]
const WHEEL_PRICE := 300
var wheel := WHEEL


func wheel_free_today() -> bool:
	return save_data.get("spin_day", "") != Time.get_date_string_from_system()


func spin_wheel() -> int:
	# Возвращает номер выпавшего сектора (или -1, если не хватает монет). Приз выдаётся сразу.
	if not wheel_free_today():
		if coins() < WHEEL_PRICE:
			return -1
		save_data["coins"] = coins() - WHEEL_PRICE
	save_data["spin_day"] = Time.get_date_string_from_system()
	var total := 0
	for w in WHEEL_WEIGHTS:
		total += int(w)
	var roll := randi() % total
	var k := 0
	while roll >= int(WHEEL_WEIGHTS[k]):
		roll -= int(WHEEL_WEIGHTS[k])
		k += 1
	var prize: Dictionary = WHEEL[k]
	if int(prize["coins"]) > 0:
		save_data["coins"] = coins() + int(prize["coins"])
		save_data["wheel_msg"] = "+%d монет!" % int(prize["coins"])
	else:
		var open_ups: Array = []
		for u in UPGRADES:
			if level(u["id"]) < MAX_LEVEL:
				open_ups.append(u)
		if open_ups.is_empty():
			save_data["coins"] = coins() + 500
			save_data["wheel_msg"] = "+500 монет!"
		else:
			var up: Dictionary = open_ups[randi() % open_ups.size()]
			save_data["up"][up["id"]] = level(up["id"]) + 1
			save_data["wheel_msg"] = "«%s» +1 уровень!" % up["name"]
	add_stat("spins")
	write_save()
	return k


# ================================================================ новогодний календарь

# 31 окошко — по одному на каждый день декабря. Открыть можно сегодняшнее
# и все прошлые дни, которые пропустил. В январе (до 14-го) — все оставшиеся.
func calendar_today() -> Dictionary:
	return Time.get_date_dict_from_system()


func calendar_open(n: int) -> bool:
	return save_data["cal"].has(str(n))


func calendar_available(n: int) -> bool:
	var d := calendar_today()
	var month := int(d["month"])
	var day := int(d["day"])
	if month == 12:
		return n <= day
	return month == 1 and day <= 14


func calendar_prize_text(n: int) -> String:
	if n == 31:
		return "1000 монет"
	if n % 7 == 0:
		return "+1 уровень прокачки"
	return "%d монет" % (40 + n * 10)


func open_calendar(n: int) -> String:
	# Возвращает текст, что выпало, или пустую строку, если окошко открыть нельзя.
	if n < 1 or n > 31 or calendar_open(n) or not calendar_available(n):
		return ""
	save_data["cal"][str(n)] = true
	var text := ""
	if n % 7 == 0 and n != 31:
		var open_ups: Array = []
		for u in UPGRADES:
			if level(u["id"]) < MAX_LEVEL:
				open_ups.append(u)
		if open_ups.is_empty():
			save_data["coins"] = coins() + 300
			text = "+300 монет"
		else:
			var up: Dictionary = open_ups[randi() % open_ups.size()]
			save_data["up"][up["id"]] = level(up["id"]) + 1
			text = "«%s» +1 уровень!" % up["name"]
	else:
		var n_coins := 1000 if n == 31 else 40 + n * 10
		save_data["coins"] = coins() + n_coins
		text = "+%d монет" % n_coins
	write_save()
	return text


func minigame_best(id: String) -> int:
	return int(save_data["mg_best"].get(id, 0))


func close_minigame() -> void:
	minigame.visible = false
	go_menu()


func go_menu() -> void:
	write_save()  # сохранить статистику, даже если вышли посреди боя
	in_battle = false
	drive = false
	driven = {}
	hud.visible = false
	if view3d != null:
		view3d.visible = false
	menu.visible = true
	menu.open_current()
	menu.rebuild()


# ================================================================ подготовка

func _make_terrain() -> void:
	# Карта своя у каждой миссии: погода (снег, снежная буря, гололёд, град) и расположение
	# замёрзших озёр. Рисуется один раз в фоновом слое.
	var r := RandomNumberGenerator.new()
	r.seed = 7 + mission_idx * 31
	ground_spots.clear()
	swamp_groups.clear()
	swamp_blobs.clear()
	reeds.clear()
	trees.clear()
	ice_glints.clear()
	if theme["weather"] == "ice":
		for i in 260:
			ice_glints.append(Vector2(r.randf_range(0, WORLD.x), r.randf_range(0, WORLD.y)))
	var ground: Color = theme["ground"]
	for i in 320:
		ground_spots.append({
			"p": Vector2(r.randf_range(0, WORLD.x), r.randf_range(0, WORLD.y)),
			"r": r.randf_range(20.0, 70.0),
			"c": ground.darkened(r.randf_range(-0.08, 0.12)),
		})
	var forest: bool = theme["obstacle"] == "forest"
	for i in int(theme["blobs"]):
		var c := Vector2(r.randf_range(750.0, 2850.0), r.randf_range(250.0, 1750.0))
		var group: Array = []
		for j in 5:
			var bp := c + Vector2(r.randf_range(-90.0, 90.0), r.randf_range(-50.0, 50.0))
			var br := r.randf_range(40.0, 90.0)
			var blob := {"p": bp, "r": br}
			group.append(blob)
			swamp_blobs.append(blob)
			if forest:
				for k in 5:
					var a := r.randf_range(0, TAU)
					trees.append({"p": bp + Vector2.from_angle(a) * br * r.randf_range(0.0, 0.8), "r": r.randf_range(18.0, 30.0)})
			else:
				for k in 4:
					var a := r.randf_range(0, TAU)
					reeds.append(bp + Vector2.from_angle(a) * br * r.randf_range(0.6, 0.95))
		swamp_groups.append(group)
	_build_nav()
	_build_swamp_grid()
	if bg != null:
		bg.queue_redraw()
	hud.terrain_changed()
	if view3d != null:
		view3d.rebuild_terrain()


func _build_swamp_grid() -> void:
	# Сетка 20×20: в каких клетках болото. Проверка «в болоте ли боец» — одно чтение.
	sw_w = int(WORLD.x / SW_CELL)
	sw_h = int(WORLD.y / SW_CELL)
	swamp_grid = PackedByteArray()
	swamp_grid.resize(sw_w * sw_h)
	swamp_grid.fill(0)
	for b in swamp_blobs:
		var bp: Vector2 = b["p"]
		var br: float = b["r"]
		var x0 := maxi(0, int((bp.x - br) / SW_CELL))
		var x1 := mini(sw_w - 1, int((bp.x + br) / SW_CELL))
		var y0 := maxi(0, int((bp.y - br) / SW_CELL))
		var y1 := mini(sw_h - 1, int((bp.y + br) / SW_CELL))
		for x in range(x0, x1 + 1):
			for y in range(y0, y1 + 1):
				var c := (Vector2(x, y) + Vector2(0.5, 0.5)) * SW_CELL
				if c.distance_to(bp) < br:
					swamp_grid[y * sw_w + x] = 1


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
	battle_coins = 0
	result_text = ""
	enemy_wave_t = 8.0
	mode = ""
	selected = {}
	message_t = 0.0
	drive = false
	driven = {}
	joy = Vector2.ZERO
	joy_index = -1
	fire_pending = false
	aim_t = 0.0
	view_mode = "top"
	touches.clear()
	gifts.clear()
	_reset_event()
	_spawn_drones()
	rage_t = 0.0
	tanks_killed = 0
	decals_dirty = true
	_make_terrain()
	var enemy_grad := float(cfg.get("grad", 0.0))
	grad_cd = [0.0, enemy_grad if enemy_grad > 0.0 else INF]

	var hp_k := 1.0 + 0.2 * level("hp")
	var dmg_k := 1.0 + 0.15 * level("dmg")
	var tank_hp_k := 1.0 + 0.2 * level("tank")
	var tank_dmg_k := 1.0 + 0.15 * level("tank_dmg")

	# Наши: 40 бойцов (по 20 в окопе), танков — столько же, сколько у врага.
	var step := (TRENCH_BOTTOM - TRENCH_TOP) / SOLDIERS_PER_TRENCH
	for x in TRENCHES[0]:
		for i in SOLDIERS_PER_TRENCH:
			soldiers.append(_make_soldier(Vector2(x, TRENCH_TOP + step * (i + 0.5)), 0))
	# Наши солдаты — индексы 0..19 (0..9 — окоп x=300, 10..19 — окоп x=450).
	# Индексы: 0..19 — первый окоп (x=300), 20..39 — второй (x=450).
	_set_kind(soldiers[7], "sniper", "Артём")
	_set_kind(soldiers[28], "mg", "Максим")
	_set_kind(soldiers[32], "medic", "Андрей")
	_set_kind(soldiers[12], "sniper", "")
	_set_kind(soldiers[24], "mg", "")
	_set_kind(soldiers[17], "medic", "")
	for i in [3, 14, 21, 30, 37]:
		_set_kind(soldiers[i], "bazooka", "")
	for s in soldiers:
		s["hp"] = float(s["hp"]) * hp_k
		s["max_hp"] = float(s["max_hp"]) * hp_k
		s["dmg"] = float(s["dmg"]) * dmg_k
		s["rate"] = float(s["rate"]) / (1.0 + 0.08 * level("rate"))
		s["spd"] = float(s["spd"]) * (1.0 + 0.06 * level("speed"))

	# Враги: количество из миссии, делим на два окопа.
	var n_enemy := int(cfg.get("soldiers", 20))
	var first_half := int(ceil(n_enemy / 2.0))
	var enemy_list: Array = []
	for ti in 2:
		var cnt := first_half if ti == 0 else n_enemy - first_half
		if cnt <= 0:
			continue
		var x: float = TRENCHES[1][ti]
		var st := (TRENCH_BOTTOM - TRENCH_TOP) / cnt
		for i in cnt:
			var s := _make_soldier(Vector2(x, TRENCH_TOP + st * (i + 0.5)), 1)
			soldiers.append(s)
			enemy_list.append(s)
	var pool := enemy_list.duplicate()
	pool.shuffle()
	var kinds: Array = []
	for i in int(cfg.get("snipers", 0)):
		kinds.append("sniper")
	for i in int(cfg.get("mg", 0)):
		kinds.append("mg")
	for i in int(cfg.get("bazookas", 0)):
		kinds.append("bazooka")
	kinds.append("medic")
	for i in mini(kinds.size(), pool.size()):
		_set_kind(pool[i], kinds[i], "")
	var elite := enemy_elite_k(mission_idx)
	for s in enemy_list:
		s["hp"] = float(s["hp"]) * elite
		s["max_hp"] = float(s["max_hp"]) * elite
		s["dmg"] = float(s["dmg"]) * elite

	for team in 2:
		var n_tanks := clampi(int(cfg.get("tanks", 5)), 1, TANKS_PER_SIDE)
		for i in n_tanks:
			var tx := 650.0 if team == 0 else 2950.0
			var a := 0.0 if team == 0 else PI
			var hp := 300.0 * (tank_hp_k if team == 0 else enemy_tank_hp_k(mission_idx))
			tanks.append({
				"pos": Vector2(tx, TRENCH_TOP + (TRENCH_BOTTOM - TRENCH_TOP) * (i + 0.5) / n_tanks),
				"team": team,
				"tank": true,
				"hp": hp,
				"max_hp": hp,
				"dmg": 65.0 * (tank_dmg_k if team == 0 else enemy_tank_dmg_k(mission_idx)),
				"spd_k": (1.0 + 0.06 * level("tank_speed")) if team == 0 else 1.0,
				"reload_k": (1.0 - 0.06 * level("tank_reload")) if team == 0 else maxf(0.6, 1.0 - 0.012 * mission_idx),
				"cd": rng.randf_range(1.0, 3.0),
				"mg_cd": 0.0,
				"alive": true,
				"hero": "",
				"state": "tank",
				"has_goal": false,
				"goal": Vector2.ZERO,
				"path": PackedVector2Array(),
				"pi": 0,
				"manual": false,
				"hold_t": 0.0,
				"replan_t": 0.0,
				"trk": 0.0,
				"recoil": 0.0,
				"hurt": 0.0,
				"ang": a,
				"tur": a,
			})
	var n_our_tanks := 0
	for t in tanks:
		if int(t["team"]) == 0:
			n_our_tanks += 1
	var sasha: Dictionary = tanks[n_our_tanks / 2]
	sasha["hero"] = "Саша"
	# Бонус секретного танка: +25% брони и урона всем нашим танкам.
	var sk_bonus := 1.0 + float(current_skin().get("bonus", 0.0))
	for t in tanks:
		if int(t["team"]) == 0:
			t["hp"] = float(t["hp"]) * sk_bonus
			t["max_hp"] = float(t["max_hp"]) * sk_bonus
			t["dmg"] = float(t["dmg"]) * sk_bonus
	var sasha_k := tank_hp_k * sk_bonus * (1.0 + 0.25 * level("sasha"))
	sasha["hp"] = 450.0 * sasha_k
	sasha["max_hp"] = 450.0 * sasha_k
	var rk := float(theme.get("range_k", 1.0))
	for s in soldiers:
		s["range"] = float(s["range"]) * rk
	units = soldiers + tanks
	for i in units.size():
		units[i]["id"] = i

	var n_mines := int(round(int(cfg.get("mines", 45)) * maxf(0.2, 1.0 - 0.07 * level("mines"))))
	for i in n_mines:
		mines.append({
			"pos": Vector2(rng.randf_range(800.0, 2800.0), rng.randf_range(260.0, 1740.0)),
			"alive": true,
		})
	mine_grid.clear()
	for m in mines:
		var mp: Vector2 = m["pos"]
		var key := _gkey(int(mp.x / GRID), int(mp.y / GRID))
		if not mine_grid.has(key):
			mine_grid[key] = []
		mine_grid[key].append(m)

	cam.zoom = Vector2.ONE * 0.6
	cam.position = Vector2(1000, 1000)
	_say("Миссия %d: %s — %s. С Новым годом! За каждый 5-й танк врага — подарок" % [mission_idx + 1, cfg.get("name", ""), theme["name"]])
	if view3d != null:
		view3d.on_battle_start()


func grad_reload() -> float:
	return GRAD_RELOAD * (1.0 - 0.06 * level("grad"))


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
		# Чтобы бойцы шли вразнобой: своя скорость, своё покачивание,
		# своя задержка старта и своё место в цепи.
		"spd": rng.randf_range(0.8, 1.25),
		"phase": rng.randf_range(0.0, TAU),
		"delay": 0.0,
		"off": Vector2(rng.randf_range(-70.0, 70.0), rng.randf_range(-90.0, 90.0)),
		"stop": rng.randf_range(160.0, 280.0),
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
	if not in_battle:
		queue_redraw()
		return
	if smoke:
		_smoke_script()
	var t0 := Time.get_ticks_usec()
	var steps := 0 if (paused and not smoke) else game_speed
	for _step in steps:
		_battle_step(dt)
	perf_us += Time.get_ticks_usec() - t0
	perf_frames += 1
	_after_battle_step(dt)


func _battle_step(dt: float) -> void:
	if winner == -1:
		battle_time += dt
		aim_t -= dt
		_enemy_ai(dt)
		_update_soldiers(dt)
		_update_tanks(dt)
		_separate_tanks()
		_separate_tanks()
		_update_gifts(dt)
		_update_event(dt)
		_update_drones(dt)
		_update_grad(dt)
	_rebuild_grid()
	if winner == -1:
		_check_mines()
	_update_shots(dt)
	_update_fx(dt)
	if winner != -1:
		_update_fireworks(dt)
	if winner == -1:
		_check_winner()
	else:
		end_timer += dt
		if smoke and end_timer > 3.0:
			battles += 1
			start_mission(32)
	# Проверка новой погоды: каждая из миссий 33–38 идёт 25 секунд, потом следующая.
	if smoke and winner == -1 and battle_time > 20.0 and not smoke_steps.has("gap"):
		smoke_steps["gap"] = true
		print("SMOKE: миссия %d, самое близкое расстояние между танками %.1f (не меньше %.0f)" % [mission_idx + 1, min_tank_gap(), TANK_MIN_DIST])
	if smoke and mission_idx >= 32 and winner == -1 and battle_time > 25.0:
		print("SMOKE: погода «%s» ок, миссия %d" % [theme["name"], mission_idx + 1])
		battles += 1
		start_mission(32 + (mission_idx - 31) % 6 if mission_idx < 37 else missions.size() - 1)


func _after_battle_step(dt: float) -> void:
	if test_args.has("view") and battle_time > 1.0 and not smoke_steps.has("view"):
		# Для снимков: сразу включить вид от первого лица.
		smoke_steps["view"] = true
		if test_args["view"] == "fp_tank":
			toggle_drive()
			toggle_view()
			fp_yaw = 0.15
		else:
			toggle_drone_view()
			var md := manual_drone()
			if not md.is_empty():
				md["pos"] = Vector2(1500, 1000)
	if test_args.has("follow"):
		# Для снимков: камера над первым нашим танком (или дроном).
		var focus: Array = drones if test_args["follow"] == "drone" else tanks
		for f in focus:
			if (f.get("alive", true)) and int(f.get("team", 0)) == 0:
				cam.position = f["pos"]
				break
	if test_args.has("shot") and not shot_done and battle_time >= float(test_args.get("shot-time", "8")):
		shot_done = true
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(test_args["shot"])
		print("SHOT: ", test_args["shot"], " fps ", Engine.get_frames_per_second())
		get_tree().quit()
	if message_t > 0.0:
		message_t -= dt
	if drive and not driven.is_empty():
		var dp: Vector2 = driven["pos"]
		cam.position = cam.position.lerp(dp, minf(1.0, 4.0 * dt))
	_clamp_camera()
	decals_t -= dt
	if decals_dirty and decals_t <= 0.0:
		decals_dirty = false
		decals_t = 0.25
		decals.queue_redraw()
	queue_redraw()
	hud.queue_redraw()


func _smoke_script() -> void:
	# Автопроверка на GitHub: нажимаем все кнопки по очереди.
	var plan := [
		[1.0, "tank"], [2.0, "squad"], [3.0, "grad"], [4.0, "bazooka"],
		[5.0, "drive"], [6.0, "fire"], [7.0, "tapfire"], [9.0, "undrive"],
		[10.0, "attack"], [14.0, "return"], [16.0, "attack"], [30.0, "grad"],
		[11.0, "gift"], [15.0, "gifttap"], [17.0, "giftkinds"], [3.0, "santa"], [24.0, "santacheck"], [6.0, "pause"], [28.0, "drones"],
		[7.5, "fpon"], [8.0, "fpfire"], [8.7, "fpoff"], [18.0, "droneon"], [19.0, "dronefire"], [21.0, "dronenext"], [23.0, "droneoff"],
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
			"drive":
				toggle_drive()
				joy = Vector2(0.9, -0.3)
			"fire":
				sasha_fire()
			"tapfire":
				_tap_world(Vector2(2000, 900))
			"undrive":
				joy = Vector2.ZERO
				toggle_drive()
			"gift":
				_spawn_gift(Vector2(1500, 1000))
			"gifttap":
				if not gifts.is_empty():
					var gp: Vector2 = gifts[0]["pos"]
					print("SMOKE: подарок нажат: ", _try_tap_gift(gp), ", монеты в бою ", battle_coins)
			"santa":
				santa_t = 0.0
				_launch_firework(get_view_rect())
			"pause":
				toggle_pause()
				var bt := battle_time
				toggle_pause()
				toggle_speed()
				toggle_speed()
				sfx("gift")
				print("SMOKE: пауза и скорость ок, звуков готово ", audio.sounds.size(), ", нот в мелодии ", audio.song.size(), ", время боя ", snappedf(bt, 0.1))
			"drones":
				print("SMOKE: дроны в бою: ", drones.size(), ", статистика ", drone_stats)
			"fpon":
				toggle_view()
				print("SMOKE: вид из танка: ", view_mode)
			"fpfire":
				fp_yaw += 0.3
				sasha_fire()
			"fpoff":
				toggle_view()
			"droneon":
				toggle_drone_view()
				joy = Vector2(0.2, -0.8)
				print("SMOKE: вид с дрона: ", view_mode, " ", manual_drone().get("id", "-"))
			"dronefire":
				sasha_fire()
			"dronenext":
				toggle_drone_view()
				sasha_fire()
				print("SMOKE: следующий дрон: ", view_mode, " ", manual_drone().get("id", "-"))
			"droneoff":
				joy = Vector2.ZERO
				exit_pilot()
				print("SMOKE: дрон отпущен, вид ", view_mode, ", статистика ", drone_stats)
			"santacheck":
				print("SMOKE: Дед Мороз: полётов ", santa_flights, ", сброшено подарков ", santa_dropped, ", салютов в небе ", fireworks.size())
			"giftkinds":
				for gk in ["coins", "rage", "heal", "repair", "upgrade"]:
					open_gift_kind(gk)
				print("SMOKE: все подарки открыты, ярость ", rage_t, ", монеты ", battle_coins)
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
			s["delay"] = rng.randf_range(0.0, 1.5)
	_say("Пехота, в атаку!")


func order_return() -> void:
	if winner != -1:
		return
	mode = ""
	for s in soldiers:
		if s["alive"] and s["team"] == 0 and s["state"] != "trench":
			s["goal"] = s["home"]
			s["state"] = "return"
			s["delay"] = rng.randf_range(0.0, 0.8)
	_say("Все в окопы!")


func order_squad_to(p: Vector2) -> void:
	var squad: Array = []
	for s in soldiers:
		if s["alive"] and s["team"] == 0 and s["kind"] != "sniper":
			squad.append(s)
	var n := squad.size()
	for i in n:
		var g := p + Vector2(rng.randf_range(-70.0, 70.0), (i - (n - 1) / 2.0) * 38.0 + rng.randf_range(-15.0, 15.0))
		squad[i]["goal"] = g.clamp(Vector2(30, 30), WORLD - Vector2(30, 30))
		squad[i]["state"] = "move"
		squad[i]["delay"] = rng.randf_range(0.0, 1.2)
	_say("Пехота выдвигается")


func toggle_drive() -> void:
	if winner != -1:
		return
	if drive:
		drive = false
		driven = {}
		joy = Vector2.ZERO
		joy_index = -1
		view_mode = "top"
		_say("Командование войсками")
		return
	if view_mode == "fp_drone":
		var md := manual_drone()
		if not md.is_empty():
			md["manual"] = false
		view_mode = "top"
	for t in tanks:
		if t["alive"] and t["team"] == 0 and t["hero"] == "Саша":
			drive = true
			driven = t
			t["has_goal"] = false
			selected = {}
			mode = ""
			cam.zoom = Vector2.ONE * 0.75
			_say("Ты ведёшь танк Саши!")
			return
	_say("Танк Саши подбит")


func sasha_fire() -> void:
	if pilot():
		fire_pending = true


func get_hint() -> String:
	if view_mode == "fp_tank":
		return "Джойстик — ехать, палец по экрану — поворот башни, ОГОНЬ или нажатие — выстрел в прицел"
	if view_mode == "fp_drone":
		return "Джойстик — лететь, палец по экрану — поворот, кнопка — действие в точку прицела"
	if drive:
		return "Джойстик — ехать, ОГОНЬ — выстрел, нажми на врага — прицелиться и выстрелить"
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
	if view3d != null and view3d.visible:
		return view3d.view_rect()
	var half := get_viewport_rect().size * 0.5 / cam.zoom.x
	return Rect2(cam.position - half, half * 2.0)


func _tap_world(p: Vector2) -> void:
	if _try_tap_gift(p):
		return
	if view_mode != "top":
		# В виде от первого лица нажатие по экрану — выстрел/действие в центр прицела.
		fire_pending = true
		return
	if drive:
		aim_point = p
		aim_t = 2.5
		fire_pending = true
		return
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
		selected["manual"] = true
		selected["hold_t"] = 10.0
		_plan_path(selected, p.clamp(Vector2(40, 40), WORLD - Vector2(40, 40)))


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
	if not in_battle or paused:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.index == joy_index and not st.pressed:
			joy_index = -1
			joy = Vector2.ZERO
			return
		if st.pressed and pilot() and winner == -1:
			if joy_index == -1 and hud.joy_hit(st.position):
				joy_index = st.index
				_joy_update(st.position)
				return
			if hud.fire_hit(st.position):
				sasha_fire()
				return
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
		if sd.index == joy_index:
			_joy_update(sd.position)
			return
		if not touches.has(sd.index):
			return
		touches[sd.index] = sd.position
		if touches.size() == 1:
			if sd.position.distance_to(press_pos) > 14.0:
				drag_moved = true
			if drag_moved and view_mode != "top":
				# Вид от первого лица: палец по экрану поворачивает камеру (и башню танка).
				fp_yaw = wrapf(fp_yaw + sd.relative.x * 0.006, -PI, PI)
				fp_pitch = clampf(fp_pitch - sd.relative.y * 0.004, -0.5, 0.15)
			elif drag_moved and not drive:
				if view3d != null:
					# В 3D сдвигаем камеру ровно на столько, на сколько палец сдвинул точку земли.
					var w0: Vector2 = view3d.screen_to_world(sd.position - sd.relative)
					var w1: Vector2 = view3d.screen_to_world(sd.position)
					cam.position -= (w1 - w0).limit_length(400.0)
				else:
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


func _joy_update(pos: Vector2) -> void:
	var c: Vector2 = hud.joy_center()
	var v := (pos - c) / float(hud.joy_radius())
	joy = v.limit_length(1.0)


func _pinch_distance() -> float:
	var vals := touches.values()
	if vals.size() < 2:
		return 0.0
	var a: Vector2 = vals[0]
	var b: Vector2 = vals[1]
	return a.distance_to(b)


func _zoom_by(f: float) -> void:
	cam.zoom = Vector2.ONE * clampf(cam.zoom.x * f, 0.3, 3.0 if view3d != null else 1.6)


func _on_tap(screen_pos: Vector2) -> void:
	if winner != -1:
		return
	if hud.minimap_hit(screen_pos):
		cam.position = hud.minimap_to_world(screen_pos)
		return
	var world: Vector2 = view3d.screen_to_world(screen_pos) if view3d != null else get_canvas_transform().affine_inverse() * screen_pos
	_tap_world(world)


func _clamp_camera() -> void:
	if view3d != null:
		# В 3D камера смотрит на точку карты: держим эту точку в пределах поля.
		cam.position = cam.position.clamp(Vector2(150, 150), WORLD - Vector2(150, 150))
		return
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
	var n := int(cfg.get("wave", 3)) if battle_time < 120.0 else pool.size()
	for i in mini(n, pool.size()):
		pool[i]["state"] = "attack"
		pool[i]["delay"] = rng.randf_range(0.0, 1.5)


func _update_soldiers(dt: float) -> void:
	for s in soldiers:
		if not s["alive"]:
			continue
		var pos: Vector2 = s["pos"]
		var team: int = s["team"]
		var state: String = s["state"]
		var kind: String = s["kind"]
		var target: Dictionary = _cached(s, "tgt", float(s["range"]), false, dt)
		var move_to := pos
		var moving := false
		if state == "move" or state == "return":
			move_to = s["goal"]
			moving = true
		elif state == "attack":
			var far: Dictionary = _cached(s, "far", INF, false, dt)
			if not far.is_empty():
				var fp: Vector2 = far["pos"]
				if pos.distance_to(fp) > float(s["stop"]):
					var off: Vector2 = s["off"]
					move_to = fp + off
					moving = true
		if moving and float(s["delay"]) > 0.0:
			s["delay"] = float(s["delay"]) - dt
			moving = false
		if moving:
			var speed := SOLDIER_SPEED * float(s["spd"]) * float(theme["mud"]) * (float(theme["slow"]) if _in_swamp(pos) else 1.0)
			var d := move_to - pos
			var dist := d.length()
			if dist <= speed * dt + 1.0:
				pos = move_to
				if state == "move":
					s["state"] = "hold"
				elif state == "return":
					s["state"] = "trench"
			else:
				# Каждый боец немного виляет по-своему — цепь идёт вразнобой.
				var wob := sin(battle_time * 2.2 + float(s["phase"])) * 0.45 if dist > 60.0 else 0.0
				var dir := (d / dist).rotated(wob)
				pos += dir * speed * dt
				s["ang"] = dir.angle()
			pos = pos.clamp(Vector2(20, 20), WORLD - Vector2(20, 20))
			s["pos"] = pos
		if kind == "medic":
			_heal_around(pos, team, dt)
		if kind == "bazooka":
			s["bz_cd"] = float(s["bz_cd"]) - dt
			var armor: Dictionary = _cached(s, "arm", 600.0, true, dt)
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
		if is_same(t, driven):
			_update_driven(t, dt)
			continue
		var pos: Vector2 = t["pos"]
		var team: int = t["team"]
		# Приказ игрока главнее. Доехал — постоит немного и снова воюет сам.
		if t["manual"] and not t["has_goal"]:
			t["hold_t"] = float(t["hold_t"]) - dt
			if float(t["hold_t"]) <= 0.0:
				t["manual"] = false
		if not t["manual"]:
			_tank_ai(t, dt)
		if t["has_goal"]:
			_follow_path(t, dt)
			pos = t["pos"]
		t["cd"] = float(t["cd"]) - dt
		t["mg_cd"] = float(t["mg_cd"]) - dt
		t["recoil"] = maxf(0.0, float(t["recoil"]) - dt * 4.0)
		t["hurt"] = maxf(0.0, float(t["hurt"]) - dt)
		var target: Dictionary = _cached(t, "tgt", 600.0 * float(theme.get("range_k", 1.0)), false, dt)
		if target.is_empty():
			continue
		var tp: Vector2 = target["pos"]
		var want_t := (tp - pos).angle()
		t["tur"] = rotate_toward(float(t["tur"]), want_t, 2.5 * dt)
		var aimed := absf(angle_difference(float(t["tur"]), want_t)) < 0.15
		if aimed and float(t["cd"]) <= 0.0:
			t["cd"] = rng.randf_range(2.3, 3.2) * float(t["reload_k"])
			var muzzle := pos + Vector2.from_angle(float(t["tur"])) * 66.0
			_spawn_shot(muzzle, tp, team, float(t["dmg"]), 0.04, 800.0, "shell")
			_flash(muzzle, 14.0)
			t["recoil"] = 1.0
		if not target["tank"] and float(t["mg_cd"]) <= 0.0 and pos.distance_to(tp) < 450.0:
			t["mg_cd"] = 0.25
			_spawn_shot(pos, tp, team, 6.0, 0.12, 900.0, "bullet")


func _separate_tanks() -> void:
	# Танки не заезжают друг в друга: если два танка ближе TANK_MIN_DIST,
	# их расталкивает в разные стороны. Подбитый танк — препятствие, его не двигаем.
	var n := tanks.size()
	for i in n:
		var a: Dictionary = tanks[i]
		for j in range(i + 1, n):
			var b: Dictionary = tanks[j]
			var a_alive: bool = a["alive"]
			var b_alive: bool = b["alive"]
			if not a_alive and not b_alive:
				continue
			var pa: Vector2 = a["pos"]
			var pb: Vector2 = b["pos"]
			var d := pb - pa
			var dist := d.length()
			if dist >= TANK_MIN_DIST:
				continue
			var dir := d / dist if dist > 0.01 else Vector2.from_angle(float(i))
			var push := TANK_MIN_DIST - dist
			if a_alive and b_alive:
				a["pos"] = (pa - dir * push * 0.5).clamp(Vector2(40, 40), WORLD - Vector2(40, 40))
				b["pos"] = (pb + dir * push * 0.5).clamp(Vector2(40, 40), WORLD - Vector2(40, 40))
			elif a_alive:
				a["pos"] = (pa - dir * push).clamp(Vector2(40, 40), WORLD - Vector2(40, 40))
			else:
				b["pos"] = (pb + dir * push).clamp(Vector2(40, 40), WORLD - Vector2(40, 40))


func min_tank_gap() -> float:
	var best := INF
	for i in tanks.size():
		if not tanks[i]["alive"]:
			continue
		for j in range(i + 1, tanks.size()):
			if tanks[j]["alive"]:
				best = minf(best, (tanks[i]["pos"] as Vector2).distance_to(tanks[j]["pos"]))
	return best


func _tank_ai(t: Dictionary, dt: float) -> void:
	# Танк сам едет к ближайшему врагу и останавливается на дистанции стрельбы.
	var pos: Vector2 = t["pos"]
	var near: Dictionary = _cached(t, "far", INF, false, dt)
	if near.is_empty():
		t["has_goal"] = false
		return
	var np: Vector2 = near["pos"]
	if pos.distance_to(np) <= 380.0:
		t["has_goal"] = false
		return
	t["replan_t"] = float(t["replan_t"]) - dt
	var old_goal: Vector2 = t["goal"]
	if not t["has_goal"] or float(t["replan_t"]) <= 0.0 or old_goal.distance_to(np) > 150.0:
		t["replan_t"] = rng.randf_range(1.5, 2.5)
		_plan_path(t, np)


# ================================================================ объезд болот

func _build_nav() -> void:
	# Карта делится на клетки 50×50. Клетки в болоте (с запасом под ширину танка)
	# закрыты, и маршрут танка прокладывается только по сухой земле.
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, int(WORLD.x / NAV_CELL), int(WORLD.y / NAV_CELL))
	astar.cell_size = Vector2(NAV_CELL, NAV_CELL)
	astar.offset = Vector2(NAV_CELL, NAV_CELL) * 0.5
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	var size := astar.region.size
	for b in swamp_blobs:
		var bp: Vector2 = b["p"]
		var br: float = float(b["r"]) + 38.0
		for x in range(maxi(0, int((bp.x - br) / NAV_CELL)), mini(size.x - 1, int((bp.x + br) / NAV_CELL)) + 1):
			for y in range(maxi(0, int((bp.y - br) / NAV_CELL)), mini(size.y - 1, int((bp.y + br) / NAV_CELL)) + 1):
				var c := (Vector2(x, y) + Vector2(0.5, 0.5)) * NAV_CELL
				if c.distance_to(bp) < br:
					astar.set_point_solid(Vector2i(x, y), true)


func _nav_cell(p: Vector2) -> Vector2i:
	var size := astar.region.size
	return Vector2i(clampi(int(p.x / NAV_CELL), 0, size.x - 1), clampi(int(p.y / NAV_CELL), 0, size.y - 1))


func _free_cell(c: Vector2i) -> Vector2i:
	if not astar.is_point_solid(c):
		return c
	var size := astar.region.size
	for r in range(1, 12):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
					continue
				if astar.is_point_solid(n):
					continue
				var d := Vector2(dx, dy).length()
				if d < best_d:
					best_d = d
					best = n
		if best.x >= 0:
			return best
	return c


func _plan_path(t: Dictionary, goal: Vector2) -> void:
	var pos: Vector2 = t["pos"]
	var from := _free_cell(_nav_cell(pos))
	var to_cell := _nav_cell(goal)
	var goal_dry := not astar.is_point_solid(to_cell)
	var to := _free_cell(to_cell)
	var path := astar.get_point_path(from, to)
	if path.is_empty():
		path = PackedVector2Array([goal])
	elif goal_dry:
		path[path.size() - 1] = goal
	t["goal"] = goal
	t["path"] = path
	t["pi"] = 1 if path.size() > 1 else 0
	t["has_goal"] = true


func _follow_path(t: Dictionary, dt: float) -> void:
	var path: PackedVector2Array = t["path"]
	var pi: int = t["pi"]
	var pos: Vector2 = t["pos"]
	var speed := 55.0 * float(t["spd_k"]) * float(theme["mud"]) * (0.35 if _in_swamp(pos) else 1.0)
	# Пропускаем точки, которые уже рядом.
	while pi < path.size() - 1 and pos.distance_to(path[pi]) < 35.0:
		pi += 1
	t["pi"] = pi
	if pi >= path.size():
		t["has_goal"] = false
		return
	var wp := path[pi]
	var d := wp - pos
	if pi == path.size() - 1 and d.length() <= speed * dt + 1.0:
		t["pos"] = wp
		t["has_goal"] = false
		return
	var want := d.angle()
	t["ang"] = rotate_toward(float(t["ang"]), want, 1.8 * float(theme.get("turn_k", 1.0)) * dt)
	if absf(angle_difference(float(t["ang"]), want)) < 0.6:
		pos += Vector2.from_angle(float(t["ang"])) * speed * dt
		t["trk"] = float(t["trk"]) + speed * dt
	t["pos"] = pos.clamp(Vector2(40, 40), WORLD - Vector2(40, 40))


func _update_driven(t: Dictionary, dt: float) -> void:
	# Танк Саши под управлением игрока.
	var pos: Vector2 = t["pos"]
	var stick := joy.rotated(fp_yaw + PI / 2.0) if view_mode == "fp_tank" else joy
	if stick.length() > 0.15:
		var want := stick.angle()
		t["ang"] = rotate_toward(float(t["ang"]), want, 2.4 * float(theme.get("turn_k", 1.0)) * dt)
		if absf(angle_difference(float(t["ang"]), want)) < 0.9:
			var speed := 65.0 * float(t["spd_k"]) * minf(1.0, stick.length()) * (0.4 if _in_swamp(pos) else 1.0)
			pos += Vector2.from_angle(float(t["ang"])) * speed * dt
			t["trk"] = float(t["trk"]) + speed * dt
	pos = pos.clamp(Vector2(40, 40), WORLD - Vector2(40, 40))
	t["pos"] = pos
	t["cd"] = float(t["cd"]) - dt
	t["mg_cd"] = float(t["mg_cd"]) - dt
	t["recoil"] = maxf(0.0, float(t["recoil"]) - dt * 4.0)
	t["hurt"] = maxf(0.0, float(t["hurt"]) - dt)
	var has_aim := false
	var aim := Vector2.ZERO
	if view_mode == "fp_tank":
		# Башня смотрит туда же, куда камера; дальность — до точки в прицеле.
		var reach := clampf(pos.distance_to(fp_aim), 120.0, 750.0)
		aim = pos + Vector2.from_angle(fp_yaw) * reach
		has_aim = true
		var near: Dictionary = _cached(t, "tgt", 450.0, false, dt)
		if not near.is_empty() and not near["tank"] and float(t["mg_cd"]) <= 0.0:
			t["mg_cd"] = 0.2
			_spawn_shot(pos, near["pos"], 0, 7.0, 0.1, 900.0, "bullet")
	elif aim_t > 0.0:
		aim = aim_point
		has_aim = true
	else:
		var target: Dictionary = _cached(t, "tgt", 650.0 * float(theme.get("range_k", 1.0)), false, dt)
		if not target.is_empty():
			aim = target["pos"]
			has_aim = true
			# Пулемёт Саши сам бьёт по пехоте рядом.
			if not target["tank"] and float(t["mg_cd"]) <= 0.0 and pos.distance_to(aim) < 450.0:
				t["mg_cd"] = 0.2
				_spawn_shot(pos, aim, 0, 7.0, 0.1, 900.0, "bullet")
	var aimed := true
	if has_aim:
		var want_t := (aim - pos).angle()
		t["tur"] = rotate_toward(float(t["tur"]), want_t, 3.5 * dt)
		aimed = absf(angle_difference(float(t["tur"]), want_t)) < 0.1
	if fire_pending and aimed and float(t["cd"]) <= 0.0:
		fire_pending = false
		t["cd"] = 1.6 * float(t["reload_k"])
		var dir := Vector2.from_angle(float(t["tur"]))
		var muzzle := pos + dir * 66.0
		var dist := 600.0
		if has_aim:
			dist = clampf(muzzle.distance_to(aim), 60.0, 750.0)
		_spawn_shot(muzzle, muzzle + dir * dist, 0, float(t["dmg"]) * 1.2, 0.0, 900.0, "shell")
		_flash(muzzle, 16.0)
		t["recoil"] = 1.0


func _update_grad(dt: float) -> void:
	for team in 2:
		grad_cd[team] = maxf(0.0, float(grad_cd[team]) - dt)
	if float(cfg.get("grad", 0.0)) > 0.0 and float(grad_cd[1]) <= 0.0:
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
		var gdmg := 70.0 * (1.0 + 0.15 * level("grad_power")) if team == 0 else 70.0
		_spawn_shot(from, target, team, gdmg, 0.0, 1100.0, "grad")
		_flash(from, 18.0)
	grad_queue = keep


func _fire_grad(team: int, target: Vector2) -> bool:
	if float(grad_cd[team]) > 0.0:
		return false
	grad_cd[team] = grad_reload() if team == 0 else float(cfg.get("grad", 30.0)) * rng.randf_range(0.9, 1.1)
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
	var bdmg := 140.0 * (1.0 + 0.2 * level("bazooka")) if int(s["team"]) == 0 else 140.0
	_spawn_shot(pos, to, int(s["team"]), bdmg, 0.03, 600.0, "rocket")
	_flash(pos + d.normalized() * 22.0, 9.0)


func _heal_around(pos: Vector2, team: int, dt: float) -> void:
	for s in soldiers:
		if s["alive"] and s["team"] == team and pos.distance_to(s["pos"]) < 120.0:
			var heal := 6.0 * (1.0 + 0.3 * level("heal")) if team == 0 else 6.0 + 0.3 * mission_idx
			s["hp"] = minf(float(s["max_hp"]), float(s["hp"]) + heal * dt)


func _check_mines() -> void:
	# Каждый боец проверяет только мины в своей и соседних клетках.
	for u in units:
		if not u["alive"] or u["state"] == "trench":
			continue
		var p: Vector2 = u["pos"]
		var cx := int(p.x / GRID)
		var cy := int(p.y / GRID)
		var rad := 30.0 if u["tank"] else 16.0
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var arr = mine_grid.get(_gkey(cx + dx, cy + dy))
				if arr == null:
					continue
				for m in arr:
					if m["alive"] and p.distance_to(m["pos"]) < rad:
						m["alive"] = false
						_explode(m["pos"], -1, 160.0, 75.0, "mine")
						if u["team"] == 0:
							_say("Подрыв на мине!")


# ================================================================ выстрелы и урон

func _spawn_shot(from: Vector2, to: Vector2, team: int, dmg: float, spread: float, speed: float, kind: String) -> void:
	var d := to - from
	if d.length() < 1.0:
		return
	var v := d.normalized().rotated(rng.randf_range(-spread, spread)) * speed
	match kind:
		"bullet":
			_sfx_at("shot", from, -16.0)
		"shell":
			_sfx_at("cannon", from, -5.0)
		_:
			_sfx_at("rocket", from, -9.0)
	shots.append({
		"pos": from,
		"vel": v,
		"team": team,
		"dmg": dmg,
		"kind": kind,
		"left": d.length() + (300.0 if kind == "bullet" else 0.0),
		"len": d.length(),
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
	_sfx_at("boom", pos, -4.0 if kind == "mine" else -7.0)
	booms.append({"pos": pos, "t": 0.0, "r": radius})
	craters.append({"pos": pos, "r": radius * 0.45})
	crater_count += 1
	if craters.size() > 160:
		craters.pop_front()
	decals_dirty = true
	var cx := int(pos.x / GRID)
	var cy := int(pos.y / GRID)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var arr = grid.get(_gkey(cx + dx, cy + dy))
			if arr == null:
				continue
			for u in arr:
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
	if rage_t > 0.0 and int(u["team"]) == 1 and kind != "mine":
		k *= 1.5
	u["hp"] = float(u["hp"]) - dmg * k
	if u["tank"]:
		u["hurt"] = 0.12
	if float(u["hp"]) > 0.0:
		return
	decals_dirty = true
	u["hp"] = 0.0
	u["alive"] = false
	if int(u["team"]) == 1:
		battle_coins += 10 if u["tank"] else 2
		add_stat("tanks" if u["tank"] else "soldiers")
	if is_same(u, driven):
		drive = false
		driven = {}
		joy = Vector2.ZERO
		joy_index = -1
		if view_mode == "fp_tank":
			view_mode = "top"
	if u["tank"]:
		booms.append({"pos": u["pos"], "t": 0.0, "r": 90.0})
		if int(u["team"]) == 1:
			tanks_killed += 1
			if tanks_killed % GIFT_EVERY == 0:
				_spawn_gift(u["pos"])
		if u["team"] == 0:
			_say("Наш танк подбит!" if u["hero"] == "" else "Танк Саши подбит!")
	if is_same(u, selected):
		selected = {}


# ================================================================ новогодние подарки

const GIFT_FALL := 2.5  # сколько секунд подарок летит на парашюте
const GIFT_LIFE := 45.0  # сколько секунд лежит на земле
const GIFT_KINDS := ["coins", "coins", "coins", "rage", "heal", "repair", "upgrade"]


# ================================================================ дроны

# Дроны покупаются в магазине и сами воюют в каждом бою. Сбить их нельзя.
const DRONES := [
	{"id": "scout", "name": "Дрон-сапёр", "price": 2000, "color": Color(0.30, 0.75, 0.40),
		"desc": "Летит впереди и взрывает вражеские мины раньше, чем на них наступят твои бойцы"},
	{"id": "medic", "name": "Дрон-медик", "price": 3000, "color": Color(0.95, 0.95, 1.0),
		"desc": "Висит над ранеными и лечит всех вокруг: бойцов и танки"},
	{"id": "bomber", "name": "Дрон-бомбардировщик", "price": 4500, "color": Color(0.40, 0.45, 0.50),
		"desc": "Каждые 7 секунд сбрасывает бомбу на самую большую группу врагов"},
	{"id": "kamikaze", "name": "Дрон-камикадзе", "price": 6000, "color": Color(0.85, 0.25, 0.15),
		"desc": "Каждые 14 секунд врезается в самый крепкий вражеский танк — 350 урона"},
	{"id": "santa", "name": "Новогодний дрон", "price": 8000, "color": Color(0.85, 0.10, 0.15),
		"desc": "Каждые 25 секунд приносит подарок прямо к твоим бойцам"},
	{"id": "laser", "name": "Ледяной дрон-лазер", "price": 12000, "color": Color(0.40, 0.85, 1.0),
		"desc": "Без остановки бьёт ледяным лучом по ближайшему врагу"},
]
var drone_list := DRONES
var drones: Array = []  # дроны в текущем бою
var bombs: Array = []  # падающие бомбы дронов
var drone_stats: Dictionary = {}


func drone_owned(id: String) -> bool:
	return save_data["drones"].has(id)


func drone_enabled(id: String) -> bool:
	return bool(save_data["drones"].get(id, false))


func buy_or_toggle_drone(id: String) -> String:
	for d in DRONES:
		if d["id"] != id:
			continue
		if not drone_owned(id):
			if coins() < int(d["price"]):
				return "Не хватает монет"
			save_data["coins"] = coins() - int(d["price"])
			save_data["drones"][id] = true
			write_save()
			return "Куплен «%s» — он уже в бою!" % d["name"]
		save_data["drones"][id] = not drone_enabled(id)
		write_save()
		return "«%s» %s" % [d["name"], "летит в бой" if drone_enabled(id) else "остаётся на базе"]
	return ""


func _drone_info(id: String) -> Dictionary:
	for d in DRONES:
		if d["id"] == id:
			return d
	return {}


func _spawn_drones() -> void:
	drones.clear()
	bombs.clear()
	drone_stats = {"mines": 0, "bombs": 0, "hits": 0, "healed": 0, "gifts": 0}
	var i := 0
	for d in DRONES:
		if not drone_enabled(d["id"]):
			continue
		var home := Vector2(200.0, 500.0 + i * 180.0)
		drones.append({"id": d["id"], "team": 0, "pos": home, "home": home, "cd": 2.0 + i, "state": "fly",
			"tgt": Vector2(-1, -1), "laser": -1, "t": 0.0, "scan": 0.0})
		i += 1


func _our_front() -> Vector2:
	# Самая передняя точка наших войск (откуда дроны начинают работу).
	var best := Vector2(400.0, 1000.0)
	for u in units:
		if u["alive"] and int(u["team"]) == 0:
			var p: Vector2 = u["pos"]
			if p.x > best.x:
				best = p
	return best


func _drone_move(d: Dictionary, target: Vector2, speed: float, dt: float) -> bool:
	# Летит к точке; возвращает true, когда долетел.
	var p: Vector2 = d["pos"]
	var delta := target - p
	if delta.length() <= speed * dt + 2.0:
		d["pos"] = target
		return true
	d["pos"] = p + delta.normalized() * speed * dt
	return false


func _update_drones(dt: float) -> void:
	if drones.is_empty() and bombs.is_empty():
		return
	var front := _our_front()
	for d in drones:
		d["t"] = float(d["t"]) + dt
		d["cd"] = float(d["cd"]) - dt
		d["scan"] = float(d["scan"]) - dt
		if d.get("manual", false):
			_manual_drone(d, dt)
			continue
		var hover := front + Vector2(140.0, sin(float(d["t"]) * 0.7 + float(d["home"].y)) * 160.0)
		match String(d["id"]):
			"scout":
				var tgt: Vector2 = d["tgt"]
				if tgt.x < 0.0 and float(d["cd"]) <= 0.0 and float(d["scan"]) <= 0.0:
					d["scan"] = 1.0
					# Ближайшая к нашим войскам ещё не взорванная мина.
					var best_d := INF
					for m in mines:
						if not m["alive"]:
							continue
						var mp: Vector2 = m["pos"]
						var dist := mp.distance_to(front)
						if dist < best_d and dist < 900.0:
							best_d = dist
							tgt = mp
					d["tgt"] = tgt
				if tgt.x >= 0.0:
					if _drone_move(d, tgt, 200.0, dt):
						for m in mines:
							if m["alive"] and (m["pos"] as Vector2).distance_to(tgt) < 5.0:
								m["alive"] = false
								_explode(tgt, 0, 80.0, 70.0, "mine")
								drone_stats["mines"] += 1
								_say("Дрон-сапёр взорвал мину!")
						d["tgt"] = Vector2(-1, -1)
						d["cd"] = 2.5
				else:
					_drone_move(d, hover, 160.0, dt)
			"medic":
				if float(d["scan"]) <= 0.0:
					d["scan"] = 1.0
					var worst := 1.0
					var tgt2 := hover
					for u in units:
						if u["alive"] and int(u["team"]) == 0:
							var k := float(u["hp"]) / float(u["max_hp"])
							if k < worst:
								worst = k
								tgt2 = u["pos"]
					d["tgt"] = tgt2
				_drone_move(d, d["tgt"], 170.0, dt)
				var dp: Vector2 = d["pos"]
				for u in units:
					if u["alive"] and int(u["team"]) == 0 and dp.distance_to(u["pos"]) < 130.0:
						var before := float(u["hp"])
						u["hp"] = minf(float(u["max_hp"]), before + (5.0 if u["tank"] else 10.0) * dt)
						drone_stats["healed"] += float(u["hp"]) - before
			"bomber":
				var tgt3: Vector2 = d["tgt"]
				if tgt3.x < 0.0 and float(d["cd"]) <= 0.0:
					# Самая плотная группа врагов.
					var best_n := 0
					for u in units:
						if not u["alive"] or int(u["team"]) != 1:
							continue
						var up: Vector2 = u["pos"]
						var n := 0
						for v in units:
							if v["alive"] and int(v["team"]) == 1 and up.distance_to(v["pos"]) < 90.0:
								n += 1
						if n > best_n:
							best_n = n
							tgt3 = up
					d["tgt"] = tgt3
				if tgt3.x >= 0.0:
					if _drone_move(d, tgt3, 230.0, dt):
						bombs.append({"pos": tgt3, "t": 0.0})
						drone_stats["bombs"] += 1
						d["tgt"] = Vector2(-1, -1)
						d["cd"] = 7.0
				else:
					_drone_move(d, hover, 160.0, dt)
			"kamikaze":
				if d["state"] == "reload":
					if float(d["cd"]) <= 0.0:
						d["state"] = "fly"
						d["pos"] = d["home"]
					continue
				var victim: Dictionary = {}
				var best_hp := 0.0
				for t in tanks:
					if t["alive"] and int(t["team"]) == 1 and float(t["hp"]) > best_hp:
						best_hp = float(t["hp"])
						victim = t
				if victim.is_empty():
					victim = _nearest_enemy(d["pos"], 0, INF, false)
				if victim.is_empty() or float(d["cd"]) > 0.0:
					_drone_move(d, hover, 160.0, dt)
					continue
				if _drone_move(d, victim["pos"], 340.0, dt):
					_explode(d["pos"], 0, 350.0, 55.0, "rocket")
					drone_stats["hits"] += 1
					d["state"] = "reload"
					d["cd"] = 14.0
			"santa":
				_drone_move(d, hover + Vector2(-120.0, 0), 160.0, dt)
				if float(d["cd"]) <= 0.0:
					d["cd"] = 25.0
					_spawn_gift(front + Vector2(-60.0 + randf_range(-40.0, 40.0), randf_range(-60.0, 60.0)))
					drone_stats["gifts"] += 1
			"laser":
				d["laser"] = -1
				var target: Dictionary = _cached(d, "lt", 420.0, false, dt)
				if target.is_empty():
					var far := _nearest_enemy(d["pos"], 0, INF, false)
					if not far.is_empty():
						_drone_move(d, far["pos"], 170.0, dt)
				else:
					var tp: Vector2 = target["pos"]
					if (d["pos"] as Vector2).distance_to(tp) > 260.0:
						_drone_move(d, tp, 170.0, dt)
					_damage(target, 28.0 * dt, "laser")
					d["laser"] = int(target["id"])
	var keep: Array = []
	for b in bombs:
		b["t"] = float(b["t"]) + dt
		if float(b["t"]) >= 0.6:
			_explode(b["pos"], 0, 130.0, 75.0, "grad")
		else:
			keep.append(b)
	bombs = keep


# ================================================================ новогодний эвент: Дед Мороз и салют

# Дед Мороз пролетает над полем на санях с оленями и сбрасывает подарки
# (иногда — золотые). Первый раз через 25 секунд боя, потом раз в 50–70 секунд.
const SANTA_SPEED := 300.0
const SANTA_DROPS := 4


func _reset_event() -> void:
	santa = {}
	santa_t = 25.0
	santa_trail.clear()
	fireworks.clear()
	firework_t = rng.randf_range(4.0, 8.0)
	santa_flights = 0


func _start_santa() -> void:
	var from_left := rng.randf() < 0.5
	var y := rng.randf_range(350.0, WORLD.y - 350.0)
	santa = {
		"pos": Vector2(-200.0 if from_left else WORLD.x + 200.0, y),
		"dir": 1.0 if from_left else -1.0,
		"base_y": y,
		"t": 0.0,
		"drops": SANTA_DROPS,
		"next": rng.randf_range(1.0, 2.0),
	}
	santa_flights += 1
	sfx("bells", -4.0)
	_say("Дед Мороз летит! Лови подарки!")


func _update_event(dt: float) -> void:
	# Дед Мороз.
	if santa.is_empty():
		santa_t -= dt
		if santa_t <= 0.0:
			_start_santa()
	else:
		santa["t"] = float(santa["t"]) + dt
		var p: Vector2 = santa["pos"]
		p.x += SANTA_SPEED * float(santa["dir"]) * dt
		p.y = float(santa["base_y"]) + sin(float(santa["t"]) * 1.3) * 90.0
		santa["pos"] = p
		if rng.randf() < 0.6:
			santa_trail.append({"p": p - Vector2(70.0 * float(santa["dir"]), 0) + Vector2(rng.randf_range(-10, 10), rng.randf_range(-10, 10)), "t": 0.0})
		santa["next"] = float(santa["next"]) - dt
		if int(santa["drops"]) > 0 and float(santa["next"]) <= 0.0 and p.x > 650.0 and p.x < WORLD.x - 650.0:
			santa["next"] = rng.randf_range(1.4, 2.2)
			santa["drops"] = int(santa["drops"]) - 1
			_spawn_gift(p, rng.randf() < 0.25)
			santa_dropped += 1
		if p.x < -300.0 or p.x > WORLD.x + 300.0:
			santa = {}
			santa_t = rng.randf_range(50.0, 70.0)
	var keep: Array = []
	for tr in santa_trail:
		tr["t"] = float(tr["t"]) + dt
		if float(tr["t"]) < 1.2:
			keep.append(tr)
	santa_trail = keep
	# Праздничный салют где-то в поле зрения.
	firework_t -= dt
	if firework_t <= 0.0:
		firework_t = rng.randf_range(5.0, 10.0)
		_launch_firework(get_view_rect())
	_update_fireworks(dt)


func _launch_firework(area: Rect2) -> void:
	var cols := [Color(1.0, 0.3, 0.3), Color(1.0, 0.85, 0.2), Color(0.4, 0.8, 1.0), Color(0.5, 1.0, 0.5), Color(1.0, 0.5, 1.0), Color(1.0, 1.0, 1.0)]
	var target := area.position + Vector2(rng.randf_range(0.15, 0.85) * area.size.x, rng.randf_range(0.15, 0.5) * area.size.y)
	fireworks.append({
		"from": target + Vector2(rng.randf_range(-60, 60), area.size.y * 0.6),
		"to": target,
		"t": 0.0,
		"col": cols[rng.randi() % cols.size()],
		"col2": cols[rng.randi() % cols.size()],
		"n": rng.randi_range(14, 22),
		"rot": rng.randf_range(0.0, TAU),
	})


func _update_fireworks(dt: float) -> void:
	var keep: Array = []
	for f in fireworks:
		var before := float(f["t"])
		f["t"] = before + dt
		if before < 0.8 and float(f["t"]) >= 0.8:
			sfx("pop", -12.0)
		if float(f["t"]) < 2.4:
			keep.append(f)
	fireworks = keep


func victory_salute() -> void:
	var v := get_view_rect()
	for i in 6:
		_launch_firework(v)
		fireworks[fireworks.size() - 1]["t"] = -i * 0.35  # залпы по очереди


func _draw_event() -> void:
	# Искры за санями.
	for tr in santa_trail:
		var k := float(tr["t"]) / 1.2
		draw_circle(tr["p"], 6.0 * (1.0 - k) + 1.0, Color(1.0, 0.9, 0.5, 0.8 * (1.0 - k)))
	if not santa.is_empty():
		_draw_santa(santa["pos"], float(santa["dir"]), float(santa["t"]))
	# Салют.
	for f in fireworks:
		var t := float(f["t"])
		if t < 0.0:
			continue
		var from: Vector2 = f["from"]
		var to: Vector2 = f["to"]
		if t < 0.8:
			var p := from.lerp(to, t / 0.8)
			draw_circle(p, 5.0, Color(1.0, 0.9, 0.6))
			draw_line(p, p + (from - to).normalized() * 30.0, Color(1.0, 0.7, 0.3, 0.6), 3.0)
			continue
		var age := t - 0.8
		var k := clampf(age / 1.6, 0.0, 1.0)
		var n := int(f["n"])
		var col: Color = f["col"]
		var col2: Color = f["col2"]
		if age < 0.15:
			draw_circle(to, 60.0 * (1.0 - age / 0.15) + 10.0, Color(1, 1, 1, 0.5))
		for i in n:
			var d := Vector2.from_angle(float(f["rot"]) + i * TAU / n)
			var p := to + d * 170.0 * sqrt(k) + Vector2(0, 60.0 * k * k)
			var c := (col if i % 2 == 0 else col2)
			draw_circle(p, 6.0 * (1.0 - k) + 1.5, Color(c.r, c.g, c.b, 1.0 - k))
			draw_line(p, p - d * 18.0 * (1.0 - k), Color(c.r, c.g, c.b, 0.5 * (1.0 - k)), 2.0)


func _draw_santa(p: Vector2, dir: float, t: float) -> void:
	# Вид сверху: олени впереди, сани с Дедом Морозом и мешком сзади. Тень на земле.
	draw_set_transform(p + Vector2(40, 90), 0.0, Vector2(dir, 1.0))
	draw_rect(Rect2(-60, -14, 120, 28), Color(0, 0, 0, 0.18))
	draw_circle(Vector2(110, 0), 16.0, Color(0, 0, 0, 0.15))
	draw_set_transform(p, 0.0, Vector2(dir, 1.0))
	var bob := sin(t * 10.0) * 3.0
	# Упряжка: две пары оленей.
	for pair in 2:
		var px := 95.0 + pair * 55.0
		for side in [-1.0, 1.0]:
			var sd: float = side
			var rp := Vector2(px, sd * 18.0 + (bob if pair == 0 else -bob))
			draw_line(Vector2(48, sd * 8.0), rp, Color(0.55, 0.35, 0.15), 2.0)
			draw_rect(Rect2(rp + Vector2(-18, -7), Vector2(32, 14)), Color(0.55, 0.36, 0.18))
			draw_circle(rp + Vector2(18, 0), 7.0, Color(0.6, 0.4, 0.2))
			draw_line(rp + Vector2(16, -4), rp + Vector2(10, -16), Color(0.45, 0.3, 0.15), 2.5)
			draw_line(rp + Vector2(16, 4), rp + Vector2(10, 16), Color(0.45, 0.3, 0.15), 2.5)
			if pair == 1:
				# Рудольф — красный нос.
				draw_circle(rp + Vector2(26, 0), 3.5, Color(1.0, 0.15, 0.1))
	# Сани.
	draw_rect(Rect2(-55, -26, 105, 52), Color(0.72, 0.08, 0.1))
	draw_rect(Rect2(-55, -26, 105, 6), Color(1.0, 0.82, 0.25))
	draw_rect(Rect2(-55, 20, 105, 6), Color(1.0, 0.82, 0.25))
	draw_arc(Vector2(50, -23), 8.0, -PI / 2.0, PI / 2.0, 8, Color(1.0, 0.82, 0.25), 4.0)
	draw_arc(Vector2(50, 23), 8.0, -PI / 2.0, PI / 2.0, 8, Color(1.0, 0.82, 0.25), 4.0)
	# Мешок с подарками.
	draw_circle(Vector2(-32, 0), 20.0, Color(0.55, 0.35, 0.2))
	draw_rect(Rect2(-44, -14, 12, 12), Color(0.15, 0.5, 0.85))
	draw_rect(Rect2(-30, 2, 12, 12), Color(0.2, 0.65, 0.3))
	# Дед Мороз.
	draw_circle(Vector2(10, 0), 18.0, Color(0.85, 0.1, 0.12))
	draw_circle(Vector2(18, 0), 11.0, Color.WHITE)
	draw_circle(Vector2(8, 0), 9.0, Color(0.95, 0.8, 0.7))
	draw_circle(Vector2(2, 0), 9.0, Color(0.85, 0.1, 0.12))
	draw_circle(Vector2(-8, 0), 4.5, Color.WHITE)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_label(p + Vector2(0, -44), "Дед Мороз")


func _spawn_gift(pos: Vector2, gold: bool = false) -> void:
	gifts.append({
		"pos": pos + Vector2(rng.randf_range(-30.0, 30.0), rng.randf_range(-30.0, 30.0)),
		"t": 0.0,
		"alive": true,
		"col": rng.randi() % 3,
		"gold": gold,
	})
	if not gold:
		_say("С неба летит подарок!")


func _gift_landed(g: Dictionary) -> bool:
	return float(g["t"]) >= GIFT_FALL


func _update_gifts(dt: float) -> void:
	rage_t = maxf(0.0, rage_t - dt)
	var keep: Array = []
	for g in gifts:
		if not g["alive"]:
			continue
		g["t"] = float(g["t"]) + dt
		if float(g["t"]) > GIFT_FALL + GIFT_LIFE:
			continue
		if _gift_landed(g):
			# Подарок забирает любой наш боец или танк, который подойдёт к нему.
			var gp: Vector2 = g["pos"]
			for u in units:
				if u["alive"] and int(u["team"]) == 0:
					var r := 55.0 if u["tank"] else 35.0
					if gp.distance_to(u["pos"]) < r:
						_open_gift(g)
						break
		if g["alive"]:
			keep.append(g)
	gifts = keep


func _try_tap_gift(p: Vector2) -> bool:
	var tol := 70.0 / cam.zoom.x
	for g in gifts:
		if g["alive"] and _gift_landed(g) and p.distance_to(g["pos"]) < tol:
			_open_gift(g)
			return true
	return false


func _open_gift(g: Dictionary) -> void:
	add_stat("gifts")
	g["alive"] = false
	booms.append({"pos": g["pos"], "t": 0.3, "r": 40.0})
	sfx("coin" if g.get("gold", false) else "gift", -3.0)
	if g.get("gold", false):
		# Золотой подарок от Деда Мороза — много монет.
		var n := rng.randi_range(300, 500)
		battle_coins += n
		_say("Золотой подарок Деда Мороза: +%d монет!" % n)
		return
	var kind: String = GIFT_KINDS[rng.randi() % GIFT_KINDS.size()]
	open_gift_kind(kind)


func open_gift_kind(kind: String) -> void:
	match kind:
		"coins":
			var n := rng.randi_range(30, 100) + mission_idx * 2
			battle_coins += n
			_say("Подарок: +%d монет!" % n)
		"rage":
			rage_t = 15.0
			_say("Подарок: новогодняя ярость! Урон ×1.5 на 15 секунд")
		"heal":
			for s in soldiers:
				if s["alive"] and int(s["team"]) == 0:
					s["hp"] = minf(float(s["max_hp"]), float(s["hp"]) + float(s["max_hp"]) * 0.5)
			_say("Подарок: аптечки! Бойцы вылечены")
		"repair":
			for t in tanks:
				if t["alive"] and int(t["team"]) == 0:
					t["hp"] = minf(float(t["max_hp"]), float(t["hp"]) + float(t["max_hp"]) * 0.4)
			_say("Подарок: ремкомплект! Танки починены")
		"upgrade":
			var open_ups: Array = []
			for u in UPGRADES:
				if level(u["id"]) < MAX_LEVEL:
					open_ups.append(u)
			if open_ups.is_empty():
				battle_coins += 300
				_say("Подарок: +300 монет!")
				return
			var up: Dictionary = open_ups[rng.randi() % open_ups.size()]
			save_data["up"][up["id"]] = level(up["id"]) + 1
			write_save()
			_say("Новогоднее чудо: «%s» +1 уровень!" % up["name"])


func _draw_gift(g: Dictionary) -> void:
	var p: Vector2 = g["pos"]
	var t := float(g["t"])
	var box_col: Color = [Color(0.85, 0.12, 0.12), Color(0.15, 0.45, 0.85), Color(0.15, 0.6, 0.25)][int(g["col"])]
	if g.get("gold", false):
		box_col = Color(0.95, 0.75, 0.15)
	var ribbon := Color(1.0, 0.85, 0.2)
	var k := clampf(t / GIFT_FALL, 0.0, 1.0)
	# Тень на земле растёт по мере приближения подарка.
	draw_circle(p + Vector2(4, 6), 6.0 + 10.0 * k, Color(0, 0, 0, 0.15 + 0.2 * k))
	var height := (1.0 - k) * 380.0
	var sway := sin(t * 3.0) * 12.0 * (1.0 - k)
	var bp := p + Vector2(sway, -height)
	if k < 1.0:
		# Парашют.
		var top := bp + Vector2(0, -60)
		draw_arc(top, 34.0, PI, TAU, 24, Color.WHITE, 6.0)
		draw_arc(top, 34.0, PI, TAU, 24, Color(0.9, 0.2, 0.2), 2.0)
		draw_line(top + Vector2(-34, 0), bp + Vector2(-8, -10), Color(0.9, 0.9, 0.9), 1.5)
		draw_line(top + Vector2(34, 0), bp + Vector2(8, -10), Color(0.9, 0.9, 0.9), 1.5)
		draw_line(top, bp + Vector2(0, -12), Color(0.9, 0.9, 0.9), 1.5)
	else:
		# Лежит на земле — мигающее сияние, чтобы было видно.
		var pulse := 0.5 + 0.5 * sin(t * 5.0)
		draw_circle(bp, 26.0 + 6.0 * pulse, Color(1.0, 0.9, 0.3, 0.18 + 0.15 * pulse))
	draw_rect(Rect2(bp - Vector2(13, 13), Vector2(26, 26)), box_col)
	draw_rect(Rect2(bp - Vector2(3, 13), Vector2(6, 26)), ribbon)
	draw_rect(Rect2(bp - Vector2(13, 3), Vector2(26, 6)), ribbon)
	draw_circle(bp + Vector2(-6, -15), 5.0, ribbon)
	draw_circle(bp + Vector2(6, -15), 5.0, ribbon)


# ================================================================ новогоднее оформление

func _draw_xmas_tree(c: CanvasItem, p: Vector2, s: float) -> void:
	# Ёлка сверху-сбоку: три яруса, звезда, игрушки.
	c.draw_circle(p + Vector2(8, 10) * s, 40.0 * s, Color(0, 0, 0, 0.2))
	c.draw_rect(Rect2(p + Vector2(-6, 20) * s, Vector2(12, 16) * s), Color(0.40, 0.25, 0.12))
	for i in 3:
		var w := (46.0 - i * 12.0) * s
		var y0 := p.y + (24.0 - i * 22.0) * s
		var tri := PackedVector2Array([Vector2(p.x - w, y0), Vector2(p.x + w, y0), Vector2(p.x, y0 - 36.0 * s)])
		c.draw_colored_polygon(tri, Color(0.10, 0.42 + i * 0.05, 0.18))
	var cols := [Color(0.95, 0.2, 0.2), Color(1.0, 0.85, 0.2), Color(0.3, 0.6, 1.0), Color(0.9, 0.4, 0.9)]
	for i in 9:
		var a := float(i) * 2.3
		var yy := p.y + (14.0 - (i % 3) * 20.0) * s
		var xx := p.x + sin(a) * (28.0 - (i % 3) * 8.0) * s
		c.draw_circle(Vector2(xx, yy), 4.0 * s, cols[i % 4])
	var star := p + Vector2(0, -56) * s
	c.draw_circle(star, 8.0 * s, Color(1.0, 0.85, 0.2))
	c.draw_circle(star, 4.0 * s, Color(1.0, 1.0, 0.7))


func decor_positions() -> Dictionary:
	# Где стоят ёлки и снеговики на поле — то же расположение, что и в 2D.
	var r := RandomNumberGenerator.new()
	r.seed = 99 + mission_idx
	var trees_out: Array = []
	var men_out: Array = []
	for team in 2:
		for x in TRENCHES[team]:
			var y := TRENCH_TOP - 20.0
			while y < TRENCH_BOTTOM + 20.0:
				r.randf_range(-4.0, 4.0)
				r.randf_range(9.0, 14.0)
				y += 22.0
	for y in [260.0, 700.0, 1300.0, 1740.0]:
		trees_out.append([Vector2(90.0, float(y)), 1.2])
		trees_out.append([Vector2(WORLD.x - 90.0, float(y)), 1.2])
	trees_out.append([Vector2(150.0, 870.0), 1.6])
	var placed: Array = []
	var trees_left := 14
	var men_left := 10
	var tries := 0
	while (trees_left > 0 or men_left > 0) and tries < 400:
		tries += 1
		var p := Vector2(r.randf_range(560.0, WORLD.x - 560.0), r.randf_range(120.0, WORLD.y - 120.0))
		if _in_swamp(p) or _in_swamp(p + Vector2(0, 40)):
			continue
		var free := true
		for q in placed:
			if p.distance_to(q) < 170.0:
				free = false
				break
		if not free:
			continue
		placed.append(p)
		if trees_left > 0 and (men_left == 0 or tries % 2 == 0):
			trees_out.append([p, r.randf_range(0.9, 1.3)])
			trees_left -= 1
		else:
			men_out.append([p, r.randf_range(0.9, 1.2)])
			men_left -= 1
	men_out.append([Vector2(240.0, 1180.0), 1.3])
	return {"trees": trees_out, "men": men_out}


func _draw_xmas_static(c: CanvasItem) -> void:
	# Новогодняя карта: снег на земле, сугробы у окопов, ёлки и снеговики по всему полю.
	# Всё рисуется один раз за миссию в фоновом слое, на скорость игры не влияет.
	var r := RandomNumberGenerator.new()
	r.seed = 99 + mission_idx
	# Снежный покров пятнами (на зимних картах земля и так белая).
	if theme["obstacle"] != "ice":
		for i in 110:
			var sp := Vector2(r.randf_range(0, WORLD.x), r.randf_range(0, WORLD.y))
			var sr := r.randf_range(20.0, 60.0)
			c.draw_circle(sp, sr, Color(1, 1, 1, 0.28))
			c.draw_circle(sp + Vector2(sr * 0.3, -sr * 0.2), sr * 0.6, Color(1, 1, 1, 0.25))
	# Сугробы вдоль окопов.
	for team in 2:
		for x in TRENCHES[team]:
			var back := float(x) + (TRENCH_WIDTH / 2.0 + 14.0) * (-1.0 if team == 0 else 1.0)
			var y := TRENCH_TOP - 20.0
			while y < TRENCH_BOTTOM + 20.0:
				c.draw_circle(Vector2(back + r.randf_range(-4.0, 4.0), y), r.randf_range(9.0, 14.0), Color(0.95, 0.97, 1.0, 0.9))
				y += 22.0
	# Ёлки в тылу у обеих сторон.
	for y in [260.0, 700.0, 1300.0, 1740.0]:
		_draw_xmas_tree(c, Vector2(90.0, float(y)), 1.2)
		_draw_xmas_tree(c, Vector2(WORLD.x - 90.0, float(y)), 1.2)
	_draw_xmas_tree(c, Vector2(150.0, 870.0), 1.6)
	# Ёлки и снеговики на поле боя — только на сухих местах, не в болоте и не у окопов.
	var placed: Array = []
	var trees_left := 14
	var men_left := 10
	var tries := 0
	while (trees_left > 0 or men_left > 0) and tries < 400:
		tries += 1
		var p := Vector2(r.randf_range(560.0, WORLD.x - 560.0), r.randf_range(120.0, WORLD.y - 120.0))
		if _in_swamp(p) or _in_swamp(p + Vector2(0, 40)):
			continue
		var free := true
		for q in placed:
			if p.distance_to(q) < 170.0:
				free = false
				break
		if not free:
			continue
		placed.append(p)
		if trees_left > 0 and (men_left == 0 or tries % 2 == 0):
			_draw_xmas_tree(c, p, r.randf_range(0.9, 1.3))
			trees_left -= 1
		else:
			_draw_snowman(c, p, r.randf_range(0.9, 1.2))
			men_left -= 1
	# Снеговик у нашего штаба.
	_draw_snowman(c, Vector2(240.0, 1180.0), 1.3)


func _draw_winter_ground(c: CanvasItem) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 555 + mission_idx
	match String(theme["weather"]):
		"ice":
			# Гололёд: блестящие полосы раскатанного льда.
			for i in 90:
				var p := Vector2(r.randf_range(0, WORLD.x), r.randf_range(0, WORLD.y))
				var d := Vector2.from_angle(r.randf_range(-0.5, 0.5)) * r.randf_range(60.0, 180.0)
				c.draw_line(p, p + d, Color(1, 1, 1, 0.35), r.randf_range(4.0, 12.0))
				c.draw_line(p + Vector2(0, 6), p + d + Vector2(0, 6), Color(0.6, 0.75, 0.88, 0.3), 3.0)
		"hail":
			# Град: на земле россыпь льдинок.
			for i in 900:
				var p := Vector2(r.randf_range(0, WORLD.x), r.randf_range(0, WORLD.y))
				c.draw_circle(p, r.randf_range(1.5, 3.5), Color(0.97, 0.99, 1.0, 0.85))
		"blizzard":
			# Буря: длинные снежные наносы по ветру.
			for i in 70:
				var p := Vector2(r.randf_range(0, WORLD.x), r.randf_range(0, WORLD.y))
				c.draw_line(p, p + Vector2(r.randf_range(80.0, 220.0), r.randf_range(-15.0, 15.0)), Color(1, 1, 1, 0.5), r.randf_range(8.0, 18.0))


func _draw_snowman(c: CanvasItem, p: Vector2, s: float) -> void:
	# Снеговик: три снежных кома, ведро на голове, нос-морковка, глаза, шарф и руки-ветки.
	c.draw_circle(p + Vector2(10, 14) * s, 24.0 * s, Color(0, 0, 0, 0.18))
	var snow := Color(0.97, 0.98, 1.0)
	var shade := Color(0.80, 0.85, 0.93)
	c.draw_circle(p + Vector2(0, 10) * s, 22.0 * s, shade)
	c.draw_circle(p + Vector2(-2, 8) * s, 20.0 * s, snow)
	# Руки-ветки.
	var stick := Color(0.40, 0.26, 0.12)
	c.draw_line(p + Vector2(-14, -12) * s, p + Vector2(-34, -26) * s, stick, 3.0 * s)
	c.draw_line(p + Vector2(-28, -22) * s, p + Vector2(-32, -32) * s, stick, 2.0 * s)
	c.draw_line(p + Vector2(14, -12) * s, p + Vector2(34, -24) * s, stick, 3.0 * s)
	c.draw_line(p + Vector2(28, -20) * s, p + Vector2(34, -30) * s, stick, 2.0 * s)
	c.draw_circle(p + Vector2(0, -14) * s, 15.0 * s, shade)
	c.draw_circle(p + Vector2(-1.5, -15.5) * s, 13.5 * s, snow)
	# Пуговицы.
	for i in 3:
		c.draw_circle(p + Vector2(0, -22 + i * 7) * s, 1.8 * s, Color(0.1, 0.1, 0.1))
	# Шарф.
	c.draw_rect(Rect2(p + Vector2(-11, -31) * s, Vector2(22, 5) * s), Color(0.85, 0.12, 0.12))
	c.draw_rect(Rect2(p + Vector2(6, -30) * s, Vector2(5, 12) * s), Color(0.85, 0.12, 0.12))
	# Голова.
	c.draw_circle(p + Vector2(0, -40) * s, 11.0 * s, shade)
	c.draw_circle(p + Vector2(-1, -41) * s, 10.0 * s, snow)
	c.draw_circle(p + Vector2(-4, -43) * s, 1.6 * s, Color(0.1, 0.1, 0.1))
	c.draw_circle(p + Vector2(3, -43) * s, 1.6 * s, Color(0.1, 0.1, 0.1))
	var nose := PackedVector2Array([p + Vector2(-1, -40) * s, p + Vector2(-1, -37) * s, p + Vector2(10, -38) * s])
	c.draw_colored_polygon(nose, Color(1.0, 0.5, 0.1))
	# Ведро.
	var bucket := PackedVector2Array([p + Vector2(-9, -49) * s, p + Vector2(9, -49) * s, p + Vector2(7, -61) * s, p + Vector2(-7, -61) * s])
	c.draw_colored_polygon(bucket, Color(0.35, 0.40, 0.55))
	c.draw_rect(Rect2(p + Vector2(-10, -50) * s, Vector2(20, 3) * s), Color(0.25, 0.28, 0.40))


func _draw_garlands() -> void:
	# Мигающие гирлянды вдоль окопов: огоньки собираются по цветам и рисуются пачками.
	var view := get_view_rect().grow(40.0)
	var cols := [Color(1.0, 0.2, 0.2), Color(1.0, 0.85, 0.2), Color(0.3, 0.7, 1.0), Color(0.3, 1.0, 0.4)]
	var on_pts: Array = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	var off_pts := PackedVector2Array()
	var phase := int(t_total * 2.5)
	for team in 2:
		for x in TRENCHES[team]:
			var gx := float(x) + (TRENCH_WIDTH / 2.0 + 2.0) * (-1.0 if team == 0 else 1.0)
			var y := TRENCH_TOP - 20.0
			var i := 0
			while y < TRENCH_BOTTOM + 20.0:
				var p := Vector2(gx + sin(y * 0.05) * 4.0, y)
				if view.has_point(p):
					if (i + phase) % 3 != 0:
						var arr: PackedVector2Array = on_pts[i % 4]
						arr.append(p - Vector2(4.5, 0))
						arr.append(p + Vector2(4.5, 0))
						on_pts[i % 4] = arr
					else:
						off_pts.append(p - Vector2(3.5, 0))
						off_pts.append(p + Vector2(3.5, 0))
				y += 36.0
				i += 1
	for k in 4:
		var arr: PackedVector2Array = on_pts[k]
		if arr.size() >= 2:
			var col: Color = cols[k]
			draw_multiline(arr, Color(col.r, col.g, col.b, 0.3), 16.0)
			draw_multiline(arr, col, 8.0)
	if off_pts.size() >= 2:
		draw_multiline(off_pts, Color(0.25, 0.22, 0.2), 6.0)


func _draw_light_snow() -> void:
	# Лёгкий снежок поверх гололёда. Все снежинки — одной командой рисования.
	var weather: String = theme["weather"]
	if weather != "ice":
		return
	var v := get_view_rect()
	var sz := 3.5 / cam.zoom.x
	var pts := PackedVector2Array()
	for i in 90:
		var x := fmod(i * 131.7 + sin(t_total * 0.7 + i) * 25.0 + t_total * 12.0 + 1000.0, v.size.x)
		var y := fmod(i * 71.9 + t_total * 55.0, v.size.y)
		var p := v.position + Vector2(x, y)
		pts.append(p)
		pts.append(p + Vector2(sz, 0))
	draw_multiline(pts, Color(1, 1, 1, 0.75), sz)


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
		if winner == 0:
			victory_salute()
		sfx("win" if winner == 0 else "lose", -3.0)
		end_timer = 0.0
		mode = ""
		selected = {}
		drive = false
		driven = {}
		joy = Vector2.ZERO
		joy_index = -1
		var reward := battle_coins
		var bonus := 0
		if winner == 0:
			bonus = int(cfg.get("reward", 100))
			if mission_done(mission_idx):
				bonus = bonus / 3
			else:
				save_data["done"][str(mission_idx)] = true
			add_stat("wins")
		else:
			bonus = 20
		reward += bonus
		reward = int(round(reward * (1.0 + 0.1 * level("coins"))))
		save_data["coins"] = coins() + reward
		write_save()
		result_text = "+%d монет (за врагов %d, за миссию %d, с трофеями). Всего: %d" % [reward, battle_coins, bonus, coins()]
		if smoke:
			print("SMOKE: бой окончен (миссия %d, %s), победили " % [mission_idx + 1, theme["name"]], "наши" if winner == 0 else "враги",
			", логика боя %.2f мс на кадр" % (perf_us / 1000.0 / maxi(1, perf_frames)))
		perf_us = 0
		perf_frames = 0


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


func _gkey(cx: int, cy: int) -> int:
	return cx * 1000 + cy


func _rebuild_grid() -> void:
	# Раскладываем живых по клеткам 100×100, чтобы пули и взрывы проверяли только соседей.
	grid.clear()
	for u in units:
		if not u["alive"]:
			continue
		var p: Vector2 = u["pos"]
		var key := _gkey(int(p.x / GRID), int(p.y / GRID))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(u)


func _hit_test(pos: Vector2, team: int) -> Dictionary:
	var cx := int(pos.x / GRID)
	var cy := int(pos.y / GRID)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var arr = grid.get(_gkey(cx + dx, cy + dy))
			if arr == null:
				continue
			for u in arr:
				if not u["alive"] or u["team"] == team:
					continue
				var r := TANK_RADIUS if u["tank"] else SOLDIER_RADIUS
				if pos.distance_squared_to(u["pos"]) < r * r:
					return u
	return {}


func _in_swamp(pos: Vector2) -> bool:
	var x := int(pos.x / SW_CELL)
	var y := int(pos.y / SW_CELL)
	if x < 0 or y < 0 or x >= sw_w or y >= sw_h:
		return false
	return swamp_grid[y * sw_w + x] == 1


func _cached(u: Dictionary, key: String, max_range: float, tanks_only: bool, dt: float) -> Dictionary:
	# Цель запоминается на 0.25–0.45 с, а не ищется каждый кадр заново.
	var tkey := key + "_t"
	var left := float(u.get(tkey, 0.0)) - dt
	var idx := int(u.get(key, -1))
	var pos: Vector2 = u["pos"]
	if left > 0.0:
		u[tkey] = left
		if idx < 0:
			return {}
		var cur: Dictionary = units[idx]
		if cur["alive"] and pos.distance_to(cur["pos"]) < max_range:
			return cur
	u[tkey] = rng.randf_range(0.25, 0.45)
	var found := _nearest_enemy(pos, int(u["team"]), max_range, tanks_only)
	u[key] = int(found["id"]) if not found.is_empty() else -1
	return found


func count_alive(team: int, want_tanks: bool) -> int:
	var n := 0
	for u in (tanks if want_tanks else soldiers):
		if u["alive"] and u["team"] == team:
			n += 1
	return n


# ================================================================ рисование мира

func _make_tank_shapes() -> void:
	# Форма корпуса и башни как у танка в «Измаил: Последний рубеж».
	var L := 108.0
	var W := 62.0
	tank_hull = PackedVector2Array([Vector2(-L / 2 + 4, -W / 2 + 14), Vector2(L / 2 - 14, -W / 2 + 14), Vector2(L / 2, -W / 2 + 22),
		Vector2(L / 2, W / 2 - 22), Vector2(L / 2 - 14, W / 2 - 14), Vector2(-L / 2 + 4, W / 2 - 14)])
	tank_turret = PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		var rx := 27.0 if cos(a) > 0 else 22.0
		tank_turret.append(Vector2(cos(a) * rx, sin(a) * 21.0))


func _closed(poly: PackedVector2Array) -> PackedVector2Array:
	var out := poly.duplicate()
	out.append(poly[0])
	return out


func _draw_bg() -> void:
	# Статичный фон: рисуется один раз за миссию.
	var c := bg
	var ground: Color = theme["ground"]
	c.draw_rect(Rect2(-2000, -2000, WORLD.x + 4000, WORLD.y + 4000), ground.darkened(0.25))
	c.draw_rect(Rect2(Vector2.ZERO, WORLD), ground)
	for g in ground_spots:
		c.draw_circle(g["p"], g["r"], g["c"])
	var obstacle: String = theme["obstacle"]
	var swamp: Color = theme["swamp"]
	var water: Color = theme["water"]
	for group in swamp_groups:
		for b in group:
			c.draw_circle(b["p"], b["r"], swamp)
		if obstacle != "forest":
			for b in group:
				c.draw_circle(b["p"], float(b["r"]) * 0.6, water)
		if obstacle == "ice":
			for b in group:
				var bp: Vector2 = b["p"]
				var br: float = b["r"]
				c.draw_line(bp + Vector2(-br * 0.4, -br * 0.1), bp + Vector2(br * 0.1, -br * 0.35), Color(1, 1, 1, 0.6), 3.0)
				c.draw_line(bp + Vector2(-br * 0.1, br * 0.2), bp + Vector2(br * 0.35, 0.0), Color(1, 1, 1, 0.45), 2.0)
		elif obstacle == "quicksand":
			for b in group:
				c.draw_arc(b["p"], float(b["r"]) * 0.35, 0.0, TAU, 20, water.darkened(0.2), 2.0)
	var reed: Color = theme["reed"]
	for rp in reeds:
		var p: Vector2 = rp
		c.draw_line(p, p + Vector2(-3, -10), reed, 2.0)
		c.draw_line(p, p + Vector2(2, -12), reed, 2.0)
		c.draw_line(p, p + Vector2(5, -8), reed, 2.0)
	var tree_cols: Array = theme.get("tree", [Color(0.13, 0.30, 0.12), Color(0.20, 0.40, 0.17), Color(0.30, 0.52, 0.25)])
	for t in trees:
		var tp: Vector2 = t["p"]
		var tr: float = t["r"]
		c.draw_circle(tp + Vector2(6, 8), tr, Color(0, 0, 0, 0.25))
		c.draw_circle(tp, tr, tree_cols[0])
		c.draw_circle(tp + Vector2(-tr * 0.25, -tr * 0.25), tr * 0.6, tree_cols[1])
		c.draw_circle(tp + Vector2(-tr * 0.35, -tr * 0.35), tr * 0.25, tree_cols[2])
	for team in 2:
		for x in TRENCHES[team]:
			_draw_trench(c, x, team)
		if team == 0 or float(cfg.get("grad", 0.0)) > 0.0:
			_draw_launcher(c, LAUNCHER_POS[team], team)
	_draw_winter_ground(c)
	_draw_xmas_static(c)


func _draw_decals() -> void:
	# Следы боя: воронки, павшие, подбитые танки. Перерисовываются только при изменениях.
	var c := decals
	var crater: Color = theme["crater"]
	var ground: Color = theme["ground"]
	for cr in craters:
		c.draw_circle(cr["pos"], float(cr["r"]) + 4.0, ground.darkened(0.15))
		c.draw_circle(cr["pos"], cr["r"], crater)
	for s in soldiers:
		if not s["alive"]:
			var p: Vector2 = s["pos"]
			c.draw_set_transform(p, float(s["ang"]) + 1.3, Vector2.ONE)
			c.draw_rect(Rect2(-12, -6, 24, 12), COL_DEAD)
			c.draw_circle(Vector2(13, 0), 6.0, COL_DEAD.darkened(0.2))
			c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for t in tanks:
		if not t["alive"]:
			_draw_tank_on(c, t, true)


func _draw() -> void:
	if not in_battle or use_3d:
		return
	var view := get_view_rect().grow(160.0)
	# Когда карта отдалена, бойцы и танки рисуются упрощённо — их всё равно не разглядеть.
	lod = cam.zoom.x < 0.5
	_draw_garlands()
	for t in tanks:
		if t["alive"] and view.has_point(t["pos"]):
			if lod:
				_draw_tank_lod(t)
			else:
				_draw_tank_on(self, t, false)
	for s in soldiers:
		if s["alive"] and view.has_point(s["pos"]):
			_draw_soldier(s)

	if not selected.is_empty():
		var sp: Vector2 = selected["pos"]
		draw_arc(sp, 50.0, 0.0, TAU, 40, Color(1, 0.85, 0.2), 3.0)
		if selected["has_goal"]:
			var gp: Vector2 = selected["goal"]
			var route := PackedVector2Array([sp])
			var path: PackedVector2Array = selected["path"]
			for i in range(int(selected["pi"]), path.size()):
				route.append(path[i])
			if route.size() >= 2:
				draw_polyline(route, Color(1, 0.85, 0.2, 0.6), 3.0)
			draw_arc(gp, 16.0, 0.0, TAU, 24, Color(1, 0.85, 0.2), 3.0)

	_draw_weather_tint()

	_draw_shots_batched(view)
	for f in flashes:
		draw_circle(f["pos"], f["r"], Color(1.0, 0.85, 0.3, 0.9))

	# Горящие подбитые танки.
	for t in tanks:
		if not t["alive"] and view.has_point(t["pos"]):
			var p: Vector2 = t["pos"]
			draw_circle(p, 7.0 + sin(t_total * 9.0 + float(t["id"])) * 2.0, Color(1.0, 0.5, 0.1, 0.8))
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

	if float(grad_cd[0]) > 0.0:
		var lp: Vector2 = LAUNCHER_POS[0]
		_draw_bar(lp + Vector2(0, -34), 1.0 - float(grad_cd[0]) / grad_reload(), 70.0, Color(0.4, 0.7, 1.0))

	for g in gifts:
		if g["alive"]:
			_draw_gift(g)
	_draw_event()
	_draw_weather()
	_draw_light_snow()


func _draw_weather_tint() -> void:
	# Затемнение/дымка рисуется под выстрелами и взрывами, чтобы вспышки было видно.
	var weather: String = theme["weather"]
	var v := get_view_rect().grow(20.0)
	match weather:
		"rain":
			draw_rect(v, Color(0.08, 0.10, 0.16, 0.18))
		"storm":
			draw_rect(v, Color(0.05, 0.06, 0.12, 0.30))
		"night":
			draw_rect(v, Color(0.02, 0.03, 0.10, 0.55))
			# Свет фар наших танков.
			for t in tanks:
				if t["alive"] and int(t["team"]) == 0 and v.has_point(t["pos"]):
					var p: Vector2 = t["pos"]
					var f := p + Vector2.from_angle(float(t["ang"])) * 90.0
					draw_circle(f, 70.0, Color(1.0, 0.95, 0.7, 0.10))
					draw_circle(f, 40.0, Color(1.0, 0.95, 0.7, 0.10))
		"fog":
			draw_rect(v, Color(0.75, 0.77, 0.78, 0.30))
		"blizzard":
			draw_rect(v, Color(0.92, 0.95, 1.0, 0.22))
		"sandstorm":
			draw_rect(v, Color(0.80, 0.62, 0.35, 0.30))
		"hail":
			draw_rect(v, Color(0.18, 0.20, 0.26, 0.25))
		"ice":
			# Блики на льду мерцают.
			for i in ice_glints.size():
				var gp: Vector2 = ice_glints[i]
				if v.has_point(gp):
					var a := maxf(0.0, sin(t_total * 2.0 + i * 1.7))
					if a > 0.3:
						var ln := 7.0 * a
						draw_line(gp - Vector2(ln, 0), gp + Vector2(ln, 0), Color(1, 1, 1, a), 2.0)
						draw_line(gp - Vector2(0, ln), gp + Vector2(0, ln), Color(1, 1, 1, a), 2.0)


func _draw_weather() -> void:
	# Снег, буря и град. Все частицы рисуются пачками (draw_multiline) — это в разы быстрее,
	# чем сотни отдельных кружков и квадратиков.
	var weather: String = theme["weather"]
	var v := get_view_rect()
	var w := v.size.x
	var h := v.size.y
	var z := cam.zoom.x
	if weather == "hail":
		var streaks := PackedVector2Array()
		var pellets := PackedVector2Array()
		var sz := 5.0 / z
		for i in 140:
			var x := fmod(i * 97.31 + t_total * 140.0, w)
			var y := fmod(i * 53.77 + t_total * 1100.0, h)
			var p := v.position + Vector2(x, y)
			streaks.append(p)
			streaks.append(p + Vector2(-3, 10) / z)
			pellets.append(p)
			pellets.append(p + Vector2(sz * 0.8, 0))
		draw_multiline(streaks, Color(0.9, 0.95, 1.0, 0.35), 2.0 / z)
		draw_multiline(pellets, Color(0.95, 0.98, 1.0, 0.9), sz * 0.8)
	elif weather == "snow" or weather == "blizzard":
		var sz := 4.0 / z
		var n := 150 if weather == "snow" else 240
		var wind := 18.0 if weather == "snow" else 260.0
		var fall := 70.0 if weather == "snow" else 160.0
		var pts := PackedVector2Array()
		for i in n:
			var x := fmod(i * 97.31 + sin(t_total * 0.8 + i) * 20.0 + t_total * wind + 1000.0, w)
			var y := fmod(i * 61.13 + t_total * fall, h)
			var p := v.position + Vector2(x, y)
			pts.append(p)
			pts.append(p + Vector2(sz, 0))
		draw_multiline(pts, Color(1, 1, 1, 0.8), sz)


func _draw_trench(c: CanvasItem, x: float, team: int) -> void:
	var rect := Rect2(x - TRENCH_WIDTH / 2.0, TRENCH_TOP - 20.0, TRENCH_WIDTH, TRENCH_BOTTOM - TRENCH_TOP + 40.0)
	var trench: Color = theme["trench"]
	var edge: Color = theme["edge"]
	var sand: Color = theme["sand"]
	c.draw_rect(rect.grow(6.0), edge)
	c.draw_rect(rect, trench)
	var front := x + (TRENCH_WIDTH / 2.0 + 8.0) * (1.0 if team == 0 else -1.0)
	var y := rect.position.y
	while y < rect.end.y:
		c.draw_circle(Vector2(front, y), 8.0, sand)
		c.draw_arc(Vector2(front, y), 8.0, 0.0, TAU, 12, sand.darkened(0.25), 1.0)
		y += 15.0


func _draw_launcher(c: CanvasItem, pos: Vector2, team: int) -> void:
	var a := 0.0 if team == 0 else PI
	c.draw_set_transform(pos, a, Vector2.ONE)
	c.draw_rect(Rect2(-47, -23, 98, 46), Color(0, 0, 0, 0.25))
	for wx in [-34.0, -18.0, 14.0, 34.0]:
		var xx := float(wx)
		c.draw_rect(Rect2(xx - 6.0, -22.0, 12.0, 6.0), COL_TRACK)
		c.draw_rect(Rect2(xx - 6.0, 16.0, 12.0, 6.0), COL_TRACK)
	c.draw_rect(Rect2(-44, -17, 66, 34), COL_TANK)
	c.draw_rect(Rect2(24, -16, 22, 32), COL_TANK_LIGHT)
	c.draw_rect(Rect2(38, -13, 6, 26), Color(0.55, 0.65, 0.7))
	c.draw_rect(Rect2(-40, -14, 56, 28), COL_TANK_DARK)
	for i in 6:
		for j in 3:
			c.draw_circle(Vector2(-35 + i * 9.5, -8 + j * 8), 3.2, COL_TRACK)
	c.draw_rect(Rect2(26, -4, 4, 8), COL_TEAM[team])
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_soldier(s: Dictionary) -> void:
	var p: Vector2 = s["pos"]
	var team: int = s["team"]
	var kind: String = s["kind"]
	if lod:
		draw_circle(p, 11.0, COL_UNIFORM)
		draw_circle(p, 7.0, Color(0.85, 0.1, 0.1) if team == 0 else COL_HELMET)
		draw_rect(Rect2(p + Vector2(-3, 7), Vector2(6, 6)), COL_TEAM[team])
		if s["hero"] != "":
			draw_arc(p, 18.0, 0.0, TAU, 12, Color(1, 1, 1, 0.75), 3.0)
		return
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
	if team == 0:
		# Новогодняя шапка с помпоном.
		draw_circle(Vector2(1, 0), 6.5, Color(0.85, 0.1, 0.1))
		draw_arc(Vector2(1, 0), 7.0, 0.0, TAU, 16, Color.WHITE, 2.5)
		draw_line(Vector2(-2, 0), Vector2(-12, 5), Color(0.85, 0.1, 0.1), 4.0)
		draw_circle(Vector2(-13, 6), 3.2, Color.WHITE)
	draw_circle(Vector2(-1, 11), 3.2, COL_TEAM[team])
	if kind == "medic":
		draw_rect(Rect2(-13, -5, 7, 10), Color.WHITE)
		draw_rect(Rect2(-10.5, -4, 2, 8), Color(0.85, 0.1, 0.1))
		draw_rect(Rect2(-13, -1, 7, 2), Color(0.85, 0.1, 0.1))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_hp(p + Vector2(0, -20), s, 26.0)


func _draw_tank_lod(t: Dictionary) -> void:
	# Упрощённый танк для дальнего вида: корпус, гусеницы, башня, ствол, полоса.
	var pos: Vector2 = t["pos"]
	var team: int = t["team"]
	var skin := current_skin()
	var body: Color = _skin_body(skin) if team == 0 else Color(0.36, 0.36, 0.30)
	if float(t["hurt"]) > 0.0:
		body = body.lerp(Color.WHITE, 0.4)
	draw_set_transform(pos, float(t["ang"]), Vector2(TANK_S, TANK_S))
	draw_rect(Rect2(-56, -31, 112, 62), Color(0.13, 0.13, 0.12))
	draw_rect(Rect2(-50, -17, 100, 34), body)
	draw_set_transform(pos + Vector2(-4, 0).rotated(float(t["ang"])) * TANK_S, float(t["tur"]), Vector2(TANK_S, TANK_S))
	draw_rect(Rect2(14, -4, 80, 8), body.darkened(0.3))
	draw_colored_polygon(tank_turret, body.lightened(0.06))
	draw_rect(Rect2(-20, -14, 5, 28), skin["stripe"] if team == 0 else Color(0.9, 0.15, 0.1))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var k := float(t["hp"]) / float(t["max_hp"])
	if k < 0.999:
		_draw_bar(pos + Vector2(0, -42), k, 60.0, Color(0.3, 0.9, 0.3) if k > 0.4 else Color(0.95, 0.3, 0.2))


func _draw_shots_batched(view: Rect2) -> void:
	# Все пули — одной командой рисования, снаряды и ракеты — по отдельности (их мало).
	var lines := PackedVector2Array()
	for b in shots:
		var p: Vector2 = b["pos"]
		if not view.has_point(p):
			continue
		if b["kind"] == "bullet":
			var vel: Vector2 = b["vel"]
			lines.append(p)
			lines.append(p - vel.normalized() * 10.0)
		else:
			_draw_shot(b)
	if lines.size() >= 2:
		draw_multiline(lines, Color(1.0, 0.9, 0.5), 2.0)


func _skin_body(skin: Dictionary) -> Color:
	# Секретный танк переливается цветами северного сияния.
	if skin.get("deco", "") == "secret":
		var k := 0.5 + 0.5 * sin(t_total * 1.2)
		return Color(0.35, 0.85, 0.95).lerp(Color(0.65, 0.45, 0.95), k)
	return skin["body"]


func _draw_hull_deco(c: CanvasItem, deco: String) -> void:
	if deco == "titan":
		# Ледяные шипы по бортам и кружащие вокруг снежинки.
		for i in 7:
			var x := -44.0 + i * 15.0
			c.draw_colored_polygon(PackedVector2Array([Vector2(x - 5, -16), Vector2(x + 5, -16), Vector2(x, -27)]), Color(0.85, 0.95, 1.0))
			c.draw_colored_polygon(PackedVector2Array([Vector2(x - 5, 16), Vector2(x + 5, 16), Vector2(x, 27)]), Color(0.85, 0.95, 1.0))
		for i in 6:
			var a := t_total * 1.2 + i * TAU / 6.0
			var sp := Vector2(cos(a) * 70.0, sin(a) * 48.0)
			for k in 3:
				var d := Vector2.from_angle(k * PI / 3.0 + t_total) * 7.0
				c.draw_line(sp - d, sp + d, Color(0.9, 0.97, 1.0, 0.9), 2.0)
		return
	# Новогодние украшения на корпусе (координаты корпуса до масштабирования).
	var lights := [Color(1.0, 0.2, 0.2), Color(1.0, 0.85, 0.2), Color(0.3, 0.7, 1.0), Color(0.3, 1.0, 0.4)]
	var blink := int(t_total * 3.0)
	match deco:
		"tree":
			# Гирлянда по краю корпуса.
			for i in 12:
				var x := -46.0 + i * 8.5
				var on := (i + blink) % 2 == 0
				var col: Color = lights[i % 4]
				c.draw_circle(Vector2(x, -15), 3.5, col if on else col.darkened(0.6))
				c.draw_circle(Vector2(x, 15), 3.5, col if not on else col.darkened(0.6))
		"snowman":
			# Пуговицы-угольки по центру.
			for i in 4:
				c.draw_circle(Vector2(-30 + i * 18, 0), 4.0, Color(0.1, 0.1, 0.1))
		"santa":
			# Белая меховая опушка и пояс с золотой пряжкой, подарок на корме.
			c.draw_rect(Rect2(-50, -18, 100, 6), Color(0.97, 0.97, 1.0))
			c.draw_rect(Rect2(-50, 12, 100, 6), Color(0.97, 0.97, 1.0))
			c.draw_rect(Rect2(8, -18, 7, 36), Color(0.1, 0.08, 0.06))
			c.draw_rect(Rect2(6, -5, 11, 10), Color(1.0, 0.82, 0.2))
			c.draw_rect(Rect2(-50, -9, 16, 18), Color(0.15, 0.55, 0.25))
			c.draw_rect(Rect2(-44, -9, 4, 18), Color(1.0, 0.85, 0.2))
		"secret":
			# Ледяные кристаллы и гирлянда.
			for p in [Vector2(-36, -8), Vector2(-14, 10), Vector2(10, -10), Vector2(34, 8)]:
				var pp: Vector2 = p
				c.draw_colored_polygon(PackedVector2Array([pp + Vector2(0, -8), pp + Vector2(6, 0), pp + Vector2(0, 8), pp + Vector2(-6, 0)]), Color(0.9, 0.97, 1.0, 0.9))
			for i in 12:
				var x := -46.0 + i * 8.5
				var col: Color = lights[(i + blink) % 4]
				c.draw_circle(Vector2(x, -16), 3.0, col)
				c.draw_circle(Vector2(x, 16), 3.0, col)


func _draw_turret_deco(c: CanvasItem, deco: String) -> void:
	if deco == "titan":
		# Синяя снежинка-эмблема с сиянием.
		c.draw_circle(Vector2(-4, 0), 17.0, Color(0.6, 0.85, 1.0, 0.45))
		for k in 3:
			var d := Vector2.from_angle(k * PI / 3.0 + t_total * 0.5) * 13.0
			c.draw_line(Vector2(-4, 0) - d, Vector2(-4, 0) + d, Color(0.15, 0.45, 0.95), 3.5)
		c.draw_circle(Vector2(-4, 0), 4.0, Color.WHITE)
		return
	# Украшения на башне (координаты башни до масштабирования).
	match deco:
		"tree":
			# Маленькая ёлочка со звездой.
			for i in 3:
				var w := 14.0 - i * 4.0
				var y0 := 6.0 - i * 7.0
				c.draw_colored_polygon(PackedVector2Array([Vector2(-6 - w, y0), Vector2(-6 + w, y0), Vector2(-6, y0 - 12)]), Color(0.08, 0.38 + i * 0.06, 0.16))
			c.draw_circle(Vector2(-6, -21), 4.5, Color(1.0, 0.85, 0.2))
		"snowman":
			# Красный шарф и чёрный цилиндр.
			c.draw_rect(Rect2(-26, -3, 46, 6), Color(0.85, 0.12, 0.12))
			c.draw_rect(Rect2(-26, 3, 8, 12), Color(0.85, 0.12, 0.12))
			c.draw_circle(Vector2(-4, 0), 13.0, Color(0.08, 0.08, 0.1))
			c.draw_circle(Vector2(-4, 0), 8.0, Color(0.15, 0.15, 0.18))
		"santa":
			# Шапка Деда Мороза с помпоном.
			c.draw_circle(Vector2(-4, 0), 15.0, Color(0.97, 0.97, 1.0))
			c.draw_colored_polygon(PackedVector2Array([Vector2(-16, -6), Vector2(8, -6), Vector2(-20, -30)]), Color(0.8, 0.08, 0.1))
			c.draw_circle(Vector2(-4, 0), 11.0, Color(0.8, 0.08, 0.1))
			c.draw_circle(Vector2(-21, -31), 6.0, Color.WHITE)
		"secret":
			# Большая сияющая звезда с крутящимися лучами.
			var rot := t_total * 1.5
			for i in 8:
				var d := Vector2.from_angle(rot + i * TAU / 8.0)
				c.draw_line(Vector2(-4, 0) + d * 14.0, Vector2(-4, 0) + d * 30.0, Color(1.0, 0.95, 0.6, 0.6), 3.0)
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2.0 + i * PI / 5.0 + rot * 0.3
				var rr := 14.0 if i % 2 == 0 else 6.0
				pts.append(Vector2(-4, 0) + Vector2(cos(a), sin(a)) * rr)
			c.draw_circle(Vector2(-4, 0), 18.0, Color(1.0, 0.9, 0.4, 0.35))
			c.draw_colored_polygon(pts, Color(1.0, 0.85, 0.2))


func _draw_tank_on(c: CanvasItem, t: Dictionary, wreck: bool) -> void:
	# Танк в стиле «Измаил: Последний рубеж»: гусеницы с траками, корпус с полками
	# и решётками моторного отсека, круглая башня с блоками защиты и длинным стволом.
	var pos: Vector2 = t["pos"]
	var team: int = t["team"]
	var ang := float(t["ang"])
	var L := 108.0
	var W := 62.0
	var skin := current_skin()
	var body: Color = _skin_body(skin) if team == 0 else Color(0.36, 0.36, 0.30)
	if wreck:
		body = Color(0.16, 0.15, 0.14)
	elif float(t["hurt"]) > 0.0:
		body = body.lerp(Color.WHITE, 0.4)
	var sc := Vector2(TANK_S, TANK_S)
	c.draw_set_transform(pos, ang, sc)
	c.draw_rect(Rect2(-L / 2 + 8, -W / 2 + 10, L, W), Color(0, 0, 0, 0.3))
	var trk := fmod(float(t["trk"]), 10.0)
	for side in [-1.0, 1.0]:
		var sd: float = side
		var ty := (W / 2 - 9) * sd
		c.draw_rect(Rect2(-L / 2 - 2, ty - 9, L + 4, 18), Color(0.13, 0.13, 0.12))
		var x := -L / 2 - 2 + trk
		while x < L / 2 + 2:
			c.draw_line(Vector2(x, ty - 9), Vector2(x, ty + 9), Color(0.28, 0.28, 0.26), 2.5)
			x += 10.0
	c.draw_colored_polygon(tank_hull, body)
	if team == 0 and not wreck and skin.has("spots"):
		# Пятна раскраски на корпусе.
		var spot: Color = skin["spots"]
		if float(t["hurt"]) > 0.0:
			spot = spot.lerp(Color.WHITE, 0.4)
		for sp in [Vector2(-30, -10), Vector2(-8, 12), Vector2(18, -12), Vector2(32, 10), Vector2(-40, 14), Vector2(6, -2)]:
			c.draw_circle(sp, 7.0, spot)
	c.draw_polyline(_closed(tank_hull), body.darkened(0.45), 2.0)
	var deco: String = skin.get("deco", "") if team == 0 and not wreck else ""
	c.draw_rect(Rect2(-L / 2 + 6, -W / 2 + 6, L - 20, 8), body.darkened(0.15))
	c.draw_rect(Rect2(-L / 2 + 6, W / 2 - 14, L - 20, 8), body.darkened(0.15))
	for i in 5:
		c.draw_line(Vector2(-L / 2 + 10, -14 + i * 7), Vector2(-L / 2 + 34, -14 + i * 7), body.darkened(0.35), 2.0)
	c.draw_circle(Vector2(-L / 2 + 14, -W / 2 + 22), 5.0, body.darkened(0.25))
	c.draw_circle(Vector2(-L / 2 + 14, W / 2 - 22), 5.0, body.darkened(0.25))
	c.draw_rect(Rect2(L / 2 - 22, -6, 10, 12), body.darkened(0.3))
	if deco != "":
		_draw_hull_deco(c, deco)
	# Тяжёлые вражеские танки (с 9-й миссии) — бортовые экраны.
	if team == 1 and mission_idx >= 8 and not wreck:
		for side in [-1.0, 1.0]:
			var sd2: float = side
			c.draw_rect(Rect2(-L / 2 + 2, (W / 2 - 3) * sd2 - 3, L - 4, 6), body.lightened(0.1))
	# Башня.
	var tur := float(t["tur"])
	c.draw_set_transform(pos + Vector2(-4, 0).rotated(ang) * TANK_S, tur, sc)
	var rk := float(t["recoil"]) * 8.0
	var barrel: Color = skin["barrel"] if deco != "" and skin.has("barrel") else body.darkened(0.25)
	c.draw_rect(Rect2(14 - rk, -3.5, 78, 7), barrel)
	c.draw_rect(Rect2(40 - rk, -4.5, 12, 9), body.darkened(0.35))
	c.draw_rect(Rect2(88 - rk, -4.5, 6, 9), body.darkened(0.45))
	c.draw_colored_polygon(tank_turret, body.lightened(0.06))
	c.draw_polyline(_closed(tank_turret), body.darkened(0.45), 2.0)
	for i in 5:
		var a := -0.9 + i * 0.45
		var bp := Vector2(cos(a) * 23.0, sin(a) * 18.0)
		c.draw_rect(Rect2(bp - Vector2(4, 4), Vector2(8, 8)), body.darkened(0.12))
	c.draw_circle(Vector2(-6, -8), 7.0, body.darkened(0.2))
	c.draw_circle(Vector2(-6, 9), 6.0, body.darkened(0.2))
	c.draw_rect(Rect2(6, -12, 8, 6), Color(0.1, 0.1, 0.12))
	c.draw_line(Vector2(-6, -8), Vector2(14, -8), Color(0.12, 0.12, 0.12), 2.5)
	if not wreck:
		var stripe: Color = skin["stripe"] if team == 0 else Color(0.9, 0.15, 0.1)
		c.draw_line(Vector2(-18, -16), Vector2(-18, 16), stripe, 3.0)
	if deco != "":
		_draw_turret_deco(c, deco)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if wreck:
		return
	var k := float(t["hp"]) / float(t["max_hp"])
	if k < 0.4:
		var back := pos + Vector2.from_angle(ang) * (-L / 2 * TANK_S)
		for i in 3:
			c.draw_circle(back + Vector2(-i * 6.0, sin(t_total * 3.0 + i) * 4.0 - i * 6.0), 7.0 + i * 2.0, Color(0.2, 0.2, 0.2, 0.35 - i * 0.08))
	if k < 0.999:
		var col := Color(0.3, 0.9, 0.3) if k > 0.4 else Color(0.95, 0.3, 0.2)
		var r := Rect2(pos + Vector2(-30.0, -44.5), Vector2(60.0, 5.0))
		c.draw_rect(r, Color(0, 0, 0, 0.6))
		c.draw_rect(Rect2(r.position, Vector2(60.0 * clampf(k, 0.0, 1.0), 5.0)), col)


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

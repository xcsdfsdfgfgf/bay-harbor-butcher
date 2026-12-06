extends Node
## Глобальное состояние игры: время, шкалы, улики, следы, расписание Рэя, сохранения.

signal changed
signal mono_requested(text: String, who: String)
signal toast_requested(text: String)
signal ending_requested(id: String)

const VERSION := "v1.55"
const DAY_NAMES := ["", "Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота"]
const DAY_SHORT := ["", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"]
const MIN_PER_SEC := 1.2

var difficulty := 1            # 0 лёгкая, 1 нормальная, 2 хардкор
var day := 1
var minute := 450              # 07:30
var suspicion := 5.0
var urge := 30.0
var mask := 60.0
var code_marks := 3
var flags := {}
var clues := []                # [{id,title,text,proof}]
var traces := []               # [{text, sev, day}]
var seen_mono := {}
var schedule_known := {}       # mode -> текст
var wraps := {}                # wrap1..6 -> true
var bags := 0
var time_paused := false
var current_map := "apt"
var ending_fired := false

var _acc := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()

# ------------------------------------------------------------------ ввод
func _setup_input() -> void:
	var acts := {
		"up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"interact": [KEY_E, KEY_ENTER], "sneak": [KEY_SHIFT], "board": [KEY_TAB], "map": [KEY_M],
		"pause": [KEY_ESCAPE], "wait": [KEY_T], "fullscreen": [KEY_F11], "confirm": [KEY_SPACE],
		"c1": [KEY_1], "c2": [KEY_2], "c3": [KEY_3], "c4": [KEY_4],
	}
	for a in acts:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in acts[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen"):
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		AudioMan.fullscreen = w.mode == Window.MODE_FULLSCREEN; AudioMan.save_settings()

# ------------------------------------------------------------------ новая игра
func new_game(diff: int) -> void:
	difficulty = diff
	day = 1; minute = 450
	suspicion = 5.0; urge = 30.0; mask = 60.0; code_marks = 3
	flags = {}; clues = []; traces = []; seen_mono = {}; schedule_known = {}; wraps = {}; bags = 0
	current_map = "apt"; ending_fired = false; time_paused = false
	changed.emit()

func diff_mult(kind: String) -> float:
	var t := {"susp": [0.7, 1.0, 1.35], "urge": [0.8, 1.0, 1.2], "vision": [0.8, 1.0, 1.2], "qte": [1.3, 1.0, 0.8]}
	return t[kind][difficulty]

# ------------------------------------------------------------------ время
func tick(delta: float, speed := 1.0) -> void:
	if time_paused or ending_fired:
		return
	_acc += delta * MIN_PER_SEC * speed
	while _acc >= 1.0:
		_acc -= 1.0
		advance(1)

func advance(mins: int) -> void:
	for i in mins:
		minute += 1
		if minute >= 1440:
			minute -= 1440
			_on_midnight()
		_on_minute()
	changed.emit()

func _on_minute() -> void:
	# Рита: ужин в среду 19:30–21:30
	if day == 3 and minute == 21 * 60 + 30 and not has("rita_done"):
		set_flag("rita_missed")
		add_mask(-20, "Пропустил ужин у Риты")
		toast("Рита звонила трижды. Ужин остыл.")
		mono("rita_missed")
	# Деб: четверг 22:00–23:30 в «Тики»
	if day == 4 and minute == 23 * 60 + 30 and has("deb_invited") and not has("deb_done"):
		set_flag("deb_missed")
		add_mask(-10, "Не пришёл к Деб в «Тики»")
		toast("Деб: «Спасибо, братец. Очень помог».")
	# Сб — Рэй улетает / итог недели
	if day == 6 and minute == 9 * 60 + 30:
		if has("ray_dead"):
			request_ending(final_ending())
		elif not has("ray_captured"):
			request_ending("flew")
	# Рассвет с мешками в машине
	if minute == 5 * 60 + 30 and bags > 0 and not has("bags_dumped"):
		add_suspicion(30, "Мешки в багажнике на рассвете")
		add_trace("Мешки с останками пролежали в багажнике до утра", 3)
		toast("Солнце встаёт. Мешки всё ещё в багажнике.")

func _on_midnight() -> void:
	var prev := day
	day += 1
	# работа пропущена?
	if prev <= 5 and not has("work_d%d" % prev):
		add_mask(-12, "Прогул")
		add_suspicion(3, "Доакс заметил прогул")
	if not has("ray_dead"):
		add_urge(14.0 * diff_mult("urge"))
	flags.erase("lost_doakes")
	flags.erase("doakes_seen_today")
	if urge >= 100.0 and not has("ray_dead"):
		request_ending("relapse")

func fminute() -> float:
	return float(minute) + _acc

func time_str() -> String:
	return "%02d:%02d" % [minute / 60, minute % 60]

func day_str() -> String:
	return "%s, %s" % [DAY_NAMES[clampi(day, 1, 6)], time_str()]

func in_range(a: int, b: int) -> bool:
	## минута в [a, b) с переходом через полночь, если b > 1440
	if b <= 1440:
		return minute >= a and minute < b
	return minute >= a or minute < b - 1440

func night_factor() -> float:
	## 0 днём, 1 ночью
	var m := float(minute)
	if m < 300: return 1.0
	if m < 420: return 1.0 - (m - 300) / 120.0
	if m < 1110: return 0.0
	if m < 1230: return (m - 1110) / 120.0
	return 1.0

func is_night() -> bool:
	return night_factor() > 0.5

func sleep() -> String:
	## возвращает текст-итог сна
	if minute >= 6 * 60 and minute < 18 * 60:
		return ""
	if minute >= 18 * 60:
		advance(1440 - minute)  # до полуночи (сработает полночь)
	var target := 7 * 60 + 30
	if minute < target:
		advance(target - minute)
	suspicion = max(0.0, suspicion - 4.0)
	changed.emit()
	return "ok"

# ------------------------------------------------------------------ флаги и шкалы
func has(f: String) -> bool:
	return flags.has(f)

func set_flag(f: String, v = true) -> void:
	flags[f] = v
	changed.emit()

func clear_flag(f: String) -> void:
	flags.erase(f)
	changed.emit()

func add_suspicion(v: float, reason := "") -> void:
	if v > 0:
		v *= diff_mult("susp")
	var before := suspicion
	suspicion = clampf(suspicion + v, 0, 100)
	for th in [30.0, 50.0, 75.0]:
		if before < th and suspicion >= th:
			AudioMan.danger()
			toast("Подозрение перевалило за %d. Доакс дышит в затылок." % int(th) if th >= 50 else "Подозрение растёт. Кто-то начинает присматриваться.")
			break
	if v >= 8 and reason != "":
		toast("Подозрение +%d: %s" % [int(v), reason])
	changed.emit()
	if suspicion >= 100:
		request_ending("doakes")

func add_mask(v: float, reason := "") -> void:
	mask = clampf(mask + v, 0, 100)
	if abs(v) >= 8 and reason != "":
		toast("Маска %s%d: %s" % ["+" if v > 0 else "", int(v), reason])
	changed.emit()
	if mask <= 0:
		request_ending("mask")

func add_urge(v: float) -> void:
	urge = clampf(urge + v, 0, 100)
	changed.emit()

func toast(t: String) -> void:
	toast_requested.emit(t)

func mono(key: String, force := false) -> void:
	if seen_mono.has(key) and not force:
		return
	seen_mono[key] = true
	var line = Data.MONO.get(key, key)
	if line is Array:
		line = line[randi() % line.size()]
	# мысли-«знакомства» с локацией помечаем: при смене карты они устаревают
	mono_requested.emit(str(line), "dexter_loc" if key.ends_with("_first") else "dexter")

func harry(text: String) -> void:
	mono_requested.emit(text, "harry")

# ------------------------------------------------------------------ улики и следы
func add_clue(id: String) -> void:
	for c in clues:
		if c.id == id:
			return
	var d: Dictionary = Data.CLUES[id]
	clues.append({"id": id, "title": d.title, "text": d.text, "proof": d.get("proof", false)})
	toast("Улика: " + d.title)
	AudioMan.sfx("camera")
	changed.emit()

func has_clue(id: String) -> bool:
	for c in clues:
		if c.id == id:
			return true
	return false

func proof_count() -> int:
	var n := 0
	for c in clues:
		if c.proof:
			n += 1
	return n

func add_trace(text: String, sev := 1) -> void:
	for t in traces:
		if t.text == text:
			return
	traces.append({"text": text, "sev": sev, "day": day})

func wrap_count() -> int:
	return wraps.size()

func wrap_quality() -> float:
	if wraps.is_empty(): return 0.0
	var s := 0.0
	for k in wraps: s += 1.0 if typeof(wraps[k]) == TYPE_BOOL else float(wraps[k])
	return s / wraps.size()

func room_ready() -> bool:
	return wraps.size() >= 6

func learn_schedule(mode: String) -> void:
	var txt: String = Data.SCHEDULE_TEXT.get(mode, "")
	if txt == "" or schedule_known.has(mode):
		return
	schedule_known[mode] = txt
	toast("Распорядок Рэя: " + txt)

func final_ending() -> String:
	if code_marks < 3:
		return "harry"
	if has("bag_surfaced") and (has("fisher_saw") or suspicion >= 40):
		return "sea"
	var heavy := 0
	for t in traces:
		if int(t.sev) >= 3: heavy += 1
	var limit := 7 if has("rita_alibi") else 6
	if suspicion >= 50 or heavy >= 2 or traces.size() >= limit:
		return "dirty"
	return "clean"

func news_extra() -> Array:
	## «Криминальная хроника»: газета реагирует на то, что ты наделал вчера
	var e: Array = []
	for t in traces:
		var tx := str(t.text)
		if tx.begins_with("Патруль ночью нашёл"): e.append("Патруль задержал ночью мужчину с «набором для пикника»: плёнка и стяжки. Отпущен — оказался сотрудником полиции.")
		elif tx.begins_with("Бездомный проснулся"): e.append("Бездомный уверяет, что ночью его «укололи». Полиция списывает на алкоголь.")
		elif tx.begins_with("Рыбаки нашли"): e.append("У Ки-Бискейн выловлен мешок с останками. Полиция не исключает серию.")
		elif tx.begins_with("Рэй выгнал"): e.append("Владелец мойки Кастильо жалуется на «копов, которые не дают жить».")
		elif tx.begins_with("Дочь Риты"): e.append("Школа Корал-Вэй: дети рисуют акул. Психолог: «Это нормально».")
	if has("ray_alert") and not has("ray_dead"): e.append("Р. Кастильо заявил о слежке: «Кто-то ходит за мной по ночам».")
	if has("lost_doakes"): e.append("Сержант Доакс получил выговор за «самовольную ночную слежку».")
	return e.slice(0, 2)

func epilogue() -> Array:
	## короткие строки «что было потом» — по флагам недели
	var e: Array = []
	if has("ray_broke"): e.append("Рэй признался сам. Последнее, что он сказал в жизни, было правдой.")
	if has("bag_surfaced"): e.append("Через неделю рыбаки вытащили из воды чёрный мешок. «Майами Курьер» пишет о «новом мяснике».")
	if has("fisher_saw"): e.append("Старый рыбак рассказал в баре про лодку без огней. Бармен запомнил.")
	if has("rita_alibi"): e.append("Рита говорит всем, что в среду ты был у неё до полуночи. Она в это верит.")
	if has("doakes_intel"): e.append("Деб так и не узнала, что её проболтанное «склад улик» спасло тебе пятницу.")
	if has("archive_logged"): e.append("Лагуэрта подписала журнал архива, не читая. Доакс прочтёт.")
	if has("lost_doakes"): e.append("Доакс до сих пор не понимает, куда ты исчез в тот вечер.")
	for t in traces:
		if str(t.text).begins_with("Рэй расцарапал"):
			e.append("Царапины на запястье зажили за неделю. Масука спросил, не завёл ли ты кота."); break
	if has("squatter_gone"): e.append("Бездомный из заброшки больше там не ночует.")
	if has("deb_heard"): e.append("Деб иногда смотрит на тебя слишком долго. Про ту пятницу в марине она так и не спросила. Пока.")
	elif has("deb_away") and has("deb_marina"): e.append("Деб до сих пор вспоминает, как ты увёл её из марины «в самый разгар расследования».")
	return e

func next_steps() -> Array:
	var s: Array = []
	if has("ray_dead"):
		if bags > 0 and not has("bags_dumped"): s.append("Мешки — на лодку в марине и к Гольфстриму до рассвета")
		else: s.append("Домой, спать. Неделя окончена")
		return s
	if not has("has_kit"): s.append("Забери набор из шкафа дома (спальня)")
	if day <= 5 and not has("work_d%d" % day) and minute < 17 * 60: s.append("Работа: «Майами Метро» до 11:00")
	if not has_clue("case_file"): s.append("Архив в лаборатории: поиск «Кастильо» (не больше 4 запросов)")
	if urge >= 70 and not has("slides_d%d" % day): s.append("Пассажир беснуется: стёкла дома его успокоят")
	if day == 3 and has("rita_invited") and not has("rita_done") and minute < 21 * 60 + 30: s.append("Ужин у Риты в 19:30")
	if day == 4 and has("deb_invited") and not has("deb_done") and minute < 23 * 60 + 30: s.append("Деб ждёт в «Тики» в 22:00")
	if proof_count() < 2:
		if not schedule_known.has("booth"): s.append("Где Рэй вечерами? Бармен «Тики», архив или мойка")
		if not has_clue("ring") or not has("has_sample"): s.append("Обыщи дом Рэя, пока он на мойке (09–18): шкаф, багажник в гараже")
		if has("has_sample") and not has_clue("trunk_blood"): s.append("Проверь образец на анализаторе в лаборатории")
		if not has_clue("confession") and not has("eaves_fail_d%d" % day): s.append("Подслушай Рэя в «Тики» (вт/чт, кабинка у окна)")
	if not room_ready(): s.append("Подготовь заброшку: плёнка %d/6" % wrap_count())
	elif has_clue("photo_elena") and not has("photos_up"): s.append("Повесь фото Элены в заброшке")
	if proof_count() >= 2 and room_ready():
		s.append("Возьми Рэя: вт/чт ~23:30 на пути из бара (вдоль парка), пт ночью в марине или ночью дома")
		s.append("На столе лови его на лжи")
	if day >= 3 and day <= 5 and not (day == 5 and has("doakes_intel")) and not has("lost_doakes"):
		s.append("Вечером хвост Доакса: задний выход «Тики», толпа, стены")
	if s.is_empty(): s.append("Следи за Рэем")
	return s

func request_ending(id: String) -> void:
	if ending_fired:
		return
	ending_fired = true
	ending_requested.emit(id)

# ------------------------------------------------------------------ расписание Рэя
func ray_drugged() -> bool:
	return has("ray_drugged_d%d" % day) or (has("ray_drugged_d%d" % (day - 1)) and minute < 7 * 60)

func ray_state() -> Dictionary:
	if has("ray_dead"):
		return {"map": "none", "mode": "dead"}
	if has("ray_captured"):
		return {"map": "none", "mode": "captured"}
	var d := day
	var m := minute
	var alert := has("ray_alert")
	if d >= 6:
		if m < 7 * 60: return {"map": "rayhouse", "mode": "sleep"}
		if m < 9 * 60 + 30: return {"map": "rayhouse", "mode": "packing"}
		return {"map": "none", "mode": "gone"}
	if m < 7 * 60:
		return {"map": "rayhouse", "mode": "sleep"}
	if m < 8 * 60 + 30:
		return {"map": "rayhouse", "mode": "kitchen"}
	if m < 9 * 60:
		return {"map": "city", "mode": "walk", "path": "ray_home_work", "t": (m - 510) / 30.0}
	if m < 18 * 60:
		return {"map": "carwash", "mode": "work"}
	if d == 1 and not alert:
		if m < 21 * 60: return {"map": "carwash", "mode": "office_late"}
		if m < 21 * 60 + 30: return {"map": "city", "mode": "walk", "path": "ray_work_home", "t": (m - 1260) / 30.0}
	elif m < 18 * 60 + 30:
		return {"map": "city", "mode": "walk", "path": "ray_work_home", "t": (m - 1080) / 30.0}
	if has("ray_lured") and not alert:
		var lt := int(flags["ray_lured"])
		var now := d * 1440 + m
		if now >= lt and now < lt + 20: return {"map": "city", "mode": "walk", "path": "ray_home_marina", "t": (now - lt) / 20.0}
		if now >= lt + 20 and now < lt + 55: return {"map": "city", "mode": "boat"}
		if now >= lt + 55 and now < lt + 75: return {"map": "city", "mode": "walk", "path": "ray_marina_home", "t": (now - lt - 55) / 20.0}
	if (d == 2 or d == 4) and has("ray_drugged_d%d" % d):
		if m >= 22 * 60 + 30 and m < 22 * 60 + 55: return {"map": "city", "mode": "walk", "path": "ray_bar_home", "t": (m - 1350) / 25.0}
		if m >= 22 * 60 + 55: return {"map": "rayhouse", "mode": "sleep"}
	if (d == 2 or d == 4) and not alert:
		if m >= 21 * 60 and m < 21 * 60 + 20: return {"map": "city", "mode": "walk", "path": "ray_home_bar", "t": (m - 1260) / 20.0}
		if m >= 21 * 60 + 20 and m < 23 * 60 + 30: return {"map": "bar", "mode": "booth"}
		if m >= 23 * 60 + 30 and m < 23 * 60 + 55: return {"map": "city", "mode": "walk", "path": "ray_bar_home", "t": (m - 1410) / 25.0}
	if d == 5 and not alert:
		if m >= 20 * 60 and m < 20 * 60 + 20: return {"map": "city", "mode": "walk", "path": "ray_home_marina", "t": (m - 1200) / 20.0}
		if m >= 20 * 60 + 20 and m < 23 * 60: return {"map": "city", "mode": "boat"}
		if m >= 23 * 60 and m < 23 * 60 + 20: return {"map": "city", "mode": "walk", "path": "ray_marina_home", "t": (m - 1380) / 20.0}
	if m < 23 * 60 + 40:
		return {"map": "rayhouse", "mode": "sofa"}
	return {"map": "rayhouse", "mode": "sleep"}

func doakes_active() -> bool:
	if day == 5 and has("doakes_intel"): return false
	if has("doakes_busy_d%d" % day): return false
	return day >= 3 and day <= 5 and minute >= 18 * 60 and minute < 23 * 60 and not has("lost_doakes") and not has("ray_dead")

func squatter_present() -> bool:
	return (day == 3 or day == 4) and (minute >= 22 * 60) or ((day == 4 or day == 5) and minute < 4 * 60)

func building_open(map_id: String) -> bool:
	match map_id:
		"carwash":
			var s := ray_state()
			return (minute >= 8 * 60 and minute < 18 * 60 and day <= 5) or s.mode == "office_late"
		"rayhouse":
			return false
		_:
			return true

# ------------------------------------------------------------------ сохранение
func save_game() -> void:
	var d := {
		"v": VERSION, "difficulty": difficulty, "day": day, "minute": minute, "suspicion": suspicion, "urge": urge,
		"mask": mask, "code_marks": code_marks, "flags": flags, "clues": clues, "traces": traces,
		"seen_mono": seen_mono, "schedule_known": schedule_known, "wraps": wraps, "bags": bags, "map": current_map,
	}
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))

func has_save() -> bool:
	return FileAccess.file_exists("user://save.json")

func load_game() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open("user://save.json", FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return false
	difficulty = int(d.difficulty); day = int(d.day); minute = int(d.minute)
	suspicion = float(d.suspicion); urge = float(d.urge); mask = float(d.mask); code_marks = int(d.code_marks)
	flags = d.flags; clues = d.clues; traces = d.traces; seen_mono = d.seen_mono
	schedule_known = d.schedule_known; wraps = d.wraps; bags = int(d.bags); current_map = str(d.get("map", "apt"))
	ending_fired = false; time_paused = false
	changed.emit()
	return true

func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))

func endings_found() -> Dictionary:
	if not FileAccess.file_exists("user://endings.json"):
		return {}
	var d = JSON.parse_string(FileAccess.open("user://endings.json", FileAccess.READ).get_as_text())
	return d if typeof(d) == TYPE_DICTIONARY else {}

func mark_ending(id: String) -> void:
	var d := endings_found()
	d[id] = true
	var f := FileAccess.open("user://endings.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))

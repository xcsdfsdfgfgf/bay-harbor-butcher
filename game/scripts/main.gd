extends Node
## Главный узел: экраны, переходы, мини-игры, сюжетные события.

const WorldScript := preload("res://scripts/world.gd")
const DialogueScript := preload("res://scripts/dialogue.gd")
const HudScript := preload("res://scripts/hud.gd")
const MG := {
	"spatter": preload("res://scripts/mg_spatter.gd"),
	"bloodtype": preload("res://scripts/mg_bloodtype.gd"),
	"lockpick": preload("res://scripts/mg_lockpick.gd"),
	"struggle": preload("res://scripts/mg_struggle.gd"),
	"ritual": preload("res://scripts/mg_ritual.gd"),
	"boat": preload("res://scripts/mg_boat.gd"),
}
const WORK_TASK := {1: "spatter", 2: "spatter", 3: "typing", 4: "spatter", 5: "typing"}

var world_holder: Node2D
var world = null
var ui_layer: CanvasLayer
var hud
var overlay: CanvasLayer
var fade: ColorRect
var overlays := 0
var in_game := false
var busy := false

func _ready() -> void:
	get_tree().root.theme = UI.make_theme()
	RenderingServer.set_default_clear_color(Color("15172a"))
	world_holder = Node2D.new(); add_child(world_holder)
	ui_layer = CanvasLayer.new(); ui_layer.layer = 10; add_child(ui_layer)
	overlay = CanvasLayer.new(); overlay.layer = 20; add_child(overlay)
	var fl := CanvasLayer.new(); fl.layer = 30; add_child(fl)
	fade = ColorRect.new(); fade.color = Color(0, 0, 0, 0); UI.full(fade); fade.mouse_filter = Control.MOUSE_FILTER_IGNORE; fl.add_child(fade)
	Game.ending_requested.connect(_on_ending)
	show_title()
	for test in ["autotest", "flowtest", "menutest"]:
		if ("--" + test) in OS.get_cmdline_user_args():
			var t = load("res://scripts/%s.gd" % test).new()
			t.main = self
			add_child(t)

# ================================================================ общие механизмы
func _fade_to(a: float, t := 0.3) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", a, t)
	await tw.finished

func push_overlay(c: Control) -> void:
	overlays += 1
	overlay.add_child(c)
	if world: world.set_active(false)
	Game.time_paused = true

func pop_overlay(c: Control) -> void:
	overlays = max(0, overlays - 1)
	if is_instance_valid(c): c.queue_free()
	if overlays == 0:
		Game.time_paused = false
		if world and not Game.ending_fired: world.set_active(true)

func open_dialog(id: String, cb: Callable) -> void:
	var d = DialogueScript.new()
	d.setup(id)
	overlays += 1
	if world: world.set_active(false)
	Game.time_paused = true
	overlay.add_child(d)
	d.finished.connect(func():
		overlays = max(0, overlays - 1)
		if overlays == 0:
			Game.time_paused = false
			if world and not Game.ending_fired: world.set_active(true)
		if cb.is_valid(): cb.call()
		)

func open_mg(kind: String, params: Dictionary, cb: Callable) -> void:
	var m = MG[kind].new()
	m.params = params
	push_overlay(m)
	m.done.connect(func(res: Dictionary):
		pop_overlay(m)
		if cb.is_valid(): cb.call(res)
		)

func confirm(text: String, yes: Callable, no := Callable()) -> void:
	var root := Control.new(); UI.full(root)
	root.add_child(UI.dim(0.6))
	var p := UI.panel(); p.position = Vector2(110, 90); p.custom_minimum_size = Vector2(260, 0); root.add_child(p)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 6); p.add_child(v)
	var l := UI.label(text, 9); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(250, 0); v.add_child(l)
	var h := HBoxContainer.new(); h.alignment = BoxContainer.ALIGNMENT_CENTER; h.add_theme_constant_override("separation", 10); v.add_child(h)
	h.add_child(UI.button("Да", func(): pop_overlay(root); yes.call()))
	h.add_child(UI.button("Нет", func():
		pop_overlay(root)
		if no.is_valid(): no.call()
		))
	push_overlay(root)
	(h.get_child(1) as Button).call_deferred("grab_focus")

func card(text: String, sub := "", t := 1.6) -> void:
	## Полноэкранная карточка (смена дня и т.п.)
	var root := Control.new(); UI.full(root)
	var bg := ColorRect.new(); bg.color = Color("0d0f1c"); UI.full(bg); root.add_child(bg)
	var v := VBoxContainer.new(); v.alignment = BoxContainer.ALIGNMENT_CENTER; UI.full(v); root.add_child(v)
	var l := UI.label(text, 20, UI.CREAM, true); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(l)
	if sub != "":
		var s := UI.label(sub, 9, UI.SAND); s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		s.custom_minimum_size = Vector2(400, 0); s.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; v.add_child(s)
	root.modulate.a = 0.0
	push_overlay(root)
	var tw := create_tween()
	tw.tween_property(root, "modulate:a", 1.0, 0.35)
	tw.tween_interval(t)
	tw.tween_property(root, "modulate:a", 0.0, 0.4)
	await tw.finished
	pop_overlay(root)

# ================================================================ карта мира
func change_map(id: String, spawn: String) -> void:
	print("[BHB] карта ", id, " / ", spawn)
	if busy: return
	busy = true
	AudioMan.sfx("door", -8)
	await _fade_to(1.0, 0.22)
	if world:
		world.queue_free()
		world = null
	Game.current_map = id
	Game.clear_flag("ray_alarm_now")
	world = WorldScript.new()
	world.setup(self, id, spawn)
	world_holder.add_child(world)
	if overlays > 0: world.set_active(false)
	_music_for_map()
	await _fade_to(0.0, 0.3)
	busy = false

func _music_for_map() -> void:
	var m := Game.current_map
	if m in ["rayhouse", "abandoned"] or (m == "city" and Game.doakes_active()):
		AudioMan.play_music("tension")
	else:
		AudioMan.play_music("city")

func _unhandled_input(event: InputEvent) -> void:
	if not in_game or overlays > 0 or busy or world == null: return
	if event.is_action_pressed("board"):
		get_viewport().set_input_as_handled(); open_board()
	elif event.is_action_pressed("map"):
		get_viewport().set_input_as_handled(); open_map()
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled(); open_pause()

# ================================================================ титул и старт
func show_title() -> void:
	in_game = false
	if world: world.queue_free(); world = null
	if hud: hud.queue_free(); hud = null
	for c in overlay.get_children(): c.queue_free()
	overlays = 0
	AudioMan.play_music("title")
	var root := Control.new(); UI.full(root)
	var bg := TextureRect.new(); bg.texture = load("res://assets/ui/title_bg.png"); UI.full(bg); bg.stretch_mode = TextureRect.STRETCH_SCALE; root.add_child(bg)
	var t := UI.label("BAY HARBOR BUTCHER", 26, UI.CREAM, true); t.position = Vector2(24, 24)
	t.add_theme_color_override("font_shadow_color", UI.BLOOD); t.add_theme_constant_override("shadow_offset_x", 2); t.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(t)
	var st := UI.label("Часть I. Кодекс  ·  %s" % Game.VERSION, 9, UI.TAN); st.position = Vector2(26, 56); root.add_child(st)
	var v := VBoxContainer.new(); v.position = Vector2(26, 84); v.add_theme_constant_override("separation", 4); v.custom_minimum_size = Vector2(170, 0); root.add_child(v)
	if Game.has_save():
		v.add_child(UI.button("Продолжить", func(): root.queue_free(); _continue()))
	v.add_child(UI.button("Новая игра: «Кодекс»", func(): _difficulty_menu(root)))
	for m in ["Две стороны (Декстер и Доакс)", "Сержант (за Доакса)", "Бесконечный коп"]:
		var b := UI.button(m + " — скоро", func(): pass)
		b.disabled = true; v.add_child(b)
	v.add_child(UI.button("Выход", func(): get_tree().quit()))
	var e := Game.endings_found()
	var el := UI.label("Концовок открыто: %d / %d" % [e.size(), Data.ENDINGS.size()], 8, UI.SAND); el.position = Vector2(26, 228); root.add_child(el)
	var help := UI.label("WASD — ходить · Shift — красться · E — действие · T — ждать · Tab — доска · M — карта · F11 — экран", 7, UI.STONE)
	help.position = Vector2(26, 246); root.add_child(help)
	overlay.add_child(root)
	(v.get_child(0) as Button).call_deferred("grab_focus")

func _difficulty_menu(title_root: Control) -> void:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.7))
	var p := UI.panel(); p.position = Vector2(100, 50); p.custom_minimum_size = Vector2(280, 0); root.add_child(p)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 5); p.add_child(v)
	v.add_child(UI.label("Сложность", 12, UI.CREAM, true))
	var opts := [["Лёгкая", "Свидетели близоруки, Доакс ленив, пассажир терпелив.", 0],
		["Нормальная", "Как задумано.", 1],
		["Хардкор", "Все видят дальше, подозрение растёт быстрее, драки тяжелее.", 2]]
	for o in opts:
		v.add_child(UI.button(o[0], func():
			root.queue_free(); title_root.queue_free(); _new_game(o[2])
			))
		var d := UI.label(o[1], 7, UI.SAND); d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; d.custom_minimum_size = Vector2(270, 0); v.add_child(d)
	v.add_child(UI.button("Назад", func(): root.queue_free()))
	overlay.add_child(root)
	(v.get_child(1) as Button).call_deferred("grab_focus")

func _new_game(diff: int) -> void:
	print("[BHB] новая игра, сложность ", diff)
	Game.delete_save()
	Game.new_game(diff)
	await _intro()
	print("[BHB] интро закончено")
	_start_world("apt", "bed")
	await get_tree().create_timer(0.8).timeout
	Game.mono("apt_first")
	Game.toast("Возьми набор (плёнка, шприцы) у шкафа в спальне.")
	Game.toast("В 09:00 — работа в «Майами Метро».")

func _continue() -> void:
	if Game.load_game():
		_start_world("apt", "bed")
		card(Game.DAY_NAMES[Game.day], Game.time_str())

func _start_world(map: String, spawn: String) -> void:
	in_game = true
	hud = HudScript.new(); ui_layer.add_child(hud)
	change_map(map, spawn)

func _intro() -> void:
	print("[BHB] интро")
	AudioMan.play_music("title")
	var root := Control.new(); UI.full(root)
	var bg := TextureRect.new(); bg.texture = load("res://assets/ui/title_bg.png"); UI.full(bg); root.add_child(bg)
	root.add_child(UI.dim(0.55))
	var l := UI.label("", 11, UI.CREAM); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = Vector2(50, 90); l.size = Vector2(380, 100); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(l)
	var hint := UI.label("E / клик — дальше", 7, UI.STONE); hint.position = Vector2(200, 250); root.add_child(hint)
	overlay.add_child(root)
	for line in Data.INTRO:
		l.text = line
		l.modulate.a = 0.0
		var tw := create_tween(); tw.tween_property(l, "modulate:a", 1.0, 0.6)
		await _wait_press(7.0)
	root.queue_free()

func _wait_press(maxt: float) -> void:
	var t := 0.0
	await get_tree().process_frame
	while t < maxt:
		await get_tree().process_frame
		t += get_process_delta_time()
		if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("confirm") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			await get_tree().create_timer(0.15).timeout
			return

# ================================================================ работа
func lab_arrival() -> void:
	if Game.day > 5 or Game.has("work_d%d" % Game.day) or Game.has("brief_d%d" % Game.day): return
	if Game.minute < 7 * 60 or Game.minute >= 17 * 60: return
	Game.set_flag("brief_d%d" % Game.day)
	var task: String = WORK_TASK[Game.day]
	var after := func():
		Game.toast("Задача дня: " + ("брызги крови — световой стол" if task == "spatter" else "анализ крови — анализатор"))
	if Game.minute > 11 * 60:
		Game.mono("work_late")
		open_dialog("late", func(): open_dialog("work%d" % Game.day, after))
	else:
		open_dialog("work%d" % Game.day, after)

func lab_task(kind: String) -> void:
	if kind == "typing" and Game.has("has_sample") and not Game.has_clue("trunk_blood"):
		var risky: bool = world.npcs.has("masuka")
		open_mg("bloodtype", {"mode": "ray"}, func(res: Dictionary):
			Game.advance(25)
			if res.ok:
				Game.add_clue("trunk_blood")
				Game.mono("ok_sample", true)
				if Game.proof_count() < 2: Game.harry("Одно доказательство — это начало. Нужно ещё.")
				else: Game.harry("Два доказательства. Теперь ты уверен.")
			else:
				Game.toast("Результат смазан. Можно повторить.")
			if risky and randf() < 0.45:
				Game.add_suspicion(6, "Масука заметил неучтённый образец")
				Game.add_trace("Масука видел, как Декстер гонял неучтённый образец крови", 1)
				world.npcs.masuka.say("О, а это что за дело? Ладно-ладно, не моё.", 3.0)
			)
		return
	var task: String = WORK_TASK.get(Game.day, "")
	if Game.day > 5 or not Game.has("brief_d%d" % Game.day):
		Game.toast("Сейчас здесь нечего делать."); return
	if Game.has("work_d%d" % Game.day):
		Game.toast("Работа на сегодня сделана."); return
	if task != kind:
		Game.toast("Сегодня другая задача: " + ("световой стол." if task == "spatter" else "анализатор.")); return
	var params := {"drops": [0, 3, 4, 0, 5, 0][Game.day]} if kind == "spatter" else {"mode": "work"}
	open_mg("spatter" if kind == "spatter" else "bloodtype", params, func(res: Dictionary):
		_complete_work(res.get("score", 0.5) if kind == "spatter" else (1.0 if res.ok else 0.3))
		)

func _complete_work(score: float) -> void:
	Game.set_flag("work_d%d" % Game.day)
	Game.add_mask(4 + int(score * 6), "")
	Game.add_urge(2)
	var verdict := "Лагуэрта довольна." if score > 0.75 else ("Сойдёт." if score > 0.4 else "Масука переделывает за тобой. Неловко.")
	if Game.minute < 17 * 60:
		await card("17:00", "Рабочий день окончен. " + verdict, 1.4)
		Game.advance(17 * 60 - Game.minute)
	else:
		Game.toast(verdict)
	if Game.day == 1:
		Game.toast("Архив (компьютер в лаборатории) открыт для тебя в любое время.")

func open_archive() -> void:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.8))
	var p := UI.panel(Color("0f1420"), UI.TEAL); p.position = Vector2(40, 18); p.custom_minimum_size = Vector2(400, 230); root.add_child(p)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 4); p.add_child(v)
	v.add_child(UI.label("АРХИВ ПОЛИЦИИ МАЙАМИ — ТЕРМИНАЛ", 8, UI.TEAL, true))
	var tx := UI.rich("[font_size=8]" + Data.CASE_FILE.replace("\n", "\n") + "[/font_size]", 8)
	tx.add_theme_font_override("normal_font", UI.font_mono); tx.custom_minimum_size = Vector2(390, 180); v.add_child(tx)
	var b := UI.button("Закрыть (E)", func(): pass)
	v.add_child(b)
	push_overlay(root)
	b.pressed.connect(func():
		pop_overlay(root)
		var first := not Game.has_clue("case_file")
		Game.add_clue("case_file"); Game.add_clue("photo_elena")
		if first:
			Game.mono("case_file", true); Game.advance(15)
			Game.toast("Подсказка из дела: бармен «Тики» — свидетель алиби по вт/чт.")
		)
	b.call_deferred("grab_focus")

# ================================================================ сон / дни
func do_sleep() -> void:
	if Game.minute >= 6 * 60 and Game.minute < 18 * 60:
		Game.mono("too_early", true); return
	if Game.has("ray_dead") and Game.has("bags_dumped"):
		Game.request_ending(Game.final_ending()); return
	var prev_day := Game.day
	world.set_active(false)
	await _fade_to(1.0, 0.5)
	Game.sleep()
	if Game.ending_fired: return
	Game.save_game()
	var sub := ""
	if Game.day == 3: sub = "Сегодня ужин у Риты, 19:30." if Game.has("rita_invited") else ""
	if Game.day == 4: sub = "Деб ждёт в «Тики» в 22:00." if Game.has("deb_invited") else ""
	if Game.day == 5: sub = "Последний день. Рэй улетает завтра утром."
	if Game.day == 6: sub = "Суббота. Рейс Рэя — в 09:30."
	if Game.urge >= 70: sub += ("\n" if sub != "" else "") + "Пассажир не дал выспаться."
	change_map("apt", "bed")
	await card(Game.DAY_NAMES[Game.day], sub, 1.8)
	await _fade_to(0.0, 0.1)
	if prev_day == Game.day: pass

# ================================================================ Рэй: тревога, захват, ритуал, лодка
func ray_alarm() -> void:
	open_dialog("ray_awake", func():
		if Game.has("has_kit"):
			open_struggle(func(ok: bool):
				if ok: world._captured()
				else: world._ray_escape()
				)
		else:
			Game.add_suspicion(20, "Рэй застал тебя без набора")
			world._ray_escape()
		)

func open_struggle(cb: Callable) -> void:
	open_mg("struggle", {}, func(res: Dictionary): cb.call(res.ok))

func open_lockpick(diff: int, cb: Callable) -> void:
	open_mg("lockpick", {"diff": diff}, func(res: Dictionary): cb.call(res.ok, res.get("loud", 0.0)))

func on_captured() -> void:
	world.set_active(false)
	await get_tree().create_timer(1.2).timeout
	if not Game.room_ready():
		Game.harry(Data.HARRY.no_room)
	await card("Багажник", "Рэй спит. Ты везёшь его в заброшенный дом." + ("" if Game.room_ready() else "\nКомната не готова — придётся импровизировать."), 1.6)
	Game.advance(30)
	AudioMan.play_music("ritual")
	open_mg("ritual", {"ready": Game.room_ready(), "photos": Game.has("photos_up")}, _after_ritual)

func _after_ritual(res: Dictionary) -> void:
	if res.get("released", false):
		Game.request_ending("released"); return
	Game.set_flag("ray_dead")
	Game.clear_flag("ray_captured")
	if not res.get("proved", false):
		Game.code_marks = max(0, Game.code_marks - 2)
		Game.harry(Data.HARRY.code_broken)
		Game.add_trace("Убийство без доказательств: кодекс нарушен", 2)
	Game.urge = 5.0
	Game.bags = int(res.get("bags", 4))
	var mess: float = res.get("mess", 0.0)
	if not Game.room_ready():
		Game.add_suspicion(15, "Работа без плёнки")
		Game.add_trace("Кровь Рэя впиталась в пол заброшки (без плёнки)", 3)
	elif mess > 0.45:
		Game.add_trace("Брызги крови за пределами плёнки в заброшке", 2)
	Game.advance(120)
	Game.mono("after_kill", true)
	await card("Мешки", "%d чёрных мешка в багажнике. Марина. До рассвета." % Game.bags, 1.4)
	change_map("city", "boat")

func start_boat() -> void:
	open_mg("boat", {"bags": Game.bags}, func(res: Dictionary):
		Game.advance(int(res.get("minutes", 60)))
		if res.get("spotted", false):
			Game.add_suspicion(30, "Береговая охрана")
			Game.add_trace("Береговая охрана видела лодку Декстера ночью у Гольфстрима", 2)
		if res.get("dumped", false):
			Game.bags = 0
			Game.set_flag("bags_dumped")
			Game.mono("bags_dumped", true)
			Game.toast("Иди домой и ложись спать — неделя закончится.")
		)

func open_travel() -> void:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.6))
	var p := UI.panel(); p.position = Vector2(150, 40); p.custom_minimum_size = Vector2(180, 0); root.add_child(p)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 3); p.add_child(v)
	v.add_child(UI.label("Куда ехать? (15 мин)", 10, UI.CREAM, true))
	var dests := [["Домой", "apt"], ["«Майами Метро»", "metro"], ["Мойка Кастильо", "carwash"], ["Дом Рэя", "rayhouse"],
		["Бар «Тики»", "bar"], ["Заброшенный дом", "abandoned"], ["Марина", "boat"], ["Дом Риты", "rita"]]
	for d in dests:
		v.add_child(UI.button(d[0], func():
			pop_overlay(root)
			AudioMan.sfx("engine", -6)
			Game.advance(15)
			if world.npcs.has("doakes_tail"): Game.set_flag("lost_doakes")
			change_map("city", d[1])
			))
	v.add_child(UI.button("Отмена", func(): pop_overlay(root)))
	push_overlay(root)
	(v.get_child(1) as Button).call_deferred("grab_focus")

# ================================================================ доска / карта / пауза
func open_board() -> void:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.85))
	var bg := ColorRect.new(); bg.color = Color("3a2a22"); bg.position = Vector2(14, 10); bg.size = Vector2(452, 250); root.add_child(bg)
	var cork := ColorRect.new(); cork.color = Color("6c4f40"); cork.position = Vector2(18, 14); cork.size = Vector2(444, 242); root.add_child(cork)
	var title := UI.label("ДОСКА — Рэй Кастильо", 11, UI.CREAM, true); title.position = Vector2(26, 18); root.add_child(title)
	# фото Рэя
	var ph := TextureRect.new(); ph.texture = UI.portrait("ray"); ph.position = Vector2(28, 38); ph.size = Vector2(48, 48); root.add_child(ph)
	var info := UI.label("41 год. Владелец мойки.\nОправдан по делу жены.\nУлетает: Сб 09:30.", 7, UI.CREAM); info.position = Vector2(82, 40); root.add_child(info)
	# доказательства
	var pr := UI.label("Доказательства: %d (нужно 2)  %s" % [Game.proof_count(), "— кодекс доволен" if Game.proof_count() >= 2 else ""], 8, UI.YELLOW if Game.proof_count() >= 2 else UI.CREAM, true)
	pr.position = Vector2(28, 92); root.add_child(pr)
	var sc := ScrollContainer.new(); sc.position = Vector2(28, 106); sc.size = Vector2(206, 146); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; root.add_child(sc)
	var cl := VBoxContainer.new(); cl.custom_minimum_size = Vector2(196, 0); cl.add_theme_constant_override("separation", 2); sc.add_child(cl)
	if Game.clues.is_empty():
		cl.add_child(UI.label("Пока пусто. Начни с архива в лаборатории.", 7, UI.SAND))
	for c in Game.clues:
		var n := UI.panel(Color("efe7ce"), UI.BLOOD if c.proof else UI.STONE)
		var l := UI.label(("ДОКАЗАТЕЛЬСТВО: " if c.proof else "") + c.title + " — " + c.text, 6, UI.INK)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(186, 0); n.add_child(l); cl.add_child(n)
	# распорядок
	var sx := 240
	var sl := UI.label("Распорядок (что видел сам):", 8, UI.CREAM, true); sl.position = Vector2(sx, 40); root.add_child(sl)
	var sv := VBoxContainer.new(); sv.position = Vector2(sx, 54); sv.custom_minimum_size = Vector2(214, 0); sv.add_theme_constant_override("separation", 1); root.add_child(sv)
	if Game.schedule_known.is_empty():
		sv.add_child(UI.label("— неизвестно. Следи за ним.", 7, UI.SAND))
	for k in Game.schedule_known:
		var l2 := UI.label("• " + Game.schedule_known[k], 7, UI.CREAM); l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l2.custom_minimum_size = Vector2(210, 0); sv.add_child(l2)
	var prep := UI.label("Подготовка:", 8, UI.CREAM, true); prep.position = Vector2(sx, 150); root.add_child(prep)
	var pv := VBoxContainer.new(); pv.position = Vector2(sx, 164); pv.add_theme_constant_override("separation", 1); root.add_child(pv)
	pv.add_child(UI.label(("+" if Game.has("has_kit") else "-") + " Набор (шприцы, плёнка) — дома", 7))
	pv.add_child(UI.label(("+" if Game.room_ready() else "-") + " Комната в заброшке: плёнка %d/6" % Game.wrap_count(), 7))
	pv.add_child(UI.label(("+" if Game.has("photos_up") else "-") + " Фото Элены на стене", 7))
	pv.add_child(UI.label(("+" if Game.has("has_sample") else "-") + " Образец из багажника" + (" (проверен)" if Game.has_clue("trunk_blood") else ""), 7))
	var ev := UI.label("На неделе: Ср 19:30 — ужин у Риты" + (" +" if Game.has("rita_done") else "") + ("\nЧт 22:00 — Деб в «Тики»" + (" +" if Game.has("deb_done") else "") if Game.has("deb_invited") else ""), 7, UI.SAND)
	ev.position = Vector2(sx, 220); root.add_child(ev)
	var close := UI.button("Закрыть (Tab)", func(): pass); close.position = Vector2(370, 232); root.add_child(close)
	push_overlay(root)
	close.pressed.connect(func(): pop_overlay(root))
	_close_on(root, ["board", "pause"])

func _close_on(root: Control, actions: Array) -> void:
	var listener := _KeyListener.new()
	listener.actions = actions
	listener.on_close = func(): pop_overlay(root)
	root.add_child(listener)

class _KeyListener extends Node:
	var actions: Array = []
	var on_close: Callable
	func _unhandled_input(event: InputEvent) -> void:
		for a in actions:
			if event.is_action_pressed(a):
				get_viewport().set_input_as_handled()
				on_close.call()
				return

func open_map() -> void:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.85))
	var tex := TextureRect.new(); tex.texture = load("res://assets/maps/city_mini.png"); tex.position = Vector2(40, 8); tex.size = Vector2(400, 256)
	tex.stretch_mode = TextureRect.STRETCH_SCALE; root.add_child(tex)
	var marks := [["Дом", 200, 600], ["Метро", 676, 290], ["Мойка", 1132, 290], ["Заброшка", 1372, 290], ["Рита", 122, 286],
		["«Тики»", 630, 600], ["Парк", 1020, 480], ["Дом Рэя", 1350, 600], ["Марина", 1400, 760]]
	for m in marks:
		var l := UI.label(m[0], 7, UI.CREAM, true)
		l.add_theme_color_override("font_outline_color", UI.INK); l.add_theme_constant_override("outline_size", 3)
		l.position = Vector2(40 + m[1] / 4.0 - 10, 8 + m[2] / 4.0 - 10); root.add_child(l)
	if Game.current_map == "city" and world:
		var dot := ColorRect.new(); dot.color = UI.BLOOD; dot.size = Vector2(4, 4)
		dot.position = Vector2(40, 8) + world.player.position / 4.0 - Vector2(2, 2); root.add_child(dot)
		var tw := dot.create_tween().set_loops(); tw.tween_property(dot, "modulate:a", 0.2, 0.4); tw.tween_property(dot, "modulate:a", 1.0, 0.4)
	var hint := UI.label("Красная точка — ты. Машина Декстера стоит у дома (быстрая поездка).  M — закрыть", 7, UI.SAND); hint.position = Vector2(44, 258); root.add_child(hint)
	push_overlay(root)
	_close_on(root, ["map", "pause"])

func open_pause() -> void:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.75))
	var p := UI.panel(); p.position = Vector2(150, 50); p.custom_minimum_size = Vector2(180, 0); root.add_child(p)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 4); p.add_child(v)
	v.add_child(UI.label("Пауза", 12, UI.CREAM, true))
	v.add_child(UI.button("Продолжить", func(): pop_overlay(root)))
	v.add_child(UI.button("Выйти в меню", func():
		pop_overlay(root)
		show_title()
		))
	var info := UI.label("Сохранение — когда ложишься спать.\nShift — красться (тихо, видны конусы зрения)\nT — ждать (×12)\nTab — доска, M — карта", 7, UI.SAND)
	v.add_child(info)
	push_overlay(root)
	(v.get_child(1) as Button).call_deferred("grab_focus")
	_close_on(root, ["pause"])

# ================================================================ концовки
func _on_ending(id: String) -> void:
	await get_tree().process_frame
	fade.color.a = 0.0
	busy = false
	if world: world.set_active(false)
	Game.time_paused = true
	Game.mark_ending(id)
	Game.delete_save()
	AudioMan.play_music("ritual" if id in ["harry", "relapse", "doakes"] else "title")
	var e: Dictionary = Data.ENDINGS[id]
	var root := Control.new(); UI.full(root)
	var bg := ColorRect.new(); bg.color = Color("0b0c16"); UI.full(bg); root.add_child(bg)
	var t := UI.label(e.title, 20, UI.BLOOD if id in ["doakes", "harry", "relapse", "mask"] else UI.CREAM, true); t.position = Vector2(30, 16); root.add_child(t)
	var tx := UI.label(e.text, 8, UI.CREAM); tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; tx.position = Vector2(30, 46); tx.size = Vector2(250, 150); root.add_child(tx)
	var hp := HBoxContainer.new(); hp.position = Vector2(30, 176); hp.add_theme_constant_override("separation", 6); root.add_child(hp)
	var pt := TextureRect.new(); pt.texture = UI.portrait("harry"); pt.custom_minimum_size = Vector2(32, 32); pt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; hp.add_child(pt)
	var hl := UI.label("Гарри: " + e.harry, 7, Color("aab4d8")); hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; hl.custom_minimum_size = Vector2(210, 0); hp.add_child(hl)
	var st := UI.label("Итоги недели", 9, UI.TAN, true); st.position = Vector2(300, 46); root.add_child(st)
	var s := "Доказательств: %d\nПодозрение: %d\nМаска: %d\nКодекс: %d/3\n\nСледы, которые ты оставил:\n" % [Game.proof_count(), int(Game.suspicion), int(Game.mask), Game.code_marks]
	if Game.traces.is_empty(): s += "— ни одного. Призрак.\n"
	for tr in Game.traces: s += "• " + tr.text + "\n"
	s += "\n(Эти следы найдёт Доакс в части «Сержант».)"
	var sl := UI.label(s, 7, UI.CREAM); sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; sl.position = Vector2(300, 60); sl.size = Vector2(168, 180); root.add_child(sl)
	var ef := Game.endings_found()
	var el := UI.label("Концовок открыто: %d / %d" % [ef.size(), Data.ENDINGS.size()], 8, UI.SAND); el.position = Vector2(30, 222); root.add_child(el)
	var b := UI.button("В главное меню", func(): show_title()); b.position = Vector2(30, 238); root.add_child(b)
	root.modulate.a = 0
	for c in overlay.get_children(): c.queue_free()
	overlays = 0
	overlay.add_child(root)
	if hud: hud.visible = false
	create_tween().tween_property(root, "modulate:a", 1.0, 1.2)
	b.call_deferred("grab_focus")

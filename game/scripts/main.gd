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
	"search": preload("res://scripts/mg_search.gd"),
	"eaves": preload("res://scripts/mg_eaves.gd"),
	"archive": preload("res://scripts/mg_archive.gd"),
	"wrap": preload("res://scripts/mg_wrap.gd"),
	"dinner": preload("res://scripts/mg_dinner.gd"),
	"debnight": preload("res://scripts/mg_debnight.gd"),
	"probe": preload("res://scripts/mg_probe.gd"),
	"stop": preload("res://scripts/mg_stop.gd"),
	"drug": preload("res://scripts/mg_drug.gd"),
	"encounter": preload("res://scripts/mg_encounter.gd"),
	"doakes": preload("res://scripts/mg_doakes.gd"),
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
	# «диафрагма»: смена карты — круг сжимается к Декстеру и раскрывается от него (альфа цвета = степень закрытия)
	var ish := Shader.new()
	ish.code = "shader_type canvas_item;\nuniform vec2 center = vec2(0.5);\nuniform float aspect = 1.777;\nuniform bool iris = true;\nvoid fragment(){ float p = COLOR.a; if (!iris) { COLOR = vec4(0.0,0.0,0.0,p); } else { vec2 d = (UV - center) * vec2(aspect, 1.0); float r = (1.0 - p) * 2.2; float a = p >= 0.999 ? 1.0 : (p <= 0.001 ? 0.0 : smoothstep(r - 0.015, r, length(d))); COLOR = vec4(0.03,0.03,0.06,a); } }"
	var imat := ShaderMaterial.new(); imat.shader = ish
	fade.material = imat
	Game.ending_requested.connect(_on_ending)
	show_title()
	for test in ["autotest", "flowtest", "menutest"]:
		if ("--" + test) in OS.get_cmdline_user_args():
			var t = load("res://scripts/%s.gd" % test).new()
			t.main = self
			add_child(t)

# ================================================================ общие механизмы
func _iris_center() -> void:
	## центр диафрагмы — Декстер на экране; «лёгкие эффекты» — обычное затемнение
	var m := fade.material as ShaderMaterial
	if m == null: return
	m.set_shader_parameter("iris", not AudioMan.fx_low)
	var vs := get_viewport().get_visible_rect().size
	m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	var c := Vector2(0.5, 0.5)
	if world and is_instance_valid(world) and world.player:
		var sp: Vector2 = world.player.get_global_transform_with_canvas().origin
		c = Vector2(clampf(sp.x / vs.x, 0.1, 0.9), clampf((sp.y - 8.0) / vs.y, 0.1, 0.9))
	m.set_shader_parameter("center", c)

func _fade_to(a: float, t := 0.3) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", a, t)
	await tw.finished

func push_overlay(c: Control) -> void:
	overlays += 1
	AudioMan.ui_open()
	overlay.add_child(c)
	if world: world.set_active(false)
	Game.time_paused = true

func pop_overlay(c: Control) -> void:
	overlays = max(0, overlays - 1)
	if is_instance_valid(c):
		AudioMan.ui_close()
		c.queue_free()
	if overlays == 0:
		Game.time_paused = false
		if world and not Game.ending_fired:
			world.set_active(true)
			_music_for_map()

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
	_iris_center()
	AudioMan.sfx("iris_close", -9)
	await _fade_to(1.0, 0.32)
	if world:
		world.queue_free()
		world = null
	Game.current_map = id
	if hud: hud.drop_location_monos()
	Game.clear_flag("ray_alarm_now")
	world = WorldScript.new()
	world.setup(self, id, spawn)
	world_holder.add_child(world)
	if overlays > 0: world.set_active(false)
	_music_for_map()
	await get_tree().process_frame
	_iris_center()
	AudioMan.sfx("iris_open", -10)
	await _fade_to(0.0, 0.4)
	busy = false

func _music_for_map() -> void:
	var m := Game.current_map
	var tod := "night" if Game.is_night() else "day"
	if m in ["rayhouse", "abandoned"] or (m == "city" and Game.doakes_active() and world and world.npcs.has("doakes_tail")):
		AudioMan.play_music("tension")
	elif m == "bar":
		AudioMan.play_music("bar")
	else:
		AudioMan.play_music(tod)
	match m:
		"city":
			var near_sea: bool = world != null and world.player != null and world.player.position.y > 680
			if near_sea: AudioMan.play_ambience("amb_waves" if Game.is_night() else "amb_beach")
			else: AudioMan.play_ambience("amb_night" if Game.is_night() else "amb_day")
		"bar": AudioMan.play_ambience("amb_bar")
		"abandoned": AudioMan.play_ambience("amb_abandoned")
		"lab": AudioMan.play_ambience("amb_lab")
		"carwash": AudioMan.play_ambience("amb_carwash" if Game.ray_state().mode == "work" else "amb_room")
		"apt", "rayhouse": AudioMan.play_ambience("amb_house")
		_: AudioMan.play_ambience("amb_room")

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
	AudioMan.play_ambience("")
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
	var el := UI.label("Концовок открыто: %d / %d" % [e.size(), Data.ENDINGS.size()], 8, UI.SAND); el.position = Vector2(26, 222); root.add_child(el)
	var cr := UI.label("Музыка: Kevin MacLeod (incompetech.com), CC BY 4.0 · Озвучка: Piper TTS · Тайлы: Gallet City (CC0)", 6, UI.STONE)
	cr.position = Vector2(26, 238); root.add_child(cr)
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
		var vl := AudioMan.voice("dexter", line)
		await _wait_press(maxf(vl + 1.5, 4.0 + line.length() * 0.06))
		AudioMan.stop_voice()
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
	var params := {"drops": [0, 3, 4, 0, 6, 0][Game.day], "sources": [1, 1, 1, 1, 2, 1][Game.day]} if kind == "spatter" else {"mode": "work"}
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
	open_mg("archive", {}, func(res: Dictionary):
		var first := not Game.has_clue("case_file")
		for c in res.get("clues", []): Game.add_clue(c)
		for l in res.get("learn", []): Game.learn_schedule(l)
		Game.advance(5 + 3 * int(res.get("queries", 0)))
		if first and Game.has_clue("case_file"):
			Game.mono("case_file", true)
		if res.get("doakes_note", false):
			Game.mono("doakes_note", true)
		if int(res.get("queries", 0)) > 4 and not Game.has("archive_logged"):
			Game.set_flag("archive_logged")
			Game.add_suspicion(4, "Журнал архива")
			Game.add_trace("В журнале архива — серия запросов Моргана по закрытому делу Кастильо", 1)
		if not Game.has_clue("case_file"):
			Game.toast("Дело Кастильо так и не открыто. Попробуй поиск по фамилии.")
		)

func show_note(text: String, kind := "newspaper") -> void:
	var root := Screens.newspaper(text)
	push_overlay(root)
	AudioMan.sfx("paper", -6)
	_close_on(root, ["interact", "pause"])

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
	var cal := Screens.calendar(Game.day, sub)
	cal.modulate.a = 0.0
	push_overlay(cal)
	var tw := create_tween(); tw.tween_property(cal, "modulate:a", 1.0, 0.4); tw.tween_interval(2.4); tw.tween_property(cal, "modulate:a", 0.0, 0.5)
	await tw.finished
	pop_overlay(cal)
	await _fade_to(0.0, 0.1)
	if prev_day == Game.day: pass
	morning_call()

func morning_call() -> void:
	# четверг: рисунок от Астор, если во вторник отвёз её
	if Game.day == 4 and Game.has("rita_school") and not Game.has("astor_drawing"):
		Game.set_flag("astor_drawing")
		var dr := Screens.drawing()
		push_overlay(dr)
		AudioMan.sfx("paper", -6)
		Game.add_mask(6, ""); Game.add_urge(-6)
		Game.mono("astor_drawing")
		var after_dr := func(): _morning_call_inner()
		_close_on(dr, ["interact", "pause"], after_dr)
		return
	_morning_call_inner()

func _morning_call_inner() -> void:
	## утренний звонок со своим выбором (Вт — Рита, Чт — Лагуэрта, Пт — Деб); раз в день
	var id := "call_d%d" % Game.day
	if not Data.DIALOGS.has(id) or Game.has(id) or Game.has("ray_dead") or Game.ending_fired: return
	Game.set_flag(id)
	AudioMan.sfx("ring", -4)
	await get_tree().create_timer(2.4).timeout
	open_dialog(id, func(): pass)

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
	open_mg("ritual", {"ready": Game.room_ready(), "photos": Game.has("photos_up"), "wrap_q": Game.wrap_quality()}, _after_ritual)

func _after_ritual(res: Dictionary) -> void:
	if res.get("released", false):
		Game.request_ending("released"); return
	Game.set_flag("ray_dead")
	Game.clear_flag("ray_captured")
	if not res.get("proved", false):
		Game.code_marks = max(0, Game.code_marks - 2)
		Game.harry(Data.HARRY.code_broken)
		Game.add_trace("Убийство без доказательств: кодекс нарушен", 2)
	if Game.has("squatter_sedated") and randf() < 0.35:
		Game.add_trace("Бездомный проснулся со следом укола на шее и рассказал об этом патрульному", 2)
	if res.get("broke", false):
		Game.set_flag("ray_broke")
		Game.harry("Он признался сам. Ты не просто был уверен, Декстер, — ты знал.")
	Game.urge = 5.0
	Game.bags = int(res.get("bags", 4))
	var mess: float = res.get("mess", 0.0)
	if not Game.room_ready():
		Game.add_suspicion(15, "Работа без плёнки")
		Game.add_trace("Кровь Рэя впиталась в пол заброшки (без плёнки)", 3)
	elif mess > 0.45:
		Game.add_trace("Брызги крови за пределами плёнки в заброшке", 2)
	if res.get("scratched", false):
		Game.add_trace("Рэй расцарапал Декстеру запястье: под ногтями жертвы — кожа Декстера, на руке — свежие царапины", 2)
		Game.add_suspicion(6, "Царапины на руке")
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
		if int(res.get("shallow", 0)) > 0:
			Game.set_flag("bag_surfaced")
			Game.add_suspicion(8 * int(res.shallow), "Мешок всплыл")
			Game.add_trace("Рыбаки нашли всплывший мешок с останками у Гольфстрима (%d шт.)" % int(res.shallow), 3)
			Game.harry("Мешок на мелководье, Декстер. Море возвращает то, что ему не нужно.")
		if res.get("witness", false):
			Game.set_flag("fisher_saw")
			Game.add_suspicion(10, "Рыбак видел сброс")
			Game.add_trace("Ночной рыбак видел, как с лодки «Slice of Life» что-то бросали в воду", 2)
		if res.get("dumped", false):
			Game.bags = 0
			Game.set_flag("bags_dumped")
			Game.mono("bags_dumped", true)
			Game.toast("Иди домой и ложись спать — неделя закончится.")
		)

func open_travel(bus := false) -> void:
	var dests := [["Домой", "apt"], ["«Майами Метро»", "metro"], ["Мойка Кастильо", "carwash"], ["Дом Рэя", "rayhouse"],
		["Бар «Тики»", "bar"], ["Заброшенный дом", "abandoned"], ["Марина", "boat"], ["Дом Риты", "rita"]]
	var root: Control
	root = Screens.travel(bus, dests, func(d: Array):
		pop_overlay(root)
		AudioMan.sfx("engine", -6)
		Game.advance(25 if bus else 15)
		if world.npcs.has("doakes_tail"): Game.set_flag("lost_doakes")
		change_map("city", d[1])
		, func(): pop_overlay(root))
	push_overlay(root)
	_close_on(root, ["pause"])

# ================================================================ доска / карта / пауза
func open_board() -> void:
	var root := Screens.board()
	Game.set_flag("tut_board")
	push_overlay(root)
	AudioMan.sfx("paper", -8, 0.9)
	_close_on(root, ["board", "pause", "interact"])

func _close_on(root: Control, actions: Array, after := Callable()) -> void:
	var listener := _KeyListener.new()
	listener.actions = actions
	listener.on_close = func():
		pop_overlay(root)
		if after.is_valid(): after.call()
	root.add_child(listener)
	root.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT: listener.on_close.call())

class _KeyListener extends Node:
	var actions: Array = []
	var on_close: Callable
	var closed := false
	var age := 0.0
	func _process(d: float) -> void:
		age += d
	func _unhandled_input(event: InputEvent) -> void:
		if closed or age < 0.15: return
		for a in actions:
			if event.is_action_pressed(a):
				get_viewport().set_input_as_handled()
				closed = true
				on_close.call()
				return

func open_map() -> void:
	var pos: Vector2 = world.player.position if world and Game.current_map == "city" else Vector2.ZERO
	var root := Screens.paper_map(pos, Game.current_map == "city")
	push_overlay(root)
	_close_on(root, ["map", "pause", "interact"])

func open_pause() -> void:
	var root: Control
	root = Screens.notebook(func(): pop_overlay(root), func():
		pop_overlay(root)
		show_title()
		)
	push_overlay(root)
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
	var epi := Game.epilogue()
	if not epi.is_empty():
		var el2 := UI.label("• " + "\n• ".join(epi.slice(0, 3)), 6, UI.SAND); el2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el2.position = Vector2(30, 134); el2.size = Vector2(255, 50); root.add_child(el2)
	var hp := HBoxContainer.new(); hp.position = Vector2(30, 186); hp.add_theme_constant_override("separation", 6); root.add_child(hp)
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
	var vl := AudioMan.voice("dexter", e.text)
	if e.harry != "...":
		await get_tree().create_timer(vl + 0.8).timeout
		if is_instance_valid(root): AudioMan.voice("harry", e.harry)

extends Control
## HUD: время, шкалы, стёкла кодекса, подсказка, монологи, тосты, прогресс удержания, виньетка.

var time_lbl: Label
var goal_lbl: Label
var bars := {}
var slides: Array[TextureRect] = []
var prompt_lbl: Label
var mono_panel: PanelContainer
var mono_port: TextureRect
var mono_name: Label
var mono_text: RichTextLabel
var mono_queue: Array = []
var mono_timer := 0.0
var mono_chars := 0.0
var toast_box: VBoxContainer
var tut_panel: PanelContainer
var tut_lbl: Label
var tut_start := Vector2.INF
var tut_cur := ""
var hold_bar: ProgressBar
var hold_lbl: Label
var vignette: ColorRect
var sneak_lbl: Label
var wait_lbl: Label
var mono_hint: Label
var mono_speed := 40.0
var mono_top := false
var mono_who := ""

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# виньетка (пассажир)
	vignette = ColorRect.new(); UI.full(vignette); vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nuniform float amount = 0.0;\nuniform vec4 tint : source_color = vec4(0.55,0.03,0.06,1.0);\nvoid fragment(){ vec2 d = UV - vec2(0.5); float v = smoothstep(0.25, 0.75, length(d*vec2(1.0,1.2))); COLOR = vec4(tint.rgb, v*amount); }"
	var mat := ShaderMaterial.new(); mat.shader = sh
	vignette.material = mat
	add_child(vignette)

	# время
	var tp := UI.panel(Color(UI.INK, 0.82))
	tp.position = Vector2(4, 4)
	add_child(tp)
	var tv := VBoxContainer.new(); tv.add_theme_constant_override("separation", 0); tp.add_child(tv)
	time_lbl = UI.label("", 10, UI.CREAM, true); tv.add_child(time_lbl)
	goal_lbl = UI.label("", 7, UI.SAND); tv.add_child(goal_lbl)

	# шкалы
	var mp := UI.panel(Color(UI.INK, 0.82))
	mp.position = Vector2(480 - 118, 4)
	mp.custom_minimum_size = Vector2(114, 0)
	add_child(mp)
	var mv := VBoxContainer.new(); mv.add_theme_constant_override("separation", 1); mp.add_child(mv)
	for k in [["susp", "Подозрение", UI.BLUE], ["urge", "Пассажир", UI.BLOOD], ["mask", "Маска", UI.TEAL]]:
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 3)
		var l := UI.label(k[1], 7, UI.SAND); l.custom_minimum_size = Vector2(46, 0); row.add_child(l)
		var pb := ProgressBar.new(); pb.show_percentage = false; pb.custom_minimum_size = Vector2(58, 6)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bg := StyleBoxFlat.new(); bg.bg_color = Color(UI.DARK, 0.9)
		var fg := StyleBoxFlat.new(); fg.bg_color = k[2]
		pb.add_theme_stylebox_override("background", bg); pb.add_theme_stylebox_override("fill", fg)
		row.add_child(pb); mv.add_child(row); bars[k[0]] = pb
	var sr := HBoxContainer.new(); sr.add_theme_constant_override("separation", 2)
	var cl := UI.label("Кодекс", 7, UI.SAND); cl.custom_minimum_size = Vector2(46, 0); sr.add_child(cl)
	for i in 3:
		var t := TextureRect.new(); t.texture = load("res://assets/ui/slide.png"); t.stretch_mode = TextureRect.STRETCH_KEEP
		sr.add_child(t); slides.append(t)
	mv.add_child(sr)

	# подсказки снизу
	prompt_lbl = UI.label("", 9, UI.CREAM, true)
	prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_lbl.position = Vector2(0, 204); prompt_lbl.size = Vector2(480, 12)
	prompt_lbl.add_theme_color_override("font_outline_color", UI.INK); prompt_lbl.add_theme_constant_override("outline_size", 4)
	add_child(prompt_lbl)
	sneak_lbl = UI.label("крадёшься", 7, UI.TEAL); sneak_lbl.position = Vector2(6, 255); add_child(sneak_lbl); sneak_lbl.visible = false
	wait_lbl = UI.label("ожидание ×12", 7, UI.YELLOW); wait_lbl.position = Vector2(60, 255); add_child(wait_lbl); wait_lbl.visible = false

	# прогресс удержания
	hold_bar = ProgressBar.new(); hold_bar.show_percentage = false
	hold_bar.position = Vector2(190, 186); hold_bar.size = Vector2(100, 7)
	var hb_bg := StyleBoxFlat.new(); hb_bg.bg_color = Color(UI.INK, 0.9); hb_bg.border_color = UI.CREAM; hb_bg.set_border_width_all(1)
	var hb_fg := StyleBoxFlat.new(); hb_fg.bg_color = UI.CREAM
	hold_bar.add_theme_stylebox_override("background", hb_bg); hold_bar.add_theme_stylebox_override("fill", hb_fg)
	hold_bar.visible = false; add_child(hold_bar)
	hold_lbl = UI.label("", 7, UI.CREAM); hold_lbl.position = Vector2(190, 176); hold_lbl.size = Vector2(100, 10)
	hold_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; hold_lbl.visible = false; add_child(hold_lbl)

	# монолог
	mono_panel = UI.panel(Color(UI.INK, 0.93), UI.STONE)
	mono_panel.position = Vector2(40, 218); mono_panel.custom_minimum_size = Vector2(400, 46); mono_panel.size = Vector2(400, 46)
	var mh := HBoxContainer.new(); mh.add_theme_constant_override("separation", 6); mono_panel.add_child(mh)
	mono_port = TextureRect.new(); mono_port.custom_minimum_size = Vector2(36, 36); mono_port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mono_port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; mh.add_child(mono_port)
	var mvb := VBoxContainer.new(); mvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; mvb.add_theme_constant_override("separation", 0); mh.add_child(mvb)
	mono_name = UI.label("", 7, UI.TAN, true); mvb.add_child(mono_name)
	mono_text = UI.rich("", 8); mono_text.custom_minimum_size = Vector2(340, 0); mvb.add_child(mono_text)
	mono_hint = UI.label("E — дальше", 6, UI.STONE); mono_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; mvb.add_child(mono_hint)
	mono_panel.visible = false; add_child(mono_panel)

	# обучение первых дней: одна подсказка за раз, пропадает, как только сделал
	tut_panel = UI.panel(Color(UI.INK, 0.78), UI.TEAL)
	tut_panel.position = Vector2(4, 38)
	tut_lbl = UI.label("", 7, UI.CREAM); tut_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tut_lbl.custom_minimum_size = Vector2(150, 0); tut_panel.add_child(tut_lbl)
	tut_panel.visible = false; tut_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(tut_panel)

	toast_box = VBoxContainer.new(); toast_box.position = Vector2(300, 64); toast_box.size = Vector2(176, 100)
	toast_box.alignment = BoxContainer.ALIGNMENT_BEGIN; toast_box.add_theme_constant_override("separation", 2)
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_box)

	Game.changed.connect(refresh)
	Game.mono_requested.connect(show_mono)
	Game.toast_requested.connect(toast)
	refresh()

func refresh() -> void:
	time_lbl.text = Game.day_str()
	bars.susp.value = Game.suspicion
	bars.urge.value = Game.urge
	bars.mask.value = Game.mask
	for i in 3:
		slides[i].texture = load("res://assets/ui/slide.png") if i < Game.code_marks else load("res://assets/ui/slide_empty.png")
	goal_lbl.text = _goal()
	var u := Game.urge
	(vignette.material as ShaderMaterial).set_shader_parameter("amount", clampf((u - 55.0) / 45.0, 0.0, 1.0) * 0.85)

func _goal() -> String:
	var ns := Game.next_steps()
	var g: String = "→ " + ns[0] if ns.size() > 0 else ""
	var p0 := Game.proof_count()
	return "Рэй · доказательства %d/2 · плёнка %d/6\n%s" % [p0, Game.wrap_count(), g]

func _goal_old() -> String:
	if Game.has("ray_dead"):
		if Game.bags > 0 and not Game.has("bags_dumped"):
			return "Цель: утопить мешки в Гольфстриме (лодка в марине)"
		return "Цель: домой, спать. Неделя окончена"
	var p := Game.proof_count()
	var s := "Цель: Рэй Кастильо · доказательства: %d (нужно 2)" % p
	if Game.room_ready():
		s += " · комната готова"
	else:
		s += " · комната %d/6" % Game.wrap_count()
	return s

func set_prompt(t: String) -> void:
	prompt_lbl.text = t

func set_hold(v: float, label := "") -> void:
	hold_bar.visible = v >= 0.0
	hold_lbl.visible = v >= 0.0
	hold_bar.value = v * 100.0
	hold_lbl.text = label

var mono_stamp := 0

var mono_loc := false

func show_mono(text: String, who := "dexter") -> void:
	var loc := who == "dexter_loc"
	if loc: who = "dexter"
	mono_queue.append([text, who, Game.day * 1440 + Game.minute, loc, Game.current_map])
	while mono_queue.size() > 2:
		mono_queue.pop_front()
	if not mono_panel.visible:
		_next_mono()

func _next_mono() -> void:
	if mono_queue.is_empty():
		mono_panel.visible = false
		return
	var m = mono_queue.pop_front()
	# устаревшие мысли (прошло > 2 игровых часов) не показываем — «Майами утром» в 22:00
	var now := Game.day * 1440 + Game.minute
	while m.size() > 2 and now - int(m[2]) > 120 and not mono_queue.is_empty():
		m = mono_queue.pop_front()
	if m.size() > 2 and now - int(m[2]) > 120:
		mono_panel.visible = false
		return
	if m.size() > 4 and m[3] and str(m[4]) != Game.current_map:
		_next_mono(); return
	mono_who = m[1]
	mono_loc = m.size() > 3 and m[3]
	mono_stamp = int(m[2]) if m.size() > 2 else now
	mono_panel.visible = true
	var st := UI.style(Color(UI.INK, 0.94), Color("7d8cc4") if m[1] == "harry" else UI.STONE, 1, 5)
	if m[1] == "harry": st.bg_color = Color("141a33", 0.95)
	mono_panel.add_theme_stylebox_override("panel", st)
	mono_port.texture = UI.portrait(m[1])
	mono_name.text = Data.NAMES.get(m[1], "") + (" (мысли)" if m[1] == "dexter" else " (голос в голове)" if m[1] == "harry" else "")
	mono_text.text = ("[i]%s[/i]" % m[0]) if m[1] == "harry" else m[0]
	mono_text.visible_characters = 0
	mono_chars = 0.0
	var vlen := AudioMan.voice(m[1], m[0])
	var n: int = m[0].length()
	if vlen > 0.0:
		mono_speed = n / max(vlen * 0.9, 0.5)
		mono_timer = 1.6
	else:
		mono_speed = 30.0
		mono_timer = 2.5 + n * 0.05
	if m[1] == "harry":
		AudioMan.sfx("whisper", -8)

func _process(delta: float) -> void:
	mono_panel.modulate.a = 0.0 if Game.time_paused else 1.0
	_place_mono(delta)
	if mono_panel.visible and Game.day * 1440 + Game.minute - mono_stamp > 120:
		_next_mono()
	if mono_panel.visible and not Game.time_paused:
		mono_chars += delta * mono_speed
		mono_text.visible_characters = int(mono_chars)
		if mono_chars >= mono_text.get_total_character_count() and not AudioMan.voice_playing():
			mono_timer -= delta
			if mono_timer <= 0:
				_next_mono()
	sneak_lbl.visible = Input.is_action_pressed("sneak") and Game.current_map != ""
	wait_lbl.visible = Input.is_action_pressed("wait")
	_tutorial()
	# монолог наверху — подсказка обучения прячется, чтобы не налезать
	var hide_tut: bool = mono_panel.visible and mono_panel.position.y < 150.0
	if tut_panel.visible and tut_panel.get_meta("fading", false) == false:
		tut_panel.modulate.a = move_toward(tut_panel.modulate.a, 0.0 if hide_tut else 1.0, delta * 6.0)

func tutorial_tip() -> String:
	## текущая подсказка обучения ("" — нечего подсказывать)
	if Game.has("tut_done") or Game.day > 3: return ""
	var w = _world()
	if not Game.has("tut_move"):
		if w and w.player:
			if tut_start == Vector2.INF: tut_start = w.player.position
			elif w.player.position.distance_to(tut_start) > 24: Game.set_flag("tut_move")
		return "WASD / стрелки — ходить"
	if not Game.has("has_kit") and Game.current_map == "apt":
		return "E — действие. Подойди к шкафу в спальне и возьми набор"
	if Game.day == 1 and not Game.has("brief_d1") and not Game.has("work_d1") and Game.minute < 17 * 60:
		return "Пора на работу: выйди за дверь и иди к «Майами Метро». M — карта города"
	if Game.clues.size() > 0 and not Game.has("tut_board"):
		return "Tab — доска улик: всё, что знаешь о Рэе"
	if not Game.has("tut_wait") and Game.minute >= 17 * 60 and not Game.is_night():
		if Input.is_action_pressed("wait"): Game.set_flag("tut_wait")
		return "Держи T — время идёт в 12 раз быстрее (ждать ночи)"
	if not Game.has("tut_sneak") and Game.is_night():
		if Input.is_action_pressed("sneak"): Game.set_flag("tut_sneak")
		return "Ночью держи Shift — красться: шаги тише, тебя труднее заметить"
	if Game.has("tut_board") and Game.has("tut_sneak") and Game.has("tut_move"):
		Game.set_flag("tut_done")
	return ""

func _tutorial() -> void:
	var tip := tutorial_tip() if not Game.time_paused else ""
	if tip != tut_cur:
		tut_cur = tip
		tut_lbl.text = tip
		tut_panel.visible = tip != ""
		tut_panel.reset_size()
		var tpan := time_lbl.get_parent().get_parent() as Control
		tut_panel.position.y = tpan.position.y + tpan.size.y + 3
		if tip != "":
			tut_panel.modulate.a = 0.0

func _world():
	var m = get_parent().get_parent() if get_parent() else null
	return m.world if m and "world" in m and is_instance_valid(m.world) else null

func skip_mono() -> bool:
	if not mono_panel.visible:
		return false
	AudioMan.stop_voice()
	_next_mono()
	return true

func _place_mono(delta: float) -> void:
	## монолог уходит наверх, если игрок внизу экрана (не закрывает двери)
	var w = get_parent().get_parent().world if get_parent() and get_parent().get_parent() and "world" in get_parent().get_parent() else null
	var top := false
	if w and is_instance_valid(w) and w.player:
		var sy: float = w.player.get_global_transform_with_canvas().origin.y
		top = sy > 150.0
	var ty := 58.0 if top else 218.0
	mono_panel.position.y = lerpf(mono_panel.position.y, ty, clampf(delta * 10.0, 0, 1))
	# тосты уезжают ниже, если монолог сверху
	var toast_y := 116.0 if (top and mono_panel.visible) else 64.0
	toast_box.position.y = lerpf(toast_box.position.y, toast_y, clampf(delta * 10.0, 0, 1))
	prompt_lbl.position.y = 204.0 if top else 204.0
	if not top and mono_panel.visible:
		prompt_lbl.position.y = 204.0

func drop_location_monos() -> void:
	## при смене карты: мысли о прошлой локации больше не к месту
	mono_queue = mono_queue.filter(func(q): return not (q.size() > 3 and q[3]))
	if mono_panel.visible and mono_loc:
		AudioMan.stop_voice()
		_next_mono()

func toast(t: String) -> void:
	var p := UI.panel(Color(UI.INK, 0.88), UI.TAN)
	var l := UI.label(t, 7, UI.CREAM); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(164, 0)
	p.add_child(l)
	toast_box.add_child(p)
	AudioMan.sfx("blip", -8)
	var tw := create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)
	for c in toast_box.get_children():
		if c != p and c.get_child(0).text == t:
			p.queue_free(); return
	while toast_box.get_child_count() > 3:
		toast_box.get_child(0).queue_free()
		break

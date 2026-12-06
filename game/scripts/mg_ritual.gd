extends Control
## Ритуал: разговор и улики → стекло → удар → расчленение → уборка.
## Рэй не лежит смирно: во время стекла/удара он рвёт ремни — кликни по ремню, пока не вырвал руку.

signal done(res: Dictionary)
var params := {}
const BODY_POS := Vector2(130, 158)
var body_tex: Texture2D
var stage := "talk"
var presented := {}
var proofs := 0
var mess := 0.0
var proved := false
var panel: PanelContainer
var text_lbl: Label
var btn_box: HFlowContainer
var bubble: Label
var bubble_t := 0.0
# стекло
var bar_x := 0.0
var bar_dir := 1.0
var zone_x := 0.0
var cheek_cut := false
# удар
var beat_t := 0.0
var hits := 0
var tries := 0
var stabbed := false
var flash := 0.0
var drops: Array = []        # [pos, vel, life]
var pool := 0.0
# расчленение
var cuts: Array = []
var cut_i := 0
var dragging := false
var drag_pts: Array = []
var done_cuts: Array = []
var saw_strokes := 0
var saw_dir := 0
var saw_last := Vector2.ZERO
var saw_off := 0.0          # насколько пила ушла от линии
var power := 0.0
var power_dir := 1.0
const TOOL_HELP := {
	"scalpel": "Скальпель: веди мышью вдоль пунктира от кружка до точки. Ровно — меньше брызг.",
	"saw": "Пила: зажми мышь на линии и води вверх-вниз вдоль неё. Нужно 8 ходов. Уйдёшь в сторону — рваный край.",
	"cleaver": "Тесак: ПРОБЕЛ, когда замах на максимуме (светлая зона). Слабый удар — кость не перерубить с первого раза.",
}
# уборка
var clean_t := 0.0
var clean_need := 3.0
var stains: Array = []        # {pos, hp, r}
var wrapped := false          # плёнка свёрнута
var dawn := 22.0              # секунд до рассвета на уборку
var scrubbing := false
var last_m := Vector2.ZERO
var shake := 0.0
# допрос
var composure := 150.0
var lie := ""                 # последняя ложь Рэя, которую можно поймать
var broke := false
const WEIGHT := {"canal_witness": 12.0, "case_file": 8.0, "photo_elena": 14.0, "insurance": 12.0, "carwash_talk": 6.0, "threat": 14.0, "trunk_blood": 28.0, "ring": 28.0, "confession": 28.0}
const LIES := {"canal_witness": "bum", "case_file": "court", "photo_elena": "robbery", "insurance": "everyone", "threat": "quarrel"}
const CATCH := {
	"robbery": ["ring", "Грабитель, говоришь? Грабители не хранят кольца в шкафу у вдовца."],
	"court": ["trunk_blood", "Суд исключил кровь из-за бумажек. Я — не суд. Я проверил её сам."],
	"everyone": ["confession", "«За тишину» — твои слова. Полмиллиона за тишину. Все так страхуются?"],
	"bum": ["trunk_blood", "Бомжу можно не верить. Крови из твоего багажника — придётся."],
	"quarrel": ["confession", "«Канал всё спрячет». В ссоре кричал — а потом сделал."],
}
# ремни
const STRAPS := [{"name": "левое запястье", "p": Vector2(60, 4)}, {"name": "правое запястье", "p": Vector2(60, 56)}, {"name": "лодыжки", "p": Vector2(14, 32)}, {"name": "грудь", "p": Vector2(132, 30)}]
var strap_plan: Array = []    # [время в стадии, ...]
var strap_on := -1            # индекс рвущегося ремня
var strap_t := 0.0
var stage_t := 0.0
var scratched := false
var straps_held := 0

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	body_tex = load("res://assets/ui/body.png")
	var bg := TextureRect.new(); bg.texture = load("res://assets/ui/killroom.png"); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true
	if not params.get("ready", true):
		bg.modulate = Color(0.55, 0.45, 0.4)
	add_child(bg)
	if not params.get("photos", false):
		var cover := ColorRect.new(); cover.color = Color(0.86, 0.89, 0.92); cover.position = Vector2(146, 16); cover.size = Vector2(196, 40)
		cover.mouse_filter = Control.MOUSE_FILTER_IGNORE; cover.show_behind_parent = true
		if params.get("ready", true): add_child(cover)
	bubble = UI.label("", 8, UI.CREAM, true); bubble.position = Vector2(200, 120); bubble.size = Vector2(270, 24)
	bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble.add_theme_color_override("font_outline_color", UI.INK); bubble.add_theme_constant_override("outline_size", 4)
	add_child(bubble)
	panel = UI.panel(Color(UI.INK, 0.94)); panel.position = Vector2(8, 222); panel.custom_minimum_size = Vector2(464, 44); add_child(panel)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 2); panel.add_child(v)
	text_lbl = UI.label("", 8); text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; text_lbl.custom_minimum_size = Vector2(452, 0); v.add_child(text_lbl)
	btn_box = HFlowContainer.new(); btn_box.add_theme_constant_override("h_separation", 3); btn_box.add_theme_constant_override("v_separation", 2); v.add_child(btn_box)
	cuts = [
		{"name": "шея", "tool": "saw", "a": Vector2(171, 14), "b": Vector2(171, 50)},
		{"name": "рука", "tool": "scalpel", "a": Vector2(110, -2), "b": Vector2(110, 14)},
		{"name": "рука", "tool": "scalpel", "a": Vector2(110, 50), "b": Vector2(110, 66)},
		{"name": "таз", "tool": "saw", "a": Vector2(96, 10), "b": Vector2(96, 54)},
		{"name": "ноги", "tool": "cleaver", "a": Vector2(52, 12), "b": Vector2(52, 52)},
	]
	_talk_ui(Data.RITUAL.wake)
	var vl0 := AudioMan.voice("dexter", Data.RITUAL.wake)
	await get_tree().create_timer(vl0 + 0.3).timeout
	_say(Data.RITUAL.ray_wake[0])
	if params.get("photos", false):
		await get_tree().create_timer(2.2).timeout
		_say("Это... это Элена?! Ты больной ублюдок!")

func _say(t: String) -> void:
	bubble.text = "Рэй: " + t
	bubble_t = 4.0
	if t != "" and t != "...":
		AudioMan.voice("ray", t)

func _narrate(t: String) -> void:
	AudioMan.voice("dexter", t)

func _clear_btns() -> void:
	for c in btn_box.get_children(): c.queue_free()

func _talk_ui(t: String) -> void:
	text_lbl.text = t + "  (Доказательств: %d/2. Лови его на лжи.)" % proofs
	_clear_btns()
	for c in Game.clues:
		if presented.has(c.id): continue
		btn_box.add_child(UI.button(c.title + (" *" if c.proof else ""), _present.bind(c), 7))
	btn_box.add_child(UI.button("Хватит слов", _enough, 7))

func _present(c: Dictionary) -> void:
	presented[c.id] = true
	if c.proof: proofs += 1
	var ev: Array = Data.RITUAL.evidence.get(c.id, ["...", "..."])
	AudioMan.sfx("camera", -6)
	var hit: float = WEIGHT.get(c.id, 8.0)
	var caught := false
	if lie != "" and CATCH.has(lie) and CATCH[lie][0] == c.id:
		hit += 22.0; caught = true
	composure = maxf(0.0, composure - hit)
	var mine: String = ev[0] if not caught else CATCH[lie][1]
	if LIES.has(c.id) and not caught: lie = LIES[c.id]
	elif caught: lie = ""
	_talk_ui("Ты: «%s»" % mine)
	var vl := AudioMan.voice("dexter", ev[0]) if not caught else 0.0
	shake = 0.4 if caught else 0.0
	await get_tree().create_timer(vl + 0.2).timeout
	if stage != "talk": return
	if composure <= 0.0 and not broke:
		broke = true
		_say("…Ладно. ЛАДНО! Она хотела уйти и забрать половину! Я… я не хотел резать, оно само…")
		text_lbl.text = "Рэй сломался. Он сам рассказал всё — от первого удара до канала."
		_clear_btns()
		btn_box.add_child(UI.button("Хватит слов", _enough, 7))
		return
	_say(ev[1] if not caught else ["…Я… это не то, что ты думаешь.", "Ты не понимаешь! Ты ничего не понимаешь!", "…"][randi() % 3])
	if composure < 50.0 and not broke:
		_say("(голос дрожит) " + (ev[1] if not caught else "Хватит… пожалуйста, хватит."))

func _enough() -> void:
	if proofs >= 2 or (broke and proofs >= 1):
		proved = true
		_say("...")
		text_lbl.text = Data.RITUAL.proved
		_narrate(Data.RITUAL.proved)
		_clear_btns()
		btn_box.add_child(UI.button("Дальше", _start_slide, 7))
	else:
		text_lbl.text = "Гарри: «%s»" % Data.HARRY.need_proof
		AudioMan.voice("harry", Data.HARRY.need_proof)
		AudioMan.sfx("whisper")
		_clear_btns()
		btn_box.add_child(UI.button("Продолжить без доказательств", func(): proved = false; _start_slide(), 7))
		btn_box.add_child(UI.button("Отпустить его", func(): done.emit({"released": true}), 7))
		btn_box.add_child(UI.button("Вернуться к уликам", func(): _talk_ui(Data.RITUAL.not_proved), 7))

func _plan_straps() -> void:
	stage_t = 0.0
	var n := 1 if params.get("ready", true) else 2
	strap_plan = []
	for i in n: strap_plan.append(randf_range(1.0, 3.2) + i * 2.0)

func _strap_tick(delta: float) -> bool:
	## true — событие с ремнём идёт, остальной ввод стадии заблокирован
	stage_t += delta
	if strap_on < 0:
		if strap_plan.size() > 0 and stage_t >= strap_plan[0]:
			strap_plan.pop_front()
			strap_on = randi() % STRAPS.size()
			strap_t = (1.7 if params.get("ready", true) else 1.3) * Game.diff_mult("qte")
			shake = 0.7
			_say(["Сука, я тебя урою!", "А-а-а! Пусти!", "Ремень… ещё чуть-чуть…"][randi() % 3])
			text_lbl.text = "Рэй рвёт ремень (%s)! Кликни по нему, затяни!" % STRAPS[strap_on].name
			AudioMan.sfx("punch", -6, 0.8)
		return false
	strap_t -= delta
	if strap_t <= 0:
		scratched = true; mess += 0.15; shake = 1.0
		AudioMan.sfx("punch", 0, 0.7)
		_say("Получи, урод!")
		text_lbl.text = "Он вырвал руку и полоснул тебя ногтями по запястью. Под его ногтями — твоя кожа. Затянул заново, но след остался."
		strap_on = -1
		return false
	return true

func _strap_click(m: Vector2) -> bool:
	if strap_on < 0: return false
	if m.distance_to(BODY_POS + STRAPS[strap_on].p) < 14:
		straps_held += 1
		AudioMan.sfx("plastic", -4, 1.3)
		text_lbl.text = "Затянул. Рэй хрипит и затихает."
		strap_on = -1
		return true
	return false

func _start_slide() -> void:
	_plan_straps()
	stage = "slide"
	AudioMan.play_music("ritual")
	_clear_btns()
	zone_x = randf_range(0.3, 0.8)
	text_lbl.text = Data.RITUAL.slide + "  Нажми ПРОБЕЛ, когда метка в светлой зоне."
	_narrate(Data.RITUAL.slide)
	_say(Data.RITUAL.ray_wake[1])

func _start_kill() -> void:
	_plan_straps()
	stage = "kill"
	beat_t = 0.0
	text_lbl.text = "Слушай его сердце. Бей ровно в удар (ПРОБЕЛ в момент вспышки). Нужно 3 точных удара."
	_say(Data.RITUAL.ray_wake[2])

func _start_cut() -> void:
	stage = "cut"
	cut_i = 0
	text_lbl.text = Data.RITUAL.after + "  " + TOOL_HELP[cuts[0].tool]
	_narrate(Data.RITUAL.after)
	_say("")
	bubble.text = ""

func _start_clean() -> void:
	stage = "clean"
	var ready: bool = params.get("ready", true)
	clean_need = 1.5 if ready else 0.0
	wrapped = not ready
	strap_on = -1
	dawn = (22.0 if ready else 30.0) * Game.diff_mult("qte")
	stains = []
	var landed: Array = []
	for d in drops:
		if d.size() >= 4 and d[0].y < 222 and d[0].x > 4 and d[0].x < 476: landed.append(d[0])
	landed.shuffle()
	var n := (4 + int(mess * 10)) if ready else mini(28, landed.size())
	for i in mini(n, landed.size()):
		stains.append({"pos": landed[i], "hp": 1.0, "r": 5.0})
	# брызги, ушедшие за плёнку, — на стенах/полу у краёв
	if ready:
		for i in 2 + int(mess * 6) + int((1.0 - float(params.get("wrap_q", 1.0))) * 10):
			stains.append({"pos": Vector2(randf_range(20, 460), [randf_range(70, 140), randf_range(196, 218)][randi() % 2]), "hp": 1.0, "r": 5.0})
	else:
		stains.append({"pos": BODY_POS + Vector2(124, 40), "hp": 4.0, "r": 22.0})
	text_lbl.text = ("Сначала сверни плёнку со всем, что на ней: держи E. Потом ототри брызги, которые ушли за край (зажми мышь и три)." if ready else "Плёнки нет. Три пол мышью (зажми и води по пятнам). Рассвет близко.")

func _process(delta: float) -> void:
	if bubble_t > 0:
		bubble_t -= delta
		if bubble_t <= 0: bubble.text = ""
	shake = max(0.0, shake - delta * 3.0)
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 3.0
	flash = max(0.0, flash - delta * 1.5)
	var strap_busy := stage in ["slide", "kill"] and _strap_tick(delta)
	match stage if not strap_busy else "strap":
		"slide":
			bar_x += bar_dir * delta * 0.9
			if bar_x > 1: bar_x = 1; bar_dir = -1
			if bar_x < 0: bar_x = 0; bar_dir = 1
			if Input.is_action_just_pressed("confirm"):
				if abs(bar_x - zone_x) < 0.06:
					text_lbl.text = "Ровный порез. Капля на стекле. Идеально."
				else:
					mess += 0.12; shake = 0.6
					text_lbl.text = "Рука дрогнула — порез глубже, кровь течёт на плёнку."
				cheek_cut = true
				AudioMan.sfx("cut", -4)
				stage = "wait"
				await get_tree().create_timer(1.6).timeout
				_start_kill()
		"kill":
			beat_t += delta
			var period := 0.85
			var ph := fmod(beat_t, period)
			if ph < delta: AudioMan.sfx("heartbeat", -4)
			if Input.is_action_just_pressed("confirm"):
				tries += 1
				var off: float = min(ph, period - ph)
				if off < 0.13:
					hits += 1; flash = 0.3
					text_lbl.text = "Удар в такт. %d/3" % hits
				else:
					mess += 0.06; shake = 0.8
					_say(["Нет! НЕТ!", "Помогите!", "Пожалуйста..."][randi() % 3])
				if hits >= 3 or tries >= 6:
					_stab()
		"cut":
			if cut_i < cuts.size() and cuts[cut_i].tool == "cleaver":
				power += power_dir * delta * 1.4
				if power >= 1.0: power = 1.0; power_dir = -1.0
				if power <= 0.0: power = 0.0; power_dir = 1.0
				if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("interact"):
					cleaver_hit()
		"clean":
			dawn -= delta
			if not wrapped:
				if Input.is_action_pressed("interact") or Input.is_action_pressed("confirm"):
					clean_t += delta
					if Engine.get_process_frames() % 20 == 0: AudioMan.sfx("plastic", -8)
					if clean_t >= clean_need:
						wrap_up()
						text_lbl.text = "Плёнка свёрнута. Осталось то, что ушло за край — %d пятен. Три мышью." % _stains_left()
			if wrapped and (_stains_left() == 0 or dawn <= 0):
				_finish_clean(); return
	# капли крови
	for d in drops:
		if d.size() >= 4: continue
		d[0] += d[1] * delta
		d[1].y += 260 * delta
		d[2] -= delta
		if d[2] <= 0 and d.size() < 4:
			d.append(true)
	queue_redraw()

func wrap_up() -> void:
	wrapped = true; pool = 0.0; drops = []

func _stains_left() -> int:
	var n := 0
	for st in stains:
		if st.hp > 0: n += 1
	return n

func scrub(from: Vector2, to: Vector2) -> void:
	var dist := from.distance_to(to)
	if dist < 0.5: return
	for st in stains:
		if st.hp <= 0: continue
		if to.distance_to(st.pos) < st.r + 6:
			st.hp -= dist / 60.0
			if st.hp <= 0 and Engine.get_process_frames() % 2 == 0: AudioMan.sfx("plastic", -14, 1.5)

func _finish_clean() -> void:
	stage = "wait"
	var left := _stains_left()
	if not params.get("ready", true): mess += 0.2
	mess += left * 0.05
	text_lbl.text = "Чисто." if left == 0 else "Светает. Не отмыто пятен: %d. Кто-нибудь когда-нибудь их найдёт." % left
	await get_tree().create_timer(1.2).timeout
	done.emit({"released": false, "proved": proved, "mess": clampf(mess, 0, 1), "bags": 4, "scratched": scratched, "broke": broke, "stains": left})

func _stab() -> void:
	stage = "wait"
	strap_on = -1
	stabbed = true
	AudioMan.sfx("stab")
	AudioMan.sfx("heartbeat", -10, 0.6)
	flash = 1.0; shake = 1.2
	text_lbl.text = Data.RITUAL.kill
	_narrate(Data.RITUAL.kill)
	_say("...")
	var center := BODY_POS + Vector2(128, 32)
	for i in 70:
		var a := randf_range(-PI, 0) + randf_range(-0.6, 0.6)
		drops.append([center, Vector2(cos(a), sin(a)) * randf_range(40, 170), randf_range(0.3, 0.9)])
	var tw := create_tween()
	tw.tween_property(self, "pool", 1.0, 3.0)
	await get_tree().create_timer(2.6).timeout
	Game.add_urge(-100)
	_start_cut()

func _gui_input(event: InputEvent) -> void:
	if stage == "clean" and wrapped:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			scrubbing = event.pressed; last_m = get_local_mouse_position()
		elif event is InputEventMouseMotion and scrubbing:
			var m := get_local_mouse_position()
			scrub(last_m, m); last_m = m
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and strap_on >= 0:
		_strap_click(get_local_mouse_position()); return
	if stage != "cut": return
	var c: Dictionary = cuts[cut_i]
	var m := get_local_mouse_position() - BODY_POS
	match c.tool:
		"scalpel":
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed and m.distance_to(c.a) < 9:
					dragging = true; drag_pts = [m]
				elif not event.pressed and dragging:
					dragging = false
					if m.distance_to(c.b) < 12:
						var dev := 0.0
						for p in drag_pts: dev += abs(p.x - c.a.x)
						dev /= max(1, drag_pts.size())
						finish_cut(dev)
					else:
						text_lbl.text = "Разрез не закончен — веди до конца пунктира."
			if event is InputEventMouseMotion and dragging:
				drag_pts.append(m)
		"saw":
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed and absf(m.x - c.a.x) < 10 and m.y > c.a.y - 6 and m.y < c.b.y + 6:
					dragging = true; saw_last = m; saw_dir = 0
				elif not event.pressed:
					dragging = false
			if event is InputEventMouseMotion and dragging:
				saw_stroke(m)
		"cleaver":
			pass

func saw_stroke(m: Vector2) -> void:
	var c: Dictionary = cuts[cut_i]
	var dy := m.y - saw_last.y
	if absf(dy) > 3.0:
		var d := 1 if dy > 0 else -1
		if saw_dir != 0 and d != saw_dir:
			saw_strokes += 1
			saw_off += absf(m.x - c.a.x)
			AudioMan.sfx("cut", -10, randf_range(0.7, 0.9))
			shake = 0.15
			if saw_strokes >= 8:
				dragging = false
				finish_cut(saw_off / saw_strokes)
				return
		saw_dir = d
		saw_last = m

func cleaver_hit() -> void:
	if power > 0.82:
		AudioMan.sfx("stab", 0, 0.7); finish_cut(1.0)
	else:
		mess += 0.05; shake = 0.6
		AudioMan.sfx("stab", -6, 0.9)
		text_lbl.text = "Слабо — тесак застрял в кости. Ещё замах."

func finish_cut(dev: float) -> void:
	var c: Dictionary = cuts[cut_i]
	mess += clampf((dev - 2.0) / 30.0, 0, 0.15)
	done_cuts.append({"cut": c, "dev": dev})
	AudioMan.sfx("cut")
	var mid: Vector2 = BODY_POS + (c.a + c.b) / 2.0
	for i in 18:
		var a := randf_range(-PI, 0)
		drops.append([mid, Vector2(cos(a), sin(a)) * randf_range(30, 110), randf_range(0.2, 0.6)])
	shake = 0.4
	cut_i += 1
	saw_strokes = 0; saw_off = 0.0; power = 0.0
	if cut_i >= cuts.size():
		text_lbl.text = "Пять разрезов. Четыре мешка."
		stage = "wait"
		await get_tree().create_timer(1.2).timeout
		_start_clean()
	else:
		text_lbl.text = TOOL_HELP[cuts[cut_i].tool]

func _draw() -> void:
	var blood := Color("7d1418")
	var blood_l := Color("a3171f")
	# лужа
	if pool > 0:
		draw_set_transform(BODY_POS + Vector2(124, 34), 0, Vector2(1.0, 0.45))
		var blobs := [[Vector2(0, 0), 26.0], [Vector2(-30, 10), 18.0], [Vector2(24, -14), 15.0], [Vector2(-10, -26), 12.0], [Vector2(40, 18), 11.0], [Vector2(-52, -6), 9.0]]
		for b in blobs:
			draw_circle(b[0] * (0.6 + pool * 0.6), b[1] * pool, Color(blood, 0.92))
		draw_circle(Vector2(6, 4), 14 * pool, Color("5a0f14"))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		# потёки с края стола
		if pool > 0.5:
			for i in 5:
				var x := BODY_POS.x + 70 + i * 22
				draw_line(Vector2(x, 222), Vector2(x, 222 + (pool - 0.5) * 2 * (10 + i * 5)), blood, 2.0)
	# тело
	if stage != "clean" or (not wrapped and clean_t < clean_need * 0.6):
		var cut_x := []
		for dc in done_cuts: cut_x.append(dc.cut.a.x)
		draw_texture(body_tex, BODY_POS)
		if stabbed:
			draw_circle(BODY_POS + Vector2(128, 32), 6, blood)
			draw_circle(BODY_POS + Vector2(128, 32), 3, Color("3a0509"))
		if cheek_cut:
			draw_line(BODY_POS + Vector2(186, 38), BODY_POS + Vector2(196, 40), blood_l, 1.5)
		for dc in done_cuts:
			var c: Dictionary = dc.cut
			draw_line(BODY_POS + c.a, BODY_POS + c.b, Color("3a0509"), 3.0)
			draw_line(BODY_POS + c.a + Vector2(1, 0), BODY_POS + c.b + Vector2(1, 0), blood_l, 1.0)
	# пунктир текущего разреза
	if stage == "cut" and cut_i < cuts.size():
		var c: Dictionary = cuts[cut_i]
		var a: Vector2 = BODY_POS + c.a; var b: Vector2 = BODY_POS + c.b
		var n := int(a.distance_to(b) / 4)
		for i in n:
			if i % 2 == 0: draw_line(a.lerp(b, float(i) / n), a.lerp(b, float(i + 1) / n), UI.CREAM, 1.0)
		draw_arc(a, 5, 0, TAU, 16, UI.YELLOW, 1.0)
		draw_circle(b, 2, UI.YELLOW)
		if c.tool == "saw":
			draw_string(UI.font, b + Vector2(8, 0), "ходов: %d/8" % saw_strokes, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.YELLOW)
		if c.tool == "cleaver":
			draw_rect(Rect2(a.x - 40, a.y - 26, 80, 5), UI.DARK)
			draw_rect(Rect2(a.x - 40 + 80 * 0.82, a.y - 26, 80 * 0.18, 5), Color(0.94, 0.9, 0.75, 0.6))
			draw_rect(Rect2(a.x - 40, a.y - 26, 80 * power, 5), UI.BLOOD)
		if dragging and drag_pts.size() > 1:
			for i in drag_pts.size() - 1:
				draw_line(BODY_POS + drag_pts[i], BODY_POS + drag_pts[i + 1], blood_l, 1.5)
	# капли
	for d in drops:
		if d.size() >= 4:
			draw_circle(d[0], 1.2, blood)
		else:
			draw_circle(d[0], 1.4, blood_l)
	# шкала стекла
	if stage == "slide":
		var x0 := 140.0; var w := 200.0
		draw_rect(Rect2(x0, 120, w, 10), UI.INK)
		draw_rect(Rect2(x0 + (zone_x - 0.06) * w, 120, 0.12 * w, 10), Color(0.94, 0.9, 0.75, 0.6))
		draw_rect(Rect2(x0 + bar_x * w - 1, 116, 3, 18), UI.BLOOD)
	if stage == "kill":
		var ph := fmod(beat_t, 0.85)
		var s: float = 1.0 + max(0.0, 0.25 - ph) * 2.5
		var hc := Vector2(240, 110)
		draw_circle(hc + Vector2(-5, 0) * s, 7 * s, UI.BLOOD)
		draw_circle(hc + Vector2(5, 0) * s, 7 * s, UI.BLOOD)
		draw_colored_polygon(PackedVector2Array([hc + Vector2(-12, 2) * s, hc + Vector2(12, 2) * s, hc + Vector2(0, 16) * s]), UI.BLOOD)
	if stage == "clean" or (stage == "wait" and stains.size() > 0):
		for st in stains:
			if st.hp > 0:
				draw_circle(st.pos, st.r * (0.5 + 0.5 * clampf(st.hp, 0, 1)), Color(0.45, 0.05, 0.08, 0.35 + 0.55 * clampf(st.hp, 0, 1)))
		if not wrapped:
			var pr := clampf(clean_t / maxf(clean_need, 0.01), 0, 1)
			draw_rect(Rect2(180, 120, 120, 7), UI.INK)
			draw_rect(Rect2(180, 120, 120 * pr, 7), UI.CREAM)
		draw_string(UI.font, Vector2(8, 18), "До рассвета: %d с · пятен: %d" % [maxi(0, int(dawn)), _stains_left()], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.INK)
	if stage == "talk":
		draw_string(UI.font, Vector2(356, 18), "Самообладание Рэя", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.INK)
		draw_rect(Rect2(356, 22, 110, 5), UI.DARK)
		draw_rect(Rect2(356, 22, 110 * composure / 150.0, 5), UI.TEAL if composure > 50 else UI.BLOOD)
		if lie != "":
			draw_string(UI.font, Vector2(356, 36), "Он соврал — поймай", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.BLOOD)
	if strap_on >= 0:
		var sp: Vector2 = BODY_POS + STRAPS[strap_on].p
		var k := 0.5 + 0.5 * sin(stage_t * 20.0)
		draw_rect(Rect2(sp - Vector2(10, 4), Vector2(20, 8)), Color(0.35, 0.22, 0.12, 0.9))
		draw_arc(sp, 12 + k * 3, 0, TAU, 20, Color(UI.YELLOW, 0.6 + k * 0.4), 1.5)
		var tl := clampf(strap_t / (1.7 * Game.diff_mult("qte")), 0, 1)
		draw_rect(Rect2(sp.x - 14, sp.y - 18, 28, 3), UI.DARK)
		draw_rect(Rect2(sp.x - 14, sp.y - 18, 28 * tl, 3), UI.BLOOD)
	if flash > 0:
		draw_rect(Rect2(0, 0, 480, 270), Color(0.6, 0.0, 0.02, flash * 0.6))

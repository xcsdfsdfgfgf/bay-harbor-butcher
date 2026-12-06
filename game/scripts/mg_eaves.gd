extends Control
## Подслушивание в баре. Рэй пьяно болтает, вокруг гул. Его фразы всплывают среди шума —
## кликай важные, чтобы запомнить (память — 3 фразы). Когда Рэй косится в твою сторону —
## держи S («уткнулся в стакан»), иначе он насторожится. Но пока смотришь в стакан — пропускаешь слова.

signal done(res: Dictionary)
var params := {}

const RAY_LINES := [
	["Долфинс опять слили, представляешь?", false],
	["Пиво тут тёплое, как моча.", false],
	["Да хрен они что докажут.", false],
	["Канал всё спрячет.", true],
	["Она пилила меня десять лет. Десять, Хорхе!", false],
	["Спрятал же, а?", true],
	["Куплю лодку побольше. Белую.", false],
	["Полмиллиона. За тишину!", true],
]
const NOISE := ["Ещё два мохито!", "Это моя песня!", "Эй, кто разбил стакан?!", "(хохот за соседним столом)", "…и тогда она мне говорит…", "Бармен, счёт!"]

var feed: Array = []          # {text, ray, key, missed, picked}
var memory: Array = []
var ray_i := 0
var tick := 0.0
var glance_in := 0.0
var glance := 0.0             # >0 — Рэй смотрит
var warn := 0.0               # >0 — Рэй вот-вот обернётся
var alert := 0.0
var finished := false
var info: Label
var list_box: VBoxContainer
var mem_lbl: Label
var port: TextureRect
var mult := 1.0

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.12, 0.06, 0.08, 0.95); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	mult = Game.diff_mult("qte")
	port = TextureRect.new(); port.texture = UI.portrait("ray"); port.position = Vector2(24, 30); port.size = Vector2(72, 72)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(port)
	list_box = VBoxContainer.new(); list_box.position = Vector2(110, 26); list_box.custom_minimum_size = Vector2(350, 150)
	list_box.add_theme_constant_override("separation", 3); add_child(list_box)
	mem_lbl = UI.label("", 7, UI.YELLOW); mem_lbl.position = Vector2(110, 184); mem_lbl.size = Vector2(350, 30)
	mem_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(mem_lbl)
	var p := UI.panel(Color(UI.INK, 0.95)); p.position = Vector2(8, 222); p.custom_minimum_size = Vector2(464, 42); add_child(p)
	info = UI.label("Рэй пьёт с приятелем. Кликай его фразы, которые стоит запомнить (максимум 3). Когда он косится — держи S, уткнись в стакан.", 8)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size = Vector2(450, 0); p.add_child(info)
	glance_in = randf_range(2.5, 4.0)
	_refresh_mem()

func _push(text: String, is_ray: bool, key: bool, missed: bool) -> void:
	var e := {"text": text, "ray": is_ray, "key": key, "missed": missed, "picked": false}
	feed.append(e)
	if feed.size() > 6: feed.pop_front()
	_rebuild()

func _rebuild() -> void:
	for c in list_box.get_children(): c.queue_free()
	for e in feed:
		if e.ray and not e.missed:
			var b := UI.button(("✓ " if e.picked else "Рэй: ") + e.text, _pick.bind(e), 7)
			b.disabled = e.picked or memory.size() >= 3
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			list_box.add_child(b)
		else:
			var l := UI.label(("Рэй: …(не расслышал)…" if e.ray else e.text), 7, UI.STONE if not e.ray else UI.SAND)
			list_box.add_child(l)

func _pick(e: Dictionary) -> void:
	if e.picked or memory.size() >= 3: return
	e.picked = true
	memory.append(e)
	AudioMan.sfx("tick", -6)
	_refresh_mem()
	_rebuild()

func _refresh_mem() -> void:
	var t := "Запомнил (%d/3): " % memory.size()
	for m in memory: t += "«%s» " % m.text
	mem_lbl.text = t

func keys_known() -> int:
	var n := 0
	for m in memory:
		if m.key: n += 1
	return n

func _finish(ok: bool, txt: String) -> void:
	if finished: return
	finished = true
	info.text = txt
	AudioMan.sfx("blip" if ok else "alert")
	get_tree().create_timer(1.8).timeout.connect(func(): done.emit({"ok": ok, "alert": alert}))

func _process(delta: float) -> void:
	if finished: return
	var looking_away := Input.is_action_pressed("down")
	# взгляд Рэя
	if glance > 0:
		glance -= delta
		if not looking_away:
			alert += delta * (1.35 if params.get("wary", false) else 0.9)
			if alert >= 1.0:
				_finish(false, "Рэй встречается с тобой глазами. «Чё уставился?» — и замолкает. Сегодня уже ничего не скажет."); return
		if glance <= 0:
			glance_in = randf_range(2.4, 4.2) * mult
			info.text = "Отвернулся. Слушай дальше."
	elif warn > 0:
		warn -= delta
		if warn <= 0: glance = randf_range(1.0, 1.6)
	else:
		glance_in -= delta
		if glance_in <= 0:
			warn = 0.55 * mult
			info.text = "Рэй косится в твою сторону! Держи S."
	# поток реплик
	tick -= delta
	if tick <= 0:
		tick = 1.5
		if randf() < 0.35:
			_push(NOISE[randi() % NOISE.size()], false, false, false)
		elif ray_i < RAY_LINES.size():
			var ln: Array = RAY_LINES[ray_i]; ray_i += 1
			_push(ln[0], true, ln[1], looking_away)
		else:
			if keys_known() >= 2:
				_finish(true, "Хватит. Он сам всё сказал — при свидетеле. При мне.")
			else:
				_finish(false, "Рэй расплачивается и уходит. В голове — футбол и тёплое пиво. Не то.")
			return
	port.modulate = Color(1, 0.8, 0.8) if glance > 0 else Color(0.75, 0.75, 0.8)
	queue_redraw()

func _draw() -> void:
	draw_string(UI.font, Vector2(24, 116), "Насторожен", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)
	draw_rect(Rect2(24, 120, 72, 5), UI.DARK)
	draw_rect(Rect2(24, 120, 72 * clampf(alert, 0, 1), 5), UI.BLOOD)
	if warn > 0 or glance > 0:
		draw_string(UI.font_bold, Vector2(24, 140), "СМОТРИТ!" if glance > 0 else "оборачивается…", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.BLOOD if glance > 0 else UI.YELLOW)
	if Input.is_action_pressed("down"):
		draw_string(UI.font, Vector2(24, 156), "ты смотришь в стакан", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.SAND)

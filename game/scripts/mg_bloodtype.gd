extends Control
## Гель-электрофорез: прогони гель до зелёной зоны, затем найди совпадающую дорожку.
## Образец старый: одна полоса выпала, есть бледная полоса-загрязнение, а подозреваемые —
## родня и делят часть полос. Клик по гелю — линейка-ориентир. Может не совпасть ни с кем.

signal done(res: Dictionary)
var params := {}
var lanes: Array = []        # {name, bands:[mobility]}
var answer := 0
var run := 0.0               # 0..1 — сколько прошёл гель
var phase := "run"
var holding := false
var info: Label
var buttons: HBoxContainer
var ok := false
var tries := 0
var guides: Array = []      # y линий-ориентиров
var faint := -1.0           # подвижность бледной полосы образца
const GEL := Rect2(70, 30, 340, 170)

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bgc := ColorRect.new(); bgc.color = Color("1a2030"); UI.full(bgc); bgc.mouse_filter = Control.MOUSE_FILTER_IGNORE; bgc.show_behind_parent = true; add_child(bgc)
	var names: Array
	var allow_none := false
	if params.get("mode", "work") == "ray":
		names = ["Элена Кастильо (из дела)", "Рэй Кастильо", "Неизвестный донор"]
		answer = 0
	else:
		names = ["Подозреваемый А", "Подозреваемый Б", "Подозреваемый В"]
		answer = randi() % 3
		allow_none = randf() < 0.3
	for attempt in 50:
		lanes = []
		_gen(names, allow_none)
		if _valid(): break
	if allow_none or params.get("mode", "work") == "work":
		lanes.append({"name": "Нет совпадения", "bands": [], "none": true})
	var p := UI.panel(Color(UI.INK, 0.95)); p.position = Vector2(8, 206); p.custom_minimum_size = Vector2(464, 56); add_child(p)
	var v := VBoxContainer.new(); p.add_child(v)
	info = UI.label("", 8); info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size = Vector2(450, 0); v.add_child(info)
	buttons = HBoxContainer.new(); buttons.add_theme_constant_override("separation", 6); v.add_child(buttons)
	_set_phase("run")

func _set_phase(p: String) -> void:
	phase = p
	for c in buttons.get_children(): c.queue_free()
	match p:
		"run":
			info.text = "Держи ПРОБЕЛ (или мышь), чтобы гнать ток через гель. Останови, когда фронт в зелёной зоне. Пережжёшь — полосы уйдут с геля."
			buttons.add_child(UI.button("Стоп (Enter)", _stop))
		"compare":
			info.text = "Совпадает тот, у кого есть КАЖДАЯ чёткая полоса образца (бледная — грязь). Родня делит часть полос. Клик по гелю — линейка."
			for i in range(1, lanes.size()):
				buttons.add_child(UI.button(lanes[i].name, _pick.bind(i), 7))
		"result":
			var right: String = "ни с кем — образец чужой" if answer < 0 else lanes[answer + 1].name
			info.text = ("Верно: %s." % right) if ok else ("Ошибка. Правильно: %s." % right)
			buttons.add_child(UI.button("Готово", func(): done.emit({"ok": ok})))
	queue_redraw()

func _stop() -> void:
	if phase != "run": return
	if run < 0.55:
		info.text = "Рано: полосы слиплись. Гони дальше (держи пробел)."
		return
	_set_phase("compare")

func _pick(i: int) -> void:
	ok = (i - 1) == answer or (answer < 0 and lanes[i].get("none", false))
	tries += 1
	AudioMan.sfx("blip" if ok else "alert")
	_set_phase("result")

func _gen(names: Array, allow_none: bool) -> void:
	var base: Array = _rand_bands(5)
	for n in names:
		var b: Array = base.duplicate()
		# родственники: 2 полосы свои
		for k in 2:
			b[randi() % b.size()] = randf_range(0.15, 1.0)
		b.sort()
		lanes.append({"name": n, "bands": b})
	var src: Array
	if allow_none:
		answer = -1
		src = base.duplicate()
		src[randi() % src.size()] = randf_range(0.15, 1.0)
		src.sort()
	else:
		lanes[answer].bands = base.duplicate()
		src = base.duplicate()
	src.remove_at(randi() % src.size())          # деградация: одна полоса выпала
	faint = randf_range(0.15, 1.0)
	lanes.insert(0, {"name": "ОБРАЗЕЦ", "bands": src})

func _contains_all(lane: Array, smp: Array) -> bool:
	for b in smp:
		if not lane.has(b): return false
	return true

func _valid() -> bool:
	var smp: Array = lanes[0].bands
	for i in range(1, lanes.size()):
		var hit := _contains_all(lanes[i].bands, smp)
		if hit != (i - 1 == answer): return false
	return true

static func _rand_bands(n: int) -> Array:
	var b: Array = []
	while b.size() < n:
		var v := randf_range(0.15, 1.0)
		var near := false
		for q in b:
			if absf(q - v) < 0.07: near = true
		if not near: b.append(v)
	b.sort()
	return b

func _gui_input(event: InputEvent) -> void:
	if phase == "compare" and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var m := get_local_mouse_position()
		if GEL.has_point(m):
			for g in guides:
				if absf(g - m.y) < 3:
					guides.erase(g); queue_redraw(); return
			guides.append(m.y); AudioMan.sfx("tick", -8); queue_redraw()

func _process(delta: float) -> void:
	if phase == "run":
		holding = Input.is_action_pressed("confirm") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and get_local_mouse_position().y < 200
		if holding:
			run += delta * 0.22
			if Engine.get_process_frames() % 8 == 0: AudioMan.sfx("tick", -14)
		if run > 0.92:
			run = 0.0
			info.text = "Пережёг! Полосы ушли с геля. Новый гель — заново."
			AudioMan.sfx("alert")
		queue_redraw()
		if Input.is_action_just_pressed("interact"):
			_stop()

func _draw() -> void:
	draw_rect(GEL, Color("3b4a6b"))
	draw_rect(GEL, UI.STONE, false, 1.0)
	# зелёная зона фронта
	var z0 := GEL.position.y + GEL.size.y * 0.55; var z1 := GEL.position.y + GEL.size.y * 0.85
	draw_rect(Rect2(GEL.position.x - 10, z0, 6, z1 - z0), Color("1d7a3a"))
	draw_rect(Rect2(GEL.end.x + 4, z0, 6, z1 - z0), Color("1d7a3a"))
	var n := 0
	for l in lanes:
		if not l.get("none", false): n += 1
	var lw := GEL.size.x / n
	for i in n:
		var x := GEL.position.x + lw * i + lw * 0.2
		var w := lw * 0.6
		draw_rect(Rect2(x, GEL.position.y + 2, w, 4), UI.INK)
		var lab := (lanes[i].name as String)
		draw_string(UI.font, Vector2(x - 6, GEL.position.y - 4), lab.substr(0, 14), HORIZONTAL_ALIGNMENT_LEFT, w + 20, 6, UI.CREAM if i else UI.YELLOW)
		for b in lanes[i].bands:
			var travel: float = run * (0.35 + 0.65 * b)
			var y := GEL.position.y + 6 + travel * GEL.size.y
			var blur: float = 1.0 + max(0.0, 0.55 - run) * 10.0
			if y < GEL.end.y:
				draw_rect(Rect2(x, y, w, max(2.0, blur)), Color(0.95, 0.75, 0.35, clampf(0.9 - blur * 0.06, 0.2, 0.9)))
	# бледная полоса-загрязнение в образце
	var ft: float = run * (0.35 + 0.65 * faint)
	var fy := GEL.position.y + 6 + ft * GEL.size.y
	if fy < GEL.end.y and run > 0.3:
		draw_rect(Rect2(GEL.position.x + lw * 0.2, fy, lw * 0.6, 2), Color(0.95, 0.75, 0.35, 0.22))
	for g in guides:
		draw_line(Vector2(GEL.position.x, g), Vector2(GEL.end.x, g), Color(UI.CREAM, 0.5), 1.0)
	var front := GEL.position.y + 6 + run * GEL.size.y
	draw_line(Vector2(GEL.position.x, front), Vector2(GEL.end.x, front), Color(UI.TEAL, 0.6), 1.0)

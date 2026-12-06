extends Control
## Гель-электрофорез: прогони гель до зелёной зоны, затем найди совпадающую дорожку.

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
const GEL := Rect2(70, 30, 340, 170)

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bgc := ColorRect.new(); bgc.color = Color("1a2030"); UI.full(bgc); bgc.mouse_filter = Control.MOUSE_FILTER_IGNORE; bgc.show_behind_parent = true; add_child(bgc)
	var names: Array
	if params.get("mode", "work") == "ray":
		names = ["Элена Кастильо (из дела)", "Рэй Кастильо", "Неизвестный донор"]
		answer = 0
	else:
		names = ["Подозреваемый А", "Подозреваемый Б", "Подозреваемый В"]
		answer = randi() % 3
	for n in names:
		var b: Array = []
		for i in 5: b.append(randf_range(0.15, 1.0))
		b.sort()
		lanes.append({"name": n, "bands": b})
	lanes.insert(0, {"name": "ОБРАЗЕЦ", "bands": lanes[answer].bands.duplicate()})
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
			info.text = "Полосы разделились. Какая дорожка совпадает с ОБРАЗЦОМ?"
			for i in range(1, lanes.size()):
				buttons.add_child(UI.button(lanes[i].name, _pick.bind(i), 7))
		"result":
			info.text = ("Совпадение подтверждено: %s." % lanes[answer + 1].name) if ok else "Не совпадает. Результат неубедителен."
			buttons.add_child(UI.button("Готово", func(): done.emit({"ok": ok})))
	queue_redraw()

func _stop() -> void:
	if phase != "run": return
	if run < 0.55:
		info.text = "Рано: полосы слиплись. Гони дальше (держи пробел)."
		return
	_set_phase("compare")

func _pick(i: int) -> void:
	ok = (i - 1) == answer
	tries += 1
	AudioMan.sfx("blip" if ok else "alert")
	_set_phase("result")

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
	var n := lanes.size()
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
	var front := GEL.position.y + 6 + run * GEL.size.y
	draw_line(Vector2(GEL.position.x, front), Vector2(GEL.end.x, front), Color(UI.TEAL, 0.6), 1.0)

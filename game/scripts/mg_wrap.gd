extends Control
## Плёнка: растяни лист мышью так, чтобы закрыть меловой контур (зажми в одном углу, отпусти в другом),
## потом быстро прихвати скотчем четыре угла, пока плёнка не провисла. Дыры потом станут брызгами.

signal done(res: Dictionary)
var params := {}

const WALL := Rect2(40, 26, 400, 180)
const MAX_W := 230.0
const MAX_H := 150.0
var target := Rect2()
var phase := "stretch"       # stretch / tape / end
var dragging := false
var a := Vector2.ZERO
var b := Vector2.ZERO
var sheet := Rect2()
var corners: Array = []      # Vector2
var taped: Array = []        # bool
var tape_t := 0.0
var coverage := 0.0
var quality := 0.0
var info: Label
var t := 0.0

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.06, 0.06, 0.07, 0.96); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	var w := randf_range(150, 210); var h := randf_range(90, 130)
	target = Rect2(randf_range(WALL.position.x + 10, WALL.end.x - w - 10), randf_range(WALL.position.y + 10, WALL.end.y - h - 10), w, h)
	var p := UI.panel(Color(UI.INK, 0.95)); p.position = Vector2(8, 222); p.custom_minimum_size = Vector2(464, 42); add_child(p)
	info = UI.label("Меловой контур — куда долетят брызги. Зажми мышь в одном углу и растяни плёнку до другого. Рулон не бесконечный.", 8)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size = Vector2(450, 0); p.add_child(info)

func _clamp_sheet(p0: Vector2, p1: Vector2) -> Rect2:
	var d := p1 - p0
	d.x = clampf(d.x, -MAX_W, MAX_W); d.y = clampf(d.y, -MAX_H, MAX_H)
	var r := Rect2(p0, d).abs()
	return r.intersection(WALL)

func place(r: Rect2) -> void:
	sheet = r
	var inter := sheet.intersection(target)
	coverage = clampf(inter.get_area() / maxf(target.get_area(), 1.0), 0.0, 1.0)
	corners = [sheet.position, Vector2(sheet.end.x, sheet.position.y), sheet.end, Vector2(sheet.position.x, sheet.end.y)]
	taped = [false, false, false, false]
	phase = "tape"
	tape_t = 3.2 * Game.diff_mult("qte")
	AudioMan.sfx("plastic", -4)
	info.text = "Покрытие контура: %d%%. Скотч на углы — быстро, пока не провисла!" % int(coverage * 100)

func tape(i: int) -> void:
	if phase != "tape" or taped[i]: return
	taped[i] = true
	AudioMan.sfx("tick", -2, 1.3)
	if not taped.has(false): _end()

func _end() -> void:
	if phase == "end": return
	phase = "end"
	var n := 0
	for x in taped:
		if x: n += 1
	quality = coverage * (0.6 + 0.1 * n)
	var verdict := "Идеально — ни щели." if quality > 0.92 else ("Сойдёт. Пара щелей." if quality > 0.7 else "Дыры. Брызги найдут дорогу.")
	info.text = "%s (качество %d%%)" % [verdict, int(quality * 100)]
	get_tree().create_timer(1.3).timeout.connect(func(): done.emit({"ok": true, "q": quality}))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var m := get_local_mouse_position()
		if phase == "stretch":
			if event.pressed and WALL.has_point(m):
				dragging = true; a = m; b = m
			elif not event.pressed and dragging:
				dragging = false
				var r := _clamp_sheet(a, m)
				if r.size.x > 20 and r.size.y > 20: place(r)
		elif phase == "tape" and event.pressed:
			for i in 4:
				if m.distance_to(corners[i]) < 10: tape(i); break
	if event is InputEventMouseMotion and dragging:
		b = get_local_mouse_position()
	queue_redraw()

func _process(delta: float) -> void:
	t += delta
	if phase == "tape":
		tape_t -= delta
		if tape_t <= 0:
			_end()
	if Input.is_action_just_pressed("pause") and phase == "stretch":
		done.emit({"ok": false, "q": 0.0}); return
	queue_redraw()

func _draw() -> void:
	draw_rect(WALL, Color("6b6258"))
	for i in 9:
		draw_line(Vector2(WALL.position.x + i * 50, WALL.position.y), Vector2(WALL.position.x + i * 50 + 20, WALL.end.y), Color(0, 0, 0, 0.08), 3.0)
	# меловой контур
	var n := 24
	for i in n:
		if i % 2: continue
		var k0 := float(i) / n; var k1 := float(i + 1) / n
		for e in [[target.position, Vector2(target.end.x, target.position.y)], [Vector2(target.end.x, target.position.y), target.end], [target.end, Vector2(target.position.x, target.end.y)], [Vector2(target.position.x, target.end.y), target.position]]:
			draw_line(e[0].lerp(e[1], k0), e[0].lerp(e[1], k1), Color(0.95, 0.95, 0.9, 0.8), 1.0)
	if dragging:
		var r := _clamp_sheet(a, b)
		draw_rect(r, Color(0.85, 0.9, 0.95, 0.35))
		draw_rect(r, Color(0.9, 0.95, 1.0, 0.7), false, 1.0)
	if phase != "stretch":
		var sag := 0.0
		if phase == "tape": sag = (1.0 - tape_t / (3.2 * Game.diff_mult("qte"))) * 6.0
		var r2 := Rect2(sheet.position + Vector2(0, sag * 0.5), sheet.size)
		draw_rect(r2, Color(0.85, 0.9, 0.95, 0.4))
		draw_rect(r2, Color(0.9, 0.95, 1.0, 0.8), false, 1.0)
		for i in 4:
			var c: Vector2 = corners[i]
			if taped[i]:
				draw_rect(Rect2(c - Vector2(6, 3), Vector2(12, 6)), Color("c8b98a"))
			elif phase == "tape":
				draw_arc(c, 7 + sin(t * 10) * 1.5, 0, TAU, 16, UI.YELLOW, 1.5)
	if phase == "tape":
		draw_rect(Rect2(140, 212, 200, 4), UI.DARK)
		draw_rect(Rect2(140, 212, 200 * clampf(tape_t / (3.2 * Game.diff_mult("qte")), 0, 1), 4), UI.TEAL)

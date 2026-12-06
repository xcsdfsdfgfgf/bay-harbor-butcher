extends Control
## Анализ брызг: по форме капли натяни нить к источнику, укажи точку(и) удара,
## затем по высоте на рулетке реши, в какой позе была жертва. Каждый день — своё дело.

signal done(res: Dictionary)
var params := {}
var origins: Array = []      # точки удара (1 или 2)
var origin := Vector2.ZERO   # первая — для совместимости
var posture := ""            # stand / kneel / lie — правильный ответ
var picked_posture := ""
var drops: Array = []        # {pos, dir, len, src}
var strings: Array = []      # углы, выбранные игроком
var guesses: Array = []
var cur := 0
var phase := "strings"
var guess := Vector2.INF
var info: Label
var btns: HBoxContainer
var score := 0.0
var err_px := 0.0
var noise_dots: Array = []
var bg: TextureRect
const FLOOR_Y := 215.0
const TOP_Y := 30.0           # 200 см

const POSTURE_TXT := {"stand": "стояла", "kneel": "на коленях", "lie": "лежала"}
const POSTURE_Y := {"stand": [48.0, 74.0], "kneel": [112.0, 138.0], "lie": [168.0, 190.0]}

static func cm(y: float) -> int:
	return int((FLOOR_Y - y) / (FLOOR_Y - TOP_Y) * 200.0)

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	bg = TextureRect.new(); bg.texture = load("res://assets/ui/spatter_wall.png"); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true
	add_child(bg)
	var n: int = params.get("drops", 3)
	var nsrc: int = params.get("sources", 1)
	posture = ["stand", "kneel", "lie"][randi() % 3]
	for s in nsrc:
		var yr: Array = POSTURE_Y[posture]
		var o := Vector2(randf_range(130, 210) + s * 140, randf_range(yr[0], yr[1]))
		origins.append(o)
	origin = origins[0]
	for i in n:
		var src := i % nsrc
		var o: Vector2 = origins[src]
		var per := ceili(float(n) / nsrc)
		var base_ang := 0.7 + src * 2.1
		var a := base_ang + TAU * (i / nsrc) / per + randf_range(-0.35, 0.35)
		var dist := randf_range(65, 115)
		var p := o + Vector2(cos(a), sin(a)) * dist
		p.x = clampf(p.x, 40, 450); p.y = clampf(p.y, 30, 210)
		if p.distance_to(o) < 30: p = o + Vector2(cos(a), sin(a)) * 45
		drops.append({"pos": p, "dir": (p - o).normalized(), "len": randf_range(7, 11), "src": src})
	for i in 40:
		var o2: Vector2 = origins[randi() % nsrc]
		noise_dots.append([o2 + Vector2(randf_range(-160, 160), randf_range(-90, 90)), randf_range(0.6, 1.8)])
	var p := UI.panel(Color(UI.INK, 0.92)); p.position = Vector2(8, 222); p.custom_minimum_size = Vector2(464, 42); add_child(p)
	var v := VBoxContainer.new(); p.add_child(v)
	info = UI.label("", 8); info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size = Vector2(450, 0); v.add_child(info)
	btns = HBoxContainer.new(); btns.add_theme_constant_override("separation", 6); v.add_child(btns)
	_update_info()
	AudioMan.sfx("camera", -6)

func _update_info() -> void:
	for c in btns.get_children(): c.queue_free()
	match phase:
		"strings":
			var extra := "" if origins.size() == 1 else " Ударов было ДВА — капли от разных."
			info.text = "Хвост капли указывает ОТ источника. Нить от капли %d/%d к месту удара — клик.%s" % [cur + 1, drops.size(), extra]
		"point":
			if origins.size() == 1:
				info.text = "Нити натянуты. Кликни туда, где они сходятся — это точка удара."
			else:
				info.text = "Нити сходятся в двух местах. Отметь точку удара %d/2." % (guesses.size() + 1)
		"posture":
			info.text = "Сверь высоту точки удара с рулеткой слева (см). Жертва в момент удара…"
			for k in ["stand", "kneel", "lie"]:
				btns.add_child(UI.button(POSTURE_TXT[k], _posture.bind(k), 8))
		"result":
			var ok := picked_posture == posture
			info.text = "Ошибка: %d px. Поза: %s%s. Оценка: %d%%. Клик — закончить." % [int(err_px), POSTURE_TXT[posture], "" if ok else " (ты сказал «%s»)" % POSTURE_TXT[picked_posture], int(score * 100)]

func _avg(arr: Array) -> Vector2:
	var s := Vector2.ZERO
	for g in arr: s += g
	return s / maxf(1, arr.size())

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var m := get_local_mouse_position()
		match phase:
			"strings":
				var d: Dictionary = drops[cur]
				strings.append((m - d.pos).angle())
				AudioMan.sfx("tick", -4)
				cur += 1
				if cur >= drops.size(): phase = "point"
			"point":
				if m.y > 220: return
				guesses.append(m)
				guess = m
				AudioMan.sfx("tick", -2)
				if guesses.size() >= origins.size():
					phase = "posture"
			"posture":
				return
			"result":
				done.emit({"score": score})
				return
		_update_info()
		queue_redraw()

func _posture(k: String) -> void:
	picked_posture = k
	_score()
	phase = "result"
	AudioMan.sfx("blip" if k == posture else "alert")
	_update_info()
	queue_redraw()

func _score() -> void:
	var err_ang := 0.0
	for i in drops.size():
		var o: Vector2 = origins[drops[i].src]
		var true_a: float = (o - drops[i].pos).angle()
		err_ang += abs(rad_to_deg(angle_difference(strings[i], true_a)))
	err_ang /= drops.size()
	# точки: сопоставить каждую отметку с ближайшим источником (лучшее из перестановок)
	if origins.size() == 1:
		err_px = guesses[0].distance_to(origins[0])
	else:
		var a: float = guesses[0].distance_to(origins[0]) + guesses[1].distance_to(origins[1])
		var b: float = guesses[0].distance_to(origins[1]) + guesses[1].distance_to(origins[0])
		err_px = minf(a, b) / 2.0
	score = clampf(1.0 - err_ang / 40.0 - err_px / 90.0, 0.0, 1.0)
	if picked_posture != posture: score *= 0.55

func _draw() -> void:
	# рулетка
	draw_rect(Rect2(6, TOP_Y, 14, FLOOR_Y - TOP_Y), Color(UI.YELLOW, 0.85))
	for h in range(0, 201, 20):
		var y := FLOOR_Y - h / 200.0 * (FLOOR_Y - TOP_Y)
		draw_line(Vector2(6, y), Vector2(14 if h % 40 else 20, y), UI.INK, 1.0)
		if h % 40 == 0:
			draw_string(UI.font_bold, Vector2(22, y + 3), str(h), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.INK)
	var blood := Color("7d1418")
	for nd in noise_dots:
		draw_circle(nd[0], nd[1], blood)
	for d in drops:
		var p: Vector2 = d.pos; var dir: Vector2 = d.dir
		var perp := Vector2(-dir.y, dir.x)
		var L: float = d.len
		var pts := PackedVector2Array()
		for i in 16:
			var a := TAU * i / 16.0
			pts.append(p + dir * cos(a) * L * 0.55 + perp * sin(a) * 2.6)
		draw_colored_polygon(pts, blood)
		draw_line(p + dir * L * 0.5, p + dir * (L * 0.5 + 6), blood, 1.2)
		draw_circle(p + dir * (L * 0.5 + 8), 0.9, blood)
		draw_circle(p + dir * (L * 0.5 + 11), 0.6, blood)
	var col := Color("b3242b")
	for i in strings.size():
		var d: Dictionary = drops[i]
		var a: float = strings[i]
		draw_line(d.pos, d.pos + Vector2(cos(a), sin(a)) * 420, Color(col, 0.85), 1.0)
		draw_circle(d.pos, 2.0, UI.INK)
	if phase == "strings" and cur < drops.size():
		var d: Dictionary = drops[cur]
		var m := get_local_mouse_position()
		draw_line(d.pos, d.pos + (m - d.pos).normalized() * 420, Color(col, 0.45), 1.0)
		draw_arc(d.pos, 14, 0, TAU, 24, Color(UI.YELLOW, 0.8), 1.0)
	for g in guesses:
		draw_circle(g, 3, UI.BLUE)
		if phase == "posture":
			draw_dashed_line(Vector2(20, g.y), g, Color(UI.YELLOW, 0.6), 1.0, 3.0)
	if phase == "result":
		for o in origins:
			draw_arc(o, 6, 0, TAU, 24, Color("1d7a3a"), 2.0)

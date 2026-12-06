extends Control
## Анализ брызг: по форме капли натяни нить к источнику, затем укажи точку удара.

signal done(res: Dictionary)
var params := {}
var origin := Vector2.ZERO
var drops: Array = []        # {pos, dir, len}
var strings: Array = []      # углы, выбранные игроком
var cur := 0
var phase := "strings"
var guess := Vector2.INF
var info: Label
var score := 0.0
var noise_dots: Array = []
var bg: TextureRect

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	bg = TextureRect.new(); bg.texture = load("res://assets/ui/spatter_wall.png"); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true
	add_child(bg)
	var n: int = params.get("drops", 3)
	origin = Vector2(randf_range(150, 300), randf_range(70, 150))
	var base_ang := randf_range(0, TAU)
	for i in n:
		var a := base_ang + TAU * i / n + randf_range(-0.4, 0.4)
		var dist := randf_range(70, 125)
		var p := origin + Vector2(cos(a), sin(a)) * dist
		p.x = clampf(p.x, 30, 450); p.y = clampf(p.y, 30, 215)
		drops.append({"pos": p, "dir": (p - origin).normalized(), "len": randf_range(7, 11)})
	for i in 40:
		noise_dots.append([origin + Vector2(randf_range(-160, 160), randf_range(-90, 90)), randf_range(0.6, 1.8)])
	var p := UI.panel(Color(UI.INK, 0.92)); p.position = Vector2(8, 236); p.custom_minimum_size = Vector2(464, 28); add_child(p)
	info = UI.label("", 8); info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size = Vector2(450, 0); p.add_child(info)
	_update_info()
	AudioMan.sfx("camera", -6)

func _update_info() -> void:
	match phase:
		"strings": info.text = "Брызги крови. Хвост капли указывает ОТ источника. Наведи нить от капли %d/%d к месту удара и кликни." % [cur + 1, drops.size()]
		"point": info.text = "Нити натянуты. Кликни туда, где они сходятся — это точка удара."
		"result": info.text = "Ошибка: %d px. Оценка: %d%%. Клик — закончить." % [int(guess.distance_to(origin)), int(score * 100)]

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
				guess = m
				var err_ang := 0.0
				for i in drops.size():
					var true_a: float = (origin - drops[i].pos).angle()
					err_ang += abs(rad_to_deg(angle_difference(strings[i], true_a)))
				err_ang /= drops.size()
				score = clampf(1.0 - err_ang / 40.0 - guess.distance_to(origin) / 90.0, 0.0, 1.0)
				phase = "result"
				AudioMan.sfx("blip")
			"result":
				done.emit({"score": score})
				return
		_update_info()
		queue_redraw()

func _draw() -> void:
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
	if phase == "result":
		draw_circle(guess, 3, UI.BLUE)
		draw_arc(origin, 6, 0, TAU, 24, Color("1d7a3a"), 2.0)
		draw_line(guess, origin, UI.BLUE, 1.0)

extends Control
## Драка: жми показанные стрелки вовремя, затем долби E, чтобы вогнать шприц.

signal done(res: Dictionary)
var params := {}
const KEYS := ["up", "down", "left", "right"]
const GLYPH := {"up": "ВВЕРХ (W)", "down": "ВНИЗ (S)", "left": "ВЛЕВО (A)", "right": "ВПРАВО (D)"}
var cur := ""
var timer := 0.0
var limit := 1.1
var wins := 0
var fails := 0
var phase := "qte"
var mash := 0
var mash_t := 0.0
var shake := 0.0
var lbl: Label
var info: Label
var port: TextureRect

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.1, 0.02, 0.03, 0.92); UI.full(bg); bg.show_behind_parent = true; add_child(bg)
	port = TextureRect.new(); port.texture = UI.portrait("ray"); port.position = Vector2(200, 30); port.size = Vector2(80, 80)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(port)
	lbl = UI.label("", 18, UI.CREAM, true); lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lbl.position = Vector2(140, 120); lbl.size = Vector2(200, 40); add_child(lbl)
	info = UI.label("", 8, UI.SAND); info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; info.position = Vector2(40, 210); info.size = Vector2(400, 30)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(info)
	limit = 1.1 * Game.diff_mult("qte")
	_next()

func _next() -> void:
	cur = KEYS[randi() % 4]
	timer = limit
	lbl.text = GLYPH[cur]
	info.text = "Рэй вцепился в тебя! Успей нажать. Победы %d/5, промахи %d/3" % [wins, fails]

func _process(delta: float) -> void:
	shake = max(0.0, shake - delta * 4)
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 4
	if phase == "qte":
		timer -= delta
		for k in KEYS:
			if Input.is_action_just_pressed(k):
				if k == cur:
					wins += 1; AudioMan.sfx("punch", -2)
				else:
					fails += 1; shake = 1.0; AudioMan.sfx("punch", -2, 0.7)
				_check(); return
		if timer <= 0:
			fails += 1; shake = 1.0; AudioMan.sfx("punch", 0, 0.6); _check()
	elif phase == "mash":
		mash_t -= delta
		if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("confirm"):
			mash += 1; shake = 0.4; AudioMan.sfx("tick", -6)
		lbl.text = "E ×%d" % (12 - mash)
		info.text = "Шприц у шеи! Долби E! (%.1f с)" % max(0.0, mash_t)
		if mash >= 12:
			AudioMan.sfx("inject"); done.emit({"ok": true})
		elif mash_t <= 0:
			done.emit({"ok": false})
	queue_redraw()

func _check() -> void:
	if fails >= 3:
		info.text = "Он вырвался!"
		done.emit({"ok": false}); return
	if wins >= 5:
		phase = "mash"; mash_t = 3.2 * Game.diff_mult("qte"); mash = 0; return
	_next()

func _draw() -> void:
	if phase == "qte":
		var w := 160.0 * clampf(timer / limit, 0, 1)
		draw_rect(Rect2(160, 168, 160, 6), UI.DARK)
		draw_rect(Rect2(160, 168, w, 6), UI.BLOOD)

extends Control
## «Тики»: подсыпать транквилизатор в ром Рэя. Бармен, Рэй и посетитель то смотрят, то отворачиваются.
## Держи ПРОБЕЛ/E, пока никто не смотрит. Заметят — всё, сорвалось.

signal done(res: Dictionary)
var params := {}

var watchers: Array = []   # {name, who, look, t, warn}
var poured := 0.0
const NEED := 1.6
var finished := false
var info: Label
var t := 0.0

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.14, 0.06, 0.1, 0.96); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	var names := [["Бармен", "bartender"], ["Рэй", "ray"], ["Посетитель", "homeless"]]
	for i in 3:
		var p := TextureRect.new(); p.texture = UI.portrait(names[i][1]); p.position = Vector2(60 + i * 130, 30); p.size = Vector2(64, 64)
		p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(p)
		watchers.append({"name": names[i][0], "look": i == 1, "t": randf_range(1.2, 2.6), "warn": 0.0, "port": p})
	var pnl := UI.panel(Color(UI.INK, 0.95)); pnl.position = Vector2(8, 222); pnl.custom_minimum_size = Vector2(464, 42); add_child(pnl)
	info = UI.label("Ром «от заведения» для Рэя стоит на стойке. Держи ПРОБЕЛ, пока все отвернулись. Отпусти, если кто-то поворачивается.", 8)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size = Vector2(450, 0); pnl.add_child(info)

func step(delta: float, pouring: bool) -> void:
	if finished: return
	t += delta
	for w in watchers:
		w.t -= delta
		if w.warn > 0:
			w.warn -= delta
			if w.warn <= 0:
				w.look = true; w.t = randf_range(0.9, 1.8)
		elif w.t <= 0:
			if w.look:
				w.look = false; w.t = randf_range(1.6, 3.2)
			else:
				w.warn = 0.45 * Game.diff_mult("qte")
	if pouring:
		for w in watchers:
			if w.look:
				_end(false, w.name); return
		poured += delta
		if Engine.get_process_frames() % 18 == 0: AudioMan.sfx("pour", -8)
		if poured >= NEED:
			_end(true, "")

func _end(ok: bool, who: String) -> void:
	finished = true
	if ok:
		info.text = "Порошок растворился. Бармен ставит стакан перед Рэем. «От заведения, амиго». Через полчаса его поведёт."
		AudioMan.sfx("blip")
	else:
		info.text = "%s смотрит прямо на твою руку над чужим стаканом. Ты делаешь вид, что поправляешь салфетку. Поздно." % who
		AudioMan.sfx("alert")
	get_tree().create_timer(1.6).timeout.connect(func(): done.emit({"ok": ok, "seen_by": who}))

func _process(delta: float) -> void:
	if finished: return
	step(delta, t > 0.6 and Input.is_action_pressed("confirm"))
	for w in watchers:
		var p: TextureRect = w.port
		p.modulate = Color(1, 0.5, 0.5) if w.look else (Color(1, 0.9, 0.5) if w.warn > 0 else Color(0.55, 0.55, 0.6))
	queue_redraw()

func _draw() -> void:
	for i in watchers.size():
		var w: Dictionary = watchers[i]
		var x := 92.0 + i * 130
		var txt := "СМОТРИТ" if w.look else ("поворачивается…" if w.warn > 0 else "отвернулся")
		draw_string(UI.font_bold, Vector2(x - 46, 110), txt, HORIZONTAL_ALIGNMENT_CENTER, 92, 8, UI.BLOOD if w.look else (UI.YELLOW if w.warn > 0 else UI.SAND))
	draw_rect(Rect2(140, 150, 200, 8), UI.DARK)
	draw_rect(Rect2(140, 150, 200 * clampf(poured / NEED, 0, 1), 8), UI.TEAL)
	draw_string(UI.font, Vector2(140, 146), "Порошок в стакане", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)

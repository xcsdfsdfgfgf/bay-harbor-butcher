extends Control
## Диалог с портретом, печатной машинкой и выбором (мышь или 1–4).

signal finished

var nodes: Array = []
var idx := 0
var port: TextureRect
var name_lbl: Label
var text_lbl: RichTextLabel
var choice_box: VBoxContainer
var chars := 0.0
var typing := false
var waiting_choice := false
var shown: Array = []   # варианты, реально показанные игроку (с учётом need_flag/not_flag)
var speed := 45.0
var panel_box: PanelContainer
const TINT := {"doakes": "c0461f", "deb": "4f9a94", "rita": "c85a7c", "laguerta": "673347", "masuka": "e0c25a",
	"ray": "8f1d22", "bartender": "a5845a", "homeless": "6b7b39", "harry": "7d8cc4", "dexter": "847f7f"}

func setup(id: String) -> void:
	nodes = Data.DIALOGS[id]

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var d := UI.dim(0.35); add_child(d)
	var p := UI.panel(Color(UI.INK, 0.96), UI.STONE)
	panel_box = p
	p.position = Vector2(24, 150); p.custom_minimum_size = Vector2(432, 112); p.size = Vector2(432, 112)
	add_child(p)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); p.add_child(h)
	port = TextureRect.new(); port.custom_minimum_size = Vector2(48, 48); port.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; h.add_child(port)
	var v := VBoxContainer.new(); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_theme_constant_override("separation", 3); h.add_child(v)
	name_lbl = UI.label("", 8, UI.TAN, true); v.add_child(name_lbl)
	text_lbl = UI.rich("", 9); text_lbl.custom_minimum_size = Vector2(360, 0); v.add_child(text_lbl)
	choice_box = VBoxContainer.new(); choice_box.add_theme_constant_override("separation", 2); v.add_child(choice_box)
	idx = 0
	_show()

func _find(id: String) -> int:
	for i in nodes.size():
		if nodes[i].get("id", "") == id:
			return i
	return -1

func _show() -> void:
	# пропуск узлов с условием
	while idx < nodes.size() and nodes[idx].has("cond_flag") and not Game.has(nodes[idx].cond_flag):
		idx += 1
	if idx >= nodes.size():
		_end(); return
	var n: Dictionary = nodes[idx]
	for c in choice_box.get_children():
		c.queue_free()
	var who: String = n.get("who", "")
	port.texture = UI.portrait(who)
	name_lbl.text = Data.NAMES.get(who, "")
	text_lbl.text = n.get("text", "")
	text_lbl.visible_characters = 0
	chars = 0.0
	typing = true
	AudioMan.stop_voice()
	speed = 45.0
	if n.get("text", "") != "":
		var vl := AudioMan.voice(who, n.text)
		if vl > 0.0: speed = n.text.length() / max(vl * 0.85, 0.4)
	_theme_for(who)
	waiting_choice = false
	if n.has("fx") and not n.has("choices"):
		apply_fx(n.fx)
	if n.get("text", "") == "" and n.has("choices"):
		typing = false
		_show_choices()

func _show_choices() -> void:
	var n: Dictionary = nodes[idx]
	waiting_choice = true
	shown.clear()
	var i := 1
	for ch in n.choices:
		if ch.has("need_flag") and not Game.has(ch.need_flag): continue
		if ch.has("not_flag") and Game.has(ch.not_flag): continue
		var b := UI.button("%d. %s" % [i, ch.t], _pick.bind(ch), 8)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(360, 0)
		choice_box.add_child(b)
		shown.append(ch)
		i += 1
	if choice_box.get_child_count() > 0:
		(choice_box.get_child(0) as Button).call_deferred("grab_focus")

func _pick(ch: Dictionary) -> void:
	if ch.has("fx"):
		apply_fx(ch.fx)
	var nx := _find(ch.get("next", ""))
	idx = nx if nx >= 0 else idx + 1
	_show()

func _advance() -> void:
	var n: Dictionary = nodes[idx]
	if n.get("end", false):
		_end(); return
	if n.has("next"):
		var nx := _find(n.next)
		idx = nx if nx >= 0 else idx + 1
	else:
		idx += 1
	_show()

func _theme_for(who: String) -> void:
	var c := Color(TINT.get(who, "847f7f"))
	var st := UI.style(Color(UI.INK, 0.96).lerp(c, 0.12), c, 2, 6)
	st.border_width_left = 6
	panel_box.add_theme_stylebox_override("panel", st)
	name_lbl.add_theme_color_override("font_color", c.lightened(0.35))

func _end() -> void:
	AudioMan.stop_voice()
	finished.emit()
	queue_free()

func _process(delta: float) -> void:
	if typing:
		chars += delta * speed
		text_lbl.visible_characters = int(chars)
		if int(chars) % 3 == 0:
			pass
		if chars >= text_lbl.get_total_character_count():
			typing = false
			if nodes[idx].has("choices"):
				_show_choices()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") or event.is_action_pressed("confirm") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		get_viewport().set_input_as_handled()
		if typing:
			chars = 9999
		elif not waiting_choice:
			_advance()
	for i in 4:
		if event.is_action_pressed("c%d" % (i + 1)) and waiting_choice:
			if i < shown.size():
				get_viewport().set_input_as_handled()
				_pick(shown[i])

static func apply_fx(fx: Dictionary) -> void:
	if fx.has("mask"): Game.add_mask(fx.mask, "")
	if fx.has("susp"): Game.add_suspicion(fx.susp, "")
	if fx.has("urge"): Game.add_urge(fx.urge)
	if fx.has("flag"): Game.set_flag(fx.flag)
	if fx.has("clue"): Game.add_clue(fx.clue)
	if fx.has("trace"): Game.add_trace(fx.trace, 1)
	if fx.has("learn"): Game.learn_schedule(fx.learn)
	if fx.has("mono"): Game.mono(fx.mono)
	if fx.has("time"): Game.advance(int(fx.time))

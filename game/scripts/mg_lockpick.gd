extends Control
## Взлом замка: выбери штифт (A/D), поднимай (держи W), отпусти в светлой зоне. Шум выдаёт.

signal done(res: Dictionary)
var params := {}
var pins: Array = []         # {h, target, win, set}
var sel := 0
var noise := 0.0
var info: Label
var t := 0.0

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dm := UI.dim(0.88); dm.show_behind_parent = true; add_child(dm)
	var diff: int = params.get("diff", 1)
	var n := 3 + diff
	for i in n:
		pins.append({"h": 0.0, "target": randf_range(0.45, 0.8), "win": [0.16, 0.12, 0.09][clampi(diff, 0, 2)], "set": false})
	var p := UI.panel(Color(UI.INK, 0.95)); p.position = Vector2(60, 214); p.custom_minimum_size = Vector2(360, 40); add_child(p)
	info = UI.label("A/D — выбрать штифт · держи W — поднимать · отпусти в светлой зоне · Esc — бросить", 8)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size = Vector2(350, 0); p.add_child(info)

func _process(delta: float) -> void:
	t += delta
	if Input.is_action_just_pressed("left"): sel = (sel - 1 + pins.size()) % pins.size(); AudioMan.sfx("tick", -10)
	if Input.is_action_just_pressed("right"): sel = (sel + 1) % pins.size(); AudioMan.sfx("tick", -10)
	if Input.is_action_just_pressed("pause"):
		done.emit({"ok": false, "loud": noise}); return
	var pin: Dictionary = pins[sel]
	if not pin.set:
		if Input.is_action_pressed("up") or Input.is_action_pressed("confirm"):
			pin.h = minf(1.0, pin.h + delta * 0.75)
			if pin.h >= 1.0:
				pin.h = 0.0; noise += 0.18; AudioMan.sfx("punch", -10)
				info.text = "Перегнул — штифт сорвался. Шум!"
		elif pin.h > 0.02:
			if abs(pin.h - pin.target) <= pin.win / 2.0:
				pin.set = true; AudioMan.sfx("tick", 0, 1.4)
				for q in pins:
					if not q.set: sel = pins.find(q); break
			else:
				noise += 0.08; AudioMan.sfx("tick", -6, 0.7)
				pin.h = 0.0
	var all := true
	for q in pins:
		if not q.set: all = false
	if all:
		AudioMan.sfx("unlock")
		done.emit({"ok": true, "loud": noise}); return
	if noise >= 1.0:
		info.text = "Слишком громко. Ты отходишь от двери."
		done.emit({"ok": false, "loud": noise}); return
	queue_redraw()

func _draw() -> void:
	var n := pins.size()
	var x0 := 240.0 - n * 22.0
	draw_rect(Rect2(x0 - 20, 60, n * 44 + 40, 130), Color("847f7f"))
	draw_rect(Rect2(x0 - 16, 64, n * 44 + 32, 122), Color("5a5a63"))
	draw_string(UI.font, Vector2(x0 - 16, 54), "Шум", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.CREAM)
	draw_rect(Rect2(x0 + 14, 47, 120, 6), UI.DARK)
	draw_rect(Rect2(x0 + 14, 47, 120 * clampf(noise, 0, 1), 6), UI.BLOOD)
	for i in n:
		var p: Dictionary = pins[i]
		var x := x0 + i * 44 + 8
		draw_rect(Rect2(x, 72, 26, 108), Color("3e3d4c"))
		var zy: float = 176 - (p.target + p.win / 2.0) * 100
		draw_rect(Rect2(x, zy, 26, p.win * 100), Color(0.94, 0.9, 0.75, 0.35))
		var py: float = 176 - p.h * 100 if not p.set else 176 - p.target * 100
		draw_rect(Rect2(x + 6, py, 14, 176 - py), Color("cead73") if not p.set else Color("84ad42"))
		draw_rect(Rect2(x + 6, py - 4, 14, 4), Color("a5845a"))
		if i == sel:
			draw_rect(Rect2(x - 2, 182, 30, 3), UI.CREAM)
			draw_line(Vector2(x + 13, 200), Vector2(x + 13, 186), UI.CREAM, 2.0)
	draw_line(Vector2(x0 - 40, 200), Vector2(x0 + sel * 44 + 21, 200), Color("c0c0c8"), 2.0)

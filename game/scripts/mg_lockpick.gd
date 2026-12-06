extends Control
## Взлом замка: выбери штифт (A/D), поднимай (держи W), отпусти в светлой зоне. Шум выдаёт.
## Штифты бывают разные: тугие (ползут медленно) и «катушки» (ложная посадка — ослабь S и подними снова).
## Посреди взлома может загореться свет / залаять собака — замри, иначе шум.

signal done(res: Dictionary)
var params := {}
var pins: Array = []         # {h, target, win, set}
var sel := 0
var noise := 0.0
var info: Label
var t := 0.0
var freeze_at := 0.0
var freeze := 0.0
var freeze_done := false
var freeze_txt := ""
const FREEZE_TXT := ["В окне загорелся свет. Замри!", "Залаяла собака через забор. Не шевелись!", "Шаги на тротуаре. Замри!", "Мимо медленно едет машина. Замри!"]

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dm := UI.dim(0.88); dm.show_behind_parent = true; add_child(dm)
	var diff: int = params.get("diff", 1)
	var n := 3 + diff
	for i in n:
		var kind := "std"
		var r := randf()
		if diff >= 2 and r < 0.35: kind = "spool"
		elif r < 0.25 + diff * 0.05: kind = "sticky"
		pins.append({"h": 0.0, "target": randf_range(0.45, 0.8), "win": [0.16, 0.12, 0.09][clampi(diff, 0, 2)], "set": false, "kind": kind, "false_set": false, "spool_done": false})
	freeze_at = randf_range(3.5, 8.0)
	var p := UI.panel(Color(UI.INK, 0.95)); p.position = Vector2(60, 214); p.custom_minimum_size = Vector2(360, 40); add_child(p)
	info = UI.label("A/D — штифт · держи W — поднимать · отпусти в светлой зоне · S — ослабить (катушка) · Esc — бросить", 8)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size = Vector2(350, 0); p.add_child(info)

func _process(delta: float) -> void:
	t += delta
	# внешнее событие: замри
	if not freeze_done and t >= freeze_at and freeze <= 0.0:
		freeze = 2.0 * (1.2 if params.get("diff", 1) < 2 else 1.0); freeze_done = true
		freeze_txt = FREEZE_TXT[randi() % FREEZE_TXT.size()]
		info.text = freeze_txt
		AudioMan.sfx("alert", -8)
	if freeze > 0.0:
		freeze -= delta
		for a in ["left", "right", "up", "down", "confirm"]:
			if Input.is_action_just_pressed(a):
				noise += 0.3; AudioMan.sfx("punch", -8)
				info.text = "Дёрнулся — шорох у двери!"
				freeze = 0.0
		if freeze <= 0.0 and noise < 1.0:
			info.text = "Тихо. Продолжай."
		queue_redraw()
		if noise >= 1.0:
			info.text = "Слишком громко. Ты отходишь от двери."
			done.emit({"ok": false, "loud": noise})
		return
	if Input.is_action_just_pressed("left"): sel = (sel - 1 + pins.size()) % pins.size(); AudioMan.sfx("tick", -10)
	if Input.is_action_just_pressed("right"): sel = (sel + 1) % pins.size(); AudioMan.sfx("tick", -10)
	if Input.is_action_just_pressed("pause"):
		done.emit({"ok": false, "loud": noise}); return
	var pin: Dictionary = pins[sel]
	if pin.false_set:
		if Input.is_action_just_pressed("down"):
			pin.false_set = false; pin.spool_done = true
			pin.h = maxf(0.0, pin.target - 0.18)
			AudioMan.sfx("tick", -4, 0.8)
			info.text = "Катушка провернулась. Теперь подними её ещё раз."
		elif Input.is_action_just_pressed("up"):
			pin.false_set = false; pin.h = 0.0; noise += 0.2; AudioMan.sfx("punch", -10)
			info.text = "Пережал катушку — сорвалась. Шум!"
	elif not pin.set:
		if Input.is_action_pressed("up") or Input.is_action_pressed("confirm"):
			pin.h = minf(1.0, pin.h + delta * (0.32 if pin.kind == "sticky" else 0.75))
			if pin.h >= 1.0:
				pin.h = 0.0; noise += 0.18; AudioMan.sfx("punch", -10)
				info.text = "Перегнул — штифт сорвался. Шум!"
		elif pin.h > 0.02:
			if abs(pin.h - pin.target) <= pin.win / 2.0 and pin.kind == "spool" and not pin.spool_done:
				pin.false_set = true; AudioMan.sfx("tick", -2, 0.9)
				info.text = "Ложная посадка! Цилиндр качнулся назад. Ослабь натяжение — S."
			elif abs(pin.h - pin.target) <= pin.win / 2.0:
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
		var pc := Color("cead73")
		if p.set: pc = Color("84ad42")
		elif p.false_set: pc = Color("e08a3a")
		elif p.kind == "sticky": pc = Color("b39a6a")
		draw_rect(Rect2(x + 6, py, 14, 176 - py), pc)
		if p.kind == "spool" and not p.set:
			draw_rect(Rect2(x + 9, py + 6, 8, 3), Color(UI.INK, 0.6))
		draw_rect(Rect2(x + 6, py - 4, 14, 4), Color("a5845a"))
		if i == sel:
			draw_rect(Rect2(x - 2, 182, 30, 3), UI.CREAM)
			draw_line(Vector2(x + 13, 200), Vector2(x + 13, 186), UI.CREAM, 2.0)
	if freeze > 0.0:
		draw_rect(Rect2(0, 0, 480, 270), Color(1.0, 0.85, 0.4, 0.12 + 0.05 * sin(t * 12)))
		draw_string(UI.font_bold, Vector2(0, 34), freeze_txt, HORIZONTAL_ALIGNMENT_CENTER, 480, 10, UI.YELLOW)
	draw_line(Vector2(x0 - 40, 200), Vector2(x0 + sel * 44 + 21, 200), Color("c0c0c8"), 2.0)

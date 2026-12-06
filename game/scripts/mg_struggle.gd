extends Control
## Драка с целью. Не «жми стрелку»: читай замах и уходи, вырывайся из захвата,
## перехватывай нож, не дай ему сбежать. Когда он выдохся — попади шприцем в шею.

signal done(res: Dictionary)
var params := {}

const MOVES := ["swing", "swing", "grab", "knife", "flee"]
var dex_hp := 3
var will := 100.0          # силы цели
var phase := "pause"       # pause / tele / act / counter / syringe / end
var move := ""
var side := ""             # left / right — откуда удар / куда бежит
var t := 0.0
var t_max := 1.0
var wriggle := 0
var last_w := ""
var lunge := 0.0           # позиция полосы удара ножом
var aim := 0.0             # шприц: фаза качания
var shots := 3
var shake := 0.0
var ray_off := Vector2.ZERO
var flash := 0.0
var mult := 1.0
var name_cap := "Рэй"
var lbl: Label
var info: Label
var port: TextureRect

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.1, 0.02, 0.03, 0.97); UI.full(bg); bg.show_behind_parent = true; add_child(bg)
	port = TextureRect.new(); port.texture = UI.portrait(params.get("who", "ray")); port.size = Vector2(96, 96)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(port)
	lbl = UI.label("", 14, UI.CREAM, true); lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lbl.position = Vector2(90, 150); lbl.size = Vector2(300, 30); add_child(lbl)
	info = UI.label("", 8, UI.SAND); info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; info.position = Vector2(40, 214); info.size = Vector2(400, 40)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(info)
	mult = Game.diff_mult("qte")
	_set_pause(0.8, "Он видит тебя. Читай его движения.")

# ---------------------------------------------------------------- логика
func _set_pause(d: float, txt := "") -> void:
	phase = "pause"; t = d; lbl.text = ""
	if txt != "": info.text = txt

func _pick_move() -> void:
	var pool: Array = MOVES.duplicate()
	if will > 60: pool.erase("flee")          # бежит, только когда проигрывает
	if will > 85: pool.erase("knife")         # за нож хватается не сразу
	move = pool[randi() % pool.size()]
	side = ["left", "right"][randi() % 2]
	phase = "tele"
	match move:
		"swing":
			t_max = randf_range(0.55, 0.9) * mult
			lbl.text = "Замах %s!" % ("слева" if side == "left" else "справа")
			info.text = "Уйди в другую сторону (%s) в момент удара — не раньше." % ("D" if side == "left" else "A")
		"grab":
			t_max = 0.5 * mult
			lbl.text = "Он кидается на тебя!"
			info.text = "Захват! Сейчас придётся вырываться."
		"knife":
			t_max = 0.9 * mult
			lbl.text = "Тянется к ножу!"
			info.text = "Отскочи (S), пока он не схватил нож."
		"flee":
			t_max = 0.7 * mult
			lbl.text = "Рвётся к %s!" % ("окну" if side == "left" else "двери")
			info.text = "Перекрой путь: %s." % ("A" if side == "left" else "D")
	t = t_max

func _hit_dex(txt: String) -> void:
	dex_hp -= 1; shake = 1.2; flash = 0.5
	AudioMan.sfx("punch", 0, 0.7)
	will = minf(100.0, will + 8.0)
	if dex_hp <= 0:
		phase = "end"; lbl.text = "Он вырвался!"; info.text = txt
		get_tree().create_timer(0.9).timeout.connect(func(): done.emit({"ok": false}))
		return
	_set_pause(0.7, txt + "  Здоровье: %d" % dex_hp)

func _counter_window() -> void:
	phase = "counter"; t = 0.75 * mult
	lbl.text = "Открылся! E"
	info.text = "Бей, пока он не опомнился."

func _hurt_ray(v: float, txt: String) -> void:
	will -= v; shake = 0.6; ray_off = Vector2(randf_range(-6, 6), -4)
	AudioMan.sfx("punch", -2)
	if will <= 0:
		will = 0
		phase = "syringe"; aim = 0.0; t = 0.0
		lbl.text = "Шприц!"
		info.text = "Он оседает. Попади в шею: E, когда игла в светлой зоне. Попыток: %d" % shots
		return
	_set_pause(0.6, txt)

func _process(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 4)
	flash = maxf(0.0, flash - delta * 2)
	ray_off = ray_off.lerp(Vector2.ZERO, delta * 6)
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 4
	match phase:
		"pause":
			t -= delta
			if t <= 0: _pick_move()
		"tele": _tele(delta)
		"act": _act(delta)
		"counter":
			t -= delta
			if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("confirm"):
				_hurt_ray(randf_range(26, 34), "Точно в челюсть.")
			elif t <= 0:
				_set_pause(0.5, "Упустил момент.")
		"syringe": _syringe(delta)
	_pose()
	queue_redraw()

func _tele(delta: float) -> void:
	t -= delta
	match move:
		"swing":
			var dodge := "right" if side == "left" else "left"
			for k in ["left", "right"]:
				if Input.is_action_just_pressed(k):
					if k == dodge and t < t_max * 0.55:
						AudioMan.sfx("tick", -4, 1.3); _counter_window()
					elif k == dodge:
						_hit_dex("Дёрнулся рано — он поправил удар.")
					else:
						_hit_dex("Ушёл прямо под кулак.")
					return
			if t <= 0: _hit_dex("Пропустил удар.")
		"grab":
			if t <= 0:
				phase = "act"; t = 1.8 * mult; wriggle = 0; last_w = ""
				lbl.text = "A / D по очереди!"
				info.text = "Он душит тебя. Выкручивайся."
		"knife":
			if Input.is_action_just_pressed("down"):
				phase = "act"; t = 0.0; lunge = 0.0
				lbl.text = "Выпад! W — перехват"
				info.text = "Хватай запястье, когда клинок в светлой зоне."
				return
			if t <= 0:
				_hit_dex("Нож полоснул по руке.")
		"flee":
			var block := side
			for k in ["left", "right"]:
				if Input.is_action_just_pressed(k):
					if k == block:
						AudioMan.sfx("punch", -4)
						_hurt_ray(14.0, "Сбил его с ног у самого выхода.")
					else:
						will = minf(100.0, will + 15.0)
						_set_pause(0.6, "Не туда! Он почти выскочил — еле догнал.")
					return
			if t <= 0:
				will = minf(100.0, will + 20.0)
				_hit_dex("Он почти ушёл — догнал, но получил локтем.")

func _act(delta: float) -> void:
	match move:
		"grab":
			t -= delta
			for k in ["left", "right"]:
				if Input.is_action_just_pressed(k) and k != last_w:
					last_w = k; wriggle += 1; shake = 0.3; AudioMan.sfx("tick", -8)
			lbl.text = "A / D по очереди! %d" % maxi(0, 8 - wriggle)
			if wriggle >= 8:
				_counter_window()
			elif t <= 0:
				_hit_dex("Не вырвался — в глазах темнеет.")
		"knife":
			lunge += delta / (0.9 * mult)
			if Input.is_action_just_pressed("up") or Input.is_action_just_pressed("interact"):
				if lunge > 0.62 and lunge < 0.82:
					AudioMan.sfx("stab", -6, 1.4)
					_hurt_ray(40.0, "Вывернул запястье — нож на полу.")
				else:
					_hit_dex("Не поймал руку.")
				return
			if lunge >= 1.0:
				_hit_dex("Лезвие задело плечо.")

func _syringe(delta: float) -> void:
	aim += delta * (2.2 / mult)
	if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("confirm"):
		_try_inject()

func _try_inject() -> void:
		if absf(sin(aim)) < 0.22:
			AudioMan.sfx("inject")
			phase = "end"; lbl.text = "Укол."; info.text = "Он обмякает у тебя в руках."
			get_tree().create_timer(0.6).timeout.connect(func(): done.emit({"ok": true}))
		else:
			shots -= 1; shake = 0.8; AudioMan.sfx("punch", -2, 0.8)
			if shots <= 0:
				will = 35.0; shots = 2
				_set_pause(0.8, "Игла мимо — он снова дерётся!")
			else:
				info.text = "Мимо! Ещё попыток: %d" % shots

func _pose() -> void:
	var base := Vector2(192, 26)
	var off := ray_off
	if phase == "tele":
		var k := 1.0 - t / maxf(t_max, 0.01)
		match move:
			"swing": off += Vector2(-14 if side == "left" else 14, 0) * k
			"grab": off += Vector2(0, 10) * k
			"knife": off += Vector2(0, -6) * k
			"flee": off += Vector2(-30 if side == "left" else 30, 0) * k
	elif phase == "syringe":
		off += Vector2(0, 14)
	port.position = base + off
	port.modulate = Color(1, 1, 1) if phase != "syringe" else Color(0.8, 0.8, 0.85)

# ---------------------------------------------------------------- рисунок
func _draw() -> void:
	# полосы сил
	draw_string(UI.font, Vector2(40, 18), "Декстер", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.CREAM)
	for i in 3:
		draw_rect(Rect2(40 + i * 12, 22, 9, 6), UI.BLOOD if i < dex_hp else UI.DARK)
	draw_string(UI.font, Vector2(340, 18), "Силы цели", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.CREAM)
	draw_rect(Rect2(340, 22, 100, 6), UI.DARK)
	draw_rect(Rect2(340, 22, will, 6), UI.TAN)
	if flash > 0:
		draw_rect(Rect2(0, 0, 480, 270), Color(0.7, 0, 0, flash * 0.4))
	match phase:
		"tele", "pause", "counter":
			if phase == "tele" and move in ["swing", "flee"]:
				var x := 120.0 if side == "left" else 360.0
				var c := UI.BLOOD if move == "swing" else UI.YELLOW
				draw_line(Vector2(x, 90), Vector2(x + (20 if side == "left" else -20), 90), c, 3.0)
			var w := 160.0 * clampf(t / maxf(t_max, 0.01), 0, 1) if phase == "tele" else 0.0
			if phase == "tele":
				draw_rect(Rect2(160, 186, 160, 5), UI.DARK)
				draw_rect(Rect2(160, 186, w, 5), UI.BLOOD)
				if move == "swing":
					draw_rect(Rect2(160, 186, 160 * 0.55, 5), Color(0.94, 0.9, 0.75, 0.25))
		"act":
			if move == "knife":
				draw_rect(Rect2(140, 186, 200, 6), UI.DARK)
				draw_rect(Rect2(140 + 200 * 0.62, 186, 200 * 0.2, 6), Color(0.94, 0.9, 0.75, 0.4))
				draw_rect(Rect2(140 + 200 * clampf(lunge, 0, 1) - 2, 182, 4, 14), Color("c0c0c8"))
			elif move == "grab":
				draw_rect(Rect2(160, 186, 160, 5), UI.DARK)
				draw_rect(Rect2(160, 186, 160 * clampf(t / (1.8 * mult), 0, 1), 5), UI.PINK)
		"syringe":
			var cx := 240.0 + sin(aim) * 70.0
			draw_rect(Rect2(170, 186, 140, 6), Color(UI.DARK, 0.6))
			draw_rect(Rect2(240 - 70 * 0.22, 186, 140 * 0.22, 6), Color(0.94, 0.9, 0.75, 0.4))
			draw_line(Vector2(cx, 176), Vector2(cx, 200), UI.TEAL, 2.0)

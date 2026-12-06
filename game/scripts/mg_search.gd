extends Control
## Добыча улик вместо «держи E»:
##  trunk  — УФ-фонарь по коврику багажника: найди настоящий след крови среди отбеливателя и пятен от газировки.
##  closet — шкаф Рэя: осматривай вещи (наведи — видно снаружи), открывай тихо. Каждое открытие шумит.
##  ledger — бухгалтерия мойки: найди строку, которая даёт мотив.

signal done(res: Dictionary)
var params := {}
var mode := "trunk"
var info: Label
var t := 0.0
var limit := 30.0
var tries := 3
var noise := 0.0
var finished := false
# trunk
const CARPET := Rect2(60, 34, 360, 160)
var spots: Array = []        # {pos, kind, r, seed}
# closet
var items: Array = []        # {rect, name, look, inside, has_ring, opened}
var hover := -1
# ledger
var rows: Array = []         # {date, what, sum, key}
var row_rects: Array = []
var row_marked := -1

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mode = params.get("mode", "trunk")
	var bg := ColorRect.new(); bg.color = Color(0.04, 0.04, 0.07, 0.97); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	var p := UI.panel(Color(UI.INK, 0.95)); p.position = Vector2(8, 222); p.custom_minimum_size = Vector2(464, 42); add_child(p)
	info = UI.label("", 8); info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size = Vector2(450, 0); p.add_child(info)
	match mode:
		"trunk": _setup_trunk()
		"closet": _setup_closet()
		"ledger": _setup_ledger()

func _finish(ok: bool, txt: String) -> void:
	if finished: return
	finished = true
	info.text = txt
	AudioMan.sfx("blip" if ok else "alert")
	get_tree().create_timer(1.6).timeout.connect(func(): done.emit({"ok": ok, "noise": noise}))

# ================================================================ багажник
func _setup_trunk() -> void:
	limit = 28.0
	var used: Array = []
	for kind in ["blood", "bleach", "bleach", "soda", "soda"]:
		var pos := Vector2.ZERO
		for i in 40:
			pos = Vector2(randf_range(CARPET.position.x + 30, CARPET.end.x - 30), randf_range(CARPET.position.y + 25, CARPET.end.y - 25))
			var ok := true
			for u in used:
				if u.distance_to(pos) < 60: ok = false
			if ok: break
		used.append(pos)
		spots.append({"pos": pos, "kind": kind, "r": {"blood": 14.0, "bleach": 24.0, "soda": 7.0}[kind], "seed": randi()})
	info.text = "Багажник Рэя, ультрафиолет. Веди фонарь мышью. Кровь светится россыпью мелких точек; отбеливатель — ровное большое пятно; газировка — колечко. Кликни по крови, чтобы взять мазок. Попыток: 3."

func _trunk_click(m: Vector2) -> void:
	for s in spots:
		if m.distance_to(s.pos) < s.r + 4:
			match s.kind:
				"blood":
					AudioMan.sfx("tick", 0, 1.4)
					_finish(true, "Мазок взят. Микроследы под ворсом — он отмыл всё, кроме этого."); return
				"bleach":
					tries -= 1
					info.text = "Отбеливатель. Рэй старательно мыл багажник — значит, кровь там, где тряпка не достала. Попыток: %d" % tries
				"soda":
					tries -= 1
					info.text = "Колечко от банки газировки. Мимо. Попыток: %d" % tries
			AudioMan.sfx("tick", -4, 0.7)
			if tries <= 0: _finish(false, "Ватные палочки кончились. Образца нет.")
			return

func _draw_trunk() -> void:
	draw_rect(CARPET, Color("1b1a22"))
	for y in range(int(CARPET.position.y), int(CARPET.end.y), 3):
		draw_line(Vector2(CARPET.position.x, y), Vector2(CARPET.end.x, y), Color("23222c"), 1.0)
	var m := get_local_mouse_position()
	var lit := 30.0
	draw_circle(m, lit, Color(0.35, 0.2, 0.75, 0.22))
	for s in spots:
		var d: float = m.distance_to(s.pos)
		if d > lit + s.r: continue
		var a := clampf(1.0 - (d - s.r * 0.5) / lit, 0.0, 1.0)
		var rng := RandomNumberGenerator.new(); rng.seed = s.seed
		match s.kind:
			"blood":
				for i in 26:
					var o: Vector2 = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * s.r
					draw_circle(s.pos + o, rng.randf_range(0.7, 1.8), Color(0.75, 0.85, 1.0, a * 0.9))
			"bleach":
				draw_set_transform(s.pos, rng.randf_range(0, PI), Vector2(1.0, 0.6))
				draw_circle(Vector2.ZERO, s.r, Color(0.6, 0.7, 1.0, a * 0.35))
				draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			"soda":
				draw_arc(s.pos, s.r, 0, TAU, 20, Color(0.7, 0.9, 0.8, a * 0.6), 1.5)
	draw_arc(m, lit, 0, TAU, 32, Color(0.6, 0.4, 1.0, 0.5), 1.0)

# ================================================================ шкаф
func _setup_closet() -> void:
	var pool := [
		["Обувная коробка", "пыльная", "Старые туфли. Элена покупала их ему на свадьбу.", false],
		["Обувная коробка", "крышка чистая, без пыли", "Новые кроссовки. Чек недельной давности.", false],
		["Пиджак", "висит криво", "В карманах — билет на матч «Долфинс». Ничего.", false],
		["Коробка с письмами", "перевязана лентой", "Письма Элены. Ласковые. Ни одного от него.", false],
		["Ящик с инструментами", "пахнет машинным маслом", "Отвёртки, изолента. Пила — новая. Интересно.", false],
		["Сумка-холодильник", "пустая на вид", "Пусто. Только запах хлорки.", false],
		["Стопка полотенец", "аккуратно сложены", "Полотенца. Рэй аккуратнее, чем кажется.", false],
		["Свёрток под свитерами", "свитера сдвинуты, пыли нет — недавно трогали", "", true],
	]
	pool.shuffle()
	var w := 100.0; var h := 52.0
	for i in pool.size():
		var r := Rect2(30 + (i % 4) * (w + 8), 34 + (i / 4) * (h + 18), w, h)
		items.append({"rect": r, "name": pool[i][0], "look": pool[i][1], "inside": pool[i][2], "has_ring": pool[i][3], "opened": false})
	info.text = "Шкаф Рэя. Он спит за стеной. Наведи на вещь — Декстер видит её снаружи. Клик — открыть (шумно). Ищи то, что недавно трогали."

func _closet_click(m: Vector2) -> void:
	for i in items.size():
		var it: Dictionary = items[i]
		if not it.rect.has_point(m) or it.opened: continue
		it.opened = true
		noise += 0.3
		AudioMan.sfx("door", -12, 1.6)
		if it.has_ring:
			_finish(true, "В свёртке — шкатулка Элены. А в ней — её обручальное кольцо. «Ограбление», значит."); return
		info.text = "%s: %s  Шум: %d%%" % [it.name, it.inside, int(noise * 100)]
		if noise >= 1.0:
			_finish(false, "За стеной скрипнула кровать. Рэй ворочается. Уходишь, пока не поздно.")
		return

func _draw_closet() -> void:
	draw_rect(Rect2(20, 26, 440, 160), Color("3a2a20"))
	var m := get_local_mouse_position()
	hover = -1
	for i in items.size():
		var it: Dictionary = items[i]
		var r: Rect2 = it.rect
		var c := Color("5a4632") if not it.opened else Color("2a201a")
		if r.has_point(m) and not it.opened: c = Color("7a6040"); hover = i
		draw_rect(r, c)
		draw_rect(r, Color("8a7050"), false, 1.0)
		draw_string(UI.font, r.position + Vector2(4, 14), it.name, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, 8, UI.CREAM)
		if hover == i or it.opened:
			draw_string(UI.font, r.position + Vector2(4, 30), ("открыто" if it.opened else it.look), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, 7, UI.SAND)
	draw_string(UI.font, Vector2(330, 204), "Шум", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.CREAM)
	draw_rect(Rect2(356, 197, 100, 6), UI.DARK)
	draw_rect(Rect2(356, 197, 100 * clampf(noise, 0, 1), 6), UI.BLOOD)

# ================================================================ бухгалтерия
func _setup_ledger() -> void:
	tries = 2
	var data := [
		["03.09", "Химия для мойки (Brite-Car)", "1 240.00", ""],
		["05.09", "Зарплата — Эдди, Хуан", "2 900.00", ""],
		["12.09", "Sunrise Life Insurance — первый взнос, полис №44-871", "212.40", "motive"],
		["15.09", "Аренда участка", "3 500.00", ""],
		["21.09", "Наличные, без описания", "3 000.00", "cash"],
		["02.10", "Ремонт компрессора", "640.00", ""],
		["14.10", "—  (Элена пропала)", "", "date"],
		["28.10", "Предоплата: лодка «Элена», марина Динер-Ки", "8 000.00", "boat"],
	]
	for d in data: rows.append({"date": d[0], "what": d[1], "sum": d[2], "key": d[3]})
	for i in rows.size():
		row_rects.append(Rect2(40, 40 + i * 20, 400, 18))
	info.text = "Бухгалтерия мойки. Что даёт мотив? Не всё странное — улика. Кликни строку. Попыток: 2."

func _ledger_click(m: Vector2) -> void:
	for i in row_rects.size():
		if not row_rects[i].has_point(m): continue
		var k: String = rows[i].key
		row_marked = i
		AudioMan.sfx("tick", -4)
		match k:
			"motive":
				_finish(true, "Страховка жизни на Элену. Первый взнос — за месяц до исчезновения. Выплата — полмиллиона. Вот и мотив."); return
			"cash": info.text = "Наличка без описания. Подозрительно, но на мойке так платят половине поставщиков. Не мотив."
			"boat": info.text = "Лодка куплена ПОСЛЕ. На что — вопрос. Но сама по себе — не мотив."
			"date": info.text = "Это просто отметка. Ищи, что было ДО."
			_: info.text = "Обычная хозяйственная строка."
		if k != "date": tries -= 1
		if tries <= 0: _finish(false, "Рэй скоро вернётся из подсобки. Бумаги на место — потом.")
		else: info.text += "  Попыток: %d" % tries
		return

func _draw_ledger() -> void:
	draw_rect(Rect2(30, 22, 420, 196), Color("efe7ce"))
	draw_string(UI.font_bold, Vector2(40, 34), "КАСТИЛЬО КАР-ВОШ — расходы, сентябрь–октябрь", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UI.INK)
	var m := get_local_mouse_position()
	for i in rows.size():
		var r: Rect2 = row_rects[i]
		if r.has_point(m): draw_rect(r, Color(0.9, 0.8, 0.5, 0.6))
		if i == row_marked: draw_rect(r, Color(UI.BLOOD, 0.25))
		var col := UI.INK if rows[i].key != "date" else UI.BLOOD
		draw_string(UI.font_mono, r.position + Vector2(4, 13), rows[i].date, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col)
		draw_string(UI.font, r.position + Vector2(48, 13), rows[i].what, HORIZONTAL_ALIGNMENT_LEFT, 290, 8, col)
		draw_string(UI.font_mono, r.position + Vector2(340, 13), rows[i].sum, HORIZONTAL_ALIGNMENT_RIGHT, 56, 8, col)
		draw_line(r.position + Vector2(0, 18), r.position + Vector2(400, 18), Color(UI.INK, 0.2), 1.0)

# ================================================================ общее
func _gui_input(event: InputEvent) -> void:
	if finished: return
	if event is InputEventMouseMotion: queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var m := get_local_mouse_position()
		match mode:
			"trunk": _trunk_click(m)
			"closet": _closet_click(m)
			"ledger": _ledger_click(m)
		queue_redraw()

func _process(delta: float) -> void:
	if finished: return
	if Input.is_action_just_pressed("pause"):
		_finish(false, "Бросаешь. Можно вернуться позже."); return
	if mode == "trunk":
		t += delta
		if t >= limit:
			_finish(false, "По улице едет машина — фары по окнам. Закрываешь багажник."); return
	queue_redraw()

func _draw() -> void:
	match mode:
		"trunk":
			_draw_trunk()
			draw_rect(Rect2(60, 200, 360, 4), UI.DARK)
			draw_rect(Rect2(60, 200, 360 * clampf(1.0 - t / limit, 0, 1), 4), UI.TEAL)
		"closet": _draw_closet()
		"ledger": _draw_ledger()

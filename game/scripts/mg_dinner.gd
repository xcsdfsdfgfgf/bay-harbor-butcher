extends Control
## Ужин у Риты: «чтение лиц». Каждый момент — подсказка, как человек себя чувствует, и три ответа:
## человеческий (маска держится), роботский (заметно, что ты «не отсюда») и голос Пассажира (жутко).
## Идеальный вечер — Рита потом подтвердит, что ты был у неё (алиби).

signal done(res: Dictionary)
var params := {}

const BEATS := [
	{"who": "rita", "cue": "Рита нервно поправляет волосы, глядя на противень.", "line": "Лазанья подгорела по краям… Я так старалась.",
		"opts": [["Края — лучшая часть. Серьёзно, я за них дерусь.", 1.0], ["Пригорание — это реакция Майяра. Абсолютно безопасно.", 0.3], ["Ничего. Я видел вещи, обожжённые куда сильнее.", -0.5]]},
	{"who": "rita", "cue": "Коди тянет тебе рисунок. Глаза горят.", "line": "(Коди) Это акула. Она ест плохого дядю. А это ты, ты её друг!",
		"opts": [["Мы с ней лучшие друзья. Повесим на холодильник?", 1.0], ["Анатомически у акулы больше рядов зубов.", 0.3], ["Акулы едят не целиком. Обычно — по частям.", -0.5]]},
	{"who": "rita", "cue": "Астор смотрит исподлобья, ковыряет вилкой.", "line": "(Астор) Мама говорит, ты хороший. А я думаю, ты просто странный.",
		"opts": [["Странный — да. Но со мной есть десерт. Сделка?", 1.0], ["Я абсолютно нормальный. Совершенно обычный.", 0.3], ["(Долго молча смотреть на неё)", -0.5]]},
	{"who": "rita", "cue": "Рита говорит тише, крутит обручальное кольцо, которого уже нет.", "line": "Пол опять звонил. Из тюрьмы. Говорит, что изменился…",
		"opts": [["Ты не обязана ему отвечать. Если что — звони мне, в любое время.", 1.0], ["Статистически рецидив у таких — около 60%.", 0.3], ["Хочешь, я пробью его по базе? Узнаю, где он сидит. Где выйдет.", -0.2]]},
	{"who": "rita", "cue": "Рита протягивает тебе нож — разрезать торт. Пассажир поднимает голову.", "line": "Порежешь? У тебя руки ровнее.",
		"opts": [["(Ровно нарезать и пошутить про хирургическую точность)", 1.0], ["(Отдать нож обратно) Лучше ты. Я… криворукий.", 0.5], ["(Задержать взгляд на лезвии чуть дольше, чем надо)", -0.5]]},
]

var order: Array = []
var i := 0
var score := 0.0
var creepy := 0
var cue_lbl: Label
var line_lbl: Label
var opts_box: VBoxContainer
var port: TextureRect
var mask_show := 0.0
var finished := false
var emitted := false

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.22, 0.14, 0.1, 0.97); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	port = TextureRect.new(); port.texture = UI.portrait("rita"); port.position = Vector2(24, 26); port.size = Vector2(80, 80)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(port)
	cue_lbl = UI.label("", 8, UI.SAND); cue_lbl.position = Vector2(118, 26); cue_lbl.size = Vector2(340, 30); cue_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(cue_lbl)
	line_lbl = UI.label("", 9, UI.CREAM); line_lbl.position = Vector2(118, 56); line_lbl.size = Vector2(340, 50); line_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(line_lbl)
	opts_box = VBoxContainer.new(); opts_box.position = Vector2(24, 120); opts_box.custom_minimum_size = Vector2(432, 0)
	opts_box.add_theme_constant_override("separation", 4); add_child(opts_box)
	order = [0, 1, 2, 3]; order.shuffle(); order.append(4)
	_show()

func _show() -> void:
	for c in opts_box.get_children(): c.queue_free()
	if i >= order.size():
		_end(); return
	var b: Dictionary = BEATS[order[i]]
	cue_lbl.text = "Ужин у Риты · момент %d/5 · %s" % [i + 1, b.cue]
	line_lbl.text = b.line
	var opts: Array = b.opts.duplicate(); opts.shuffle()
	for o in opts:
		var btn := UI.button(o[0], pick.bind(float(o[1])), 8)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		opts_box.add_child(btn)

func pick(v: float) -> void:
	score += v
	if v < 0: creepy += 1; AudioMan.sfx("whisper", -6)
	else: AudioMan.sfx("click", -6)
	i += 1
	_show()

func _end() -> void:
	if finished: return
	finished = true
	var perfect := score >= 4.5 and creepy == 0
	cue_lbl.text = ""
	if perfect:
		line_lbl.text = "Рита провожает до двери и целует в щёку. «Приходи ещё. Правда». Если кто-то спросит, где ты был в среду вечером, — у неё есть ответ."
	elif creepy >= 2:
		line_lbl.text = "Рита улыбается, но держит детей поближе к себе. Астор потом долго смотрит в окно тебе вслед."
	else:
		line_lbl.text = "Нормальный ужин. Почти. Ты справился — без блеска, но маска на месте."
	var b := UI.button("Уйти (E)", _emit, 8)
	opts_box.add_child(b)

func _draw() -> void:
	draw_string(UI.font, Vector2(24, 116), "Вечер: %d%%" % int(clampf(score / 5.0, 0, 1) * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, UI.CREAM)

func _process(_d: float) -> void:
	queue_redraw()
	if finished and Input.is_action_just_pressed("interact"):
		_emit()

func _emit() -> void:
	if emitted: return
	emitted = true
	done.emit({"score": score, "creepy": creepy, "perfect": score >= 4.5 and creepy == 0})

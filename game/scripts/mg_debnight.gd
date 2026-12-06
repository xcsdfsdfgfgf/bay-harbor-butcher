extends Control
## Вечер с Деб в «Тики» (чт). Три раунда выпивки. Слушай сестру — или краем уха Рэя в кабинке
## (четверг — его вечер). Деб заметит, если ты не с ней. Правильные вопросы дают инфу про Доакса.

signal done(res: Dictionary)
var params := {}

var ray_here := false
var beat := 0
var score := 0.0
var listened := 0
var intel := false
var boat_told := false
var lbl_who: Label
var lbl_line: Label
var opts_box: VBoxContainer
var port: TextureRect
var finished := false
var emitted := false
var drinks := 0

const BEATS := [
	{"line": "Лагуэрта снова отдала моё дело Ортеге. Моё, Декс! Я его месяц тянула.",
		"opts": [["Значит, у тебя будет дело получше. И ты его закроешь раньше Ортеги.", 1.0, ""], ["Лагуэрта ставит на тех, кто громче. Будь громче.", 0.6, ""]]},
	{"line": "Кстати. Доакс спрашивал, где ты был во вторник ночью. Я сказала — дома. Ты же был дома?",
		"opts": [["Конечно. Спал как младенец.", 0.5, ""], ["А почему Доакс вообще мной так интересуется?", 1.0, "intel"], ["Катался на лодке. Не спалось.", 0.3, "boat"]]},
	{"line": "(Деб уже на третьем) Декс… ты же мне не врёшь? Никогда?",
		"opts": [["Никогда. (Это неправда.)", 0.8, ""], ["Давай не обо мне. Что у тебя случилось на самом деле?", 1.0, ""], ["Все врут, Деб. Вопрос — о чём.", 0.5, ""]]},
]
const INTEL_LINE := "Он думает, ты что-то скрываешь. Псих. …Слушай, хоть отдохнёшь: в пятницу он всю ночь на инвентаризации склада улик. Лагуэрта его туда сослала."
const RAY_BITS := ["(Рэй в кабинке, громко) …а коп этот, Доакс, пусть хоть землю роет. Канал всё спрячет.", "(Рэй) …полмиллиона, Хорхе! За тишину. Спрятал же, а?"]

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	ray_here = params.get("ray", false)
	var bg := ColorRect.new(); bg.color = Color(0.1, 0.05, 0.12, 0.97); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	port = TextureRect.new(); port.texture = UI.portrait("deb"); port.position = Vector2(24, 26); port.size = Vector2(80, 80)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(port)
	lbl_who = UI.label("", 8, UI.SAND); lbl_who.position = Vector2(118, 26); lbl_who.size = Vector2(340, 20); add_child(lbl_who)
	lbl_line = UI.label("", 9, UI.CREAM); lbl_line.position = Vector2(118, 44); lbl_line.size = Vector2(340, 70); lbl_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(lbl_line)
	opts_box = VBoxContainer.new(); opts_box.position = Vector2(24, 124); opts_box.custom_minimum_size = Vector2(432, 0)
	opts_box.add_theme_constant_override("separation", 4); add_child(opts_box)
	_show()

func _show() -> void:
	for c in opts_box.get_children(): c.queue_free()
	if beat >= BEATS.size():
		_end(); return
	var b: Dictionary = BEATS[beat]
	drinks += 1
	lbl_who.text = "«Тики» · раунд %d/3 · Деб%s" % [beat + 1, " · Рэй в дальней кабинке" if ray_here else ""]
	lbl_line.text = "Деб: " + b.line
	for o in b.opts:
		var btn := UI.button(o[0], answer.bind(float(o[1]), String(o[2])), 8)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		opts_box.add_child(btn)
	if ray_here and beat != 1:
		var lb := UI.button("(Пропустить мимо ушей — прислушаться к Рэю в кабинке)", listen, 8)
		lb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		opts_box.add_child(lb)

func answer(v: float, tag: String) -> void:
	score += v
	AudioMan.sfx("click", -6)
	if tag == "intel":
		intel = true
		lbl_line.text = "Деб: " + INTEL_LINE
		beat += 1
		_pause_then_show(); return
	if tag == "boat":
		boat_told = true
		lbl_line.text = "Деб: На лодке. Ночью. Ладно, Синдбад. …Я Доаксу этого не скажу. Наверное."
		beat += 1
		_pause_then_show(); return
	beat += 1
	_show()

func listen() -> void:
	listened += 1
	AudioMan.sfx("whisper", -6)
	lbl_line.text = RAY_BITS[mini(listened - 1, RAY_BITS.size() - 1)] + ("\nДеб: Декс? Ты меня вообще слушаешь?!" if listened >= 2 else "")
	beat += 1
	_pause_then_show()

func _pause_then_show() -> void:
	for c in opts_box.get_children(): c.queue_free()
	var b := UI.button("Дальше", _show, 8)
	opts_box.add_child(b)

func _end() -> void:
	if finished: return
	finished = true
	lbl_who.text = "«Тики», почти полночь"
	if listened >= 2:
		lbl_line.text = "Деб уходит, не допив. «Позвони, когда снова захочешь быть моим братом». Но Рэй сказал всё, что нужно."
	elif score >= 2.6:
		lbl_line.text = "Деб обнимает тебя на прощание дольше обычного. «Ты лучший, Декс. Серьёзно»."
	else:
		lbl_line.text = "Хороший вечер. Деб смеётся, ты улыбаешься. Почти по-настоящему."
	opts_box.add_child(UI.button("Уйти (E)", _emit, 8))

func _emit() -> void:
	if emitted: return
	emitted = true
	done.emit({"score": score, "listened": listened, "intel": intel, "boat": boat_told})

func _process(_d: float) -> void:
	if finished and Input.is_action_just_pressed("interact"): _emit()

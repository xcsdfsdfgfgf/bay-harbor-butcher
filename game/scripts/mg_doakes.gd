extends Control
## Доакс прижимает Декстера в лаборатории. Вопросы — по реальным следам, которые ты оставил.
## Спокойная ложь работает, только если маска крепкая. Ответный удар злит, но иногда отбивает.

signal done(res: Dictionary)
var params := {}
var lag_used := false

const Q := [
	{"key": "патрул", "q": "Патрульный записал тебя ночью у дома Кастильо. С какого хрена лаборант гуляет там в час ночи?"},
	{"key": "архив", "q": "Журнал архива. Ты пять раз открывал закрытое дело Кастильо. Это не твоё дело, Морган."},
	{"key": "масук", "q": "Масука трещит, что видел тебя ночью в районе мойки. Что ты там забыл?"},
	{"key": "коп", "q": "Кастильо жалуется, что «коп из лаборатории» лезет к нему. Это ты, да?"},
	{"key": "лодк", "q": "Твоя лодка. Ночью. Кто катается на лодке ночью, Морган?"},
	{"key": "бездомн", "q": "Бомж из заброшки рассказывает про мужика, похожего на тебя. Интересно, правда?"},
]
const GENERIC := {"q": "Я слежу за тобой. Ты слишком спокойный. Нормальные люди так не улыбаются. Что ты прячешь?"}

var questions: Array = []
var qi := 0
var score := 0.0
var mask := 60.0
var info: Label
var box: VBoxContainer
var finished := false
var emitted := false

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mask = float(params.get("mask", 60.0))
	var traces: Array = params.get("traces", [])
	for q in Q:
		for t in traces:
			if str(t).to_lower().find(str(q.key).to_lower()) >= 0:
				questions.append(q); break
		if questions.size() >= 3: break
	while questions.size() < 3: questions.append(GENERIC)
	var bg := ColorRect.new(); bg.color = Color(0.12, 0.05, 0.03, 0.95); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	var pt := TextureRect.new(); pt.texture = UI.portrait("doakes"); pt.position = Vector2(28, 26); pt.size = Vector2(72, 72)
	pt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(pt)
	var tl := UI.label("Доакс прижал тебя у кофейного автомата", 9, UI.TAN, true); tl.position = Vector2(112, 24); add_child(tl)
	info = UI.label("", 9, UI.CREAM); info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.position = Vector2(112, 42); info.size = Vector2(340, 70); add_child(info)
	box = VBoxContainer.new(); box.position = Vector2(28, 120); box.custom_minimum_size = Vector2(424, 0); box.add_theme_constant_override("separation", 3); add_child(box)
	AudioMan.play_music("tension")
	_show()

func _show() -> void:
	for c in box.get_children(): c.queue_free()
	if qi >= questions.size():
		_end(); return
	info.text = "Доакс: " + questions[qi].q
	var opts := [
		["(Спокойно, с улыбкой) Простое объяснение есть всему, сержант. Работа, бессонница, Майами.", "calm"],
		["А вы, сержант, за мной следите по ночам? Лагуэрте будет интересно.", "counter"],
		["(Пошутить про пончики и уйти от ответа)", "joke"],
	]
	opts.shuffle()
	if params.get("laguerta", false) and not lag_used:
		opts.append(["Спросите лейтенанта Лагуэрту, где я был в четверг. Она сама меня вызвала.", "laguerta"])
	for o in opts:
		var b := UI.button(o[0], answer.bind(o[1]), 8); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; b.custom_minimum_size = Vector2(424, 0); box.add_child(b)

func answer(kind: String) -> void:
	var line := ""
	match kind:
		"calm":
			if mask >= 55.0:
				score += 1.0; line = "Доакс щурится. Ты не моргаешь. Он первым отводит глаза."
			else:
				score -= 0.5; line = "Улыбка выходит кривой. «Вот. Вот этого я и жду, Морган»."
		"counter":
			if qi == questions.size() - 1 and score >= 0.5:
				score += 1.0; line = "Доакс стискивает челюсть. Угроза жалобой Лагуэрте попала в точку."
			else:
				score -= 0.5; line = "«Пугаешь меня? МЕНЯ?» Он подходит вплотную. Плохая идея."
		"laguerta":
			lag_used = true
			score += 1.2; line = "Доакс кривится, как от лимона. Спорить с Лагуэртой он не станет — не сегодня."
		"joke":
			score += 0.3 if mask >= 70.0 else -0.3
			line = "Масука ржёт из-за спины. Доакс — нет. Но разговор сбит." if mask >= 70.0 else "Шутка повисает в воздухе. Доакс не смеётся."
	AudioMan.outcome(kind == "laguerta" or line.begins_with("Доакс щурится") or line.begins_with("Доакс стискивает") or (kind == "joke" and mask >= 70.0))
	qi += 1
	for c in box.get_children(): c.queue_free()
	info.text = line
	box.add_child(UI.button("Дальше", _show, 8))

func _end() -> void:
	finished = true
	for c in box.get_children(): c.queue_free()
	if score >= 1.5:
		info.text = "Доакс уходит, не сказав ни слова. Сегодня ты выиграл. Он это запомнит."
	elif score >= 0.0:
		info.text = "«Я тебя прочитаю, Морган. Рано или поздно». Ничья."
	else:
		info.text = "«Ты врёшь. Я это вижу. И скоро увидят все». Он демонстративно что-то записывает в блокнот."
	AudioMan.outcome(score >= 0.0)
	box.add_child(UI.button("Дальше (E)", _emit, 8))

func _emit() -> void:
	if emitted: return
	emitted = true
	done.emit({"score": score})

func _process(_d: float) -> void:
	if finished and Input.is_action_just_pressed("interact"): _emit()

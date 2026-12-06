extends Control
## Ночной патруль остановил Декстера. Объяснение должно подходить к месту, где тебя поймали.
## Значок криминалиста — железный аргумент, но патруль запишет имя. Врать невпопад — обыщут.

signal done(res: Dictionary)
var params := {}

const EXCUSES := [
	["Иду домой, живу тут рядом.", ["apt"]],
	["Из «Тики». Пропустил пару стаканчиков.", ["bar", "bar_back"]],
	["Проверял лодку в марине — ветер поднялся.", ["boat"]],
	["От девушки. У неё дети спят, не хотел будить.", ["rita"]],
	["С ночной смены в «Майами Метро».", ["metro"]],
	["Гуляю. Не спится.", []],
]
const PLACE := {"apt": "у твоего дома", "bar": "у «Тики»", "bar_back": "в переулке за «Тики»", "boat": "у марины",
	"rita": "у дома Риты", "metro": "у «Майами Метро»", "carwash": "у мойки Кастильо", "abandoned": "у заброшенного дома",
	"rayhouse": "у дома Кастильо", "raygarage": "у гаража Кастильо"}

var near := "apt"
var kit := false
var info: Label
var box: VBoxContainer
var finished := false
var emitted := false
var result := {}

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	near = params.get("near", "apt"); kit = params.get("kit", false)
	var bg := ColorRect.new(); bg.color = Color(0.05, 0.05, 0.1, 0.95); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	var lights := ColorRect.new(); lights.color = Color(0.2, 0.25, 0.6, 0.15); lights.position = Vector2(0, 0); lights.size = Vector2(480, 20); add_child(lights)
	info = UI.label("", 9, UI.CREAM); info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.position = Vector2(30, 30); info.size = Vector2(420, 70); add_child(info)
	AudioMan.sfx("siren", -8)
	AudioMan.play_music("tension")
	get_tree().create_timer(0.5).timeout.connect(func(): AudioMan.sfx("radio", -9))
	info.text = "Мигалки. Патрульный светит фонариком в лицо.\n«Сэр! Документы. Что вы делаете %s в такое время?»" % PLACE.get(near, "здесь")
	box = VBoxContainer.new(); box.position = Vector2(30, 110); box.custom_minimum_size = Vector2(420, 0); box.add_theme_constant_override("separation", 2); add_child(box)
	for e in EXCUSES:
		var b := UI.button(e[0], excuse.bind(e[1]), 8); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; box.add_child(b)
	var bb := UI.button("(Показать значок криминалиста «Майами Метро»)", badge, 8); bb.alignment = HORIZONTAL_ALIGNMENT_LEFT; box.add_child(bb)

func excuse(fits: Array) -> void:
	if finished: return
	var ok := fits.has(near) or (fits.is_empty() and near in ["apt", "bar", "metro"])
	if ok:
		_finish("Патрульный кивает. «Ладно. Идите домой, сэр. Ночью тут неспокойно».", {"susp": 0.0, "trace": "", "searched": false})
		return
	# не сходится — обыск
	if kit:
		_finish("«Странный маршрут для прогулки». Он заглядывает в сумку: плёнка, стяжки, шприцы. «Это ещё что?» — «Я криминалист. Рабочий набор». Он долго светит в лицо, записывает имя и отпускает.",
			{"susp": 14.0, "trace": "Патруль ночью нашёл у Декстера плёнку, стяжки и шприцы (%s)" % PLACE.get(near, ""), "searched": true})
	else:
		_finish("«Странный маршрут». Хлопает по карманам — пусто. «Свободны. Но я вас запомнил».",
			{"susp": 5.0, "trace": "Патрульный запомнил Декстера ночью %s" % PLACE.get(near, ""), "searched": true})

func badge() -> void:
	if finished: return
	_finish("«А, лаборатория… Ладно, коллега». Он пишет в блокнот: «Морган, криминалист, %s, %s»." % [PLACE.get(near, ""), "ночь"],
		{"susp": 2.0, "trace": "В журнале патруля: Морган, криминалист, ночью %s" % PLACE.get(near, ""), "searched": false})

func _finish(t: String, r: Dictionary) -> void:
	AudioMan.outcome(float(r.get("susp", 0.0)) <= 2.0 and not bool(r.get("searched", false)))
	finished = true
	result = r
	info.text = t
	for c in box.get_children(): c.queue_free()
	box.add_child(UI.button("Дальше (E)", _emit, 8))

func _emit() -> void:
	if emitted: return
	emitted = true
	done.emit(result)

func _process(_d: float) -> void:
	if finished and Input.is_action_just_pressed("interact"): _emit()

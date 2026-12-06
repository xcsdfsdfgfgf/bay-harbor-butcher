extends Control
## Случайная ночная встреча в городе. Один короткий эпизод с выбором и последствиями.

signal done(res: Dictionary)
var params := {}

## fx: mask, urge, susp, trace (строка), time (минуты), flag, learn, mono
const EVENTS := {
	"mugger": {"who": "", "title": "Переулок", "text": "Из переулка — сдавленный крик. Парень в капюшоне прижал женщину к стене, нож у её горла. Он тебя не видит. Пассажир просыпается: «Вот этот — честная добыча».",
		"opts": [
			["Вмешаться: тихо зайти сзади и вырубить", {"urge": -14, "mask": 3, "susp": 4, "trace": "Женщина из переулка описала полиции «мужчину, который вырубил грабителя одним движением»", "time": 10}, "Один удар — он оседает. Женщина убегает, не оглядываясь. Пассажир облизывается: этого было мало."],
			["Крикнуть «Полиция!» и показать значок", {"mask": 4, "susp": 2, "trace": "Грабитель из переулка запомнил «копа из лаборатории» в лицо", "time": 5}, "Грабитель удирает. Женщина благодарит, сбивчиво, со слезами. Хороший поступок для маски."],
			["Пройти мимо. Это не моя ночь", {"urge": 8, "mask": -2}, "Крик за спиной обрывается. Гарри бы сказал: правильно, не рискуй. Пассажир с ним не согласен."],
		]},
	"tourist": {"who": "", "title": "Турист", "text": "Пьяный турист в гавайской рубашке хватает тебя за рукав: «Брат! Где тут… “Тики”? Или любой бар. Я потерял жену. Или она меня».",
		"opts": [
			["Показать дорогу к «Тики» и посадить в такси", {"mask": 5, "time": 15}, "Он обнимает тебя на прощание. Ты пахнешь его ромом ещё полчаса. Нормальные люди так и делают."],
			["«Прямо, потом налево» — и уйти", {}, "Он уходит направо. Не твоя проблема."],
			["Внимательно посмотреть ему в глаза и промолчать", {"urge": -3, "mask": -3, "trace": "Пьяный турист рассказывал в баре про «жуткого мужика с пустыми глазами»"}, "Он трезвеет на глазах и пятится. Пассажиру смешно."],
		]},
	"masuka": {"who": "masuka", "title": "Масука", "text": "Из-за угла — Масука под руку с девушкой. «Декстер?! В час ночи? В этом районе? Брат, ты что тут делаешь?» Девушка хихикает.",
		"opts": [
			["«Бессонница. Гуляю. А вот ты что тут делаешь?» (подмигнуть)", {"mask": 3}, "Масука краснеет и машет рукой: «Ладно-ладно, я тебя не видел, ты меня не видел»."],
			["«Ищу круглосуточную аптеку»", {"trace": "Масука видел Декстера ночью в районе Кастильо и рассказал об этом в лаборатории"}, "«Аптека? Тут? Ну ты странный». Завтра это услышит вся лаборатория."],
			["Сказать, что работаешь над делом, и попросить никому не говорить", {"susp": 4, "trace": "Масука всем рассказал, что Декстер «тайно работает над делом» ночью"}, "Глаза Масуки загораются. Просить Масуку молчать — всё равно что просить кровь не сворачиваться."],
		]},
	"jorge": {"who": "", "title": "Хорхе", "text": "На лавке пьяно бормочет мужчина. Ты узнаёшь его — Хорхе, собутыльник Рэя из «Тики». «Ты… ты из лаборатории. Рэй говорил про тебя. Рэй много чего говорит, когда выпьет…»",
		"opts": [
			["Подсесть и угостить сигаретой — пусть говорит", {"time": 20, "learn": "boat", "mono": "jorge_talk", "mask": 1}, "«Рэй по пятницам на своей лодке. Один. Говорит, только там спит спокойно. Я бы на его месте вообще не спал…»"],
			["Спросить в лоб про Элену", {"susp": 5, "trace": "Хорхе передал Рэю, что «коп из лаборатории» расспрашивал про Элену", "flag": "ray_wary"}, "Хорхе трезвеет. «Ты чего? Я ничего не знаю». Утром Рэй будет знать, что ты спрашивал."],
			["Пройти мимо", {}, "Хорхе что-то бормочет тебе в спину. Не всё, что валяется на лавке, стоит поднимать."],
		]},
	"dog": {"who": "", "title": "Собака", "text": "На дороге скулит сбитая собака. Машина давно уехала. Задняя лапа в крови. Люди обходят её по тротуару.",
		"opts": [
			["Наложить шину из своих стяжек и отнести в круглосуточную ветклинику", {"mask": 6, "time": 35, "urge": -4}, "Ветеринар смотрит на тебя с уважением: «Аккуратно сработано. Вы врач?» — «Почти»."],
			["Оттащить на газон и уйти", {"mask": 1, "time": 3}, "Ты сделал минимум. Нормальные люди делают примерно столько же."],
			["Присесть и долго смотреть, как она дышит", {"urge": -6, "mask": -4}, "Пассажир заворожён. Когда ты поднимаешь глаза, на тебя смотрит женщина с балкона. Ты уходишь."],
		]},
}

var kind := ""
var info: Label
var box: VBoxContainer
var finished := false
var emitted := false
var result := {}

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	kind = params.get("kind", "tourist")
	var ev: Dictionary = EVENTS[kind]
	var bg := ColorRect.new(); bg.color = Color(0.04, 0.05, 0.1, 0.93); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	if ev.who != "":
		var pt := TextureRect.new(); pt.texture = UI.portrait(ev.who); pt.position = Vector2(30, 26); pt.size = Vector2(64, 64)
		pt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(pt)
	var lx := 108 if ev.who != "" else 30
	var tl := UI.label("Ночь · " + ev.title, 10, UI.TAN, true); tl.position = Vector2(lx, 24); add_child(tl)
	info = UI.label("", 8, UI.CREAM); info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.position = Vector2(lx, 42); info.size = Vector2(453 - lx, 70); add_child(info)
	info.text = ev.text
	box = VBoxContainer.new(); box.position = Vector2(30, 120); box.custom_minimum_size = Vector2(420, 0); box.add_theme_constant_override("separation", 3); add_child(box)
	for i in ev.opts.size():
		var b := UI.button(ev.opts[i][0], pick.bind(i), 8); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; b.custom_minimum_size = Vector2(420, 0)
		box.add_child(b)
	AudioMan.sfx("heartbeat" if kind in ["mugger", "dog"] else "click", -8)

func pick(i: int) -> void:
	if finished: return
	finished = true
	var o: Array = EVENTS[kind].opts[i]
	result = o[1].duplicate()
	result["kind"] = kind
	AudioMan.outcome(float(result.get("susp", 0.0)) <= 0.0 and str(result.get("trace", "")) == "")
	info.text = o[2]
	for c in box.get_children(): c.queue_free()
	box.add_child(UI.button("Дальше (E)", _emit, 8))

func _emit() -> void:
	if emitted: return
	emitted = true
	done.emit(result)

func _process(_d: float) -> void:
	if finished and Input.is_action_just_pressed("interact"): _emit()

extends Control
## Мойка: «прощупать» Рэя, пока он моет твою машину. 5 реплик. Каждый вопрос что-то даёт,
## но нервирует его. Болтовня о футболе успокаивает. Перегнёшь — спугнёшь: станет осторожным.

signal done(res: Dictionary)
var params := {}

const TOPICS := {
	"boat": {"q": "Красивая лодка у марины — не ваша, случаем?", "a": "Моя! «Элена». По пятницам там вожусь, вечерами. Лучшее время — никто не дёргает.", "n": 6.0, "learn": "boat", "clue": "carwash_talk"},
	"hours": {"q": "Вы тут допоздна? Хотел бы заехать после смены.", "a": "По понедельникам до девяти сижу в офисе один — бумажки. В другие дни до шести.", "n": 8.0, "learn": "office_late"},
	"bar": {"q": "Где тут поблизости нормально выпить после работы?", "a": "«Тики», через квартал. Вторник, четверг — я там. Ром у них честный.", "n": 10.0, "learn": "booth"},
	"wife": {"q": "Я слышал про вашу жену. Сочувствую.", "a": "…Сочувствуешь. Ага. Страховщики вон тоже «сочувствовали». Полгода тянули, суки.", "n": 32.0, "hint": "insurance"},
	"court": {"q": "Это же вы были в новостях? Про суд?", "a": "Меня оправдали. Слышишь? Оп-рав-да-ли. Ещё вопросы?", "n": 30.0},
	"dolphins": {"q": "Как вам «Долфинс» в этом сезоне?", "a": "Да хрен с ними, с «Долфинс»! Опять продули. Защита — решето.", "n": -12.0},
	"price": {"q": "Воск правда бесплатно?", "a": "Для своих — бесплатно. Ты вроде нормальный мужик.", "n": -6.0},
}
var nerves := 20.0
var turns := 5
var asked: Dictionary = {}
var learned: Array = []
var clues: Array = []
var hint := false
var who_lbl: Label
var line_lbl: Label
var tell_lbl: Label
var box: VBoxContainer
var port: TextureRect
var finished := false
var emitted := false

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.08, 0.12, 0.16, 0.97); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	port = TextureRect.new(); port.texture = UI.portrait("ray"); port.position = Vector2(24, 26); port.size = Vector2(80, 80)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(port)
	who_lbl = UI.label("", 8, UI.SAND); who_lbl.position = Vector2(118, 24); who_lbl.size = Vector2(340, 16); add_child(who_lbl)
	line_lbl = UI.label("Рэй: Помыть тачку? Полный комплекс — сорок баксов. Я сам займусь, ребята на обеде.", 9, UI.CREAM)
	line_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; line_lbl.position = Vector2(118, 40); line_lbl.size = Vector2(340, 48); add_child(line_lbl)
	tell_lbl = UI.label("", 7, UI.TEAL); tell_lbl.position = Vector2(118, 92); tell_lbl.size = Vector2(340, 20); tell_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(tell_lbl)
	box = VBoxContainer.new(); box.position = Vector2(24, 110); box.custom_minimum_size = Vector2(432, 0); box.add_theme_constant_override("separation", 1); add_child(box)
	_menu()

func _tell() -> String:
	if nerves < 30: return "Рэй расслаблен: насвистывает, трёт капот."
	if nerves < 55: return "Рэй трёт одно и то же место всё быстрее. Не смотрит на тебя."
	if nerves < 80: return "Рэй перестал работать. Смотрит на тебя в упор, тряпка сжата в кулаке."
	return "Рэй бросил тряпку."

func _menu() -> void:
	for c in box.get_children(): c.queue_free()
	who_lbl.text = "Мойка «Кастильо» · реплик осталось: %d" % turns
	tell_lbl.text = _tell()
	if turns <= 0 or nerves >= 80:
		_end(); return
	for k in TOPICS:
		if asked.has(k) and k not in ["dolphins", "price"]: continue
		var b := UI.button(TOPICS[k].q, ask.bind(k), 7)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(b)
	box.add_child(UI.button("Расплатиться и уехать", _end, 7))

func ask(k: String) -> void:
	var t: Dictionary = TOPICS[k]
	var repeat := asked.has(k)
	asked[k] = true
	turns -= 1
	var dn: float = t.n
	if repeat and dn < 0: dn = 4.0          # одно и то же по кругу — подозрительно
	nerves = clampf(nerves + dn, 0, 100)
	line_lbl.text = "Рэй: " + (t.a if not repeat else "Ты уже спрашивал. Чего тебе надо, а?")
	if not repeat:
		if t.has("learn") and not learned.has(t.learn): learned.append(t.learn)
		if t.has("clue") and not clues.has(t.clue): clues.append(t.clue)
		if t.has("hint"): hint = true
	AudioMan.sfx("click", -6)
	_menu()

func _end() -> void:
	if finished: return
	finished = true
	for c in box.get_children(): c.queue_free()
	if nerves >= 80:
		line_lbl.text = "Рэй: Знаешь что? Мойка закрыта. Для тебя — навсегда. Вали отсюда, коп."
		tell_lbl.text = "Ты его спугнул. Теперь он будет осторожнее."
	else:
		line_lbl.text = "Рэй: С тебя сорок. Приезжай ещё, полирую бесплатно."
		tell_lbl.text = _tell()
	box.add_child(UI.button("Уехать (E)", _emit, 8))

func _emit() -> void:
	if emitted: return
	emitted = true
	done.emit({"nerves": nerves, "learn": learned, "clues": clues, "hint": hint, "spooked": nerves >= 80})

func _process(_d: float) -> void:
	if finished and Input.is_action_just_pressed("interact"): _emit()

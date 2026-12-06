extends Control
## Полицейский архив: терминал с поиском. Вводи запросы (имена, места, номера дел), открывай записи.
## Каждый запрос пишется в журнал — слишком любопытный лаборант заметен.

signal done(res: Dictionary)
var params := {}

const RECORDS := {
	"06-1147": {"title": "ДЕЛО 06-1147 — убийство Э. Кастильо", "text": "", "clues": ["case_file", "photo_elena"]},
	"05-0388": {"title": "ВЫЗОВ 05-0388 — бытовой конфликт, адрес Кастильо", "text": "Вызов от соседей: крики, звон стекла. Э. Кастильо с синяком на скуле от заявления отказалась.\nСо слов соседки: «Он орал, что утопит её в канале, и никто не найдёт».\nМеры: беседа. Без обвинения.", "clues": ["threat"]},
	"06-0912": {"title": "ЗАЯВЛЕНИЕ 06-0912 — пропажа человека", "text": "Заявитель: Р. Кастильо, муж. Подано через 3 суток после исчезновения.\nПримечание дежурного: «Муж спокоен. Спрашивал, сколько ждать до признания умершей».", "clues": []},
	"06-1203": {"title": "ПОКАЗАНИЯ 06-1203 — Луис М., бармен «Тики»", "text": "«Рэй у нас каждый вторник и четверг, сидит в дальней кабинке до полуночи, потом пешком домой — через парк. Никогда не пропускает».", "clues": [], "learn": "booth"},
	"06-1188": {"title": "ЗАПИСКА 06-1188 — сержант Доакс", "text": "«Мужик врёт. Кровь в багажнике была. Цепочку хранения завалил Ортега — случайно? Проверить, кто имел доступ к хранилищу улик». Резолюция Лагуэрты: «Закрыто».", "clues": []},
}
const INDEX := {
	"кастильо": ["06-1147", "05-0388", "06-0912"],
	"рэй": ["06-1147", "05-0388"],
	"рэймонд": ["06-1147", "05-0388"],
	"элена": ["06-1147", "06-0912", "05-0388"],
	"канал": ["06-1147"],
	"литл-ривер": ["06-1147"],
	"тики": ["06-1203"],
	"луис": ["06-1203"],
	"бармен": ["06-1203"],
	"алиби": ["06-1203"],
	"доакс": ["06-1188"],
	"багажник": ["06-1188", "06-1147"],
	"шевроле": ["06-1188"],
}

var log_count := 0
var found: Dictionary = {}
var learned: Array = []
var screen: RichTextLabel
var input: LineEdit
var results: VBoxContainer
var hint: Label

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.02, 0.05, 0.03, 0.98); UI.full(bg); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.show_behind_parent = true; add_child(bg)
	var green := Color("63f28a")
	var head := UI.label("MDPD // АРХИВ ДЕЛ v2.1    ДОСТУП: МОРГАН Д. (ЛАБ.)    ЖУРНАЛ ЗАПРОСОВ ВЕДЁТСЯ", 7, green)
	head.position = Vector2(16, 8); add_child(head)
	input = LineEdit.new(); input.position = Vector2(16, 22); input.size = Vector2(250, 16); input.add_theme_font_size_override("font_size", 8)
	input.placeholder_text = "поиск: имя, место, № дела…"
	input.add_theme_font_override("font", UI.font_mono); input.add_theme_font_size_override("font_size", 8)
	input.add_theme_color_override("font_color", green)
	input.add_theme_stylebox_override("normal", UI.style(Color(0.0, 0.1, 0.04), green, 1, 2))
	input.add_theme_stylebox_override("focus", UI.style(Color(0.0, 0.1, 0.04), green, 1, 2))
	input.text_submitted.connect(func(t: String): query(t))
	add_child(input)
	var go := UI.button("Искать", func(): query(input.text), 7); go.position = Vector2(272, 22); add_child(go)
	var ex := UI.button("Выход (Esc)", _close, 7); ex.position = Vector2(390, 22); add_child(ex)
	results = VBoxContainer.new(); results.position = Vector2(16, 52); results.custom_minimum_size = Vector2(150, 0); results.size = Vector2(150, 160)
	results.add_theme_constant_override("separation", 2); add_child(results)
	screen = RichTextLabel.new(); screen.position = Vector2(176, 52); screen.size = Vector2(290, 162)
	screen.add_theme_font_override("normal_font", UI.font_mono); screen.add_theme_font_size_override("normal_font_size", 7)
	screen.add_theme_color_override("default_color", green); screen.scroll_active = true
	screen.bbcode_enabled = true
	screen.add_theme_font_override("bold_font", UI.font_mono)
	screen.add_theme_font_size_override("bold_font_size", 8)
	add_child(screen)
	hint = UI.label("", 7, UI.SAND); hint.position = Vector2(16, 218); hint.size = Vector2(450, 44)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(hint)
	screen.text = "> ВВЕДИТЕ ЗАПРОС.\n\nИзвестные тебе имена и места: Кастильо, Элена, Тики, Литл-Ривер."
	_update_hint()
	input.call_deferred("grab_focus")

func _update_hint() -> void:
	hint.text = "Запросов в журнале: %d. Больше 4 — кто-нибудь заметит, что лаборант копается в чужом закрытом деле. Номер дела тоже можно ввести." % log_count

func query(raw: String) -> void:
	var q := raw.strip_edges().to_lower().replace("ё", "е")
	if q == "": return
	input.text = ""
	log_count += 1
	AudioMan.sfx("tick", -6)
	for c in results.get_children(): c.queue_free()
	var ids: Array = []
	if RECORDS.has(q): ids = [q]
	else:
		for k in INDEX:
			if match_key(q, k):
				for id in INDEX[k]:
					if not ids.has(id): ids.append(id)
	if ids.is_empty():
		screen.text = "> %s\n\nНЕТ ЗАПИСЕЙ." % q
	else:
		screen.text = "> %s\n\nНАЙДЕНО: %d. Выбери запись слева." % [q, ids.size()]
		for id in ids:
			results.add_child(UI.button(id + ("  ✓" if found.has(id) else ""), open_record.bind(id), 7))
	_update_hint()

static func match_key(q: String, k: String) -> bool:
	var stem: String = k.substr(0, maxi(2, k.length() - 2)) if k.length() > 4 else k.substr(0, k.length() - 1)
	return q.begins_with(stem) or (q.length() >= 3 and k.begins_with(q))

func open_record(id: String) -> void:
	var r: Dictionary = RECORDS[id]
	var body: String = Data.CASE_FILE if id == "06-1147" else r.text
	screen.text = "[b]%s[/b]\n\n%s" % [r.title, body]
	AudioMan.sfx("blip", -6)
	found[id] = true
	if r.has("learn") and not learned.has(r.learn): learned.append(r.learn)

func _close() -> void:
	var clues: Array = []
	for id in found:
		for c in RECORDS[id].clues: clues.append(c)
	done.emit({"clues": clues, "learn": learned, "queries": log_count, "doakes_note": found.has("06-1188")})

func _process(_d: float) -> void:
	if Input.is_action_just_pressed("pause"): _close()

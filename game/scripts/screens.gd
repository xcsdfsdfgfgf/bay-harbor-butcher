class_name Screens
## Уникальные окна: доска (пробка), архив (ЭЛТ), газета, карта (бумага), дневник (пауза),
## магнитола (машина), билет (автобус), календарь (смена дня).

const MONO_DATES := ["", "2", "3", "4", "5", "6", "7"]

static func _lbl(t: String, size: int, col: Color, font: Font = null) -> Label:
	var l := UI.label(t, size, col)
	if font: l.add_theme_font_override("font", font)
	return l

static func _btn_flat(text: String, cb: Callable, col: Color, hover: Color, size := 8, font: Font = null) -> Button:
	var b := UI.button(text, cb, size)
	var n := StyleBoxEmpty.new()
	var h := StyleBoxFlat.new(); h.bg_color = hover
	for s in ["normal", "focus", "pressed", "disabled"]: b.add_theme_stylebox_override(s, n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("focus", h)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", col.darkened(0.3) if col.v > 0.5 else Color.WHITE)
	b.add_theme_color_override("font_focus_color", col.darkened(0.3) if col.v > 0.5 else Color.WHITE)
	if font: b.add_theme_font_override("font", font)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b

# ------------------------------------------------------------------ доска
class Strings extends Control:
	var lines: Array = []
	func _draw() -> void:
		for l in lines:
			var a: Vector2 = l[0]; var b: Vector2 = l[1]
			var mid := (a + b) / 2.0 + Vector2(0, 10)
			var pts := PackedVector2Array()
			for i in 13:
				var t := i / 12.0
				pts.append(a.lerp(mid, t).lerp(mid.lerp(b, t), t))
			draw_polyline(pts, Color("b3242b"), 1.2)
		for l in lines:
			for p in [l[0], l[1]]:
				draw_circle(p, 2.2, Color("c0461f")); draw_circle(p - Vector2(0.6, 0.6), 0.9, Color("f0b0a0"))

static func board() -> Control:
	var root := Control.new(); UI.full(root)
	root.add_child(UI.dim(0.85))
	var frame := ColorRect.new(); frame.color = Color("3a2418"); frame.position = Vector2(10, 6); frame.size = Vector2(460, 258); root.add_child(frame)
	var cork := TextureRect.new(); cork.texture = load("res://assets/ui/cork.png"); cork.position = Vector2(14, 10); root.add_child(cork)
	var strings := Strings.new(); UI.full(strings); strings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# полароид Рэя
	var pol := ColorRect.new(); pol.color = Color("f4f1e8"); pol.position = Vector2(150, 18); pol.size = Vector2(64, 76); pol.rotation = -0.04; root.add_child(pol)
	var ph := TextureRect.new(); ph.texture = UI.portrait("ray"); ph.position = Vector2(6, 5); ph.size = Vector2(52, 52); ph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pol.add_child(ph)
	var cap := _lbl("РЭЙ КАСТИЛЬО", 6, Color("21263f"), UI.font_mono); cap.position = Vector2(6, 60); pol.add_child(cap)
	if Game.has("ray_dead"):
		var x := _lbl("X", 40, Color("b3242b", 0.85), UI.font_bold); x.position = Vector2(16, 6); pol.add_child(x)
	var ray_pin := Vector2(182, 18)
	# карточки улик
	var slots := [Vector2(22, 20), Vector2(22, 76), Vector2(230, 20), Vector2(230, 76), Vector2(22, 134), Vector2(126, 134), Vector2(230, 134), Vector2(22, 188), Vector2(126, 188), Vector2(230, 188)]
	var detail := _lbl("Наведи на карточку — прочитать целиком.", 6, Color("f4f1e8"), UI.font_mono)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; detail.position = Vector2(20, 241); detail.size = Vector2(320, 14)
	var i := 0
	for c in Game.clues:
		if i >= slots.size(): break
		var pos: Vector2 = slots[i]
		var card := ColorRect.new()
		card.color = Color("fff3a8") if not c.proof else Color("f4f1e8")
		card.position = pos; card.size = Vector2(100, 50); card.rotation = randf_range(-0.04, 0.04)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		var full: String = c.title + ": " + c.text
		card.mouse_entered.connect(func(): detail.text = full)
		root.add_child(card)
		if c.proof:
			var band := ColorRect.new(); band.color = Color("b3242b"); band.size = Vector2(100, 9); band.mouse_filter = Control.MOUSE_FILTER_IGNORE; card.add_child(band)
			var bl := _lbl("ДОКАЗАТЕЛЬСТВО", 6, Color.WHITE, UI.font_bold); bl.position = Vector2(3, -1); card.add_child(bl)
		var t := _lbl(c.title, 7, Color("21263f"), UI.font_bold); t.position = Vector2(4, 9 if c.proof else 2); card.add_child(t)
		var tx := _lbl(c.text, 5, Color("3e3d4c"), UI.font_mono); tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tx.position = Vector2(4, 19 if c.proof else 12); tx.size = Vector2(92, 30); tx.clip_text = true; card.add_child(tx)
		strings.lines.append([pos + Vector2(50, 2), ray_pin] if c.proof else [pos + Vector2(50, 2), pos + Vector2(50, 2)])
		i += 1
	if Game.clues.is_empty():
		var e := ColorRect.new(); e.color = Color("fff3a8"); e.position = Vector2(26, 22); e.size = Vector2(112, 40); root.add_child(e)
		var el := _lbl("Пусто. Начни с архива\nв лаборатории.", 7, Color("21263f"), UI.font_mono); el.position = Vector2(4, 4); e.add_child(el)
	strings.lines.append([ray_pin, ray_pin])
	root.add_child(detail)
	# правая колонка: распорядок, подготовка, что дальше
	var sched := _paper(Vector2(348, 16), Vector2(114, 92), Color("f4f1e8"), "РАСПОРЯДОК РЭЯ")
	var stext := ""
	if Game.schedule_known.is_empty(): stext = "— неизвестно.\nСледи за ним сам\nили спроси бармена."
	var slines: Array = []
	for k in Game.schedule_known: slines.append("· " + str(Game.schedule_known[k]))
	if not slines.is_empty(): stext = "\n".join(_fit_lines(slines, 102, 76))
	sched.add_child(_body(stext, 102))
	root.add_child(sched)
	var prep := _paper(Vector2(348, 112), Vector2(114, 58), Color("dfe9f2"), "ПОДГОТОВКА")
	var pt := ("[x] " if Game.has("has_kit") else "[ ] ") + "набор из дома\n"
	pt += ("[x] " if Game.room_ready() else "[ ] ") + "плёнка %d/6 (заброшка)\n" % Game.wrap_count()
	pt += ("[x] " if Game.has("photos_up") else "[ ] ") + "фото на стене\n"
	pt += ("[x] " if Game.has_clue("trunk_blood") else ("[~] " if Game.has("has_sample") else "[ ] ")) + "образец из багажника"
	prep.add_child(_body(pt, 102))
	root.add_child(prep)
	var nxt := _paper(Vector2(330, 174), Vector2(132, 84), Color("f7c6d0"), "ЧТО ДАЛЬШЕ")
	nxt.rotation = 0.03
	var steps := Game.next_steps()
	var nlines: Array = []
	for s in steps.slice(0, 3): nlines.append("→ " + str(s))
	nxt.add_child(_body("\n".join(_fit_lines(nlines, 120, 68)), 120))
	root.add_child(nxt)
	root.add_child(strings)
	var hint := _lbl("Tab — закрыть", 7, Color("f4f1e8")); hint.position = Vector2(20, 256); root.add_child(hint)
	return root

static func _paper(pos: Vector2, size: Vector2, col: Color, title: String) -> ColorRect:
	var p := ColorRect.new(); p.color = col; p.position = pos; p.size = size; p.rotation = randf_range(-0.03, 0.03)
	var pin := ColorRect.new(); pin.color = Color("4063b2"); pin.size = Vector2(4, 4); pin.position = Vector2(size.x / 2 - 2, -1); p.add_child(pin)
	var t := _lbl(title, 7, Color("673347"), UI.font_bold); t.position = Vector2(5, 3); p.add_child(t)
	return p

static func _fit_lines(lines: Array, w: float, h: float) -> Array:
	## сколько строк влезает в записку (моно 6px ≈ 3.7px на символ, 8px строка); лишнее — «…»
	var per := maxi(8, int(w / 3.7))
	var max_rows := int(h / 8.0)
	var out: Array = []
	var used := 0
	for i in lines.size():
		var rows := int(ceil(float(str(lines[i]).length()) / per))
		var limit := max_rows if i == lines.size() - 1 else max_rows - 1
		if used + rows > limit:
			if out.is_empty(): out.append(str(lines[i]).substr(0, per * max_rows - 1) + "…")
			else: out.append("… (ещё %d)" % (lines.size() - i))
			break
		out.append(lines[i]); used += rows
	return out

static func _body(t: String, w: float) -> Label:
	var l := _lbl(t, 6, Color("21263f"), UI.font_mono); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = Vector2(5, 14); l.size = Vector2(w, 0); l.custom_minimum_size = Vector2(w, 0)
	return l

# ------------------------------------------------------------------ архив (ЭЛТ)
class Crt extends Control:
	var full_text := ""
	var shown := 0.0
	var lbl: Label
	var t := 0.0
	func _process(delta: float) -> void:
		t += delta
		shown += delta * 180.0
		lbl.text = full_text.substr(0, int(shown)) + ("█" if int(t * 2) % 2 == 0 else " ")
		queue_redraw()
	func _draw() -> void:
		draw_rect(Rect2(30, 14, 420, 236), Color("061208"))
		for y in range(14, 250, 2): draw_line(Vector2(30, y), Vector2(450, y), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(30, 14, 420, 236), Color(0.2, 1, 0.4, 0.03 + 0.01 * sin(t * 40.0)))
		draw_rect(Rect2(24, 8, 432, 248), Color("2b2b2b"), false, 6.0)

static func archive_terminal(text: String) -> Control:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.9))
	var crt := Crt.new(); UI.full(crt); root.add_child(crt)
	var l := _lbl("", 7, Color("63f28a"), UI.font_mono); l.position = Vector2(40, 22); l.size = Vector2(400, 210)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_shadow_color", Color(0.2, 1, 0.4, 0.35)); l.add_theme_constant_override("shadow_offset_x", 1)
	crt.add_child(l)
	crt.lbl = l
	crt.full_text = "MDPD // АРХИВ ДЕЛ v2.1    ДОСТУП: МОРГАН Д. (ЛАБ.)\n> open case 06-1147\n\n" + text
	return root

# ------------------------------------------------------------------ газета
static func drawing() -> Control:
	## детский рисунок фломастерами от Астор (после того, как Декстер отвёз её на экскурсию)
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.7))
	var page := ColorRect.new(); page.color = Color("f7f3e6"); page.position = Vector2(110, 24); page.size = Vector2(260, 200); page.rotation = 0.025; root.add_child(page)
	var sun := Line2D.new(); sun.width = 3; sun.default_color = Color("e0c25a")
	for i in 17: sun.add_point(Vector2(214, 34) + Vector2(18, 0).rotated(i * TAU / 16.0))
	page.add_child(sun)
	for i in 8:
		var ray := Line2D.new(); ray.width = 2; ray.default_color = Color("e0c25a")
		var dir := Vector2(1, 0).rotated(i * TAU / 8.0)
		ray.add_point(Vector2(214, 34) + dir * 24); ray.add_point(Vector2(214, 34) + dir * 34); page.add_child(ray)
	var grass := Line2D.new(); grass.width = 3; grass.default_color = Color("84ad42")
	for i in 27: grass.add_point(Vector2(10 + i * 9, 170 + (4 if i % 2 == 0 else 0)))
	page.add_child(grass)
	# фигурки: Декстер (высокий), Рита, Астор, Коди
	var figs := [[60, 1.25, Color("394071"), "ДЯДЯ ДЕКС"], [110, 1.1, Color("c85a7c"), "МАМА"], [150, 0.85, Color("c0461f"), "Я"], [185, 0.7, Color("4f9a94"), "КОДИ"]]
	for f in figs:
		var x: float = f[0]; var k: float = f[1]; var c: Color = f[2]
		var body := Line2D.new(); body.width = 2.5; body.default_color = c
		var top := 168.0 - 70.0 * k
		body.add_point(Vector2(x - 8 * k, 168)); body.add_point(Vector2(x, top + 26 * k)); body.add_point(Vector2(x + 8 * k, 168))
		page.add_child(body)
		var torso := Line2D.new(); torso.width = 2.5; torso.default_color = c
		torso.add_point(Vector2(x, top + 26 * k)); torso.add_point(Vector2(x, top + 10 * k)); page.add_child(torso)
		var arms := Line2D.new(); arms.width = 2.5; arms.default_color = c
		arms.add_point(Vector2(x - 12 * k, top + 12 * k)); arms.add_point(Vector2(x + 12 * k, top + 12 * k)); page.add_child(arms)
		var head := Line2D.new(); head.width = 2; head.default_color = Color("6c4f40")
		for i in 13: head.add_point(Vector2(x, top) + Vector2(7 * k, 0).rotated(i * TAU / 12.0))
		page.add_child(head)
		var nm := _lbl(f[3], 6, c, UI.font_bold); nm.position = Vector2(x - 18, 172); page.add_child(nm)
	var cap := _lbl("СПАСИБО ЧТО ОТВЁЗ НА ЭКСКУРСИЮ!!!\nты самый нестрашный взрослый. Астор", 7, Color("c0461f"), UI.font_bold)
	cap.position = Vector2(12, 8); page.add_child(cap)
	var hint := _lbl("E — убрать на холодильник", 7, Color("f4f1e8")); hint.position = Vector2(170, 246); root.add_child(hint)
	return root

static func newspaper(text: String) -> Control:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.7))
	var page := TextureRect.new(); page.texture = load("res://assets/ui/newspaper.png"); page.position = Vector2(60, 30); page.rotation = -0.02; root.add_child(page)
	var mast := _lbl("МАЙАМИ КУРЬЕР", 16, Color("15172a"), UI.font_bold); mast.position = Vector2(14, 4); page.add_child(mast)
	var date := _lbl("%s · %s октября 2006 · 50 центов" % [Game.DAY_NAMES[clampi(Game.day, 1, 6)], MONO_DATES[clampi(Game.day, 1, 6)]], 6, Color("3e3d4c"), UI.font_mono)
	date.position = Vector2(200, 10); page.add_child(date)
	var line := ColorRect.new(); line.color = Color("15172a"); line.position = Vector2(14, 28); line.size = Vector2(332, 2); page.add_child(line)
	var head := _lbl(text, 9, Color("15172a"), UI.font_bold); head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.position = Vector2(126, 38); head.size = Vector2(220, 50); page.add_child(head)
	var ex: Array = Game.news_extra() if text != Data.NEWS_GONE else []
	if not ex.is_empty():
		var box := ColorRect.new(); box.color = Color(0.93, 0.9, 0.81); box.position = Vector2(122, 100); box.size = Vector2(230, 72); page.add_child(box)
		var et := _lbl("КРИМИНАЛЬНАЯ ХРОНИКА", 6, Color("8a1a1f"), UI.font_bold); et.position = Vector2(126, 104); page.add_child(et)
		var eb := _lbl("• " + "\n• ".join(ex), 6, Color("21263f"), UI.font_mono); eb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		eb.position = Vector2(126, 114); eb.size = Vector2(220, 60); page.add_child(eb)
	var hint := _lbl("E — закрыть", 7, Color.WHITE); hint.position = Vector2(210, 250); root.add_child(hint)
	return root

# ------------------------------------------------------------------ карта
class MapMarks extends Control:
	var marks: Array = []
	var you := Vector2(-1, -1)
	var t := 0.0
	func _process(d: float) -> void:
		t += d; queue_redraw()
	func _draw() -> void:
		for m in marks:
			draw_arc(m[0], m[1], 0, TAU, 20, Color("b3242b", 0.85), 1.4)
		if you.x >= 0:
			var s := 4.0 + sin(t * 5.0)
			draw_line(you - Vector2(s, s), you + Vector2(s, s), Color("b3242b"), 2.0)
			draw_line(you + Vector2(-s, s), you + Vector2(s, -s), Color("b3242b"), 2.0)

static func paper_map(player_pos: Vector2, in_city: bool) -> Control:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.8))
	var bg := TextureRect.new(); bg.texture = load("res://assets/ui/mappaper.png"); UI.full(bg); root.add_child(bg)
	var tex := TextureRect.new(); tex.texture = load("res://assets/maps/city_mini.png"); tex.position = Vector2(46, 14); tex.size = Vector2(300, 192)
	tex.stretch_mode = TextureRect.STRETCH_SCALE; tex.modulate = Color(1.0, 0.92, 0.78); root.add_child(tex)
	var k := 300.0 / 1600.0
	var marks := MapMarks.new(); UI.full(marks); marks.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(marks)
	var places := [["Дом", 200, 600], ["Метро", 676, 290], ["Мойка Рэя", 1132, 290], ["Заброшка", 1372, 290], ["Рита", 122, 286],
		["«Тики»", 630, 600], ["Парк", 1020, 480], ["Дом Рэя", 1350, 600], ["Марина", 1400, 760]]
	for p in places:
		var pos := Vector2(46, 14) + Vector2(p[1], p[2]) * k
		marks.marks.append([pos, 7.0])
		var l := _lbl(p[0], 6, Color("673347"), UI.font_bold); l.position = pos + Vector2(6, -12); root.add_child(l)
	if in_city: marks.you = Vector2(46, 14) + player_pos * k
	var leg := ColorRect.new(); leg.color = Color("f4efdf"); leg.position = Vector2(356, 18); leg.size = Vector2(112, 186); leg.rotation = 0.02; root.add_child(leg)
	var lt := _lbl("ЗАМЕТКИ", 8, Color("673347"), UI.font_bold); lt.position = Vector2(6, 4); leg.add_child(lt)
	var notes := "X — ты\n\nРэй ходит из бара домой по тротуару вдоль парка — там темно.\n\nЗадняя дверь «Тики» — в переулке.\n\nМашина у дома, автобусные остановки — быстрые поездки."
	var nl := _lbl(notes, 6, Color("21263f"), UI.font_mono); nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; nl.position = Vector2(6, 18); nl.size = Vector2(100, 160); leg.add_child(nl)
	var h := _lbl("M — закрыть", 7, Color("3e3d4c")); h.position = Vector2(46, 212); root.add_child(h)
	return root

# ------------------------------------------------------------------ дневник (пауза)
static func notebook(on_continue: Callable, on_menu: Callable) -> Control:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.75))
	var page := TextureRect.new(); page.texture = load("res://assets/ui/notebook.png"); page.position = Vector2(90, 26); page.rotation = -0.015; root.add_child(page)
	for i in 9:
		var ring := ColorRect.new(); ring.color = Color("5a5a63"); ring.position = Vector2(-4, 14 + i * 23); ring.size = Vector2(10, 4); page.add_child(ring)
	var t := _lbl("Дневник. Пауза", 12, Color("21263f"), UI.font_bold); t.position = Vector2(34, 4); page.add_child(t)
	var v := VBoxContainer.new(); v.position = Vector2(34, 30); v.add_theme_constant_override("separation", 0); page.add_child(v)
	var ink := Color("2a3a8a"); var hov := Color(0.16, 0.23, 0.54, 0.15)
	v.add_child(_btn_flat("→ Продолжить", on_continue, ink, hov, 9, UI.font_mono))
	v.add_child(_btn_flat("→ Выйти в меню (сохранение — только когда спишь)", on_menu, ink, hov, 8, UI.font_mono))
	# настройки
	var sv := VBoxContainer.new(); sv.position = Vector2(34, 66); sv.add_theme_constant_override("separation", 0); page.add_child(sv)
	for bus in [["Music", "Музыка"], ["SFX", "Звуки"], ["Voice", "Голоса"]]:
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 4); sv.add_child(row)
		var lb := _lbl("", 7, Color("21263f"), UI.font_mono); lb.custom_minimum_size = Vector2(110, 0); row.add_child(lb)
		var upd := func(): lb.text = "%s: %d%%" % [bus[1], int(round(AudioMan.vols[bus[0]] * 100))]
		upd.call()
		var bname: String = bus[0]
		var dn := func():
			AudioMan.set_vol(bname, AudioMan.vols[bname] - 0.1)
			upd.call()
		var upf := func():
			AudioMan.set_vol(bname, AudioMan.vols[bname] + 0.1)
			upd.call()
		row.add_child(_btn_flat("[−]", dn, ink, hov, 7, UI.font_mono))
		row.add_child(_btn_flat("[+]", upf, ink, hov, 7, UI.font_mono))
	var fs_row := HBoxContainer.new(); sv.add_child(fs_row)
	var fs_lbl := _lbl("", 7, Color("21263f"), UI.font_mono); fs_lbl.custom_minimum_size = Vector2(110, 0); fs_row.add_child(fs_lbl)
	var fs_upd := func(): fs_lbl.text = "Экран: " + ("полный" if root.get_window().mode == Window.MODE_FULLSCREEN else "окно")
	var fs_toggle := func():
		var w := root.get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		AudioMan.fullscreen = w.mode == Window.MODE_FULLSCREEN
		AudioMan.save_settings()
		fs_upd.call()
	fs_row.add_child(_btn_flat("[сменить]", fs_toggle, ink, hov, 7, UI.font_mono))
	fs_upd.call_deferred()
	# голоса и лёгкие эффекты
	var vo_row := HBoxContainer.new(); sv.add_child(vo_row)
	var vo_lbl := _lbl("", 7, Color("21263f"), UI.font_mono); vo_lbl.custom_minimum_size = Vector2(110, 0); vo_row.add_child(vo_lbl)
	var vo_upd := func(): vo_lbl.text = "Озвучка: " + ("вкл" if AudioMan.voice_on else "выкл")
	var vo_toggle := func():
		AudioMan.voice_on = not AudioMan.voice_on
		if not AudioMan.voice_on: AudioMan.stop_voice()
		AudioMan.save_settings(); vo_upd.call()
	vo_row.add_child(_btn_flat("[сменить]", vo_toggle, ink, hov, 7, UI.font_mono))
	vo_upd.call()
	var fx_row := HBoxContainer.new(); sv.add_child(fx_row)
	var fx_lbl := _lbl("", 7, Color("21263f"), UI.font_mono); fx_lbl.custom_minimum_size = Vector2(110, 0); fx_row.add_child(fx_lbl)
	var fx_upd := func(): fx_lbl.text = "Эффекты: " + ("лёгкие" if AudioMan.fx_low else "полные")
	var fx_toggle := func():
		AudioMan.fx_low = not AudioMan.fx_low
		AudioMan.save_settings(); fx_upd.call()
		Engine.max_fps = 60 if AudioMan.fx_low else 0
	fx_row.add_child(_btn_flat("[сменить]", fx_toggle, ink, hov, 7, UI.font_mono))
	fx_upd.call()
	var help := "WASD — ходить   Shift — красться   E — действие\nT — ждать (×12)   Tab — доска   M — карта   F11 — экран\n" + Game.day_str()
	var hl := _lbl(help, 6, Color("3e3d4c"), UI.font_mono); hl.position = Vector2(34, 150); page.add_child(hl)
	return root

# ------------------------------------------------------------------ магнитола / билет
static func travel(bus: bool, dests: Array, on_pick: Callable, on_cancel: Callable) -> Control:
	var root := Control.new(); UI.full(root); root.add_child(UI.dim(0.65))
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 0)
	if bus:
		var t := ColorRect.new(); t.color = Color("e0c25a"); t.position = Vector2(150, 30); t.size = Vector2(180, 214); t.rotation = 0.02; root.add_child(t)
		for i in 12:
			var hole := ColorRect.new(); hole.color = Color(0.03, 0.04, 0.08, 0.75); hole.size = Vector2(4, 4); hole.position = Vector2(4, 8 + i * 17); t.add_child(hole)
		var h := _lbl("MIAMI-DADE TRANSIT\nБИЛЕТ · $1.25 · 25 мин", 7, Color("21263f"), UI.font_bold); h.position = Vector2(14, 6); t.add_child(h)
		v.position = Vector2(14, 34); t.add_child(v)
		for d in dests: v.add_child(_btn_flat("○ " + d[0], on_pick.bind(d), Color("21263f"), Color(0, 0, 0, 0.12), 8, UI.font_mono))
		v.add_child(_btn_flat("× Не ехать", on_cancel, Color("673347"), Color(0, 0, 0, 0.12), 8, UI.font_mono))
	else:
		var dash := ColorRect.new(); dash.color = Color("1a1a22"); dash.position = Vector2(100, 40); dash.size = Vector2(280, 196); root.add_child(dash)
		var knob1 := ColorRect.new(); knob1.color = Color("5a5a63"); knob1.position = Vector2(14, 160); knob1.size = Vector2(22, 22); dash.add_child(knob1)
		var knob2 := ColorRect.new(); knob2.color = Color("5a5a63"); knob2.position = Vector2(244, 160); knob2.size = Vector2(22, 22); dash.add_child(knob2)
		var lcd := ColorRect.new(); lcd.color = Color("0c2a18"); lcd.position = Vector2(46, 12); lcd.size = Vector2(188, 170); dash.add_child(lcd)
		var h := _lbl("FM 101.5 · МАЙАМИ · 15 мин", 7, Color("63f28a"), UI.font_mono); h.position = Vector2(6, 4); lcd.add_child(h)
		v.position = Vector2(6, 18); lcd.add_child(v)
		for d in dests: v.add_child(_btn_flat("> " + d[0], on_pick.bind(d), Color("63f28a"), Color(0.39, 0.95, 0.54, 0.18), 8, UI.font_mono))
		v.add_child(_btn_flat("> выключить мотор", on_cancel, Color("c0461f"), Color(0.75, 0.27, 0.12, 0.2), 8, UI.font_mono))
	(v.get_child(0) as Button).call_deferred("grab_focus")
	return root

# ------------------------------------------------------------------ календарь
static func calendar(day: int, sub: String) -> Control:
	var root := Control.new(); UI.full(root)
	var bg := ColorRect.new(); bg.color = Color("0d0f1c"); UI.full(bg); root.add_child(bg)
	var page := ColorRect.new(); page.color = Color("f4f1e8"); page.position = Vector2(170, 40); page.size = Vector2(140, 150); page.rotation = -0.02; root.add_child(page)
	var top := ColorRect.new(); top.color = Color("b3242b"); top.size = Vector2(140, 26); page.add_child(top)
	var m := _lbl("ОКТЯБРЬ 2006", 9, Color.WHITE, UI.font_bold); m.position = Vector2(26, 6); top.add_child(m)
	var num := _lbl(MONO_DATES[clampi(day, 1, 6)], 54, Color("21263f"), UI.font_bold); num.position = Vector2(48, 26); page.add_child(num)
	var dn := _lbl(Game.DAY_NAMES[clampi(day, 1, 6)], 11, Color("673347"), UI.font_bold); dn.position = Vector2(0, 108); dn.size = Vector2(140, 14)
	dn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; page.add_child(dn)
	if sub != "":
		var s := _lbl(sub, 8, UI.SAND, UI.font_mono); s.position = Vector2(60, 204); s.size = Vector2(360, 50)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; root.add_child(s)
	return root

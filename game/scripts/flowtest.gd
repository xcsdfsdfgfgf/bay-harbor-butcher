extends Node
## Сюжетный автотест: проходит ключевые ветки через игровые функции и проверяет состояние.

var main: Node
var fails := 0

func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout

func check(cond: bool, what: String) -> void:
	if cond: print("OK   ", what)
	else:
		print("FAIL ", what); fails += 1

func top():
	var ch: Array = main.overlay.get_children()
	return ch[-1] if ch.size() > 0 else null

func finish_dialogs() -> void:
	for i in 60:
		var d = null
		for c in main.overlay.get_children():
			if c.get("nodes") != null: d = c
		if d == null: return
		if d.waiting_choice:
			var pick_ch = null
			for ch in d.nodes[d.idx].choices:
				if ch.has("need_flag") and not Game.has(ch.need_flag): continue
				if ch.has("not_flag") and Game.has(ch.not_flag): continue
				pick_ch = ch; break
			d._pick(pick_ch)
		elif d.typing: d.chars = 9999; d._process(0.0)
		else: d._advance()
		await wait(0.05)

func door(id: String) -> Dictionary:
	for d in main.world.md.doors:
		if d.id == id: return d
	return {}

func goto(map: String, spawn: String, day: int, minute: int) -> void:
	Game.day = day; Game.minute = minute
	main.change_map(map, spawn)
	await wait(0.9)
	await finish_dialogs()

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	await wait(1.0)
	check(AudioMan.voice_files.size() > 140, "озвучка найдена: %d" % AudioMan.voice_files.size())
	check(AudioMan.has_voice("dexter", Data.INTRO[0]), "голос интро")
	check(AudioMan.has_voice("doakes", Data.DIALOGS.work2[1].text), "голос Доакса")
	check(AudioMan.has_voice("harry", Data.HARRY.need_proof), "голос Гарри")
	check(AudioMan.lists.size() >= 6, "плейлисты: %s" % str(AudioMan.lists.keys()))
	for c in main.overlay.get_children(): c.queue_free()
	Game.new_game(1)
	main._start_world("apt", "bed")
	await wait(1.0)
	main.world._interact("kit")
	check(Game.has("has_kit"), "взял набор")
	# сон днём запрещён
	main.do_sleep()
	check(Game.day == 1, "днём не спится")
	# работа пн
	await goto("lab", "door", 1, 9 * 60)
	check(Game.has("brief_d1"), "брифинг пн")
	main.lab_task("spatter")
	await wait(0.3)
	top().score = 0.8; top().done.emit({"score": 0.8})
	await wait(2.5)
	check(Game.has("work_d1") and Game.minute >= 17 * 60, "работа пн сделана, 17:00")
	main.open_archive()
	await wait(0.3)
	var arc = top()
	arc.query("тики")
	check(arc.results.get_child_count() >= 1, "архив: поиск «тики»")
	arc.query("Кастильо")
	await wait(0.05)
	arc.open_record("06-1147"); arc.open_record("05-0388"); arc.open_record("06-1203")
	arc.query("элены")
	await wait(0.05)
	check(arc.results.get_child_count() >= 2, "архив: падеж «элены» находит")
	arc._close()
	await wait(0.3)
	check(Game.has_clue("case_file") and Game.has_clue("photo_elena") and Game.has_clue("threat"), "архив")
	check(Game.schedule_known.has("booth"), "архив: алиби бармена → расписание")
	# пн вечером — мойка, Рэй в офисе один
	await goto("city", "carwash", 1, 19 * 60)
	var dd := door("carwash")
	main.world._door(dd)
	await wait(0.9)
	check(Game.current_map == "carwash", "вход на мойку в office_late (открыто)")
	check(main.world.ray != null, "Рэй в офисе")
	# ночь пн→вт: взлом дома Рэя днём во вторник
	await goto("city", "rayhouse", 2, 12 * 60)
	for k in main.world.npcs.keys():
		if k.begins_with("civ"): main.world._rm_npc(k)
	main.world._door(door("rayhouse"))
	await wait(0.4)
	var lp = top()
	check(lp != null and lp.get("pins") != null, "замок дома Рэя")
	lp.done.emit({"ok": true, "loud": 0.2})
	await wait(1.0)
	check(Game.current_map == "rayhouse", "вошёл в дом Рэя")
	main.world._hold_done("trunk")
	main.world._hold_done("closet")
	check(Game.has("has_sample") and Game.has_clue("ring"), "образец и кольцо")
	# анализ образца ночью в лаборатории
	await goto("lab", "door", 2, 22 * 60)
	main.lab_task("typing")
	await wait(0.3)
	top().done.emit({"ok": true})
	await wait(0.3)
	check(Game.has_clue("trunk_blood") and Game.proof_count() == 2, "кровь в багажнике — 2 доказательства")
	# заброшка: плёнка
	await goto("abandoned", "door", 2, 23 * 60)
	for i in 6: main.world._hold_done("wrap%d" % (i + 1))
	main.world._interact("photos")
	check(Game.room_ready() and Game.has("photos_up"), "комната готова, фото")
	# бар вт: бармен
	await goto("bar", "door", 2, 21 * 60 + 30)
	check(main.world.ray != null, "Рэй в баре во вторник")
	main.world._interact("bartender")
	await wait(0.2)
	await finish_dialogs()
	check(Game.schedule_known.has("booth"), "бармен рассказал про бар")
	# захват по дороге из бара
	await goto("city", "bar", 2, 23 * 60 + 40)
	var w = main.world
	check(w.ray != null, "Рэй идёт домой")
	if w.ray:
		w.player.position = w.ray.position - w.ray.face_vec * 10
		await wait(0.1)
		w.player.position = w.ray.position - w.ray.face_vec * 10
		w.do_capture()
	await wait(4.5)
	check(Game.has("ray_captured"), "Рэй захвачен")
	var r = top()
	check(r != null and r.get("cuts") != null, "ритуал открыт")
	if r:
		for c in Game.clues: r._present(c)
		r._enough()
		check(r.proved, "доказано в ритуале")
		r.done.emit({"released": false, "proved": true, "mess": 0.1, "bags": 4})
	await wait(3.5)
	check(Game.has("ray_dead") and Game.bags == 4, "Рэй мёртв, 4 мешка")
	check(Game.current_map == "city", "в марине")
	main.start_boat()
	await wait(0.3)
	top().done.emit({"dumped": true, "spotted": false, "minutes": 50})
	await wait(0.3)
	check(Game.has("bags_dumped") and Game.bags == 0, "мешки утоплены")
	print("TRACES ", Game.traces)
	print("ENDING EXPECTED ", Game.final_ending())
	await goto("apt", "bed", 3, 3 * 60)
	main.do_sleep()
	await wait(2.5)
	check(Game.ending_fired, "концовка после сна")
	# --- брызги: два удара + поза
	var sp = load("res://scripts/mg_spatter.gd").new()
	sp.params = {"drops": 6, "sources": 2}
	main.overlay.add_child(sp)
	await wait(0.1)
	check(sp.origins.size() == 2 and sp.drops.size() == 6, "брызги: 2 источника, 6 капель")
	for d in sp.drops: sp.strings.append((sp.origins[d.src] - d.pos).angle())
	sp.guesses = [sp.origins[1], sp.origins[0]]
	sp._posture(sp.posture)
	check(sp.score > 0.95, "брызги: точный ответ = %.2f" % sp.score)
	var wrong := "lie" if sp.posture != "lie" else "stand"
	sp._posture(wrong)
	check(sp.score < 0.6, "брызги: не та поза режет оценку")
	sp.queue_free()
	# --- электрофорез
	var none_seen := false
	var match_seen := false
	for it in 12:
		var bt = load("res://scripts/mg_bloodtype.gd").new()
		bt.params = {"mode": "work"}
		main.overlay.add_child(bt)
		await wait(0.02)
		var smp: Array = bt.lanes[0].bands
		check(smp.size() == 4, "электрофорез: одна полоса выпала") if it == 0 else null
		if bt.answer >= 0:
			match_seen = true
			var full: Array = bt.lanes[bt.answer + 1].bands
			var sub := true
			for b in smp:
				if not full.has(b): sub = false
			if not sub: check(false, "электрофорез: образец ⊂ ответа")
			var others_full := 0
			for i in range(1, 4):
				if i - 1 == bt.answer: continue
				var all_in := true
				for b in smp:
					if not bt.lanes[i].bands.has(b): all_in = false
				if all_in: others_full += 1
			if others_full > 0: print("note: родственник тоже подходит (редко)")
			bt._pick(bt.answer + 1); if not bt.ok: check(false, "электрофорез: верный выбор")
		else:
			none_seen = true
			bt._pick(bt.lanes.size() - 1); if not bt.ok: check(false, "электрофорез: «нет совпадения»")
		bt.queue_free()
	check(match_seen, "электрофорез: бывают совпадения")
	# --- взлом: катушка
	var lkp = null
	for it in 30:
		lkp = load("res://scripts/mg_lockpick.gd").new()
		lkp.params = {"diff": 2}
		main.overlay.add_child(lkp)
		await wait(0.02)
		var has_spool := false
		for q in lkp.pins:
			if q.kind == "spool": has_spool = true
		if has_spool: break
		lkp.queue_free(); lkp = null
	check(lkp != null, "взлом: бывают катушки")
	if lkp:
		lkp.freeze_done = true
		for i in lkp.pins.size():
			if lkp.pins[i].kind == "spool": lkp.sel = i
		var pn: Dictionary = lkp.pins[lkp.sel]
		pn.h = pn.target
		lkp._process(0.016)
		check(pn.false_set and not pn.set, "взлом: ложная посадка")
		lkp.queue_free()
	# --- лодка: глубина, мель, рыбак
	var bo = load("res://scripts/mg_boat.gd").new()
	bo.params = {"bags": 2}
	main.overlay.add_child(bo)
	await wait(0.05)
	bo.finished = true
	check(bo.depth_at(Vector2(1100, bo.trench_y)) >= 200, "лодка: впадина глубокая")
	var far_y: float = bo.trench_y + 300.0 if bo.trench_y < 270 else bo.trench_y - 300.0
	check(bo.depth_at(Vector2(950, far_y)) < 200, "лодка: вне впадины мелко")
	bo.fisher = Vector2(1180, 20)
	bo.pos = Vector2(950, far_y); bo.spd = 0.0; bo._drop()
	check(bo.shallow == 1 and not bo.witness, "лодка: мешок на мели")
	bo.pos = bo.fisher + Vector2(30, 0); bo.spd = 40.0; bo._drop()
	check(bo.witness, "лодка: рыбак видит сброс")
	bo.queue_free()
	await wait(0.1)
	# --- хвост Доакса: отрыв в толпе
	Game.new_game(1)
	await goto("city", "apt", 3, 19 * 60)
	var wd = main.world
	wd._spawn_doakes()
	await wait(0.3)
	await finish_dialogs()
	check(wd.npcs.has("doakes_tail"), "Доакс на хвосте")
	var civs: Array = []
	for k in wd.npcs:
		if k.begins_with("civ"): civs.append(wd.npcs[k])
	check(civs.size() >= 2, "есть прохожие: %d" % civs.size())
	if wd.npcs.has("doakes_tail") and civs.size() >= 2:
		var dk = wd.npcs.doakes_tail
		var lost := false
		for i in 400:
			civs[0].position = wd.player.position + Vector2(6, 0)
			civs[1].position = wd.player.position + Vector2(-6, 0)
			dk.position = wd.player.position + Vector2(0, 100)
			if wd._doakes_lose_tick(dk, 100.0, 0.05):
				lost = true; break
		check(lost and Game.has("lost_doakes") and not wd.npcs.has("doakes_tail"), "оторвался от Доакса в толпе")
	# --- ритуал: ремни
	Game.new_game(1)
	var rt = load("res://scripts/mg_ritual.gd").new()
	rt.params = {"ready": true, "photos": false}
	main.overlay.add_child(rt)
	await wait(0.1)
	rt.stage = "wait"
	rt.strap_plan = [0.0]; rt.stage_t = 0.0
	rt._strap_tick(0.05)
	check(rt.strap_on >= 0, "ритуал: Рэй рвёт ремень")
	check(rt._strap_click(rt.BODY_POS + rt.STRAPS[rt.strap_on].p) and rt.strap_on == -1, "ритуал: затянул ремень")
	rt.strap_plan = [0.0]
	rt._strap_tick(0.05)
	rt._strap_tick(5.0)
	check(rt.scratched and rt.strap_on == -1, "ритуал: не успел — царапины")
	rt.queue_free()
	# --- поиск улик
	var got_s := [null]
	var se = load("res://scripts/mg_search.gd").new(); se.params = {"mode": "trunk"}
	main.overlay.add_child(se); await wait(0.05)
	se.done.connect(func(r): got_s[0] = r, CONNECT_ONE_SHOT)
	for sp2 in se.spots:
		if sp2.kind == "bleach": se._trunk_click(sp2.pos); break
	check(se.tries == 2 and not se.finished, "багажник: отбеливатель — мимо")
	for sp2 in se.spots:
		if sp2.kind == "blood": se._trunk_click(sp2.pos); break
	await wait(1.8)
	check(got_s[0] != null and got_s[0].ok, "багажник: мазок крови взят")
	se.queue_free()
	got_s[0] = null
	var sc = load("res://scripts/mg_search.gd").new(); sc.params = {"mode": "closet"}
	main.overlay.add_child(sc); await wait(0.05)
	sc.done.connect(func(r): got_s[0] = r, CONNECT_ONE_SHOT)
	var wrong_items := []
	for it in sc.items:
		if not it.has_ring: wrong_items.append(it)
	for k in 4: sc._closet_click(wrong_items[k].rect.get_center())
	await wait(1.8)
	check(got_s[0] != null and not got_s[0].ok and got_s[0].noise >= 1.0, "шкаф: нашумел — ушёл")
	sc.queue_free()
	got_s[0] = null
	var sl = load("res://scripts/mg_search.gd").new(); sl.params = {"mode": "ledger"}
	main.overlay.add_child(sl); await wait(0.05)
	sl.done.connect(func(r): got_s[0] = r, CONNECT_ONE_SHOT)
	sl._ledger_click(sl.row_rects[4].get_center())
	check(sl.tries == 1, "бухгалтерия: наличка — не мотив")
	sl._ledger_click(sl.row_rects[2].get_center())
	await wait(1.8)
	check(got_s[0] != null and got_s[0].ok, "бухгалтерия: страховка найдена")
	sl.queue_free()
	# --- подслушивание
	var got_e := [null]
	var ea = load("res://scripts/mg_eaves.gd").new()
	main.overlay.add_child(ea); await wait(0.05)
	ea.done.connect(func(r): got_e[0] = r, CONNECT_ONE_SHOT)
	ea.glance_in = 999.0
	ea.tick = 999.0; ea.feed = []
	ea._push("Пиво тёплое", true, false, false)
	ea._push("Канал всё спрячет.", true, true, false)
	ea._push("Полмиллиона. За тишину!", true, true, false)
	for e in ea.feed:
		if e.ray: ea._pick(e)
	check(ea.memory.size() == 3 and ea.keys_known() == 2, "подслушивание: память 3, ключевых 2")
	ea.ray_i = 99; ea.tick = 0.0
	for i in 80:
		if got_e[0] != null: break
		await wait(0.2)
	check(got_e[0] != null and got_e[0].ok, "подслушивание: признание засчитано %s" % str(got_e[0]))
	ea.queue_free()
	got_e[0] = null
	var eb = load("res://scripts/mg_eaves.gd").new()
	main.overlay.add_child(eb); await wait(0.05)
	eb.done.connect(func(r): got_e[0] = r, CONNECT_ONE_SHOT)
	eb.glance = 5.0; eb.tick = 999.0
	await wait(3.6)
	check(got_e[0] != null and not got_e[0].ok and got_e[0].alert >= 1.0, "подслушивание: Рэй заметил взгляд")
	eb.queue_free()
	# --- допрос: поймать на лжи
	Game.new_game(1)
	for cid in ["photo_elena", "ring", "case_file", "trunk_blood", "insurance", "confession", "threat"]: Game.add_clue(cid)
	var rq = load("res://scripts/mg_ritual.gd").new()
	rq.params = {"ready": true, "photos": false}
	main.overlay.add_child(rq)
	await wait(0.1)
	var cl := {}
	for c in Game.clues: cl[c.id] = c
	rq._present(cl.photo_elena)
	check(rq.lie == "robbery", "допрос: Рэй врёт про грабителя")
	var before: float = rq.composure
	rq._present(cl.ring)
	check(before - rq.composure >= 45.0 and rq.lie == "", "допрос: пойман на лжи (кольцо)")
	for k in ["case_file", "trunk_blood", "insurance", "confession"]: rq._present(cl[k])
	await wait(0.8)
	check(rq.broke, "допрос: Рэй сломался")
	rq.queue_free()
	# --- уборка после ритуала
	var got_c := [null]
	var rc = load("res://scripts/mg_ritual.gd").new()
	rc.params = {"ready": true, "photos": false}
	main.overlay.add_child(rc)
	await wait(0.1)
	rc.done.connect(func(r): got_c[0] = r, CONNECT_ONE_SHOT)
	for i in 30: rc.drops.append([Vector2(100 + i * 10, 150), Vector2.ZERO, 0.0, true])
	rc._start_clean()
	check(rc.stains.size() >= 5 and not rc.wrapped, "уборка: есть пятна, плёнка не свёрнута")
	rc.clean_t = 99.0; rc.wrapped = true
	for st in rc.stains:
		for k in 8: rc.scrub(st.pos + Vector2(-10, 0), st.pos + Vector2(10, 0))
	check(rc._stains_left() == 0, "уборка: всё оттёрто")
	for i in 30:
		if got_c[0] != null: break
		await wait(0.1)
	check(got_c[0] != null and got_c[0].stains == 0, "уборка: результат без пятен")
	rc.queue_free()
	# --- плёнка
	var got_w := [null]
	var wr = load("res://scripts/mg_wrap.gd").new()
	main.overlay.add_child(wr); await wait(0.05)
	wr.done.connect(func(r): got_w[0] = r, CONNECT_ONE_SHOT)
	wr.place(wr.target.grow(4).intersection(wr.WALL))
	check(wr.coverage > 0.99, "плёнка: контур закрыт")
	for i in 4: wr.tape(i)
	for i in 30:
		if got_w[0] != null: break
		await wait(0.1)
	check(got_w[0] != null and got_w[0].q > 0.95, "плёнка: идеально")
	wr.queue_free()
	got_w[0] = null
	var wr2 = load("res://scripts/mg_wrap.gd").new()
	main.overlay.add_child(wr2); await wait(0.05)
	wr2.done.connect(func(r): got_w[0] = r, CONNECT_ONE_SHOT)
	wr2.place(Rect2(wr2.target.position, wr2.target.size * 0.5))
	for i in 60:
		if got_w[0] != null: break
		await wait(0.1)
	check(got_w[0] != null and got_w[0].q < 0.3, "плёнка: криво и без скотча — плохо")
	wr2.queue_free()
	Game.wraps = {"wrap1": true, "wrap2": 0.5}
	check(absf(Game.wrap_quality() - 0.75) < 0.01, "плёнка: среднее качество")
	# --- вечер с Деб
	var got_d := [null]
	var dbn = load("res://scripts/mg_debnight.gd").new()
	dbn.params = {"ray": true}
	main.overlay.add_child(dbn); await wait(0.05)
	dbn.done.connect(func(r): got_d[0] = r, CONNECT_ONE_SHOT)
	dbn.listen()
	dbn._show()
	dbn.answer(1.0, "intel")
	dbn._show()
	dbn.listen()
	dbn._show()
	dbn._emit()
	check(got_d[0] != null and got_d[0].listened == 2 and got_d[0].intel, "Деб: подслушал Рэя дважды и узнал про Доакса")
	dbn.queue_free()
	Game.new_game(1)
	Game.set_flag("doakes_intel"); Game.day = 5; Game.minute = 20 * 60
	check(not Game.doakes_active(), "Деб: в пятницу Доакс не следит")
	Game.day = 4
	check(Game.doakes_active(), "Деб: в четверг следит")
	# --- расчленение: инструменты
	var rk = load("res://scripts/mg_ritual.gd").new()
	rk.params = {"ready": true, "photos": false}
	main.overlay.add_child(rk)
	await wait(0.1)
	rk._start_cut()
	check(rk.cuts[0].tool == "saw", "расчленение: шея — пила")
	var cx: float = rk.cuts[0].a.x
	rk.saw_last = Vector2(cx, 20); rk.saw_dir = 0
	for k in 10:
		rk.saw_stroke(Vector2(cx, 40 if k % 2 == 0 else 20))
	check(rk.cut_i == 1, "расчленение: пила — 8 ходов")
	rk.finish_cut(1.0); rk.finish_cut(1.0); rk.finish_cut(1.0)
	check(rk.cuts[rk.cut_i].tool == "cleaver", "расчленение: ноги — тесак")
	rk.power = 0.3; rk.cleaver_hit()
	check(rk.cut_i == 4, "расчленение: слабый удар застрял")
	rk.power = 0.95; rk.cleaver_hit()
	check(rk.cut_i == 5, "расчленение: тесак на максимуме")
	rk.queue_free()
	# --- концовки: море вернуло, эпилог
	Game.new_game(1)
	Game.set_flag("bag_surfaced"); Game.set_flag("fisher_saw"); Game.set_flag("ray_broke"); Game.set_flag("rita_alibi")
	check(Game.final_ending() == "sea", "концовка: море вернуло")
	check(Game.epilogue().size() >= 4, "эпилог: строки по флагам")
	Game.new_game(1)
	check(Game.final_ending() == "clean", "концовка: чистая по умолчанию")
	# --- пассажир выбирает прохожего
	Game.new_game(1)
	await goto("city", "apt", 2, 13 * 60)
	var wp = main.world
	Game.urge = 85.0
	wp.tempt_cd = 0.0
	var anyciv := ""
	for k in wp.npcs:
		if k.begins_with("civ"): wp.npcs[k].position = wp.player.position + Vector2(60, 0); anyciv = k; break
	wp._passenger_tick(0.1)
	check(wp.tempt_key != "", "пассажир: выбрал жертву")
	if wp.tempt_key != "":
		var vic = wp.npcs[wp.tempt_key]
		var u0: float = Game.urge
		for i in 20:
			vic.position = wp.player.position + Vector2(10, 0)
			wp._passenger_tick(0.1)
		check(Game.urge < u0 and wp.tempt_key == "", "пассажир: подошёл — урж ниже, маска хуже")
	Game.urge = 50.0
	await goto("apt", "bed", 2, 20 * 60)
	main.world._interact("slides")
	check(Game.urge <= 40.5 and Game.has("slides_d2"), "стёкла успокаивают пассажира")
	# --- мойка: прощупать Рэя
	var got_p := [null]
	var pr = load("res://scripts/mg_probe.gd").new()
	main.overlay.add_child(pr); await wait(0.05)
	pr.done.connect(func(r): got_p[0] = r, CONNECT_ONE_SHOT)
	pr.ask("dolphins"); pr.ask("boat"); pr.ask("bar"); pr.ask("hours")
	check(pr.nerves < 50 and pr.learned.size() == 3, "мойка: аккуратно — 3 расписания")
	pr._end(); pr._emit()
	check(got_p[0] != null and not got_p[0].spooked and got_p[0].clues.has("carwash_talk"), "мойка: не спугнул")
	pr.queue_free()
	got_p[0] = null
	var pr2 = load("res://scripts/mg_probe.gd").new()
	main.overlay.add_child(pr2); await wait(0.05)
	pr2.done.connect(func(r): got_p[0] = r, CONNECT_ONE_SHOT)
	pr2.ask("wife"); pr2.ask("court")
	check(pr2.finished and pr2.nerves >= 78, "мойка: жена+суд — спугнул")
	pr2._emit()
	check(got_p[0] != null and got_p[0].spooked and got_p[0].hint, "мойка: спугнул, но узнал про страховку")
	pr2.queue_free()
	# --- ночной патруль
	var got_s2 := [null]
	var ps = load("res://scripts/mg_stop.gd").new(); ps.params = {"near": "bar", "kit": true}
	main.overlay.add_child(ps); await wait(0.05)
	ps.done.connect(func(r): got_s2[0] = r, CONNECT_ONE_SHOT)
	ps.excuse(["bar", "bar_back"]); ps._emit()
	check(got_s2[0] != null and got_s2[0].susp == 0.0, "патруль: у «Тики» — «из бара» прокатило")
	ps.queue_free(); got_s2[0] = null
	var ps2 = load("res://scripts/mg_stop.gd").new(); ps2.params = {"near": "rayhouse", "kit": true}
	main.overlay.add_child(ps2); await wait(0.05)
	ps2.done.connect(func(r): got_s2[0] = r, CONNECT_ONE_SHOT)
	ps2.excuse(["apt"]); ps2._emit()
	check(got_s2[0] != null and got_s2[0].searched and got_s2[0].susp >= 10, "патруль: у дома Рэя с набором — обыск")
	ps2.queue_free()
	Game.new_game(1)
	await goto("city", "apt", 2, 23 * 60)
	var wpt = main.world
	check(wpt.patrol != null, "патруль ночью выехал")
	if wpt.patrol:
		wpt.patrol.position = wpt.player.position + Vector2(-30, 0); wpt.patrol.heading = Vector2.RIGHT
		wpt._patrol_stop_check()
		await wait(0.2)
		var st2 = top()
		check(st2 != null and st2.get("near") != null, "патруль: остановил (%s)" % (st2.near if st2 and st2.get("near") != null else "-"))
		if st2 and st2.get("near") != null: st2.badge(); st2._emit()
		await wait(0.2)
	# --- подсыпать в «Тики»
	var got_g := [null]
	var dg = load("res://scripts/mg_drug.gd").new()
	main.overlay.add_child(dg); await wait(0.05)
	dg.set_process(false)
	dg.done.connect(func(r): got_g[0] = r, CONNECT_ONE_SHOT)
	for wa in dg.watchers: wa.look = false; wa.warn = 0.0; wa.t = 99.0
	for i in 20: dg.step(0.1, true)
	for i in 30:
		if got_g[0] != null: break
		await wait(0.1)
	check(got_g[0] != null and got_g[0].ok, "подсыпать: все отвернулись — получилось")
	dg.queue_free(); got_g[0] = null
	var dg2 = load("res://scripts/mg_drug.gd").new()
	main.overlay.add_child(dg2); await wait(0.05)
	dg2.set_process(false)
	dg2.done.connect(func(r): got_g[0] = r, CONNECT_ONE_SHOT)
	for wa in dg2.watchers: wa.look = false; wa.warn = 0.0; wa.t = 99.0
	dg2.watchers[0].look = true
	dg2.step(0.1, true)
	for i in 30:
		if got_g[0] != null: break
		await wait(0.1)
	check(got_g[0] != null and not got_g[0].ok and got_g[0].seen_by == "Бармен", "подсыпать: бармен заметил")
	dg2.queue_free()
	Game.new_game(1)
	Game.set_flag("ray_drugged_d2"); Game.day = 2; Game.minute = 22 * 60 + 40
	check(Game.ray_state().path == "ray_bar_home" and Game.ray_drugged(), "подсыпать: Рэй уходит раньше, одурманен")
	Game.minute = 23 * 60
	check(Game.ray_state().mode == "sleep", "подсыпать: дома спит")
	# --- приманка-звонок
	Game.new_game(1)
	await goto("city", "apt", 3, 21 * 60)
	check(Game.ray_state().mode == "sofa", "звонок: Рэй дома на диване")
	main.world._interact("payphone")
	await wait(0.2)
	var dl = top()
	if dl and dl.get("nodes") != null:
		var lure_ch = null
		for ch in dl.nodes[dl.idx].choices:
			if ch.get("next", "") == "lure": lure_ch = ch
		check(lure_ch != null, "звонок: можно позвонить Рэю")
		if lure_ch:
			dl._pick(lure_ch)
			for step_ in ["lu_a", "lu_b", "lu_ok"]:
				for k in 10:
					if dl.waiting_choice: break
					if dl.typing: dl.chars = 9999; dl._process(0.0)
					else: dl._advance()
					await wait(0.02)
				for ch in dl.nodes[dl.idx].choices:
					if ch.get("next", "") == step_: dl._pick(ch); break
				await wait(0.05)
		await finish_dialogs()
	check(Game.has("ray_lured"), "звонок: Рэй поверил")
	Game.minute += 25
	check(Game.ray_state().mode == "boat", "звонок: Рэй в марине")
	# --- звуки поверхностей
	for snd in ["step_wood", "step_grass", "step_plastic", "step_metal", "saw", "chop", "scrub", "pour", "dial", "paper"]:
		if not ResourceLoader.exists("res://assets/audio/sfx_%s.wav" % snd): check(false, "звук есть: " + snd)
	Game.new_game(1)
	await goto("apt", "bed", 1, 8 * 60)
	check(main.world.step_sound() == "step_wood", "шаги: квартира — дерево")
	await goto("city", "apt", 1, 9 * 60)
	check(main.world.step_sound() == "step", "шаги: улица — асфальт")
	# --- настройки звука
	var v0: float = AudioMan.vols.Music
	AudioMan.set_vol("Music", 0.3)
	check(absf(AudioMan.vols.Music - 0.3) < 0.01 and AudioServer.get_bus_index("Music") >= 0, "настройки: громкость музыки")
	AudioMan.load_settings()
	check(absf(AudioMan.vols.Music - 0.3) < 0.01, "настройки: сохраняются")
	AudioMan.set_vol("Music", v0)
	# --- ночные встречи
	Game.new_game(1)
	await goto("city", "apt", 2, 23 * 60)
	for kd in ["mugger", "tourist", "masuka", "jorge", "dog"]:
		main.world.start_encounter(kd)
		await wait(0.1)
		var en = top()
		check(en != null and en.get("kind") == kd, "встреча: " + kd)
		if en and en.get("kind") == kd:
			en.pick(0); en._emit()
		await wait(0.1)
	check(Game.schedule_known.has("boat"), "встреча: Хорхе выдал про лодку")
	# --- ночная темнота в помещениях
	await goto("rayhouse", "garage", 2, 60)
	var cm: Color = main.world.cmod.color
	check(cm.r < 0.3, "темнота: дом Рэя ночью тёмный (%.2f)" % cm.r)
	# --- Доакс прижимает в лабе
	var got_k := [null]
	var dk2 = load("res://scripts/mg_doakes.gd").new()
	dk2.params = {"mask": 80.0, "traces": ["В журнале патруля: Морган, криминалист, ночью у дома Кастильо", "Масука видел Декстера ночью"]}
	main.overlay.add_child(dk2); await wait(0.05)
	dk2.done.connect(func(r): got_k[0] = r, CONNECT_ONE_SHOT)
	check(dk2.questions[0].get("key", "") == "патрул" and dk2.questions[1].get("key", "") == "масук", "Доакс: вопросы по твоим следам %s" % str(dk2.questions.map(func(qq): return qq.get("key", "-"))))
	dk2.answer("calm"); dk2._show(); dk2.answer("calm"); dk2._show(); dk2.answer("counter"); dk2._show()
	dk2._emit()
	check(got_k[0] != null and got_k[0].score >= 1.5, "Доакс: спокойная маска + ответный удар — выиграл")
	dk2.queue_free()
	Game.new_game(1)
	Game.suspicion = 40.0
	await goto("lab", "door", 3, 10 * 60)
	await finish_dialogs()
	if main.world.npcs.has("doakes"):
		main.world.player.position = main.world.npcs.doakes.position + Vector2(10, 0)
		main.world._doakes_confront_check()
		await wait(0.2)
		var tc = top()
		check(tc != null and tc.get("questions") != null, "Доакс: подошёл в лабе при подозрении 40")
		if tc and tc.get("questions") != null: tc._emit()
	# --- драка: логика
	var f = load("res://scripts/mg_struggle.gd").new()
	main.overlay.add_child(f)
	await wait(0.1)
	var got := [null]
	f.done.connect(func(r): got[0] = r, CONNECT_ONE_SHOT)
	f._hurt_ray(150.0, "")
	check(f.phase == "syringe", "драка: выдохся → шприц")
	f.aim = PI / 2.0; f._try_inject()
	check(f.shots == 2 and f.phase == "syringe", "драка: промах шприцем")
	f.aim = 0.0; f._try_inject()
	await wait(0.8)
	check(got[0] != null and got[0].ok, "драка: укол в шею")
	f.queue_free()
	# --- ветка: Рэй замечает в доме и вырывается
	Game.new_game(2)
	Game.set_flag("has_kit")
	await goto("rayhouse", "door", 1, 22 * 60)
	check(main.world.ray != null, "Рэй дома на диване")
	main.ray_alarm()
	await wait(0.2)
	await finish_dialogs()
	await wait(0.3)
	var st = top()
	check(st != null and st.get("dex_hp") != null, "драка")
	if st:
		st._hit_dex("a"); st._hit_dex("b"); st._hit_dex("c")
		check(st.phase == "end", "драка: 3 удара — проигрыш")
	await wait(1.2)
	await wait(1.2)
	check(Game.has("ray_alert") and Game.current_map == "city", "Рэй вырвался, ты на улице")
	check(Game.ray_state().mode in ["sofa", "sleep"], "Рэй насторожен, сидит дома")
	# --- пассажир: срыв
	Game.new_game(1)
	Game.urge = 99.0
	Game.day = 4; Game.minute = 1439
	Game.ending_fired = false
	Game.advance(2)
	await wait(1.5)
	check(Game.ending_fired, "срыв при 100 пассажира")
	# --- суббота: улетел
	Game.new_game(1)
	await goto("apt", "bed", 6, 9 * 60 + 25)
	Game.advance(6)
	await wait(1.5)
	check(Game.ending_fired, "Рэй улетел в субботу")
	# --- сон через дни
	Game.new_game(1)
	Game.ending_fired = false
	await goto("apt", "bed", 1, 23 * 60)
	main.do_sleep()
	await wait(3.5)
	check(Game.day == 2 and Game.minute == 450, "сон: вт 07:30 (сейчас %d %s)" % [Game.day, Game.time_str()])
	check(Game.mask < 60, "прогул пн снизил маску")
	check(Game.has_save(), "автосейв")
	Game.load_game()
	check(Game.day == 2, "загрузка")
	# --- Рита
	await goto("city", "rita", 3, 19 * 60 + 40)
	Game.set_flag("rita_invited")
	main.world._door(door("rita"))
	await wait(0.2)
	var dn = top()
	check(dn != null and dn.get("order") != null, "ужин: открылся")
	if dn and dn.get("order") != null:
		for k in 5:
			var bb: Dictionary = dn.BEATS[dn.order[k]]
			dn.pick(float(bb.opts[0][1]))
		await wait(0.1)
		dn._emit()
	await wait(0.3)
	check(Game.has("rita_done") and Game.has("rita_alibi"), "ужин у Риты: идеальный вечер → алиби")
	# --- бездомный
	await goto("abandoned", "door", 3, 23 * 60)
	Game.set_flag("has_kit")
	check(main.world.npcs.has("squatter"), "бездомный в заброшке")
	main.world._interact("wrap1")
	await wait(0.2)
	await finish_dialogs()
	check(Game.has("squatter_gone"), "бездомный ушёл")
	check(Game.has_clue("canal_witness"), "бездомный: рассказал про канал")
	# --- звук v1.41 + горячие клавиши выборов
	for sn in ["ui_move", "ui_open", "ui_close", "danger", "radio", "siren"]:
		check(ResourceLoader.exists("res://assets/audio/sfx_%s.wav" % sn), "звук %s" % sn)
	Game.set_flag("squatter_asked"); Game.clear_flag("has_kit")
	var dq = load("res://scripts/dialogue.gd").new()
	dq.setup("squatter")
	main.overlay.add_child(dq)
	await wait(0.1)
	dq.idx = dq._find("menu")
	dq._show_choices()
	check(dq.shown.size() == 4 and str(dq.shown[0].next) == "pay", "клавиша 1 = первый ПОКАЗАННЫЙ вариант (скрытые не считаются)")
	dq.queue_free()
	await wait(0.1)
	var s_before := Game.suspicion
	Game.suspicion = 28.0
	Game.add_suspicion(3)
	check(Game.suspicion >= 30.0, "порог подозрения 30 пересечён (стинг)")
	Game.suspicion = s_before
	# --- обучение первых дней
	var hd = main.hud
	var saved_flags: Dictionary = Game.flags.duplicate()
	var saved_day := Game.day
	Game.day = 1
	for fl in ["tut_done", "tut_move", "tut_board", "tut_wait", "tut_sneak"]: Game.clear_flag(fl)
	check(hd.tutorial_tip().begins_with("WASD"), "обучение: сначала ходьба")
	Game.set_flag("tut_move"); Game.set_flag("brief_d1")
	main.open_board()
	await wait(0.2)
	check(Game.has("tut_board"), "обучение: доска отмечена")
	main.pop_overlay(top())
	await wait(0.1)
	Game.flags = saved_flags; Game.day = saved_day
	# --- утренние звонки v1.45
	var fl_save: Dictionary = Game.flags.duplicate()
	var d_save := Game.day
	var m_save := Game.minute
	var s_save := Game.suspicion
	Game.day = 4; Game.minute = 7 * 60 + 31
	Game.clear_flag("call_d4"); Game.clear_flag("ray_dead")
	main.morning_call()
	await wait(2.8)
	var cd = top()
	check(cd != null and cd.get("nodes") != null, "звонок Лагуэрты в четверг")
	if cd and cd.get("nodes") != null:
		cd._advance()
		await wait(0.1)
		cd.chars = 9999
		await wait(0.1)
		cd._pick(cd.shown[1])
		await wait(0.1)
		if is_instance_valid(cd) and cd.get("nodes") != null: cd._end()
	await wait(0.2)
	Game.minute = 19 * 60
	check(Game.has("doakes_busy_d4") and not Game.doakes_active(), "Доакс занят выездом — хвоста вечером нет")
	Game.flags = fl_save; Game.day = d_save; Game.minute = m_save; Game.suspicion = s_save
	Game.traces = Game.traces.filter(func(t): return not str(t.text).begins_with("Декстер сплавил"))
	# --- последствия звонков v1.50
	var fl2: Dictionary = Game.flags.duplicate()
	var d2 := Game.day
	var mk2 := Game.mask
	Game.day = 4; Game.set_flag("rita_school"); Game.clear_flag("astor_drawing")
	main.morning_call()
	await wait(0.2)
	check(Game.has("astor_drawing") and Game.mask > mk2, "рисунок Астор в четверг (маска выросла)")
	main.pop_overlay(top())
	await wait(0.1)
	var mgd = load("res://scripts/mg_doakes.gd").new()
	mgd.params = {"mask": 40.0, "traces": [], "laguerta": true}
	main.overlay.add_child(mgd)
	await wait(0.1)
	var has_lag := false
	for b in mgd.box.get_children():
		if b is Button and str(b.text).find("Лагуэрту") >= 0: has_lag = true
	check(has_lag, "допрос Доакса: можно сослаться на Лагуэрту после выезда")
	mgd.answer("laguerta")
	check(mgd.score >= 1.0 and mgd.lag_used, "ссылка на Лагуэрту засчитана")
	mgd.queue_free()
	Game.flags = fl2; Game.day = d2; Game.mask = mk2
	# --- Деб в марине v1.55
	var fl3: Dictionary = Game.flags.duplicate()
	var d3 := Game.day
	await goto("city", "boat", 5, 21 * 60)
	Game.set_flag("deb_helped"); Game.clear_flag("deb_marina"); Game.clear_flag("ray_dead")
	main.world.player.position = Vector2(1303, 860)
	await wait(0.4)
	var dm = top()
	check(Game.has("deb_marina") and dm != null and dm.get("nodes") != null, "пятница: Деб пришла в марину")
	if dm and dm.get("nodes") != null:
		dm._advance(); await wait(0.1); dm.chars = 9999; await wait(0.15)
		dm._pick(dm.shown[2]); await wait(0.1)
		if is_instance_valid(dm): dm._end()
	await wait(0.3)
	check(Game.has("deb_accomplice") and main.world.npcs.has("deb_marina"), "Деб осталась у ворот марины")
	Game.flags = fl3; Game.day = d3
	print("FLOWTEST DONE fails=", fails)
	get_tree().quit()

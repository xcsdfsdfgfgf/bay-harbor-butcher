extends Node
## Автопрогон для разработки: запускается с аргументом -- --autotest. Делает скриншоты всех экранов.

var main: Node
var n := 0
var dir := "/tmp/shots"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	run.call_deferred()

func shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%02d_%s.png" % [dir, n, name])
	print("SHOT ", n, " ", name)
	n += 1

func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout

func press(action: String, hold := 0.05) -> void:
	var e := InputEventAction.new(); e.action = action; e.pressed = true
	Input.parse_input_event(e)
	await wait(hold)
	var r := InputEventAction.new(); r.action = action; r.pressed = false
	Input.parse_input_event(r)
	await wait(0.05)

func click(p: Vector2) -> void:
	var vp := get_viewport()
	var scale := Vector2(vp.get_visible_rect().size) / Vector2(480, 270)
	var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = true; e.position = p * scale
	Input.parse_input_event(e)
	await wait(0.05)
	var r := InputEventMouseButton.new(); r.button_index = MOUSE_BUTTON_LEFT; r.pressed = false; r.position = p * scale
	Input.parse_input_event(r)
	await wait(0.05)

func finish_dialog() -> void:
	for i in 40:
		var d = _find_dialog()
		if d == null: return
		if d.waiting_choice:
			await press("c1")
		else:
			await press("interact")
		await wait(0.12)

func _find_dialog():
	for c in main.overlay.get_children():
		if c.has_method("setup") and c.get("nodes") != null: return c
	return null

func top_overlay():
	var ch: Array = main.overlay.get_children()
	return ch[-1] if ch.size() > 0 else null

var iris_shot := false

func goto(map: String, spawn: String, minute: int, day := -1) -> void:
	if day > 0: Game.day = day
	Game.minute = minute
	main.change_map(map, spawn)
	if not iris_shot and main.world:
		iris_shot = true
		await wait(0.16)
		await shot("iris_transition")
	await wait(1.0)

func run() -> void:
	await wait(1.5)
	await shot("title")
	for c in main.overlay.get_children(): c.queue_free()
	Game.new_game(1)
	main._start_world("apt", "bed")
	await wait(1.5)
	await shot("apt_morning")
	# взять набор
	main.world.player.position = Vector2(262, 210)
	await wait(0.3)
	await shot("apt_kit_prompt")
	await press("interact")
	await wait(0.5)
	# город днём
	await goto("city", "apt", 8 * 60 + 40, 1)
	await shot("city_day")
	main.world.player.position = Vector2(1250, 330)
	await wait(1.0)
	await shot("city_ray_walk")
	# лаборатория
	await goto("lab", "door", 9 * 60 + 5, 1)
	await wait(0.6)
	await shot("lab_dialog")
	await finish_dialog()
	await wait(0.5)
	await shot("lab_after_brief")
	# брызги
	main.world.player.position = Vector2(186, 92)
	await wait(0.3)
	main.lab_task("spatter")
	await wait(0.5)
	await shot("mg_spatter")
	var sp = top_overlay()
	for d in sp.drops:
		await click(d.pos + (sp.origin - d.pos).normalized() * 40 + Vector2(randf_range(-4, 4), 0))
	await shot("mg_spatter_strings")
	for o in sp.origins:
		await click(o + Vector2(5, 3))
	await shot("mg_spatter_posture")
	sp._posture(sp.posture)
	await wait(0.2)
	await shot("mg_spatter_result")
	await click(Vector2(240, 130))
	await wait(3.0)
	await shot("after_work")
	# архив
	main.open_archive()
	await wait(0.5)
	var ar = top_overlay()
	ar.query("кастильо")
	ar.open_record("06-1147")
	await wait(0.3)
	await shot("archive")
	ar._close()
	await wait(0.5)
	# анализ крови
	Game.set_flag("has_sample")
	main.lab_task("typing")
	await wait(0.4)
	var bt = top_overlay()
	bt.run = 0.65
	await wait(0.2)
	await shot("mg_bloodtype_run")
	bt._stop()
	await wait(0.2)
	await shot("mg_bloodtype_compare")
	bt._pick(1)
	await wait(0.2)
	bt.done.emit({"ok": true})
	await wait(0.5)
	# мойка
	await goto("carwash", "door", 11 * 60, 1)
	await shot("carwash_day")
	main.world.player.position = Vector2(336, 128)
	await wait(0.4)
	await shot("carwash_ray_prompt")
	# город ночью + доакс
	await goto("city", "bar", 22 * 60, 3)
	await wait(1.2)
	await finish_dialog()
	await shot("city_night_doakes")
	# замок
	main.open_lockpick(1, func(ok, loud): pass)
	await wait(0.3)
	await shot("mg_lockpick")
	var lp = top_overlay()
	lp.done.emit({"ok": true, "loud": 0.1})
	await wait(0.3)
	# бар (вт, Рэй в кабинке)
	await goto("bar", "door", 21 * 60 + 40, 2)
	await shot("bar_ray")
	main.world.player.position = Vector2(368, 186)
	await wait(2.5)
	var ev = top_overlay()
	if ev and ev.get("feed") != null:
		ev._push("Канал всё спрячет.", true, true, false)
		ev._push("Это моя песня!", false, false, false)
		ev.warn = 0.3
		await wait(0.1)
	await shot("bar_eavesdrop")
	if ev and ev.get("feed") != null: ev.done.emit({"ok": true})
	await wait(1.0)
	await finish_dialog()
	# дом Рэя ночью
	await goto("rayhouse", "garage", 1 * 60, 2)
	await shot("rayhouse_night")
	main.world.player.position = Vector2(312, 104)
	Input.action_press("sneak")
	await wait(0.6)
	await shot("rayhouse_bed_prompt")
	Input.action_release("sneak")
	# заброшка + плёнка
	await goto("abandoned", "door", 22 * 60 + 30, 2)
	main.open_mg("wrap", {}, func(res): pass)
	await wait(0.3)
	var wm = top_overlay()
	wm.place(Rect2(wm.target.position + Vector2(10, 6), wm.target.size))
	wm.tape(0); wm.tape(1)
	await wait(0.2)
	await shot("wrap_tape")
	wm.done.emit({"ok": true, "q": 0.8})
	await wait(0.2)
	for k in ["wrap1", "wrap2", "wrap3", "wrap4", "wrap5", "wrap6"]: Game.wraps[k] = true
	Game.add_clue("photo_elena"); Game.set_flag("photos_up")
	main.world._draw_room_state()
	main.world._update_light()
	await wait(0.3)
	await shot("abandoned_ready")
	# драка
	main.open_struggle(func(ok): pass)
	await wait(0.4)
	await shot("mg_struggle")
	top_overlay().done.emit({"ok": true})
	await wait(0.3)
	# ритуал
	for md in ["trunk", "closet", "ledger"]:
		main.open_mg("search", {"mode": md}, func(res): pass)
		await wait(0.3)
		var so = top_overlay()
		if md == "trunk": so.warp_mouse(so.spots[0].pos)
		await wait(0.2)
		await shot("search_" + md)
		so.done.emit({"ok": true})
		await wait(0.2)
	Game.add_clue("ring"); Game.add_clue("trunk_blood"); Game.add_clue("insurance")
	main.open_mg("ritual", {"ready": true, "photos": true}, func(res): print("RITUAL ", res))
	await wait(0.8)
	await shot("ritual_talk")
	var r = top_overlay()
	for c in Game.clues: r._present(c)
	await wait(0.3)
	await shot("ritual_evidence")
	r._enough()
	await wait(0.3)
	r._start_slide()
	await wait(0.5)
	await shot("ritual_slide")
	r._start_kill()
	r.strap_plan = [0.1]
	await wait(0.6)
	await shot("ritual_kill")
	r._stab()
	await wait(0.5)
	await shot("ritual_stab")
	await wait(2.6)
	r.done_cuts.append({"cut": r.cuts[0], "dev": 2.0}); r.done_cuts.append({"cut": r.cuts[3], "dev": 5.0}); r.cut_i = 2
	await wait(0.3)
	await shot("ritual_cut")
	r._start_clean()
	r.wrap_up(); r.clean_t = 99.0
	await wait(0.3)
	await shot("ritual_clean")
	r.stage = "wait"
	r.done.emit({"released": false, "proved": true, "mess": 0.2, "bags": 4})
	await wait(0.5)
	# лодка
	main.open_mg("boat", {"bags": 4}, func(res): print("BOAT ", res))
	await wait(0.5)
	var bo = top_overlay()
	bo.pos = Vector2(950, 260)
	await wait(0.4)
	await shot("mg_boat")
	bo.done.emit({"dumped": true, "spotted": false, "minutes": 60})
	await wait(0.5)
	# доска и карта
	await goto("city", "boat", 3 * 60, 4)
	await shot("marina_night")
	main.open_board()
	await wait(0.3)
	await shot("board")
	await press("board")
	await wait(0.3)
	main.open_map()
	await wait(0.3)
	await shot("map")
	await press("map")
	# новые окна
	await goto("city", "metro", 12 * 60, 2)
	await wait(1.5)
	Game.urge = 85.0
	main.world.tempt_cd = 0.0
	await wait(1.2)
	await shot("passenger_tempt")
	Game.urge = 30.0
	await shot("city_traffic_day")
	await goto("city", "boat", 12 * 60)
	main.world.player.position = Vector2(1180, 770)
	await wait(1.2)
	await shot("beach_day_water")
	Game.add_trace("Патруль ночью нашёл у Декстера плёнку, стяжки и шприцы (у дома Кастильо)", 2)
	Game.set_flag("lost_doakes")
	main.show_note(Data.NEWS[2], "newspaper")
	await wait(0.4)
	await shot("newspaper")
	await press("interact")
	main.open_travel(false)
	await wait(0.3)
	await shot("travel_car")
	await press("pause")
	main.open_travel(true)
	await wait(0.3)
	await shot("travel_bus")
	await press("pause")
	main.open_pause()
	await wait(0.3)
	await shot("pause_notebook")
	await press("pause")
	var drw := Screens.drawing()
	main.push_overlay(drw)
	await wait(0.3)
	await shot("astor_drawing")
	main.pop_overlay(drw)
	await wait(0.2)
	main.open_mg("encounter", {"kind": "mugger"}, func(res): pass)
	await wait(0.3)
	await shot("night_encounter")
	top_overlay().pick(1); top_overlay()._emit()
	await wait(0.3)
	main.open_mg("drug", {}, func(res): pass)
	await wait(0.6)
	await shot("bar_drug")
	top_overlay()._end(true, "")
	await wait(1.9)
	main.open_mg("stop", {"near": "rayhouse", "kit": true}, func(res): pass)
	await wait(0.3)
	await shot("patrol_stop")
	top_overlay().badge(); top_overlay()._emit()
	await wait(0.3)
	main.open_mg("probe", {}, func(res): pass)
	await wait(0.3)
	top_overlay().ask("boat")
	await wait(0.2)
	await shot("carwash_probe")
	top_overlay()._end(); top_overlay()._emit()
	await wait(0.3)
	main.open_mg("debnight", {"ray": true}, func(res): pass)
	await wait(0.4)
	await shot("deb_night")
	top_overlay()._emit()
	await wait(0.3)
	main.open_mg("dinner", {}, func(res): pass)
	await wait(0.4)
	await shot("dinner")
	top_overlay()._emit()
	await wait(0.3)
	main.open_archive()
	await wait(0.5)
	top_overlay().query("тики")
	top_overlay().open_record("06-1203")
	await wait(0.3)
	await shot("archive_crt")
	top_overlay()._close()
	await wait(0.3)
	var cal := Screens.calendar(3, "Сегодня ужин у Риты, 19:30.")
	main.overlay.add_child(cal)
	await wait(0.2)
	await shot("calendar")
	cal.queue_free()
	await goto("city", "bar", 22 * 60 + 30, 3)
	await wait(2.0)
	await finish_dialog()
	Game.mono("hotdog_test_line", true)
	main.world.player.position = Vector2(630, 650)
	await wait(1.0)
	await shot("city_night_traffic_mono")
	for cid in ["threat", "canal_witness", "carwash_talk", "case_file", "photo_elena", "insurance", "trunk_blood", "ring", "confession"]: Game.add_clue(cid)
	main.open_board()
	await wait(0.3)
	await shot("board2")
	await press("board")
	main.open_map()
	await wait(0.3)
	await shot("map2")
	await press("map")
	# концовка
	Game.set_flag("ray_broke"); Game.set_flag("rita_alibi"); Game.set_flag("lost_doakes")
	Game.request_ending("clean")
	await wait(2.0)
	await shot("ending")
	print("AUTOTEST DONE")
	get_tree().quit()

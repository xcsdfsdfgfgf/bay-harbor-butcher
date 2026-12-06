extends Node
var main: Node
func wait(t): await get_tree().create_timer(t).timeout
func shot(n):
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/menu_%s.png" % n); print("SHOT ", n)
func click_btn(text: String) -> bool:
	for b in main.overlay.find_children("*", "Button", true, false):
		if b.text.begins_with(text) and b.is_visible_in_tree():
			var r: Rect2 = b.get_global_rect()
			var ws := Vector2(DisplayServer.window_get_size())
			var p := r.get_center() * (ws / Vector2(480, 270))
			print("click ", text, " at ", p)
			for pressed in [true, false]:
				var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = pressed; e.position = p; e.global_position = p
				Input.parse_input_event(e)
				await wait(0.05)
			return true
	print("NO BUTTON ", text); return false
func _ready(): run.call_deferred()
func run():
	await wait(1.0)
	await shot("1_title")
	await click_btn("Новая игра")
	await wait(0.5); await shot("2_diff")
	await click_btn("Нормальная")
	await wait(1.0); await shot("3_intro")
	await wait(9.0); await shot("4_intro2")
	for i in 6:
		var e := InputEventAction.new(); e.action = "interact"; e.pressed = true; Input.parse_input_event(e)
		await wait(0.1)
		var r := InputEventAction.new(); r.action = "interact"; r.pressed = false; Input.parse_input_event(r)
		await wait(0.8)
	await wait(2.0); await shot("5_game")
	print("MENUTEST DONE map=", Game.current_map)
	get_tree().quit()

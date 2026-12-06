extends Control
## Лодка: выйди к Гольфстриму, утопи мешки (E), не попадись в прожектор береговой охраны, вернись к марине.

signal done(res: Dictionary)
var params := {}
var ocean: Texture2D
var boat_tex: Texture2D
var cg_tex: Texture2D
var bag_tex: Texture2D
var pos := Vector2(190, 260)
var heading := 0.0
var spd := 0.0
var bags := 4
var dropped := 0
var cg_pos := Vector2(700, 120)
var cg_pts := [Vector2(700, 100), Vector2(760, 440), Vector2(560, 300)]
var cg_i := 0
var cg_ang := 0.0
var spot_meter := 0.0
var spotted := false
var minutes := 0.0
var cam := Vector2.ZERO
var info: Label
var sinking: Array = []
var trail: Array = []
var finished := false

func _ready() -> void:
	UI.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	ocean = load("res://assets/ui/ocean.png")
	boat_tex = load("res://assets/sprites/boat_dexter.png")
	cg_tex = load("res://assets/sprites/boat_coast.png")
	bag_tex = load("res://assets/sprites/bag.png")
	bags = int(params.get("bags", 4))
	heading = 0.0
	var p := UI.panel(Color(UI.INK, 0.85)); p.position = Vector2(6, 6); add_child(p)
	info = UI.label("", 8); p.add_child(info)
	AudioMan.play_music("tension")
	AudioMan.sfx("engine", -4)

func _process(delta: float) -> void:
	if finished: return
	minutes += delta * 1.5
	var turn := Input.get_axis("left", "right")
	var thr := Input.get_axis("down", "up")
	heading += turn * delta * 1.9 * (0.4 + clampf(abs(spd) / 60.0, 0, 1))
	spd = move_toward(spd, thr * 70.0, delta * 50.0)
	var fwd := Vector2(cos(heading), sin(heading))
	pos += fwd * spd * delta
	if pos.x > 900: pos.y += 14 * delta * -1.0  # течение на север
	pos.x = clampf(pos.x, 180, 1190); pos.y = clampf(pos.y, 10, 530)
	if Engine.get_process_frames() % 4 == 0 and abs(spd) > 5:
		trail.append([pos - fwd * 10, 1.0])
	for t in trail: t[1] -= delta * 0.6
	trail = trail.filter(func(t): return t[1] > 0)
	# береговая охрана
	var tgt: Vector2 = cg_pts[cg_i]
	if cg_pos.distance_to(tgt) < 6: cg_i = (cg_i + 1) % cg_pts.size()
	cg_pos += (tgt - cg_pos).normalized() * 34 * delta
	cg_ang += delta * 0.9
	var v := pos - cg_pos
	var in_beam: bool = v.length() < 150 * Game.diff_mult("vision") and abs(angle_difference(cg_ang, v.angle())) < 0.28
	if in_beam:
		spot_meter += delta * 1.4
		if spot_meter >= 1.0 and not spotted:
			spotted = true; AudioMan.sfx("alert")
	else:
		spot_meter = max(0.0, spot_meter - delta * 0.5)
	# сброс мешков
	if Input.is_action_just_pressed("interact") and pos.x > 900 and dropped < bags:
		dropped += 1
		sinking.append([pos + Vector2(randf_range(-6, 6), randf_range(-6, 6)), 1.0])
		AudioMan.sfx("splash")
	for s in sinking: s[1] -= delta * 0.4
	# возвращение
	if dropped >= bags and pos.x < 230 and abs(spd) < 40:
		finished = true
		done.emit({"dumped": true, "spotted": spotted, "minutes": int(minutes) + 20})
		return
	if minutes > 200:
		finished = true
		done.emit({"dumped": dropped >= bags, "spotted": true, "minutes": int(minutes)})
		return
	var gs := "Гольфстрим: E — сбросить мешок" if pos.x > 900 and dropped < bags else ("Мешки утоплены. Возвращайся к марине (слева)." if dropped >= bags else "Плыви на восток, к Гольфстриму (тёмная вода справа).")
	info.text = "W/S — газ · A/D — руль · Мешков: %d/%d\n%s%s" % [dropped, bags, gs, "\nПРОЖЕКТОР! Уходи из луча!" if in_beam else ""]
	cam = (pos - Vector2(240, 135)).clamp(Vector2.ZERO, Vector2(1200 - 480, 540 - 270))
	queue_redraw()

func _draw() -> void:
	draw_texture(ocean, -cam)
	# стрелки течения
	for y in range(20, 540, 60):
		for x in range(930, 1190, 70):
			var p := Vector2(x, y + fmod(minutes * 6.0, 60.0)) - cam
			draw_line(p, p + Vector2(0, -8), Color(UI.TEAL, 0.5), 1.0)
			draw_line(p + Vector2(0, -8), p + Vector2(-3, -5), Color(UI.TEAL, 0.5), 1.0)
			draw_line(p + Vector2(0, -8), p + Vector2(3, -5), Color(UI.TEAL, 0.5), 1.0)
	for t in trail:
		draw_circle(t[0] - cam, 2.0 * t[1] + 0.5, Color(0.94, 0.9, 0.8, t[1] * 0.5))
	for s in sinking:
		if s[1] > 0:
			draw_arc(s[0] - cam, 8 * (1.2 - s[1]), 0, TAU, 16, Color(1, 1, 1, s[1] * 0.7), 1.0)
			draw_texture(bag_tex, s[0] - cam - Vector2(5, 5), Color(1, 1, 1, s[1]))
	# прожектор
	var c := cg_pos - cam
	var a0 := cg_ang - 0.28; var a1 := cg_ang + 0.28
	var L := 150.0 * Game.diff_mult("vision")
	draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a0), sin(a0)) * L, c + Vector2(cos(a1), sin(a1)) * L]), Color(1, 0.97, 0.8, 0.18))
	draw_set_transform(c, cg_ang + PI / 2, Vector2.ONE)
	draw_texture(cg_tex, Vector2(-8, -20))
	draw_set_transform(pos - cam, heading + PI / 2, Vector2.ONE)
	draw_texture(boat_tex, Vector2(-8, -17))
	if dropped < bags:
		for i in bags - dropped:
			draw_texture(bag_tex, Vector2(-5 + (i % 2) * 5, 4 + (i / 2) * 5))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# метр обнаружения
	if spot_meter > 0:
		draw_rect(Rect2(380, 8, 90, 6), UI.DARK)
		draw_rect(Rect2(380, 8, 90 * clampf(spot_meter, 0, 1), 6), UI.YELLOW)
	# рассвет
	var dawn := clampf(minutes / 200.0, 0, 1)
	draw_rect(Rect2(0, 0, 480, 270), Color(0.05, 0.06, 0.15, 0.35 * (1.0 - dawn)))

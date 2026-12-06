extends Node2D
## Мир: карта, коллизии, свет, NPC по расписанию, свидетели, взаимодействия.

const ActorScript := preload("res://scripts/actor.gd")

var main: Node
var map_id := ""
var spawn_name := ""
var md := {}
var map_size := Vector2.ZERO
var actors: Node2D
var player
var cam: Camera2D
var cmod: CanvasModulate
var eye_glow: Sprite2D
var light_sprite: Sprite2D
var light_layer: CanvasLayer
var car_lights := {}      # Car -> Node2D (фары/стопы в световом слое)
var motes: CPUParticles2D
var deco: Node2D
var water_fx: Node2D
var npcs := {}
var ray = null
var patrol = null
var active := true
var hold_id := ""
var hold_t := 0.0
var hold_need := 1.0
var hold_label := ""
var sync_t := 0.0
var step_t := 0.0
var ray_wake_t := 0.0
var ray_wary_t := 0.0
var ray_awake_override := false
var eaves_t := 0.0
var cur_target := {}
var noise := 0.0
var doakes_pen_t := 0.0
var tempt_cd := 30.0          # пассажир: пауза до следующего «выбора жертвы»
var tempt_t := 0.0
var tempt_key := ""
var tempt_close := 0.0
var doakes_lose := 0.0       # 0..1 — насколько Доакс потерял тебя из виду
var doakes_said_lose := false

class Patrol extends Node2D:
	var pts: Array = []
	var i := 0
	var spd := 62.0
	var heading := Vector2.RIGHT
	var t := 0.0
	func _process(delta: float) -> void:
		t += delta
		if pts.is_empty(): return
		var tgt: Vector2 = pts[i]
		var v := tgt - position
		if v.length() < 3.0:
			i = (i + 1) % pts.size()
		else:
			heading = heading.lerp(v.normalized(), 0.2).normalized()
			position += v.normalized() * spd * delta
		queue_redraw()
	func _draw() -> void:
		var ang := heading.angle()
		draw_set_transform(Vector2.ZERO, ang, Vector2.ONE)
		var cone := PackedVector2Array([Vector2(8, -3), Vector2(90, -28), Vector2(90, 28), Vector2(8, 3)])
		draw_colored_polygon(cone, Color(1, 0.95, 0.75, 0.10))
		draw_rect(Rect2(-9, -5, 18, 10), Color("15172a"))
		draw_rect(Rect2(-3, -5, 7, 10), Color("f7f3e6"))
		draw_rect(Rect2(-6, -4, 3, 8), Color("21263f"))
		var on := int(t * 6) % 2 == 0
		draw_rect(Rect2(0, -4, 2, 3), Color("c0461f") if on else Color("4063b2"))
		draw_rect(Rect2(0, 1, 2, 3), Color("4063b2") if on else Color("c0461f"))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	func can_see(p: Vector2) -> bool:
		var v := p - position
		if v.length() > 95.0 * Game.diff_mult("vision"): return false
		return rad_to_deg(abs(heading.angle_to(v))) < 22.0

class WaterFx extends Node2D:
	## блики на воде, пена прибоя, чайки над пляжем днём (только город; рисует лишь то, что видно камерой)
	var glints: Array = []   # [pos, phase, speed, len]
	var gulls: Array = []    # [pos, vel, flap]
	var t := 0.0
	var cam: Camera2D
	func _ready() -> void:
		var r := RandomNumberGenerator.new(); r.seed = 151
		for i in 260:
			var p: Vector2
			if r.randf() < 0.7: p = Vector2(r.randf_range(0, 1600), r.randf_range(812, 1020))
			else: p = Vector2(r.randf_range(1252, 1598), r.randf_range(732, 1020))
			glints.append([p, r.randf() * TAU, r.randf_range(0.6, 1.6), r.randi_range(2, 5)])
		for i in 4:
			gulls.append([Vector2(r.randf_range(0, 1600), r.randf_range(720, 800)), Vector2(r.randf_range(14, 26) * (1 if r.randf() < 0.5 else -1), r.randf_range(-3, 3)), r.randf() * TAU])
	func _process(delta: float) -> void:
		t += delta
		for g in gulls:
			g[0] += g[1] * delta; g[2] += delta * 7.0
			if g[0].x < -20: g[0].x = 1620
			if g[0].x > 1620: g[0].x = -20
			g[0].y = clampf(g[0].y + sin(t * 0.7 + g[2] * 0.1) * 0.05, 700, 820)
		queue_redraw()
	func _draw() -> void:
		var view := Rect2(Vector2.ZERO, Vector2(1600, 1024))
		if cam:
			var c := cam.get_screen_center_position()
			view = Rect2(c - Vector2(260, 150), Vector2(520, 300))
		if view.end.y < 700: return
		var night := Game.night_factor()
		var gc := Color(1.0, 1.0, 0.95, 0.55 * (1.0 - night * 0.6))
		for g in glints:
			var p: Vector2 = g[0]
			if not view.has_point(p): continue
			var a := sin(t * g[2] + g[1])
			if a <= 0.35: continue
			var c2 := gc; c2.a *= (a - 0.35) / 0.65
			draw_rect(Rect2(p + Vector2(sin(t * 0.8 + g[1]) * 1.5, 0), Vector2(g[3], 1)), c2)
		# пена: «дышащая» линия прибоя
		var foam := Color(0.97, 0.95, 0.88, 0.65)
		var x0 := int(maxf(view.position.x, 0.0)) / 3 * 3
		var x1 := int(minf(view.end.x, 1250.0))
		var surge := sin(t * 0.9) * 2.0
		var x := x0
		while x < x1:
			var y := 799.0 + sin(x / 7.0 + t * 1.3) * 1.2 - surge
			draw_rect(Rect2(x, y, 3, 1), foam)
			x += 3
		# чайки днём
		if night < 0.4:
			for g in gulls:
				var gp: Vector2 = g[0]
				if not view.grow(10).has_point(gp): continue
				var fl := sin(g[2]) * 2.0
				var col := Color(0.97, 0.97, 0.95)
				draw_line(gp, gp + Vector2(-4, -1.5 - fl), col, 1.0)
				draw_line(gp, gp + Vector2(4, -1.5 - fl), col, 1.0)
				draw_rect(Rect2(gp + Vector2(-1, 14), Vector2(3, 1)), Color(0, 0, 0, 0.18))

class Car extends AnimatableBody2D:
	var pts: Array = []
	var i := 1
	var spd := 68.0
	var cur_spd := 68.0
	var heading := Vector2.RIGHT
	var spr: Sprite2D
	var world: Node
	var honked := 0.0
	var done := false
	func setup(tex: Texture2D, frame: int, route: Array, w: Node, start_t := 0.0) -> void:
		world = w
		for p in route: pts.append(Vector2(p[0], p[1]))
		spr = Sprite2D.new(); spr.texture = tex; spr.hframes = 9; spr.frame = frame; add_child(spr)
		var cs := CollisionShape2D.new(); var r := RectangleShape2D.new(); r.size = Vector2(8, 15); cs.shape = r; add_child(cs)
		collision_layer = 1; collision_mask = 0
		sync_to_physics = false
		position = pts[0]
		if start_t > 0:
			var total := 0.0
			for k in pts.size() - 1: total += pts[k].distance_to(pts[k + 1])
			var d := start_t * total
			for k in pts.size() - 1:
				var L: float = pts[k].distance_to(pts[k + 1])
				if d <= L:
					position = pts[k].lerp(pts[k + 1], d / L); i = k + 1; break
				d -= L
		heading = (pts[i] - position).normalized() if i < pts.size() else Vector2.RIGHT
		spd = randf_range(55, 80); cur_spd = spd
	func _physics_process(delta: float) -> void:
		if done or i >= pts.size():
			done = true; return
		var tgt: Vector2 = pts[i]
		var v := tgt - position
		if v.length() < 3.0:
			i += 1; return
		heading = heading.lerp(v.normalized(), 0.25).normalized()
		rotation = heading.angle() + PI / 2.0
		var want := spd
		# тормозим перед игроком и машинами
		var block := false
		var pl = world.player
		if pl:
			var rel: Vector2 = pl.position - position
			var ahead := rel.dot(heading); var side: float = abs(rel.cross(heading))
			if ahead > 0 and ahead < 26 and side < 9:
				block = true
				honked -= delta
				if honked <= 0:
					honked = 3.0; AudioMan.sfx("horn", -8)
		for c in world.cars:
			if c == self or not is_instance_valid(c): continue
			var rel2: Vector2 = c.position - position
			if rel2.dot(heading) > 0 and rel2.dot(heading) < 24 and abs(rel2.cross(heading)) < 6:
				block = true; break
		if block: want = 0.0
		cur_spd = move_toward(cur_spd, want, delta * 160.0)
		position += heading * cur_spd * delta

var cars: Array = []
var car_tex: Texture2D

func setup(m: Node, id: String, spawn: String) -> void:
	main = m; map_id = id; spawn_name = spawn

func _ready() -> void:
	var f := FileAccess.open("res://assets/maps/%s.json" % map_id, FileAccess.READ)
	md = JSON.parse_string(f.get_as_text())
	map_size = Vector2(md.size[0], md.size[1])
	var bg := Sprite2D.new(); bg.texture = load("res://assets/maps/%s.png" % map_id); bg.centered = false; add_child(bg)
	deco = Node2D.new(); add_child(deco)
	if map_id == "city" and not AudioMan.fx_low:
		water_fx = WaterFx.new(); add_child(water_fx)
	actors = Node2D.new(); actors.y_sort_enabled = true; add_child(actors)
	var ov := Sprite2D.new(); ov.texture = load("res://assets/maps/%s_over.png" % map_id); ov.centered = false; ov.z_index = 40; add_child(ov)
	var body := StaticBody2D.new(); body.collision_layer = 1; body.collision_mask = 0; add_child(body)
	for s in md.solids:
		var cs := CollisionShape2D.new(); var r := RectangleShape2D.new()
		r.size = Vector2(s[2], s[3]); cs.shape = r; cs.position = Vector2(s[0] + s[2] / 2.0, s[1] + s[3] / 2.0)
		body.add_child(cs)
	cmod = CanvasModulate.new(); add_child(cmod)
	var ll := CanvasLayer.new(); ll.layer = 1; ll.follow_viewport_enabled = true; add_child(ll)
	light_sprite = Sprite2D.new(); light_sprite.texture = load("res://assets/maps/%s_lights.png" % map_id); light_sprite.centered = false
	var mat := CanvasItemMaterial.new(); mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; light_sprite.material = mat
	ll.add_child(light_sprite)
	var gt := GradientTexture2D.new(); gt.width = 128; gt.height = 128; gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(0.5, 0.0)
	var gr := Gradient.new(); gr.set_color(0, Color(0.55, 0.6, 0.8, 0.35)); gr.set_color(1, Color(0, 0, 0, 0)); gt.gradient = gr
	eye_glow = Sprite2D.new(); eye_glow.texture = gt; eye_glow.modulate.a = 0.0
	var mat2 := CanvasItemMaterial.new(); mat2.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; eye_glow.material = mat2
	ll.add_child(eye_glow)
	light_layer = ll
	_setup_motes()
	# игрок
	player = ActorScript.new(); player.setup("dexter", "player"); player.collision_layer = 4
	var sp: Array = md.spawns.get(spawn_name, md.spawns.values()[0])
	player.position = Vector2(sp[0], sp[1])
	actors.add_child(player)
	cam = Camera2D.new(); add_child(cam); cam.make_current()
	if water_fx: water_fx.cam = cam
	cam.position_smoothing_enabled = true; cam.position_smoothing_speed = 9.0
	_cam_update(true)
	_draw_room_state()
	_sync_npcs(true)
	_update_light()
	_on_enter()

func _on_enter() -> void:
	match map_id:
		"apt": Game.mono("apt_first")
		"city":
			Game.mono("night_first" if Game.is_night() else "city_first")
			if Game.doakes_active():
				_spawn_doakes()
		"lab":
			Game.mono("metro_first")
			main.lab_arrival()
		"bar": Game.mono("bar_first")
		"carwash": Game.mono("carwash_first")
		"abandoned":
			Game.mono("abandoned_first")
			if npcs.has("squatter"):
				Game.mono("squatter")
		"rayhouse": Game.mono("rayhouse_first")

# ------------------------------------------------------------------ камера/свет
func _cam_update(snap := false) -> void:
	var vs := Vector2(480, 270)
	var p: Vector2 = player.position + Vector2(0, -8)
	var c := p
	c.x = map_size.x / 2.0 if map_size.x <= vs.x else clampf(p.x, vs.x / 2, map_size.x - vs.x / 2)
	c.y = map_size.y / 2.0 if map_size.y <= vs.y else clampf(p.y, vs.y / 2, map_size.y - vs.y / 2)
	cam.position = c
	if snap: cam.reset_smoothing()

func _update_light() -> void:
	var nf := Game.night_factor()
	if map_id == "city":
		var day := Color(1, 1, 1)
		var dusk := Color(1.0, 0.78, 0.62)
		var night := Color(0.30, 0.34, 0.56)
		var c: Color
		if nf < 0.5: c = day.lerp(dusk, nf * 2.0)
		else: c = dusk.lerp(night, (nf - 0.5) * 2.0)
		cmod.color = c
		light_sprite.modulate = Color(1, 1, 1, clampf(nf * 1.2, 0, 1))
	else:
		var darks := {"abandoned": 0.34, "rayhouse": 0.36, "carwash": 0.5, "apt": 0.55, "lab": 0.82, "bar": 0.8}
		var dark: float = darks.get(map_id, 0.7)
		if map_id == "rayhouse" and Game.ray_state().mode == "sofa": dark = 0.55   # телевизор горит
		if map_id == "abandoned" and Game.room_ready(): dark = 0.5                 # рабочая лампа
		dark = pow(dark, 1.8)   # модуляция идёт в линейном пространстве — компенсируем, чтобы темнота была видна
		cmod.color = Color(1, 1, 1).lerp(Color(dark, dark * 1.03, minf(1.0, dark * 1.3)), nf)
		light_sprite.modulate = Color(1, 1, 1, 0.35 + 0.65 * nf)
		if map_id == "abandoned" and Game.room_ready():
			light_sprite.modulate.a = 1.0
	# глаза привыкают к темноте: мягкий ореол вокруг Декстера, когда темно
	if eye_glow:
		var lum := (cmod.color.r + cmod.color.g + cmod.color.b) / 3.0
		eye_glow.modulate.a = clampf((0.75 - lum) * 1.4, 0.0, 0.55)
	if motes: motes.emitting = not AudioMan.fx_low

# ------------------------------------------------------------------ комната (плёнка)
func _draw_room_state() -> void:
	for c in deco.get_children(): c.queue_free()
	if map_id != "abandoned": return
	for it in md.interacts:
		if str(it.id).begins_with("wrap") and Game.wraps.has(it.id):
			var r: Array = it.rect
			var poly := Polygon2D.new()
			poly.polygon = PackedVector2Array([Vector2(r[0] - 6, r[1] - 4), Vector2(r[0] + r[2] + 6, r[1] - 8), Vector2(r[0] + r[2] + 8, r[1] + r[3] + 6), Vector2(r[0] - 8, r[1] + r[3] + 4)])
			poly.color = Color(0.92, 0.95, 1.0, 0.45)
			deco.add_child(poly)
	if Game.room_ready():
		var t: Array = md.points.table
		var tb := ColorRect.new(); tb.color = UI.STONE; tb.position = Vector2(t[0] - 24, t[1] - 8); tb.size = Vector2(48, 16); deco.add_child(tb)
		var tt := ColorRect.new(); tt.color = UI.CREAM; tt.position = Vector2(t[0] - 24, t[1] - 8); tt.size = Vector2(48, 3); deco.add_child(tt)
	if Game.has("photos_up"):
		for i in 4:
			var ph := ColorRect.new(); ph.color = UI.CREAM; ph.position = Vector2(184 + i * 12, 30); ph.size = Vector2(8, 10); deco.add_child(ph)
			var pi := ColorRect.new(); pi.color = UI.STONE; pi.position = Vector2(185 + i * 12, 31); pi.size = Vector2(6, 6); deco.add_child(pi)

# ------------------------------------------------------------------ NPC
func _mk_npc(key: String, sprite_name: String, pos: Vector2) -> Node:
	var a = ActorScript.new(); a.setup(sprite_name, key); a.position = pos; a.speed = 30.0
	a.collision_layer = 2; a.collision_mask = 0
	actors.add_child(a); npcs[key] = a
	return a

func _rm_npc(key: String) -> void:
	if npcs.has(key):
		npcs[key].queue_free(); npcs.erase(key)
		if key == "ray": ray = null

func _pt(name: String) -> Vector2:
	if not md.points.has(name): return player.position if player else Vector2.ZERO
	var p: Array = md.points[name]
	return Vector2(p[0], p[1])

func _path_pos(pts: Array, t: float) -> Vector2:
	var total := 0.0
	var segs: Array = []
	for i in pts.size() - 1:
		var a := Vector2(pts[i][0], pts[i][1]); var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		segs.append([a, b, a.distance_to(b)]); total += a.distance_to(b)
	var d := clampf(t, 0, 1) * total
	for s in segs:
		if d <= s[2]:
			return s[0].lerp(s[1], d / max(s[2], 0.001))
		d -= s[2]
	return Vector2(pts[-1][0], pts[-1][1])

func _sync_npcs(first := false) -> void:
	var want := {}
	var st := Game.ray_state()
	var m := Game.minute
	var weekday := Game.day <= 5
	match map_id:
		"city":
			if st.map == "city": want["ray"] = "ray"
			var n := 11 if (m >= 7 * 60 and m < 18 * 60) else (7 if (m >= 18 * 60 and m < 23 * 60) else 3)
			var keys := ["civ_A1", "civ_B2", "civ_beach", "civ_A2", "civ_B3", "civ_park", "civ_A3", "civ_B1", "civ_B4", "civ_A4", "civ_beach"]
			for i in n: want["civ%d" % i] = keys[i]
			_sync_traffic(11 if (m >= 7 * 60 and m < 20 * 60) else (6 if (m >= 20 * 60 or m < 1 * 60) else 2))
			if (m >= 22 * 60 or m < 5 * 60) and patrol == null:
				_spawn_patrol()
			elif not (m >= 22 * 60 or m < 5 * 60) and patrol != null:
				patrol.queue_free(); patrol = null
		"carwash":
			if st.map == "carwash": want["ray"] = "ray"
		"rayhouse":
			if st.map == "rayhouse": want["ray"] = "ray"
		"bar":
			if m >= 12 * 60 or m < 3 * 60: want["bartender"] = "bartender"
			if st.map == "bar": want["ray"] = "ray"
			if m >= 19 * 60 or m < 2 * 60:
				want["guest1"] = "civ3"; want["guest2"] = "civ5"; want["guest3"] = "civ6"
			if Game.day == 4 and m >= 22 * 60 and m < 23 * 60 + 30 and Game.has("deb_invited") and not Game.has("deb_done"):
				want["deb"] = "deb"
		"lab":
			if weekday and m >= 8 * 60 and m < 18 * 60:
				want["deb"] = "deb"; want["masuka"] = "masuka"; want["laguerta"] = "laguerta"
				if Game.day >= 2: want["doakes"] = "doakes"
		"abandoned":
			if Game.squatter_present() and not Game.has("squatter_gone"): want["squatter"] = "homeless"
	# удалить лишних
	for k in npcs.keys():
		if k == "doakes_tail": continue
		if k == "deb_marina" and Game.has("deb_accomplice") and Game.day == 5 and Game.minute < 23 * 60: continue
		if not want.has(k): _rm_npc(k)
	# создать недостающих
	for k in want:
		if npcs.has(k): continue
		var pos: Vector2 = player.position
		match k:
			"ray":
				pos = _ray_target(st)
				ray = _mk_npc("ray", "ray", pos)
				ray.speed = 40.0
				ray.view_range = 64.0
				ray.fov_deg = 100.0
				ray.cone.visible = false
				ray_awake_override = false
			"bartender", "deb", "masuka", "laguerta", "doakes", "guest1", "guest2", "guest3", "squatter":
				var pk: String = k if k != "squatter" else "squatter"
				if md.points.has(pk): pos = _pt(pk)
				var a = _mk_npc(k, want[k] if not want[k].begins_with("civ_") else "civ1", pos)
				if k == "squatter": a.set_lying(true)
				if k in ["bartender"]: a.face(0)
				if k == "deb" and map_id == "bar": a.face(0)
			_:
				if k.begins_with("civ"):
					var pts: Array = md.paths[want[k]]
					var loop: Array = []
					for p in pts: loop.append(Vector2(p[0], p[1]))
					loop.append(loop[0])
					var start_i := randi() % (loop.size() - 1)
					var a = _mk_npc(k, "civ%d" % (randi() % 6 + 1), loop[start_i].lerp(loop[start_i + 1], randf()))
					a.path = loop; a.path_i = start_i + 1
					a.speed = randf_range(22, 32)
					a.view_range = 70.0; a.fov_deg = 110.0
	if ray:
		ray.data["mode"] = st.mode

# ------------------------------------------------------------------ фары и пылинки
func _make_car_light() -> Node2D:
	## конус фар (вперёд = -Y) + два красных стоп-огня; аддитивно, в световом слое
	var n := Node2D.new()
	var add := CanvasItemMaterial.new(); add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var cone := Polygon2D.new(); cone.material = add
	cone.polygon = PackedVector2Array([Vector2(-3, -7), Vector2(3, -7), Vector2(15, -46), Vector2(-15, -46)])
	var warm := Color(1.0, 0.93, 0.7, 0.34); var fade := Color(1.0, 0.9, 0.6, 0.0)
	cone.vertex_colors = PackedColorArray([warm, warm, fade, fade])
	n.add_child(cone)
	for sx in [-3, 3]:
		var tl := Polygon2D.new(); tl.material = add
		tl.polygon = PackedVector2Array([Vector2(sx - 1.5, 7), Vector2(sx + 1.5, 7), Vector2(sx + 2, 9), Vector2(sx - 2, 9)])
		tl.color = Color(1.0, 0.15, 0.1, 0.7); n.add_child(tl)
	light_layer.add_child(n)
	return n

func _update_car_lights() -> void:
	if light_layer == null: return
	var nf := Game.night_factor()
	# гул ближайшей машины
	var near_k := 0.0
	if active and player and map_id == "city":
		for c in cars:
			if is_instance_valid(c):
				near_k = maxf(near_k, 1.0 - clampf(c.position.distance_to(player.position) / 110.0, 0.0, 1.0))
	AudioMan.engine_near(near_k)
	for c in car_lights.keys():
		if not is_instance_valid(c) or not cars.has(c):
			if is_instance_valid(car_lights[c]): car_lights[c].queue_free()
			car_lights.erase(c)
	if nf < 0.35 or AudioMan.fx_low: 
		for c in car_lights: car_lights[c].visible = false
		return
	for c in cars:
		if not is_instance_valid(c): continue
		if not car_lights.has(c): car_lights[c] = _make_car_light()
		var l: Node2D = car_lights[c]
		l.visible = true
		l.position = c.position; l.rotation = c.rotation
		l.modulate.a = clampf((nf - 0.35) * 2.0, 0.0, 1.0)

var sea_last := -1
func _sea_check() -> void:
	## подошёл к пляжу / ушёл в город / наступила ночь — фон и музыка меняются сразу, а не только при входе на карту
	if map_id != "city" or player == null: return
	var s := (1 if player.position.y > 680 else 0) + (2 if Game.is_night() else 0)
	if s != sea_last:
		var first := sea_last == -1
		sea_last = s
		if not first: main._music_for_map()

var buzz_t := 0.0
var buzz_len := 0.0
func _light_buzz(delta: float) -> void:
	## фонари и неон ночью иногда «моргают» — короткие провалы яркости (self_modulate, не трогает модуляцию дня/ночи)
	if light_sprite == null: return
	if AudioMan.fx_low or Game.night_factor() < 0.5:
		light_sprite.self_modulate.a = 1.0; return
	if buzz_len > 0.0:
		buzz_len -= delta
		light_sprite.self_modulate.a = 0.72 if fmod(buzz_len, 0.1) < 0.05 else 0.92
		if buzz_len <= 0.0: light_sprite.self_modulate.a = 1.0
		return
	buzz_t -= delta
	if buzz_t <= 0.0:
		buzz_t = randf_range(4.0, 11.0)
		buzz_len = randf_range(0.12, 0.35)

func _setup_motes() -> void:
	## пыль в луче света: заброшка (всегда), мойка — водяная взвесь, когда Рэй моет машины
	var kind := ""
	if AudioMan.fx_low: return
	if map_id == "abandoned": kind = "dust"
	elif map_id == "carwash" and Game.ray_state().mode == "work": kind = "mist"
	if kind == "": return
	motes = CPUParticles2D.new()
	var add := CanvasItemMaterial.new(); add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; motes.material = add
	motes.amount = 40 if kind == "dust" else 60
	motes.lifetime = 7.0 if kind == "dust" else 2.5
	motes.preprocess = 6.0
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	if kind == "dust":
		motes.position = Vector2(200, 130); motes.emission_rect_extents = Vector2(180, 80)
		motes.direction = Vector2(0.3, 1); motes.spread = 180; motes.gravity = Vector2(0, 1.5)
		motes.initial_velocity_min = 1.0; motes.initial_velocity_max = 4.0
		motes.color = Color(1.0, 0.92, 0.75, 0.32)
	else:
		motes.position = Vector2(140, 120); motes.emission_rect_extents = Vector2(90, 50)
		motes.direction = Vector2(0, -1); motes.spread = 40; motes.gravity = Vector2(0, 30)
		motes.initial_velocity_min = 8.0; motes.initial_velocity_max = 22.0
		motes.color = Color(0.75, 0.88, 1.0, 0.22)
	motes.scale_amount_min = 1.0; motes.scale_amount_max = 2.0
	var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 0)); g.add_point(0.3, Color(1, 1, 1, 1)); g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	motes.color_ramp = g
	light_layer.add_child(motes)

func _sync_traffic(n: int) -> void:
	if not md.has("traffic"): return
	if car_tex == null: car_tex = load("res://assets/sprites/cars.png")
	cars = cars.filter(func(c):
		if not is_instance_valid(c): return false
		if c.done: c.queue_free(); return false
		return true)
	while cars.size() > n:
		var c = cars.pop_back(); c.queue_free()
	var first := cars.is_empty()
	while cars.size() < n:
		var c := Car.new()
		var route: Array = md.traffic[randi() % md.traffic.size()]
		c.setup(car_tex, randi() % 9, route, self, randf_range(0.0, 0.9) if first else 0.0)
		actors.add_child(c)
		cars.append(c)

func _ray_target(st: Dictionary) -> Vector2:
	match st.mode:
		"walk":
			var fm := Game.fminute()
			var t: float = st.t + (fm - floor(fm)) / 30.0
			return _path_pos(md.paths[st.path], t)
		"boat": return _pt("rayboat")
		"work", "office_late": return _pt("ray")
		"kitchen", "packing": return _pt("ray_kitchen")
		"sofa": return _pt("ray_sofa")
		"sleep": return _pt("ray_bed")
		"booth": return _pt("ray")
	return ray.position if ray else Vector2.ZERO

func _spawn_patrol() -> void:
	patrol = Patrol.new()
	for p in md.paths.patrol: patrol.pts.append(Vector2(p[0], p[1]))
	patrol.position = patrol.pts[randi() % patrol.pts.size()]
	patrol.z_index = 5
	add_child(patrol)

func start_drug() -> void:
	main.open_mg("drug", {}, func(res: Dictionary):
		Game.advance(10)
		if res.get("ok", false):
			Game.set_flag("ray_drugged_d%d" % Game.day)
			Game.mono("drugged", true)
			Game.toast("Рэй уйдёт из «Тики» около 22:30 — и до дома не дойдёт в сознании.")
		else:
			Game.set_flag("drug_fail_d%d" % Game.day)
			Game.add_suspicion(10, "Видели, как ты лез в чужой стакан")
			Game.add_trace("%s в «Тики» видел, как Декстер что-то сыпал в стакан Рэя" % str(res.get("seen_by", "Кто-то")), 2)
			if str(res.get("seen_by", "")) == "Рэй": Game.set_flag("ray_wary")
		)

func _deb_marina_check() -> void:
	## пятница вечером: Деб, принявшая «помощь» утром, сама пришла в марину
	if map_id != "city" or main.overlays > 0 or Game.day != 5 or not Game.has("deb_helped") or Game.has("deb_marina"): return
	if Game.minute < 20 * 60 or Game.minute >= 23 * 60 or Game.has("ray_dead"): return
	if player.position.x < 1250 or player.position.y < 700: return
	Game.set_flag("deb_marina")
	AudioMan.sfx("sting", -10)
	var deb_npc = _mk_npc("deb_marina", "deb", player.position + Vector2(-22, -10))
	deb_npc.face_toward(player.position)
	main.open_dialog("deb_marina", func():
		if Game.has("deb_away") and is_instance_valid(deb_npc):
			deb_npc.queue_free(); npcs.erase("deb_marina")
		elif is_instance_valid(deb_npc):
			deb_npc.position = Vector2(1262, 716)
			deb_npc.face(2)
		)

func _doakes_confront_check() -> void:
	## Доакс в лаборатории прижимает, если подозрение высокое
	if map_id != "lab" or not npcs.has("doakes") or main.overlays > 0 or Game.has("doakes_confront"): return
	if Game.day < 3 or Game.suspicion < 30.0: return
	if npcs.doakes.position.distance_to(player.position) > 46: return
	Game.set_flag("doakes_confront")
	npcs.doakes.face_toward(player.position)
	var tr: Array = []
	for t in Game.traces: tr.append(str(t.text))
	main.open_mg("doakes", {"mask": Game.mask, "traces": tr, "laguerta": Game.has("laguerta_favor")}, func(res: Dictionary):
		var sc: float = float(res.get("score", 0.0))
		Game.advance(10)
		if sc >= 1.5:
			Game.add_suspicion(-12, ""); Game.add_mask(3, ""); Game.toast("Доакс отступил. Подозрение −12.")
		elif sc >= 0.0:
			Game.add_suspicion(-3, "")
		else:
			Game.add_suspicion(10, "Доакс тебя прочитал")
			Game.add_trace("Доакс записал в блокнот противоречия в ответах Моргана", 2)
		)

var enc_t := 0.0
func _encounter_check(delta: float) -> void:
	## случайная ночная встреча: раз за ночь, когда идёшь по городу
	if map_id != "city" or hold_id != "" or not active: return
	var m := Game.minute
	if not (m >= 21 * 60 or m < 4 * 60): return
	var night_key := "enc_d%d" % (Game.day if m >= 12 * 60 else Game.day - 1)
	if Game.has(night_key) or npcs.has("doakes_tail"): return
	if player.velocity.length() < 5: return
	enc_t += delta
	if enc_t < 25.0: return
	if randf() > 0.004: return
	var pool: Array = []
	for k in ["mugger", "tourist", "masuka", "jorge", "dog"]:
		if not Game.has("enc_" + k): pool.append(k)
	if pool.is_empty(): return
	if Game.has("ray_dead"): pool.erase("jorge")
	if pool.is_empty(): return
	enc_t = 0.0
	start_encounter(pool[randi() % pool.size()], night_key)

func start_encounter(kind: String, night_key := "") -> void:
	if night_key != "": Game.set_flag(night_key)
	Game.set_flag("enc_" + kind)
	main.open_mg("encounter", {"kind": kind}, func(res: Dictionary):
		if res.has("time"): Game.advance(int(res.time))
		if res.has("mask"): Game.add_mask(float(res.mask), "")
		if res.has("urge"): Game.add_urge(float(res.urge))
		if res.has("susp"): Game.add_suspicion(float(res.susp), "")
		if res.has("trace"): Game.add_trace(str(res.trace), 1)
		if res.has("flag"): Game.set_flag(str(res.flag))
		if res.has("learn"): Game.learn_schedule(str(res.learn))
		if res.has("mono"): Game.mono(str(res.mono), true)
		)

func step_sound() -> String:
	## звук шагов по поверхности
	match map_id:
		"apt", "lab", "bar", "rayhouse", "carwash": return "step_wood"
		"abandoned": return "step_plastic" if Game.wrap_count() > 0 else "step"
		"city":
			var p: Vector2 = player.position
			if p.x > 1250 and p.y > 690: return "step_metal"
			for z in md.zones:
				if z.id == "park" and _in_rect(p, z.rect): return "step_grass"
	return "step"

func nearest_door_id(p: Vector2) -> String:
	var best := ""; var bd := 1e9
	for d in md.doors:
		var r: Array = d.rect
		var c := Vector2(r[0] + r[2] / 2.0, r[1] + r[3] / 2.0)
		if c.distance_to(p) < bd: bd = c.distance_to(p); best = str(d.id)
	return best

func _patrol_stop_check() -> void:
	if map_id != "city" or patrol == null or hold_id != "": return
	var key := "stopped_d%d" % (Game.day if Game.minute >= 12 * 60 else Game.day - 1)
	if Game.has(key): return
	if patrol.position.distance_to(player.position) > 70 or not patrol.can_see(player.position): return
	Game.set_flag(key)
	AudioMan.sfx("horn", -4)
	main.open_mg("stop", {"near": nearest_door_id(player.position), "kit": Game.has("has_kit")}, func(res: Dictionary):
		Game.advance(10)
		if float(res.get("susp", 0.0)) > 0: Game.add_suspicion(float(res.susp), "Патруль" if float(res.susp) >= 8 else "")
		if str(res.get("trace", "")) != "": Game.add_trace(res.trace, 2 if res.get("searched", false) and float(res.susp) > 10 else 1)
		)

func _passenger_tick(delta: float) -> void:
	## при высоком пассажире он сам «выбирает» прохожего. Подойдёшь и уставишься — легче ему, хуже маске.
	if tempt_key != "":
		if not npcs.has(tempt_key):
			tempt_key = ""; return
		var a = npcs[tempt_key]
		tempt_t -= delta
		var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
		a.modulate = Color(1.0, 0.55 + 0.45 * (1.0 - k), 0.55 + 0.45 * (1.0 - k))
		if a.position.distance_to(player.position) < 26:
			tempt_close += delta
			if tempt_close >= 1.5:
				a.modulate = Color.WHITE
				Game.add_urge(-12); Game.add_mask(-6, "")
				Game.add_suspicion(5, "Ты пялился на прохожего")
				a.say(["Чё уставился?", "Мужик, ты в порядке?", "Эй! Отвали!"][randi() % 3])
				Game.mono("tempt_gave", true)
				tempt_key = ""; tempt_cd = randf_range(50, 80)
				return
		if tempt_t <= 0:
			a.modulate = Color.WHITE
			Game.add_mask(2, "")
			Game.mono("tempt_held", true)
			tempt_key = ""; tempt_cd = randf_range(50, 80)
		return
	if Game.urge < 70 or map_id not in ["city", "bar"]: return
	tempt_cd -= delta
	if tempt_cd > 0: return
	var cands: Array = []
	for k in npcs:
		if (k.begins_with("civ") or k.begins_with("guest")) and npcs[k].position.distance_to(player.position) < 140:
			cands.append(k)
	if cands.is_empty():
		tempt_cd = 5.0; return
	tempt_key = cands[randi() % cands.size()]
	tempt_t = 9.0; tempt_close = 0.0
	Game.mono("tempt_start", true)
	AudioMan.sfx("heartbeat", -6)

func crowd_around(p: Vector2, r := 28.0) -> int:
	var n := 0
	for k in npcs:
		if k.begins_with("civ") and npcs[k].position.distance_to(p) < r: n += 1
	return n

func _doakes_lose_tick(a, d: float, delta: float) -> bool:
	## отрыв от хвоста: глухая стена между вами или толпа вокруг. true — Доакс потерян.
	var hidden: bool = not a.can_see(player.position)
	var crowd := crowd_around(player.position) >= 2 and d > 80
	if hidden: doakes_lose += delta / 3.5
	elif crowd: doakes_lose += delta / 5.0
	else: doakes_lose = maxf(0.0, doakes_lose - delta * 0.6)
	if hold_id == "":
		if doakes_lose > 0.05:
			main.hud.set_hold(doakes_lose, "Отрыв от Доакса")
		elif doakes_lose == 0.0:
			main.hud.set_hold(-1)
	if doakes_lose >= 0.5 and not doakes_said_lose:
		doakes_said_lose = true
		a.say(["Морган?! Куда ты делся…", "Чёрт. Где он?", "Я тебя всё равно найду."][randi() % 3])
	if doakes_lose >= 1.0:
		Game.set_flag("lost_doakes")
		Game.mono("doakes_lost_crowd" if crowd and not hidden else "doakes_lost_street", true)
		Game.toast("Ты оторвался от Доакса.")
		_rm_npc("doakes_tail")
		doakes_lose = 0.0; doakes_said_lose = false
		main.hud.set_hold(-1)
		return true
	return false

func _spawn_doakes() -> void:
	if npcs.has("doakes_tail"): return
	doakes_lose = 0.0; doakes_said_lose = false
	var offs := [Vector2(0, 70), Vector2(0, -70), Vector2(70, 0), Vector2(-70, 0), Vector2(50, 50)]
	var pos: Vector2 = player.position + offs[0]
	var space := get_world_2d().direct_space_state
	for o in offs:
		var q := PhysicsPointQueryParameters2D.new(); q.position = player.position + o; q.collision_mask = 1
		if space.intersect_point(q).is_empty():
			pos = player.position + o; break
	var d = _mk_npc("doakes_tail", "doakes", pos)
	d.speed = 44.0; d.view_range = 170.0; d.fov_deg = 360.0
	if not Game.has("doakes_met"):
		Game.set_flag("doakes_met")
		main.call_deferred("open_dialog", "doakes_first", Callable())
	else:
		d.say(["Я рядом, Морган.", "Куда собрался?", "Прогуляемся вместе."][randi() % 3])

# ------------------------------------------------------------------ цикл
func _physics_process(delta: float) -> void:
	if not active:
		player.walk(Vector2.ZERO, 0, delta)
		return
	var v := Input.get_vector("left", "right", "up", "down")
	var sneaking := Input.is_action_pressed("sneak")
	player.crouch = sneaking
	if hold_id != "": v = Vector2.ZERO
	player.walk(v, 22.0 if sneaking else 52.0, delta)
	noise = 0.0 if v.length() < 0.1 else (10.0 if sneaking else 48.0)
	if v.length() > 0.1 and not sneaking:
		step_t -= delta
		if step_t <= 0:
			step_t = 0.32
			var ss := step_sound()
			AudioMan.sfx(ss, {"step": -20.0, "step_wood": -26.0, "step_grass": -27.0, "step_plastic": -27.0, "step_metal": -24.0}.get(ss, -20.0), randf_range(0.9, 1.1))
	_npc_move(delta)

func _npc_move(delta: float) -> void:
	for k in npcs:
		var a = npcs[k]
		if k.begins_with("civ"):
			if a.follow_path(delta):
				a.path_i = 0
		elif k == "doakes_tail":
			var d: float = a.position.distance_to(player.position)
			if d > 220:
				_rm_npc("doakes_tail"); _spawn_doakes(); return
			if _doakes_lose_tick(a, d, delta): return
			if d > 66:
				a.walk((player.position - a.position).normalized(), 46.0 if d < 140 else 60.0, delta)
			else:
				a.walk(Vector2.ZERO, 0, delta); a.face_toward(player.position)
	if ray and is_instance_valid(ray) and not ray.lying:
		var st := Game.ray_state()
		if st.map != map_id: return
		var tgt := _ray_target(st)
		var v: Vector2 = tgt - ray.position
		if v.length() > 60:
			ray.position = tgt
		elif v.length() > 1.5:
			ray.walk(v.normalized(), min(60.0, v.length() * 6.0), delta)
		else:
			ray.walk(Vector2.ZERO, 0, delta)
			if ray_awake_override:
				ray.face_toward(player.position)
			else:
				match st.mode:
					"sofa", "work", "office_late": ray.face(3)
					"booth": ray.face(1)
					"boat": ray.face(0)
		ray.set_lying(st.mode == "sleep" and not ray_awake_override)

func _process(delta: float) -> void:
	_cam_update()
	if eye_glow and player: eye_glow.position = player.position + Vector2(0, -6)
	_update_car_lights()
	_light_buzz(delta)
	_sea_check()
	if not active:
		return
	var threat := _threat_near()
	var spd := 12.0 if (Input.is_action_pressed("wait") and not threat) else 1.0
	Game.tick(delta, spd)
	sync_t -= delta
	if sync_t <= 0:
		sync_t = 0.25
		_sync_npcs()
		_update_light()
		_learn()
		main._music_for_map()
		if Game.urge >= 90: Game.mono("urge90")
		elif Game.urge >= 70: Game.mono("urge70")
		if map_id == "city" and Game.doakes_active() and not npcs.has("doakes_tail"):
			_spawn_doakes()
		if map_id == "city" and not Game.doakes_active() and npcs.has("doakes_tail"):
			_rm_npc("doakes_tail")
		if map_id == "city":
			for z in md.zones:
				if z.id == "park" and _in_rect(player.position, z.rect): Game.mono("park_first")
			if player.position.x > 1250 and player.position.y > 690: Game.mono("marina_first")
	_passenger_tick(delta)
	_patrol_stop_check()
	_encounter_check(delta)
	_doakes_confront_check()
	_deb_marina_check()
	_ray_logic(delta)
	_bar_logic(delta)
	_squatter_logic()
	_update_target()
	_update_hold(delta)
	# видимость конусов, когда крадёшься
	var sneaking := Input.is_action_pressed("sneak")
	if ray and is_instance_valid(ray):
		ray.cone.visible = sneaking and not ray.lying

func _threat_near() -> bool:
	if npcs.has("doakes_tail") and npcs.doakes_tail.position.distance_to(player.position) < 140: return true
	if ray and is_instance_valid(ray) and ray.position.distance_to(player.position) < 90 and map_id != "city": return true
	return false

func _learn() -> void:
	if ray == null or not is_instance_valid(ray): return
	if ray.position.distance_to(player.position) > 200: return
	var st := Game.ray_state()
	var mode: String = st.mode
	if mode == "walk":
		mode = "booth" if str(st.path).contains("bar") else ""
	if mode != "" and (ray.lying or player.can_see(ray.position, 3.0) or map_id != "city"):
		Game.learn_schedule(mode)

# ------------------------------------------------------------------ логика Рэя
func _ray_logic(delta: float) -> void:
	if ray == null or not is_instance_valid(ray): return
	var st := Game.ray_state()
	var d: float = ray.position.distance_to(player.position)
	var sleeping: bool = st.mode == "sleep" and not ray_awake_override
	var trespass: bool = map_id == "rayhouse" or (map_id == "carwash" and st.mode == "office_late" and Game.has("cw_open_d%d" % Game.day))
	if sleeping:
		if noise > 20 and d < 60:
			ray_wake_t += delta
			if ray_wake_t > 0.9:
				ray_awake_override = true
				ray.set_lying(false)
				ray.say("Кто здесь?!")
				AudioMan.sfx("sting", -6)
		else:
			ray_wake_t = max(0.0, ray_wake_t - delta * 0.5)
		return
	var sees: bool = ray.can_see(player.position) and not Game.ray_drugged()
	if trespass and sees and not Game.has("ray_alarm_now"):
		Game.set_flag("ray_alarm_now")
		AudioMan.sfx("sting")
		main.ray_alarm()
		return
	if map_id == "city" and Game.is_night() and sees and d < 34 and Input.is_action_pressed("sneak"):
		ray_wary_t += delta
		if ray_wary_t > 1.5:
			ray_wary_t = -6.0
			ray.say("Эй! Ты чего за мной крадёшься?!")
			Game.add_suspicion(4, "")
			if Game.has("ray_wary"):
				Game.set_flag("ray_alert"); Game.mono("ray_alert")
				Game.add_trace("Рэй заметил, что Декстер следит за ним ночью", 2)
			Game.set_flag("ray_wary")

func ray_capture_prompt() -> String:
	if ray == null or not is_instance_valid(ray) or ray.lying and not (Game.ray_state().mode == "sleep"): return ""
	var d: float = ray.position.distance_to(player.position)
	if d > (21.0 if ray.lying else 15.0): return ""
	if Game.ray_state().mode in ["work"] and map_id == "carwash": return ""
	var sees: bool = ray.can_see(player.position) and not Game.ray_drugged()
	if sees and not ray.lying:
		return "E — напасть (он тебя видит)"
	return "E — укол транквилизатора"

func do_capture() -> void:
	if not Game.has("has_kit"):
		Game.mono("no_kit", true); return
	var sees: bool = ray.can_see(player.position) and not ray.lying and not Game.ray_drugged()
	if sees:
		main.open_struggle(func(ok: bool):
			if ok: _captured()
			else: _ray_escape()
			)
	else:
		_captured()

func _captured() -> void:
	AudioMan.sfx("inject")
	ray.set_lying(true)
	ray.face(0)
	Game.set_flag("ray_captured")
	Game.clear_flag("ray_alarm_now")
	if Game.has("deb_accomplice") and Game.day == 5 and map_id == "city" and player.position.x > 1250:
		Game.set_flag("deb_heard")
		Game.add_trace("Деб стояла у ворот марины в ночь, когда пропал Рэй, — и слышала возню на причале", 2)
		Game.add_mask(-6, "Деб у ворот слышала шум")
	var w := witnesses()
	for who in w:
		Game.add_suspicion(18, "Свидетель: " + who)
		Game.add_trace("%s видел, как Декстер уносил человека" % who, 3)
	if w.size() > 0:
		Game.harry(Data.HARRY.capture_public)
	if npcs.has("doakes_tail"):
		Game.add_suspicion(45, "Доакс видел захват")
		Game.add_trace("Доакс видел, как Декстер грузил что-то тяжёлое в багажник", 3)
	Game.mono("capture", true)
	main.on_captured()

func _ray_escape() -> void:
	Game.clear_flag("ray_alarm_now")
	Game.set_flag("ray_alert")
	Game.add_suspicion(25, "Рэй вырвался")
	Game.add_trace("Рэй Кастильо вырвался и видел лицо Декстера", 3)
	Game.mono("ray_alert", true)
	_rm_npc("ray")
	if map_id != "city":
		main.change_map("city", map_id if map_id != "carwash" else "carwash")

func witnesses() -> Array:
	var out := []
	for k in npcs:
		if k == "ray": continue
		var a = npcs[k]
		if k.begins_with("civ") and a.can_see(player.position, 1.3):
			out.append("Прохожий")
		elif k == "deb_marina" and a.can_see(player.position) and a.position.distance_to(player.position) < 120:
			out.append("Деб")
		elif k == "doakes_tail" and a.can_see(player.position):
			out.append("Доакс")
		elif k in ["bartender", "guest1", "guest2", "guest3", "deb"] and a.position.distance_to(player.position) < 90:
			out.append({"bartender": "Бармен", "deb": "Деб"}.get(k, "Посетитель"))
	if patrol and patrol.can_see(player.position):
		out.append("Патруль")
	return out

# ------------------------------------------------------------------ бар
func _bar_logic(delta: float) -> void:
	if map_id != "bar": return
	var in_zone := false
	for z in md.zones:
		if z.id == "ray_booth" and _in_rect(player.position, z.rect): in_zone = true
	var tried_today := Game.has("eaves_fail_d%d" % Game.day)
	if ray and is_instance_valid(ray) and Game.ray_state().mode == "booth" and not Game.has_clue("confession") and in_zone and not tried_today:
		eaves_t += delta
		main.hud.set_hold(eaves_t / 1.5, "Садишься поближе к Рэю...")
		if eaves_t > 1.0 and npcs.has("deb") and not Game.has("deb_called"):
			Game.set_flag("deb_called"); npcs.deb.say("Декс! Мы тут!")
		if eaves_t >= 1.5:
			main.hud.set_hold(-1)
			eaves_t = 0
			main.open_mg("eaves", {"wary": Game.has("ray_wary")}, func(res: Dictionary):
				Game.advance(25)
				if res.get("ok", false):
					main.open_dialog("confession", Callable())
				else:
					Game.set_flag("eaves_fail_d%d" % Game.day)
					if res.get("alert", 0.0) >= 1.0:
						Game.add_suspicion(5, "Рэй заметил, что ты пялишься")
						Game.add_trace("Рэй запомнил «парня из лаборатории», который пялился на него в «Тики»", 1)
					Game.toast("Сегодня признания не будет. Он снова придёт в «Тики» в другой вечер.")
				)
	elif eaves_t > 0:
		eaves_t = 0.0
		main.hud.set_hold(-1)

func _squatter_logic() -> void:
	if map_id != "abandoned" or not npcs.has("squatter"): return
	var s = npcs.squatter
	if s.lying and noise > 20 and s.position.distance_to(player.position) < 70:
		s.set_lying(false); s.face_toward(player.position)
		main.open_dialog("squatter", func():
			if Game.has("squatter_gone"): _rm_npc("squatter")
			)

# ------------------------------------------------------------------ взаимодействия
func _in_rect(p: Vector2, r: Array, pad := 0.0) -> bool:
	return p.x >= r[0] - pad and p.x <= r[0] + r[2] + pad and p.y >= r[1] - pad and p.y <= r[1] + r[3] + pad

func _update_target() -> void:
	cur_target = {}
	var p: Vector2 = player.position
	var cp := ray_capture_prompt()
	if cp != "":
		cur_target = {"kind": "capture", "label": cp.trim_prefix("E — ")}
	elif map_id == "carwash" and ray and is_instance_valid(ray) and Game.ray_state().mode == "work" and ray.position.distance_to(p) < 22:
		cur_target = {"kind": "npc", "id": "ray_talk", "label": "Поговорить с Рэем"}
	elif map_id == "bar" and npcs.has("deb") and npcs.deb.position.distance_to(p) < 22:
		cur_target = {"kind": "npc", "id": "deb", "label": "Подсесть к Деб"}
	elif map_id == "lab" and Game.day <= 5 and Game.minute >= 8 * 60 and Game.minute < 18 * 60 and _near_npc(p) != "":
		var who := _near_npc(p)
		cur_target = {"kind": "npc", "id": "lab_" + who, "label": "Поговорить: " + Data.NAMES.get(who, who)}
	else:
		for it in md.interacts:
			if _in_rect(p, it.rect, 4):
				cur_target = {"kind": "interact", "id": it.id, "label": it.label}; break
		if cur_target.is_empty():
			for d in md.doors:
				if _in_rect(p, d.rect, 6):
					cur_target = {"kind": "door", "id": d.id, "label": d.label, "door": d}; break
	if hold_id != "":
		main.hud.set_prompt("")
	elif not cur_target.is_empty():
		main.hud.set_prompt("E — " + cur_target.label)
	else:
		main.hud.set_prompt("")

func _near_npc(p: Vector2) -> String:
	for k in ["deb", "masuka", "laguerta", "doakes"]:
		if npcs.has(k) and npcs[k].position.distance_to(p) < 20: return k
	return ""

func _unhandled_input(event: InputEvent) -> void:
	if not active: return
	if event.is_action_pressed("interact"):
		if cur_target.is_empty():
			if main.hud.skip_mono(): get_viewport().set_input_as_handled()
			return
		get_viewport().set_input_as_handled()
		match cur_target.kind:
			"capture": do_capture()
			"npc": _talk(cur_target.id)
			"interact": _interact(cur_target.id)
			"door": _door(cur_target.door)

func _talk(id: String) -> void:
	match id:
		"ray_talk":
			if Game.has("ray_talked"):
				ray.say(["Машину мыть будешь или нет?", "Чего опять?", "Занят я."][randi() % 3]); return
			Game.set_flag("ray_talked")
			main.open_mg("probe", {}, func(res: Dictionary):
				Game.advance(30)
				for l in res.get("learn", []): Game.learn_schedule(l)
				for c in res.get("clues", []): Game.add_clue(c)
				if res.get("hint", false) and not Game.has_clue("insurance"):
					Game.mono("probe_insurance", true)
				if res.get("spooked", false):
					Game.set_flag("ray_wary")
					Game.add_suspicion(6, "Рэй насторожился")
					Game.add_trace("Рэй выгнал «копа из лаборатории» с мойки и запомнил его", 2)
				elif float(res.get("nerves", 0.0)) >= 50.0:
					Game.add_trace("Рэй видел Декстера на мойке", 1)
				)
		"deb": main.open_mg("debnight", {"ray": ray != null and is_instance_valid(ray) and not Game.has_clue("confession")}, func(res: Dictionary):
			_rm_npc("deb")
			Game.set_flag("deb_done")
			Game.advance(60)
			var lis := int(res.get("listened", 0))
			Game.add_mask(3 + float(res.get("score", 0.0)) * 3.0 - (8 if lis >= 2 else 0), "")
			if lis >= 2 and not Game.has_clue("confession"):
				Game.add_clue("confession"); Game.mono("ok_confession_deb", true)
			if res.get("intel", false):
				Game.set_flag("doakes_intel"); Game.toast("Доакс в пятницу вечером занят на складе улик.")
			if res.get("boat", false):
				Game.add_trace("Деб знает, что Декстер ночью «катался на лодке»", 1)
			)
		_:
			var who := id.trim_prefix("lab_")
			var lines := {
				"deb": ["Декс, не сейчас, я пытаюсь выглядеть занятой.", "Лагуэрта опять смотрит. Улыбайся.", "Пончик будешь? Масука опять притащил."],
				"masuka": ["Брызги, кровь, кишки — понедельник удался!", "Декстер, ты когда-нибудь думал, сколько литров в человеке? Я — постоянно.", "Если что, я тебя не видел. Я никогда никого не вижу. Кроме трупов."],
				"laguerta": ["Морган, отчёт к вечеру.", "Работайте, Морган. Улыбки — потом.", "Кастильо... Не напоминайте мне об этом деле."],
				"doakes": ["Чего уставился, лабораторная крыса?", "Я слежу за тобой, Морган.", "Улыбнись ещё раз. Давай."],
			}
			npcs[who].say(lines[who][randi() % 3], 3.0)
			if who == "doakes": Game.add_suspicion(1, "")

func _interact(id: String) -> void:
	match map_id:
		"apt":
			match id:
				"bed": main.do_sleep()
				"kit":
					if Game.has("has_kit"): Game.mono("kit_have", true)
					else:
						Game.set_flag("has_kit"); Game.mono("kit_take", true); AudioMan.sfx("plastic")
				"slides":
					if Game.has("slides_d%d" % Game.day):
						Game.mono("slides", true)
					else:
						Game.set_flag("slides_d%d" % Game.day)
						Game.add_urge(-10); Game.advance(15)
						Game.mono("slides_calm", true)
				"fridge": Game.mono("fridge", true)
				"tv": Game.mono("tv", true)
		"lab":
			match id:
				"archive": main.open_archive()
				"spatter": main.lab_task("spatter")
				"typing": main.lab_task("typing")
				"coffee": Game.toast("Кофе из автомата. На вкус как отчёт о вскрытии."); Game.advance(5)
		"carwash":
			match id:
				"ledger":
					if ray and is_instance_valid(ray): ray.say("Эй, это не для тебя!"); return
					if Game.has_clue("insurance"): Game.toast("Бухгалтерия уже изучена."); return
					_search("ledger")
				"safe": Game.toast("Сейф. Код не знаю, деньги меня не интересуют.")
		"rayhouse":
			match id:
				"closet":
					if Game.has_clue("ring"): Game.toast("В шкафу больше ничего."); return
					_search("closet")
				"trunk":
					if Game.has("has_sample"): Game.toast("Образец уже взят."); return
					_search("trunk")
				"tvray": Game.toast("Спортивный канал. Рэй ставит на «Долфинс».")
		"bar":
			match id:
				"bartender":
					if npcs.has("bartender"):
						var can: bool = Game.has("has_kit") and Game.ray_state().mode == "booth" and not Game.ray_drugged() and not Game.has("drug_fail_d%d" % Game.day)
						if can: Game.set_flag("can_drug")
						else: Game.clear_flag("can_drug")
						main.open_dialog("bartender", func():
							Game.clear_flag("can_drug")
							if Game.has("drug_try"):
								Game.clear_flag("drug_try")
								start_drug()
							)
		"abandoned":
			if id.begins_with("wrap"):
				if Game.wraps.has(id): Game.toast("Здесь уже плёнка."); return
				if not Game.has("has_kit"): Game.mono("no_kit", true); return
				if npcs.has("squatter") and npcs.squatter.lying:
					npcs.squatter.set_lying(false); _squatter_logic_force(); return
				main.open_mg("wrap", {}, func(res: Dictionary):
					if res.get("ok", false):
						_hold_done(id)
						Game.wraps[id] = float(res.get("q", 1.0))
					)
			elif id == "photos":
				if Game.has("photos_up"): Game.toast("Фото уже на стене."); return
				if not Game.has_clue("photo_elena"): Game.toast("Нужны фото жертвы. Они есть в полицейском архиве."); return
				if not Game.room_ready(): Game.toast("Сначала плёнка."); return
				Game.set_flag("photos_up"); Game.mono("photos_up", true); AudioMan.sfx("plastic"); _draw_room_state()
		"city":
			match id:
				"news":
					var t: String = Data.NEWS_GONE if Game.has("ray_dead") else Data.NEWS.get(Game.day, "")
					main.show_note(t, "newspaper")
				"payphone":
					if Game.has("called_d%d" % Game.day): Game.toast("Хватит звонков на сегодня."); return
					AudioMan.sfx("dial", -6)
					var st: Dictionary = Game.ray_state()
					var lure_ok: bool = st.mode == "sofa" and Game.minute >= 20 * 60 and not Game.has("lure_tried_d%d" % Game.day) and not Game.has("ray_alert")
					if lure_ok: Game.set_flag("can_lure")
					else: Game.clear_flag("can_lure")
					main.open_dialog("payphone", func():
						Game.clear_flag("can_lure")
						if Game.has("called_today"):
							Game.set_flag("called_d%d" % Game.day); Game.clear_flag("called_today")
						if Game.has("lure_ok"):
							Game.clear_flag("lure_ok")
							Game.set_flag("lure_tried_d%d" % Game.day)
							Game.set_flag("ray_lured", Game.day * 1440 + Game.minute)
							Game.mono("lured", true)
							Game.toast("Рэй едет к марине. Будет там минут через 20 — и пробудет около получаса.")
						if Game.has("lure_fail"):
							Game.clear_flag("lure_fail")
							Game.set_flag("lure_tried_d%d" % Game.day)
						)
				"hotdog":
					if Game.minute < 10 * 60 or Game.minute > 21 * 60: Game.toast("Тележка закрыта."); return
					AudioMan.sfx("click"); Game.advance(10)
					Game.mono_requested.emit(Data.HOTDOG[randi() % Data.HOTDOG.size()], "dexter")
				"bus", "bus2": main.open_travel(true)
				"car": main.open_travel()
				"boat":
					if Game.bags > 0 and not Game.has("bags_dumped"):
						main.start_boat()
					else:
						Game.mono("marina_first", true)

func _squatter_logic_force() -> void:
	main.open_dialog("squatter", func():
		if Game.has("squatter_gone"): _rm_npc("squatter")
		)

func _start_hold(id: String, need: float, label: String) -> void:
	hold_id = id; hold_t = 0.0; hold_need = need; hold_label = label
	if id.begins_with("wrap"): AudioMan.sfx("plastic")

func _update_hold(delta: float) -> void:
	if hold_id == "": return
	if not Input.is_action_pressed("interact"):
		hold_id = ""; main.hud.set_hold(-1); return
	hold_t += delta
	main.hud.set_hold(hold_t / hold_need, hold_label)
	if hold_t >= hold_need:
		var id := hold_id
		hold_id = ""; main.hud.set_hold(-1)
		_hold_done(id)

func _search(id: String) -> void:
	main.open_mg("search", {"mode": id}, func(res: Dictionary):
		if res.get("ok", false):
			_hold_done(id)
		else:
			Game.advance(5)
			if id == "closet" and res.get("noise", 0.0) >= 1.0:
				Game.add_suspicion(4, "Шум в доме Рэя")
				Game.add_trace("Рэй слышал возню у шкафа ночью", 1)
		)

func _hold_done(id: String) -> void:
	match id:
		"ledger":
			Game.add_clue("insurance"); Game.mono("ledger", true); Game.advance(10)
		"closet":
			Game.add_clue("ring"); Game.mono("ring_found", true); Game.advance(5)
		"trunk":
			Game.set_flag("has_sample"); Game.mono("sample_taken", true); Game.advance(8)
			Game.toast("Образец нужно проверить на анализаторе в лаборатории.")
		_:
			if id.begins_with("wrap"):
				Game.wraps[id] = true; Game.advance(8); AudioMan.sfx("plastic")
				Game.toast("Плёнка: %d/6" % Game.wrap_count())
				_draw_room_state()
				if Game.room_ready():
					Game.mono("wrap_done", true); _update_light()
					if Game.has_clue("photo_elena"): Game.toast("Можно повесить фото Элены над столом.")

# ------------------------------------------------------------------ двери
func _door(d: Dictionary) -> void:
	var to: String = d.to
	if to == "rita":
		if Game.day == 3 and Game.minute >= 19 * 60 + 15 and Game.minute < 21 * 60 + 30 and Game.has("rita_invited") and not Game.has("rita_done"):
			main.open_mg("dinner", {}, func(res: Dictionary):
				Game.set_flag("rita_done")
				Game.advance(90)
				Game.add_mask(4 + float(res.get("score", 0.0)) * 3.0, "")
				if int(res.get("creepy", 0)) >= 2:
					Game.add_trace("Дочь Риты, Астор, считает Декстера «жутким» и рассказывает об этом в школе", 1)
				if res.get("perfect", false):
					Game.set_flag("rita_alibi")
					Game.add_suspicion(-8, "")
					Game.toast("Рита — твоё алиби на вечер среды.")
				)
		elif Game.has("rita_done"):
			Game.toast("Свет в окнах. Дети уже спят.")
		else:
			Game.toast("У Риты тихо. Ужин — в среду в 19:30." if Game.has("rita_invited") else "Дом Риты. Не сейчас.")
		return
	if to == "city":
		if map_id == "bar" and d.id == "exit_back" and npcs.size() >= 0 and Game.doakes_active():
			Game.set_flag("lost_doakes"); Game.mono("doakes_lost", true)
		main.change_map("city", d.spawn)
		return
	# вход в здания из города
	if to == "bar" and not (Game.minute >= 12 * 60 or Game.minute < 3 * 60):
		Game.toast("«Тики» закрыт. Открываются в полдень."); return
	var protected_entry := false
	if to == "rayhouse":
		protected_entry = true
		if not Game.has("rh_open_d%d" % Game.day):
			_lockpick(d, 2, "rh_open_d%d" % Game.day); return
	if to == "carwash" and not Game.building_open("carwash"):
		protected_entry = true
		if not Game.has("cw_open_d%d" % Game.day):
			_lockpick(d, 1, "cw_open_d%d" % Game.day); return
	if to == "abandoned": protected_entry = true
	if protected_entry: _doakes_check(to)
	main.change_map(to, d.spawn)

func _doakes_check(to: String) -> void:
	if to == "abandoned" and Game.has("squatter_lookout") and npcs.has("doakes_tail"):
		Game.mono("lookout_whistle", true); return
	if npcs.has("doakes_tail") and npcs.doakes_tail.can_see(player.position):
		Game.add_suspicion(22, "Доакс видел, куда ты вошёл")
		Game.add_trace("Доакс видел, как Декстер ночью входил: %s" % {"rayhouse": "в дом Кастильо", "carwash": "на мойку Кастильо", "abandoned": "в заброшенный дом"}.get(to, to), 2)
		Game.set_flag("doakes_saw_any")
		Game.harry(Data.HARRY.doakes)

func _lockpick(d: Dictionary, diff: int, flag: String) -> void:
	var w := witnesses()
	var go := func():
		for who in w:
			Game.add_suspicion(10, "%s видел взлом" % who)
			Game.add_trace("%s видел, как Декстер вскрывал замок (%s)" % [who, d.label], 2)
		_doakes_check(d.to)
		main.open_lockpick(diff, func(ok: bool, loud: float):
			Game.advance(6)
			if loud > 0.6:
				Game.add_suspicion(5, "Шум у двери")
				Game.add_trace("Соседи слышали возню у двери: %s" % d.label, 1)
			if ok:
				Game.set_flag(flag)
				main.change_map(d.to, d.spawn)
			)
	if w.size() > 0:
		main.confirm("Тебя видят (%s). Всё равно вскрывать?" % ", ".join(w), go)
	else:
		go.call()

func set_active(v: bool) -> void:
	active = v
	if not v:
		main.hud.set_prompt("")
		hold_id = ""
		main.hud.set_hold(-1)

func _exit_tree() -> void:
	AudioMan.engine_near(0.0)

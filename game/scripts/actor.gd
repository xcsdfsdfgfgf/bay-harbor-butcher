extends CharacterBody2D
## Персонаж (игрок или NPC): анимация 4 направления, конус зрения, проверка видимости.

var id := ""
var sprite: Sprite2D
var dir := 0                 # 0 вниз, 1 влево, 2 вправо, 3 вверх
var anim_t := 0.0
var frame_i := 0
var lying := false
var speed := 46.0
var fov_deg := 90.0
var view_range := 70.0
var cone: Polygon2D
var show_cone := false
var cone_color := Color(1, 0.9, 0.6, 0.12)
var path: Array = []         # точки маршрута для NPC
var path_i := 0
var bubble: Label
var bubble_t := 0.0
var face_vec := Vector2.DOWN
var data := {}               # произвольные данные NPC
var idle_t := 0.0
var crouch := false
var shadow: Node2D

class Shadow extends Node2D:
	var w := 7.0
	func _draw() -> void:
		draw_set_transform(Vector2(0, 0), 0, Vector2(1.0, 0.38))
		draw_circle(Vector2.ZERO, w, Color(0, 0, 0, 0.28))
		draw_circle(Vector2.ZERO, w * 0.6, Color(0, 0, 0, 0.18))

func setup(char_name: String, actor_id := "") -> void:
	id = actor_id if actor_id != "" else char_name
	shadow = Shadow.new(); shadow.z_index = -1; shadow.position = Vector2(0, -1); add_child(shadow)
	sprite = Sprite2D.new()
	sprite.texture = load("res://assets/sprites/%s.png" % char_name)
	sprite.hframes = 4
	sprite.vframes = 5
	sprite.offset = Vector2(0, -8)
	add_child(sprite)
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new(); sh.size = Vector2(6, 3)
	cs.shape = sh; cs.position = Vector2(0, -1)
	add_child(cs)
	collision_layer = 2
	collision_mask = 1
	cone = Polygon2D.new(); cone.color = cone_color; cone.z_index = -1; cone.visible = false
	add_child(cone)
	bubble = Label.new()
	bubble.add_theme_font_size_override("font_size", 7)
	bubble.add_theme_color_override("font_color", UI.CREAM)
	bubble.add_theme_color_override("font_outline_color", UI.INK)
	bubble.add_theme_constant_override("outline_size", 3)
	bubble.position = Vector2(-60, -34); bubble.size = Vector2(120, 10)
	bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bubble.visible = false; bubble.z_index = 60
	add_child(bubble)
	_update_frame()

func say(t: String, dur := 2.5) -> void:
	bubble.text = t
	bubble.visible = true
	bubble_t = dur
	bubble.modulate.a = 0.0
	bubble.pivot_offset = Vector2(60, 5)
	bubble.scale = Vector2(0.6, 0.6)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(bubble, "modulate:a", 1.0, 0.15)
	tw.tween_property(bubble, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func set_lying(v: bool) -> void:
	lying = v
	_update_frame()

func face(d: int) -> void:
	dir = d
	face_vec = [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.UP][d]
	_update_frame()

func face_toward(p: Vector2) -> void:
	var v := p - global_position
	if v.length() < 0.5: return
	if abs(v.x) > abs(v.y):
		face(2 if v.x > 0 else 1)
	else:
		face(0 if v.y > 0 else 3)
	face_vec = v.normalized()

func walk(v: Vector2, spd: float, delta: float) -> void:
	velocity = v * spd
	move_and_slide()
	if v.length() > 0.05:
		if abs(v.x) > abs(v.y):
			dir = 2 if v.x > 0 else 1
		else:
			dir = 0 if v.y > 0 else 3
		face_vec = v.normalized()
		anim_t += delta * (spd / 46.0) * 7.0
		frame_i = int(anim_t) % 4
	else:
		frame_i = 0
		anim_t = 0.0
	_update_frame()

func _update_frame() -> void:
	if sprite == null: return
	if lying:
		sprite.frame = 0
		sprite.rotation = -PI / 2.0
		sprite.offset = Vector2(2, -6)
		if shadow: shadow.scale = Vector2(1.6, 1.0)
	else:
		sprite.rotation = 0.0
		sprite.frame = dir * 4 + frame_i
		# шаг: лёгкий подскок на кадрах 1 и 3
		var bob := -1.0 if frame_i % 2 == 1 else 0.0
		sprite.offset = Vector2(0, -8 + bob)
		if shadow: shadow.scale = Vector2(1.0 if bob == 0.0 else 0.85, 1.0)

func _process(delta: float) -> void:
	if sprite and crouch and not lying:
		sprite.scale = sprite.scale.lerp(Vector2(1.05, 0.86), delta * 12)
		sprite.modulate.a = lerpf(sprite.modulate.a, 0.82, delta * 10)
	elif sprite and not lying and frame_i == 0 and velocity.length() < 1.0:
		idle_t += delta
		sprite.scale = Vector2(1.0, 1.0 + 0.025 * sin(idle_t * 2.4 + float(get_instance_id() % 7)))
	elif sprite:
		sprite.scale = sprite.scale.lerp(Vector2.ONE, delta * 14)
	if sprite and not crouch: sprite.modulate.a = lerpf(sprite.modulate.a, 1.0, delta * 10)
	if bubble_t > 0:
		bubble_t -= delta
		if bubble_t <= 0: bubble.visible = false
	if cone.visible:
		_update_cone()

func _update_cone() -> void:
	var pts := PackedVector2Array()
	pts.append(Vector2(0, -6))
	var a0 := face_vec.angle() - deg_to_rad(fov_deg) / 2.0
	var steps := 10
	for i in steps + 1:
		var a := a0 + deg_to_rad(fov_deg) * i / steps
		var end := Vector2(cos(a), sin(a)) * view_range
		var hit := _ray(global_position + Vector2(0, -6), global_position + Vector2(0, -6) + end)
		pts.append((hit - global_position) if hit != Vector2.INF else end + Vector2(0, -6))
	cone.polygon = pts

func _ray(from: Vector2, to: Vector2) -> Vector2:
	var space := get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(from, to, 1)
	var r := space.intersect_ray(q)
	if r.is_empty(): return Vector2.INF
	return r.position

func can_see(p: Vector2, range_mult := 1.0) -> bool:
	if lying: return false
	var eye := global_position + Vector2(0, -6)
	var v := (p + Vector2(0, -6)) - eye
	var rng := view_range * range_mult * Game.diff_mult("vision")
	if v.length() > rng: return false
	if v.length() < 6: return true
	if rad_to_deg(abs(face_vec.angle_to(v))) > fov_deg / 2.0: return false
	return _ray(eye, p + Vector2(0, -6)) == Vector2.INF

func follow_path(delta: float, spd := -1.0) -> bool:
	## true, если дошёл до конца
	if path.is_empty() or path_i >= path.size():
		walk(Vector2.ZERO, 0, delta); return true
	var tgt: Vector2 = path[path_i]
	var v := tgt - global_position
	if v.length() < 2.0:
		path_i += 1
		if path_i >= path.size():
			walk(Vector2.ZERO, 0, delta); return true
		return false
	walk(v.normalized(), speed if spd < 0 else spd, delta)
	return false

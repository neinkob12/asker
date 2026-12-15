class_name Player
extends CharacterBody3D
## Spieler in Ego-Sicht: Laufen, Rennen, Springen mit weicher Landung, Treppenstufen (Bordsteine), Schlag.

signal punch_hit(target: Node3D, direction: Vector3)
signal request_enter(body: Node)

const WALK_SPEED := 4.2
const SPRINT_SPEED := 7.4
const JUMP_VELOCITY := 6.4
const EYE_HEIGHT := 1.68
const STEP_HEIGHT := 0.38
const MOUSE_SENS := 0.0022

var head: Node3D
var camera: Camera3D
var pitch := 0.0
var landing_dip := 0.0        # Federung der Kamera nach der Landung
var landing_vel := 0.0
var was_on_floor := true
var last_fall_speed := 0.0
var bob_t := 0.0
var active := true
var punch_cooldown := 0.0
var fist: MeshInstance3D
var punch_anim := 0.0
var ray: RayCast3D
var focus: String = ""        # Hinweistext für die Anzeige
var gravity := 22.0                # Spieler fällt etwas schneller als in echt (knackigerer Sprung)


func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.76
	cs.shape = cap
	cs.position.y = 0.88
	add_child(cs)
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(50.0)
	head = Node3D.new()
	head.position.y = EYE_HEIGHT
	add_child(head)
	camera = Camera3D.new()
	camera.fov = 78.0
	camera.near = 0.06
	camera.far = 900.0
	head.add_child(camera)
	camera.make_current()
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -3.2)
	ray.collision_mask = 1 | 4 | 8
	ray.collide_with_areas = false
	ray.add_exception(self)
	camera.add_child(ray)
	# Faust als einfache Ansicht vor der Kamera
	fist = MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.06
	cm.height = 0.3
	fist.mesh = cm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.75, 0.58, 0.47)
	fm.roughness = 0.7
	cm.material = fm
	fist.rotation = Vector3(deg_to_rad(90), 0, 0)
	fist.position = Vector3(0.24, -0.26, -0.45)
	fist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(fist)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_active(on: bool) -> void:
	active = on
	visible = on
	camera.current = on
	collision_layer = 2 if on else 0
	velocity = Vector3.ZERO
	set_physics_process(on)
	if on:
		camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENS)
		pitch = clampf(pitch - event.relative.y * MOUSE_SENS, deg_to_rad(-88), deg_to_rad(88))
		head.rotation.x = pitch
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	var dir_in := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := (transform.basis * Vector3(dir_in.x, 0, dir_in.y)).normalized()
	var speed := SPRINT_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	var accel := 38.0 if is_on_floor() else 8.0
	var target := wish * speed
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
		last_fall_speed = velocity.y
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY
	_try_step(Vector3(velocity.x, 0, velocity.z) * delta)
	move_and_slide()
	if is_on_floor() and not was_on_floor:
		# weiche Landung: Kamera sackt je nach Fallgeschwindigkeit ein und federt zurück
		landing_vel = clampf(last_fall_speed * 0.45, -4.5, 0.0)
	was_on_floor = is_on_floor()
	# gedämpfte Feder für die Kamerahöhe
	landing_vel += (-90.0 * landing_dip - 13.0 * landing_vel) * delta
	landing_dip += landing_vel * delta
	var moving := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and moving > 0.5:
		bob_t += delta * (moving * 1.55)
	var bob := sin(bob_t) * 0.028 * clampf(moving / SPRINT_SPEED, 0, 1)
	head.position.y = EYE_HEIGHT + landing_dip + bob
	punch_cooldown -= delta
	if Input.is_action_just_pressed("attack") and punch_cooldown <= 0.0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_punch()
	punch_anim = maxf(punch_anim - delta * 3.2, 0.0)
	var k := sin(punch_anim * PI)
	fist.position = Vector3(0.24 - 0.12 * k, -0.26 + 0.08 * k, -0.45 - 0.5 * k)
	_update_focus()
	if global_position.y < -15.0:
		global_position = Vector3(0, 2, 0)


## Kleine Stufen (Bordstein) nehmen: wenn vorn etwas Niedriges im Weg ist, ein Stück hochsetzen.
func _try_step(motion: Vector3) -> void:
	if not is_on_floor() or motion.length() < 0.0005:
		return
	var t := global_transform
	if not test_move(t, motion):
		return
	if test_move(t, Vector3(0, STEP_HEIGHT, 0)):
		return
	var up := t.translated(Vector3(0, STEP_HEIGHT, 0))
	if test_move(up, motion.normalized() * maxf(motion.length(), 0.06)):
		return
	global_position.y += STEP_HEIGHT


func _punch() -> void:
	punch_cooldown = 0.5
	punch_anim = 1.0
	# Treffer: Strahl von der Kamera, 1,7 m weit
	var space := get_world_3d().direct_space_state
	var from := camera.global_position
	var to := from + (-camera.global_transform.basis.z) * 1.9
	var q := PhysicsRayQueryParameters3D.create(from, to, 8 | 1 | 4)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		# etwas Nachsicht: Kugel um den Treffpunkt
		var sq := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.5
		sq.shape = sph
		sq.transform = Transform3D(Basis.IDENTITY, from + (-camera.global_transform.basis.z) * 1.2)
		sq.collision_mask = 8
		var res := space.intersect_shape(sq, 4)
		if res.is_empty():
			return
		hit = {"collider": res[0]["collider"]}
	var c: Object = hit["collider"]
	if c is Node3D and (c as Node).is_in_group("pedestrians"):
		var d := (-camera.global_transform.basis.z)
		d.y = 0.2
		punch_hit.emit(c, d.normalized())


func _update_focus() -> void:
	focus = ""
	if ray.is_colliding():
		var c := ray.get_collider()
		if c is StaticBody3D and (c as Node).has_meta("parked_car"):
			focus = "E  Auto nehmen"
		elif c is Node and (c as Node).is_in_group("vehicles"):
			focus = "E  Einsteigen"


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("interact") and ray.is_colliding():
		var c := ray.get_collider()
		if c is Node and ((c as Node).has_meta("parked_car") or (c as Node).is_in_group("vehicles")):
			request_enter.emit(c)
			get_viewport().set_input_as_handled()
	if event.is_action_pressed("reset_player"):
		velocity = Vector3.ZERO

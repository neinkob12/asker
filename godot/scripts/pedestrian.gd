class_name Pedestrian
extends CharacterBody3D
## Passant: läuft über die Wegfindung (NavigationAgent3D) auf den Gehwegen, bleibt stehen, wird geschlagen und fällt als Ragdoll.
## Skelett und Animationen: Mannequin der Universal Animation Library. Zustände: WANDER, PAUSE, RAGDOLL, GETUP, KO, FLEE.

enum State { WANDER, PAUSE, RAGDOLL, GETUP, KO, FLEE }

const WALK_SPEED := 1.45
const FLEE_SPEED := 4.2

var state := State.PAUSE
var model: Node3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var anim_tree: AnimationTree
var agent: NavigationAgent3D
var ragdoll: PhysicalBoneSimulator3D
var blend: PoseBlend
var pause_time := 1.0
var state_time := 0.0
var wander_time := 0.0
var rng := RandomNumberGenerator.new()
var speed_now := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var hips_bone := -1
var ragdoll_rest_time := 0.0
var look_yaw := 0.0
var home_map: RID
var flee_from := Vector3.ZERO
var knocked_out := false


func setup(seed_value: int) -> void:
	rng.seed = seed_value
	add_to_group("pedestrians")
	collision_layer = 8
	collision_mask = 1
	floor_snap_length = 0.4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.72
	cs.shape = cap
	cs.position.y = 0.86
	add_child(cs)
	model = PersonModel.instance(seed_value)
	var s := rng.randf_range(0.93, 1.07)
	model.scale = Vector3(s, s, s)
	add_child(model)
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	anim_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	hips_bone = skeleton.find_bone("DEF-hips")
	_build_tree()
	ragdoll = Ragdoll.build(skeleton)
	blend = PoseBlend.new()
	blend.name = "PoseBlend"
	skeleton.add_child(blend)
	agent = NavigationAgent3D.new()
	agent.radius = 0.4
	agent.path_desired_distance = 0.5
	agent.target_desired_distance = 0.8
	agent.path_max_distance = 3.0
	agent.avoidance_enabled = false
	add_child(agent)
	look_yaw = rng.randf() * TAU
	rotation.y = look_yaw
	pause_time = rng.randf_range(0.1, 3.0)
	# Animationen zeitversetzt starten
	anim_tree.set("parameters/Speed/scale", 1.0)


func _build_tree() -> void:
	anim_tree = AnimationTree.new()
	anim_tree.name = "AnimationTree"
	add_child(anim_tree)
	var bt := AnimationNodeBlendTree.new()
	var n_idle := AnimationNodeAnimation.new()
	n_idle.animation = &"Idle"
	var n_walk := AnimationNodeAnimation.new()
	n_walk.animation = &"Walk"
	var n_jog := AnimationNodeAnimation.new()
	n_jog.animation = &"Jog_Fwd"
	bt.add_node(&"Idle", n_idle)
	bt.add_node(&"Walk", n_walk)
	bt.add_node(&"Jog", n_jog)
	var b1 := AnimationNodeBlend2.new()
	var b2 := AnimationNodeBlend2.new()
	bt.add_node(&"WalkBlend", b1)
	bt.add_node(&"JogBlend", b2)
	var sp := AnimationNodeTimeScale.new()
	bt.add_node(&"Speed", sp)
	bt.connect_node(&"WalkBlend", 0, &"Idle")
	bt.connect_node(&"WalkBlend", 1, &"Walk")
	bt.connect_node(&"JogBlend", 0, &"WalkBlend")
	bt.connect_node(&"JogBlend", 1, &"Jog")
	bt.connect_node(&"Speed", 0, &"JogBlend")
	bt.connect_node(&"output", 0, &"Speed")
	anim_tree.tree_root = bt
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true


func _set_move_anim(speed: float) -> void:
	# 0 = steht, 1 = Gehen bei WALK_SPEED, darüber Joggen
	var walk_amt := clampf(speed / WALK_SPEED, 0.0, 1.0)
	var jog_amt := clampf((speed - WALK_SPEED) / (FLEE_SPEED - WALK_SPEED), 0.0, 1.0)
	anim_tree.set("parameters/WalkBlend/blend_amount", walk_amt)
	anim_tree.set("parameters/JogBlend/blend_amount", jog_amt)
	var scale := 1.0
	if speed > 0.1:
		scale = clampf(speed / (lerpf(WALK_SPEED, 3.6, jog_amt)), 0.6, 1.4)
	anim_tree.set("parameters/Speed/scale", scale)


func _physics_process(delta: float) -> void:
	state_time += delta
	match state:
		State.PAUSE:
			_do_pause(delta)
		State.WANDER:
			_do_move(delta, WALK_SPEED)
		State.FLEE:
			_do_move(delta, FLEE_SPEED)
		State.RAGDOLL:
			_do_ragdoll(delta)
		State.GETUP:
			_do_getup(delta)
		State.KO:
			if state_time > 14.0:
				_fade_and_respawn()


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.5


func _do_pause(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 8 * delta)
	velocity.z = move_toward(velocity.z, 0, 8 * delta)
	_apply_gravity(delta)
	move_and_slide()
	speed_now = move_toward(speed_now, 0.0, 4.0 * delta)
	_set_move_anim(speed_now)
	pause_time -= delta
	if pause_time <= 0.0:
		_pick_target(rng.randf_range(15.0, 45.0))
		state = State.WANDER
		state_time = 0.0
		wander_time = 0.0


func _pick_target(dist: float) -> void:
	var map := get_world_3d().navigation_map
	var angle := rng.randf() * TAU
	var wanted := global_position + Vector3(cos(angle), 0, sin(angle)) * dist
	if state == State.FLEE and flee_from != Vector3.ZERO:
		var away := (global_position - flee_from)
		away.y = 0
		wanted = global_position + away.normalized().rotated(Vector3.UP, rng.randf_range(-0.5, 0.5)) * dist
	var p := NavigationServer3D.map_get_closest_point(map, wanted)
	agent.target_position = p


func _do_move(delta: float, speed: float) -> void:
	wander_time += delta
	if agent.is_navigation_finished() or wander_time > 40.0:
		state = State.PAUSE
		pause_time = rng.randf_range(1.5, 6.0)
		return
	var next := agent.get_next_path_position()
	var to := next - global_position
	to.y = 0
	var dir := to.normalized() if to.length() > 0.05 else Vector3.ZERO
	var target_vel := dir * speed
	velocity.x = move_toward(velocity.x, target_vel.x, 6.0 * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, 6.0 * delta)
	_apply_gravity(delta)
	move_and_slide()
	var flat := Vector2(velocity.x, velocity.z)
	speed_now = flat.length()
	if flat.length() > 0.2:
		var want := atan2(-flat.x, -flat.y)
		# Die Modelle schauen nach +Z (glTF), daher wird um 180° gedreht
		look_yaw = lerp_angle(look_yaw, want + PI, clampf(delta * 8.0, 0, 1))
		model.rotation.y = look_yaw - rotation.y
	_set_move_anim(speed_now)


## Schlag vom Spieler: fällt als Ragdoll, `direction` gibt die Wucht vor.
func hit(direction: Vector3) -> void:
	if state == State.RAGDOLL or state == State.KO:
		return
	start_ragdoll(direction * 3.2 + Vector3(0, 1.0, 0))


func start_ragdoll(impulse_velocity: Vector3) -> void:
	state = State.RAGDOLL
	state_time = 0.0
	ragdoll_rest_time = 0.0
	anim_tree.active = false
	collision_layer = 0
	set_physics_process(true)
	# Das Modell so lassen, wie es steht, Körper starten
	ragdoll.physical_bones_start_simulation()
	for c in ragdoll.get_children():
		var pb := c as PhysicalBone3D
		if pb:
			pb.linear_velocity = impulse_velocity
			pb.angular_velocity = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))


func _pb(bone: String) -> PhysicalBone3D:
	return ragdoll.get_node_or_null("Physical Bone " + bone) as PhysicalBone3D


## Hüfte in Weltkoordinaten; während der Simulation zählt der Physik-Körper.
func _hips_world() -> Vector3:
	var pb := _pb("DEF-hips")
	if pb and state == State.RAGDOLL:
		return pb.global_position
	return skeleton.global_transform * skeleton.get_bone_global_pose(hips_bone).origin


func _do_ragdoll(delta: float) -> void:
	# Ruhe erkennen: Hüfte bewegt sich kaum
	var pb := ragdoll.get_node_or_null("Physical Bone DEF-hips") as PhysicalBone3D
	var speed := pb.linear_velocity.length() if pb else 0.0
	if state_time > 1.2 and speed < 0.25:
		ragdoll_rest_time += delta
	else:
		ragdoll_rest_time = 0.0
	if (ragdoll_rest_time > 2.5 and state_time > 3.0) or state_time > 9.0:
		# 65 % stehen wieder auf, die anderen bleiben liegen (K.O.)
		if rng.randf() < 0.65:
			_begin_getup()
		else:
			state = State.KO
			state_time = 0.0
			knocked_out = true


func _begin_getup() -> void:
	# Pose im Weltraum festhalten, Körper stoppen, Wurzel unter die Hüfte setzen
	var world_pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		world_pose.append(skeleton.global_transform * skeleton.get_bone_global_pose(i))
	var hips := _hips_world()
	var head_idx := skeleton.find_bone("DEF-head")
	var head_w: Vector3 = world_pose[head_idx].origin
	var head_pb := _pb("DEF-head")
	if head_pb:
		head_w = head_pb.global_position
	ragdoll.physical_bones_stop_simulation()
	var dir := head_w - hips
	dir.y = 0
	var yaw := look_yaw
	if dir.length() > 0.1:
		yaw = atan2(-dir.x, -dir.z) + PI
	global_position = Vector3(hips.x, _ground_y(hips), hips.z)
	rotation.y = 0
	look_yaw = yaw
	model.rotation.y = yaw
	var inv := skeleton.global_transform.affine_inverse()
	blend.snapshot.clear()
	for i in world_pose.size():
		blend.snapshot.append(inv * world_pose[i])
	blend.amount = 1.0
	collision_layer = 8
	anim_tree.active = true
	_set_move_anim(0.0)
	state = State.GETUP
	state_time = 0.0
	speed_now = 0.0


func _ground_y(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.5, 0), p + Vector3(0, -3, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else p.y


func _do_getup(delta: float) -> void:
	_apply_gravity(delta)
	velocity.x = 0
	velocity.z = 0
	move_and_slide()
	blend.amount = clampf(1.0 - state_time / 1.1, 0.0, 1.0)
	blend.amount = blend.amount * blend.amount * (3.0 - 2.0 * blend.amount)
	if state_time >= 1.1:
		blend.amount = 0.0
		blend.snapshot.clear()
		# Verärgert weglaufen
		flee_from = global_position + Vector3(0, 0, 0)
		state = State.PAUSE
		pause_time = rng.randf_range(0.5, 1.5)


func _fade_and_respawn() -> void:
	# Wer liegen bleibt, ist nach einer Weile weg: an anderer Stelle steht eine neue Person
	ragdoll.physical_bones_stop_simulation()
	blend.snapshot.clear()
	blend.amount = 0.0
	var map := get_world_3d().navigation_map
	var p := NavigationServer3D.map_get_random_point(map, 1, true)
	global_position = p
	collision_layer = 8
	anim_tree.active = true
	state = State.PAUSE
	pause_time = 1.0
	knocked_out = false

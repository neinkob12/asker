class_name Pedestrian
extends CharacterBody3D
## Passant: läuft über die Wegfindung (NavigationAgent3D) auf den Gehwegen, bleibt stehen, wird geschlagen und fällt als Ragdoll.
## Skelett und Animationen: Mannequin der Universal Animation Library. Zustände: WANDER, PAUSE, RAGDOLL, GETUP, KO, FLEE.

signal arrived                      # ORDER-Ziel erreicht
signal provoked(attacker_pos: Vector3)   # geschlagen worden (für Polizisten)
signal retired                      # K.O. und weg (Kunden, Polizisten)

enum State { WANDER, PAUSE, RAGDOLL, GETUP, KO, FLEE, STAND, ORDER, FIGHT }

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
var role := "civil"                 # civil, customer, officer, dealer
var health := Balance.PED_HEALTH
var temper := "flee"                # fight, flee, gawk (fest aus dem Seed)
var act_node: AnimationNodeAnimation
var phone: PhonePose
var phone_prop: BoneAttachment3D
var phone_mode := false             # steht mit Handy in der Hand
var stand_yaw := 0.0
var stand_timer := 0.0
var watch_player := false           # schaut dem Spieler nach
var order_target := Vector3.ZERO
var order_speed := WALK_SPEED
var fight_cd := 0.0
var fight_time := 0.0
var fight_hit_pending := -1.0
var path_timer := 0.0
var player_ref: Node3D
var gawk_left := 0.0
var flee_left := 0.0
var can_get_up_always := false


func setup(seed_value: int, outfit: Dictionary = {}, new_role := "civil") -> void:
	rng.seed = seed_value
	role = new_role
	var tr := rng.randf()
	temper = "fight" if tr < Balance.TEMPER_FIGHT else ("flee" if tr < Balance.TEMPER_FIGHT + Balance.TEMPER_FLEE else "gawk")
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
	if not outfit.is_empty():
		var mi := model.find_child("Mannequin", true, false) as MeshInstance3D
		var mat := mi.get_surface_override_material(0) as ShaderMaterial
		for k in outfit:
			mat.set_shader_parameter(k, outfit[k])
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	anim_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	hips_bone = skeleton.find_bone("DEF-hips")
	_build_tree()
	ragdoll = Ragdoll.build(skeleton)
	blend = PoseBlend.new()
	blend.name = "PoseBlend"
	skeleton.add_child(blend)
	phone = PhonePose.new()
	phone.name = "PhonePose"
	skeleton.add_child(phone)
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
	# Handy in der rechten Hand (nur sichtbar, wenn die Figur darauf schaut)
	phone_prop = BoneAttachment3D.new()
	phone_prop.bone_name = "DEF-hand.R"
	skeleton.add_child(phone_prop)
	var pm := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.014, 0.14)
	pm.mesh = bm
	var phm := StandardMaterial3D.new()
	phm.albedo_color = Color(0.05, 0.06, 0.08)
	phm.emission_enabled = true
	phm.emission = Color(0.4, 0.62, 1.0)
	phm.emission_energy_multiplier = 0.9
	pm.material_override = phm
	pm.position = Vector3(0, 0.05, 0.06)
	phone_prop.add_child(pm)
	phone_prop.visible = false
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
	act_node = AnimationNodeAnimation.new()
	act_node.animation = &"Punch_Jab"
	bt.add_node(&"ActAnim", act_node)
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.08
	shot.fadeout_time = 0.2
	bt.add_node(&"Act", shot)
	bt.connect_node(&"Act", 0, &"Speed")
	bt.connect_node(&"Act", 1, &"ActAnim")
	bt.connect_node(&"output", 0, &"Act")
	anim_tree.tree_root = bt
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true


## Einmal-Animation über die Gehbewegung legen (Schlag, Treffer, Übergabe). Gibt die Länge zurück.
func play_action(anim: StringName) -> float:
	if anim_tree == null or not anim_tree.active or not anim_player.has_animation(anim):
		return 0.0
	act_node.animation = anim
	anim_tree.set("parameters/Act/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return anim_player.get_animation(anim).length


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
			if state_time > (6.0 if role != "civil" else 14.0):
				_fade_and_respawn()
		State.STAND:
			_do_stand(delta)
		State.ORDER:
			_do_order(delta)
		State.FIGHT:
			_do_fight(delta)
	if phone != null:
		var want := 1.0 if (phone_mode and state == State.STAND) else 0.0
		phone.amount = move_toward(phone.amount, want, delta * 3.0)
		if phone_prop != null:
			phone_prop.visible = phone.amount > 0.2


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
	if state == State.FLEE:
		flee_left -= delta
	if agent.is_navigation_finished() or wander_time > 40.0 or (state == State.FLEE and flee_left <= 0.0):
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


## Schlag, der immer umwirft (Prüfskripte, harte Treffer).
func hit(direction: Vector3) -> void:
	take_hit(direction, 999.0, global_position - direction)


## Schlag vom Spieler: Schaden, kurzes Zucken, dann je nach Charakter zurückschlagen, fliehen oder gaffen.
## Bei Gesundheit 0 fällt die Figur als Ragdoll, `direction` gibt die Wucht vor.
func take_hit(direction: Vector3, damage: float, attacker_pos: Vector3) -> void:
	if state == State.RAGDOLL or state == State.KO:
		return
	health -= damage
	Sfx.play_at("hit", global_position + Vector3(0, 1.2, 0), -3.0)
	provoked.emit(attacker_pos)
	if health <= 0.0:
		start_ragdoll(direction * 3.2 + Vector3(0, 1.0, 0))
		return
	play_action(&"Hit_Chest")
	flee_from = attacker_pos
	phone_mode = false
	match role:
		"officer", "dealer":
			return
		"customer":
			_begin_flee()
		_:
			match temper:
				"fight":
					state = State.FIGHT
					state_time = 0.0
					fight_time = 0.0
					fight_cd = 0.6
				"flee":
					_begin_flee()
				_:
					_begin_gawk()


func _begin_flee() -> void:
	state = State.FLEE
	state_time = 0.0
	wander_time = 0.0
	flee_left = Balance.FLEE_TIME
	_pick_target(rng.randf_range(25.0, 45.0))


func _begin_gawk() -> void:
	state = State.STAND
	state_time = 0.0
	gawk_left = Balance.GAWK_TIME
	watch_player = true
	phone_mode = false


func _player() -> Node3D:
	if player_ref == null or not is_instance_valid(player_ref):
		player_ref = get_tree().get_first_node_in_group("player") as Node3D
	return player_ref


func _face(yaw: float, delta: float, rate := 8.0) -> void:
	look_yaw = lerp_angle(look_yaw, yaw, clampf(delta * rate, 0, 1))
	model.rotation.y = look_yaw - rotation.y


## Yaw (Modell zeigt nach +Z) zu einem Weltpunkt hin.
func yaw_to(p: Vector3) -> float:
	var d := p - global_position
	return atan2(-d.x, -d.z) + PI


func can_talk() -> bool:
	return role == "customer" and state == State.STAND and not watch_player


## Gehe zu `p` mit `speed`; beim Ziel kommt `arrived` und die Figur steht.
func go_to(p: Vector3, speed := WALK_SPEED) -> void:
	order_target = p
	order_speed = speed
	agent.target_position = p
	state = State.ORDER
	state_time = 0.0
	wander_time = 0.0


## Stehen bleiben und herumschauen (oder aufs Handy).
func stand_still(with_phone := false) -> void:
	state = State.STAND
	state_time = 0.0
	phone_mode = with_phone
	watch_player = false
	stand_timer = rng.randf_range(2.0, 4.0)
	stand_yaw = look_yaw


func _do_stand(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 10 * delta)
	velocity.z = move_toward(velocity.z, 0, 10 * delta)
	_apply_gravity(delta)
	move_and_slide()
	speed_now = move_toward(speed_now, 0.0, 6.0 * delta)
	_set_move_anim(speed_now)
	var pl := _player()
	if watch_player and pl != null:
		_face(yaw_to(pl.global_position), delta, 6.0)
		if role == "civil" or role == "customer":
			gawk_left -= delta
			if gawk_left <= 0.0:
				watch_player = false
				if role == "civil":
					state = State.PAUSE
					pause_time = rng.randf_range(0.5, 2.0)
		return
	stand_timer -= delta
	if stand_timer <= 0.0:
		# abwechselnd Handy und Umschauen; wer den Spieler in der Nähe hat, schaut gern zu ihm
		stand_timer = rng.randf_range(3.0, 6.5)
		phone_mode = not phone_mode and role == "customer"
		if not phone_mode:
			if pl != null and global_position.distance_to(pl.global_position) < 14.0 and rng.randf() < 0.45:
				stand_yaw = yaw_to(pl.global_position) + rng.randf_range(-0.25, 0.25)
			else:
				stand_yaw = look_yaw + rng.randf_range(-1.6, 1.6)
	_face(stand_yaw, delta, 2.2)


func _do_order(delta: float) -> void:
	path_timer -= delta
	var next := agent.get_next_path_position()
	var to := next - global_position
	to.y = 0
	var done := agent.is_navigation_finished() or Vector2(global_position.x - order_target.x, global_position.z - order_target.z).length() < 0.8
	if done:
		state = State.STAND
		stand_timer = rng.randf_range(1.0, 3.0)
		stand_yaw = look_yaw
		arrived.emit()
		return
	var dir := to.normalized() if to.length() > 0.05 else Vector3.ZERO
	var tv := dir * order_speed
	velocity.x = move_toward(velocity.x, tv.x, 9.0 * delta)
	velocity.z = move_toward(velocity.z, tv.z, 9.0 * delta)
	_apply_gravity(delta)
	move_and_slide()
	var flat := Vector2(velocity.x, velocity.z)
	speed_now = flat.length()
	if flat.length() > 0.2:
		_face(atan2(-flat.x, -flat.y) + PI, delta, 8.0)
	_set_move_anim(speed_now)


func _do_fight(delta: float) -> void:
	var pl := _player()
	fight_time += delta
	fight_cd -= delta
	if pl == null or fight_time > 22.0 or GameState.down:
		state = State.PAUSE
		pause_time = 2.0
		return
	var to := pl.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	path_timer -= delta
	var moving := dist > Balance.PED_PUNCH_REACH * 0.8
	if moving:
		if path_timer <= 0.0:
			path_timer = 0.3
			agent.target_position = pl.global_position
		var next := agent.get_next_path_position()
		var d2 := next - global_position
		d2.y = 0
		var tv := d2.normalized() * 3.4 if d2.length() > 0.05 else Vector3.ZERO
		velocity.x = move_toward(velocity.x, tv.x, 10.0 * delta)
		velocity.z = move_toward(velocity.z, tv.z, 10.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, 12 * delta)
		velocity.z = move_toward(velocity.z, 0, 12 * delta)
	_apply_gravity(delta)
	move_and_slide()
	speed_now = Vector2(velocity.x, velocity.z).length()
	_face(yaw_to(pl.global_position), delta, 10.0)
	_set_move_anim(speed_now)
	if fight_hit_pending >= 0.0:
		fight_hit_pending -= delta
		if fight_hit_pending < 0.0:
			if dist < Balance.PED_PUNCH_REACH + 0.4 and pl.has_method("take_damage"):
				pl.take_damage(Balance.PED_PUNCH_DAMAGE, global_position)
			fight_hit_pending = -1.0
	elif not moving and fight_cd <= 0.0:
		fight_cd = Balance.PED_PUNCH_COOLDOWN
		play_action(&"Punch_Jab")
		Sfx.play_at("punch", global_position + Vector3(0, 1.3, 0), -6.0)
		fight_hit_pending = 0.32


func start_ragdoll(impulse_velocity: Vector3) -> void:
	phone_mode = false
	phone.amount = 0.0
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
		# 65 % stehen wieder auf, die anderen bleiben liegen (K.O.); Polizisten stehen immer auf
		if can_get_up_always or rng.randf() < 0.65:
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
		health = Balance.PED_HEALTH * 0.6
		state = State.PAUSE
		pause_time = rng.randf_range(0.5, 1.5)
		if role == "customer" or temper == "flee":
			_begin_flee()
		elif role == "officer":
			stand_still()


func _fade_and_respawn() -> void:
	if role != "civil":
		retired.emit()
		queue_free()
		return
	health = Balance.PED_HEALTH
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

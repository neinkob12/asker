class_name Pedestrian
extends CharacterBody3D
## Passant: läuft über die Wegfindung (NavigationAgent3D) auf den Gehwegen, bleibt stehen, wird geschlagen und fällt als Ragdoll.
## Skelett und Animationen: Universal Animation Library (Quaternius), der Körper darüber kommt aus PersonModel. Zustände: WANDER, PAUSE, RAGDOLL, GETUP, KO, FLEE.

signal arrived                      # ORDER-Ziel erreicht
signal provoked(attacker_pos: Vector3)   # geschlagen worden (für Polizisten)
signal retired                      # K.O. und weg (Kunden, Polizisten)

enum State { WANDER, PAUSE, RAGDOLL, GETUP, KO, FLEE, STAND, ORDER, FIGHT, STAGGER }

const WALK_SPEED := 1.3
const BLOWN_SPEED := 14.0               # darüber ist die Physik außer Kontrolle
const RAGDOLL_MAX_TIME := 3.0           # spätestens dann ist Ruhe (Pose wird festgehalten)
const STAGGER_TIME := 0.22              # so lange taumelt die Figur, bevor sie fällt
const GETUP_BLEND_IN := 0.3
const GETUP_BLEND_OUT := 0.3
const FLEE_SPEED := 4.6
## Tempo, bei dem die Füße in den Animationen am Boden stehen bleiben (gemessen mit tools/check_gait.gd)
const ANIM_WALK_SPEED := 0.85
const ANIM_JOG_SPEED := 5.0
const MAX_TURN_RATE := 7.0              # rad/s beim Gehen
const LOOK_RANGE := 9.0                 # so nah muss der Spieler sein, damit jemand ihn ansieht
const LOOK_MAX_YAW := deg_to_rad(75.0)
const LOOK_MAX_PITCH := deg_to_rad(28.0)

var state := State.PAUSE
var model: Node3D
var look: Dictionary
var look_pose: LookPose
var curious := true                     # schaut den Spieler an, wenn er nah ist
var walk_factor := 1.0                  # persönliches Gehtempo
var idle_var := 0.0                     # Mischung Idle / Idle_Talking
var idle_var_target := 0.0
var idle_var_timer := 3.0
var glance_timer := 2.0
var glance_yaw := 0.0
var glance_pitch := 0.0
var look_w := 0.0
var look_yaw_cur := 0.0
var look_pitch_cur := 0.0
var safe_velocity := Vector3.ZERO
var has_safe := false
var anim_acc := 0.0
var lod_tick := 0
var lod_every := 1
var lod_timer := 0.0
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
var _step_last_pos := Vector3.ZERO
var _step_dist := 0.0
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
var hit_dir := Vector3.BACK
var stagger_vel := Vector3.ZERO
var prev_pose := {}
var prev_dt := 0.016
var pose_keys := {}
var settling := false
var settle_time := 0.0
var getup_face_up := true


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
	look = PersonLook.roll(seed_value, role)
	model = PersonModel.instance(look)
	var s: float = look["scale"]
	model.scale = Vector3(s, s, s)
	walk_factor = rng.randf_range(0.82, 1.08) * (0.85 if look["old"] else 1.0)
	curious = rng.randf() < 0.7 or role != "civil"
	add_child(model)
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
	look_pose = LookPose.new()
	look_pose.name = "LookPose"
	skeleton.add_child(look_pose)
	agent = NavigationAgent3D.new()
	agent.radius = 0.4
	agent.path_desired_distance = 0.5
	agent.target_desired_distance = 0.8
	agent.path_max_distance = 3.0
	agent.avoidance_enabled = true
	agent.radius = 0.38
	agent.neighbor_distance = 5.0
	agent.max_neighbors = 6
	agent.time_horizon_agents = 1.4
	agent.time_horizon_obstacles = 0.8
	agent.avoidance_priority = rng.randf_range(0.2, 1.0)
	agent.max_speed = FLEE_SPEED * 1.5
	agent.velocity_computed.connect(func(v: Vector3) -> void:
		safe_velocity = v
		has_safe = true)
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
	# Animationen zeitversetzt starten; Rechnen von Hand (je nach Abstand seltener, siehe _update_lod)
	anim_tree.set("parameters/Speed/scale", 1.0)
	anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim_tree.advance(rng.randf() * 2.0)
	idle_var_timer = rng.randf_range(2.0, 7.0)
	glance_timer = rng.randf_range(0.5, 3.0)


func _build_tree() -> void:
	anim_tree = AnimationTree.new()
	anim_tree.name = "AnimationTree"
	add_child(anim_tree)
	var bt := AnimationNodeBlendTree.new()
	var n_idle := AnimationNodeAnimation.new()
	n_idle.animation = &"Idle"
	var n_talk := AnimationNodeAnimation.new()
	n_talk.animation = &"Idle_Talking"
	bt.add_node(&"Talk", n_talk)
	var iv := AnimationNodeBlend2.new()
	bt.add_node(&"IdleVar", iv)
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
	bt.connect_node(&"IdleVar", 0, &"Idle")
	bt.connect_node(&"IdleVar", 1, &"Talk")
	bt.connect_node(&"WalkBlend", 0, &"IdleVar")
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
	# Mischung Stehen -> Gehen -> Joggen; die Abspielgeschwindigkeit folgt dem echten Tempo, damit die Füße nicht rutschen
	var walk_amt := smoothstep(0.05, 0.5, speed)
	var jog_amt := smoothstep(1.7, 3.4, speed)
	anim_tree.set("parameters/WalkBlend/blend_amount", walk_amt)
	anim_tree.set("parameters/JogBlend/blend_amount", jog_amt)
	var scale := 1.0
	if speed > 0.05:
		var walk_scale := minf(speed / ANIM_WALK_SPEED, 1.75)
		var jog_scale := speed / ANIM_JOG_SPEED
		scale = lerpf(walk_scale, jog_scale, jog_amt)
		scale = lerpf(1.0, scale, walk_amt)
	anim_tree.set("parameters/Speed/scale", clampf(scale, 0.4, 1.9))


## Schrittgeräusch nach zurückgelegter Strecke (Gehen etwa 0,6 m je Schritt, Joggen bis 1,3 m), räumlich und leise.
func _footsteps() -> void:
	var moved := global_position - _step_last_pos
	_step_last_pos = global_position
	moved.y = 0.0
	var on_foot := state != State.RAGDOLL and state != State.KO and state != State.STAGGER
	if not on_foot or moved.length() > 1.0 or speed_now < 0.3:
		return
	_step_dist += moved.length()
	if _step_dist >= lerpf(0.6, 1.3, smoothstep(0.8, 3.5, speed_now)):
		_step_dist = 0.0
		Sfx.npc_step(global_position, speed_now)


## Weich drehen, höchstens `rate` rad/s.
func _turn_to(yaw: float, delta: float, rate := MAX_TURN_RATE) -> void:
	var diff := wrapf(yaw - look_yaw, -PI, PI)
	var step := clampf(diff * clampf(delta * 9.0, 0.0, 1.0), -rate * delta, rate * delta)
	look_yaw += step
	model.rotation.y = look_yaw - rotation.y


func _physics_process(delta: float) -> void:
	state_time += delta
	_footsteps()
	match state:
		State.PAUSE:
			_do_pause(delta)
		State.WANDER:
			_do_move(delta, WALK_SPEED)
		State.FLEE:
			_do_move(delta, FLEE_SPEED)
		State.STAGGER:
			_do_stagger(delta)
		State.RAGDOLL:
			_do_ragdoll(delta)
		State.GETUP:
			_do_getup(delta)
		State.KO:
			if settling:
				settle_time += delta
				blend.amount = 1.0 - PoseLib.smooth01(settle_time / 0.5)
				if settle_time >= 0.5:
					blend.amount = 0.0
					blend.snapshot.clear()
					settling = false
			if state_time > (6.0 if role != "civil" else 14.0):
				_fade_and_respawn()
		State.STAND:
			_do_stand(delta)
		State.ORDER:
			_do_order(delta)
		State.FIGHT:
			_do_fight(delta)
	_update_look(delta)
	_update_lod(delta)
	if phone != null:
		var want := 1.0 if (phone_mode and state == State.STAND) else 0.0
		phone.amount = move_toward(phone.amount, want, delta * 3.0)
		if phone_prop != null:
			phone_prop.visible = phone.amount > 0.2


## Wunschgeschwindigkeit an die Ausweich-Rechnung geben; zurück kommt die Geschwindigkeit, die niemanden anrempelt.
func _avoid(desired: Vector3) -> Vector3:
	agent.max_speed = maxf(desired.length() * 1.3, 0.5)
	agent.velocity = desired
	if not has_safe:
		return desired
	return Vector3(safe_velocity.x, 0.0, safe_velocity.z)


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.5


func _do_pause(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 5 * delta)
	velocity.z = move_toward(velocity.z, 0, 5 * delta)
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
	var sp := speed * (walk_factor if state == State.WANDER else 1.0)
	var target_vel := _avoid(dir * sp)
	velocity.x = move_toward(velocity.x, target_vel.x, 5.0 * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, 5.0 * delta)
	_apply_gravity(delta)
	move_and_slide()
	var flat := Vector2(velocity.x, velocity.z)
	speed_now = flat.length()
	if flat.length() > 0.2:
		# Die Modelle schauen nach +Z (glTF), daher wird um 180° gedreht
		_turn_to(atan2(-flat.x, -flat.y) + PI, delta)
	_set_move_anim(speed_now)


## Schlag, der immer umwirft (Prüfskripte, harte Treffer).
func hit(direction: Vector3) -> void:
	take_hit(direction, 999.0, global_position - direction)


## Schlag vom Spieler: Schaden, kurzes Zucken, dann je nach Charakter zurückschlagen, fliehen oder gaffen.
## Bei Gesundheit 0 fällt die Figur als Ragdoll, `direction` gibt die Wucht vor.
func take_hit(direction: Vector3, damage: float, attacker_pos: Vector3) -> void:
	if state == State.RAGDOLL or state == State.KO or state == State.STAGGER or state == State.GETUP:
		return
	health -= damage
	Sfx.play_at("hit", global_position + Vector3(0, 1.2, 0), -3.0)
	provoked.emit(attacker_pos)
	if health <= 0.0:
		_begin_stagger(direction)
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
	_turn_to(yaw, delta, rate * 0.8)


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
	var tv := _avoid(dir * order_speed)
	velocity.x = move_toward(velocity.x, tv.x, 6.0 * delta)
	velocity.z = move_toward(velocity.z, tv.z, 6.0 * delta)
	_apply_gravity(delta)
	move_and_slide()
	var flat := Vector2(velocity.x, velocity.z)
	speed_now = flat.length()
	if flat.length() > 0.2:
		_turn_to(atan2(-flat.x, -flat.y) + PI, delta)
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
		var tv := d2.normalized() * 3.9 if d2.length() > 0.05 else Vector3.ZERO
		velocity.x = move_toward(velocity.x, tv.x, 8.0 * delta)
		velocity.z = move_toward(velocity.z, tv.z, 8.0 * delta)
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


## Blick: der Spieler, wenn er nah ist und vorn; sonst gelegentlich ein Blick umher. Dazu die Idle-Variante.
func _update_look(delta: float) -> void:
	if look_pose == null:
		return
	var active_anim := state not in [State.RAGDOLL, State.GETUP, State.KO, State.STAGGER]
	var want_w := 0.0
	var want_yaw := 0.0
	var want_pitch := 0.0
	if active_anim:
		var pl := _player()
		var target_known := false
		if pl != null and (curious or watch_player):
			var eye := global_position + Vector3(0, 1.62, 0)
			var pe := pl.global_position + Vector3(0, 1.6, 0)
			var d := pe - eye
			var flat := Vector2(d.x, d.z)
			var dist := flat.length()
			var rng_ok := dist < LOOK_RANGE or (watch_player and dist < 25.0)
			if rng_ok and dist > 0.4:
				# Winkel zur Blickrichtung des Körpers (nach +Z des Modells)
				var to_yaw := atan2(d.x, d.z)    # Modell-Yaw, bei dem die Figur zum Ziel schaut
				var rel := wrapf(to_yaw - look_yaw, -PI, PI)
				if absf(rel) < deg_to_rad(110.0) or watch_player:
					want_yaw = clampf(rel, -LOOK_MAX_YAW, LOOK_MAX_YAW)
					want_pitch = clampf(atan2(d.y, dist), -LOOK_MAX_PITCH, LOOK_MAX_PITCH)
					want_w = 1.0
					target_known = true
		if not target_known and state in [State.STAND, State.PAUSE, State.WANDER]:
			# ab und zu umsehen
			glance_timer -= delta
			if glance_timer <= 0.0:
				glance_timer = rng.randf_range(1.5, 5.0)
				glance_yaw = rng.randf_range(-0.9, 0.9) if rng.randf() < 0.7 else 0.0
				glance_pitch = rng.randf_range(-0.15, 0.2)
			want_yaw = glance_yaw if state != State.WANDER else glance_yaw * 0.3
			want_pitch = glance_pitch
			want_w = 0.85
		if phone_mode and state == State.STAND:
			want_w = 0.0
	look_w = move_toward(look_w, want_w, delta * 2.5)
	look_yaw_cur = lerp_angle(look_yaw_cur, want_yaw, clampf(delta * 5.0, 0.0, 1.0))
	look_pitch_cur = lerpf(look_pitch_cur, want_pitch, clampf(delta * 5.0, 0.0, 1.0))
	look_pose.weight = look_w
	look_pose.yaw = look_yaw_cur
	look_pose.pitch = look_pitch_cur
	# Idle-Variante (Gesten) wechselt ab und zu weich
	idle_var_timer -= delta
	if idle_var_timer <= 0.0:
		idle_var_timer = rng.randf_range(4.0, 10.0)
		idle_var_target = 1.0 if rng.randf() < 0.3 else 0.0
	idle_var = move_toward(idle_var, idle_var_target, delta * 0.8)
	anim_tree.set("parameters/IdleVar/blend_amount", idle_var)


## Ferne Figuren rechnen ihre Animation seltener (Abstand zur Kamera).
func _update_lod(delta: float) -> void:
	if anim_tree == null or not anim_tree.active:
		return
	lod_timer -= delta
	if lod_timer <= 0.0:
		lod_timer = 0.5
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var d := cam.global_position.distance_to(global_position)
			lod_every = 1 if d < 20.0 else (2 if d < 38.0 else (4 if d < 65.0 else 8))
	anim_acc += delta
	lod_tick += 1
	if lod_tick >= lod_every:
		lod_tick = 0
		anim_tree.advance(anim_acc)
		anim_acc = 0.0


## Harter Treffer: kurz taumeln (Treffer-Animation, Schritt nach hinten), dann fällt die Figur als Ragdoll
## mit den Geschwindigkeiten aus der Animation weiter.
func _begin_stagger(direction: Vector3) -> void:
	phone_mode = false
	phone.amount = 0.0
	state = State.STAGGER
	state_time = 0.0
	hit_dir = Vector3(direction.x, 0.0, direction.z).normalized()
	if hit_dir.length() < 0.1:
		hit_dir = Vector3.BACK.rotated(Vector3.UP, look_yaw)
	lod_every = 1
	var anim := &"Hit_Head" if rng.randf() < 0.3 else &"Hit_Chest"
	play_action(anim)
	prev_pose = Ragdoll.pose_of(ragdoll, skeleton)
	prev_dt = 0.016
	stagger_vel = hit_dir * 2.4
	# Gesicht zum Schläger drehen lassen wäre falsch: der Körper kippt in Schlagrichtung
	velocity = stagger_vel


func _do_stagger(delta: float) -> void:
	_apply_gravity(delta)
	stagger_vel = stagger_vel.move_toward(Vector3.ZERO, delta * 5.0)
	velocity.x = stagger_vel.x
	velocity.z = stagger_vel.z
	move_and_slide()
	lod_tick = lod_every
	if state_time > STAGGER_TIME:
		start_ragdoll(hit_dir * 1.6 + Vector3(0, 0.3, 0), true)
		return
	prev_pose = Ragdoll.pose_of(ragdoll, skeleton)
	prev_dt = delta


func start_ragdoll(impulse_velocity: Vector3, from_stagger := false) -> void:
	phone_mode = false
	phone.amount = 0.0
	state = State.RAGDOLL
	state_time = 0.0
	ragdoll_rest_time = 0.0
	collision_layer = 0
	set_physics_process(true)
	var dt := prev_dt if from_stagger else 0.0
	var prev: Dictionary = prev_pose if from_stagger else {}
	var base := Vector3(stagger_vel.x, 0.0, stagger_vel.z) if from_stagger else Vector3.ZERO
	anim_tree.active = false
	if not from_stagger:
		base = impulse_velocity
	Ragdoll.start(ragdoll, skeleton, prev, dt, base)
	if from_stagger:
		Ragdoll.push(ragdoll, impulse_velocity, 1.0)


func _pb(bone: String) -> PhysicalBone3D:
	return Ragdoll.body(ragdoll, bone)


## Hüfte in Weltkoordinaten; während der Simulation zählt der Physik-Körper.
func _hips_world() -> Vector3:
	if state == State.RAGDOLL:
		return Ragdoll.bone_world(ragdoll, skeleton, "DEF-hips").origin
	return skeleton.global_transform * skeleton.get_bone_global_pose(hips_bone).origin


func _do_ragdoll(delta: float) -> void:
	Ragdoll.update(ragdoll, delta)
	var blown := Ragdoll.max_speed(ragdoll) > BLOWN_SPEED     # Physik ist ausgerastet: sofort sauber hinlegen
	if state_time > 0.6 and Ragdoll.at_rest(ragdoll):
		ragdoll_rest_time += delta
	else:
		ragdoll_rest_time = 0.0
	if not blown and ragdoll_rest_time < 0.25 and state_time < RAGDOLL_MAX_TIME:
		return
	var clean := not blown and LyingCheck.is_clean(ragdoll, skeleton, global_position.y)
	# 65 % stehen wieder auf, die anderen bleiben liegen (K.O.); Polizisten stehen immer auf
	if can_get_up_always or rng.randf() < 0.65:
		_begin_getup()       # blendet aus jeder Lage (auch aus einem Knoten) in die saubere Liegepose und steht auf
	else:
		if clean:
			_freeze_pose()    # Pose halten, Physik aus (kein Zittern mehr)
		else:
			_settle_clean()   # Knoten: weich in eine saubere Liegepose übergehen
		state = State.KO
		state_time = 0.0
		knocked_out = true


## Liegende Pose einfrieren: Körper aus, Knochenposen bleiben.
func _freeze_pose() -> void:
	var world_pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		world_pose.append(Ragdoll.bone_world(ragdoll, skeleton, skeleton.get_bone_name(i)))
	Ragdoll.stop(ragdoll)
	var inv := skeleton.global_transform.affine_inverse()
	blend.snapshot.clear()
	for i in world_pose.size():
		blend.snapshot.append(inv * world_pose[i])
	blend.seq = []
	blend.seq_time = -1.0
	blend.amount = 1.0
	settling = false


func _ensure_keys() -> void:
	if pose_keys.is_empty():
		pose_keys = PoseLib.key_poses(skeleton, anim_player)


## Ausrichtung am Boden: Figur so setzen, dass die gelegte Pose (Hüfte bei x=z=0) unter der liegenden Hüfte liegt,
## Kopfrichtung wie die liegende Figur. Gibt true zurück, wenn die Figur auf dem Rücken liegt.
func _align_to_lying() -> bool:
	var hips := _hips_world()
	var head_w: Vector3 = Ragdoll.bone_world(ragdoll, skeleton, "DEF-head").origin
	var chest := _pb("DEF-spine.002")
	var face_up := true
	if chest:
		var idx := skeleton.find_bone("DEF-spine.002")
		var delta_basis: Basis = Ragdoll.bone_world(ragdoll, skeleton, "DEF-spine.002").basis * skeleton.get_bone_global_rest(idx).basis.inverse()
		face_up = (delta_basis * Vector3.BACK).y >= 0.0   # Vorderseite zeigt nach oben
	# Kopfrichtung waagerecht: Rücken = Kopf nach -Z des Modells, Bauch = Kopf nach +Z
	var dir := head_w - hips
	dir.y = 0.0
	var yaw := look_yaw
	if dir.length() > 0.05:
		dir = dir.normalized()
		var head_model_z := -1.0 if face_up else 1.0
		# Modell-Yaw so, dass Rotation(yaw) * (0,0,head_model_z) == dir
		yaw = atan2(dir.x, dir.z) - (0.0 if head_model_z > 0.0 else PI)
	global_position = Vector3(hips.x, _ground_y(hips), hips.z)
	rotation.y = 0.0
	look_yaw = yaw
	model.rotation.y = yaw
	return face_up


## Weiches Überblenden von der Ragdoll-Lage in die saubere Pose (gleiche Stelle, gleiche Richtung).
func _settle_clean() -> void:
	_ensure_keys()
	var world_pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		world_pose.append(Ragdoll.bone_world(ragdoll, skeleton, skeleton.get_bone_name(i)))
	var face_up := _align_to_lying()
	Ragdoll.stop(ragdoll)
	var inv := skeleton.global_transform.affine_inverse()
	blend.snapshot.clear()
	for i in world_pose.size():
		blend.snapshot.append(inv * world_pose[i])
	blend.seq = [[0.0, pose_keys["back" if face_up else "belly"]]]
	blend.seq_time = 0.0
	blend.amount = 1.0
	settle_time = 0.0
	settling = true


func _begin_getup() -> void:
	_ensure_keys()
	var world_pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		world_pose.append(Ragdoll.bone_world(ragdoll, skeleton, skeleton.get_bone_name(i)))
	var face_up := _align_to_lying()
	Ragdoll.stop(ragdoll)
	var inv := skeleton.global_transform.affine_inverse()
	blend.snapshot.clear()
	for i in world_pose.size():
		blend.snapshot.append(inv * world_pose[i])
	getup_face_up = face_up
	blend.amount = 1.0
	settling = false
	blend.seq = PoseLib.get_up_sequence(pose_keys, getup_face_up)
	blend.seq_time = 0.0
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
	var seq_len: float = blend.seq[blend.seq.size() - 1][0]
	# erst weich aus der Ragdoll-Lage in die Abfolge, am Ende weich in die Animation
	blend.seq_time = minf(state_time, seq_len)
	if state_time < GETUP_BLEND_IN:
		blend.amount = 1.0 - PoseLib.smooth01(state_time / GETUP_BLEND_IN)
	elif state_time > seq_len:
		blend.amount = 0.0
	else:
		blend.amount = 0.0
	if state_time >= seq_len + GETUP_BLEND_OUT:
		blend.amount = 0.0
		blend.seq_time = -1.0
		blend.seq = []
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
	Ragdoll.stop(ragdoll)
	blend.snapshot.clear()
	blend.amount = 0.0
	blend.seq_time = -1.0
	blend.seq = []
	var map := get_world_3d().navigation_map
	var p := NavigationServer3D.map_get_random_point(map, 1, true)
	global_position = p
	collision_layer = 8
	anim_tree.active = true
	state = State.PAUSE
	pause_time = 1.0
	knocked_out = false

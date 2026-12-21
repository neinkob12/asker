class_name Player
extends CharacterBody3D
## Spieler in Ego-Sicht: Laufen, Rennen, Springen mit weicher Landung, Bordsteine, Fäuste (links schlagen, rechts decken),
## Ansprechen (E), Hinfallen und Aufstehen. Die Hände zeichnet `Hands`, Zahlen stehen in `GameState` und `Balance`.

signal punch_hit(target: Node3D, direction: Vector3)
signal request_enter(body: Node)
signal interact(target: Node)
signal punched

const WALK_SPEED := 4.2
const SPRINT_SPEED := 7.4
const JUMP_VELOCITY := 6.4
const EYE_HEIGHT := 1.68
const DOWN_EYE_HEIGHT := 0.32
const STEP_HEIGHT := 0.38
const MOUSE_SENS := 0.0022
const STEP_LENGTH := 0.85        # Meter je Schritt (Ton), beim Sprinten länger (STEP_LENGTH_SPRINT)
const STEP_LENGTH_SPRINT := 1.35
const BASE_FOV := 78.0
const AIM_FOV_RATE := 11.0          # wie schnell der Blickwinkel beim Zielen nachläuft
const RECOIL_RETURN := 7.0          # Kamerasprung des Schusses klingt mit dieser Rate ab (1/s)

var head: Node3D
var camera: Camera3D
var hands: Hands
var pitch := 0.0
var landing_dip := 0.0        # Federung der Kamera nach der Landung
var landing_vel := 0.0
var was_on_floor := true
var last_fall_speed := 0.0
var _fall_check_pos := Vector3.ZERO     # Auftrag 55: Lage im letzten Bild, um Versetzen (Cheat, Neues Spiel, Laden, Aussteigen) von einem Sturz zu unterscheiden
var bob_t := 0.0
var active := true
var input_enabled := true     # aus, solange ein Menü offen ist oder die Blende läuft
var punch_cooldown := 0.0
var invuln_left := 0.0        # Auftrag 55 (`actions`): Unverwundbarkeit beim Ausweichen, Sekunden; `take_damage` tut dann nichts
var attack_hooked := false    # Auftrag 55 (`actions`): das System übernimmt die linke Maustaste (Schlag beim Loslassen, Wurf), `_punch` kommt über `punch_now`
var punch_side := 1
var blocking := false
var ray: RayCast3D
var focus: String = ""        # Hinweistext für die Anzeige
var focus_target: Node = null
var gravity := 22.0           # Spieler fällt etwas schneller als in echt (knackigerer Sprung)
var down_t := 0.0             # 0 steht, 1 liegt
var standing_up := 0.0        # Restzeit des Aufstehens
var step_dist := 0.0
var damage_shake := 0.0
# Schusswaffen (Auftrag 54): `weapon_drawn` setzt `Armory`; mit gezogener Waffe heißen die Maustasten Schießen und Zielen
var weapon_drawn := false
var melee_drawn := false      # Schläger oder Messer in der Hand (Auftrag 55): die Maustaste schlägt dann die Waffe, nicht die Faust (`Armory`)
var aiming := false           # rechte Maustaste mit gezogener Waffe
var aim_fov := 62.0           # Blickwinkel beim Zielen (setzt die Waffe)
var ride: Object = null       # Auftrag 56: `TransitRide`, solange der Spieler in Bahn oder Bus mitfährt
var sit_drop := 0.0           # so viel tiefer liegen die Augen im Sitzen (setzt `TransitRide`)
var recoil_off := 0.0         # Kamerasprung nach oben, fällt von selbst zurück


func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.76
	cs.shape = cap
	cs.position.y = 0.88
	add_child(cs)
	collision_layer = 2
	collision_mask = 1 | 4 | 8 | PhysProps.LAYER
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(50.0)
	safe_margin = 0.01            # größerer Abstand: hängt nicht an Nähten und Kanten der Dreiecksnetze fest
	head = Node3D.new()
	head.position.y = EYE_HEIGHT
	add_child(head)
	camera = Camera3D.new()
	camera.fov = BASE_FOV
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
	hands = Hands.new()
	hands.name = "Hands"
	camera.add_child(hands)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_active(on: bool) -> void:
	active = on
	visible = on
	camera.current = on
	collision_layer = 2 if on else 0
	collision_mask = (1 | 4 | 8 | PhysProps.LAYER) if on else 0      # im Auto darf der unsichtbare Spieler nichts anstoßen
	velocity = Vector3.ZERO
	set_physics_process(on)
	if on:
		camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if not active or not input_enabled or GameState.down:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENS)
		pitch = clampf(pitch - event.relative.y * MOUSE_SENS, deg_to_rad(-88), deg_to_rad(88))
		head.rotation.x = pitch


func can_act() -> bool:
	return active and input_enabled and not GameState.down and standing_up <= 0.0


func _physics_process(delta: float) -> void:
	# Ein Sprung der Position um mehr als 4 m in einem Bild ist ein Versetzen, kein Sturz: der alte Fallwert darf keinen Schaden machen
	if global_position.distance_to(_fall_check_pos) > 4.0:
		last_fall_speed = 0.0
		was_on_floor = true
	_fall_check_pos = global_position
	var acting := can_act()
	var dir_in := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if acting else Vector2.ZERO
	var wish := (transform.basis * Vector3(dir_in.x, 0, dir_in.y)).normalized()
	var sprint := Input.is_action_pressed("sprint") and acting and not blocking
	var speed := SPRINT_SPEED if sprint else WALK_SPEED
	if blocking:
		speed *= 0.6
	if GameState.dizzy_left > 0.0:
		speed *= Balance.DIZZY_SPEED
	if ride != null:
		ride.move(self, delta, wish, speed, acting)      # Auftrag 56: an Bord von Bahn oder Bus rechnet `TransitRide` im Gang des Wagens
	else:
		_walk(delta, wish, speed, acting)
	var grounded := is_on_floor() if ride == null else bool(ride.grounded())
	if grounded and not was_on_floor:
		landing_vel = clampf(last_fall_speed * 0.45, -4.5, 0.0)
		FallDamage.landed(self, last_fall_speed)         # Auftrag 55: Sturzschaden ab 3 m Fallhöhe
		if last_fall_speed < -3.0:
			Sfx.play("land", clampf((last_fall_speed + 3.0) * 0.8, -6.0, 0.0))
		elif last_fall_speed < -1.2:
			Sfx.step(global_position, false)
	was_on_floor = grounded
	landing_vel += (-90.0 * landing_dip - 13.0 * landing_vel) * delta
	landing_dip += landing_vel * delta
	var moving := Vector2(velocity.x, velocity.z).length()
	if grounded and moving > 0.5:
		bob_t += delta * (moving * 1.55)
		step_dist += moving * delta
		if step_dist >= (STEP_LENGTH_SPRINT if sprint else STEP_LENGTH):
			step_dist = 0.0
			Sfx.step(global_position, sprint)
	# Hinfallen und Aufstehen
	var want_down := 1.0 if GameState.down else 0.0
	down_t = move_toward(down_t, want_down, delta / (0.9 if want_down > 0.5 else 1.8))
	if standing_up > 0.0:
		standing_up = maxf(standing_up - delta, 0.0)
	var eye := lerpf(EYE_HEIGHT, DOWN_EYE_HEIGHT, smoothstep(0.0, 1.0, down_t))
	var sway := 0.0
	if GameState.dizzy_left > 0.0:
		sway = sin(Time.get_ticks_msec() * 0.003) * 0.03 * clampf(GameState.dizzy_left / 2.0, 0.0, 1.0)
	var bobv := sin(bob_t) * 0.028 * clampf(moving / SPRINT_SPEED, 0, 1)
	head.position.y = eye - sit_drop * (1.0 - down_t) + landing_dip + (bobv if down_t < 0.1 else 0.0)
	camera.rotation.z = lerpf(0.0, deg_to_rad(68.0), smoothstep(0.0, 1.0, down_t)) + sway
	if damage_shake > 0.0:
		damage_shake = maxf(damage_shake - delta * 3.0, 0.0)
		camera.rotation.x = sin(Time.get_ticks_msec() * 0.05) * 0.03 * damage_shake
	else:
		camera.rotation.x = 0.0
	# Fäuste (mit gezogener Waffe: rechte Maustaste zielt, linke schießt `Armory`)
	punch_cooldown -= delta
	var block_held := acting and Input.is_action_pressed("block") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	blocking = block_held and not weapon_drawn
	aiming = block_held and weapon_drawn
	if acting and not weapon_drawn and not melee_drawn and not attack_hooked and Input.is_action_just_pressed("attack") and punch_cooldown <= 0.0 and not blocking \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not hands.is_busy():
		_punch()
	recoil_off = move_toward(recoil_off, 0.0, absf(recoil_off) * RECOIL_RETURN * delta + 0.0004)
	head.rotation.x = pitch + recoil_off
	camera.fov = lerpf(camera.fov, aim_fov if aiming else BASE_FOV, clampf(delta * AIM_FOV_RATE, 0.0, 1.0))
	hands.set_aim(1.0 if aiming else 0.0)
	hands.update_motion(delta, moving, bob_t, blocking)
	_update_focus()
	if global_position.y < -15.0:
		global_position = Vector3(0, 2, 0)


## Laufen zu Fuß: beschleunigen, springen, Stufen nehmen, schieben.
func _walk(delta: float, wish: Vector3, speed: float, acting: bool) -> void:
	var accel := 38.0 if is_on_floor() else 8.0
	var target := wish * speed
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
		last_fall_speed = velocity.y
	elif acting and Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY
	_try_step(Vector3(velocity.x, 0, velocity.z) * delta)
	var pre_velocity := velocity
	move_and_slide()
	_push_props(pre_velocity)


## Gegenstände, gegen die man gelaufen ist, bekommen einen Stoß (CharacterBody3D schiebt von sich aus nichts).
func _push_props(pre_velocity: Vector3) -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var rb := c.get_collider() as RigidBody3D
		if rb != null and rb.is_in_group("physprops"):
			PhysProps.push(rb, c.get_position(), c.get_normal(), pre_velocity)


## Kleine Stufen (Bordstein) nehmen: wenn vorn etwas Niedriges im Weg ist, ein Stück hochsetzen.
func _try_step(motion: Vector3) -> void:
	if not is_on_floor() or motion.length() < 0.0005:
		return
	var t := global_transform
	var blocker := KinematicCollision3D.new()
	if not test_move(t, motion, blocker):
		return
	if blocker.get_collider() is RigidBody3D:
		return            # Gegenstände werden geschoben, nicht bestiegen
	if test_move(t, Vector3(0, STEP_HEIGHT, 0)):
		return
	var up := t.translated(Vector3(0, STEP_HEIGHT, 0))
	if test_move(up, motion.normalized() * maxf(motion.length(), 0.06)):
		return
	global_position.y += STEP_HEIGHT


## Ein Schlag von außen ausgelöst (System `actions`: schwerer Schlag beim Loslassen). Gibt false zurück, wenn gerade keiner geht.
func punch_now() -> bool:
	if not can_act() or weapon_drawn or melee_drawn or blocking or punch_cooldown > 0.0 or hands.is_busy():
		return false
	_punch()
	return true


func _punch() -> void:
	punch_cooldown = Balance.PUNCH_COOLDOWN
	punch_side = 1 - punch_side
	hands.punch(punch_side)
	punched.emit()
	Sfx.play("whoosh", -2.0)
	# Der Schlag trifft in der Mitte der Bewegung
	await get_tree().create_timer(0.12).timeout
	if not is_inside_tree() or not active:
		return
	_resolve_punch()


func _resolve_punch() -> void:
	var space := get_world_3d().direct_space_state
	var from := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var to := from + fwd * Balance.PUNCH_REACH
	# Gegenstände vor den Fäusten bekommen einen Stoß; Passanten dahinter werden trotzdem getroffen
	var pq := PhysicsRayQueryParameters3D.create(from, to, 1 | PhysProps.LAYER)
	pq.exclude = [get_rid()]
	var phit := space.intersect_ray(pq)
	if not phit.is_empty() and (phit["collider"] as Node).is_in_group("physprops"):
		PhysProps.kick(phit["collider"] as RigidBody3D, phit["position"], fwd)
		Sfx.play("thud", -10.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 8 | 1 | 4)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		var sq := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.5
		sq.shape = sph
		sq.transform = Transform3D(Basis.IDENTITY, from + fwd * 1.2)
		sq.collision_mask = 8
		var res := space.intersect_shape(sq, 4)
		if res.is_empty():
			return
		hit = {"collider": res[0]["collider"]}
	Sfx.play("punch", -4.0)
	var c: Object = hit["collider"]
	if c is Node3D and ((c as Node).is_in_group("pedestrians") or (c as Node).is_in_group("clerks")):
		var d := fwd
		d.y = 0.2
		punch_hit.emit(c, d.normalized())
	elif c is Node and (c as Node).has_method("take_punch"):
		# Rad- und Rollerfahrer im Verkehr (Auftrag 55, `riders`): der Körper entscheidet, was der Schlag bewirkt
		var pd := fwd
		pd.y = 0.2
		(c as Node).call("take_punch", pd.normalized(), Balance.PUNCH_DAMAGE, global_position)


## Schaden vom Gegner. Deckung (rechte Maustaste, Blick zum Angreifer) fängt den Großteil ab.
func take_damage(amount: float, from_pos: Vector3) -> void:
	if GameState.down or invuln_left > 0.0:
		return
	var a := amount
	if blocking:
		var to_att := from_pos - global_position
		to_att.y = 0.0
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		if to_att.length() > 0.01 and fwd.normalized().dot(to_att.normalized()) > 0.35:
			a *= 1.0 - Balance.BLOCK_REDUCTION
			Sfx.play("block", -4.0)
	GameState.hurt(a)
	damage_shake = 1.0
	Sfx.play("hit", -2.0)


## Kamerasprung eines Schusses (Grad nach oben); die Mausrichtung bleibt, der Sprung klingt wieder ab.
func kick_recoil(degrees: float) -> void:
	recoil_off += deg_to_rad(degrees)


func begin_stand_up(time: float) -> void:
	standing_up = time
	down_t = 1.0 if down_t > 0.5 else down_t


func _update_focus() -> void:
	focus = ""
	focus_target = null
	if not can_act():
		return
	if ride != null:
		focus = String(ride.hint(self))         # Auftrag 56: hinsetzen, aufstehen, Notöffnung
		return
	if ray.is_colliding():
		var c := ray.get_collider()
		if c is StaticBody3D and (c as Node).has_meta("parked_car"):
			focus = "E  Auto nehmen"
			focus_target = c
		elif c is Node and (c as Node).is_in_group("vehicles"):
			focus = "E  Einsteigen"
			focus_target = c
		elif c is Node and (c as Node).is_in_group("customers") and c.has_method("can_talk") and c.can_talk():
			focus = "E  Ansprechen"
			focus_target = c
		elif c is Node and (c as Node).is_in_group("dealer"):
			focus = "E  Mit Hein reden"
			focus_target = c
		elif c is Node and (c as Node).has_method("hijack"):
			# Fahrendes oder wartendes Fahrzeug des Verkehrs: `hijack()` gibt es an den Spieler ab (Auftrag 54)
			focus = "E  Auto nehmen"
			focus_target = c
		elif c is Node:
			var it := Player.find_interactable(c as Node)
			if it != null:
				var text := String(it.call("interact_hint", self))
				if text != "":
					focus = text
					focus_target = c


## Sucht am getroffenen Körper und bis zu vier Eltern darüber etwas Ansprechbares (Auftrag 54): ein Knoten mit den Methoden
## `interact_hint(player) -> String` (leer = gerade nicht ansprechbar) und `interact(player)`, oder ein Knoten mit dem Meta
## `interactable`, das auf ein Objekt mit diesen beiden Methoden zeigt (so wird auch ein fremder Knoten ansprechbar).
static func find_interactable(node: Node) -> Object:
	var n := node
	for i in 5:
		if n == null:
			return null
		if n.has_method("interact_hint") and n.has_method("interact"):
			return n
		if n.has_meta("interactable"):
			var o: Variant = n.get_meta("interactable")
			if typeof(o) == TYPE_OBJECT and is_instance_valid(o) and (o as Object).has_method("interact_hint") \
					and (o as Object).has_method("interact"):
				return o
		n = n.get_parent()
	return null


func _input(event: InputEvent) -> void:
	if not active or not input_enabled:
		return
	if event.is_action_pressed("interact") and ride != null:
		if can_act():
			ride.use(self)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") and focus_target != null and can_act():
		var c := focus_target
		if c.has_meta("parked_car") or c.is_in_group("vehicles") or c.has_method("hijack"):
			request_enter.emit(c)
		else:
			interact.emit(c)
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("reset_player"):
		velocity = Vector3.ZERO

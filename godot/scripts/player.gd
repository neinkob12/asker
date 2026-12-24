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
const STRIDE_WALK := 1.5           # Auftrag 59 (`--anim=neu`): Meter je Schritt bei Gehtempo (2,8 Schritte/s) …
const STRIDE_SPRINT := 2.3         # … und im Sprint (3,2 Schritte/s)
const BASE_FOV := 78.0
const AIM_FOV_RATE := 11.0          # wie schnell der Blickwinkel beim Zielen nachläuft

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
# Faustschlag (Auftrag 56): Reihe der Schläge, laufender Schlag, Schritt in den Schlag, Rutschen der Getroffenen
var punch_kind := ""          # Art des Schlags, der gerade auf sein Trefferbild wartet ("" = keiner)
var _chain := 0
var _chain_t := 0.0
var _chain_side := 0            # Hand des nächsten Schlags
var _last_kind := ""
var _punch_rng := RandomNumberGenerator.new()      # nur für die Schlagart, unabhängig vom Spielzufall
var _lunge_left := 0.0        # Restweg des Schritts nach vorn (m)
var _lunge_speed := 0.0
var _lunge_dir := Vector3.ZERO
var _slides: Array = []       # {ped, vel, left}: Getroffene rutschen ein Stück weg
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
var fist_mult := 1.0          # Schlagring (Auftrag 56): Faktor auf den Faustschaden (setzt `Armory`)
# Tragen (Auftrag 56, setzt `ActionCarry`): Tempo, Mausweg und Rennen mit einem Ding in den Händen, dazu der Anteil eines Schlags von
# vorn, den es abfängt; `load_guard_hit` erfährt davon
var load_speed := 1.0
var load_look := 1.0
var load_sprint := true
var load_guard := 0.0
var load_guard_hit := Callable()
var throw_drawn := false     # Auftrag 66: Messer in der Hand, die rechte Maustaste zielt zum Werfen statt zu decken
var aiming := false           # rechte Maustaste mit gezogener Waffe
var aim_fov := 62.0           # Blickwinkel beim Zielen (setzt die Waffe)
var ride: Object = null       # Auftrag 56: `TransitRide`, solange der Spieler in Bahn oder Bus mitfährt
var climb: Object = null           # Haken des Systems `climb`: entscheidet bei der Leertaste zuerst und führt den Spieler, solange `climbing` gilt
var climbing := false
var lifting: Object = null         # `BikeLift`, solange er ein liegendes Zweirad aufhebt: führt Füße, Blick und Hände (Auftrag 66)
var sit_drop := 0.0           # so viel tiefer liegen die Augen im Sitzen (setzt `TransitRide`)
var gun_recoil := GunRecoil.new()       # Rückstoß im Blick (Auftrag 65)
var _punch_shown := 0.0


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
	hands.strike_contact.connect(_on_strike_contact)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_active(on: bool) -> void:
	active = on
	visible = on
	camera.current = on
	collision_layer = 2 if on else 0
	collision_mask = (1 | 4 | 8 | PhysProps.LAYER) if on else 0      # im Auto darf der unsichtbare Spieler nichts anstoßen
	velocity = Vector3.ZERO
	punch_kind = ""
	_lunge_left = 0.0
	_slides.clear()
	set_physics_process(on)
	if not on and lifting != null:
		lifting.stop("weg")
	if on:
		camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if not active or not input_enabled or GameState.down:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Wer gegen den Rückstoß hält, verbraucht ihn: Der Rest dreht den Blick
		var move := gun_recoil.counter(Vector2(-event.screen_relative.y, -event.screen_relative.x) * rad_to_deg(MOUSE_SENS * load_look))
		rotate_y(deg_to_rad(move.y))
		pitch = clampf(pitch + deg_to_rad(move.x), deg_to_rad(-88), deg_to_rad(88))
		_place_head()


func can_act() -> bool:
	return active and input_enabled and not GameState.down and standing_up <= 0.0 and not climbing and lifting == null


func _physics_process(delta: float) -> void:
	# Ein Sprung der Position um mehr als 4 m in einem Bild ist ein Versetzen, kein Sturz: der alte Fallwert darf keinen Schaden machen
	if global_position.distance_to(_fall_check_pos) > 4.0:
		last_fall_speed = 0.0
		was_on_floor = true
	_fall_check_pos = global_position
	var acting := can_act()
	var dir_in := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if acting else Vector2.ZERO
	var wish := (transform.basis * Vector3(dir_in.x, 0, dir_in.y)).normalized()
	var sprint := Input.is_action_pressed("sprint") and acting and not blocking and load_sprint
	var speed := SPRINT_SPEED if sprint else WALK_SPEED
	if blocking:
		speed *= 0.6
	speed *= load_speed
	if GameState.dizzy_left > 0.0:
		speed *= Balance.DIZZY_SPEED
	if climb != null and climb.step(delta, wish):
		pass                                             # klettert (System `climb`): Es setzt Füße, Augen und Hände selbst
	elif lifting != null:
		lifting.move(delta)
	elif ride != null:
		ride.move(self, delta, wish, speed, acting)      # Auftrag 56: an Bord von Bahn oder Bus rechnet `TransitRide` im Gang des Wagens
	else:
		_walk(delta, wish, speed, acting)
	var grounded := false if climbing else (is_on_floor() or lifting != null) if ride == null else bool(ride.grounded())
	if grounded and not was_on_floor:
		landing_vel = minf(landing_vel, clampf(last_fall_speed * 0.45, -4.5, 0.0))      # nach dem Klettern federt `ClimbSystem` schon
		FallDamage.landed(self, last_fall_speed)         # Auftrag 55: Sturzschaden ab 3 m Fallhöhe
		if last_fall_speed < -3.0:
			Sfx.play("land", clampf((last_fall_speed + 3.0) * 0.8, -6.0, 0.0))
		elif last_fall_speed < -1.2:
			Sfx.step(global_position, false)
	was_on_floor = grounded
	landing_vel += (-90.0 * landing_dip - 13.0 * landing_vel) * delta
	landing_dip += landing_vel * delta
	var moving := Vector2(velocity.x, velocity.z).length()
	if grounded and moving > 0.5 and hands.motion != null:
		# Auftrag 59: ein Umlauf der Phase = ein Schritt. Bild, Hände und Ton gehen im selben Takt
		var before := floori(bob_t / TAU - 0.75)
		bob_t += delta * moving / lerpf(STRIDE_WALK, STRIDE_SPRINT, clampf((moving - WALK_SPEED) / (SPRINT_SPEED - WALK_SPEED), 0.0, 1.0)) * TAU
		if floori(bob_t / TAU - 0.75) != before:
			Sfx.step(global_position, sprint)
	elif grounded and moving > 0.5:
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
	if hands.motion != null:
		bobv = 0.0                     # der Gang der Kamera kommt aus `HandMotion` (über `hands.cam_pos`)
	head.position.y = eye - (climb.eye_drop() if climbing else 0.0) - sit_drop * (1.0 - down_t) + landing_dip + (bobv if down_t < 0.1 else 0.0)
	camera.rotation.z = lerpf(0.0, deg_to_rad(68.0), smoothstep(0.0, 1.0, down_t)) + sway
	if hands.motion != null:
		damage_shake = 0.0             # Treffer stoßen den Kopf vom Angreifer weg (`take_damage`)
		camera.rotation.x = 0.0
	elif damage_shake > 0.0:
		damage_shake = maxf(damage_shake - delta * 3.0, 0.0)
		camera.rotation.x = sin(Time.get_ticks_msec() * 0.05) * 0.03 * damage_shake
	else:
		camera.rotation.x = 0.0
	camera.rotation.y = 0.0
	# Fäuste (mit gezogener Waffe: rechte Maustaste zielt, linke schießt `Armory`)
	punch_cooldown -= delta
	var block_held := acting and Input.is_action_pressed("block") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	blocking = block_held and not weapon_drawn and not throw_drawn
	aiming = block_held and (weapon_drawn or throw_drawn)
	if acting and not weapon_drawn and not melee_drawn and not attack_hooked and Input.is_action_just_pressed("attack") and punch_cooldown <= 0.0 and not blocking \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not hands.is_busy():
		_punch()
	gun_recoil.step(delta)
	_place_head()
	camera.fov = lerpf(camera.fov - _punch_shown, aim_fov if aiming else BASE_FOV, clampf(delta * AIM_FOV_RATE, 0.0, 1.0)) + gun_recoil.punch
	_punch_shown = gun_recoil.punch
	hands.set_aim(1.0 if aiming else 0.0)
	_step_punch(delta)
	hands.update_motion(delta, moving, bob_t, blocking)
	# Der Körper geht mit in Schlag, Treffer und Ausweichen (Auftrag 56): die Hände rechnen das, hier kommt es auf die Kamera
	camera.rotation += hands.cam_rot * (PI / 180.0)
	camera.position = hands.cam_pos
	if climb != null:
		climb.after_camera(camera)
	_update_focus()
	if global_position.y < minf(-15.0, WorldDepth.fall_limit(global_position) - 1.0):         # U-Bahn liegt tiefer (Auftrag 62)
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
	# Oben müssen 20 cm Platz sein (Auftrag 63): Mit 6 cm passte die runde Kapsel auch vor einer zu hohen Kante, sprang an der
	# Bahnsteigkante auf und ab und verschluckte dabei den Sprung.
	if test_move(up, motion.normalized() * maxf(motion.length(), 0.2)):
		return
	global_position.y += STEP_HEIGHT


## Ein Schlag von außen ausgelöst (System `actions`: schwerer Schlag beim Loslassen). Gibt false zurück, wenn gerade keiner geht.
## `power` über 0: schwerer Schlag mit dieser Kraft.
func punch_now(power := 0.0) -> bool:
	if not can_act() or weapon_drawn or melee_drawn or blocking or punch_cooldown > 0.0 or hands.is_busy():
		return false
	_punch(power)
	return true


## Schlag beginnen (Auftrag 56): Tipp-Schläge sind geschwungen und wechseln Hand und Richtung (`HandFight.MIX`). Getroffen wird genau im Trefferbild der Hände
## (`_on_strike_contact`), nicht nach einer eigenen Uhr.
func _punch(power := 0.0) -> void:
	punch_cooldown = Balance.PUNCH_COOLDOWN
	if power > 0.0:
		punch_kind = "heavy"
		punch_side = int(HandFight.data(punch_kind)["side"])
		_chain = 0
		_chain_t = 0.0
		_chain_side = 0
	else:
		# Links und rechts im Wechsel, die Richtung würfelt ein eigener Würfel (von der Seite, von unten, von oben, in den Körper);
		# nie zweimal dieselbe Art. Wer schnell nachsetzt, landet mit dem dritten Schlag einen starken.
		if _chain_t <= 0.0:
			_chain = 0
		punch_side = _chain_side
		_chain_side = 1 - _chain_side
		_chain = (_chain + 1) % 3
		punch_kind = HandFight.next_kind(_punch_rng, _last_kind, _chain == 0)
		_chain_t = HandFight.CHAIN_WINDOW
	_last_kind = punch_kind
	hands.punch(punch_side, punch_kind, power, _begin_lunge())
	punched.emit()
	Sfx.play("whoosh", -2.0)


func _on_strike_contact(kind: String, side: int, power: float) -> void:
	if kind != punch_kind:
		return                    # Wurf oder Schubsen: die Wirkung kommt vom System `actions`
	punch_kind = ""
	if active:
		_resolve_punch(kind, side, power)


## Steht jemand knapp zu weit weg, geht der Körper mit einem kleinen Schritt in den Schlag. Gibt die Tiefe des Trefferpunkts vor der
## Kamera zurück (m), 0 = wie in den Daten.
func _begin_lunge() -> float:
	_lunge_left = 0.0
	var fwd := -camera.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position + fwd * (Balance.PUNCH_REACH + 0.2), 8 | 1 | 4)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not (hit["collider"] is Pedestrian):
		return 0.0
	var ped := hit["collider"] as Pedestrian
	var to := ped.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	var back := velocity.dot(dir) < -0.5                 # wer zurückweicht, wird nicht nach vorn gezogen
	if is_on_floor() and not back and not ped.dead and ped.on_feet():
		_lunge_left = clampf(dist - Balance.PUNCH_STAND, 0.0, Balance.PUNCH_LUNGE)
		_lunge_dir = dir
		_lunge_speed = _lunge_left / HandFight.hit_time(punch_kind)
	if hands.box != null:                                # Auftrag 67: Die Faust hält genau an der gezeichneten Haut
		var skin := _skin(ped, punch_kind)
		if not skin.is_empty():
			return clampf(float(skin["t"]) - _lunge_left, 0.46, 0.76)
	return clampf(dist - _lunge_left - 0.32, 0.5, 0.68)


## Wo die Faust dieses Schlags die Haut trifft (`BodyHit`): Fadenkreuz, beim Körperschlag etwas tiefer. Leer = daneben.
func _skin(ped: Pedestrian, kind: String) -> Dictionary:
	var low := HandBox.BODY_LOW if kind == "body" else 0.0
	var xf := camera.global_transform
	var from := xf * Vector3(0.0, -low, 0.0)
	return BodyHit.of_ped(ped, from, from - xf.basis.z * Balance.PUNCH_REACH, 0.03)


## Schritt in den Schlag und Rutschen der Getroffenen, dazu die Uhr der Schlagreihe.
func _step_punch(delta: float) -> void:
	_chain_t = maxf(_chain_t - delta, 0.0)
	if _lunge_left > 0.0:
		var step := minf(_lunge_speed * delta, _lunge_left)
		_lunge_left -= step
		if not can_act() or not is_on_floor() or move_and_collide(_lunge_dir * step) != null:
			_lunge_left = 0.0
	for i in range(_slides.size() - 1, -1, -1):
		var s: Dictionary = _slides[i]
		var ped := s["ped"] as Pedestrian if is_instance_valid(s["ped"]) else null
		s["left"] = float(s["left"]) - delta
		if ped == null or float(s["left"]) <= 0.0 or not ped.on_feet():
			_slides.remove_at(i)
			continue
		ped.move_and_collide((s["vel"] as Vector3) * delta)


## Was der Schlag trifft (Prüfskripte rufen das ohne Angaben: gerader Schlag).
func _resolve_punch(kind := "hook", side := 1, power := 0.0) -> void:
	var move := HandFight.data(kind)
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
		hands.strike_landed(0.6)
	var sat := Shot.seated_target(get_tree(), space, from, fwd, Balance.PUNCH_REACH, [get_rid()])      # sitzt in Bahn, Bus oder Auto (Auftrag 67)
	if not sat.is_empty():
		Sfx.play("punch", -4.0)
		hands.strike_landed(1.0 + 0.5 * power)
		var alive: bool = not (sat["collider"] as Node).dead()
		var res: Dictionary = (sat["collider"] as Node).take_punch(fwd, Balance.PUNCH_DAMAGE * fist_mult * (1.0 + power), global_position)
		if alive:
			Events.send("crime", {"kind": "kill" if bool(res.get("killed", false)) else "assault", "pos": global_position, "severity": 100 if bool(res.get("killed", false)) else 20})
		return
	var q := PhysicsRayQueryParameters3D.create(from, to, 8 | 1 | 4)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty() or not (hit["collider"] as Node).is_in_group(BodyHit.BODIES):
		var low := Shot.lying_target(get_tree(), from, fwd, Balance.PUNCH_REACH)       # Tritt auf einen Liegenden (Auftrag 65)
		if not low.is_empty():
			(low["ped"] as Pedestrian).touch_point = low["pos"]
			hit = {"collider": low["ped"]}
	if hit.is_empty():
		var sq := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.5
		sq.shape = sph
		sq.transform = Transform3D(Basis.IDENTITY, from + fwd * 1.2)
		sq.collision_mask = 8
		var res := space.intersect_shape(sq, 4)
		if res.is_empty():
			if hands.box != null:                        # Auftrag 67: Luftschlag, der Körper fällt ein Stück hinterher
				punch_cooldown = maxf(punch_cooldown, 0.0) + Balance.PUNCH_WHIFF
				hands.whiff(1.0 + 0.6 * power)
			return
		hit = {"collider": res[0]["collider"]}
	Sfx.play("punch", -4.0)
	hands.strike_landed(1.0 + 0.5 * power)
	var c: Object = hit["collider"]
	if c is Node3D and (c as Node).is_in_group(BodyHit.BODIES):
		# Richtung des Stoßes gehört zum Schlag: gerade nach hinten, beim Haken zur Seite, beim Aufwärtshaken nach oben
		var push: Vector3 = move["dir"]
		var flat := Vector3(fwd.x, 0.0, fwd.z).normalized()
		var d := flat * push.z + flat.cross(Vector3.UP) * push.x * (1.0 if side == 1 else -1.0) + Vector3.UP * push.y
		if hands.box != null and c is Pedestrian and (c as Pedestrian).on_feet():
			var skin := _skin(c as Pedestrian, kind)
			(c as Pedestrian).touch_part = String(skin["part"]) if not skin.is_empty() else ("torso" if kind == "body" else "head")
		punch_hit.emit(c, d.normalized())
		var ped := c as Pedestrian
		if ped != null and is_instance_valid(ped) and ped.on_feet() and not ped.is_protected() and float(move["push"]) > 0.0:
			d.y = 0.0
			_slides.append({"ped": ped, "vel": d.normalized() * float(move["push"]) / Balance.PUNCH_SLIDE_TIME, "left": Balance.PUNCH_SLIDE_TIME})
	elif c is Node and (c as Node).has_method("take_punch"):
		# Rad- und Rollerfahrer im Verkehr (Auftrag 55, `riders`): der Körper entscheidet, was der Schlag bewirkt
		var pd := fwd
		pd.y = 0.2
		(c as Node).call("take_punch", pd.normalized(), Balance.PUNCH_DAMAGE * fist_mult, global_position)


## Schaden vom Gegner. Deckung (rechte Maustaste, Blick zum Angreifer) fängt den Großteil ab.
func take_damage(amount: float, from_pos: Vector3) -> void:
	if GameState.down or invuln_left > 0.0:
		return
	hands.stop_smoke()                       # Auftrag 66: Ein Treffer schlägt ihm den Joint aus der Hand
	var a := amount
	if blocking or load_guard > 0.0:
		var to_att := from_pos - global_position
		to_att.y = 0.0
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		if to_att.length() > 0.01 and fwd.normalized().dot(to_att.normalized()) > 0.35:
			# ein Ding in beiden Händen steht zwischen dem Schlag und dem Körper (Auftrag 56)
			a *= 1.0 - (load_guard if load_guard > 0.0 else Balance.BLOCK_REDUCTION)
			if load_guard > 0.0 and load_guard_hit.is_valid():
				load_guard_hit.call(amount, from_pos)
			Sfx.play("block", -4.0)
			hands.block_hit(clampf(amount / Balance.PED_PUNCH_DAMAGE, 0.4, 1.6))
	GameState.hurt(a)
	damage_shake = 1.0
	if hands.motion != null:
		hands.motion.hurt((from_pos - global_position) * global_basis, clampf(a / Balance.PED_PUNCH_DAMAGE, 0.4, 1.3))
	Sfx.play("hit", -2.0)


## Kamerasprung eines Hiebs (Grad nach oben); die Mausrichtung bleibt, der Sprung klingt wieder ab. Schüsse gehen über `gun_recoil.fire`.
func kick_recoil(degrees: float) -> void:
	gun_recoil.kick(degrees)


func _place_head() -> void:
	head.rotation = Vector3(clampf(pitch + deg_to_rad(gun_recoil.pitch), deg_to_rad(-89), deg_to_rad(89)), deg_to_rad(gun_recoil.yaw), 0.0)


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
			if not c.has_method("enterable") or c.call("enterable"):      # Auftrag 66: weder brennend noch Wrack
				focus = "E  Einsteigen"
				focus_target = c
		elif c is Node and (c as Node).is_in_group("customers") and c.has_method("can_talk") and c.can_talk():
			focus = "E  Ansprechen"
			focus_target = c
		elif c is Node and (c as Node).is_in_group("dealer"):
			focus = "E  Mit %s reden" % (c as Node).get_meta("title", "Hein")     # Auftrag 56: mehrere Lieferanten
			focus_target = c
		elif c is Node and (c as Node).has_method("hijack") and (not c.has_method("enterable") or c.call("enterable")):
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
	elif event.is_action_pressed("interact") and is_instance_valid(focus_target) and can_act():
		# Auftrag 56: Eingaben kommen vor dem Physikschritt, der `focus_target` neu sucht; das Ziel kann am Ende des letzten Bildes freigegeben
		# worden sein. `!= null` gilt dann noch, und der Methodenaufruf darauf beendet das Spiel (Signal 11).
		var c := focus_target
		if c.has_meta("parked_car") or c.is_in_group("vehicles") or c.has_method("hijack"):
			request_enter.emit(c)
		else:
			interact.emit(c)
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("reset_player"):
		velocity = Vector3.ZERO

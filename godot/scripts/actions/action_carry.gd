class_name ActionCarry
extends Node
## Hochheben, Tragen, Schleppen und Werfen der losen Dinge der Straße (Auftrag 56): alles aus der Gruppe `physprops` mit einem
## `PhysProps.PropBody` (Tonnen, Stühle, Tische, Kästen, Hütchen, Aufsteller, Fahrräder, Kübel, auch der Kleinkram anderer Systeme).
## Was geht, entscheidet die Masse (`CarryBalance.class_of`): leicht (eine Hand oder locker mit beiden), mittel (beide Hände, kein
## Rennen), schwer (schleppen, umstoßen), zu schwer (ein Versuch, dann ein klares Nein).
##
## Beidhändig bleibt das Ding ein echter Körper: Er wird jeden Schritt zu der Stelle vor dem Bauch gezogen (Tempo statt Versetzen),
## stößt an Wände, Autos und andere Dinge und schwingt nach, je schwerer, desto träger. Klemmt er, weicht der Spieler zurück. Sein
## Bild hängt an den Händen (`Hands.start_carry`), die Hände folgen ihm. Kleines hängt an der rechten Hand, der Körper wartet versteckt.
## Ereignisse: `carry_started`, `carry_ended`, `carry_failed`, `thrown`; Treffer verteilt `ThrowHit`.

enum Step { NONE, LIFT, HOLD, LOWER, TRY }

var sys: ActionsSystem
var body: RigidBody3D                 # was gerade in den Händen ist (null = nichts)
var kind := ""
var mass := 0.0
var weight_class := ""
var two := false
var step := Step.NONE
var step_t := 0.0
var step_len := 0.3
var lifted_total := 0
var tried_total := 0
var last_thrown: RigidBody3D
var try_cd := 0.0
var _rot := Basis.IDENTITY            # Drehung des Dings gegenüber „steht vor mir“
var _at := Vector3.ZERO               # Ort seiner Mitte vor den Augen
var _com := Vector3.ZERO              # seine Mitte im eigenen Raum
var _from := Transform3D.IDENTITY     # Lage beim Zugreifen
var _keep := {}                       # Werte des Körpers vor dem Hochheben
var _stuck := 0.0
var _raised := 0.0
var _jolt := 0.0


func setup(owner_sys: ActionsSystem) -> void:
	sys = owner_sys
	sys.player.load_guard_hit = _on_guard_hit


func holding() -> bool:
	return body != null and is_instance_valid(body) and step != Step.TRY


func two_handed() -> bool:
	return holding() and two


## Kostet das Tragen gerade Kraft (dann erholt sich die Ausdauer nicht)?
func straining() -> bool:
	return (two_handed() and weight_class != "light") or step == Step.TRY


# ---------------------------------------------------------------------------------------------------- Suchen

## Das Ding genau im Fadenkreuz, sonst null.
func looked_at() -> RigidBody3D:
	if not CarryBalance.ENABLED or body != null:
		return null
	var hit: Dictionary = sys.look_ray(1 | 4 | PhysProps.LAYER, CarryBalance.PICK_RANGE + 0.4)
	return hit["collider"] as RigidBody3D if not hit.is_empty() and _liftable(hit["collider"]) else null


## Das Ding, das man gerade greifen würde: zuerst das im Blick, sonst das nächste vor den Füßen.
func nearest() -> RigidBody3D:
	if not CarryBalance.ENABLED or body != null:
		return null
	var cam: Camera3D = sys.player.camera
	var eye := cam.global_position
	var straight := looked_at()
	if straight != null:
		return straight
	var fwd := -cam.global_transform.basis.z
	var best: RigidBody3D = null
	var best_score := 1.0e9
	for n in sys.get_tree().get_nodes_in_group("physprops"):
		if not _liftable(n):
			continue
		var rb := n as RigidBody3D
		var to := _center(rb) - eye
		var d := to.length()
		if d > CarryBalance.PICK_RANGE + 0.3:
			continue
		var aim := fwd.dot(to / maxf(d, 0.01))
		if aim < 0.72:
			continue
		var score := d - aim * 2.0
		if score < best_score and _sees(eye, rb):
			best_score = score
			best = rb
	return best


## Sichtlinie bis zur Mitte des Dings; es selbst steht nie im Weg (Tische der Lokale liegen auch auf der Ebene der Welt).
func _sees(eye: Vector3, rb: RigidBody3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(eye, _center(rb), 1, [rb.get_rid()])
	return sys.game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _liftable(n: Variant) -> bool:
	if n == null or not is_instance_valid(n) or not (n is PhysProps.PropBody):
		return false
	var rb := n as RigidBody3D
	return rb.is_inside_tree() and not rb.is_queued_for_deletion() and not rb.freeze and rb.linear_velocity.length() < 2.5


static func _center(rb: RigidBody3D) -> Vector3:
	return rb.global_transform * (rb.center_of_mass if rb.center_of_mass_mode == RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM else Vector3.ZERO)


func hint() -> String:
	var rb := nearest()
	if rb == null:
		return "" if fruit_crate().is_empty() else "E  Obstkiste nehmen"
	var item := CarryBalance.name_of(String(rb.get("kind")))
	match CarryBalance.class_of(rb.mass):
		"heavy":
			return "E  %s schleppen" % item
		"too_heavy":
			return "E  %s anheben" % item
	return "E  %s hochheben" % item


# ---------------------------------------------------------------------------------------------------- Zugreifen

## E: das Ding vor dem Spieler nehmen. Gibt false zurück, wenn da nichts ist.
func on_interact() -> bool:
	if sys.player.focus != "" or not sys.throwing.usable():
		return false
	var rb := nearest()
	if rb == null and body == null and try_cd <= 0.0:
		var found := fruit_crate()
		if not found.is_empty():
			rb = (sys.game.get("physprops") as PhysProps).take_fruit_crate(found)
	return rb != null and pick_up(rb)


## Die Obstkiste der Auslage, auf die man gerade schaut (`PhysProps.fruit_crate_at`), sonst leer.
func fruit_crate() -> Dictionary:
	var props := sys.game.get("physprops") as PhysProps
	if not CarryBalance.ENABLED or body != null or props == null:
		return {}
	return props.fruit_crate_at(sys.look_ray(1 | 4 | PhysProps.LAYER, CarryBalance.PICK_RANGE + 0.4))


## Nimmt `rb` in die Hände. Zu schwere Dinge gibt es nur als Versuch (true, danach liegt es noch da).
func pick_up(rb: RigidBody3D) -> bool:
	if body != null or not _liftable(rb) or try_cd > 0.0:
		return false
	for n in rb.get_children():
		if n is ThrowHit:
			(n as ThrowHit).finish()              # liegt schon wieder: kein Geschoss mehr, die Ebenen sind zurück
	var cls := CarryBalance.class_of(rb.mass)
	var spec := _spec_of(rb, cls)
	body = rb
	kind = String(rb.get("kind"))
	mass = rb.mass
	weight_class = cls
	two = bool(spec["two"])
	_rot = spec["rot"]
	_at = spec["p"]
	_com = spec["com"]
	_from = rb.global_transform
	_stuck = 0.0
	_raised = 0.0
	_jolt = 0.0
	var hands: Hands = sys.player.hands
	var key: String = spec["key"]
	var ok: bool
	if two:
		ok = hands.start_carry(key, _picture(rb), spec["raw"], {"r": spec["r"], "l": spec["l"]}, {}, _frame)
	else:
		ok = hands.start_carry(key, _picture(rb), spec["raw"], {"r": spec["r"]}, spec["held"])
	if not ok:
		body = null
		return false
	step_t = 0.0
	if cls == "too_heavy":
		step = Step.TRY
		step_len = CarryBalance.TRY_TIME
		tried_total += 1
		sys.melee.spend(minf(CarryBalance.TRY_STAMINA, sys.melee.stamina))
		sys.player.load_speed = 0.0
		sys.player.load_sprint = false
		rb.visible = false
		return true
	hands.carry_mass = mass
	if two and hands.motion != null:
		hands.motion.effort(clampf(mass / 25.0, 0.15, 1.0), -1.0)      # in die Knie, bevor das Ding hochkommt
	step = Step.LIFT
	step_len = CarryBalance.lift_time(mass)
	lifted_total += 1
	_keep = {"layer": rb.collision_layer, "mask": rb.collision_mask, "gravity": rb.gravity_scale, "ccd": rb.continuous_cd, "monitor": rb.contact_monitor, "contacts": rb.max_contacts_reported, "damp": rb.angular_damp}
	rb.set_meta("carried", true)                 # wer Körper aufräumt, lässt diesen in Ruhe (`PhysProps`, Kleinkram)
	rb.visible = false
	rb.collision_layer = 0                       # weder Spieler noch Autos stoßen sich daran, es selbst stößt an die Welt
	if two:
		rb.collision_mask = CarryBalance.HOLD_MASK
		rb.sleeping = false
		rb.contact_monitor = true
		rb.max_contacts_reported = maxi(rb.max_contacts_reported, 4)
		rb.continuous_cd = true
		if cls != "heavy":
			rb.gravity_scale = 0.0
	else:
		rb.collision_mask = 0
		rb.freeze = true
	_load_player()
	Sfx.play("cloth", -5.0)
	Events.send("carry_started", {"kind": kind, "mass": mass, "class": cls, "pos": _from.origin})
	return true


func _load_player() -> void:
	var p: Player = sys.player
	var lifting := step == Step.LIFT or step == Step.LOWER
	p.load_speed = CarryBalance.LIFT_SPEED if lifting and two and weight_class != "light" else CarryBalance.speed_factor(mass)
	p.load_look = CarryBalance.look_factor(mass)
	p.load_sprint = weight_class == "light"
	p.load_guard = 0.0
	if two and weight_class != "heavy" and step == Step.HOLD:
		p.load_guard = CarryBalance.BLOCK_RAISED if p.blocking else CarryBalance.BLOCK_PASSIVE


func _unload_player() -> void:
	var p: Player = sys.player
	p.load_speed = 1.0
	p.load_look = 1.0
	p.load_sprint = true
	p.load_guard = 0.0
	p.hands.set_strain(0.0)


## Bild des Dings: seine Meshes, wie sie am Körper hängen.
static func _picture(rb: RigidBody3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Getragenes"
	for n in rb.find_children("*", "MeshInstance3D", true, false):
		var src := n as MeshInstance3D
		if src.get_parent() is BottleView:
			continue                             # Glas und Etikett gehören zum Bild der Flasche
		if src is BottleView:
			var bottle := BottleView.create((src as BottleView).variant)
			bottle.transform = rb.global_transform.affine_inverse() * src.global_transform
			root.add_child(bottle)
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = src.mesh
		mi.material_override = src.material_override
		for i in src.get_surface_override_material_count():
			mi.set_surface_override_material(i, src.get_surface_override_material(i))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = rb.global_transform.affine_inverse() * src.global_transform
		root.add_child(mi)
	return root


## Wie das Ding in den Händen liegt: aus `CarryBalance.KINDS`, was fehlt, aus seiner Kollisionsform.
func _spec_of(rb: RigidBody3D, cls: String) -> Dictionary:
	var k := String(rb.get("kind"))
	var data: Dictionary = CarryBalance.KINDS.get(k, {})
	var center := Vector3.ZERO
	var half := Vector3(0.15, 0.15, 0.15)
	for n in rb.get_children():
		var cs := n as CollisionShape3D
		if cs != null and cs.shape != null:
			var box := cs.shape.get_debug_mesh().get_aabb()
			var placed := cs.transform * box
			center = placed.get_center()
			half = placed.size * 0.5
			break
	var hand := String(data.get("hands", ""))
	var both := hand == "two" if hand != "" else (minf(half.x, half.z) > 0.055 or rb.mass > 1.5)
	if cls == "heavy" or cls == "too_heavy":
		both = true
	if not both:
		var held_key := k if CarryBalance.HELD.has(k) else "can"
		var held: Dictionary = (CarryBalance.HELD[held_key] as Dictionary).duplicate()
		var grip: Dictionary = (CarryBalance.GRIPS[held_key] as Dictionary).duplicate()
		var raw := CarryBalance.raw_shapes(CarryBalance.SHAPES[held_key])
		var key := held_key
		if held_key != k:
			# unbekanntes Kleinzeug: wie eine Dose um seine Mitte fassen
			var r := clampf(minf(half.x, half.z), 0.012, 0.045)
			raw = CarryBalance.raw_shapes([["rod", center - Vector3(0, half.y, 0), center + Vector3(0, half.y, 0), r, r]])
			grip["palm"] = Vector3(-0.055, -0.026 - r, -0.08)
			grip.erase("real_palm")
			grip["at"] = center
			key = "klein_%d_%d" % [roundi(r * 200.0), roundi(center.y * 50.0)]
		return {"two": false, "key": key, "raw": raw, "r": grip, "l": {}, "held": held, "rot": Basis.IDENTITY, "p": Vector3.ZERO, "com": center}
	var tilt: Vector3 = data.get("rot", Vector3.ZERO)
	var base := Basis.from_euler(Vector3(deg_to_rad(tilt.x), deg_to_rad(tilt.y), deg_to_rad(tilt.z)), EULER_ORDER_XYZ)
	# von der Seite nehmen, die dem Spieler zugewandt ist: ganze Vierteldrehungen (feste Griffe: nur vorn oder hinten)
	var rel := wrapf(rb.global_rotation.y - sys.player.global_rotation.y - deg_to_rad(tilt.y), -PI, PI)
	var known: bool = data.has("grip")
	var quarter := roundi(rel / (PI if known and k != "table" else PI * 0.5)) * (2 if known and k != "table" else 1)
	if k == "bin240":
		quarter = 0                                  # der Bügel der Tonne ist hinten: Man fasst sie immer dort
	var turn := Basis(Vector3.UP, quarter * PI * 0.5)
	var rot := base * turn
	var seen := (turn.inverse() * half).abs() if not known else half         # halbe Maße, wie der Spieler sie sieht
	var side_x := (turn * half).abs().x
	var p: Vector3 = data.get("p", Vector3(0, -0.3 - seen.y, -0.4 - (turn * half).abs().z))
	var point: Vector3 = data.get("grip", Vector3.ZERO)
	var over := bool(data.get("over", false))
	var grips := {}
	for side in 2:
		var sx := -1.0 if side == 0 else 1.0
		var at: Vector3
		if known and String(data.get("span", "x")) == "z":
			at = turn.inverse() * Vector3(point.x, point.y, point.z * sx)
			at.y += at.z * float(data.get("slope", 0.0))        # schräges Rohr
		elif known:
			at = turn.inverse() * Vector3(point.x * sx, point.y, point.z)
		else:
			at = center + turn.inverse() * Vector3(side_x * sx, half.y * 0.1, 0.0)
		var inv := rot.inverse()
		var g: Dictionary
		if over:
			# von oben um eine Stange: Handrücken nach oben, Handgelenk zum Körper
			g = {"x": inv * Vector3(1, 0, 0), "z": inv * Vector3(0.0, 0.25, 0.97), "palm": Vector3(0.0, -0.043, -0.085), "at": at}
		else:
			# flache Hand an die Seite, Daumen oben, Finger nach vorn und leicht nach unten
			g = {"x": inv * Vector3(0, -sx, 0), "z": inv * Vector3(0.22 * sx, 0.12, 0.96), "palm": Vector3(0.0, -0.027, -0.078), "at": at}
		grips["l" if side == 0 else "r"] = g
	var shape_list: Array = data.get("shapes", [["box", center, half]])
	return {"two": true, "key": "%s_%d" % [k, posmod(quarter, 4)], "raw": CarryBalance.raw_shapes(shape_list), "r": grips["r"], "l": grips["l"], "held": {}, "rot": rot, "p": p, "com": center}


# ---------------------------------------------------------------------------------------------------- Tragen

## Wo das Ding gerade sein soll (Welt).
func _target() -> Transform3D:
	var p: Player = sys.player
	var yaw := Basis(Vector3.UP, p.rotation.y)
	if weight_class == "heavy" or weight_class == "too_heavy":
		var lean := Basis(Vector3.RIGHT, deg_to_rad(9.0))          # leicht zum Körper gekippt, wie man eine Tonne zieht
		var b0 := yaw * lean * _rot
		var foot := p.global_position + yaw * Vector3(0, 0, _at.z)
		return Transform3D(b0, foot + Vector3(0, 0.02, 0) - (b0 * Vector3(_com.x, 0.0, _com.z)))
	var nod := Basis(Vector3.RIGHT, clampf(p.pitch * CarryBalance.PITCH_FOLLOW, -0.45, 0.5))
	var c := smoothstep(0.0, 1.0, p.hands.carry_charge)
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(16.0 * c + 12.0 * _raised))
	var b := yaw * nod * tilt * _rot
	var going := clampf(Vector2(p.velocity.x, p.velocity.z).length() / Player.WALK_SPEED, 0.0, 1.0)
	var walk := sin(p.bob_t) * 0.016 * going
	var side := 0.0
	if p.hands.motion != null:
		# Gewicht: Bei jedem Schritt sackt das Ding schnell durch und kommt langsam wieder hoch, etwas später als der Körper
		var ph := p.bob_t - 0.55
		walk = sin(ph + 0.55 * cos(ph)) * lerpf(0.012, 0.024, clampf(mass / 25.0, 0.0, 1.0)) * going
		side = sin(p.bob_t * 0.5) * 0.009 * going
	var off := _at + Vector3(side, 0.14 * c + 0.3 * _raised + walk, 0.1 * c + 0.05 * _raised + _jolt)
	var eye := p.global_position + Vector3(0, Player.EYE_HEIGHT, 0)
	return Transform3D(b, eye + yaw * nod * off - b * _com)


## Lage für das Bild und die Hände: der Körper, um den Weg des Spielers in diesem Schritt vorausgerechnet.
func _frame() -> Transform3D:
	if body == null or not is_instance_valid(body):
		return Transform3D.IDENTITY
	var xf := body.global_transform
	if step == Step.TRY:
		var pull := sin(minf(step_t / step_len, 1.0) * PI)
		xf.origin += Vector3(sin(step_t * 71.0) * 0.003, 0.012 * pull + cos(step_t * 57.0) * 0.002, 0.0) * pull
		return xf
	xf.origin += sys.player.get_real_velocity() * sys.get_physics_process_delta_time()
	return xf


func tick(delta: float) -> void:
	try_cd = maxf(try_cd - delta, 0.0)
	if body == null:
		return
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion():
		_lost()
		return
	var p: Player = sys.player
	step_t += delta
	var hands: Hands = p.hands
	if step == Step.TRY:
		hands.carry_grab = clampf(step_t / 0.22, 0.0, 1.0) if step_t < step_len - 0.16 else clampf((step_len - step_t) / 0.16, 0.0, 1.0)
		hands.set_strain(sin(clampf(step_t / step_len, 0.0, 1.0) * PI))
		if step_t >= step_len:
			_fail()
		return
	if two and (p.weapon_drawn or p.melee_drawn or hands.is_busy() or hands.carry_key == ""):
		release(Vector3.ZERO)                        # wer eine Waffe zieht oder telefoniert, lässt los
		return
	if not two:
		hands.carry_grab = move_toward(hands.carry_grab, 1.0, delta / 0.2)
		body.global_position = p.global_position + Vector3(0, 0.9, 0)      # der versteckte Körper wandert mit
		if step == Step.LIFT and step_t >= step_len:
			step = Step.HOLD
		_load_player()
		return
	_raised = move_toward(_raised, 1.0 if p.blocking and step == Step.HOLD and weight_class != "heavy" else 0.0, delta * 5.0)
	_jolt = move_toward(_jolt, 0.0, delta * 0.7)
	var want := _target()
	match step:
		Step.LIFT:
			var u := clampf(step_t / step_len, 0.0, 1.0)
			hands.carry_grab = clampf(u / CarryBalance.GRAB_SHARE, 0.0, 1.0)
			var lift := smoothstep(CarryBalance.GRAB_SHARE * 0.8, 1.0, u)
			want = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(want.basis.get_rotation_quaternion(), lift)), _from.origin.lerp(want.origin, lift))
			if u >= 1.0:
				step = Step.HOLD
				step_t = 0.0
		Step.LOWER:
			var v := clampf(step_t / step_len, 0.0, 1.0)
			var low := _ground_below(want.origin) - want.origin.y
			want.origin.y += low * smoothstep(0.0, 1.0, v)
			var flat := Basis(Vector3.UP, want.basis.get_euler(EULER_ORDER_YXZ).y)
			want.basis = Basis(want.basis.get_rotation_quaternion().slerp(flat.get_rotation_quaternion(), v))
			if v >= 1.0:
				release(Vector3.ZERO)
				return
	_pull(want, delta)
	_load_player()
	hands.set_strain(CarryBalance.burden(mass) * (0.25 if weight_class != "heavy" else 0.5) * (1.6 - sys.melee.stamina / ActionsBalance.STAMINA_MAX))
	if straining() and step == Step.HOLD:
		var moving := clampf(Vector2(p.velocity.x, p.velocity.z).length() / (Player.WALK_SPEED * p.load_speed), 0.0, 1.0)
		var cost := CarryBalance.STAMINA_DRAG * moving if weight_class == "heavy" else CarryBalance.STAMINA_PER_KG * mass * lerpf(CarryBalance.STAMINA_IDLE, 1.0, moving)
		sys.melee.spend(minf(cost * delta, sys.melee.stamina))
		if sys.melee.stamina <= 0.5:
			_say("Keine Kraft mehr")
			put_down()


## Zieht den Körper mit seinem Tempo zum Ziel: So hält ihn jede Wand auf.
func _pull(want: Transform3D, delta: float) -> void:
	var p: Player = sys.player
	var b := CarryBalance.burden(mass)
	var k := lerpf(CarryBalance.FOLLOW_LIGHT, CarryBalance.FOLLOW_HEAVY, b)
	var err := want * _com - body.global_transform * _com
	var pv := p.get_real_velocity()
	var touching := body.get_contact_count() > 0
	body.sleeping = false
	if weight_class == "heavy":
		var flat := Vector3(err.x, 0.0, err.z)
		var v := (flat * 8.0).limit_length(3.0) + Vector3(pv.x, 0.0, pv.z) * 0.9
		var climb := body.linear_velocity.y
		if touching and flat.length() > 0.16:
			climb = maxf(climb, 1.1)                   # über die Bordsteinkante hebeln
		body.linear_velocity = Vector3(v.x, climb, v.z)
	else:
		body.linear_velocity = pv + (err * k).limit_length(CarryBalance.FOLLOW_MAX)
	var dq := (want.basis.get_rotation_quaternion() * body.global_basis.get_rotation_quaternion().inverse()).normalized()
	if dq.w < 0.0:
		dq = -dq
	var ang := dq.get_angle()
	body.angular_velocity = (dq.get_axis() * ang * k * 0.8).limit_length(12.0) if ang > 0.001 else Vector3.ZERO
	# klemmt es an einer Wand, bleibt für den Spieler dahinter kein Platz
	var ahead := body.global_transform * _com - p.global_position
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > 0.05 else -p.global_transform.basis.z
	var squeeze := err.dot(ahead)
	if touching and step == Step.HOLD and squeeze > CarryBalance.PUSH_BACK_FROM:
		p.move_and_collide(-ahead * minf(squeeze - CarryBalance.PUSH_BACK_FROM * 0.5, 0.09))
	_stuck = _stuck + delta if err.length() > CarryBalance.STUCK_DROP and step == Step.HOLD else 0.0
	if _stuck > 0.3:
		release(Vector3.ZERO)                          # hängt fest: Es rutscht aus den Fingern


func _ground_below(at: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.6, 0), at + Vector3(0, -3.0, 0), 1)
	var hit: Dictionary = sys.game.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y + 0.02 if not hit.is_empty() else sys.player.global_position.y + 0.02


## Ein Schlag traf das Ding statt den Körper: Es ruckt, und Glas in der Hand zerspringt nicht (es ist ja kleiner als die Deckung).
func _on_guard_hit(amount: float, _from_pos: Vector3) -> void:
	_jolt = clampf(amount * 0.008, 0.03, 0.12)
	Sfx.play("thud", -4.0)
	Events.send("carry_blocked", {"kind": kind, "amount": amount})


# ---------------------------------------------------------------------------------------------------- Loslassen

## G: sanft abstellen (Kleines fällt gleich vor die Füße).
func put_down() -> void:
	if not holding() or step == Step.LOWER:
		return
	if not two or weight_class == "heavy":
		release(Vector3.ZERO)
		return
	step = Step.LOWER
	step_t = 0.0
	step_len = CarryBalance.lift_time(mass) * 0.7


## Lässt das Ding hier und jetzt los, mit dem Tempo `vel` (Null: es fällt).
func release(vel: Vector3) -> RigidBody3D:
	if body == null:
		return null
	var rb := body if is_instance_valid(body) else null
	var was_try := step == Step.TRY
	var small := not two
	two = false
	body = null
	step = Step.NONE
	sys.player.hands.stop_carry()
	_unload_player()
	if rb == null:
		return null
	rb.visible = true
	if was_try:
		return rb
	rb.collision_layer = int(_keep["layer"])
	rb.collision_mask = int(_keep["mask"])
	rb.gravity_scale = float(_keep["gravity"])
	rb.contact_monitor = bool(_keep["monitor"])
	rb.max_contacts_reported = int(_keep["contacts"])
	rb.continuous_cd = bool(_keep["ccd"])
	rb.remove_meta("carried")
	if small:
		var cam: Camera3D = sys.player.camera
		var fwd := -cam.global_transform.basis.z
		var out := cam.global_position + fwd * 0.45 + cam.global_transform.basis.x * 0.18 - cam.global_transform.basis.y * 0.15
		if not sys.los(cam.global_position, out):
			out = cam.global_position + fwd * 0.1
		rb.global_transform = Transform3D(Basis(Vector3.UP, sys.player.rotation.y), out - _com)
		rb.freeze = false
	rb.sleeping = false
	rb.linear_velocity = vel
	rb.angular_velocity = Vector3.ZERO
	Events.send("carry_ended", {"kind": kind, "pos": rb.global_position, "thrown": vel.length() > 0.5})
	return rb


## Werfen nach `held` Sekunden Ausholen; Schweres wird nur umgestoßen. Gibt den Körper zurück.
func throw_now(held: float) -> RigidBody3D:
	if not holding() or step == Step.LIFT and step_t < step_len * 0.8:
		return null
	var p: Player = sys.player
	var was_kind := kind
	var was_two := two
	var m := mass
	var vel := launch_velocity(held)
	var tip := weight_class == "heavy"
	sys.melee.spend(minf(CarryBalance.TIP_STAMINA if tip else CarryBalance.THROW_STAMINA_PER_KG * m, sys.melee.stamina))
	var rb := release(vel)
	if rb == null:
		return null
	if tip:
		var top := rb.global_transform * Vector3(_com.x, _com.y * 1.8, _com.z)
		var push := Vector3(vel.x, 0.0, vel.z)
		rb.linear_velocity = push * 0.35
		rb.apply_impulse(push * m * 0.65, top - rb.global_position)
	else:
		var spin := p.camera.global_transform.basis.x
		rb.angular_velocity = -spin * (5.0 if not was_two else 2.2 / (1.0 + m * 0.08))
	ThrowHit.arm(rb, was_kind, p.global_position)
	last_thrown = rb
	if was_two:
		p.hands.shove()
		if p.hands.motion != null:
			p.hands.motion.effort(clampf(m / 25.0, 0.2, 1.0), 1.0)
	else:
		p.hands.punch(1, "throw")
	Sfx.play("whoosh", -4.0 if not tip else -8.0)
	Events.send("thrown", {"kind": was_kind, "speed": vel.length(), "mass": m})
	return rb


func launch_velocity(held: float) -> Vector3:
	var p: Player = sys.player
	var fwd := -p.camera.global_transform.basis.z
	if weight_class == "heavy":
		return Vector3(fwd.x, 0.0, fwd.z).normalized() * CarryBalance.TIP_SPEED
	var speed := CarryBalance.throw_speed(mass, held)
	return fwd * speed + Vector3.UP * speed * (CarryBalance.THROW_LIFT if two else ActionsBalance.THROW_ARC) + Vector3(p.velocity.x, 0.0, p.velocity.z) * 0.6


func launch_origin() -> Vector3:
	var cam: Camera3D = sys.player.camera
	if two and holding():
		return body.global_transform * _com
	return cam.global_position - cam.global_transform.basis.z * 0.45 + cam.global_transform.basis.x * 0.18


## Alles sofort fallen lassen (Einsteigen, Sterben, Festnahme, neues Spiel, Laden).
func drop_all() -> void:
	if body != null:
		release(Vector3.ZERO)


func _lost() -> void:
	body = null
	two = false
	step = Step.NONE
	sys.player.hands.stop_carry()
	_unload_player()


func _fail() -> void:
	var text := "Zu schwer: %s, %d kg" % [CarryBalance.name_of(kind), roundi(mass)]
	var k := kind
	var m := mass
	release(Vector3.ZERO)
	try_cd = CarryBalance.TRY_COOLDOWN
	Sfx.play("deny", -6.0)
	_say(text)
	Events.send("carry_failed", {"kind": k, "mass": m})


func _say(text: String) -> void:
	var hud: Variant = sys.game.get("hud")
	if hud != null and (hud as Object).has_method("toast"):
		(hud as Object).call("toast", text, "warn")

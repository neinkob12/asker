class_name Vehicle
extends VehicleBody3D
## Fahrbares Auto: VehicleBody3D mit vier Rädern an echter Federung (VehicleWheel3D), Lenkung, Bremse, Handbremse.
## Verfolgerkamera als eigener Rig.
##
## Auftrag 55 (Strang `physics`): Reifenhaftung mit Schräglauf und Gewichtsverlagerung, Stabilisator, tempoabhängige Lenkung,
## Handbremse mit ausbrechendem Heck, Getriebe mit Drehzahl, ABS, Roll- und Luftwiderstand; Kollisionsfolgen (Schwere aus dem
## Aufprall, Teile, Glas, platte Reifen, Brand und Explosion, Fahrer verletzt). Alle Zahlen in `physics_balance.gd`
## (Schalter `*_ENABLED`), Beschreibung `godot/docs/fahrphysik.md`.


const MAX_SPEED := 40.0            # m/s, Gas wird darüber abgeregelt
const ACCEL := 3.2               # Motorkraft je kg (Godot-Einheit, abgestimmt mit tools/check_vehicle.gd)
const GRAVITY := 9.8

## Schadensstufen aus dem Aufprall (m/s, siehe `PhysicsBalance.SEVERITY_*`)
enum Severity { NONE, SCRATCH, DENT, HEAVY, SEVERE, TOTAL }

var model_name := "klein"
var driven := false
var wheels: Array[VehicleWheel3D] = []
var wheel_specs: Array = []
var spec: Dictionary
var steer_value := 0.0
var cam_rig: Node3D
var cam: Camera3D
var cam_yaw := 0.0
var cam_orbit := Vector2.ZERO       # Mausversatz, kehrt zurück
var orbit_idle := 0.0
var headlights: Array[SpotLight3D] = []
var size := Vector3.ONE
var test_input := Vector2(INF, 0)   # nur für Prüfskripte: (Gas, Lenkung) statt Tastatur
var test_hand := false              # nur für Prüfskripte: Handbremse (wirkt nur mit `test_input`)
var test_brake := 0.0               # nur für Prüfskripte: Fußbremse 0..1 zusätzlich zum Gas (bremst, ohne rückwärts zu fahren)

# --- Schaden (Balance.CAR_*) ---
signal damaged(amount: float, total: float)
## Harter Aufprall (Auftrag 55): `impact` in m/s (Geschwindigkeitssprung am Auto), `collider` das getroffene Ding (kann null sein).
signal crashed(impact: float, collider: Object)
signal exploded(vehicle: Vehicle)
signal burning_started(vehicle: Vehicle)
var damage := 0.0                   # 0 heil .. 100 Schrott
var damage_front := 0.0
var damage_rear := 0.0
var pull := 0.0                     # −1 .. 1: Auto zieht zu dieser Seite (Schaden vorn, links/rechts)
var body_mi: MeshInstance3D
var car_damage: CarDamage
var smoke: CPUParticles3D
var night_amount := 0.0
var shake := 0.0
var last_impact := 0.0              # letzte Aufprallgeschwindigkeit (m/s), für Prüfskripte
var last_severity := 0              # `Severity` des letzten Unfalls
var _vhist: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]   # Geschwindigkeiten der letzten Bilder
var _had_hit_contact := false
var _touches_car := false           # berührt gerade ein anderes Fahrzeug (Ebene 4)
var _perched_t := 0.0               # so lange hängt das Auto schon mit Gas auf einem anderen
var _hit_cooldown := 0.0
var _clock := 0.0
var top_speed := MAX_SPEED           # m/s, je Modell (`CarModels.SPECS`)
var braking := false                 # Bremslicht an
var _attach: Array[float] = []       # Höhe des oberen Federpunkts je Rad: im Stand liegt das Auto damit genau auf y = 0 (Auftrag 56)
var _stiff := 70.0
## Godot misst die Federlänge verkürzt: Von jedem Zentimeter, den das Rad einfedert, zählen nur L / (L + r) (L = Federlänge + Radius r;
## ausgemessen, gilt für jede Härte, Masse und Radgröße). Die Feder ist also um diesen Faktor weicher, und das Rad im Bild hängt zu tief.
var _ray_gain := 0.6
var _brake_lit := false
var _cam_pull := 0.0
var _cam_roll := 0.0
var _cam_slip := 0.0
var _motor: AudioStreamPlayer
var _vis := Vector3.ZERO             # Nicken (x), Heben (y), Wanken (z) des Aufbaus, nur fürs Bild
var _vis_v := Vector3.ZERO
var _last_vel := Vector3.ZERO
var _smoke_heavy := false
var _lf := 1.0                      # Helligkeitsfaktor der Scheinwerfer (links, rechts)
var _rf := 1.0

# --- Fahrmodell (Auftrag 55) ---
var gear := 1                       # −1 rückwärts, 1..GEAR_COUNT vorwärts
var engine_rpm := 0.0               # 0 Leerlauf .. 1 Höchstdrehzahl (für den Motorton)
var _slip_was := 0.0
var _free_vel := Vector3.ZERO        # Tempo und Drehung im letzten Bild ohne Kontakt eines Rades mit einer senkrechten Kante
var _free_spin := Vector3.ZERO
var slip_angle := 0.0               # rad, Winkel zwischen Fahrtrichtung und Wagenlängsachse (Drift), mit Vorzeichen
var v_long := 0.0                   # m/s vorwärts (negativ rückwärts)
var v_lat := 0.0                    # m/s seitwärts (positiv nach rechts)
var yaw_rate := 0.0                 # rad/s um die Hochachse (positiv: Linkskurve)
var a_long := 0.0                   # m/s², positiv beim Beschleunigen
var a_lat := 0.0                    # m/s², positiv nach rechts
var grip_front := 1.0               # Haftung der Vorder- und Hinterachse (Anteil, 1 = volle Haftung)
var grip_rear := 1.0
var max_slip_ratio := 0.0           # größter gemessener Radschlupf beim Bremsen (Prüfzahl)
var abs_active := false             # ABS greift gerade ein
var has_abs := true
var skidding := false               # mindestens ein Rad blockiert (ohne ABS) oder die Achse rutscht ganz
var handbrake_on := false
var front_z := -1.5
var rear_z := 1.5
var roll_angle := 0.0               # rad, Wanken des Chassis (positiv: rechte Seite oben)
var contacts := 4                   # Räder mit Bodenkontakt
var _shift_t := 0.0
var _torque_now := 0.7
var _hand_amt := 0.0
var _roll_free := 0.0               # Sekunden ohne Stabilisator nach einem Gewaltstoß
var _brake_in := 0.0
var wheel_views: Array[CarWheel] = []        # die Räder im Bild
var _wheel_rate: Array[float] = [0.0, 0.0, 0.0, 0.0]     # Drehtempo je Rad (rad/s, positiv = vorwärts)
var _wheel_ground: Array[float] = [1.0, 1.0, 1.0, 1.0]   # geglättete Haftung je Rad (Prüfzahlen)
var wheel_slip: Array[float] = [0.0, 0.0, 0.0, 0.0]      # so stark radiert der Reifen (0..1): Spur, Rauch, Quietschen (Auftrag 67, `details/car_marks.gd`)
var _sag := Vector3.ZERO             # Neigung des Aufbaus über platten Reifen (`CarSag`)
var _sag_goal := Vector3.ZERO
var _flat_pace := 1.0                # platte Reifen drücken die Höchstgeschwindigkeit
var _decel := 0.0                    # geglättete Verzögerung (m/s²)

# --- Unfallfolgen (Auftrag 55) ---
var wheel_flat: Array[bool] = [false, false, false, false]
var wrecked := false                # Totalschaden: Motor tot
var flooded := false                # im Rhein: Motor aus, niemand steigt mehr ein (Auftrag 67, setzt `floaters.gd`)
var _firm := Transform3D.IDENTITY    # hier stand es zuletzt auf allen Rädern (`_catch_fall`)
var _has_firm := false
var _firm_t := 0.0
var burning := false
var has_exploded := false
var lost_parts: Dictionary = {}     # abgefallene Teile ("bumper_f", "bumper_r", "door_l", "door_r")
var glass_level := 0                # 0 heil, 1 gesprungen, 2 heraus
var paint_color := Color.WHITE
var _fire_t := 0.0
var _burn_t := 0.0
var fire: Blaze                      # das Feuer (Auftrag 66): Flammen, Hitze, Löschen
@warning_ignore("unused_private_class_variable")
var _flames: CPUParticles3D:
	get:
		return fire.flames() if fire != null and is_instance_valid(fire) else null
@warning_ignore("unused_private_class_variable")
var _fire_light: OmniLight3D:
	get:
		return fire.light if fire != null and is_instance_valid(fire) else null
var burn: CarBurn                    # so brennt die Karosserie ab (Auftrag 66)
var wreck: CarWreck                  # Gerippe und lose Teile nach dem Knall
var _warned := false
var _doused := false                 # gelöscht oder ausgebrannt: fängt nicht von selbst wieder an
var engine_stage := 0                # Zustand des Motors aus dem System `carfire`: 0 heil, 1 heller, 2 dunkler Rauch
var _rng := RandomNumberGenerator.new()
var _cam_kick := 0.0
var _tunnel_t := 0.0
static var _serial := 0
const WHEEL_SIGN := -1.0             # Vorzeichen von `VehicleWheel3D.get_rpm`: vorwärts = negativ (gemessen, `check_car_looks`)


func setup(model: String, paint: Color) -> void:
	model_name = model
	paint_color = paint
	spec = CarModels.SPECS[model]
	var info := CarModels.parts(model)
	var aabb: AABB = info["aabb"]
	size = aabb.size
	mass = spec["mass"]
	top_speed = float(spec.get("top", MAX_SPEED))
	_serial += 1
	_rng.seed = Balance.WORLD_SEED + _serial * 7919
	has_abs = PhysicsBalance.ABS_ENABLED and PhysicsBalance.ABS_MODELS.has(model)
	add_to_group("vehicles")
	can_sleep = false
	collision_layer = 4
	# Ebene 8 (Passanten, bewegte Kapseln) ist bewusst NICHT in der Maske: Eine Kapsel, die in das stehende Auto läuft, schob es sonst
	# wie einen unendlich schweren Körper weg (Rückmeldung des Spielers). Treffer, Schieben und Überrollen rechnet das System `impact`
	# aus dem Tempo (Massenverhältnis, Impuls aufs Auto); ohne `impact` fährt das Auto durch Passanten.
	# 128: Festes am Straßenrand (`FindsChunks.STREET_LAYER`, Schaltkasten). Dass nur der Kasten das Auto kennt, reicht unter Jolt nicht immer.
	collision_mask = 1 | 4 | 16 | 128
	continuous_cd = true        # Auftrag 63: Bei 100 km/h springt der Wagen 46 cm je Schritt, mit der Ecke rutschte er sonst durch Laternen und Masten
	contact_monitor = true
	max_contacts_reported = 6
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, PhysicsBalance.COM_HEIGHT, 0.0)
	if PhysicsBalance.RESIST_ENABLED:
		linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE      # kein Dämpfen aus den Projekteinstellungen (0,1 je s): Rollwiderstand und Luftwiderstand rechnen wir selbst
		linear_damp = 0.0
	else:
		linear_damp = 0.05
	angular_damp = 0.6
	# Karosserie
	var mi := MeshInstance3D.new()
	var body_mesh := info["body"] as ArrayMesh
	car_damage = make_damage()
	car_damage.setup(body_mesh, paint, aabb)       # eigene Kopie je Auto: Lackfarbe und Beulen gehören nur diesem Fahrzeug
	mi.mesh = car_damage.mesh
	add_child(mi)
	body_mi = mi
	# Kollision: Rumpf und Aufbau mit dem gezeichneten Umriss, runde Ecken und ohne Spiegel (Auftrag 66, docs/kontakt.md)
	var roof_y := maxf(aabb.end.y - 0.03, 1.05)          # Auftrag 56: bis zum echten Dach
	for shape: ConvexPolygonShape3D in CarOutline.shapes(model, roof_y):
		var cs := CollisionShape3D.new()
		cs.shape = shape
		add_child(cs)
	# Räder. Achsen zuerst: Die Vorderachse trägt weniger oder mehr als die Hintere, danach richtet sich, wie weit ihre Feder im Stand
	# einsinkt. Der obere Federpunkt sitzt genau so, dass das stehende Auto auf ebenem Boden waagerecht auf y = 0 liegt (Auftrag 56).
	var fz := 0.0
	var fn := 0
	var rz := 0.0
	var rn := 0
	for w in info["wheels"]:
		if w["steer"]:
			fz += float(w["pos"].z)
			fn += 1
		else:
			rz += float(w["pos"].z)
			rn += 1
	if fn > 0:
		front_z = fz / fn
	if rn > 0:
		rear_z = rz / rn
	_stiff = PhysicsBalance.SUSP_STIFFNESS * float(spec.get("stiff", 1.0))
	var radius: float = float(info["wheels"][0]["radius"])
	_ray_gain = (PhysicsBalance.SUSP_REST + radius) / (PhysicsBalance.SUSP_REST + 2.0 * radius)
	var keff := _stiff * _ray_gain
	var crit := sqrt(keff)
	var share_f := clampf(rear_z / maxf(rear_z - front_z, 0.5), 0.2, 0.8)
	for w in info["wheels"]:
		var wheel := VehicleWheel3D.new()
		wheel.wheel_radius = w["radius"]
		wheel.wheel_rest_length = PhysicsBalance.SUSP_REST
		wheel.suspension_travel = PhysicsBalance.SUSP_TRAVEL
		wheel.suspension_stiffness = _stiff
		wheel.suspension_max_force = mass * 14.0
		wheel.damping_compression = PhysicsBalance.SUSP_COMPRESSION * crit
		wheel.damping_relaxation = PhysicsBalance.SUSP_RELAXATION * crit
		wheel.wheel_friction_slip = PhysicsBalance.GRIP_BASE
		wheel.wheel_roll_influence = 0.12
		wheel.use_as_steering = w["steer"]
		wheel.use_as_traction = not w["steer"]
		var sag := GRAVITY * (share_f if w["steer"] else 1.0 - share_f) * 0.5 / keff
		var attach_y: float = float(w["radius"]) + PhysicsBalance.SUSP_REST - sag
		_attach.append(attach_y)
		wheel.position = Vector3(w["pos"].x, attach_y, w["pos"].z)
		add_child(wheel)
		wheels.append(wheel)
		wheel_specs.append(w)
		var shown := CarWheel.new()               # das Rad im Bild hängt am Auto, nicht am drehenden Physik-Rad (Auftrag 63)
		add_child(shown)
		shown.setup(w)
		shown.position = wheel.position
		wheel_views.append(shown)
	# Scheinwerfer
	for sx in [-0.62, 0.62]:
		var l := SpotLight3D.new()
		l.position = Vector3(sx * size.x * 0.5, 0.7, -size.z * 0.5)
		l.rotation = Vector3(deg_to_rad(-4), 0, 0)
		l.spot_range = 42.0
		l.spot_angle = 34.0
		l.spot_angle_attenuation = 1.3
		l.light_energy = 0.0
		l.light_color = Color(1.0, 0.95, 0.82)
		add_child(l)
		headlights.append(l)
	# Kamera-Rig (eigenständig, folgt in _physics_process)
	cam_rig = Node3D.new()
	cam_rig.top_level = true
	add_child(cam_rig)
	cam = Camera3D.new()
	cam.fov = PhysicsBalance.CAM_FOV
	cam.near = 0.1
	cam.far = 900.0
	cam_rig.add_child(cam)


## Setzt das Auto so hin, wie es stehen (oder rollen) würde: Lage und Neigung im Gleichgewicht der Federn auf dem Boden, der unter den
## vier Rädern gemessen wird, Tempo sofort übernommen, der Aufbau ruhig. So wackelt beim Einsteigen nichts (Auftrag 56). `xf`: Lage der
## Kulisse (Ursprung am Boden), `ignore`: Körper, die gerade verschwinden (die Kulisse selbst). Ohne Boden in Reichweite fällt das Auto.
func place(xf: Transform3D, vel := Vector3.ZERO, ignore: Array[RID] = []) -> bool:
	_has_firm = false                          # umgesetzt: die alte Stelle gilt nicht mehr (`_catch_fall`)
	global_transform = xf.orthonormalized()
	linear_velocity = vel
	angular_velocity = Vector3.ZERO
	_last_vel = vel
	_free_vel = vel
	_free_spin = Vector3.ZERO
	_vis = Vector3.ZERO
	_vis_v = Vector3.ZERO
	for i in _vhist.size():
		_vhist[i] = vel
	if not is_inside_tree():
		return false
	var skip: Array[RID] = [get_rid()]
	skip.append_array(ignore)
	var space := get_world_3d().direct_space_state
	var pose := global_transform
	var keff := _stiff * _ray_gain
	var gaps: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var ok := false
	for step in 10:
		var found := 0
		var lift := INF
		var r0 := 0.0
		var rx := 0.0
		var rz := 0.0
		var m := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]          # Summen über die tragenden Räder: 1, x, z, xx, zz, xz
		for i in wheels.size():
			var local := Vector3(wheels[i].position.x, _attach[i], wheels[i].position.z)
			var from := pose * local
			var up := pose.basis.y
			var reach := PhysicsBalance.SUSP_REST + wheels[i].wheel_radius
			var q := PhysicsRayQueryParameters3D.create(from, from - up * (reach + PhysicsBalance.PLACE_REACH), collision_mask, skip)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				gaps[i] = PhysicsBalance.SUSP_REST
				continue
			found += 1
			var length := from.distance_to(hit["position"]) - wheels[i].wheel_radius
			gaps[i] = clampf(length, 0.0, PhysicsBalance.SUSP_REST)
			lift = minf(lift, length - PhysicsBalance.SUSP_REST)
			var dx := PhysicsBalance.SUSP_REST - length
			if dx <= 0.0:
				continue
			r0 += dx
			rx -= local.z * dx
			rz += local.x * dx
			m[0] += 1.0
			m[1] += local.x
			m[2] += local.z
			m[3] += local.x * local.x
			m[4] += local.z * local.z
			m[5] += local.x * local.z
		if found < 3:
			break
		ok = true
		if m[0] < 3.0:
			# noch in der Luft: absenken, bis das nächste Rad trägt, und die Ebene der Räder suchen lassen
			pose.origin -= pose.basis.y * (maxf(lift, 0.0) + 0.03)
			continue
		# Gleichgewicht: Kräfte und Momente der Federn gegen Gewicht und Stabilisator, linear gelöst
		var roll := asin(clampf(pose.basis.x.y, -1.0, 1.0))
		var ar := (PhysicsBalance.ANTI_ROLL_K / keff) if PhysicsBalance.ANTI_ROLL_ENABLED else 0.0
		var jac := Basis(Vector3(m[0], -m[2], m[1]), Vector3(-m[2], m[4], -m[5]), Vector3(m[1], -m[5], m[3] + ar))
		if absf(jac.determinant()) < 0.0001:
			break
		var res := Vector3(r0 - GRAVITY * maxf(pose.basis.y.y, 0.5) / keff, rx, rz - ar * roll)
		var d := jac.inverse() * res
		d = Vector3(clampf(d.x, -0.3, 0.3), clampf(d.y, -0.2, 0.2), clampf(d.z, -0.2, 0.2))
		pose.origin += pose.basis.y * d.x
		pose.basis = (pose.basis * Basis.from_euler(Vector3(d.y, 0.0, d.z))).orthonormalized()
		if d.length() < 0.0001 and step > 0:
			break
	if not ok:
		return false
	global_transform = pose
	for i in wheels.size():                        # nur das Bild bis zum ersten Physik-Schritt: Räder stehen gleich auf dem Boden
		wheels[i].position.y = _attach[i] - gaps[i]
		wheel_views[i].position = wheels[i].position
	# Im allerersten Schritt kennen die Räder den Boden noch nicht (Federn ohne Kraft): Das eine Bild freien Fall hebt dieser Schubs auf.
	linear_velocity += Vector3.UP * GRAVITY / float(Engine.physics_ticks_per_second)
	return true


## Schaden und Glas dieses Fahrzeugs (der Linienbus hat eigene, `bus_vehicle.gd`).
func make_damage() -> CarDamage:
	var d := CarDamage.new()
	d.cut = PanelCut.of(model_name)                 # Fugen des Modells, null = keine (Auftrag 67)
	return d


## Abstand der Verfolgerkamera (m).
func _cam_distance() -> float:
	return 5.2 + size.z * 0.12


func set_driver(on: bool) -> void:
	driven = on
	_set_motor(on)
	if on:
		cam_yaw = rotation.y
		cam_orbit = Vector2.ZERO
		_cam_pull = 0.0
		_cam_roll = 0.0
		_cam_slip = 0.0
		cam.make_current()
		_place_camera(1.0)
	else:
		engine_force = 0.0
		steering = 0.0
		_brake_in = 0.0
		handbrake_on = true


func set_night(amount: float) -> void:
	night_amount = amount
	_update_lights(_lf, _rf)


## Scheinwerfer: nachts an, bei Schaden vorn flackert der linke, später fallen sie aus (je Seite, auch die Leuchtfläche).
func _update_lights(left_factor: float, right_factor: float) -> void:
	_lf = left_factor
	_rf = right_factor
	var base := 3.0 * smoothstep(0.15, 0.6, night_amount)
	var factors := [left_factor, right_factor]
	for i in headlights.size():
		headlights[i].light_energy = base * factors[i]
		var m: StandardMaterial3D = car_damage.light_materials[i] if car_damage != null else null
		if m != null:
			m.emission_energy_multiplier = lerpf(0.15, 2.5, night_amount) * factors[i]
	if car_damage != null and car_damage.rear_material != null:
		car_damage.rear_material.emission_energy_multiplier = 3.2 if _brake_lit else lerpf(0.2, 0.9, night_amount)


## Bremslicht: Fußbremse oder Handbremse, nur solange jemand fährt.
func _update_brake_light() -> void:
	braking = driven and (_brake_in > 0.5 or handbrake_on)
	if braking != _brake_lit:
		_brake_lit = braking
		_update_lights(_lf, _rf)


func forward_speed() -> float:
	return -global_transform.basis.z.dot(linear_velocity)


## Räder drehen im Takt der Bilder, nicht der Physik: Bei 144 Bildern je Sekunde stünden sie sonst zwischen zwei Schritten.
func _process(delta: float) -> void:
	for i in wheel_views.size():
		wheel_views[i].turn(_wheel_rate[i], delta, steering if wheel_specs[i]["steer"] else 0.0)


func _physics_process(delta: float) -> void:
	_clock += delta
	_hit_cooldown = maxf(_hit_cooldown - delta, 0.0)
	_roll_free = maxf(_roll_free - delta, 0.0)
	_update_damage_effects(delta)
	_catch_fall(delta)
	_skip_curb_face()
	_update_body_motion(delta)
	_measure_motion()
	_update_fire(delta)
	_tick_driver_effects(delta)
	if not driven:
		engine_force = 0.0
		_brake_in = 0.0
		_update_brake_light()
		_update_wheels(delta, false)
		_apply_forces(delta, 0.0)
		return
	var throttle := test_input.x if test_input.x != INF else Input.get_axis("move_back", "move_forward")
	if wrecked or flooded:
		throttle = 0.0
	var v := forward_speed()
	_update_gear(v, delta)
	var f := 0.0
	var br := 0.0
	if throttle > 0.0:
		if v < -0.8:
			br = 1.0
		else:
			f = _engine(v) * throttle
	elif throttle < 0.0:
		if v > 0.8:
			br = 1.0
		else:
			f = -_engine(-v, true) * PhysicsBalance.REVERSE_POWER * clampf(1.0 - pow(absf(v) / PhysicsBalance.REVERSE_MAX_SPEED, 2.0), 0.0, 1.0)
	if test_input.x != INF:
		br = maxf(br, test_brake)
	elif throttle <= 0.0 and Input.is_action_pressed("move_back") and v > 0.8:
		br = 1.0
	if br <= 0.0 and absf(throttle) < 0.05 and absf(v) < PhysicsBalance.HOLD_SPEED:
		br = PhysicsBalance.HOLD_BRAKE          # steht: nicht wegrollen (Auftrag 56)
	engine_force = -f   # Godot schiebt bei positiver Kraft nach +Z; vorn ist hier -Z
	_brake_in = br
	var hand := Input.is_action_pressed("jump") if test_input.x == INF else test_hand
	handbrake_on = hand
	var s_in := test_input.y if test_input.x != INF else Input.get_axis("move_right", "move_left")
	var speed := absf(v)
	var max_steer := _steer_limit(speed)
	var rate := lerpf(PhysicsBalance.STEER_RATE_LOW, PhysicsBalance.STEER_RATE_HIGH, clampf(speed / 25.0, 0.0, 1.0)) * float(spec.get("steer", 1.0))
	if absf(s_in) < 0.05:
		rate *= PhysicsBalance.STEER_RETURN
	steer_value = move_toward(steer_value, s_in * max_steer, delta * rate)
	# Schaden vorn: das Auto zieht zu einer Seite, je schneller, desto stärker
	var drag := pull * damage_front / 100.0 * Balance.CAR_PULL_STEER * clampf(speed / 12.0, 0.0, 1.0)
	drag += _flat_pull() * clampf(speed / 8.0, 0.0, 1.0)
	steering = steer_value + drag
	_update_brake_light()
	_update_wheels(delta, true)
	_apply_forces(delta, throttle)
	_catch_drift()
	_slide_off(delta, throttle)
	_update_motor(delta, throttle)
	_place_camera(delta)


## Hängt das Auto schräg auf einem anderen fest (Räder in der Luft) und der Fahrer gibt Gas, rutscht es in Fahrtrichtung herunter. Ohne
## diese Hilfe war es in sieben von acht nachgestellten Lagen auch mit Vollgas nicht freizubekommen (`tools/check_perched.gd`).
func _slide_off(delta: float, throttle: float) -> void:
	var up := global_transform.basis.y.y
	var hangs := _touches_car and (contacts < 4 or up < PhysicsBalance.PERCH_LEVEL)
	# seitlich gekippt hilft kein Schub nach oben, er würde das Auto eher umwerfen
	if not hangs or absf(throttle) < 0.3 or up < 0.3 or absf(global_transform.basis.x.y) > PhysicsBalance.PERCH_ROLL:
		_perched_t = maxf(_perched_t - delta * 2.0, 0.0)
		return
	if _perched_t < PhysicsBalance.PERCH_WAIT and linear_velocity.length() > 0.6:
		return
	_perched_t = minf(_perched_t + delta, PhysicsBalance.PERCH_WAIT + 0.5)
	if _perched_t < PhysicsBalance.PERCH_WAIT:
		return
	var dir := -global_transform.basis.z * signf(throttle)
	dir.y = 0.0
	dir = dir.normalized()
	if linear_velocity.dot(dir) < PhysicsBalance.PERCH_SPEED:
		apply_central_force((dir * PhysicsBalance.PERCH_PUSH + Vector3.UP * PhysicsBalance.PERCH_LIFT) * mass)


## Fängt das Heck ab, wenn der Schwimmwinkel groß wird: Der Drift bleibt lenkbar, statt zum Kreisel zu werden (Auftrag 56).
func _catch_drift() -> void:
	var rate := angle_difference(_slip_was, slip_angle) * float(Engine.physics_ticks_per_second)
	_slip_was = slip_angle
	if not PhysicsBalance.DRIFT_ENABLED or contacts < 3 or v_long < 2.0:
		return
	var side := signf(slip_angle)
	var over := absf(slip_angle) - PhysicsBalance.DRIFT_CATCH_FROM
	if over <= 0.0:
		return
	# Rutscht das Auto nach rechts (v_lat > 0), steht die Nase links vom Weg: zurück nach rechts drehen (negatives Moment um y).
	# Gedämpft wird nur, solange der Winkel noch wächst, das Zurückkommen bremst niemand.
	var acc := over * PhysicsBalance.DRIFT_CATCH_K + maxf(rate * side, 0.0) * PhysicsBalance.DRIFT_CATCH_DAMP * minf(over * 5.0, 1.0)
	var yaw_inertia := 1.0 / maxf(get_inverse_inertia_tensor().y.y, 0.00001)
	apply_torque(global_transform.basis.y * -side * minf(acc, PhysicsBalance.DRIFT_CATCH_MAX) * yaw_inertia * clampf(linear_velocity.length() / 8.0, 0.0, 1.0))


## Motorton des eigenen Autos: Schleife aus dem Verkehr, Tonhöhe aus der Drehzahl, beim Schalten kurz weg.
func _set_motor(on: bool) -> void:
	if not PhysicsBalance.ENGINE_SOUND_ENABLED:
		return
	if not on:
		if _motor != null:
			_motor.stop()
		return
	if _motor == null:
		var path := "res://assets/audio/traffic/engine.wav"
		if not ResourceLoader.exists(path):
			return
		var s := (load(path) as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.data.size() / 2.0)
		_motor = AudioStreamPlayer.new()
		_motor.stream = s
		_motor.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		add_child(_motor)
	_motor.volume_db = PhysicsBalance.ENGINE_SOUND_DB - 8.0
	_motor.pitch_scale = 0.8
	_motor.play()


func _update_motor(delta: float, throttle: float) -> void:
	if _motor == null:
		return
	if wrecked or flooded:
		_motor.volume_db = move_toward(_motor.volume_db, -60.0, delta * 60.0)
		return
	var sporty := clampf((float(spec["power"]) - 5000.0) / 9000.0, 0.0, 1.0)
	var want := lerpf(0.75, lerpf(1.7, 2.3, sporty), clampf(engine_rpm, 0.0, 1.0))
	_motor.pitch_scale = lerpf(_motor.pitch_scale, want, clampf(delta * 9.0, 0.0, 1.0))
	var vol := PhysicsBalance.ENGINE_SOUND_DB + (5.0 * absf(throttle) if _shift_t <= 0.0 else -4.0) - 4.0 + 3.0 * engine_rpm
	_motor.volume_db = lerpf(_motor.volume_db, vol, clampf(delta * 14.0, 0.0, 1.0))


## Größter sinnvoller Radeinschlag bei diesem Tempo: so, dass die Querbeschleunigung die Haftung (STEER_LAT_G) nicht übersteigt.
func _steer_limit(speed: float) -> float:
	if not PhysicsBalance.STEER_ENABLED:
		return minf(0.55, 11.0 * size.z * 0.6 / (speed * speed + 1.0))
	var wheelbase := maxf(rear_z - front_z, 1.5)
	var a_max := PhysicsBalance.STEER_LAT_G * float(spec.get("lat_g", 1.0)) * 9.81 * clampf(grip_front, 0.5, 1.0)
	var lim := atan(wheelbase * a_max / (speed * speed + 1.0))
	lim = clampf(lim, PhysicsBalance.STEER_MIN, PhysicsBalance.STEER_MAX)
	if PhysicsBalance.DRIFT_ENABLED and _hand_amt > 0.05:
		lim = maxf(lim, lerpf(lim, PhysicsBalance.HAND_STEER, clampf(_hand_amt, 0.0, 1.0)))     # Handbremse: Gegenlenken im Drift
	return lim


## Motorkraft (N, positiv vorwärts) bei Tempo `v`: Grundkraft nach Tempo und Leistung, mal Drehmoment der aktuellen Drehzahl im
## aktuellen Gang; beim Schalten kurz keine Kraft. Ohne Getriebe (Schalter) gilt die alte Kennlinie.
func _engine(v: float, reverse := false) -> float:
	if wrecked:
		return 0.0
	var base: float = mass * ACCEL * (1.0 - pow(clampf(maxf(v, 0.0) / (top_speed * _flat_pace), 0.0, 1.0), 2.0)) * spec["power"] / 6500.0 * power_factor()
	if not PhysicsBalance.GEARBOX_ENABLED:
		return base
	if reverse:
		return base * 0.85 * PhysicsBalance.ENGINE_GAIN
	return base * _torque_now * PhysicsBalance.ENGINE_GAIN * float(PhysicsBalance.GEAR_PULL[clampi(gear - 1, 0, PhysicsBalance.GEAR_COUNT - 1)])


## Getriebe: Gang nach Tempo wählen, Drehzahl berechnen, Drehmoment aus der Kennlinie (0 während der Schaltpause).
func _update_gear(v: float, delta: float) -> void:
	if not PhysicsBalance.GEARBOX_ENABLED:
		engine_rpm = clampf(absf(v) / top_speed, 0.0, 1.0)
		_torque_now = 1.0
		return
	_shift_t = maxf(_shift_t - delta, 0.0)
	if v < -0.5:
		gear = -1
		engine_rpm = lerpf(PhysicsBalance.IDLE_RPM, 0.7, clampf(-v / PhysicsBalance.REVERSE_MAX_SPEED, 0.0, 1.0))
		_torque_now = 0.85
		return
	if gear < 1:
		gear = 1
	var a := maxf(v, 0.0)
	var top := top_speed * float(PhysicsBalance.GEAR_TOP[gear - 1])
	var rpm := PhysicsBalance.IDLE_RPM + (1.0 - PhysicsBalance.IDLE_RPM) * clampf(a / top, 0.0, 1.0)
	if _shift_t <= 0.0:
		if rpm > PhysicsBalance.SHIFT_UP_RPM and gear < PhysicsBalance.GEAR_COUNT:
			gear += 1
			_shift_t = PhysicsBalance.SHIFT_TIME
		elif gear > 1 and rpm < PhysicsBalance.SHIFT_DOWN_RPM:
			gear -= 1
			_shift_t = PhysicsBalance.SHIFT_TIME * 0.6
		top = top_speed * float(PhysicsBalance.GEAR_TOP[gear - 1])
		rpm = PhysicsBalance.IDLE_RPM + (1.0 - PhysicsBalance.IDLE_RPM) * clampf(a / top, 0.0, 1.0)
	engine_rpm = rpm
	_torque_now = 0.0 if _shift_t > 0.0 else torque_at(rpm)


static func torque_at(rpm: float) -> float:
	var curve: Array = PhysicsBalance.TORQUE_CURVE
	for i in range(1, curve.size()):
		var a: Array = curve[i - 1]
		var b: Array = curve[i]
		if rpm <= float(b[0]):
			var t := (rpm - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return lerpf(float(a[1]), float(b[1]), clampf(t, 0.0, 1.0))
	return float((curve[curve.size() - 1] as Array)[1])


## Streift das Auto schräg an einer Bordsteinkante entlang, trifft der Strahl eines Rades in einzelnen Bildern die senkrechte Seite des
## Steins statt des Bodens, und Godot schiebt das Auto mit der ganzen Federkraft quer. Ein echtes Rad rollt dort hoch: Das Bild zählt
## nicht, waagerechtes Tempo und Gieren bleiben wie davor (Auftrag 56). Stößt die Karosserie wirklich an, gilt der Stoß.
## Rollt das Rad an der Kante entlang, käme so aber Bild für Bild das alte Tempo zurück und das Auto kröche trotz Vollgas: Es rückt
## deshalb gleich `CURB_FACE_STEP` zur Seite, hinauf, wenn es auf die Kante zurollt, sonst weg von ihr (Auftrag 67).
func _skip_curb_face() -> void:
	var side := false
	var away := Vector3.ZERO
	for w in wheels:
		if w.is_in_contact() and w.get_contact_normal().y < PhysicsBalance.CURB_FACE_NORMAL:
			side = true
			away += w.get_contact_normal()
	if side and not _had_hit_contact and global_transform.basis.y.y > 0.8:
		linear_velocity = Vector3(_free_vel.x, clampf(linear_velocity.y, -1.5, 1.5), _free_vel.z)
		angular_velocity = _free_spin
		away.y = 0.0
		if away.length() > 0.1:
			away = away.normalized()
			var up_it := _free_vel.dot(away) < -PhysicsBalance.CURB_FACE_TOWARDS
			global_position += away * PhysicsBalance.CURB_FACE_STEP * (-1.0 if up_it else 1.0)
	else:
		_free_spin = angular_velocity
	_free_vel = linear_velocity


## Messwerte des Fahrzeugs im eigenen Koordinatensystem: Längs- und Quertempo, Gierrate, Schräglaufwinkel, Bodenkontakt.
func _measure_motion() -> void:
	var inv := global_transform.basis.inverse()
	var lv := inv * linear_velocity
	v_long = -lv.z
	v_lat = lv.x
	yaw_rate = (inv * angular_velocity).y
	slip_angle = atan2(v_lat, maxf(absf(v_long), 0.5)) * (1.0 if v_long >= 0.0 else -1.0)
	contacts = 0
	for w in wheels:
		if w.is_in_contact():
			contacts += 1
	roll_angle = asin(clampf(global_transform.basis.x.y, -1.0, 1.0))


## Haftung, Bremsen und Handbremse je Rad. `live`: wird gefahren (sonst nur Parkbremse und volle Haftung).
func _update_wheels(delta: float, live: bool) -> void:
	var speed_u := absf(v_long)
	var steer_now := steering
	# Schräglaufwinkel der Achsen (rad)
	var gain := smoothstep(PhysicsBalance.SLIP_MIN_SPEED * 0.5, PhysicsBalance.SLIP_MIN_SPEED * 1.5, speed_u)
	var u := maxf(speed_u, 0.5)
	var sgn := 1.0 if v_long >= 0.0 else -1.0
	var vx_f := v_lat + yaw_rate * front_z * sgn
	var vx_r := v_lat + yaw_rate * rear_z * sgn
	var slip_f := absf(atan2(vx_f, u) + steer_now * sgn) * gain
	var slip_r := absf(atan2(vx_r, u)) * gain
	var want_f := lerpf(1.0, PhysicsBalance.GRIP_SLIDING, smoothstep(PhysicsBalance.SLIP_PEAK, PhysicsBalance.SLIP_FULL, slip_f))
	var want_r := lerpf(1.0, PhysicsBalance.GRIP_SLIDING, smoothstep(PhysicsBalance.SLIP_PEAK, PhysicsBalance.SLIP_FULL, slip_r))
	if not PhysicsBalance.GRIP_ENABLED:
		want_f = 1.0
		want_r = 1.0
	grip_front = move_toward(grip_front, want_f, delta * (7.0 if want_f < grip_front else 2.6))
	grip_rear = move_toward(grip_rear, want_r, delta * (7.0 if want_r < grip_rear else 2.6))
	# Gewichtsverlagerung: Bremsen lädt die Vorderachse, Gasgeben die Hinterachse
	var load_f := 1.0
	var load_r := 1.0
	if PhysicsBalance.TRANSFER_ENABLED:
		var shift := clampf(a_long / 9.81, -1.2, 1.2) * PhysicsBalance.TRANSFER_LONG
		load_f = clampf(1.0 - shift, PhysicsBalance.TRANSFER_MIN, PhysicsBalance.TRANSFER_MAX)
		load_r = clampf(1.0 + shift, PhysicsBalance.TRANSFER_MIN, PhysicsBalance.TRANSFER_MAX)
	# Handbremse: Hinterachse verliert Haftung, löst sich nach dem Loslassen langsam wieder
	var hand_target := 1.0 if (handbrake_on and live and PhysicsBalance.DRIFT_ENABLED) else 0.0
	_hand_amt = move_toward(_hand_amt, hand_target, delta / (0.12 if hand_target > 0.5 else PhysicsBalance.HAND_RECOVER))
	var hand_grip := lerpf(1.0, PhysicsBalance.HAND_REAR_GRIP, _hand_amt)
	# Rad für Rad
	abs_active = false
	skidding = false
	var full_brake := mass * PhysicsBalance.BRAKE_K * float(spec.get("brake", 1.0))
	_decel = lerpf(_decel, -a_long * sgn, clampf(delta * 12.0, 0.0, 1.0))
	for i in wheels.size():
		var w := wheels[i]
		var rear: bool = not wheel_specs[i]["steer"]
		var g := (grip_rear if rear else grip_front) * (load_r if rear else load_f)
		if rear:
			g *= hand_grip
		var br := 0.0
		if not live:
			br = mass * 0.03                       # Parkbremse: das Auto steht, lässt sich aber anstoßen
		else:
			br = _brake_in * full_brake * (0.78 if rear else 1.22) * (1.0 if has_abs else PhysicsBalance.NOABS_BRAKE_GAIN)
			if handbrake_on and rear:
				br = maxf(br, mass * PhysicsBalance.HAND_BRAKE_K)
		# blockierendes Rad: Radtempo viel kleiner als Fahrtempo
		var locked := false
		if live and br > 0.0 and speed_u > PhysicsBalance.ABS_MIN_SPEED:
			var wheel_speed := absf(w.get_rpm()) * TAU / 60.0 * w.wheel_radius
			var slip_ratio := 1.0 - wheel_speed / speed_u
			max_slip_ratio = maxf(max_slip_ratio, slip_ratio)
			if slip_ratio > PhysicsBalance.LOCK_SLIP:
				if has_abs and not (handbrake_on and rear):
					br *= PhysicsBalance.ABS_RELEASE
					abs_active = true
				else:
					locked = true
					skidding = true
		if locked:
			g *= PhysicsBalance.LOCKED_GRIP
		if wheel_flat[i]:
			g *= PhysicsBalance.TIRE_FLAT_GRIP
			br += mass * PhysicsBalance.TIRE_FLAT_DRAG
		_wheel_ground[i] = g
		# Rad im Bild genau auf den Boden heben (siehe `_ray_gain`)
		var pressed := maxf(PhysicsBalance.SUSP_REST - (_attach[i] - w.position.y), 0.0) if w.is_in_contact() else 0.0
		wheel_views[i].position = w.position + Vector3(0, pressed * w.wheel_radius / (PhysicsBalance.SUSP_REST + w.wheel_radius), 0)
		_wheel_rate[i] = WHEEL_SIGN * w.get_rpm() * TAU / 60.0
		_rub(i, live, rear, w.is_in_contact(), speed_u, slip_r if rear else slip_f)
		w.wheel_friction_slip = clampf(PhysicsBalance.GRIP_BASE * g, 0.35, 4.6)
		w.brake = br
		if slip_f > PhysicsBalance.SLIP_FULL * 0.9 or slip_r > PhysicsBalance.SLIP_FULL * 0.9:
			skidding = true


## Radiert der Reifen (Auftrag 67)? Aus Schräglauf, Vollbremsung, Handbremse und durchdrehenden Antriebsrädern beim Anfahren. Ein blockiertes
## Rad steht im Bild, ein durchdrehendes läuft schneller; auf die Fahrt wirkt das nicht.
func _rub(i: int, live: bool, rear: bool, ground: bool, speed_u: float, slip: float) -> void:
	var r := 0.0
	if ground:
		r = smoothstep(PhysicsBalance.RUB_SLIP.x, PhysicsBalance.RUB_SLIP.y, slip) * smoothstep(3.0, 7.0, speed_u)
		if live and _brake_in > 0.5 and speed_u > 1.5:
			r = maxf(r, smoothstep(PhysicsBalance.RUB_DECEL.x, PhysicsBalance.RUB_DECEL.y, _decel) * (0.78 if has_abs else 1.0) * (0.8 if rear else 1.0))
		if live and rear and handbrake_on:
			var held := smoothstep(1.0, 3.0, speed_u)
			r = maxf(r, held)
			_wheel_rate[i] *= 1.0 - held
		if live and rear and _brake_in < 0.1 and absf(engine_force) > 1.0:
			var push := absf(engine_force) / mass
			var spin := smoothstep(PhysicsBalance.RUB_PUSH.x, PhysicsBalance.RUB_PUSH.y, push) * (1.0 - smoothstep(PhysicsBalance.RUB_LAUNCH.x, PhysicsBalance.RUB_LAUNCH.y, speed_u))
			if handbrake_on:                       # Gas und Handbremse im Stand: durchdrehen
				spin = maxf(spin, 1.0 - smoothstep(1.0, 3.0, speed_u))
			r = maxf(r, spin)
			_wheel_rate[i] += spin * PhysicsBalance.RUB_SPIN_RATE * (1.0 if engine_force < 0.0 else -1.0)
	wheel_slip[i] = r


## Rollwiderstand, Luftwiderstand, Schubbremse und Stabilisator.
func _apply_forces(_delta: float, throttle: float) -> void:
	if PhysicsBalance.RESIST_ENABLED and contacts >= 2:
		var spd := linear_velocity.length()
		if spd > 0.05:
			var dirv := linear_velocity / spd
			var f := PhysicsBalance.ROLL_RESIST * mass * 9.81 * smoothstep(0.05, 1.0, spd)
			f += 0.5 * PhysicsBalance.AIR_DENSITY * PhysicsBalance.AIR_DRAG_CD * (size.x * size.y * 0.8) * spd * spd
			if driven and absf(throttle) < 0.05 and not wrecked:
				f += PhysicsBalance.ENGINE_BRAKE * mass * smoothstep(1.0, 4.0, spd)
			apply_central_force(-dirv * f)
	if PhysicsBalance.ANTI_ROLL_ENABLED and contacts >= 3 and _roll_free <= 0.0 and global_transform.basis.y.y > 0.3:
		var fade := 1.0 - smoothstep(PhysicsBalance.ANTI_ROLL_FADE_FROM, PhysicsBalance.ANTI_ROLL_FADE_TO, absf(roll_angle))
		if fade > 0.0:
			var axis := global_transform.basis.z
			var rate := angular_velocity.dot(axis)
			var t := -(roll_angle * PhysicsBalance.ANTI_ROLL_K + rate * PhysicsBalance.ANTI_ROLL_DAMP)
			t = clampf(t, -PhysicsBalance.ANTI_ROLL_MAX, PhysicsBalance.ANTI_ROLL_MAX) * mass * fade
			apply_torque(axis * t)


## Rad `idx` ist platt, ohne Knall (`CarFx.burst_tire` ruft das mit): weiche Feder, breitgedrückter Reifen, und die Ecke sackt ab (Auftrag 67).
func set_flat(idx: int) -> void:
	if wheel_flat[idx]:
		return
	wheel_flat[idx] = true
	wheel_views[idx].squash(PhysicsBalance.TIRE_FLAT_SQUASH, PhysicsBalance.TIRE_FLAT_WIDE)
	wheels[idx].suspension_stiffness *= 0.78
	_flat_pace = pow(PhysicsBalance.TIRE_FLAT_PACE, wheel_flat.count(true))
	_sag_goal = CarSag.tilt(wheel_specs, range(wheels.size()).filter(func(i: int) -> bool: return wheel_flat[i]))


## Platter Vorderreifen zieht das Auto zur Seite (rad, Lenkversatz).
func _flat_pull() -> float:
	var p := 0.0
	for i in wheels.size():
		if wheel_flat[i] and wheel_specs[i]["steer"]:
			p += PhysicsBalance.TIRE_FLAT_PULL * (-1.0 if wheel_specs[i]["left"] else 1.0)
	return p


## Aufbau nickt beim Gasgeben und Bremsen, wankt in Kurven und federt bei Stößen ein: eine Feder (Eigenfrequenz ca. 2 Hz, leicht
## gedämpft) folgt der Beschleunigung. Das ist nur das Bild des Aufbaus; die echte Federung der Räder läuft in der Physik.
func _update_body_motion(delta: float) -> void:
	if delta <= 0.0:
		return
	var acc := (linear_velocity - _last_vel) / delta
	_last_vel = linear_velocity
	var b := global_transform.basis
	a_long = -b.z.dot(acc)
	a_lat = b.x.dot(acc)
	var mx := Balance.CAR_BODY_MAX_TILT
	var tilt: float = float(spec.get("tilt", 1.0))
	var target := Vector3(
		clampf(-b.z.dot(acc) * Balance.CAR_BODY_PITCH * tilt, -mx, mx),
		clampf(-acc.y * Balance.CAR_BODY_HEAVE, -0.07, 0.07),
		clampf(-b.x.dot(acc) * Balance.CAR_BODY_ROLL * tilt, -mx, mx))
	var w := 13.0
	_vis_v += ((target - _vis) * w * w - _vis_v * 2.0 * 0.62 * w) * delta
	_vis += _vis_v * delta
	_vis = _vis.clamp(Vector3(-mx, -0.09, -mx), Vector3(mx, 0.09, mx))
	if _sag != _sag_goal:
		_sag = _sag.lerp(_sag_goal, clampf(delta * 3.0, 0.0, 1.0))
		if _sag.distance_squared_to(_sag_goal) < 0.0000001:
			_sag = _sag_goal
	var pivot := Vector3(0, 0.45, 0)
	var rot := Basis.from_euler(Vector3(_vis.x, 0.0, _vis.z))
	body_mi.transform = Transform3D(rot, pivot - rot * pivot + Vector3(0, _vis.y, 0))
	if _sag != Vector3.ZERO:
		body_mi.transform = body_mi.transform * CarSag.pose(_sag)


## Etwas rumpelt unter dem Wagen durch: Der Aufbau federt kurz (m/s Heben, rad/s Nicken und Wanken). Nur Bild, die Fahrt bleibt ruhig.
func jolt(heave: float, pitch := 0.0, roll := 0.0) -> void:
	_vis_v += Vector3(pitch, heave, roll)
	if driven:
		_cam_kick = maxf(_cam_kick, absf(heave) * 0.03)


## Nicken des Aufbaus in Grad (Prüfskripte).
func body_pitch_deg() -> float:
	return rad_to_deg(_vis.x)


## Motorleistung nach Schaden: 1 heil, Balance.CAR_POWER_MIN bei 100.
func power_factor() -> float:
	var engine := 0.55 if burning else (0.8 if engine_stage > 1 else 1.0)
	return lerpf(1.0, Balance.CAR_POWER_MIN, clampf(damage / 100.0, 0.0, 1.0)) * engine


# --- Aufprall und Schaden ---

## Erkennt neue Kontakte mit Hartem (Wände, geparkte Autos, schwere Körper) und rechnet die Aufprallgeschwindigkeit aus der
## Bewegung der letzten fünf Bilder (vor dem Stoß) und der Kontaktnormalen. Dauerkontakt (Schieben, Schleifen) zählt nicht neu.
## Bewegte Gegenüber (andere Autos, schwere Körper) zählen mit dem Anteil ihrer Masse an der Gesamtmasse (Geschwindigkeitssprung
## des eigenen Autos), bewegt sich das Gegenüber mit, zählt nur die Relativgeschwindigkeit.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var v := state.linear_velocity
	var best := 0.0
	var best_pt := Vector3.ZERO
	var best_other: Object = null
	var best_n := Vector3.ZERO
	var hit_contact := false
	_touches_car = false
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i) as Node
		if other == null or other is Pedestrian or other is PhysicalBone3D:
			continue
		if other is CollisionObject3D and (other as CollisionObject3D).collision_layer & 4:
			_touches_car = true
		var n := state.get_contact_local_normal(i)
		if absf(n.y) > 0.75:
			continue            # Boden oder Bordstein unter dem Chassis, kein Aufprall
		var factor := 1.0
		var rel_v := Vector3.ZERO
		if other is RigidBody3D:
			var om := (other as RigidBody3D).mass
			if other is VehicleBody3D:
				factor = om / (om + mass) * 2.0          # zwei Autos: der Anteil am Sprung hängt vom Massenverhältnis ab
				factor = clampf(factor, 0.35, 1.3)
			else:
				factor = clampf(om / (mass * Balance.CAR_PROP_MASS_RATIO), 0.0, 1.0)
			rel_v = state.get_contact_collider_velocity_at_position(i)
		hit_contact = true
		var nh := Vector3(n.x, 0.0, n.z).normalized()
		var closing := 0.0
		for hv in _vhist:
			closing = maxf(closing, absf((hv - rel_v).dot(nh)))
		closing *= factor
		if closing > best:
			best = closing
			best_pt = state.get_contact_local_position(i)
			best_other = other
			best_n = n
	if hit_contact and not _had_hit_contact and best > 0.0:
		last_impact = best
		if best_other is Node and (best_other as Node).has_meta("parked_car") and best > PhysicsBalance.PARKED_JOLT_MIN:
			# verzögert melden: Wir stehen mitten in der Physik-Abfrage, die Zuhörer dürfen dort nichts an Körpern ändern
			Events.call_deferred("send", "parked_car_hit", {"body": best_other, "impact": best, "dir": -best_n, "pos": best_pt})
		if best > Balance.CAR_DAMAGE_MIN_SPEED and _hit_cooldown <= 0.0:
			_hit_cooldown = Balance.CAR_DAMAGE_COOLDOWN
			call_deferred("_deferred_hit", best, best_pt, best_other.get_instance_id() if best_other != null else 0)
	_had_hit_contact = hit_contact
	_vhist.pop_back()
	_vhist.push_front(v)


## Schadensstufe (`Severity`) zu einer Aufprallgeschwindigkeit.
static func severity_of(impact: float) -> int:
	if impact >= PhysicsBalance.SEVERITY_TOTAL:
		return Severity.TOTAL
	if impact >= PhysicsBalance.SEVERITY_SEVERE:
		return Severity.SEVERE
	if impact >= PhysicsBalance.SEVERITY_HEAVY:
		return Severity.HEAVY
	if impact >= PhysicsBalance.SEVERITY_DENT:
		return Severity.DENT
	if impact > Balance.CAR_DAMAGE_MIN_SPEED:
		return Severity.SCRATCH
	return Severity.NONE


## Verzögerter Aufruf aus `_integrate_forces`: Das Gegenüber kommt als Instanz-ID, denn bis zum Ende des Bildes kann es schon
## freigegeben sein (ein freigegebenes Objekt als Argument ließe `call_deferred` mit einem Fehler scheitern und der Schaden ginge verloren).
func _deferred_hit(impact: float, world_point: Vector3, collider_id: int) -> void:
	var other: Object = instance_from_id(collider_id) if collider_id != 0 else null
	take_hit(impact, world_point, other)


## Schaden aus einer Aufprallgeschwindigkeit (m/s) an einem Punkt (Weltkoordinaten, bei Prüfskripten auch relativ zum Auto).
## `collider` ist das getroffene Ding (optional, für Folgen und das Signal `crashed`).
func take_hit(impact: float, world_point: Vector3, collider: Object = null) -> void:
	if not is_finite(impact) or not world_point.is_finite():
		return              # NaN/INF aus der Physik darf den Zustand des Autos (und den Spieler) nie vergiften
	var amount := minf((impact - Balance.CAR_DAMAGE_MIN_SPEED) * Balance.CAR_DAMAGE_PER_MS, 100.0)
	if amount <= 0.0:
		return
	var local_pt := to_local(world_point)
	local_pt.x = clampf(local_pt.x, -size.x * 0.5, size.x * 0.5)
	local_pt.z = clampf(local_pt.z, -size.z * 0.5, size.z * 0.5)
	apply_damage(amount, local_pt)
	last_severity = severity_of(impact)
	if collider != null and not is_instance_valid(collider):
		collider = null
	crashed.emit(impact, collider)
	if PhysicsBalance.CRASH_ENABLED:
		_crash_effects(impact, local_pt, collider)


func apply_damage(amount: float, local_point: Vector3) -> void:
	if not is_finite(amount) or not local_point.is_finite():
		return
	damage = minf(damage + amount, 100.0)
	var half := size.z * 0.5
	var front_w := smoothstep(0.0, 0.7, -local_point.z / half)
	var rear_w := smoothstep(0.0, 0.7, local_point.z / half)
	damage_front = minf(damage_front + amount * front_w, 100.0)
	damage_rear = minf(damage_rear + amount * rear_w, 100.0)
	if front_w > 0.05:
		pull = clampf(pull + signf(local_point.x) * front_w * amount / 40.0, -1.0, 1.0)
	var dir := Vector3(0, 0.15, 0) - local_point
	dir.y *= 0.3
	car_damage.dent(local_point, dir, amount, false)        # das Mesh baut `set_bend` gleich danach (einmal je Unfall)
	car_damage.set_bend(smoothstep(Balance.CAR_HOOD_FROM, 100.0, damage_front), smoothstep(Balance.CAR_HOOD_FROM, 100.0, damage_rear), local_point.x)
	show_body()
	shake = clampf(shake + amount * Balance.CAR_SHAKE_PER_DAMAGE, 0.0, 1.0)
	var vol := clampf(-12.0 + amount * 0.2, -12.0, 4.0)
	if driven:
		Sfx.play("hit", vol)
		Sfx.play("thud", vol - 2.0)
	else:
		Sfx.play_at("hit", global_position, vol)
	damaged.emit(amount, damage)
	if damage >= PhysicsBalance.WRECK_DAMAGE and not wrecked:
		_become_wreck()


## Nach jeder Änderung an `car_damage`: das neue Netz zeigen, auch das der losen Teile (`PanelRig`).
func show_body(now := false) -> void:
	car_damage.show_on(body_mi, now)


## Folgen eines harten Aufpralls: Überschlag bei Seitenstoß, Scheiben, Teile, Reifen, Fahrer (alles mit Schalter).
func _crash_effects(impact: float, local_pt: Vector3, _collider: Object) -> void:
	var sev := last_severity
	if sev >= Severity.DENT:
		Events.send("vehicle_crashed", {"vehicle": self, "impact": impact, "severity": sev, "pos": to_global(local_pt)})
	# Seitenstoß mit Wucht: Überschlag möglich (Stabilisator kurz aus, Drehstoß um die Längsachse)
	if impact >= PhysicsBalance.ROLLOVER_IMPACT and absf(local_pt.x) > size.x * 0.3 and absf(local_pt.z) < size.z * 0.4:
		_roll_free = PhysicsBalance.ROLLOVER_FREE_TIME
		var side := signf(local_pt.x)
		apply_torque_impulse(global_transform.basis.z * side * mass * PhysicsBalance.ROLLOVER_SPIN * impact * 0.1 * size.x)
	if PhysicsBalance.GLASS_ENABLED:
		CarFx.glass_crash(self, impact, local_pt)
	if PhysicsBalance.PARTS_ENABLED and bool(spec.get("parts", true)):
		CarFx.parts_crash(self, impact, local_pt)
	if PhysicsBalance.TIRE_BURST_ENABLED:
		CarFx.tire_crash(self, impact, local_pt)
	if driven and PhysicsBalance.DRIVER_HURT_ENABLED:
		_hurt_driver(impact)


## Der Spieler am Steuer bekommt bei harten Unfällen Schaden, die Kamera ruckt, kurz Tunnelblick.
func _hurt_driver(impact: float) -> void:
	if impact >= PhysicsBalance.DRIVER_HURT_MIN:
		var dmg := minf((impact - PhysicsBalance.DRIVER_HURT_MIN) * PhysicsBalance.DRIVER_HURT_PER_MS, PhysicsBalance.DRIVER_HURT_MAX)
		GameState.hurt(dmg)
	_cam_kick = clampf(impact * 0.1 * PhysicsBalance.CAM_KICK, 0.0, 0.25)
	if impact >= PhysicsBalance.TUNNEL_MIN_IMPACT:
		_tunnel_t = PhysicsBalance.TUNNEL_TIME
		CarFx.tunnel_vision(self, PhysicsBalance.TUNNEL_TIME)


func _tick_driver_effects(delta: float) -> void:
	_tunnel_t = maxf(_tunnel_t - delta, 0.0)
	if _cam_kick > 0.0:
		_cam_kick = maxf(_cam_kick - delta * 0.35, 0.0)


## Auto wieder heil (Prüfskripte, später eine Werkstatt).
func repair() -> void:
	damage = 0.0
	damage_front = 0.0
	damage_rear = 0.0
	pull = 0.0
	car_damage.reset()
	car_damage.set_glass_state(0)
	show_body()
	if smoke != null:
		smoke.emitting = false
	wrecked = false
	burning = false
	has_exploded = false
	glass_level = 0
	lost_parts.clear()
	var rig := PanelRig.of(self, false)
	if rig != null:
		rig.free()
	_fire_t = 0.0
	_burn_t = 0.0
	_doused = false
	engine_stage = 0
	remove_from_group("road_obstacles")
	if fire != null and is_instance_valid(fire):
		fire.kill()
		fire.queue_free()
	fire = null
	body_mi.material_overlay = null
	if wreck != null:
		wreck.undo(self)
	wreck = null
	burn = null
	_sag_goal = Vector3.ZERO
	_flat_pace = 1.0
	for i in wheels.size():
		if wheel_flat[i]:
			wheel_flat[i] = false
			wheel_views[i].squash(1.0)
			wheels[i].suspension_stiffness = _stiff


# --- Totalschaden, Brand, Explosion ---

func _become_wreck() -> void:
	wrecked = true
	engine_force = 0.0
	if PhysicsBalance.FIRE_ENABLED:
		_fire_t = PhysicsBalance.FIRE_DELAY


func _update_fire(delta: float) -> void:
	if has_exploded and wreck != null:
		wreck.advance(self, delta)
	if not PhysicsBalance.FIRE_ENABLED or not (wrecked or burning):
		return
	if not burning:
		if _doused or has_exploded:
			return
		_fire_t -= delta
		if _fire_t <= 0.0:
			_ignite()
		return
	if fire == null or not is_instance_valid(fire) or fire.state == "out":      # gelöscht oder ausgebrannt
		_extinguish()
		return
	if has_exploded:
		return
	if fire.fuse_runs():
		_burn_t += delta
		burn.advance(self, _burn_t)
	if driven and fire.state == "burning":
		GameState.hurt(PhysicsBalance.FIRE_DRIVER_DAMAGE_PER_S * delta)
	if fire_left() < PhysicsBalance.EXPLODE_WARN and not _warned:
		_warn()
	if fire_left() <= 0.0:
		_explode()


## Sekunden bis zum Knall (INF, wenn es nicht brennt oder schon geknallt hat).
func fire_left() -> float:
	return PhysicsBalance.EXPLODE_DELAY - _burn_t if burning and not has_exploded else INF


## Lässt sich einsteigen? Nicht in ein brennendes Auto und in kein Wrack (Auftrag 66).
func enterable() -> bool:
	return not (burning or wrecked or has_exploded or flooded)


## Von außen anzünden (System `carfire`: zerschossener Motor, Kettenreaktion). Jedes brennende Auto explodiert, wenn niemand löscht.
func ignite(_sure := true) -> void:
	if burning or has_exploded:
		return
	_ignite()


func _ignite() -> void:
	burning = true
	_warned = false
	_burn_t = 0.0
	fire = CarFx.make_fire(self)
	fire.fuse = fire_left
	burn = CarBurn.new(self)
	add_to_group("road_obstacles")          # der Verkehr hält vor dem brennenden Auto (siehe `obstacle_info`)
	Events.send("vehicle_burning", {"vehicle": self, "pos": global_position})
	burning_started.emit(self)


## Kurz vor dem Knall: die Flammen schlagen hoch, es zischt.
func _warn() -> void:
	_warned = true
	fire.flare()
	CarFx.hiss(self, Vector3(0, 0.8, -size.z * 0.3))
	Events.send("vehicle_fire_warning", {"vehicle": self, "pos": global_position, "left": fire_left()})


func _extinguish() -> void:
	burning = false
	_doused = true
	wrecked = true
	if burn != null:
		burn.cool()
	if fire != null and is_instance_valid(fire):
		fire.kill()


func _explode() -> void:
	has_exploded = true
	wrecked = true
	damage = 100.0
	engine_force = 0.0
	_burn_t = maxf(_burn_t, PhysicsBalance.EXPLODE_DELAY)
	burning = true
	CarFx.explode(self)
	if fire == null or not is_instance_valid(fire) or fire.state == "out":
		fire = CarFx.make_fire(self)             # gesprengt, ohne vorher zu brennen
	fire.after_blast(PhysicsBalance.FIRE_BURN_TIME)
	exploded.emit(self)
	Events.send("vehicle_exploded", {"vehicle": self, "pos": global_position + Vector3(0, 0.8, 0), "scale": 1.0, "blast": 1.0,
			"box": AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)})
	if driven:
		GameState.hurt(PhysicsBalance.EXPLODE_DRIVER_DAMAGE)
		Events.send("vehicle_exit_request", {"vehicle": self})


## Hindernis für den Verkehr (Gruppe `road_obstacles`): nur das brennende oder ausgebrannte Auto.
func obstacle_info() -> Dictionary:
	if not (burning or has_exploded):
		return {}
	var fwd := -global_transform.basis.z
	var d := Vector2(fwd.x, fwd.z)
	return {"pos": Vector2(global_position.x, global_position.z), "dir": d.normalized() if d.length() > 0.1 else Vector2.RIGHT,
			"hl": size.z * 0.5, "hw": size.x * 0.5, "kind": "wreck"}


## Durch den Boden gedrückt (ein anderes Auto oder Wrackteile steckten in ihm): zurück an den letzten Ort, an dem es auf allen Rädern stand.
## Das `SafetyNet` kennt nur den Spieler zu Fuß, im Auto fiele er endlos.
func _catch_fall(delta: float) -> void:
	_firm_t += delta
	if _firm_t >= PhysicsBalance.FIRM_EVERY:
		_firm_t = 0.0
		if global_transform.basis.y.y > 0.9 and wheels.all(func(w: VehicleWheel3D) -> bool: return w.is_in_contact()):
			_firm = global_transform
			_has_firm = true
	if not _has_firm or flooded or global_position.y >= minf(WorldDepth.fall_limit(global_position), _firm.origin.y - PhysicsBalance.FIRM_DROP):
		return
	place(_firm.translated(Vector3(0.0, 0.05, 0.0)))
	reset_physics_interpolation()
	CarSpot.settle(self)


## Flackernde und ausgefallene Scheinwerfer, Rauch aus der Haube.
func _update_damage_effects(_delta: float) -> void:
	var left := 1.0
	var right := 1.0
	if damage_front >= Balance.CAR_LIGHT_LEFT_OUT:
		left = 0.0
	elif damage_front >= Balance.CAR_LIGHT_FLICKER_FROM:
		left = 1.0 if int(floor(_clock * 9.0 + sin(_clock * 3.1) * 2.0)) % 5 >= 2 else 0.1
	if damage_front >= Balance.CAR_LIGHT_RIGHT_OUT:
		right = 0.0
	if left != _lf or right != _rf:
		_update_lights(left, right)
	if burning or has_exploded:
		return                              # Rauch stellen `CarFx.make_fire` und `_extinguish`
	if damage >= Balance.CAR_SMOKE_FROM or engine_stage > 0:
		if smoke == null:
			_make_smoke()
		var heavy := damage >= Balance.CAR_SMOKE_HEAVY or engine_stage > 1
		if heavy != _smoke_heavy or not smoke.emitting:
			_smoke_heavy = heavy
			CarFx.smoke_stage(smoke, 2 if heavy else 1)
	elif smoke != null and smoke.emitting:
		smoke.emitting = false


func _make_smoke() -> void:
	smoke = CarFx.make_smoke(self, Vector3(0, car_damage.hood_y + 0.1, car_damage.hood_back_z - 0.5))


func _unhandled_input(event: InputEvent) -> void:
	if not driven:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cam_orbit.x -= event.screen_relative.x * 0.004
		cam_orbit.y = clampf(cam_orbit.y + event.screen_relative.y * 0.003, -0.5, 0.6)
		orbit_idle = 0.0


func _place_camera(delta: float) -> void:
	orbit_idle += delta
	if orbit_idle > 1.5:
		cam_orbit = cam_orbit.lerp(Vector2.ZERO, clampf(delta * 2.5, 0, 1))
	var heading := rotation.y
	if absf(forward_speed()) < 1.0 and orbit_idle > 100.0:
		heading = cam_yaw
	# In den Drift schauen, beim Gasgeben zurückfallen, in der Kurve leicht neigen (Auftrag 56)
	var moving := smoothstep(4.0, 9.0, v_long)
	_cam_slip = lerpf(_cam_slip, clampf(slip_angle, -1.0, 1.0) * moving, clampf(delta * 4.0, 0.0, 1.0))
	cam_yaw = lerp_angle(cam_yaw, heading - _cam_slip * PhysicsBalance.CAM_DRIFT_LOOK, clampf(delta * PhysicsBalance.CAM_LAG, 0.0, 1.0))
	_cam_pull = lerpf(_cam_pull, clampf(a_long * PhysicsBalance.CAM_PULL, -PhysicsBalance.CAM_PULL_MAX * 0.6, PhysicsBalance.CAM_PULL_MAX), clampf(delta * 3.0, 0.0, 1.0))
	_cam_roll = lerpf(_cam_roll, clampf(a_lat * PhysicsBalance.CAM_ROLL, -0.045, 0.045), clampf(delta * 4.0, 0.0, 1.0))
	var yaw := cam_yaw + cam_orbit.x
	var dist := _cam_distance() + _cam_pull
	var dir := Vector3(sin(yaw), 0, cos(yaw))        # zeigt nach hinten (+Z bei yaw 0)
	var target := global_position + Vector3(0, 0.72 + size.y * 0.42, 0)
	var pitch := 0.16 + cam_orbit.y + _cam_kick
	var offset := dir * dist * cos(pitch) + Vector3(0, dist * sin(pitch) + 0.5, 0)
	var want := target + offset
	# nicht durch Wände ziehen
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(target, want, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		want = (hit["position"] as Vector3).lerp(target, 0.08)
	if shake > 0.0:
		shake = maxf(shake - delta * 2.2, 0.0)
		want += Vector3(sin(_clock * 71.0), sin(_clock * 53.0 + 1.0), sin(_clock * 63.0 + 2.0)) * shake * 0.22
	cam_rig.global_position = want
	cam_rig.look_at(target + Vector3(0, 0.1, 0), Vector3.UP)
	cam_rig.rotate_object_local(Vector3.BACK, -_cam_roll)
	var rush := clampf(absf(forward_speed()) / 50.0, 0.0, 1.0)
	cam.fov = lerpf(cam.fov, PhysicsBalance.CAM_FOV + PhysicsBalance.CAM_FOV_SPEED * (1.0 - pow(1.0 - rush, 1.6)), clampf(delta * 3.5, 0, 1))

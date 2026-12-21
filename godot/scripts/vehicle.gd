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
const REST_LENGTH := 0.16
const ATTACH_EXTRA := 0.04        # Feinabstimmung der Radhöhe (siehe tools/check_vehicle.gd)
## Im Ruhezustand drückt das Gewicht die Federn 2,3 cm zusammen: die Räder (nur das Bild) werden so weit angehoben.
const WHEEL_SAG_VISUAL := 0.023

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
var _hit_cooldown := 0.0
var _clock := 0.0
var _vis := Vector3.ZERO             # Nicken (x), Heben (y), Wanken (z) des Aufbaus, nur fürs Bild
var _vis_v := Vector3.ZERO
var _last_vel := Vector3.ZERO
var _smoke_heavy := false
var _lf := 1.0                      # Helligkeitsfaktor der Scheinwerfer (links, rechts)
var _rf := 1.0

# --- Fahrmodell (Auftrag 55) ---
var gear := 1                       # −1 rückwärts, 1..GEAR_COUNT vorwärts
var engine_rpm := 0.0               # 0 Leerlauf .. 1 Höchstdrehzahl (für den Motorton)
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
var _wheel_mi: Array = []
var _wheel_ground: Array[float] = [1.0, 1.0, 1.0, 1.0]   # geglättete Haftung je Rad (Prüfzahlen)

# --- Unfallfolgen (Auftrag 55) ---
var wheel_flat: Array[bool] = [false, false, false, false]
var wrecked := false                # Totalschaden: Motor tot
var burning := false
var has_exploded := false
var lost_parts: Dictionary = {}     # abgefallene Teile ("bumper_f", "bumper_r", "door_l", "door_r")
var glass_level := 0                # 0 heil, 1 gesprungen, 2 heraus
var paint_color := Color.WHITE
var _fire_t := 0.0
var _burn_t := 0.0
var _flames: CPUParticles3D
var _fire_light: OmniLight3D
var _rng := RandomNumberGenerator.new()
var _cam_kick := 0.0
var _tunnel_t := 0.0
static var _serial := 0


func setup(model: String, paint: Color) -> void:
	model_name = model
	paint_color = paint
	spec = CarModels.SPECS[model]
	var info := CarModels.parts(model)
	var aabb: AABB = info["aabb"]
	size = aabb.size
	mass = spec["mass"]
	_serial += 1
	_rng.seed = Balance.WORLD_SEED + _serial * 7919
	has_abs = PhysicsBalance.ABS_ENABLED and PhysicsBalance.ABS_MODELS.has(model)
	add_to_group("vehicles")
	can_sleep = false
	collision_layer = 4
	# Ebene 8 (Passanten, bewegte Kapseln) ist bewusst NICHT in der Maske: Eine Kapsel, die in das stehende Auto läuft, schob es sonst
	# wie einen unendlich schweren Körper weg (Rückmeldung des Spielers). Treffer, Schieben und Überrollen rechnet das System `impact`
	# aus dem Tempo (Massenverhältnis, Impuls aufs Auto); ohne `impact` fährt das Auto durch Passanten.
	collision_mask = 1 | 4 | 16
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
	car_damage = CarDamage.new()
	car_damage.setup(body_mesh, paint, aabb)       # eigene Kopie je Auto: Lackfarbe und Beulen gehören nur diesem Fahrzeug
	mi.mesh = car_damage.mesh
	add_child(mi)
	body_mi = mi
	# Kollision: Unterbau und Kabine
	var lower := CollisionShape3D.new()
	var lb := BoxShape3D.new()
	lb.size = Vector3(size.x * 0.98, 0.62, size.z * 0.98)
	lower.shape = lb
	lower.position = Vector3(0, 0.2 + 0.62 * 0.5 + 0.1, 0)
	add_child(lower)
	var cabin := CollisionShape3D.new()
	var cb := BoxShape3D.new()
	cb.size = Vector3(size.x * 0.9, size.y - 0.95, size.z * 0.55)
	cabin.shape = cb
	cabin.position = Vector3(0, 0.95 + (size.y - 0.95) * 0.5, size.z * 0.04)
	add_child(cabin)
	# Räder
	var fz := 0.0
	var fn := 0
	var rz := 0.0
	var rn := 0
	for w in info["wheels"]:
		var wheel := VehicleWheel3D.new()
		wheel.wheel_radius = w["radius"]
		wheel.wheel_rest_length = REST_LENGTH
		wheel.suspension_travel = 0.22
		wheel.suspension_stiffness = 70.0
		wheel.suspension_max_force = mass * 14.0
		wheel.damping_compression = 0.6
		wheel.damping_relaxation = 0.85
		wheel.wheel_friction_slip = PhysicsBalance.GRIP_BASE
		wheel.wheel_roll_influence = 0.12
		wheel.use_as_steering = w["steer"]
		wheel.use_as_traction = not w["steer"]
		wheel.position = Vector3(w["pos"].x, w["radius"] + REST_LENGTH * 0.6 + ATTACH_EXTRA, w["pos"].z)
		var wm := MeshInstance3D.new()
		wm.mesh = w["mesh"]
		wm.position = Vector3(0, WHEEL_SAG_VISUAL, 0)
		wheel.add_child(wm)
		add_child(wheel)
		wheels.append(wheel)
		wheel_specs.append(w)
		_wheel_mi.append(wm)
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
	cam.fov = 72.0
	cam.near = 0.1
	cam.far = 900.0
	cam_rig.add_child(cam)


func set_driver(on: bool) -> void:
	driven = on
	if on:
		cam_yaw = rotation.y
		cam_orbit = Vector2.ZERO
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


func forward_speed() -> float:
	return -global_transform.basis.z.dot(linear_velocity)


func _physics_process(delta: float) -> void:
	_clock += delta
	_hit_cooldown = maxf(_hit_cooldown - delta, 0.0)
	_roll_free = maxf(_roll_free - delta, 0.0)
	_update_damage_effects(delta)
	_update_body_motion(delta)
	_measure_motion()
	_update_fire(delta)
	_tick_driver_effects(delta)
	if not driven:
		engine_force = 0.0
		_brake_in = 0.0
		_update_wheels(delta, false)
		_apply_forces(delta, 0.0)
		return
	var throttle := test_input.x if test_input.x != INF else Input.get_axis("move_back", "move_forward")
	if wrecked:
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
	engine_force = -f   # Godot schiebt bei positiver Kraft nach +Z; vorn ist hier -Z
	_brake_in = br
	var hand := Input.is_action_pressed("jump") if test_input.x == INF else test_hand
	handbrake_on = hand
	var s_in := test_input.y if test_input.x != INF else Input.get_axis("move_right", "move_left")
	var speed := absf(v)
	var max_steer := _steer_limit(speed)
	var rate := lerpf(PhysicsBalance.STEER_RATE_LOW, PhysicsBalance.STEER_RATE_HIGH, clampf(speed / 25.0, 0.0, 1.0))
	if absf(s_in) < 0.05:
		rate *= PhysicsBalance.STEER_RETURN
	steer_value = move_toward(steer_value, s_in * max_steer, delta * rate)
	# Schaden vorn: das Auto zieht zu einer Seite, je schneller, desto stärker
	var drag := pull * damage_front / 100.0 * Balance.CAR_PULL_STEER * clampf(speed / 12.0, 0.0, 1.0)
	drag += _flat_pull() * clampf(speed / 8.0, 0.0, 1.0)
	steering = steer_value + drag
	_update_wheels(delta, true)
	_apply_forces(delta, throttle)
	_place_camera(delta)


## Größter sinnvoller Radeinschlag bei diesem Tempo: so, dass die Querbeschleunigung die Haftung (STEER_LAT_G) nicht übersteigt.
func _steer_limit(speed: float) -> float:
	if not PhysicsBalance.STEER_ENABLED:
		return minf(0.55, 11.0 * size.z * 0.6 / (speed * speed + 1.0))
	var wheelbase := maxf(rear_z - front_z, 1.5)
	var a_max := PhysicsBalance.STEER_LAT_G * 9.81 * clampf(grip_front, 0.5, 1.0)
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
	var base: float = mass * ACCEL * (1.0 - pow(clampf(maxf(v, 0.0) / MAX_SPEED, 0.0, 1.0), 2.0)) * spec["power"] / 6500.0 * power_factor()
	if not PhysicsBalance.GEARBOX_ENABLED:
		return base
	if reverse:
		return base * 0.85 * PhysicsBalance.ENGINE_GAIN
	return base * _torque_now * PhysicsBalance.ENGINE_GAIN


## Getriebe: Gang nach Tempo wählen, Drehzahl berechnen, Drehmoment aus der Kennlinie (0 während der Schaltpause).
func _update_gear(v: float, delta: float) -> void:
	if not PhysicsBalance.GEARBOX_ENABLED:
		engine_rpm = clampf(absf(v) / MAX_SPEED, 0.0, 1.0)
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
	var top := MAX_SPEED * float(PhysicsBalance.GEAR_TOP[gear - 1])
	var rpm := PhysicsBalance.IDLE_RPM + (1.0 - PhysicsBalance.IDLE_RPM) * clampf(a / top, 0.0, 1.0)
	if _shift_t <= 0.0:
		if rpm > PhysicsBalance.SHIFT_UP_RPM and gear < PhysicsBalance.GEAR_COUNT:
			gear += 1
			_shift_t = PhysicsBalance.SHIFT_TIME
		elif gear > 1 and rpm < PhysicsBalance.SHIFT_DOWN_RPM:
			gear -= 1
			_shift_t = PhysicsBalance.SHIFT_TIME * 0.6
		top = MAX_SPEED * float(PhysicsBalance.GEAR_TOP[gear - 1])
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
	var full_brake := mass * PhysicsBalance.BRAKE_K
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
		w.wheel_friction_slip = clampf(PhysicsBalance.GRIP_BASE * g, 0.35, 4.6)
		w.brake = br
		if slip_f > PhysicsBalance.SLIP_FULL * 0.9 or slip_r > PhysicsBalance.SLIP_FULL * 0.9:
			skidding = true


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
	var target := Vector3(
		clampf(-b.z.dot(acc) * Balance.CAR_BODY_PITCH, -mx, mx),
		clampf(-acc.y * Balance.CAR_BODY_HEAVE, -0.07, 0.07),
		clampf(-b.x.dot(acc) * Balance.CAR_BODY_ROLL, -mx, mx))
	var w := 13.0
	_vis_v += ((target - _vis) * w * w - _vis_v * 2.0 * 0.5 * w) * delta
	_vis += _vis_v * delta
	_vis = _vis.clamp(Vector3(-mx, -0.09, -mx), Vector3(mx, 0.09, mx))
	var pivot := Vector3(0, 0.45, 0)
	var rot := Basis.from_euler(Vector3(_vis.x, 0.0, _vis.z))
	body_mi.transform = Transform3D(rot, pivot - rot * pivot + Vector3(0, _vis.y, 0))


## Nicken des Aufbaus in Grad (Prüfskripte).
func body_pitch_deg() -> float:
	return rad_to_deg(_vis.x)


## Motorleistung nach Schaden: 1 heil, Balance.CAR_POWER_MIN bei 100.
func power_factor() -> float:
	return lerpf(1.0, Balance.CAR_POWER_MIN, clampf(damage / 100.0, 0.0, 1.0))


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
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i) as Node
		if other == null or other is Pedestrian or other is PhysicalBone3D:
			continue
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
	body_mi.mesh = car_damage.mesh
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
	if PhysicsBalance.PARTS_ENABLED:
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
	body_mi.mesh = car_damage.mesh
	if smoke != null:
		smoke.emitting = false
	wrecked = false
	burning = false
	has_exploded = false
	glass_level = 0
	lost_parts.clear()
	_fire_t = 0.0
	_burn_t = 0.0
	if _flames != null:
		_flames.queue_free()
		_flames = null
	if _fire_light != null:
		_fire_light.queue_free()
		_fire_light = null
	for i in wheels.size():
		if wheel_flat[i]:
			wheel_flat[i] = false
			(_wheel_mi[i] as MeshInstance3D).scale = Vector3.ONE
			wheels[i].suspension_stiffness = 70.0


# --- Totalschaden, Brand, Explosion ---

func _become_wreck() -> void:
	wrecked = true
	engine_force = 0.0
	if PhysicsBalance.FIRE_ENABLED:
		_fire_t = PhysicsBalance.FIRE_DELAY


func _update_fire(delta: float) -> void:
	if not PhysicsBalance.FIRE_ENABLED or not wrecked:
		return
	if not burning:
		_fire_t -= delta
		if _fire_t <= 0.0:
			_ignite()
		return
	_burn_t += delta
	if _fire_light != null:
		_fire_light.light_energy = (2.2 + sin(_clock * 17.0) * 0.5 + sin(_clock * 9.3) * 0.4) * (0.55 if has_exploded else 1.0)
	if driven:
		GameState.hurt(PhysicsBalance.FIRE_DRIVER_DAMAGE_PER_S * delta)
	if not has_exploded and _burn_t >= PhysicsBalance.EXPLODE_DELAY:
		if _rng.randf() < PhysicsBalance.EXPLODE_CHANCE:
			_explode()
		else:
			has_exploded = true      # kein Knall, das Wrack brennt nur
	if has_exploded and _burn_t > PhysicsBalance.EXPLODE_DELAY + PhysicsBalance.FIRE_BURN_TIME:
		_extinguish()


func _ignite() -> void:
	burning = true
	_burn_t = 0.0
	var fx := CarFx.make_fire(self)
	_flames = fx["flames"]
	_fire_light = fx["light"]
	Events.send("vehicle_burning", {"vehicle": self, "pos": global_position})
	burning_started.emit(self)


func _extinguish() -> void:
	burning = false
	if _flames != null:
		_flames.emitting = false
	if _fire_light != null:
		_fire_light.light_energy = 0.0
		_fire_light.visible = false        # ein Licht mit Energie 0 zählt in manchen Renderern trotzdem zur Grenze je Objekt


func _explode() -> void:
	has_exploded = true
	CarFx.explode(self)
	exploded.emit(self)
	Events.send("vehicle_exploded", {"vehicle": self, "pos": global_position})
	if driven:
		GameState.hurt(PhysicsBalance.EXPLODE_DRIVER_DAMAGE)
		Events.send("vehicle_exit_request", {"vehicle": self})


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
	if damage >= Balance.CAR_SMOKE_FROM:
		if smoke == null:
			_make_smoke()
		var heavy := damage >= Balance.CAR_SMOKE_HEAVY
		if heavy != _smoke_heavy or not smoke.emitting:
			_smoke_heavy = heavy
			smoke.emitting = true
			smoke.amount = 26 if heavy else 12
			smoke.color_ramp.set_color(0, Color(0.15, 0.15, 0.15, 0.55) if heavy else Color(0.85, 0.85, 0.85, 0.4))
			smoke.color_ramp.set_color(1, Color(0.12, 0.12, 0.12, 0.0) if heavy else Color(0.8, 0.8, 0.8, 0.0))
	elif smoke != null and smoke.emitting:
		smoke.emitting = false


func _make_smoke() -> void:
	smoke = CPUParticles3D.new()
	smoke.name = "Rauch"
	smoke.position = Vector3(0, car_damage.hood_y + 0.1, car_damage.hood_back_z - 0.5)
	smoke.local_coords = false
	smoke.lifetime = 1.8
	smoke.direction = Vector3.UP
	smoke.spread = 22.0
	smoke.initial_velocity_min = 0.7
	smoke.initial_velocity_max = 1.4
	smoke.gravity = Vector3(0, 0.9, 0)
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 0.9
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 2.4))
	smoke.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.85, 0.85, 0.85, 0.4))
	grad.set_color(1, Color(0.8, 0.8, 0.8, 0.0))
	smoke.color_ramp = grad
	var quad := QuadMesh.new()
	quad.size = Vector2(0.6, 0.6)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	var g2 := Gradient.new()
	g2.set_color(0, Color(1, 1, 1, 1))
	g2.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g2
	mat.albedo_texture = tex
	quad.material = mat
	smoke.mesh = quad
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smoke)


func _unhandled_input(event: InputEvent) -> void:
	if not driven:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cam_orbit.x -= event.relative.x * 0.004
		cam_orbit.y = clampf(cam_orbit.y + event.relative.y * 0.003, -0.5, 0.6)
		orbit_idle = 0.0


func _place_camera(delta: float) -> void:
	orbit_idle += delta
	if orbit_idle > 1.5:
		cam_orbit = cam_orbit.lerp(Vector2.ZERO, clampf(delta * 2.5, 0, 1))
	var heading := rotation.y
	if absf(forward_speed()) < 1.0 and orbit_idle > 100.0:
		heading = cam_yaw
	cam_yaw = lerp_angle(cam_yaw, heading, clampf(delta * 4.0, 0.0, 1.0))
	var yaw := cam_yaw + cam_orbit.x
	var dist := 5.6 + size.z * 0.12
	var dir := Vector3(sin(yaw), 0, cos(yaw))        # zeigt nach hinten (+Z bei yaw 0)
	var target := global_position + Vector3(0, 1.35, 0)
	var pitch := 0.18 + cam_orbit.y + _cam_kick
	var offset := dir * dist * cos(pitch) + Vector3(0, dist * sin(pitch) + 0.6, 0)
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
	cam.fov = lerpf(cam.fov, 72.0 + clampf(absf(forward_speed()) * 0.6, 0.0, 16.0), clampf(delta * 3.0, 0, 1))

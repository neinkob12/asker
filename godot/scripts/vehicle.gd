class_name Vehicle
extends VehicleBody3D
## Fahrbares Auto: VehicleBody3D mit vier Rädern an echter Federung (VehicleWheel3D), Lenkung, Bremse, Handbremse.
## Verfolgerkamera als eigener Rig.


const MAX_SPEED := 40.0            # m/s, Gas wird darüber abgeregelt
const ACCEL := 3.2               # Motorkraft je kg (Godot-Einheit, abgestimmt mit tools/check_vehicle.gd)
const REST_LENGTH := 0.16
const ATTACH_EXTRA := 0.04        # Feinabstimmung der Radhöhe (siehe tools/check_vehicle.gd)
## Im Ruhezustand drückt das Gewicht die Federn 2,3 cm zusammen: die Räder (nur das Bild) werden so weit angehoben.
const WHEEL_SAG_VISUAL := 0.023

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

# --- Schaden (Balance.CAR_*) ---
signal damaged(amount: float, total: float)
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


func setup(model: String, paint: Color) -> void:
	model_name = model
	spec = CarModels.SPECS[model]
	var info := CarModels.parts(model)
	var aabb: AABB = info["aabb"]
	size = aabb.size
	mass = spec["mass"]
	add_to_group("vehicles")
	can_sleep = false
	collision_layer = 4
	collision_mask = 1 | 4 | 8 | 16
	contact_monitor = true
	max_contacts_reported = 6
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.25, 0.0)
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
	for w in info["wheels"]:
		var wheel := VehicleWheel3D.new()
		var phys_r: float = w.get("phys_radius", w["radius"])      # Physik-Radius kann größer sein als das sichtbare Rad (CarModels.physics_wheel_radius)
		wheel.wheel_radius = phys_r
		wheel.wheel_rest_length = REST_LENGTH
		wheel.suspension_travel = 0.22
		wheel.suspension_stiffness = 70.0
		wheel.suspension_max_force = mass * 14.0
		wheel.damping_compression = 0.6
		wheel.damping_relaxation = 0.85
		wheel.wheel_friction_slip = 3.2
		wheel.wheel_roll_influence = 0.12
		wheel.use_as_steering = w["steer"]
		wheel.use_as_traction = not w["steer"]
		wheel.position = Vector3(w["pos"].x, phys_r + REST_LENGTH * 0.6 + ATTACH_EXTRA, w["pos"].z)
		var wm := MeshInstance3D.new()
		wm.mesh = w["mesh"]
		wm.position = Vector3(0, WHEEL_SAG_VISUAL - (phys_r - float(w["radius"])), 0)   # sichtbares Rad bleibt auf dem Boden
		wheel.add_child(wm)
		add_child(wheel)
		wheels.append(wheel)
		wheel_specs.append(w)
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
		brake = mass * 0.03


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
	_update_damage_effects(delta)
	_update_body_motion(delta)
	if not driven:
		engine_force = 0.0
		brake = mass * 0.03
		return
	var throttle := test_input.x if test_input.x != INF else Input.get_axis("move_back", "move_forward")
	var v := forward_speed()
	var f := 0.0
	var br := 0.0
	if throttle > 0.0:
		if v < -0.8:
			br = mass * 0.028
		else:
			f = _engine(v) * throttle
	elif throttle < 0.0:
		if v > 0.8:
			br = mass * 0.028
		else:
			f = -_engine(-v) * 0.55
	engine_force = -f   # Godot schiebt bei positiver Kraft nach +Z; vorn ist hier -Z
	brake = br
	var hand := Input.is_action_pressed("jump") if test_input.x == INF else false
	for i in wheels.size():
		var rear: bool = not wheel_specs[i]["steer"]
		wheels[i].wheel_friction_slip = (1.1 if hand else 3.2) if rear else 3.2
	if hand:
		brake = mass * 0.04
	var s_in := test_input.y if test_input.x != INF else Input.get_axis("move_right", "move_left")
	var speed := absf(v)
	var max_steer := minf(0.55, 11.0 * size.z * 0.6 / (speed * speed + 1.0))   # Querbeschleunigung begrenzt den Einschlag
	steer_value = move_toward(steer_value, s_in * max_steer, delta * (2.2 + 1.2 * (1.0 - speed / 30.0)))
	# Schaden vorn: das Auto zieht zu einer Seite, je schneller, desto stärker
	var drag := pull * damage_front / 100.0 * Balance.CAR_PULL_STEER * clampf(speed / 12.0, 0.0, 1.0)
	steering = steer_value + drag
	_place_camera(delta)


func _engine(v: float) -> float:
	# Kraft fällt mit dem Tempo ab; über MAX_SPEED kein Gas mehr
	return mass * ACCEL * (1.0 - pow(clampf(maxf(v, 0.0) / MAX_SPEED, 0.0, 1.0), 2.0)) * spec["power"] / 6500.0 * power_factor()


## Aufbau nickt beim Gasgeben und Bremsen, wankt in Kurven und federt bei Stößen ein: eine Feder (Eigenfrequenz ca. 2 Hz, leicht
## gedämpft) folgt der Beschleunigung. Das ist nur das Bild des Aufbaus; die echte Federung der Räder läuft in der Physik.
func _update_body_motion(delta: float) -> void:
	if delta <= 0.0:
		return
	var acc := (linear_velocity - _last_vel) / delta
	_last_vel = linear_velocity
	var b := global_transform.basis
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
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var v := state.linear_velocity
	var best := 0.0
	var best_pt := Vector3.ZERO
	var hit_contact := false
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i) as Node
		if other == null or other is Pedestrian or other is PhysicalBone3D:
			continue
		var n := state.get_contact_local_normal(i)
		if absf(n.y) > 0.75:
			continue            # Boden oder Bordstein unter dem Chassis, kein Aufprall
		var factor := 1.0
		if other is RigidBody3D and not other is VehicleBody3D:
			factor = clampf((other as RigidBody3D).mass / (mass * Balance.CAR_PROP_MASS_RATIO), 0.0, 1.0)
		hit_contact = true
		var nh := Vector3(n.x, 0.0, n.z).normalized()
		var closing := 0.0
		for hv in _vhist:
			closing = maxf(closing, absf(hv.dot(nh)))
		closing *= factor
		if closing > best:
			best = closing
			best_pt = state.get_contact_local_position(i)
	if hit_contact and not _had_hit_contact and best > 0.0:
		last_impact = best
		if best > Balance.CAR_DAMAGE_MIN_SPEED and _hit_cooldown <= 0.0:
			_hit_cooldown = Balance.CAR_DAMAGE_COOLDOWN
			call_deferred("take_hit", best, best_pt)
	_had_hit_contact = hit_contact
	_vhist.pop_back()
	_vhist.push_front(v)


## Schaden aus einer Aufprallgeschwindigkeit (m/s) an einem Punkt (Weltkoordinaten, bei Prüfskripten auch relativ zum Auto).
func take_hit(impact: float, world_point: Vector3) -> void:
	var amount := minf((impact - Balance.CAR_DAMAGE_MIN_SPEED) * Balance.CAR_DAMAGE_PER_MS, 100.0)
	if amount <= 0.0:
		return
	var local_pt := to_local(world_point)
	local_pt.x = clampf(local_pt.x, -size.x * 0.5, size.x * 0.5)
	local_pt.z = clampf(local_pt.z, -size.z * 0.5, size.z * 0.5)
	apply_damage(amount, local_pt)


func apply_damage(amount: float, local_point: Vector3) -> void:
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
	car_damage.dent(local_point, dir, amount)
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


## Auto wieder heil (Prüfskripte, später eine Werkstatt).
func repair() -> void:
	damage = 0.0
	damage_front = 0.0
	damage_rear = 0.0
	pull = 0.0
	car_damage.reset()
	body_mi.mesh = car_damage.mesh
	if smoke != null:
		smoke.emitting = false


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
	var pitch := 0.18 + cam_orbit.y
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

class_name Vehicle
extends VehicleBody3D
## Fahrbares Auto: VehicleBody3D mit vier Rädern an echter Federung (VehicleWheel3D), Lenkung, Bremse, Handbremse.
## Verfolgerkamera als eigener Rig.

signal exited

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
	collision_mask = 1 | 4 | 8
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.25, 0.0)
	linear_damp = 0.05
	angular_damp = 0.6
	# Karosserie
	var mi := MeshInstance3D.new()
	var body_mesh := info["body"] as ArrayMesh
	mi.mesh = body_mesh
	add_child(mi)
	_tint(body_mesh, paint)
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
		wheel.wheel_radius = w["radius"]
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
		wheel.position = Vector3(w["pos"].x, w["radius"] + REST_LENGTH * 0.6 + ATTACH_EXTRA, w["pos"].z)
		var wm := MeshInstance3D.new()
		wm.mesh = w["mesh"]
		wm.position = Vector3(0, WHEEL_SAG_VISUAL, 0)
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


func _tint(mesh: ArrayMesh, paint: Color) -> void:
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("tint", paint)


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
	for l in headlights:
		l.light_energy = 3.0 * smoothstep(0.15, 0.6, amount) if driven or amount > 0.0 else 0.0


func forward_speed() -> float:
	return -global_transform.basis.z.dot(linear_velocity)


func _physics_process(delta: float) -> void:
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
	steering = steer_value
	_place_camera(delta)


func _engine(v: float) -> float:
	# Kraft fällt mit dem Tempo ab; über MAX_SPEED kein Gas mehr
	return mass * ACCEL * (1.0 - pow(clampf(maxf(v, 0.0) / MAX_SPEED, 0.0, 1.0), 2.0)) * spec["power"] / 6500.0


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
	cam_rig.global_position = want
	cam_rig.look_at(target + Vector3(0, 0.1, 0), Vector3.UP)
	cam.fov = lerpf(cam.fov, 72.0 + clampf(absf(forward_speed()) * 0.6, 0.0, 16.0), clampf(delta * 3.0, 0, 1))

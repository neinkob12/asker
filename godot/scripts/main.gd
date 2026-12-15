extends Node3D
## Hauptszene: baut Welt, Licht, Spieler, Autos und Passanten zusammen.

var world: WorldBuilder
var player: Player
var day_night: DayNight
var hud: Hud
var env_node: WorldEnvironment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var vehicles: Node3D
var current_vehicle: Node = null
var peds: PedManager
const PED_COUNT := 36


func _ready() -> void:
	_make_environment()
	world = WorldBuilder.new()
	world.name = "World"
	add_child(world)
	world.build()
	print("Welt gebaut: ", world.stats)

	day_night = DayNight.new()
	day_night.name = "DayNight"
	add_child(day_night)
	day_night.lamp_lights = world.lights
	day_night.setup(env_node, sun, moon)

	var sp: Dictionary = world.placement["spawn"]
	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.position = WorldBuilder.at(sp["x"], sp["y"], 0.3)
	var look: Array = sp["yaw_look_at"]
	var target := WorldBuilder.at(look[0], look[1], 0.0)
	player.rotation.y = atan2(-(target.x - player.position.x), -(target.z - player.position.z))

	hud = Hud.new()
	add_child(hud)
	vehicles = Node3D.new()
	vehicles.name = "Vehicles"
	add_child(vehicles)
	player.request_enter.connect(_on_request_enter)
	player.punch_hit.connect(func(target: Node3D, dir: Vector3) -> void: (target as Pedestrian).hit(dir))
	peds = PedManager.new()
	peds.name = "Passanten"
	add_child(peds)
	peds.setup(PED_COUNT)
	day_night.night_changed.connect(_on_night)
	set_process(true)
	_dev_args()


func _make_environment() -> void:
	env_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_color = Color(0.62, 0.6, 0.58)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_sky_affect = 0.6
	env.fog_aerial_perspective = 0.35   # Dunst in der Tiefe
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_intensity = 1.6
	env.ssao_radius = 1.5
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.05
	env_node.environment = env
	add_child(env_node)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.shadow_enabled = false
	add_child(moon)


func _process(_delta: float) -> void:
	if hud == null:
		return
	hud.clock_label.text = day_night.clock_text() + ("   (läuft)" if day_night.running else "")
	hud.hint_label.text = player.focus if player.active else ""
	if current_vehicle != null:
		hud.speed_label.text = "%d km/h" % int(absf((current_vehicle as Vehicle).forward_speed()) * 3.6)
		hud.hint_label.text = "E  Aussteigen"
	else:
		hud.speed_label.text = ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and current_vehicle != null:
		exit_vehicle()
	if event.is_action_pressed("cycle_time"):
		day_night.cycle()
	if event.is_action_pressed("toggle_clock"):
		day_night.running = not day_night.running


## Entwicklungshilfe: `godot --path godot -- --shot=bild.png --pos=x,y,z --yaw=Grad --pitch=Grad --hour=19` macht ein Bild und beendet.
func _dev_args() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("hour"):
		day_night.hour = float(args["hour"])
		day_night.target_hour = day_night.hour
		day_night.apply()
	if args.has("pos"):
		var p: PackedStringArray = String(args["pos"]).split(",")
		player.global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	if args.has("yaw"):
		player.rotation.y = deg_to_rad(float(args["yaw"]))
	if args.has("pitch"):
		player.pitch = deg_to_rad(float(args["pitch"]))
		player.head.rotation.x = player.pitch
	if args.has("ped"):
		# Ein Passant direkt vor dem Spieler (für Bilder); mit --punch wird er geschlagen
		await get_tree().physics_frame
		await get_tree().physics_frame
		var ped: Pedestrian = peds.peds[0]
		ped.global_position = player.global_position + player.global_transform.basis * Vector3(0, 0, -float(args["ped"]))
		ped.state = Pedestrian.State.PAUSE
		ped.pause_time = 999.0
		ped.model.rotation.y = player.rotation.y
		ped.look_yaw = player.rotation.y
		if args.has("punch"):
			await get_tree().create_timer(float(args["punch"])).timeout
			ped.hit(-player.global_transform.basis.z)
	if args.has("car"):
		var pp := player.global_position + player.global_transform.basis * Vector3(0, 0, -7.0)
		var v := spawn_vehicle(String(args["car"]), Color(0.55, 0.06, 0.07), Transform3D(Basis(Vector3.UP, player.rotation.y + float(args.get("carturn", "0.4"))), pp))
		if args.has("drive"):
			enter_vehicle(v)
	if args.has("nohud"):
		hud.visible = false
	if args.has("shot"):
		var delay := int(args.get("frames", "40"))
		for i in delay:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png(String(args["shot"]))
		print("Bild gespeichert: ", args["shot"])
		get_tree().quit()


func _on_night(amount: float) -> void:
	for v in vehicles.get_children():
		(v as Vehicle).set_night(amount)


## Auto nehmen: ein geparktes Auto aus der Kulisse wird zum fahrbaren Auto, ein schon fahrbares wird einfach bestiegen.
func _on_request_enter(collider: Node) -> void:
	var v: Vehicle
	if collider.has_meta("parked_car"):
		var info := world.take_parked(collider as StaticBody3D)
		v = spawn_vehicle(info["model"], info["paint"], info["transform"])
	else:
		v = collider as Vehicle
	enter_vehicle(v)


func spawn_vehicle(model: String, paint: Color, xf: Transform3D) -> Vehicle:
	var v := Vehicle.new()
	vehicles.add_child(v)
	v.setup(model, paint)
	v.global_transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.25, 0))
	v.set_night(day_night.night)
	return v


func enter_vehicle(v: Vehicle) -> void:
	current_vehicle = v
	player.set_active(false)
	player.global_position = v.global_position
	v.set_driver(true)
	v.set_night(day_night.night)


func exit_vehicle() -> void:
	var v := current_vehicle as Vehicle
	current_vehicle = null
	v.set_driver(false)
	var left := Vector3(-(v.size.x * 0.5 + 0.8), 0.25, 0)
	var right := Vector3(v.size.x * 0.5 + 0.8, 0.25, 0)
	var pos := v.global_transform * left
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(v.global_position + Vector3(0, 1, 0), pos + Vector3(0, 1, 0), 1)
	if not space.intersect_ray(q).is_empty():
		pos = v.global_transform * right
	player.global_position = pos + Vector3(0, 0.3, 0)
	player.rotation.y = v.rotation.y
	player.set_active(true)

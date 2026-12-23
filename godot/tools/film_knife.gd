extends SceneTree
## Messer im Bild, ohne die Stadt (Auftrag 66): der echte Spieler mit der echten `Armory` vor einer Figur, als Bildbogen.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 480x360 --fixed-fps 60 --script tools/film_knife.gd -- --out=<Ordner> --mode=stich [--abstand=1.2] [--teil=brust]
## Modi: `stich` (mehrmals: `--stiche=1`), `ruecken` leise von hinten, `wurf` auf die Figur, `holz`, `reifen`, `stein` Wurf auf eine Wand.
## `--seite=1` Kamera von der Seite statt aus den Augen, `--blut=0..2`, `--jedes=2` jedes zweite Bild, `--bilder=24`, `--licht=nacht`,
## `--anim=alt` alter Stil der Hände.

class NoMenus extends Node:
	func is_open() -> bool:
		return false

class Stage extends Node3D:
	var args := {}
	var player
	var peds: Node3D
	var hud: Node = null
	var menus: Node = NoMenus.new()
	var systems := {}
	var current_vehicle: Node3D = null
	var busy_scene := false
	var game_ready := true
	func player_mode() -> String:
		return ""
	func player_pos() -> Vector3:
		return player.global_position

const LOOK := {"kopf": 1.62, "hals": 1.45, "brust": 1.25, "bauch": 1.03, "bein": 0.6, "arm": 1.2}
var opts := {}
var stage: Stage
var pl
var arm
var gore
var shots: Array[Image] = []
var side_cam: Camera3D


func o(k: String, d: String) -> String:
	return String(opts.get(k, d))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for a in ["weapon_toggle", "reload"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	var gs := root.get_node("GameState")
	gs.save_path = "user://film_knife.json"
	gs.autosave_enabled = false
	var neu := o("anim", "neu") != "alt"
	(load("res://scripts/figures/mocap_style.gd") as GDScript).call("force", neu)
	(load("res://scripts/hand_motion.gd") as GDScript).call("force", neu)
	stage = Stage.new()
	root.add_child(stage)
	stage.add_child(stage.menus)
	stage.peds = Node3D.new()
	stage.add_child(stage.peds)
	_room(o("licht", "tag") == "nacht")
	pl = load("res://scripts/player.gd").new()
	stage.player = pl
	pl.position = Vector3(0, 0.05, 0)
	stage.add_child(pl)
	pl.hands.variation = false
	var fx = load("res://scripts/weapons/gun_fx.gd").new()
	stage.add_child(fx)
	gore = load("res://scripts/crime/gore.gd").new()
	stage.add_child(gore)
	gore.level = int(o("blut", "1"))
	arm = load("res://scripts/weapons/armory.gd").new()
	stage.add_child(arm)
	arm.setup(stage, pl, pl.hands)
	arm.gore = gore
	arm.give("knife")
	arm.draw("knife")
	side_cam = Camera3D.new()
	side_cam.fov = 50.0
	stage.add_child(side_cam)
	for i in 50:
		await physics_frame
	var mode := o("mode", "stich")
	var side := o("seite", "0") == "1"
	match mode:
		"stich", "ruecken":
			await _stab(mode)
		_:
			await _throw(mode)
	await _sheet(mode + ("_seite" if side else ""), int(o("spalten", "6")))
	quit()


func _ped(at: Vector3, yaw: float):
	var p = load("res://scripts/pedestrian.gd").new()
	p.position = at
	stage.peds.add_child(p)
	p.setup(int(o("seed", "9103")), {}, "civil")
	p.global_position = at
	p.stand_still(false)
	p.look_yaw = yaw
	p.stand_yaw = yaw
	p.model.rotation.y = yaw
	return p


func _look(at: Vector3) -> void:
	var d: Vector3 = at - (pl.camera.global_position)
	pl.rotation.y = atan2(-d.x, -d.z)
	pl.pitch = atan2(d.y, Vector2(d.x, d.z).length())


func _stab(mode: String) -> void:
	var dist := float(o("abstand", "1.2"))
	var p = _ped(Vector3(0, 0.05, -dist), PI if mode == "ruecken" else 0.0)
	for i in 25:
		await physics_frame
	var at: Vector3 = p.global_position + Vector3(0.0, LOOK.get(o("teil", "brust"), 1.25), 0.1)
	_look(at)
	for i in 4:
		await physics_frame
	var n := int(o("stiche", "1"))
	var every := int(o("jedes", "2"))
	var frame := 0
	for k in n:
		arm.cooldown = 0.0
		if k > 0:
			_look(p.global_position + Vector3(0, LOOK.get(o("teil", "brust"), 1.25), 0))
		arm.try_melee()
		print("Stich: ", arm.knife.stabbing)
		for i in (int(o("bilder", "24")) * every if n == 1 else 29):
			if frame % every == 0:
				await _snap()
			await physics_frame
			frame += 1
			if arm.knife.stabbing == false and i == 12:
				print(arm.knife.last)
				var h = pl.hands
				print("Handgelenk ", h.wrist_over, "  Spitze zum Einstich ", (h.weapon_node.find_child("Muzzle", true, false) as Node3D).global_position.distance_to(arm.knife.spot_world()))


func _throw(mode: String) -> void:
	var dist := float(o("abstand", "7"))
	var at := Vector3(0, 1.3, -dist)
	match mode:
		"wurf":
			var p = _ped(Vector3(0, 0.05, -dist), float(o("dreh", "0")))
			at = p.global_position + Vector3(0, LOOK.get(o("teil", "brust"), 1.25), 0)
		"holz":
			var b := _block(Vector3(0.5, 4, 0.5), Vector3(0, 2, -dist), Color(0.35, 0.24, 0.15))
			b.name = "Staemme"
		"stein":
			_block(Vector3(5, 4, 0.5), Vector3(0, 2, -dist), Color(0.6, 0.57, 0.5))
		"reifen":
			var v = load("res://scripts/vehicle.gd").new()
			v.setup("klein", Color(0.6, 0.1, 0.1))
			stage.add_child(v)
			v.place(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, -dist)), Vector3.ZERO)
			for i in 40:
				await physics_frame
			at = v.wheel_views[0].global_position
			_look(at)
	for i in 25:
		await physics_frame
	_look(at)
	arm.knife.test_aim = true
	var every := int(o("jedes", "2"))
	for i in 24:
		if i % 6 == 0:
			await _snap()
		await physics_frame
	arm.cooldown = 0.0
	print("Wurf: ", arm.knife.throw_now())
	for i in int(o("bilder", "24")) * every:
		if i % every == 0:
			var k = arm.knife.last_thrown
			if o("seite", "0") == "1" and k != null:
				side_cam.global_position = k.global_position + Vector3(1.5, 0.2, 0.5)
				side_cam.look_at(k.global_position)
			await _snap()
		if i == 12:
			arm.knife.test_aim = false
		await physics_frame
	var kn = arm.knife.last_thrown
	print(kn.result, " Lage ", kn.mode, " ", kn.global_position)
	# Nahaufnahme, wo es jetzt ist
	for ang in [0.6, 1.6]:
		side_cam.global_position = kn.global_position + Vector3(sin(ang), 0.35, cos(ang)) * 0.9
		side_cam.look_at(kn.global_position)
		opts["seite"] = "1"
		await _snap()


func _snap() -> void:
	if o("seite", "0") == "1":
		side_cam.make_current()
		if o("mode", "stich") in ["stich", "ruecken"]:
			var e: Vector3 = arm.knife.spot_world()
			side_cam.global_position = Vector3(1.5, 1.5, e.z + 0.35)
			side_cam.look_at(Vector3(0, 1.3, e.z + 0.35))
	await process_frame
	await RenderingServer.frame_post_draw
	shots.append(root.get_texture().get_image())


func _sheet(name: String, cols: int) -> void:
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var img := Image.create(w * cols, h * ceili(float(shots.size()) / cols), false, Image.FORMAT_RGB8)
	for i in shots.size():
		shots[i].convert(Image.FORMAT_RGB8)
		img.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	img.save_jpg("%s/%s.jpg" % [o("out", "/tmp"), o("name", name)], 0.88)
	print("Bild ", name)


func _room(night: bool) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.07) if night else Color(0.60, 0.67, 0.75)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.38, 0.6) if night else Color(0.62, 0.66, 0.74)
	env.ambient_light_energy = 0.28 if night else 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	if night:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(1.5, 4.0, 0.5)
		lamp.light_color = Color(1.0, 0.8, 0.5)
		lamp.light_energy = 3.0
		lamp.omni_range = 12.0
		stage.add_child(lamp)
	else:
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(35), 0)
		sun.light_energy = 1.1
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 30.0
		stage.add_child(sun)
	_block(Vector3(60, 1, 60), Vector3(0, -0.5, 0), Color(0.4, 0.4, 0.4))
	_block(Vector3(30, 6, 1), Vector3(0, 3, -18), Color(0.62, 0.5, 0.4))
	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-29, 0, -29), Vector3(29, 0, -29), Vector3(29, 0, 29), Vector3(-29, 0, 29)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nm
	stage.add_child(region)


func _block(size: Vector3, pos: Vector3, col: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	body.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	mi.material_override = m
	body.add_child(mi)
	stage.add_child(body)
	return body

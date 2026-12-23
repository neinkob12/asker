extends SceneTree
## Übersicht aller Schäden an Zweirädern (Auftrag 66, docs/kontakt.md): je Stelle und Richtung eine Zeile, nach rechts schneller. Ohne Stadt.
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 480x300 --fixed-fps 60 --script tools/shot_bike_wrecks.gd -- --out=<Datei.png> [--was=bike]

var opts := {}
var cam: Camera3D
var game: Node3D
var sys: Node
var night := false


class FakeGame extends Node3D:
	var world: Node3D
	var riding: Node = null
	var systems := {}
	func player_pos() -> Vector3:
		return Vector3.ZERO


class FakeSystem extends Node3D:
	var fx: Node3D
	var masts: Node3D
	var run_over: Node3D
	var loose: Array = []
	func _loosen_own(_w: Node) -> void:
		pass


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_bike_wrecks.json"
	gs.autosave_enabled = false
	await process_frame
	_scene()
	load("res://scripts/finds/finds_models.gd").load_all()
	game = FakeGame.new()
	game.world = Node3D.new()
	var props := Node3D.new()
	props.name = "Props"
	game.world.add_child(props)
	game.add_child(game.world)
	root.add_child(game)
	sys = FakeSystem.new()
	game.add_child(sys)
	for e: Array in [["fx", "wreck_fx"], ["masts", "poles"], ["run_over", "run_over"]]:
		var n: Node = load("res://scripts/obstacles/%s.gd" % e[1]).new()
		sys.set(e[0], n)
		sys.add_child(n)
	sys.masts.setup(game, sys.fx)
	sys.run_over.setup(game, sys)
	var what := String(opts.get("was", "bike"))
	var rows := [[-0.6, false], [-0.6, true], [0.0, false], [0.6, false], [0.6, true]]
	var speeds := [9.0, 18.0, 32.0, 55.0, 90.0]
	var size := root.size
	var sheet := Image.create(size.x * speeds.size(), size.y * rows.size(), false, Image.FORMAT_RGB8)
	for r in rows.size():
		for k in speeds.size():
			var z: float = rows[r][0]
			var at := Vector3(0, 0, 40.0)
			var w = load("res://scripts/two_wheeler.gd").new()
			w.setup(what)
			w.set_physics_process(false)
			w.collision_layer = 0
			w.collision_mask = 0
			var thing: Node3D = load("res://scripts/riders/fallen_bike.gd").new()
			game.world.add_child(thing)
			thing.stand(w, what, Transform3D(Basis.IDENTITY, at))
			RenderingServer.render_loop_enabled = false
			await physics_frame
			var dir := Vector3(0, 0, -signf(z)) if rows[r][1] else Vector3.LEFT
			var speed: float = speeds[k] / 3.6
			sys.run_over._strike(thing, dir * speed, speed, {"point": at + Vector3(0, 0.5, z), "normal": dir}, null)
			for i in 200:
				sys.run_over.tick(null, 1.0 / 60.0)
				if sys.run_over.wrecker.busy():
					OS.delay_msec(16)                 # die Helfer verbiegen in echter Zeit, ohne Bild liefen die Schritte ihnen davon
				await physics_frame
			var focus: Vector3 = thing.global_position
			cam.make_current()
			cam.look_at_from_position(focus + Vector3(1.25, 2.1, 1.25), focus)
			sheet.blit_rect(await _shot(), Rect2i(Vector2i.ZERO, size), Vector2i(size.x * k, size.y * r))
			RenderingServer.render_loop_enabled = true
			sys.run_over.clear()
			if is_instance_valid(thing):
				thing.queue_free()
			await physics_frame
	sheet.save_png(String(opts.get("out", "/tmp/schaeden.png")))
	quit()


func _scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.03, 0.04, 0.09) if night else Color(0.28, 0.42, 0.62)
	psm.sky_horizon_color = Color(0.10, 0.10, 0.16) if night else Color(0.72, 0.74, 0.76)
	psm.ground_bottom_color = Color(0.1, 0.1, 0.1)
	psm.ground_horizon_color = psm.sky_horizon_color
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(50), 0)
	sun.light_energy = 0.12 if night else 1.35
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 2, 4000)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 4000)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.36, 0.36, 0.37)
	fmat.roughness = 0.9
	fm.material_override = fmat
	ground.add_child(fm)
	root.add_child(ground)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.fov = 50.0
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	load("res://scripts/mats.gd").set_night(1.0 if night else 0.0)


func _shot() -> Image:
	cam.force_update_transform()
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img

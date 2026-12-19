extends SceneTree
## Bilder vom Löschfahrzeug (Seite, schräg vorn und hinten, neben einem Kastenwagen): xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_firetruck.gd -- --out=<Ordner>
var opts := {}
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	main.hud.visible = false
	main.day_night.running = false
	main.day_night.hour = 15.0
	main.day_night.target_hour = 15.0
	main.day_night.apply()
	main.player.set_physics_process(false)
	main.player.visible = false
	var out := String(opts.get("out", "/tmp"))
	var fb := StaticBody3D.new()
	fb.collision_layer = 1
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(300, 2, 300)
	fcs.shape = fbox
	fb.add_child(fcs)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.2, 0.2, 0.22)
	fm.material_override = fmat
	fm.position = Vector3(0, 1.0, 0)
	fb.add_child(fm)
	fb.position = Vector3(0, -1, 3000)
	main.add_child(fb)
	var base := Vector3(0.0, 0.0, 3000.0)
	var truck = main.spawn_vehicle("firetruck", Color(0.72, 0.1, 0.08), Transform3D(Basis(Vector3.UP, PI), base))
	var van = main.spawn_vehicle("van", Color(0.9, 0.9, 0.9), Transform3D(Basis(Vector3.UP, PI), base + Vector3(7.0, 0, 0)))
	for i in 60:
		await physics_frame
	print("truck size ", truck.size, " mass ", truck.mass)
	var cam := Camera3D.new()
	cam.near = 0.08
	cam.far = 800.0
	main.add_child(cam)
	cam.make_current()
	var shots := [
		["seite", Vector3(-10.0, 1.7, 3000.0), -90.0, -2.0, 45.0],
		["schraeg_vorn", Vector3(-7.5, 2.2, 3008.0), -45.0, -7.0, 55.0],
		["schraeg_hinten", Vector3(-6.5, 2.4, 2992.0), -139.4, -8.0, 55.0],
		["mit_van", Vector3(3.5, 3.0, 3016.0), 0.0, -9.0, 62.0],
	]
	for s in shots:
		cam.global_position = s[1]
		cam.rotation = Vector3(deg_to_rad(s[3]), deg_to_rad(s[2]), 0.0)
		cam.fov = s[4]
		for i in 14:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, s[0]])
		print("Bild: ", s[0])
	quit()

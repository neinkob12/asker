extends SceneTree
## Bilder von echten Passanten (Pedestrian) auf einem Boden ohne Welt: Handy-Haltung, Blick zum Spieler, Gehen (Phasen), Übergabe.
## xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_peds.gd -- out.png --mode=phone|look|walk|handover
## Optionen: --seeds=1,2  --role=customer  --dist=3  --cy=1.2  --fov=36  --side (Kamera von der Seite)  --turn=Grad  --frames=N  --evening

func _initialize() -> void:
	var out := "/tmp/peds.png"
	var mode := "phone"
	var seeds: Array = [201, 202, 203]
	var role := "customer"
	var dist := 3.4
	var cy := 1.2
	var fov := 36.0
	var side := false
	var turn := 0.0
	var frames := 40
	var evening := false
	var multi := 1
	var step := 12
	var hit_deg := 0.0
	var keys: Array = ["back", "belly", "sit", "crouch", "lean"]
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--mode="):
			mode = s.substr(7)
		elif s.begins_with("--seeds="):
			seeds.clear()
			for x in s.substr(8).split(","):
				seeds.append(int(x))
		elif s.begins_with("--role="):
			role = s.substr(7)
		elif s.begins_with("--dist="):
			dist = float(s.substr(7))
		elif s.begins_with("--cy="):
			cy = float(s.substr(5))
		elif s.begins_with("--fov="):
			fov = float(s.substr(6))
		elif s == "--side":
			side = true
		elif s == "--evening":
			evening = true
		elif s.begins_with("--turn="):
			turn = float(s.substr(7))
		elif s.begins_with("--multi="):
			multi = int(s.substr(8))
		elif s.begins_with("--keys="):
			keys = Array(s.substr(7).split(","))
		elif s.begins_with("--hit="):
			hit_deg = float(s.substr(6))
		elif s.begins_with("--step="):
			step = int(s.substr(7))
		elif s.begins_with("--frames="):
			frames = int(s.substr(9))
		elif not s.begins_with("--"):
			out = s
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.65, 0.78) if not evening else Color(0.12, 0.14, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.74) if not evening else Color(0.4, 0.44, 0.58)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	sun.light_energy = 1.1 if not evening else 0.7
	if evening:
		sun.light_color = Color(1.0, 0.7, 0.5)
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_b := StaticBody3D.new()
	floor_b.collision_layer = 1
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	fs.shape = box
	fs.position.y = -0.5
	floor_b.add_child(fs)
	var fm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	fm.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.35, 0.34)
	fm.material_override = mat
	floor_b.add_child(fm)
	root.add_child(floor_b)
	# "Spieler" = Kamera
	var player := Node3D.new()
	player.add_to_group("player")
	root.add_child(player)
	var cam := Camera3D.new()
	cam.fov = fov
	cam.current = true
	player.add_child(cam)
	await process_frame   # erst danach gelten die Knoten als im Baum
	# flaches Navigationsnetz für das Gehen
	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-30, 0, -30), Vector3(30, 0, -30), Vector3(30, 0, 30), Vector3(-30, 0, 30)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nm
	root.add_child(region)
	for i in 6:
		await physics_frame
	var PedC = load("res://scripts/pedestrian.gd")   # erst zur Laufzeit laden: braucht die Autoloads (Sfx, GameState)
	var peds: Array = []
	var n := seeds.size()
	for i in n:
		var p = PedC.new()
		root.add_child(p)
		p.setup(seeds[i], {}, role)
		p.global_position = Vector3((i - (n - 1) * 0.5) * 2.0, 0.05, 0)
		peds.append(p)
	if side:
		player.global_position = Vector3(dist, cy, 0)
		cam.look_at_from_position(player.global_position, Vector3(0, cy - 0.1, 0))
	else:
		player.global_position = Vector3(0, cy, dist)
		cam.look_at_from_position(player.global_position, Vector3(0, cy - 0.1, 0))
	await physics_frame
	await physics_frame
	for p in peds:
		p.look_yaw = deg_to_rad(turn)
		p.model.rotation.y = deg_to_rad(turn)
		p.curious = true
	match mode:
		"phone":
			for p in peds:
				p.stand_still(true)
				p.stand_timer = 999.0
		"look":
			for p in peds:
				p.stand_still(false)
				p.stand_timer = 999.0
				p.watch_player = true
				p.gawk_left = 999.0
		"walk":
			for p in peds:
				p.go_to(p.global_position + Vector3(0, 0, -30), PedC.WALK_SPEED)
		"fall", "getup":
			for p in peds:
				p.stand_still(false)
				p.stand_timer = 999.0
				p.can_get_up_always = true
				p.temper = "gawk"
			for i in 20:
				await physics_frame
			var hd := deg_to_rad(hit_deg)
			for p in peds:
				var dir := Vector3(sin(hd), 0.0, cos(hd))
				p.take_hit(dir, 999.0, p.global_position - dir)
		"keys":
			for i in peds.size():
				var p = peds[i]
				p.stand_still(false)
				p.stand_timer = 999.0
				p._ensure_keys()
				p.anim_tree.active = false
				p.blend.seq = [[0.0, p.pose_keys[keys[i % keys.size()]]]]
				p.blend.seq_time = 0.0
				p.global_position.x = (i - (peds.size() - 1) * 0.5) * 2.0
		"handover":
			for p in peds:
				p.stand_still(false)
				p.stand_timer = 999.0
				p.watch_player = true
				p.gawk_left = 999.0
				p.play_action(&"Interact")
	for i in frames:
		await physics_frame
	for k in multi:
		for i in 3:
			if (mode == "walk" or mode == "fall" or mode == "getup") and side:
				var tp: Vector3 = peds[0].global_position
				if mode != "walk":
					tp = peds[0]._hips_world()
					tp.y = 0.0
				cam.look_at_from_position(tp + Vector3(dist, cy - tp.y, 0.0), tp + Vector3(0, cy - 0.1, 0))
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		var path := out if multi == 1 else out.replace(".png", "_%d.png" % k)
		img.save_png(path)
		print("Bild ", path)
		if mode == "walk":
			for q in peds:
				print("  Tempo %.2f  x=%.2f z=%.2f  Skala %.2f" % [q.speed_now, q.global_position.x, q.global_position.z, q.anim_tree.get("parameters/Speed/scale")])
		for i in step:
			await physics_frame
	quit()

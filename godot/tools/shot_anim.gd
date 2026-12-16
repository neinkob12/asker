extends SceneTree
## Nahaufnahmen der Haltungen (Sitzen, Telefonieren, Rauchen, Anlehnen, Nervös) mit echten Passanten auf einem Boden mit Wand und Bank.
## xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_anim.gd -- --out=/pfad --shots=sit,call,smoke,lean,nervous
## Optionen: --seed=201  --role=customer  --evening  --frames=150  --angle=Grad (Kamera um die Figur)  --dist=2.4  --cy=1.25  --fov=34
## Jede Aufnahme steht als <out>/<name>.png; nach dem Namen kann "@Winkel" die Kamera drehen (z. B. smoke@60).

func _initialize() -> void:
	var out := "/tmp"
	var shots: Array = ["sit", "call", "smoke", "lean", "nervous"]
	var seed_v := 201
	var role := "customer"
	var evening := false
	var frames := 150
	var angle := 35.0
	var dist := 2.4
	var cy := 1.25
	var fov := 34.0
	var debug := false
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--out="):
			out = s.substr(6)
		elif s.begins_with("--shots="):
			shots = Array(s.substr(8).split(","))
		elif s.begins_with("--seed="):
			seed_v = int(s.substr(7))
		elif s.begins_with("--role="):
			role = s.substr(7)
		elif s == "--evening":
			evening = true
		elif s.begins_with("--frames="):
			frames = int(s.substr(9))
		elif s.begins_with("--angle="):
			angle = float(s.substr(8))
		elif s.begins_with("--dist="):
			dist = float(s.substr(7))
		elif s.begins_with("--cy="):
			cy = float(s.substr(5))
		elif s == "--debug":
			debug = true
		elif s.begins_with("--fov="):
			fov = float(s.substr(6))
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
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_b := StaticBody3D.new()
	floor_b.collision_layer = 1
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 60)
	fs.shape = box
	fs.position.y = -0.5
	floor_b.add_child(fs)
	var fm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 60)
	fm.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.35, 0.34)
	fm.material_override = mat
	floor_b.add_child(fm)
	root.add_child(floor_b)
	var player := Node3D.new()
	player.add_to_group("player")
	root.add_child(player)
	var cam := Camera3D.new()
	cam.fov = fov
	cam.current = true
	player.add_child(cam)
	await process_frame
	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-100, 0, -30), Vector3(100, 0, -30), Vector3(100, 0, 30), Vector3(-100, 0, 30)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nm
	root.add_child(region)
	for i in 6:
		await physics_frame
	var PedC = load("res://scripts/pedestrian.gd")
	var peds: Array = []
	var names: Array = []
	var angles: Array = []
	var targets: Array = []
	var labels: Array = []
	Seats.list.clear()
	for i in shots.size():
		var spec := String(shots[i])
		var at_frame := frames
		if spec.contains("#"):
			at_frame = int(spec.get_slice("#", 1))
			spec = spec.get_slice("#", 0)
		var parts := spec.split("@")
		if parts[0].contains("="):
			labels.append(parts[0].get_slice("=", 0))
			parts[0] = parts[0].get_slice("=", 1)
		else:
			labels.append(parts[0])
		names.append(parts[0])
		angles.append(float(parts[1]) if parts.size() > 1 else angle)
		targets.append(at_frame)
		var x := i * 8.0
		var p = PedC.new()
		root.add_child(p)
		p.setup(seed_v + i, {}, role)
		p.global_position = Vector3(x, 0.05, 0.0)
		p.look_yaw = 0.0
		p.model.rotation.y = 0.0
		peds.append(p)
		# Wand 0,75 m hinter der Figur (z = −0,75), Vorderseite zeigt nach +Z
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		var wc := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(5.0, 3.0, 0.4)
		wc.shape = wb
		wc.position = Vector3(x, 1.5, -0.95)
		wall.add_child(wc)
		var wm := MeshInstance3D.new()
		var wbm := BoxMesh.new()
		wbm.size = wb.size
		wm.mesh = wbm
		wm.position = wc.position
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.62, 0.55, 0.46)
		wm.material_override = wmat
		wall.add_child(wm)
		root.add_child(wall)
		if names[i] == "sit":
			# Bank wie das Modell: Sitzfläche 0,45 m hoch, Tiefe −0,32 … +0,24, Lehne bei −Z
			var bench := Node3D.new()
			bench.position = Vector3(x, 0, 0)
			root.add_child(bench)
			for part in [[Vector3(1.8, 0.05, 0.56), Vector3(0, 0.425, -0.04)], [Vector3(1.8, 0.4, 0.05), Vector3(0, 0.65, -0.3)],
					[Vector3(0.08, 0.4, 0.5), Vector3(-0.8, 0.2, -0.04)], [Vector3(0.08, 0.4, 0.5), Vector3(0.8, 0.2, -0.04)]]:
				var bm := MeshInstance3D.new()
				var bx := BoxMesh.new()
				bx.size = part[0]
				bm.mesh = bx
				bm.position = part[1]
				var bmat := StandardMaterial3D.new()
				bmat.albedo_color = Color(0.45, 0.3, 0.18)
				bm.material_override = bmat
				bench.add_child(bm)
			Seats.list.append({"pos": Vector3(x + 0.42, Seats.SEAT_TOP, -0.04), "front": Vector3(0, 0, 1), "face": 0.0, "taken": false})
	await physics_frame
	await physics_frame
	var seat_i := 0
	for i in peds.size():
		var p = peds[i]
		p.curious = false
		p.stand_still(false)
		match names[i]:
			"sit":
				var s: Dictionary = Seats.list[seat_i]
				seat_i += 1
				s["taken"] = true
				p.seat = s
				p.global_position = (s["pos"] as Vector3) + (s["front"] as Vector3) * 0.64
				p.global_position.y = 0.05
				p._begin_sit()
			"call":
				p.begin_act("call")
			"smoke", "smoke_drag":
				p.begin_act("smoke")
				p.smoke_hold = 0.1
			"smoke_hold":
				p.begin_act("smoke")
				p.smoke_hold = 99.0
			"lean":
				p.lean_wall = p._find_wall()
				print("Wand: ", p.lean_wall)
				p.begin_act("lean")
			"nervous":
				p.begin_act("nervous")
			"phone":
				p.begin_act("phone")
			"look":
				p.begin_act("look")
		p.act_time = 9999.0
		p.stand_timer = 9999.0
	var last := 0
	for t in targets:
		last = maxi(last, int(t))
	for f in range(1, last + 1):
		await physics_frame
		for i in peds.size():
			if int(targets[i]) != f:
				continue
			var p = peds[i]
			var tp: Vector3 = p.global_position
			var a := deg_to_rad(float(angles[i]))
			var target := Vector3(tp.x, cy - 0.12, tp.z)
			cam.global_position = Vector3(tp.x + sin(a) * dist, cy, tp.z + cos(a) * dist)
			cam.look_at(target)
			await process_frame
			await process_frame
			if debug:
				var sk: Skeleton3D = p.skeleton
				var hi := sk.find_bone("DEF-hand.R" if p.main_right else "DEF-hand.L")
				var fi := sk.find_bone("DEF-forearm.R" if p.main_right else "DEF-forearm.L")
				var hg := sk.get_bone_global_pose(hi)
				var fg := sk.get_bone_global_pose(fi)
				for side in ["R", "L"]:
					var hb: Transform3D = sk.get_bone_global_pose(sk.find_bone("DEF-hand." + side))
					print("HAND ", side, " X=", hb.basis.x, " Y=", hb.basis.y, " Z=", hb.basis.z)
				print("DEBUG ", names[i], " hand=", hg.origin, " forearm_dir=", (hg.origin - fg.origin).normalized(), " X=", hg.basis.x, " Y=", hg.basis.y, " Z=", hg.basis.z, " head=", sk.get_bone_global_pose(sk.find_bone("DEF-head")).origin)
			var img := root.get_viewport().get_texture().get_image()
			var path := "%s/%s.png" % [out, labels[i]]
			img.save_png(path)
			print("Bild ", path, " act=", p.act, " state=", p.state)
	quit()

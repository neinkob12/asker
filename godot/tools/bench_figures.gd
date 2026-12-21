extends SceneTree
## Kosten der Figuren (Auftrag 56, Strang figuren): Bauzeit und Rechenzeit je Bild von 40 echten Passanten auf einer Ebene, ohne Bild.
## godot --headless --path godot --script res://tools/bench_figures.gd     (läuft auch auf älteren Ständen, zum Vergleichen)

func _initialize() -> void:
	await process_frame
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(400, 1, 400)
	cs.shape = bs
	cs.position.y = -0.5
	body.add_child(cs)
	root.add_child(body)
	var reg := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-190, 0, -190), Vector3(-190, 0, 190), Vector3(190, 0, 190), Vector3(190, 0, -190)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	reg.navigation_mesh = nm
	root.add_child(reg)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 2, 0)
	cam.current = true
	root.add_child(cam)
	var ped_script := load("res://scripts/pedestrian.gd") as GDScript
	var peds := []
	var worst := 0
	var t0 := Time.get_ticks_usec()
	for i in 40:
		var t := Time.get_ticks_usec()
		var p = ped_script.new()
		p.setup(500 + i)
		p.position = Vector3(cos(i * 0.6) * (3.0 + i * 0.15), 0.02, sin(i * 0.6) * (3.0 + i * 0.15))
		root.add_child(p)
		peds.append(p)
		if i > 0:
			worst = maxi(worst, Time.get_ticks_usec() - t)
	print("Bauen: %.2f ms je Figur im Mittel, höchstens %.2f ms" % [(Time.get_ticks_usec() - t0) / 40000.0, worst / 1000.0])
	for i in 30:
		await physics_frame
	for mode in ["stehen", "gehen", "fliehen"]:
		for p in peds:
			p.anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			match mode:
				"stehen": p.stand_still(false)
				"gehen": p.walk_path(PackedVector3Array([p.position + Vector3(0, 0, 60)]), 1.3)
				"fliehen": p.panic(Vector3.ZERO)
		for i in 40:
			await physics_frame
		# nur den Baum rechnen: das ist der Teil, den die Clips teurer machen könnten
		var best := 1e9
		for run in 5:
			var t := Time.get_ticks_usec()
			for k in 20:
				for p in peds:
					p.anim_tree.advance(1.0 / 60.0)
			best = minf(best, (Time.get_ticks_usec() - t) / 800.0)
		print("%s: Animationsbaum %.1f µs je Figur und Bild" % [mode, best])
	quit()

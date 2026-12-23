extends "res://tools/film_koerper.gd"
## Abläufe von Rettungsdienst und Feuerwehr als Bildfolge, ohne die Stadt (Auftrag 66):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 480x270 --fixed-fps 60 --script tools/film_rescue.gd -- --out=<Ordner> --plan=transport [--takt=1.0] [--von=0] [--bis=200]
## `--takt` Sekunden zwischen zwei Bildern, `--phase=push_there,lower` nur diese Phasen, `--nah=1` Kamera nah an Person a, `--quer=` Lage des Verletzten.

const RLab = preload("res://tools/rescue_lab.gd")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	lab = RLab.new()
	await lab.setup(self)
	_scene()
	await _run(o("plan", "transport"))
	quit()


func _run(plan: String) -> void:
	if plan in ["hose", "extinguisher"]:
		var truck: Dictionary = lab.truck("firetruck", Vector3.ZERO, 0.0)
		var team: Array = lab.crew("crew_fire", [Vector3(-1.9, 0, -1.6), Vector3(1.9, 0, -1.6)])
		var spot := Vector3(float(o("x", "3.0")), 0, float(o("z", "15.0")))
		var f: Node3D = lab.wreck(spot) if plan == "hose" else lab.small_fire(spot)
		cam.make_current()
		await _film(lab.start(truck, team, plan, null, {"kind": "fire", "fire": f}), plan)
		return
	var car: Dictionary = lab.truck("rettungswagen", Vector3.ZERO, 0.0)
	var people: Array = lab.crew("crew_ems", [Vector3(-1.7, 0, -1.4), Vector3(1.7, 0, -1.4)])
	var pat = await lab.fallen(Vector3(float(o("x", "4.0")), 0, float(o("z", "7.5"))), deg_to_rad(float(o("quer", "70"))), "dead" if plan in ["cover", "collect"] else "hurt", int(o("seed", "9107")))
	cam.make_current()
	var j = lab.start(car, people, plan, pat)
	print("Plan ", j.plan, " Seite ", j.side, " Weg ", j._way_len)
	await _film(j, plan)


func _film(j, plan: String) -> void:
	RenderingServer.render_loop_enabled = false
	var every := float(o("takt", "1.0"))
	var only: Array = Array(o("phase", "").split(",", false))
	var last := -9.0
	var ph := ""
	var page := 0
	var i := 0
	while not j.done and i < 60 * int(o("bis", "200")):
		lab.tick(1.0 / 60.0)
		await physics_frame
		i += 1
		if j.phase() != ph:
			if not only.is_empty() and ph == only[-1]:
				break
			ph = j.phase()
			print("%6.1f  %s" % [j.time, ph])
			if opts.has("lage"):
				print("     Trage ", j.stretcher.global_position if j.stretcher != null else 0, " Verletzter ", j._pat.origin, " Weg ", j.value("way"))
		if j.time < float(o("von", "0")) or j.time - last < every or (not only.is_empty() and not ph in only):
			continue
		last = j.time
		if DisplayServer.get_name() == "headless":
			continue
		_camera(j)
		RenderingServer.render_loop_enabled = true          # gezeichnet wird nur für ein Bild, sonst dauert der Film Minuten
		await process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		shots.append(root.get_viewport().get_texture().get_image())
		RenderingServer.render_loop_enabled = false
		if shots.size() >= int(o("bilder", "24")):
			await _sheet("%s%s_%02d" % [plan, o("name", ""), page], int(o("spalten", "4")))
			page += 1
	await _sheet("%s%s_%02d" % [plan, o("name", ""), page], int(o("spalten", "4")))
	print("Ende nach %.1f s, Abbruch '%s', Aussetzer %d, geschoben %.1f s" % [j.time, j.aborted, j.misses, j.pushed])
	print("Griffe ", j.grips)
	if j.fire != null:
		print("Gelöscht mit %.0f Punkten, Strahl im Ziel %.1f s, aus: %s" % [j.fire.sprayed, j.fire.landed, j.fire.target.is_out()])
	for a in j.crew:
		for l in a.record:
			if l[1] > 4.0:
				print("  lang: ", a.role, " ", l[0], " %.1f" % l[1])


func _camera(j) -> void:
	var a: Vector3 = j.crew[0].ped.global_position
	var b: Vector3 = j.crew[1].ped.global_position
	var mid := (a + b) * 0.5
	if opts.has("nah"):
		mid = (a if o("nah", "a") != "b" else b)
	var w := deg_to_rad(float(o("winkel", "35")))
	var d := float(o("weg", "5.0")) + (0.0 if opts.has("nah") else a.distance_to(b) * 0.6)
	cam.fov = 50.0
	cam.global_position = mid + Vector3(cos(w) * d, float(o("hoch", "2.0")), sin(w) * d)
	cam.look_at(mid + Vector3(0, 0.8, 0))
	cam.reset_physics_interpolation()

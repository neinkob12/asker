extends SceneTree
## Rettungsdienst oder Feuerwehr im laufenden Spiel als Bilderbogen (Auftrag 66), die ganze Stadt lädt mit:
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --resolution 640x360 \
##     --fixed-fps 60 --script tools/shot_rescue_live.gd -- --out=/abs/ordner [--was=opfer|tot|feuer] [--takt=9] [--stunde=15]
## Gerendert werden nur die gespeicherten Bilder; der Wagen kommt im Zeitraffer.

var main: Node
var opts := {}


func _shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":                # nur der Ablauf, ohne Bilder
		return
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await process_frame
	root.get_texture().get_image().save_jpg(path, 0.9)
	RenderingServer.render_loop_enabled = false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out := String(opts.get("out", "/tmp"))
	var what := String(opts.get("was", "opfer"))
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_rescue_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,crime,wanted,carfire,figures,shops,obstacles", "nopatrol": "1"}
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	while not main.game_ready:
		await process_frame
	print("bereit nach %.0f s" % (Time.get_ticks_msec() / 1000.0))
	var hour := float(opts.get("stunde", "15"))
	main.day_night.running = false
	main.day_night.hour = hour
	main.day_night.target_hour = hour
	main.day_night.apply()
	for i in 60:
		await physics_frame
	var tr: Node = main.systems["traffic"]
	var w: Node = main.systems["wanted"]
	var pp: Vector3 = main.player.global_position
	var lane: Array = tr.sim.pursuit.place_near(Vector2(pp.x, pp.z))
	var road: Vector2 = tr.sim.net.pos_at(lane[0], lane[1])
	var here := Vector3(road.x, 0, road.y)
	here = load("res://scripts/nav_points.gd").closest(main.player.get_world_3d().navigation_map, here + (pp - here).limit_length(13.0))
	var target: Node3D
	if what == "feuer":
		target = main.spawn_vehicle("kombi", Color(0.3, 0.3, 0.35), Transform3D(Basis.IDENTITY, here + Vector3(0, 0.4, 0)))
		await physics_frame
		target.ignite(true)
	else:
		var next: Node3D = null
		for p in get_nodes_in_group("pedestrians"):
			if p.role == "civil" and not p.dead and not p.is_protected() and (next == null or p.global_position.distance_to(here) < next.global_position.distance_to(here)):
				next = p
		next.global_position = here + Vector3(0, 0.05, 0)
		await physics_frame
		target = w.spawn_injured_near(here)
		target.wound_count = 3
		if what == "tot":
			target.die(Vector3.FORWARD)
		w.report_injured(target, 0.0)
	var cam := Camera3D.new()
	cam.fov = 48.0
	main.add_child(cam)
	main.hud.visible = false
	var job = null
	var n := 0
	var next_at := 1.0
	for step in 14000:
		if job == null:
			for k in 10:
				tr.sim.step(1.0 / 25.0)
			tr.call("_handle_events")
			tr.call("_sync_bodies")
		await physics_frame
		for inc in w.incidents.duplicate():
			inc["delay"] = 0.0
			if inc["target"] != target and String(inc["state"]) == "wait":
				w.incidents.erase(inc)
		for u in w.units:
			if u.has("job") and u["state"] == "job" and u["incident"]["target"] == target:
				job = u["job"]
		if step % 200 == 0:
			print("%d Bilder nach %.0f s: %s" % [step, Time.get_ticks_msec() / 1000.0, w.units.map(func(u: Dictionary) -> String: return u["state"])])
		if job == null:
			continue
		if job.done:
			break
		if job.time >= next_at:
			next_at += float(opts.get("takt", "9"))
			var mid: Vector3 = (job.crew[0].ped.global_position + job.crew[1].ped.global_position) * 0.5 + Vector3(0, 0.9, 0)
			cam.global_position = _view(mid, job)
			cam.look_at(mid)
			cam.make_current()
			print("%s %.0f s %s" % [job.plan, job.time, job.phase()])
			await _shot("%s/%s_%02d.jpg" % [out, what, n])
			n += 1
	if job != null and job.aborted != "":
		for a in job.crew:
			var inv: Transform3D = (job.car_xf.call() as Transform3D).affine_inverse()
			print("  %s bei %.1v, Ziel %.1v, %s, hing an %s, %.1f s geschoben, Schritt %.1f s, fällig %.1f s, Welt %.1v" % [a.role, inv * a.ped.global_position, inv * (a.goal.get("at", Vector3.ZERO) as Vector3), a.step(), a.blocker, a._shoved, a.t, a._due, a.ped.global_position])
		print("  ", job.missed_steps)
	print("Ende: ", job.plan if job != null else "kein Einsatz", " ", job.aborted if job != null else "")
	quit()


## Ein freier Blick: rundherum suchen, wo nichts zwischen Kamera und Leuten steht (am liebsten schräg von hinten am Wagen)
func _view(mid: Vector3, job) -> Vector3:
	var space: PhysicsDirectSpaceState3D = main.get_viewport().world_3d.direct_space_state
	var rear: Vector3 = job.frame("rear").basis.z
	for far: float in [7.0, 5.0, 3.5]:
		for k in 12:
			var a := 0.6 + (k / 2.0 if k % 2 == 0 else -(k + 1) / 2.0) * TAU / 12.0
			var p := mid + rear.rotated(Vector3.UP, a) * far + Vector3(0, 1.3, 0)
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(mid, p, 1 | 4)).is_empty() \
					and space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 40, 0), p, 1)).is_empty():      # nicht im Haus
				return p
	return mid + Vector3(3, 2, 3)

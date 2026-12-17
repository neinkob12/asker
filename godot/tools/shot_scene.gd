extends SceneTree
## Bilder von Figuren aus der Nähe: ein Streifenbeamter, der mit der Dienstpistole zielt, und die Fahrgäste am Bahnsteig.
## Das Spiel startet ganz normal; eine eigene Kamera stellt sich vor die Figur.
##
## Aufruf (braucht einen Bildschirm, im Container über xvfb und lavapipe; dauert einige Minuten, weil die Stadt gebaut wird):
##   godot --path godot --rendering-driver vulkan --resolution 960x540 --script tools/shot_scene.gd -- --bild=/abs/pfad/szene
## Es entstehen <pfad>_beamter.png, <pfad>_beamter_fern.png, <pfad>_pistole.png (die Waffe ganz nah) und <pfad>_bahnsteig.png.
## Weitere Angaben: --stunde=14 (Uhrzeit), --warten=420 (Physikbilder Vorlauf, damit Fahrgäste da sind), --nur=beamter,bahnsteig.

var main: Node
var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _wanted(view: String) -> bool:
	var only := _arg("nur", "")
	return only == "" or view in only.split(",")


func _run() -> void:
	var out := _arg("bild", "")
	if out == "":
		push_error("--bild=/abs/pfad fehlt")
		quit(1)
		return
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_scene_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "tram", "new": "1", "hour": _arg("stunde", "14"), "nohud": "1", "nocustomers": "1", "tram_now": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	if not main.game_ready:
		push_error("Spiel nicht bereit")
		quit(1)
		return
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 400.0
	root.add_child(cam)
	cam.make_current()

	# Fahrgäste am Bahnsteig: Der Spieler steht in der Nähe, damit die Figuren voll gezeichnet werden.
	var tram: Node = main.systems.get("tram")
	if _wanted("bahnsteig") and tram != null and tram.passengers != null:
		var pax: Node = tram.passengers
		for i in int(_arg("warten", "420")):
			if i % 30 == 0 and not pax.recs.is_empty():
				main.player.global_position = (pax.recs[0]["ped"] as Node3D).global_position + Vector3(6.0, 0.3, 6.0)
			await physics_frame
		# Das Gleis mit den meisten Figuren; die Kamera steht auf dem Bahnsteig und schaut ihn entlang.
		var by_track := {}
		for rec in pax.recs:
			if is_instance_valid(rec["ped"]):
				var list: Array = by_track.get(rec["track"], [])
				list.append((rec["ped"] as Node3D).global_position)
				by_track[rec["track"]] = list
		var pts: Array = []
		for t in by_track:
			if (by_track[t] as Array).size() > pts.size():
				pts = by_track[t]
		print("Fahrgäste: ", pax.recs.size(), "  auf dem vollsten Bahnsteig: ", pts.size(), "  Zähler: ", pax.stats)
		if not pts.is_empty():
			var mid := Vector3.ZERO
			for q in pts:
				mid += q
			mid /= float(pts.size())
			var far: Vector3 = pts[0]
			for q in pts:
				if (q as Vector3).distance_to(mid) > far.distance_to(mid):
					far = q
			var along := far - mid
			along.y = 0.0
			along = along.normalized() if along.length() > 0.5 else Vector3(0, 0, 1)
			# vier Meter vor der Figur, die der Mitte am nächsten steht: Die anderen stehen dahinter den Bahnsteig entlang
			var near: Vector3 = pts[0]
			for q in pts:
				if (q as Vector3).distance_to(mid) < near.distance_to(mid):
					near = q
			main.player.global_position = near - along * 8.0 + Vector3.UP * 0.3
			await _take(near - along * 4.0 + Vector3.UP * 1.8, near + along * 3.0 + Vector3.UP * 1.1, out + "_bahnsteig.png", 62.0)

	# Streifenbeamter zielt auf einen Punkt neben der Kamera
	if _wanted("beamter") and main.patrol != null and not main.patrol.officers.is_empty():
		main.patrol.set_physics_process(false)          # die Streife soll ihm keine neuen Befehle geben
		var cop: Node3D = main.patrol.officers[0]      # ohne Typ „Pedestrian“: der hängt an Autoloads, die es beim Übersetzen eines Werkzeugs noch nicht gibt
		main.player.global_position = cop.global_position + Vector3(0.0, 0.3, 9.0)
		for i in 20:
			await physics_frame
		var at := cop.global_position
		var aim := at + Vector3(0.6, 1.4, 4.0)
		for i in 90:
			cop.aim_at(aim)
			await physics_frame
		at = cop.global_position
		await _take(at + Vector3(1.9, 1.5, 2.6), at + Vector3.UP * 1.25, out + "_beamter.png", 50.0)
		await _take(at + Vector3(4.5, 1.6, 7.5), at + Vector3.UP * 1.2, out + "_beamter_fern.png", 50.0)
		if cop.get("gun_prop") != null:
			var g: Vector3 = cop.gun_prop.global_position
			await _take(g + Vector3(0.55, 0.12, 0.25), g, out + "_pistole.png", 40.0)
	quit(0)


## Stellt die Kamera und speichert das Bild.
func _take(eye: Vector3, target: Vector3, path: String, fov: float) -> void:
	cam.fov = fov
	cam.near = 0.05
	for i in 3:
		cam.global_position = eye
		cam.look_at(target, Vector3.UP)
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("Bild gespeichert: ", path)

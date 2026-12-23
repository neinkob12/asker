extends SceneTree
## Schießen im laufenden Spiel als Bilderbogen (Auftrag 65): MP an Hauswand, Fenster, Auto und Boden, dazu aus dem fahrenden Auto.
##   xvfb-run -a godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 960x540 --script tools/shot_gunfeel.gd -- --aus=/abs/ordner [--waffe=smg] [--stunde=15] [--nur=stone,glass,metal,asphalt,auto]
## Die ganze Stadt lädt mit; ohne Grafikkarte dauert das einige Minuten. Gerendert werden nur die gespeicherten Bilder.

var main: Node
var out := ""


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _run_frames(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await process_frame
	RenderingServer.render_loop_enabled = true


func _shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	await process_frame
	root.get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)


func _initialize() -> void:
	out = _arg("aus", "/tmp")
	DirAccess.make_dir_recursive_absolute(out)
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_gunfeel_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "crime,actions,shops", "nopatrol": "1"}
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	while not main.game_ready:
		await process_frame
	var hour := float(_arg("stunde", "15"))
	main.day_night.running = false
	main.day_night.hour = hour
	main.day_night.target_hour = hour
	main.day_night.apply()
	gs.hour = hour
	await _run_frames(120)
	var crime: Node = main.systems["crime"]
	var id := _arg("waffe", "smg")
	crime.armory.give(id, 30, 200)
	crime.armory.draw(id)
	var pl: Node3D = main.player
	var of: GDScript = load("res://scripts/weapons/shot_surface.gd")
	for kind in _arg("nur", "stone,glass,metal,asphalt,auto").split(","):
		if kind == "auto":
			await _car(crime)
			continue
		if not _stand_before(pl, of, kind):
			print("nichts gefunden: ", kind)
			continue
		await _run_frames(40)
		var n := 0
		for f in 44:
			if f % 5 == 0 and f < 36:
				var r: Dictionary = crime.armory.try_fire()
				if f == 0:
					print(kind, " → ", r.get("surface", "?"), " ", r.get("result", r.get("kind", "")))
			if f in [0, 2, 5, 10, 15, 25, 35, 43]:      # 0, 5, 10 … sind die Schüsse selbst: Das Feuer steht nur ein Bild
				await _shot("%s_%d" % [kind, n])
				n += 1
			else:
				await _run_frames(1)
	quit()


## Sucht rund um den Spieler einen Treffer des Materials in 3 bis 8 m Entfernung und stellt den Blick darauf.
func _stand_before(pl: Node3D, of: GDScript, kind: String) -> bool:
	var space := main.get_viewport().world_3d.direct_space_state
	var start := pl.global_position
	for ring in 14:
		for k in 8:
			var a := TAU * k / 8.0
			var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(start + Vector3(cos(a), 0, sin(a)) * ring * 5.0 + Vector3(0, 2.5, 0), start + Vector3(cos(a), 0, sin(a)) * ring * 5.0 - Vector3(0, 2, 0), 1))
			if ground.is_empty() or absf((ground["position"] as Vector3).y - start.y) > 0.5:
				continue
			var eye: Vector3 = (ground["position"] as Vector3) + Vector3(0, 1.65, 0)
			for yaw in 24:
				var tilt := -0.42 if kind == "asphalt" else (-0.12 if kind == "metal" else 0.03)
				var dir := Basis.from_euler(Vector3(tilt, TAU * yaw / 24.0, 0)) * Vector3.FORWARD
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + dir * 9.0, pl.collision_mask | 4))
				if hit.is_empty() or eye.distance_to(hit["position"]) < 3.0 or String(of.call("of", hit)) != kind:
					continue
				pl.global_position = eye - Vector3(0, 1.6, 0)
				pl.velocity = Vector3.ZERO
				pl.rotation.y = TAU * yaw / 24.0
				pl.pitch = tilt
				return true
	return false


func _car(crime: Node) -> void:
	var v = main.spawn_vehicle("kombi", Color(0.3, 0.3, 0.35), Transform3D(Basis.IDENTITY, main.spawn_point + Vector3(6.0, 0.8, 6.0)))
	await _run_frames(5)
	main.enter_vehicle(v)
	await _run_frames(5)
	crime.armory.reset()                         # volles Magazin
	crime.armory.give("smg", 30, 200)
	crime.armory.draw("smg")
	await _run_frames(60)
	var act: Node = main.systems["actions"]
	print("Autofenster bereit: ", act.driveby.car_ok(), " ", act.driveby.in_car())
	var n := 0
	for f in 34:
		if f % 6 == 0:
			var r: Dictionary = act.driveby.fire()
			if f == 0:
				print("aus dem Auto: ", r.keys())
		if f in [0, 6, 12, 18, 24, 33]:
			await _shot("auto_%d" % n)
			n += 1
		else:
			await _run_frames(1)

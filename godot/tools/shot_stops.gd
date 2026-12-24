extends SceneTree
## Bilder der Bahnsteige ohne die Stadt (Auftrag 63): Boden, Haltestellen, Bahn und Abfahrtstafeln, in Sekunden statt Minuten.
##   godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_stops.gd -- --ordner=/abs [--halte=0,3]
##         [--blicke=laengs,zurueck,belag,gleis,hinten,rampe,tafel,quer] [--nacht=1] [--bahn=0] [--nass=1] [--stops=/abs/stops.glb] [--vorher=1]
## Halte: 0 bis 7 (je Halt erst Gleis 0, dann Gleis 1). `--stops` lädt eine andere Datei als die der Welt, `--vorher=1` lässt die Tafeln weg.

const Vehicle := preload("res://scripts/life/transit/transit_vehicle.gd")
const Models := preload("res://scripts/life/transit/transit_models.gd")
const Boards := preload("res://scripts/life/tram/tram_boards.gd")
const Track := preload("res://scripts/life/tram/tram_track.gd")
const B := preload("res://scripts/life/tram/tram_balance.gd")


func _initialize() -> void:
	_run.call_deferred()


func _arg(n: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.substr(n.length() + 3)
	return fallback


func _glb(path: String) -> Node3D:
	if path.begins_with("res://"):
		return (load(path) as PackedScene).instantiate()
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(path, st)
	return doc.generate_scene(st)


func _run() -> void:
	var night := _arg("nacht", "0") == "1"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.09) if night else Color(0.6, 0.7, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.38, 0.6) if night else Color(0.75, 0.78, 0.82)
	env.ambient_light_energy = 0.3 if night else 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	sun.light_energy = 0.05 if night else 1.1
	sun.shadow_enabled = true
	root.add_child(sun)
	var pj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_arg("daten", "res://data/placement.json")))
	var ground := _glb("res://assets/world/ground.glb")
	root.add_child(ground)
	for n: MeshInstance3D in ground.find_children("*", "MeshInstance3D", true, false):      # die Farben setzt sonst world_builder.gd
		for i in n.mesh.get_surface_count():
			var m := StandardMaterial3D.new()
			var tag := (String(n.name) + String(n.mesh.surface_get_material(i).resource_name)).to_lower()
			m.albedo_color = Color(0.30, 0.27, 0.24) if "track" in tag or "bed" in tag else Color(0.4, 0.42, 0.45) if "rail" in tag \
					else Color(0.42, 0.41, 0.39) if "walk" in tag or "side" in tag else Color(0.16, 0.16, 0.17)
			m.roughness = 0.95
			n.set_surface_override_material(i, m)
	var stops := _glb(_arg("stops", "res://assets/world/stops.glb"))
	root.add_child(stops)
	for n: MeshInstance3D in stops.find_children("*", "MeshInstance3D", true, false):       # Belag und Kelche wie in world_builder.gd
		for i in n.mesh.get_surface_count():
			var m := n.mesh.surface_get_material(i) as StandardMaterial3D
			if m != null and Mats.PLATFORM_KINDS.has(m.resource_name):
				n.set_surface_override_material(i, Mats.platform(m))
			elif m != null and m.resource_name == "cup":
				m.emission_energy_multiplier = 1.7 if night else 0.0
	Mats.set_wetness(float(_arg("nass", "0")))
	if night:
		for q: Array in (pj["stops"] as Dictionary).get("lamps", []):
			var l := OmniLight3D.new()
			l.position = Vector3(q[0], q[2], -float(q[1]))
			l.omni_range = 15.0
			l.omni_attenuation = 1.6
			l.light_energy = 3.0
			l.light_color = Color(0.8, 0.9, 1.0)
			root.add_child(l)
	Models.set_night(1.0 if night else 0.0)
	var rails: Array = Track.load_all("res://data/tram.json", B.BRAKE * 0.8)
	var before := _arg("vorher", "0") == "1"
	var boards = Boards.new()
	root.add_child(boards)
	var displays: Array = pj["stops"].get("displays", [])
	if not before:
		boards.setup(displays, rails)
		var signs = preload("res://scripts/life/tram/tram_signs.gd").new()
		root.add_child(signs)
		signs.setup(boards.boards, func(t: int, k: int) -> String: return String(rails[t].stops[k]["name"]))
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.near = 0.05
	root.add_child(cam)
	cam.current = true
	for hs in _arg("halte", "0").split(","):
		var h := int(hs)
		var d: Array = displays[h]
		var pos := Vector3(d[0], d[4], d[1])
		var dir := Vector3(d[2], 0, d[3]).normalized()
		var to_track := Vector3.UP.cross(dir)
		var track = rails[h % 2]
		var s: float = track.project(pos, 60.0).x
		var wagons := []
		if _arg("bahn", "1") == "1":
			var best := 0
			for k in track.stops.size():
				if absf(float(track.stops[k]["s"]) - 20.0 - s) < absf(float(track.stops[best]["s"]) - 20.0 - s):
					best = k
			var nose: float = float(track.stops[best]["s"])
			for w in 2:
				var v := Vehicle.new()
				root.add_child(v)
				v.build("tram", w + 3)
				v.front_lit = w == 0
				v.rear_lit = w == 1
				var xfs := []
				var front := nose - w * 29.5
				for p in v.lay["parts"]:
					var c := front - float(p["front"]) - float(p["len"]) * 0.5
					xfs.append(Transform3D(Basis.looking_at(track.dir_at(c)), (track.pos_at(c) as Vector3) + Vector3(0, -B.RIDE_DROP, 0)))
				v.snap(xfs)
				v.set_texts("15", B.LINES[0][1 + h % 2], "Nächster Halt: Chlodwigplatz")
				wagons.append(v)
		var eye := Vector3(0, 1.65, 0)
		var c0 := pos + to_track * 0.5
		var views := {
			"laengs": [c0 - dir * 13.0 + eye, c0 + Vector3(0, 1.9, 0)],
			"zurueck": [c0 + dir * 13.0 + eye, c0 + Vector3(0, 1.9, 0)],
			"tafel": [c0 - dir * 5.0 + eye, c0 + Vector3(0, 2.7, 0)],
			"nah": [c0 - dir * 2.2 + eye + Vector3(0, 0.6, 0), c0 + Vector3(0, 2.95, 0)],
			"schild": [c0 - dir * (B.SIGN_BACK + 1.6) + to_track * 1.7 + eye, c0 - dir * B.SIGN_BACK + Vector3(0, 1.8, 0)],
			"gleis": [c0 + to_track * 2.6 + dir * 8.0 + Vector3(0, 1.1, 0), c0 - dir * 10.0 + Vector3(0, -0.4, 0)],
			"kante": [c0 + to_track * 2.9 - dir * 1.0 + Vector3(0, 0.6, 0), c0 - to_track * 0.6 - dir * 5.0 + Vector3(0, -0.2, 0)],
			"hinten": [c0 - to_track * 5.5 + dir * 9.0 + Vector3(0, 1.2, 0), c0 + dir * 3.0 + Vector3(0, 0.2, 0)],
			"belag": [c0 + to_track * 0.1 + dir * 6.5 + Vector3(0, 1.3, 0), c0 + to_track * 0.2 + dir * 9.5 + Vector3(0, 0.0, 0)],
			"lampe": [c0 + to_track * 0.6 + dir * 3.5 + eye, c0 + dir * 9.0 + Vector3(0, 2.9, 0)],
			"rampe": [c0 - to_track * 2.6 + dir * 33.0 + Vector3(0, 1.3, 0), c0 + dir * 20.0 + Vector3(0, 0.2, 0)],
			"quer": [c0 + to_track * 9.0 - dir * 14.0 + Vector3(0, 1.1, 0), c0 - dir * 2.0 + Vector3(0, 0.8, 0)],
		}
		for n in _arg("blicke", "laengs,gleis,hinten").split(","):
			cam.global_position = views[n][0]
			cam.look_at(views[n][1])
			for i in 16:
				await process_frame
				if not before:
					boards.refresh(cam.global_position, func(t: int, _s: int) -> Array:
						return [["15", B.LINES[0][1 + t], 0.0], ["16", B.LINES[1][1 + t], 290.0], ["15", B.LINES[0][1 + t], 700.0], ["16", B.LINES[1][1 + t], 990.0]], 1.0 if night else 0.0, "Mittwoch   17:26 Uhr")
				for v in wagons:
					v.update_visual(cam.global_position, 1.0 if night else 0.0, false, 0.016)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%d%s.png" % [_arg("ordner", "/tmp"), n, h, "_nacht" if night else ""])
		for v in wagons:
			v.queue_free()
	quit(0)

extends SceneTree
## Misst Dreiecke, Zeichenaufrufe und Texturspeicher des Teils natur, an und aus, an vier Blicken (mit echtem Renderer, klein):
##   xvfb-run … godot --path godot --rendering-driver vulkan --resolution 480x270 --script res://tools/platz/mess_natur.gd
## Mit `-- --ordner=<Ordner>` zusätzlich je Blick ein Bild an und aus, dazu Räder und Bahn aus der Nähe; `--nur=raeder,bahn` wählt aus.

const VIEWS := {"platz": [Vector3(-3.0, 1.7, 40.0), Vector3(-14.0, 6.0, -10.0)], "sueden": [Vector3(30.0, 1.5, 73.0), Vector3(-30.0, 2.6, 79.0)],
	"autos": [Vector3(1.6, 1.45, -26.6), Vector3(7.6, 0.75, -22.3)], "gleise": [Vector3(-40.0, 1.7, 10.0), Vector3(20.0, 4.0, 40.0)]}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts := {}                       # `--teil=0` lädt den Teil gar nicht: so sieht man, was seine Bilder und Netze an Speicher kosten
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://mess_natur.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "systems": "shops,finds,tram,platz", "platz": "0" if opts.get("teil", "1") == "0" else "natur", "grafik": "hoch"}
	root.get_viewport().disable_3d = true
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	var cam := Camera3D.new()
	cam.far = 1200.0
	cam.fov = 70.0
	root.add_child(cam)
	cam.make_current()
	var views := VIEWS.duplicate()
	if opts.has("ordner"):
		main.day_night.running = false
		main.day_night.hour = 13.0
		main.day_night.target_hour = 13.0
		for c in main.find_children("*", "CanvasLayer", true, false):
			(c as CanvasLayer).visible = false
		main.player.global_position = Vector3(5.0, 0.3, 40.0)
		var t0 := Time.get_ticks_msec()                 # Zellen und Züge kommen erst nach und nach
		while Time.get_ticks_msec() - t0 < 25000:
			await process_frame
		views["raeder"] = _bikes(main)
		var tram: Node3D = null
		for n: Node3D in get_nodes_in_group("trams"):
			if not n.is_visible_in_tree() or n.global_position == Vector3.ZERO:
				continue
			if tram == null or n.global_position.distance_to(Vector3(-3, 0, 18)) < tram.global_position.distance_to(Vector3(-3, 0, 18)):
				tram = n
		if tram != null:
			tram.process_mode = Node.PROCESS_MODE_DISABLED
			var f := -tram.global_transform.basis.z
			views["bahn"] = [tram.global_position + f * 6.0 + f.cross(Vector3.UP) * 5.0 + Vector3(0, 1.7, 0), tram.global_position + Vector3(0, 1.6, 0) - f * 3.0]
			print("Bahn bei ", tram.global_position)
	root.get_viewport().disable_3d = false
	for v: String in views:
		if opts.has("nur") and not String(opts["nur"]).split(",").has(v):
			continue
		cam.look_at_from_position(views[v][0], views[v][1])
		for on: bool in ([false] if opts.get("teil", "1") == "0" else [false, true]):
			main.systems["platz"].switch(on)
			for i in 4:
				await process_frame
			print("%-8s %-4s Dreiecke %8d  Aufrufe %5d  Texturen %5.0f MB  Netze %5.0f MB" % [v, "an" if on else "aus", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0])
			if opts.has("ordner"):
				root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [opts["ordner"], v, "an" if on else "aus"])
	print("fertig")
	OS.kill(OS.get_process_id())


## Blick auf die dichteste Gruppe abgestellter Räder
func _bikes(main: Node) -> Array:
	var all: Array = main.systems["platz"].parts["natur"].bikes.items
	var best := Vector3.ZERO
	var most := -1
	for e: Dictionary in all:
		var at := (e["xf"] as Transform3D).origin
		var n := 0
		for f: Dictionary in all:
			n += 1 if (f["xf"] as Transform3D).origin.distance_to(at) < 3.5 else 0
		if n > most:
			most = n
			best = at
	var side := (Vector3(-3.0, 0, 18.0) - best).normalized()
	print("Räder: %d, Gruppe mit %d bei %s" % [all.size(), most, best])
	return [best + side * 3.0 + Vector3(0, 1.35, 0) + side.cross(Vector3.UP) * 1.2, best + Vector3(0, 0.45, 0)]

extends SceneTree
## Bilder vom Straßenrand (Auftrag 66, H): Bordsteine, Rinne, Asphalt aus Augenhöhe und dicht über dem Boden.
##   VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 1280x720 --script res://tools/shot_curbs.gd -- --ordner=/abs/ordner [--nur=insel_tag,riss_regen] [--steine=0]
## `--steine=0` zeigt den alten Bordstein zum Vergleich. Eigener Blick: `--blick=x,y,z,x,y,z` (Name `frei`).

const VIEWS := {
	"insel": [Vector3(-229.5, 1.7, 291.0), Vector3(-232.0, 0.1, 295.0)],
}
const TIMES := {"tag": [13.0, ""], "gold": [17.3, ""], "nacht": [23.0, ""], "regen": [14.0, "rain"], "nachtregen": [22.5, "rain"]}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var t0 := Time.get_ticks_msec()
	var dir := String(opts.get("ordner", "/tmp"))
	DirAccess.make_dir_recursive_absolute(dir)
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_curbs.json"
	gs.autosave_enabled = false
	gs.delete_save()
	root.get_viewport().disable_3d = true            # beim Laden nichts zeichnen (spart auf dem Rechner ohne Grafikkarte Minuten)
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "systems": String(opts.get("systems", "life,finds")),
			"grafik": String(opts.get("stufe", "hoch"))}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	print("geladen nach %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	main.day_night.running = false
	if GraphicsLevel.current != null:               # ohne Grafikkarte schaltete die Automatik nach dem ersten Bild auf „niedrig“
		GraphicsLevel.current.set_process(false)
		GraphicsLevel.current.apply(0)
	gs.tips_enabled = false
	for c in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	var cam := Camera3D.new()
	cam.near = 0.08
	cam.far = 1200.0
	cam.fov = 70.0
	main.add_child(cam)
	cam.make_current()
	var views := VIEWS.duplicate()
	if opts.has("blick"):
		var q := String(opts["blick"]).split_floats(",")
		views["frei"] = [Vector3(q[0], q[1], q[2]), Vector3(q[3], q[4], q[5])]
	var only := String(opts.get("nur", "")).split(",", false)
	for v: String in views:
		for t: String in TIMES:
			var id := v + "_" + t
			if not only.is_empty() and not only.has(id):
				continue
			var t1 := Time.get_ticks_msec()
			root.get_viewport().disable_3d = true
			cam.look_at_from_position(views[v][0], views[v][1])
			main.player.global_position = cam.global_position - Vector3(0.0, 1.6, 0.0)
			var fronts := get_first_node_in_group("shop_fronts")
			if fronts != null:
				fronts.call("load_near", cam.global_position)
			var life: Node = main.systems.get("life")
			if life != null:
				life.set_weather("shower" if TIMES[t][1] == "rain" else "clear", true)
				if TIMES[t][1] == "":
					life.model.wet = 0.0
					life.model.puddle = 0.0
			main.day_night.hour = float(TIMES[t][0])
			main.day_night.target_hour = main.day_night.hour
			main.day_night.apply()
			gs.hour = main.day_night.hour
			for i in 240:                      # Kleinkram, Fronten und Lichter laden nach und nach
				await process_frame
			root.get_viewport().disable_3d = false
			var n := int(opts.get("bilder", "8"))
			var t2 := 0
			for i in n:
				if i == n / 2:
					t2 = Time.get_ticks_usec()
				await process_frame
			var ms := (Time.get_ticks_usec() - t2) / 1000.0 / (n - n / 2)      # ohne Grafikkarte: nur zum Vergleich zweier Stände, keine Bildrate
			var img := root.get_viewport().get_texture().get_image()
			img.save_png(dir + "/" + id + ".png")
			print("Bild %s nach %.1f s, %.0f ms je Bild (Software), Textur-Speicher %.0f MB" % [id, (Time.get_ticks_msec() - t1) / 1000.0, ms,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])
			for k in int(opts.get("folge", "0")):
				cam.global_position += -cam.global_basis.z * Vector3(1, 0, 1) * float(opts.get("schritt", "0.04"))
				await process_frame
				await process_frame
				root.get_viewport().get_texture().get_image().save_png("%s/%s_f%02d.png" % [dir, id, k])
	print("fertig")
	OS.kill(OS.get_process_id())            # `quit()` bleibt mit dem Software-Treiber beim Aufräumen hängen

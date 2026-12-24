extends SceneTree
## Lichtlabor (Auftrag 68): lädt die Stadt einmal und bleibt stehen. Jede Datei `<Ordner>/<Name>.gd` wird einmal ausgeführt
## (`func run(lab) -> void`, darf warten), danach entsteht `<Name>.fertig`. So kostet ein neuer Versuch Sekunden statt Minuten.
##   VK_ICD_FILENAMES=… xvfb-run … godot --path godot --rendering-driver vulkan --resolution 960x540 --script res://tools/lab_licht.gd -- --ordner=/tmp/lab
## Im Versuch: `await lab.shot("name", "p1", 13.0, 0.0)` (Blick aus shot_grafik.gd, Stunde, Regen), `lab.reload()` lädt licht.gd neu.

const Views := preload("res://tools/shot_grafik.gd")

var main: Node
var cam: Camera3D
var dir := "/tmp/lab"
var opts := {}
var last_view := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	dir = String(opts.get("ordner", dir))
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://lab_licht.json"
	gs.autosave_enabled = false
	gs.delete_save()
	root.get_viewport().disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "systems": String(opts.get("systems", "life,shops,finds,platz")),
			"platz": String(opts.get("platz", "1")), "grafik": String(opts.get("stufe", "hoch"))}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	gs.tips_enabled = false
	for c in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	cam = Camera3D.new()
	cam.near = 0.08
	cam.far = 1200.0
	cam.fov = 70.0
	main.add_child(cam)
	cam.make_current()
	print("Labor bereit")
	while true:
		var names := Array(DirAccess.get_files_at(dir)).filter(func(f: String) -> bool: return f.ends_with(".gd") and not FileAccess.file_exists(dir + "/" + f.trim_suffix(".gd") + ".fertig"))
		names.sort()
		if names.is_empty():
			OS.delay_msec(100)
			await process_frame
			continue
		var job := String(names[0]).trim_suffix(".gd")
		if job == "ende":
			break
		var s := GDScript.new()
		s.source_code = FileAccess.get_file_as_string(dir + "/" + job + ".gd")
		print("== ", job)
		if s.reload() == OK:
			await s.new().run(self)
		FileAccess.open(dir + "/" + job + ".fertig", FileAccess.WRITE).store_string("")
	OS.kill(OS.get_process_id())


func licht() -> Node:
	return main.systems["platz"].parts.get("licht")


func env() -> Environment:
	return main.env_node.environment


## licht.gd und himmel.gd frisch von der Platte.
func reload() -> void:
	var sys: Node = main.systems["platz"]
	var old: Node = licht()
	if old != null:
		sys._ticks.erase(old)
	for p: String in ["res://scripts/platz/licht/himmel.gd", "res://scripts/platz/licht/regen.gd", "res://scripts/platz/licht/rueck.gd", "res://scripts/platz/licht/laeden.gd", "res://scripts/platz/licht.gd"]:
		if ResourceLoader.exists(p):
			ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_REPLACE)
	var n: Node = (load("res://scripts/platz/licht.gd") as GDScript).new()
	sys.add_child(n)
	sys.parts["licht"] = n
	n.setup(sys)
	if old != null:                      # kein Umweg über das alte Bild: Das ließe den Software-Treiber alle Shader neu bauen
		n._old = old._old
		n._old_sky = old._old_sky
		old.queue_free()
	n.apply(true)
	if n.has_method("tick"):
		sys._ticks.append(n)


func shader(path: String) -> void:
	(load(path) as Shader).code = FileAccess.get_file_as_string(path)


func shot(name: String, view: String, hour: float, rain := 0.0, frames := 8) -> void:
	var t := Time.get_ticks_msec()
	root.get_viewport().disable_3d = true
	cam.look_at_from_position(Views.VIEWS[view][0], Views.VIEWS[view][1])
	main.player.global_position = cam.global_position - Vector3(0.0, 1.6, 0.0)
	var fronts := get_first_node_in_group("shop_fronts")
	if fronts != null:
		fronts.call("load_near", cam.global_position)
	var life: Node = main.systems.get("life")
	life.set_weather("shower" if rain > 0.0 else "clear", true)
	if rain <= 0.0:
		life.model.wet = 0.0
		life.model.puddle = 0.0
	main.day_night.hour = hour
	main.day_night.target_hour = hour
	main.day_night.apply()
	root.get_node("GameState").hour = hour
	for i in (240 if view != last_view else 20):
		await process_frame
	var t1 := Time.get_ticks_msec()
	last_view = view
	root.get_viewport().disable_3d = false
	var times := PackedInt32Array()
	for i in frames:
		var t2 := Time.get_ticks_msec()
		await process_frame
		times.append(Time.get_ticks_msec() - t2)
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	printerr("Bild %s nach %.1f s, davon Laden %.1f s, Bilder in ms: %s" % [name, (Time.get_ticks_msec() - t) / 1000.0, (t1 - t) / 1000.0, times])

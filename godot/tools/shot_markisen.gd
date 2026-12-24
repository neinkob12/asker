extends SceneTree
## Markisen in der echten Stadt (Auftrag 69 E, docs/hausleben.md), als Bogen aus mehreren Bildern in einer Datei. Geladen werden nur die nötigen Systeme.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json GALLIVM_PERF=nopt xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 640x360 --fixed-fps 30 --script tools/shot_markisen.gd -- --aus=/abs/ordner --laden=chlodwigplatz-4-cafe --name=platz [--art=fahrt|regen|platz|abend] [--stunde=13]
## `fahrt`: aus und wieder ein. `regen`: draußen im Regen, dann eingefahren. `platz`: „Vorzeige-Platz“ aus und wieder an. `abend`: Ladenschluss mit Tischen und Schirmen.

var main: Node
var sys: Node
var opts := {"aus": "/tmp", "stunde": "13", "laden": "chlodwigplatz-4-cafe", "name": "markise", "art": "fahrt", "blick": "2.6,1.7,6.2", "ziel": "0.2,1.9,0", "fov": "58"}
var cam: Camera3D
var shots: Array[Image] = []


## Ein Bild weiter, ohne die Stadt zu zeichnen. Die Schleife der Grafik läuft dabei: Steht sie still, stauen sich ihre Aufträge, bis der Speicher voll ist.
func _next() -> void:
	root.disable_3d = true
	await process_frame


func _wait(sec: float) -> void:
	for i in int(sec * 30.0):
		await _next()


func _memory(what: String) -> void:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	var rss := ""
	while f != null and not f.eof_reached():
		var l := f.get_line()
		if l.begins_with("VmRSS") or l.begins_with("RssAnon") or l.begins_with("RssFile"):
			rss += l.replace("\t", " ") + "  "
	print("Bild-Speicher %s: Texturen %.0f MB, Puffer %.0f MB, %s" % [what, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, rss])


func _snap() -> void:
	_memory("vorher")
	main.player.hands.visible = false
	cam.make_current()
	root.disable_3d = false
	for i in 2:
		await process_frame
		cam.make_current()
		_memory("gezeichnet")
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	shots.append(img)
	print("Bild %d" % shots.size())
	root.disable_3d = true


func _sheet(cols := 3) -> void:
	var size := shots[0].get_size()
	var out := Image.create(size.x * cols, size.y * ceili(float(shots.size()) / cols), false, Image.FORMAT_RGB8)
	for k in shots.size():
		out.blit_rect(shots[k], Rect2i(Vector2i.ZERO, size), Vector2i(size.x * (k % cols), size.y * (k / cols)))
	out.save_jpg("%s/%s.jpg" % [opts["aus"], opts["name"]], 0.88)
	print("Bild ", opts["name"], " nach ", Time.get_ticks_msec() / 1000, " s")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_markisen_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "systems": "details,shops,life,platz,hausleben", "nopatrol": "1", "nocustomers": "1", "hour": opts["stunde"], "weather": "clear", "platz": String(opts.get("teile", "strasse")), "grafik": String(opts.get("grafik", "mittel")), "hausleben": String(opts.get("hausleben", "all"))}
	root.disable_3d = true
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	gs.weekday = 2
	_hour(float(opts["stunde"]))
	main.hud.visible = false
	sys = main.systems["hausleben"]
	sys.part("helfer")._chore_t = 1e9
	cam = Camera3D.new()
	cam.far = 160.0                                        # die ganze Stadt sprengt mit Lavapipe den Speicher
	cam.fov = float(opts["fov"])
	main.add_child(cam)
	var part: Node = sys.part("markisen")
	var m: Object = part.by_key[String(opts["laden"])]
	var mid := Vector3((m.a + m.b) * 0.5, 0, 0)
	var eye := String(opts["blick"]).split_floats(",")
	var to := String(opts["ziel"]).split_floats(",")
	main.player.global_position = m.xf * (mid + Vector3(eye[0], 0.3, eye[2] + 0.5))
	cam.look_at_from_position(m.xf * (mid + Vector3(eye[0], eye[1], eye[2])), m.xf * (mid + Vector3(to[0], to[1], to[2])))
	cam.make_current()
	var end := Time.get_ticks_msec() + 25000                       # Räume, Fronten und Netze kommen aus Hilfsfäden
	_memory("geladen")
	print("Stadt nach %d s, %d Bilder, %.0f MB" % [Time.get_ticks_msec() / 1000, Engine.get_process_frames(), OS.get_static_memory_usage() / 1048576.0])
	while Time.get_ticks_msec() < end or m.node == null and Time.get_ticks_msec() < end + 60000:
		OS.delay_msec(120)                                         # wenige Bilder, viel Zeit für die Hilfsfäden
		await _next()
	_memory("nach dem Warten")
	print("Laden ", m.key, " Kurbel ", m.crank, " neue Front ", load("res://scripts/platz/platz_look.gd").on(), " nach ", Time.get_ticks_msec() / 1000, " s, Bilder ", Engine.get_process_frames(), ", MB ", OS.get_static_memory_usage() / 1048576)
	_clear_view(main, 0)
	await call("_" + String(opts["art"]), part, m)
	_sheet()
	OS.kill(OS.get_process_id())


## Ohne Leute, Autos und Bäume: Jeder Shader mehr kostet mit Lavapipe Speicher beim Übersetzen.
func _clear_view(n: Node, deep: int) -> void:
	for c in n.get_children():
		if c is Node3D and String(c.name).to_lower().split("_")[0] in HIDE:
			c.visible = false
		elif deep < 1:
			_clear_view(c, deep + 1)


const HIDE := ["passanten", "streife", "hein", "kunden", "zweiraeder", "vehicles", "buedchen", "umland", "halme", "parkedcars", "gruen", "trees", "treesplatz", "ufer", "stadtbahn", "bus", "rand", "haltestelle", "props", "strassenschilder", "severinstorburg", "burgmauer"]


func _hour(h: float) -> void:
	main.day_night.running = false
	main.day_night.hour = h
	main.day_night.target_hour = h
	main.day_night.apply()
	root.get_node("GameState").hour = h


func _drive(part: Node, m: Object, out: float, now := false) -> void:
	m.force = out
	m.force_until = 1e9
	if now:
		m.goal = out
		part._snap(m)
	else:
		part.send(m, out)


func _fahrt(part: Node, m: Object) -> void:
	_drive(part, m, 0.0, true)
	await _wait(0.5)
	for to: float in [1.0, 0.0]:
		await _snap()
		_drive(part, m, to)
		for k in 4:
			var goal: float = absf(1.0 - to - (k + 1) * 0.25)
			for i in 1200:
				if m.out == goal or signf(m.out - goal) == signf(to - 0.5):
					break
				await _next()
			if k < 3 or to == 0.0:
				await _snap()
		await _wait(1.5)


func _regen(part: Node, m: Object) -> void:
	_drive(part, m, 1.0, true)
	main.systems["life"].set_weather("shower")
	main.systems["life"].model.snap()
	await _wait(20.0)
	await _snap()
	await _wait(70.0)
	await _snap()
	_drive(part, m, 0.0)
	await _wait(4.0)
	await _snap()


func _platz(part: Node, m: Object) -> void:
	_drive(part, m, 0.55, true)
	await _wait(0.5)
	await _snap()
	main.systems["platz"].switch(false)
	await _wait(3.0)
	await _snap()
	main.systems["platz"].switch(true)
	await _wait(3.0)
	await _snap()


func _abend(part: Node, m: Object) -> void:
	await _snap()
	var g: Dictionary = {}
	for q: Dictionary in sys.part("tische").groups:
		if q["shop"] == m.shop:
			g = q
	var h := float(opts["stunde"])
	while sys.open_at(g["place"]["def"], h - float(opts["stunde"])) and h < 23.5:
		h += 0.02
	for k: float in [-1.2, -1.0, -0.8]:
		_hour(h + k)
		await _wait(0.3)
	for i in 6:                                       # sie tragen, solange läuft die Uhr mit
		await _wait(5.0)
		await _snap()
	for i in 6000:
		if g["entries"].all(func(e: Dictionary) -> bool: return e.has("drin")):
			break
		await _next()
	for k: float in [-0.6, -0.4, -0.2, 0.02]:
		_hour(h + k)
		await _wait(0.3)
	await _wait(12.0)
	await _snap()
	await _wait(12.0)
	await _snap()

extends SceneTree
## Vergleichsbilder der Grünflächen (Auftrag 67): feste Kamera, Stunde und Wetter, dazu Zeichenaufrufe und Dreiecke je Bild.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --script res://tools/shot_wiesen.gd -- --ordner=/abs/ordner [--nur=park_tag,insel_regen] [--stufe=hoch] [--wiese=0]
## `--folge=8 --schritt=0.25`: danach so viele Bilder mit je einem Schritt (m) nach vorn (Aufpoppen); `--schritt=0` zeigt den Wind.
## `--spur=1` drückt vorher eine Spur vor die Kamera (Schritte links, Reifen rechts).

## Blick: Kamera (x, y, z) und Blickpunkt. Zeiten: Name -> [Stunde, Wetter].
const VIEWS := {
	"park": [Vector3(440.0, 1.65, -8.0), Vector3(486.0, 0.8, -46.0)],                 # großer Park am Ubierring
	"parknah": [Vector3(452.0, 1.65, -30.0), Vector3(453.6, 0.1, -31.6)],             # Blick auf den Boden vor den Füßen
	"parktief": [Vector3(452.0, 0.55, -30.0), Vector3(470.0, 0.6, -42.0)],
	"parkoben": [Vector3(400.0, 38.0, 40.0), Vector3(455.0, 0.0, -30.0)],
	"parksued": [Vector3(438.0, 1.65, 190.0), Vector3(450.0, 1.0, 250.0)],
	"wall": [Vector3(-352.0, 1.65, -128.0), Vector3(-420.0, 1.0, -178.0)],            # Grünstreifen am Sachsenring
	"kante": [Vector3(-309.0, 1.65, -80.0), Vector3(-318.0, 0.1, -92.0)],             # Übergang Weg und Wiese
	"insel": [Vector3(-15.0, 1.65, 104.0), Vector3(3.0, 0.4, 91.0)],                  # Kreisel mit Rasengleis
	"platz": [Vector3(-26.0, 1.65, 7.5), Vector3(-36.0, 0.4, -2.0)],                  # Beet am Platz
	"gleis": [Vector3(-70.0, 1.65, 78.0), Vector3(-120.0, 0.4, 42.0)],                # Streifen am Gleis
	"ufer": [Vector3(596.0, 1.65, 150.0), Vector3(578.0, 0.8, 90.0)],                 # Mittelstreifen am Rheinufer
	"hecke": [Vector3(-474.0, 1.65, -210.0), Vector3(-484.0, 0.5, -217.0)],
	"busch": [Vector3(447.0, 1.65, -45.0), Vector3(455.0, 0.4, -43.0)],
	"hof": [Vector3(224.0, 1.65, -80.0), Vector3(250.0, 0.8, -100.0)],
	# Mülleimer (tools/litter_bins.py)
	"eimer": [Vector3(-29.20, 1.6, 77.28), Vector3(-28.60, 0.6, 79.60)],
	"eimerstrasse": [Vector3(-35.62, 1.6, -67.57), Vector3(-32.60, 0.6, -66.50)],
	"parkeimer": [Vector3(-400.20, 1.6, -177.22), Vector3(-399.90, 0.6, -179.80)],
	"parkeimerbank": [Vector3(247.92, 1.6, -375.39), Vector3(249.55, 0.6, -378.60)],
	"bank": [Vector3(-335.01, 1.35, -127.74), Vector3(-332.34, 0.45, -128.91)],                # Parkbank am Sachsenring, wie auf den Fotos
	"bankrot": [Vector3(280.99, 1.5, -360.60), Vector3(283.98, 0.45, -363.08)],
	"bankpark": [Vector3(431.07, 1.65, -23.18), Vector3(433.04, 0.6, -31.00)],
	"bankhinten": [Vector3(-300.20, 1.3, -109.58), Vector3(-302.73, 0.45, -108.43)],
	"bankallee": [Vector3(263.17, 1.5, -22.28), Vector3(261.20, 0.45, -26.90)],
	"baumscheibe": [Vector3(-60.5, 1.65, 110.5), Vector3(-63.1, 0.2, 107.3)],              # Straßenbaum im Pflaster
}
const TIMES := {"tag": [13.0, ""], "gold": [17.3, ""], "nacht": [23.0, ""], "regen": [14.0, "rain"]}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var dir := String(opts.get("ordner", "/tmp"))
	DirAccess.make_dir_recursive_absolute(dir)
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_wiesen.json"
	gs.autosave_enabled = false
	gs.delete_save()
	root.get_viewport().disable_3d = true
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "systems": String(opts.get("systems", "life,finds")),
			"grafik": String(opts.get("stufe", "hoch"))}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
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
	for t: Node3D in get_nodes_in_group("pedestrians"):       # keine Leute vor der Linse
		t.visible = false
	var only := String(opts.get("nur", "")).split(",", false)
	for v: String in VIEWS:
		for t: String in TIMES:
			var id := v + "_" + t
			if not only.has(id) and not (only.is_empty() and t == "tag"):
				continue
			root.get_viewport().disable_3d = true
			cam.look_at_from_position(VIEWS[v][0], VIEWS[v][1])
			main.player.global_position = cam.global_position - Vector3(0.0, 1.6, 0.0)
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
			for i in 200:
				await process_frame
			var grass: Object = main.world.get_node_or_null("Halme")
			for i in 2000:
				if grass == null or not grass.call("busy"):
					break
				await process_frame
			if opts.has("spur"):
				_track(main, cam)
			root.get_viewport().disable_3d = false
			var n := int(opts.get("bilder", "6"))
			for i in n:
				await process_frame
			root.get_viewport().get_texture().get_image().save_png(dir + "/" + id + ".png")
			var vp := root.get_viewport().get_viewport_rid()
			print("Bild %s: %d Zeichenaufrufe, %d Dreiecke, %.0f MB Texturen" % [id,
					RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
					RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])
			for k in int(opts.get("folge", "0")):
				cam.global_position += -cam.global_basis.z * Vector3(1, 0, 1) * float(opts.get("schritt", "0.25"))
				for i in 3:
					await process_frame
				root.get_viewport().get_texture().get_image().save_png("%s/%s_f%02d.png" % [dir, id, k])
	print("fertig")
	OS.kill(OS.get_process_id())            # `quit()` bleibt mit dem Software-Treiber beim Aufräumen hängen


func _track(main: Node, cam: Camera3D) -> void:
	var grass: Object = main.world.get_node_or_null("Halme")
	if grass == null:
		return
	var ahead := (-cam.global_basis.z * Vector3(1, 0, 1)).normalized()
	var side := ahead.cross(Vector3.UP)
	var from := cam.global_position * Vector3(1, 0, 1) + Vector3(0, 0.16, 0)
	for i in 60:
		var at := from + ahead * (0.6 + i * 0.12)
		grass.call("press", at + side * 0.5, 0.2, ahead)
		grass.call("press", at + side * 2.0, 0.2, ahead)
		if i % 6 == 0:
			grass.call("press", at - side * (0.8 + 0.2 * float(i / 6 % 2)), 0.18, ahead)

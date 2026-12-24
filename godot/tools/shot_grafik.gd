extends SceneTree
## Vergleichsbilder der neuen Grafik (Auftrag 57; `--probe=0` = altes Bild): feste Kamera, feste Stunde, festes Wetter, wenige Bilder je Station.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --script res://tools/shot_grafik.gd -- --ordner=/abs/ordner [--nur=platz_tag,severin_regen] [--stufe=hoch|mittel|niedrig]
## `--folge=12 --schritt=0.04`: danach so viele Bilder mit je einem Schritt (m) nach vorn (`<Blick>_f00.png` …), gegen Flimmern und Aufpoppen.
## Mehrere Läufe mit verschiedenem `--nur` dürfen nebeneinander laufen (je eigenes XDG_DATA_HOME).

## Blick: Kamera (x, y, z) und Blickpunkt. Zeiten: Name -> [Stunde, Wetter].
const VIEWS := {
	# Auftrag 68, Vorzeige-Platz: feste Vergleichsblicke, nicht verschieben (docs/platz.md)
	"p1": [Vector3(-3.0, 1.7, 40.0), Vector3(-14.0, 6.0, -10.0)],                      # über den Platz zum Tor
	"p2": [Vector3(30.0, 1.5, 73.0), Vector3(-30.0, 2.6, 79.0)],                       # Straße im Süden, Bäume und Terrasse
	"p3": [Vector3(-25.0, 1.6, -42.0), Vector3(-34.5, 3.0, -104.0)],                   # Severinstraße mit Schaufenstern
	"p4": [Vector3(1.6, 1.45, -26.6), Vector3(7.6, 0.75, -22.3)],                      # geparkte Autos aus der Nähe
	"p5": [Vector3(-40.0, 1.7, 10.0), Vector3(20.0, 4.0, 40.0)],                       # quer über Gleise und Kreisel
	"p6": [Vector3(-3.0, 14.0, 62.0), Vector3(-12.0, 2.0, 0.0)],                       # von schräg oben
	"platz": [Vector3(-6.5, 1.7, 23.0), Vector3(-13.0, 3.8, -20.0)],
	"strasse": [Vector3(30.0, 1.5, 73.0), Vector3(-30.0, 2.6, 79.0)],
	"severin": [Vector3(-25.0, 1.6, -42.0), Vector3(-34.5, 3.0, -104.0)],
	"wand": [Vector3(-13.0, 1.6, -40.0), Vector3(-24.0, 3.4, -52.0)],
	"auto": [Vector3(1.6, 1.45, -26.6), Vector3(7.6, 0.75, -22.3)],
	"sachsenring": [Vector3(-285.0, 1.7, -53.0), Vector3(-440.0, 5.0, -160.0)],       # ab hier: Rest der Karte
	"bonner": [Vector3(9.0, 1.7, 140.0), Vector3(34.0, 5.0, 268.0)],
	"elsass": [Vector3(-120.0, 1.7, 158.0), Vector3(0.0, 5.0, 250.0)],
	"ufer": [Vector3(606.0, 1.7, 180.0), Vector3(598.0, 3.0, 90.0)],
	"wall": [Vector3(-240.0, 1.7, -121.0), Vector3(-440.0, 4.0, -268.0)],
	"alteburger": [Vector3(172.0, 1.7, 140.0), Vector3(206.0, 5.0, 300.0)],
	"bayen": [Vector3(402.0, 1.7, -350.0), Vector3(470.0, 5.0, -215.0)],
	# Auftrag 65: je Straße ein Blick vom Gehweg
	"karolinger": [Vector3(-38.7, 1.7, 76.0), Vector3(-92.0, 4.0, 48.3)],
	"ubier": [Vector3(204.4, 1.7, 46.2), Vector3(261.3, 4.0, 27.0)],
	"ubier2": [Vector3(358.8, 1.7, 22.5), Vector3(418.4, 4.0, 15.0)],
	"merowinger": [Vector3(-308.9, 1.7, 187.8), Vector3(-365.2, 4.0, 208.9)],
	"merowinger2": [Vector3(-90.4, 1.7, 117.9), Vector3(-146.7, 4.0, 138.7)],
	"elsass2": [Vector3(-141.8, 1.7, 154.1), Vector3(-89.6, 4.0, 183.8)],
	"alteburger2": [Vector3(166.0, 1.7, 126.0), Vector3(177.8, 4.0, 184.9)],
	"mainzer": [Vector3(310.1, 1.7, 180.5), Vector3(328.0, 4.0, 237.9)],
	"kartaeuser": [Vector3(-302.1, 1.7, -172.6), Vector3(-353.1, 4.0, -204.2)],
	"severinswall": [Vector3(227.7, 1.7, -126.3), Vector3(187.6, 4.0, -81.5)],
	"rolandstr": [Vector3(-244.0, 1.7, 289.0), Vector3(-299.4, 4.0, 266.0)],
	"vorgebirg": [Vector3(-545.0, 1.7, -79.0), Vector3(-562.1, 4.0, -21.4)],
	"trajan": [Vector3(472.3, 1.7, 48.3), Vector3(449.8, 4.0, 104.0)],
	"annostr": [Vector3(133.9, 1.7, -256.1), Vector3(125.5, 4.0, -315.6)],
	"agrippina": [Vector3(578.5, 1.7, 133.1), Vector3(600.0, 4.0, 189.2)],
	"bonner2": [Vector3(47.6, 1.7, 309.7), Vector3(34.0, 4.0, 251.1)],
	"lichtball": [Vector3(-21.95, 1.74, 51.9), Vector3(-31.79, 2.09, 53.7)],          # hier stand früher ein weißer Lichtball (`no_slivers`)
	"dach": [Vector3(20.0, 45.0, 150.0), Vector3(-130.0, 0.0, 20.0)],
	"haus": [Vector3(-26.0, 1.7, -56.5), Vector3(-35.0, 6.6, -60.0)],                 # Auftrag 61: ein Haus von gegenüber
	"severinhoch": [Vector3(-27.5, 1.65, -46.0), Vector3(-37.0, 9.0, -92.0)],
	"torburg": [Vector3(3.0, 1.7, -13.0), Vector3(-6.5, 2.5, -21.0)],                  # Straßenschilder am Severinstor
	"elsassprobe": [Vector3(-88.0, 1.65, 181.5), Vector3(-160.0, 9.5, 137.0)],
	"elsasshaus": [Vector3(-113.5, 1.7, 171.5), Vector3(-105.0, 6.4, 161.5)],
	"nah": [Vector3(-103.0, 1.65, 169.6), Vector3(-99.8, 2.2, 166.9)],                # zwei Meter vor der Wand
	"hof": [Vector3(-60.0, 24.0, 150.0), Vector3(-90.0, 4.0, 120.0)],                 # Rückseiten und Brandwände von oben
	"hofost": [Vector3(225.0, 24.0, 110.0), Vector3(190.0, 4.0, 85.0)],
	# Auftrag 66: Häuser nach Fotos und amtlichen Maßen (docs/strassenfotos.md)
	"foto20": [Vector3(-195.4, 1.65, 160.2), Vector3(-200.0, 8.6, 146.0)],              # Merowingerstraße 20 und 18 von gegenüber
	"foto22": [Vector3(-223.5, 1.65, 167.6), Vector3(-205.0, 8.4, 148.5)],              # Merowingerstraße 24, 22, 20, 18
	"foto50": [Vector3(-324.5, 1.65, 204.0), Vector3(-336.0, 8.2, 188.0)],              # Merowingerstraße 50, 48, 46
	"foto33": [Vector3(-140.5, 1.65, 137.5), Vector3(-152.0, 7.2, 153.0)],              # Merowingerstraße 33, Ecke Elsaßstraße
	"foto12": [Vector3(-130.5, 1.65, 136.5), Vector3(-141.5, 8.4, 125.5)],              # Merowingerstraße 14, 12, 10
	"foto29": [Vector3(-119.0, 1.65, 123.5), Vector3(-113.0, 8.2, 139.0)],              # Merowingerstraße 31, 29, 27
	"foto26": [Vector3(-240.0, 1.65, 172.5), Vector3(-223.0, 8.2, 153.0)],              # Merowingerstraße 28, 26, 24, 22
	"elsass17": [Vector3(-42.7, 1.65, 207.5), Vector3(-49.0, 7.5, 217.0)],             # Elsaßstraße 19, 17, 15
	"elsass3": [Vector3(-9.5, 1.65, 227.5), Vector3(-18.0, 7.5, 237.0)],               # Elsaßstraße 5, 3, 1
	"elsass36": [Vector3(-183.0, 1.65, 127.5), Vector3(-176.0, 7.5, 117.5)],           # Elsaßstraße 38, 36, 34
	"severin76": [Vector3(-95.2, 1.65, -393.8), Vector3(-83.2, 7.5, -400.9)],          # Severinstraße 80 bis 72
	"severin31": [Vector3(-33.6, 1.65, -135.1), Vector3(-45.7, 7.5, -128.2)],          # Severinstraße 29, 31, 33
	"karo22": [Vector3(-123.0, 1.65, 29.5), Vector3(-119.9, 7.5, 15.9)],               # Karolingerring 24, 22, 20
	"bruno1": [Vector3(-151.7, 1.65, -196.6), Vector3(-145.8, 7.5, -184.0)],
	"vondel13": [Vector3(-329.8, 1.65, 123.9), Vector3(-333.0, 7.5, 137.5)],
	"elsasszeile": [Vector3(-32.0, 1.7, 223.0), Vector3(-110.0, 6.0, 170.0)],
	"ubierzeile": [Vector3(202.6, 1.65, 35.3), Vector3(190.0, 8.0, 14.0)],             # Ubierring 21, 23, 25
	"karozeile": [Vector3(-90.6, 1.65, 52.3), Vector3(-80.0, 8.0, 38.0)],
	"merozeile": [Vector3(-160.0, 1.7, 143.5), Vector3(-230.0, 9.0, 163.0)],
	"bonnerzeile": [Vector3(13.0, 1.7, 122.0), Vector3(8.0, 9.0, 190.0)],
	"bonnersued": [Vector3(38.0, 1.7, 256.0), Vector3(36.0, 9.0, 320.0)],
	"probedach": [Vector3(-150.0, 50.0, 215.0), Vector3(-215.0, 5.0, 150.0)],
	"dachost": [Vector3(420.0, 45.0, 170.0), Vector3(560.0, 0.0, 30.0)],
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
	gs.save_path = "user://shot_grafik.json"
	gs.autosave_enabled = false
	gs.delete_save()
	root.get_viewport().disable_3d = true            # beim Laden nichts zeichnen (spart auf dem Rechner ohne Grafikkarte Minuten)
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "systems": String(opts.get("systems", "life,shops,finds,platz")), "platz": String(opts.get("platz", "1")),
			"grafik": String(opts.get("stufe", "hoch"))}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	print("geladen nach %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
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
	var only := String(opts.get("nur", "")).split(",", false)
	for v: String in VIEWS:
		for t: String in TIMES:
			var id := v + "_" + t
			if not only.is_empty() and not only.has(id):
				continue
			var t1 := Time.get_ticks_msec()
			root.get_viewport().disable_3d = true
			cam.look_at_from_position(VIEWS[v][0], VIEWS[v][1])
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

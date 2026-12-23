extends SceneTree
## Bilder zum Spielgefühl (Auftrag 56, Strang `gefuehl`): fährt eine Liste von Stationen ab und speichert je eins.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --script res://tools/shot_feel.gd -- --ordner=/abs/ordner [--nur=hof_nacht,ring] [--regen=1]
## `ding:` = das nächste Ding dieser Art aus der Nähe, `ereignis:` = ein Zufallsereignis vier Meter vor der Kamera am Platz.
## Eine Station: Ort (x, z), Blickpunkt (x, y, z), Stunde. `home:` heißt: Ort im Plan der Wohnung.

const STATIONS := {
	"zimmer_morgen": {"home": [21.8, 0.0, -1.4], "look_home": [24.0, 1.1, 3.6], "hour": 8.2},
	"zimmer_nacht": {"home": [21.8, 0.0, -1.4], "look_home": [24.0, 1.1, 3.6], "hour": 23.5},
	"hof_nacht": {"home": [8.0, 0.0, 7.0], "look_home": [20.0, 2.0, 2.6], "hour": 23.5},
	"platz_mittag": {"at": [-4.0, 31.0], "look": [-14.0, 3.0, -20.0], "hour": 13.0},
	"platz_golden": {"at": [-4.0, 31.0], "look": [-60.0, 6.0, 20.0], "hour": 17.4},
	"platz_abend": {"at": [-4.0, 31.0], "look": [-14.0, 3.0, -20.0], "hour": 19.5},
	"platz_nacht": {"at": [-4.0, 31.0], "look": [-14.0, 3.0, -20.0], "hour": 23.5},
	"buedchen_nacht": {"at": [-9.0, 6.0], "look": [-9.0, 1.5, -5.0], "hour": 23.5},
	"severin_nacht": {"at": [-12.0, -60.0], "look": [-10.0, 2.0, -130.0], "hour": 23.5},
	"severin_golden": {"at": [-12.0, -60.0], "look": [-10.0, 2.0, -130.0], "hour": 17.4},
	"ring_nacht": {"at": [40.0, 60.0], "look": [120.0, 3.0, 40.0], "hour": 0.8},
	"morgen_grau": {"at": [-4.0, 31.0], "look": [30.0, 3.0, -10.0], "hour": 6.6},
	"ding_zigaretten": {"ding": "zigaretten", "hour": 14.0},
	"ding_taxi": {"ding": "taxi", "hour": 14.0},
	"ding_koelsch": {"ding": "koelsch", "hour": 20.0},
	"schiff_nacht": {"at": [626.0, -14.0], "look": [630.0, 1.0, -52.0], "hour": 21.5},
	"fahrkarten": {"at": [65.1, 68.7], "look": [64.7, 1.35, 66.4], "hour": 14.0, "exact": true},
	"ding_bank": {"ding": "bank", "hour": 14.0},
	"ereignis_streit": {"ereignis": "streit", "hour": 14.0},
	"ereignis_razzia": {"ereignis": "razzia", "hour": 14.0},
	"ereignis_unfall": {"ereignis": "unfall", "hour": 14.0},
	"auswahl": {"ereignis": "gasse", "hour": 19.0, "open": true},
}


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
	gs.save_path = "user://shot_feel.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0"}
	for k in ["weather", "feel", "systems"]:
		if opts.has(k):
			main.args[k] = opts[k]
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	gs.tips_enabled = false
	main.hud.hide_tip()
	if opts.has("regen"):
		main.systems["life"].weather.call("force", "rain", true)
	var pl: Node = main.player
	var home: Node = main.systems.get("home")
	if home != null:
		home.build_now()
	var only: PackedStringArray = String(opts.get("nur", "")).split(",", false)
	for id: String in STATIONS:
		if not only.is_empty() and not only.has(id):
			continue
		var s: Dictionary = STATIONS[id]
		var look: Vector3
		if s.has("home"):
			var h: Array = s["home"]
			var l: Array = s["look_home"]
			home.put_player(Vector3(h[0], 0.2, h[2]), Vector2(1, 0))
			look = home.to_world(Vector3(l[0], l[1], l[2]))
		elif s.has("ding"):
			var best := {}
			for p: Dictionary in main.systems["feel"].parts["touch"].points:
				if p["kind"] == s["ding"] and (best.is_empty() or (p["pos"] as Vector3).length() < (best["pos"] as Vector3).length()):
					best = p
			look = best["pos"]
			var map: RID = main.peds.region.get_world_3d().navigation_map
			var off: Vector3 = NavPoints.closest(map, look) - look
			off.y = 0.0
			off = off.normalized() * 2.6 if off.length() > 0.2 else Vector3(1.8, 0, 1.8)
			pl.global_position = NavPoints.closest(map, look + off) + Vector3(0, 0.2, 0)
		elif s.has("ereignis"):
			pl.global_position = main.systems["game"].snap(Vector3(-4.0, 0.2, 31.0)) + Vector3(0, 0.2, 0)
			look = main.systems["game"].snap(Vector3(-7.0, 0.2, 27.5)) + Vector3(0, 1.1, 0)
			var h: Node = main.systems["feel"].parts["happenings"]
			h.finish("Bild")
			h.start(s["ereignis"], look - Vector3(0, 1.1, 0))
		else:
			var at := Vector3(s["at"][0], 0.35, s["at"][1])
			if not s.has("exact"):
				at = main.systems["game"].snap(at)
			pl.global_position = at + Vector3(0, 0.2, 0)
			look = Vector3(s["look"][0], s["look"][1], s["look"][2])
		main.day_night.hour = float(s["hour"])
		main.day_night.target_hour = float(s["hour"])
		main.day_night.apply()
		gs.hour = float(s["hour"])
		for i in 70:
			var to: Vector3 = look - pl.global_position - Vector3(0, 1.68, 0)
			pl.rotation.y = atan2(-to.x, -to.z)
			pl.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.6, 0.6)
			await process_frame
		if s.has("open"):
			main.systems["feel"].parts["happenings"].open(0)
			for i in 12:
				await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(dir + "/" + id + ".png")
		if s.has("open"):
			main.menus.close()
		print("Bild ", id, "  ", main.day_night.clock_text(), "  mittlere Helligkeit %.3f" % _luma(img))
	quit()


## Mittlere Helligkeit und Blaustich als Zahl neben dem Bild (0 bis 1).
func _luma(img: Image) -> float:
	var s := img.duplicate() as Image
	s.resize(64, 36, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in 36:
		for x in 64:
			sum += s.get_pixel(x, y).get_luminance()
	return sum / (64.0 * 36.0)

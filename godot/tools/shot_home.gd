extends SceneTree
## Bilder von Tor, Hof und Wohnung in der echten Stadt (Auftrag 56, Strang `wohnung`):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --script res://tools/shot_home.gd -- --ordner=/abs/pfad [--nur=tor,hof_tag,…]
## Je Bild: [Name, Ort lokal, Blickziel lokal, Uhrzeit, Zustand]; Zustand: "auf" (Tor offen), "auto" (Wagen im Hof), "pc", "dunkel".

const SHOTS := [
	["strasse", Vector3(-27.0, 0.14, 1.0), Vector3(-17.0, 5.2, 5.0), 13.0, ""],
	["tor", Vector3(-22.5, 0.14, 8.6), Vector3(-17.0, 2.4, 4.6), 13.0, ""],
	["laden", Vector3(-20.6, 0.14, 3.4), Vector3(-17.0, 2.0, 3.6), 13.0, ""],
	["tor_auf", Vector3(-20.4, 0.14, 6.6), Vector3(-10.0, 1.5, 6.8), 13.0, "auf"],
	["durchfahrt", Vector3(-14.8, 0.14, 7.0), Vector3(-5.0, 1.5, 6.6), 13.0, ""],
	["hof_tag", Vector3(-4.8, 0.14, 6.9), Vector3(14.0, 3.4, 5.6), 13.0, ""],
	["hof_auto", Vector3(1.0, 0.14, 4.4), Vector3(12.0, 1.8, 8.0), 13.0, "auto"],
	["hof_tonnen", Vector3(2.0, 0.14, 7.0), Vector3(-4.5, 1.3, 12.5), 13.0, ""],
	["hof_hinten", Vector3(12.0, 0.14, 6.4), Vector3(21.0, 2.6, 4.6), 13.0, ""],
	["hof_nacht", Vector3(8.0, 0.14, 7.0), Vector3(20.0, 2.2, 2.6), 23.0, ""],
	["eingang", Vector3(17.6, 0.14, 4.6), Vector3(19.4, 1.6, 0.0), 13.0, "tuer"],
	["flur", Vector3(19.4, 0.16, -0.75), Vector3(19.6, 1.4, -4.5), 13.0, "tuer"],
	["wohnungstuer", Vector3(19.0, 0.16, -1.7), Vector3(21.2, 1.3, -1.35), 13.0, ""],
	["zimmer", Vector3(21.75, 0.16, -1.4), Vector3(26.0, 1.3, -1.0), 13.0, ""],
	["zimmer_schrank", Vector3(22.3, 0.16, -0.9), Vector3(26.0, 1.3, -1.6), 13.0, ""],
	["zimmer_nacht", Vector3(21.75, 0.16, -1.4), Vector3(26.0, 1.3, -1.6), 23.0, ""],
	["zimmer_dunkel", Vector3(21.75, 0.16, -1.4), Vector3(26.0, 1.3, -1.6), 23.0, "dunkel"],
	["kueche", Vector3(24.62, 0.16, 1.35), Vector3(23.92, 1.1, 3.90), 13.0, ""],
	["kueche_zeile", Vector3(24.27, 0.16, 1.80), Vector3(25.72, 1.2, 3.10), 13.0, ""],
	["kueche_bad", Vector3(24.72, 0.16, 1.70), Vector3(24.32, 1.2, 4.55), 13.0, ""],
	["kueche_fenster", Vector3(25.02, 0.16, 3.80), Vector3(23.32, 1.2, 2.20), 13.0, ""],
	["kueche_tuer", Vector3(24.62, 0.16, 4.10), Vector3(24.62, 1.3, 1.20), 13.0, ""],
	["bad_spiegel", Vector3(24.27, 0.16, 4.80), Vector3(24.32, 1.25, 6.30), 13.0, ""],
	["bad_zurueck", Vector3(24.32, 0.16, 5.80), Vector3(23.82, 1.0, 4.70), 13.0, ""],
	["bad", Vector3(24.42, 0.16, 4.75), Vector3(23.62, 1.0, 6.20), 13.0, ""],
	["bad_dusche", Vector3(23.62, 0.16, 5.30), Vector3(25.62, 0.9, 5.65), 13.0, ""],
	["pc", Vector3(22.8, 0.16, -2.6), Vector3(21.7, 1.0, -3.1), 13.0, "pc"],
	["bettmenue", Vector3(23.6, 0.16, -1.75), Vector3(24.8, 0.6, -3.3), 13.0, "bett"],
]


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	await process_frame
	var dir := "user://"
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ordner="):
			dir = a.substr(9)
		elif a.begins_with("--nur="):
			only = a.substr(6).split(",", false)
	DirAccess.make_dir_recursive_absolute(dir)
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_home.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "systems": "home,deal,crime,finds", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	var sys: Node = main.systems["home"]
	main.day_night.running = false
	gs.invulnerable = true
	for s: Array in SHOTS:
		if not only.is_empty() and not only.has(s[0]):
			continue
		main.day_night.hour = s[3]
		main.day_night.target_hour = s[3]
		main.day_night.apply()
		var mode: String = s[4]
		var p: Vector3 = s[1]
		var to: Vector3 = s[2]
		sys.put_player(p + Vector3(0, 0.02, 0), Vector2(to.x - p.x, to.z - p.z))
		var pl: Node = main.player
		pl.input_enabled = false
		pl.pitch = atan2(to.y - p.y - 1.62, Vector2(to.x - p.x, to.z - p.z).length())
		sys.build_now()
		sys.foot.set_open(mode in ["auf", "auto"], true)
		sys.wide.set_open(mode in ["auf", "auto"], true)
		sys.house_door.set_open(mode == "tuer", true)
		sys.lights_on["room"] = mode != "dunkel"
		if mode == "auto" and sys.yard_vehicles().is_empty():
			main.spawn_vehicle("kombi", Color(0.12, 0.2, 0.35), sys.root.global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(9.0, 0.14, 8.4)))
		for i in 5:
			await physics_frame
		if mode == "pc":
			sys.open_pc()
		elif mode == "bett":
			sys.open_bed()
		main.hud.visible = mode in ["pc", "bett"]
		for i in 3:
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png(dir.path_join(String(s[0]) + ".png"))
		print("Bild: ", s[0])
		if main.menus.is_open():
			main.menus.close()
	quit(0)

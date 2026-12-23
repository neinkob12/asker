extends SceneTree
## Läden im laufenden Spiel fotografieren (Auftrag 64), mit dem echten Licht der Stadt: die Räume, die im Haus stehen, von der Straße und von innen.
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1000x560 --script tools/shot_shop_live.gd -- --aus=/abs/ordner [--stunden=13,21] [--laeden=id,id]
## Die ganze Stadt lädt mit; ohne Grafikkarte dauert das mehrere Minuten.

func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _initialize() -> void:
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_shop_live_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "shops", "nopatrol": "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	var shops: Node = main.systems["shops"]
	main.day_night.running = false
	var pl = main.player
	var out := _arg("aus", "/tmp")
	DirAccess.make_dir_recursive_absolute(out)
	for id in _arg("laeden", "chlodwigplatz-9-kiosk,chlodwigplatz-14-baeckerei,chlodwigplatz-26-cafe").split(","):
		var r = shops.rooms[id]
		for hour in _arg("stunden", "13,21").split(","):
			main.day_night.hour = float(hour)
			main.day_night.target_hour = float(hour)
			main.day_night.apply()
			gs.hour = float(hour)
			gs.weekday = 2
			for view: Array in [["strasse", 3.2, 0.0], ["innen", -1.0, 0.0]]:
				pl.global_position = r.door_at(view[1]) + Vector3(0, 0.1, 0)
				pl.velocity = Vector3.ZERO
				pl.rotation.y = r.global_rotation.y
				pl.pitch = 0.0
				pl.head.rotation.x = 0.0
				var n := 0
				while not r.is_up() and n < 240:
					await process_frame
					n += 1
				for i in 8:
					await process_frame
				await RenderingServer.frame_post_draw
				var file := "%s/%s_%s_%s.png" % [out, id, view[0], hour]
				root.get_texture().get_image().save_png(file)
				print("Bild ", file, " Raum steht: ", r.is_up())
	gs.delete_save()
	quit()

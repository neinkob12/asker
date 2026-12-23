extends SceneTree
## Ein echter Überfall im laufenden Spiel als Bildfolge (docs/ueberfaelle.md): Stadt, Raum im Haus, Zielen, Kasse, Geld nehmen. Dazu die Kernwerte als Text.
##   xvfb-run -a godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 960x540 --script tools/film_robbery_live.gd -- --out=/abs/ordner [--laden=id] [--dichte=36] [--sek=11] [--ab=0]
## Die ganze Stadt lädt mit (rund 5 GB). Gezeichnet wird nur, was gespeichert wird.

func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _aim(pl: Node3D, at: Vector3) -> void:
	var d: Vector3 = at - pl.camera.global_position
	pl.rotation.y = atan2(-d.x, -d.z)
	pl.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	pl.head.rotation.x = pl.pitch


func _initialize() -> void:
	var gs := root.get_node("GameState")
	gs.save_path = "user://film_robbery_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "shops,crime,actions,feel", "nopatrol": "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	gs.hour = 13.0
	gs.weekday = 2
	var pl = main.player
	var shops: Node = main.systems["shops"]
	var crime: Node = main.systems["crime"]
	var r = shops.rooms[_arg("laden", "chlodwigplatz-9-kiosk")]
	pl.global_position = r.door_at(2.5) + Vector3(0, 0.1, 0)      # von der Straße, bis der Raum steht, dann hinein
	pl.rotation.y = r.global_rotation.y
	var n := 0
	while not r.is_up() and n < 900:
		await process_frame
		n += 1
	pl.global_position = r.door_at(-1.0) + Vector3(0, 0.1, 0)
	while (shops.current_shop() == null or not is_instance_valid(r.place.clerk)) and n < 1200:
		await process_frame
		n += 1
	print("Raum steht: ", r.is_up(), ", im Laden: ", shops.current_shop() != null)
	var clerk: Node3D = r.place.clerk
	var spot: Dictionary = clerk.get_meta("till", {})
	var room := clerk.get_parent() as Node3D
	var pad: Vector3 = room.global_transform * ((spot["pads"][0] as Array)[0] as Vector3)
	pl.global_position = room.global_transform * (spot["at"] as Vector3 + Vector3(0, 0, 1.3))
	pl.global_position.y = room.global_position.y + 0.1
	for i in 30:
		await process_frame
	crime.armory.give("pistol")
	crime.armory.draw("pistol")
	RenderingServer.render_loop_enabled = false      # ab hier nur die Bilder, die gespeichert werden
	var dir := _arg("out", "/tmp")
	DirAccess.make_dir_recursive_absolute(dir)
	var every := int(_arg("dichte", "36"))
	var money: float = gs.dirty
	var began := -1
	for f in int(float(_arg("sek", "11")) * 60.0):
		_aim(pl, clerk.global_position + Vector3(0, 1.3, 0) if began < 0 or crime.robbery.active else pad)
		if began < 0 and crime.robbery.active:
			began = f
			print("Überfall läuft ab ", f / 60.0, " s, Kasse: ", crime.robbery.act.has_till, ", Charakter ", crime.robbery.act.temper)
		if f % every == 0 and f >= int(float(_arg("ab", "0")) * 60.0) and DisplayServer.get_name() != "headless":
			RenderingServer.render_loop_enabled = true
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%04d.png" % [dir, f / every])
			RenderingServer.render_loop_enabled = false
		else:
			await process_frame
		if gs.dirty > money:
			print("Geld genommen nach ", (f - began) / 60.0, " s: ", gs.dirty - money, " €")
			money = gs.dirty
	gs.delete_save()
	quit()

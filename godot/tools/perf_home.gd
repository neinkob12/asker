extends SceneTree
## Misst die Rechenzeit der Wohnung (Auftrag 56):  godot --headless --path godot --script tools/perf_home.gd
## Ruft den Takt des Systems selbst auf und stoppt die Zeit: weit weg (Stadt), beim Bauen der Räume (je Bild ein Schritt), drinnen.

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://perf_home.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "systems": "home,deal,crime,finds", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	var sys: Node = main.systems["home"]
	sys.set_process(false)
	for part: Array in [["Stadt (weit weg)", null], ["Anmarsch, Räume entstehen", Vector3(-20.0, 0.3, 6.2)], ["im Zimmer", Vector3(22.8, 0.3, -1.4)]]:
		if part[1] != null:
			sys.put_player(part[1], Vector2(1, 0))
		var sum := 0
		var worst := 0
		var list: Array = []
		for i in 400:
			await process_frame
			var t := Time.get_ticks_usec()
			var before: int = sys._steps.size()
			var st: String = sys.state
			sys._process(1.0 / 60.0)
			var us := Time.get_ticks_usec() - t
			sum += us
			worst = maxi(worst, us)
			if us > 700:
				list.append("%.1f ms (%s, %d Schritte offen)" % [us / 1000.0, st, before])
		print("%-28s Mittel %.3f ms, schlimmstes Bild %.2f ms  %s" % [part[0], sum / 400000.0, worst / 1000.0, list])
	var tris := 0
	for m: Node in sys.rooms.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).mesh is ArrayMesh:
			tris += ((m as MeshInstance3D).mesh as ArrayMesh).surface_get_array_index_len(0) / 3 if ((m as MeshInstance3D).mesh as ArrayMesh).surface_get_array_index_len(0) > 0 else ((m as MeshInstance3D).mesh as ArrayMesh).surface_get_array_len(0) / 3
	print("Räume: %d Netze, %d Dreiecke; draußen %d Netze" % [sys.rooms.find_children("*", "MeshInstance3D", true, false).size(), tris,
			sys.root.find_children("*", "MeshInstance3D", true, false).size() - sys.rooms.find_children("*", "MeshInstance3D", true, false).size()])
	quit(0)

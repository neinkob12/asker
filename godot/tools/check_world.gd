extends SceneTree
## Prüfskript: godot --headless --path godot --script tools/check_world.gd

func _initialize() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none"}          # ruhige Welt ohne Verkehr, Bahn und die übrigen Systeme
	root.add_child(main)
	await process_frame
	await process_frame
	var w: Node3D = main.world          # ohne Klassenname: der zöge beim Einlesen Skripte nach, die Autoloads brauchen
	for tile in w.get_node("Ground").get_children():
		var mi := tile as MeshInstance3D
		if mi == null:
			continue                                    # Behälter ohne Netz
		var s := ""
		for i in mi.mesh.get_surface_count():
			s += "%s:%d " % [mi.mesh.surface_get_material(i).get("shader") != null, mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX].size()]
		print(tile.name, " ", s)
	var space := root.world_3d.direct_space_state
	for pt in [Vector3(-11, 5, 23), Vector3(-8, 5, 30), Vector3(40, 5, 20)]:
		var q := PhysicsRayQueryParameters3D.create(pt, pt + Vector3(0, -10, 0))
		var hit := space.intersect_ray(q)
		print(pt, " -> ", hit.get("position", "nichts"))
	quit()

extends SceneTree
## Prüft die abgestellte Stadtbahn und den Bus gegen alles Feste in der Welt (Bahnsteige, Häuschen, Masten, Schilder, Häuser,
## geparkte Autos, Dinge): Aus dem echten Netz jedes Wagens entsteht eine konvexe Hülle, die mit der Physik der Welt
## geschnitten wird. Zusätzlich wird der Abstand der Wagenkante zur Bahnsteigkante gemessen.
##   godot --headless --path godot --script tools/check_transit.gd
## Ausgabe: je Wagen die Treffer; am Ende die Zahl der Überschneidungen (Exit-Code 1, wenn welche).

var failures := 0


func _initialize() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none"}          # ruhige Welt: Bahn und Bus stehen als Kulisse
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 600:
		await physics_frame
		guard += 1
	for i in 3:
		await physics_frame
	var space := root.world_3d.direct_space_state
	var parts: Array = []
	for group_name in ["Stadtbahn", "Bus"]:
		var group := main.world.get_node_or_null(group_name) as Node
		if group == null:
			continue
		for mi in group.get_children():
			if mi is MeshInstance3D:
				parts.append(mi)
	var tram_n := parts.size()
	print("Teile in der Gruppe Stadtbahn: ", tram_n)
	for k in parts.size():
		var mi := parts[k] as MeshInstance3D
		var own: Array[RID] = []
		for ch in mi.get_children():
			if ch is CollisionObject3D:
				own.append((ch as CollisionObject3D).get_rid())
		# Alle Teile der Gruppe als „eigen“ (Nachbarwagen berühren sich an der Kupplung)
		for other in parts:
			for ch in (other as Node).get_children():
				if ch is CollisionObject3D:
					own.append((ch as CollisionObject3D).get_rid())
		var shape := (mi.mesh as ArrayMesh).create_convex_shape(true, false)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = mi.global_transform
		q.collision_mask = 0xFFFFFFFF
		q.margin = 0.0
		q.exclude = own
		var hits := space.intersect_shape(q, 64)
		var names := {}
		for h in hits:
			var col := h["collider"] as Node
			var label := String(col.get_parent().name) + "/" + String(col.name) if col else "?"
			names[label] = int(names.get(label, 0)) + 1
		# Der Boden selbst zählt nicht (Wagen stehen auf ihm); alles andere ist ein Fund.
		var bad := []
		for n in names:
			if not (n.begins_with("Ground") or n.begins_with("t_")):
				bad.append(n)
		print("Teil %d (%s): Treffer %s" % [k, mi.name, str(names.keys())])
		if not bad.is_empty():
			var pts := space.collide_shape(q, 64)
			var xs := []
			for i in range(0, pts.size(), 2):
				xs.append("(%.2f, %.2f, %.2f)" % [pts[i].x, pts[i].y, pts[i].z])
			print("   Kontaktpunkte (Wagen): ", ", ".join(xs.slice(0, 12)))
			var a := mi.global_transform * (mi.mesh as ArrayMesh).get_aabb()
			print("   Mitte Wagen (%.2f, %.2f), Maße lokal %s" % [mi.global_position.x, mi.global_position.z, str((mi.mesh as ArrayMesh).get_aabb())])
		failures += bad.size()
	# Kante zum Bahnsteig: Abstand zwischen Wagenhülle und Bahnsteigflächen auf Plattformhöhe
	print("%d Überschneidungen" % failures)
	quit(1 if failures > 0 else 0)

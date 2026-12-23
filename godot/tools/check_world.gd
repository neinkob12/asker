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
	var bad := await _check_facades(w)
	bad += _check_yard(w.placement)
	print("check_world: %d Fehler" % bad)
	quit(1 if bad > 0 else 0)


## Jedes Fassadenteil (Fenster, Türen, Gauben, Balkone, Fallrohre, Schornsteine, Klingeln, Hausnummern ...) sitzt an einer sichtbaren
## Hausfläche (Auftrag 56): Ein Strahl von draußen zur Wand, bei Gauben und Schornsteinen von oben aufs Dach, muss das gezeichnete Haus von
## vorn treffen. Fehlt das Haus, ist es niedriger oder schaut die Wand weg, schwebte das Teil in der Luft.
const OUT := 0.9                         # so weit vor der Wand beginnt der Strahl
const IN := 0.6                          # so weit darf die Fläche hinter dem Teil liegen
const ROOF_UP := 6.0
const ROOF_DOWN := 4.0
const LAYER := 1 << 20                   # eigene Ebene, nur für diese Prüfung
const WALL_KINDS := ["wallbox", "bell", "number_a", "number_b", "number_c", "cellar", "vent", "poster_a", "poster_b", "poster_c"]


func _check_facades(w: Node3D) -> int:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	for tile in w.get_node("Buildings").get_children():
		var mi := tile as MeshInstance3D
		if mi == null:
			continue
		var cs := CollisionShape3D.new()
		cs.shape = mi.mesh.create_trimesh_shape()
		cs.transform = mi.transform
		body.add_child(cs)
	root.add_child(body)
	await physics_frame
	await physics_frame
	var space := root.world_3d.direct_space_state
	var loose := {}
	var count := 0
	var test := func(label: String, at: Vector3, n: Vector3, roof: bool) -> void:
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * ROOF_UP, at + Vector3.DOWN * ROOF_DOWN, LAYER) if roof \
			else PhysicsRayQueryParameters3D.create(at + n * OUT, at - n * IN, LAYER)
		q.hit_back_faces = false
		if space.intersect_ray(q).is_empty():
			if not loose.has(label):
				loose[label] = []
			loose[label].append(at.snapped(Vector3(0.1, 0.1, 0.1)))
	var kinds: Array = w.get("KIT_KINDS")
	var f := FileAccess.open("res://data/facade_instances.bin", FileAccess.READ)
	var a := f.get_buffer(f.get_length()).to_float32_array()
	for i in floori(a.size() / 6.0):
		var kind: String = kinds[int(a[i * 6])]
		var yaw := a[i * 6 + 4]
		test.call(kind, Vector3(a[i * 6 + 1], a[i * 6 + 2] + (0.3 if kind != "dormer" else 0.0), a[i * 6 + 3]), Vector3(sin(yaw), 0, cos(yaw)), kind == "dormer")
		count += 1
	for it: Array in w.placement.get("facade", []):
		test.call(it[0], Vector3(it[1], it[2] + 0.1, it[3]), Vector3(it[6], 0, it[7]), String(it[0]).begins_with("chimney"))
		count += 1
	var front: Dictionary = w.placement.get("shopfront", {})
	for it: Array in front.get("items", []):
		var kind: String = front["kinds"][int(it[0])]
		if WALL_KINDS.has(kind):
			test.call(kind, Vector3(it[1], float(it[3]) + 0.15, -float(it[2])), Vector3(sin(it[4]), 0, cos(it[4])), false)
			count += 1
	var total := 0
	for k in loose:
		total += loose[k].size()
		print("FEHLER %s ohne Haus dahinter: %d, z. B. %s" % [k, loose[k].size(), loose[k].slice(0, 4)])
	print("  %d Fassadenteile geprüft, %d ohne Haus" % [count, total])
	body.queue_free()
	return total


## Im Hinterhof der Wohnung und in der Einfahrt steht kein Baum, kein Mast eines Straßenschilds und kein Möbel der Stadt.
func _check_yard(placement: Dictionary) -> int:
	var home: Dictionary = placement.get("home", {})
	if home.is_empty():
		print("FEHLER kein Abschnitt home in placement.json")
		return 1
	var ax := Vector2(home["ax"][0], home["ax"][1])
	var lot := float(home["lot"][1])
	var spots: Array = []
	for key: String in ["trees", "props", "cars"]:
		for e: Dictionary in placement[key]:
			spots.append([key, Vector2(e["x"], e["y"])])
	for e: Array in placement["solids"]:
		spots.append(["solids", Vector2(e[0][0], e[0][1])])
	var bad := 0
	for s: Array in spots:
		var d: Vector2 = s[1] - Vector2(home["x"], home["y"])
		var along := d.dot(ax)
		var side := -d.dot(Vector2(-ax.y, ax.x))
		if along > float(home["gate_x"]) - 4.5 and along < 21.0 and side > 0.0 and side < lot \
				and (along > float(home["gate_x"]) or side > float(home["gate"][0]) - 0.8 and side < float(home["gate"][1]) + 0.8):       # am Bordstein darf geparkt werden, nur nicht vor dem Tor
			bad += 1
			print("FEHLER im Hof der Wohnung: %s bei %s" % [s[0], s[1]])
	print("  Hof der Wohnung: %d Bäume, Schilder oder Möbel" % bad)
	return bad

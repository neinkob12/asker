extends SceneTree
## Macht aus data/street_net.json (tools/build_street_net.py) die Navigationsnetze: data/navmesh.res (Gehwege, darauf wird geschlendert),
## data/navmesh_cross.res (Übergänge), data/navmesh_road.res (Fahrbahn) und data/navmesh_rail.res (Gleise).
## Aufruf: godot --headless --path godot --script res://tools/bake_navmesh.gd   (eine Sekunde; gebacken wird nichts mehr, die Flächen sind fertig)

const HEIGHT := 0.34                     # wie bisher gut über dem Gehweg; das Netz ist überall gleich hoch, laufen tun die Figuren mit der Physik
const FILES := {"walk": "navmesh", "cross": "navmesh_cross", "road": "navmesh_road", "rail": "navmesh_rail"}


func _init() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/street_net.json"))
	for kind: String in FILES:
		var part: Dictionary = doc[kind]
		var flat: Array = part["verts"]
		var verts := PackedVector3Array()
		for i in range(0, flat.size(), 2):
			verts.append(Vector3(flat[i], HEIGHT, flat[i + 1]))
		var nm := NavigationMesh.new()
		nm.cell_size = 0.25
		nm.cell_height = 0.1
		nm.agent_radius = 0.35
		nm.vertices = verts
		for p: Array in part["polys"]:
			p.reverse()                            # Umlaufsinn wie bei gebackenen Netzen
			nm.add_polygon(PackedInt32Array(p))
		var err := ResourceSaver.save(nm, "res://data/%s.res" % FILES[kind], ResourceSaver.FLAG_COMPRESS)
		print("Netz %s: %d Flächen, %d Ecken, gespeichert: %d" % [kind, nm.get_polygon_count(), verts.size(), err])
	quit()

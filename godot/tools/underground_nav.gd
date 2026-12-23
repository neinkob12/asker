extends SceneTree
## Wegenetz einer Station aus ihren festen Körpern backen: data/underground/<name>_nav.res. Rolltreppen, Aufzug und Gleise bleiben draußen,
## alle mit Ziel gehen über die festen Treppen. Aufruf: godot --headless --path godot --script tools/underground_nav.gd -- [--station=suedtor]

func _init() -> void:
	var key := "suedtor"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--station="):
			key = a.substr(10)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/underground/%s.json" % key))
	var src := NavigationMeshSourceGeometryData3D.new()
	for h: Array in data["hulls"]:
		if String(h[0]) == "tunnel":
			continue
		var pts := PackedVector3Array()
		for p: Array in h[1]:
			pts.append(Vector3(p[0], p[1], p[2]))
		var faces := _hull_faces(pts)
		if not faces.is_empty():
			src.add_faces(faces, Transform3D.IDENTITY)
	for d: Dictionary in data["escalators"]:
		# Rolltreppen als Sperrkörper, damit das Netz dort nicht die Schräge nimmt
		var pts := PackedVector3Array()
		for p: Array in d["ramp"]:
			pts.append(Vector3(p[0], p[1], p[2]))
			pts.append(Vector3(p[0], p[1] + 1.4, p[2]))
		src.add_faces(_hull_faces(pts), Transform3D.IDENTITY)
	var nm := NavigationMesh.new()
	nm.cell_size = 0.15
	nm.cell_height = 0.1
	nm.agent_radius = 0.45
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 42.0
	nm.region_min_size = 30.0
	nm.edge_max_error = 1.1
	var b := src.get_bounds()
	nm.filter_baking_aabb = AABB(Vector3(b.position.x, float(data["levels"]["platform"]) - 0.25, b.position.z), Vector3(b.size.x, 0.6 - float(data["levels"]["platform"]), b.size.z))
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	# Nur Flächen behalten, die man vom Fuß der ersten Treppe aus erreicht (keine Inseln auf Schränken und Bänken)
	var start := Vector3(data["nodes"]["mid"][0], data["nodes"]["mid"][1], data["nodes"]["mid"][2])
	print("gebacken: %d Flächen, %d Dreiecke Quelle" % [nm.get_polygon_count(), src.get_indices().size() / 3])
	nm = _keep_connected(nm, start)
	print("Netz unten: %d Flächen, %d Ecken" % [nm.get_polygon_count(), nm.get_vertices().size()])
	ResourceSaver.save(nm, "res://data/underground/%s_nav.res" % key, ResourceSaver.FLAG_COMPRESS)
	quit()


static func _hull_faces(pts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := pts.size()
	var mid := Vector3.ZERO
	for p in pts:
		mid += p / float(n)
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var nrm := (pts[j] - pts[i]).cross(pts[k] - pts[i])
				if nrm.length_squared() < 1e-8:
					continue
				nrm = nrm.normalized()
				var d := nrm.dot(pts[i])
				var pos := false
				var neg := false
				for p in pts:
					var e := nrm.dot(p) - d
					pos = pos or e > 0.004
					neg = neg or e < -0.004
				if pos and neg:
					continue
				if nrm.dot(mid - pts[i]) > 0.0:      # außen im Uhrzeigersinn, wie überall in Godot
					out.append_array([pts[i], pts[j], pts[k]])
				else:
					out.append_array([pts[i], pts[k], pts[j]])
	return out


static func _keep_connected(nm: NavigationMesh, start: Vector3) -> NavigationMesh:
	var v := nm.get_vertices()
	var by_edge := {}
	var best := -1
	var best_d := INF
	for i in nm.get_polygon_count():
		var p := nm.get_polygon(i)
		var c := Vector3.ZERO
		for k in p.size():
			c += v[p[k]] / float(p.size())
			var a := mini(p[k], p[(k + 1) % p.size()])
			var b := maxi(p[k], p[(k + 1) % p.size()])
			var key := Vector2i(a, b)
			if not by_edge.has(key):
				by_edge[key] = []
			by_edge[key].append(i)
		if c.distance_to(start) < best_d:
			best_d = c.distance_to(start)
			best = i
	var seen := {best: true}
	var todo := [best]
	while not todo.is_empty():
		var i: int = todo.pop_back()
		var p := nm.get_polygon(i)
		for k in p.size():
			for o: int in by_edge[Vector2i(mini(p[k], p[(k + 1) % p.size()]), maxi(p[k], p[(k + 1) % p.size()]))]:
				if not seen.has(o):
					seen[o] = true
					todo.append(o)
	var out := NavigationMesh.new()
	out.cell_size = nm.cell_size
	out.cell_height = nm.cell_height
	out.agent_radius = nm.agent_radius
	out.vertices = v
	for i: int in seen:
		out.add_polygon(nm.get_polygon(i))
	return out

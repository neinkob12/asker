extends SceneTree
## Prüft, dass jedes Gebäude (und die Severinstorburg) von außen fest ist: Strahlen und eine Kapsel (wie der Spieler)
## laufen aus dem Freien in den Grundriss hinein und müssen auf Wandfläche treffen.
## Aufruf:  godot --headless --path godot --script tools/check_collision.gd      Fehlercode 1 bei Lücken.
## Proben: alle 2 m entlang jedes Grundriss-Randes, Strahlen auf 0,5 / 1,3 / 1,9 m über dem Gehweg (0,5 m davor bis
## 0,5 m dahinter), alle 4 m zusätzlich eine Kapsel (Radius 0,34), die 1,5 m in die Wand läuft.
## Offen bleiben darf nur die Durchfahrt der Burg (placement.gate.arch).

const STEP := 2.0
const CAPSULE_STEP := 4.0
const HEIGHTS := [0.5, 1.3, 1.9]
const GROUND := 0.14


func _initialize() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none"}          # ruhige Welt ohne Verkehr, Bahn und die übrigen Systeme
	root.add_child(main)
	for i in 4:
		await physics_frame
	for n in get_nodes_in_group("stream_cells") + main.find_children("*", "StreamCells", true, false):
		n.set_streaming(false)               # Formen ferner Zellen sind sonst abgeschaltet; hier zählt die ganze Karte
	for i in 4:
		await physics_frame
	var placement: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/placement.json"))
	var space := root.world_3d.direct_space_state
	var body := CharacterBody3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.76
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.collision_layer = 2
	body.collision_mask = 1
	root.add_child(body)
	await physics_frame
	await physics_frame

	var rings: Array = []
	for f in placement["footprints"]:
		rings.append({"pts": f, "name": "Haus"})
	for b in placement["gate"]["block"]:
		rings.append({"pts": b, "name": "Burg"})
	var arch := _poly(placement["gate"]["arch"])
	var gaps := 0
	var capsule_gaps := 0
	var samples := 0
	var cap_samples := 0
	var covered := 0
	var arch_open := 0
	var examples: Array = []
	var gap_by_ring := {}
	var ri := -1
	for ring in rings:
		ri += 1
		var pts := _poly(ring["pts"])
		var n := pts.size()
		for i in n:
			var a := pts[i]
			var b := pts[(i + 1) % n]
			var edge := b - a
			var len := edge.length()
			if len < 0.05:
				continue
			var dir := edge / len
			var nrm := Vector2(dir.y, -dir.x)
			if Geometry2D.is_point_in_polygon(a + edge * 0.5 + nrm * 0.05, pts):
				nrm = -nrm
			# Proben gleichmäßig von 0,3 m hinter der einen bis 0,3 m vor der anderen Ecke (genau auf der Ecke
			# läuft ein Strahl durch die Naht zweier Wände, das ist kein Loch).
			for s: float in _offsets(len, STEP):
				var p := a + dir * s
				var in_arch := Geometry2D.is_point_in_polygon(p, arch) or Geometry2D.is_point_in_polygon(p + nrm * 0.6, arch)
				var from := p + nrm * 0.5
				var to := p - nrm * 0.5
				for h in HEIGHTS:
					samples += 1
					var q := PhysicsRayQueryParameters3D.create(Vector3(from.x, GROUND + h, -from.y), Vector3(to.x, GROUND + h, -to.y))
					q.collision_mask = 1
					var hit := space.intersect_ray(q)
					# Ein Ding vor der Wand (Kübel, Baum) verdeckt sie, ist aber auch fest.
					var ok := not hit.is_empty() and (_is_wall(hit["collider"]) or _is_prop(hit["collider"]))
					if in_arch:
						if not ok:
							arch_open += 1
						continue
					if not ok:
						gaps += 1
						gap_by_ring[ri] = gap_by_ring.get(ri, 0) + 1
						if examples.size() < 8:
							examples.append("%s bei (%.1f, %.1f) Höhe %.1f, getroffen: %s" % [ring["name"], p.x, p.y, h, str((hit["collider"] as Node).get_path()) if not hit.is_empty() else "nichts"])
			# Kapsel
			for c: float in _offsets(len, CAPSULE_STEP):
				var p := a + dir * c
				if Geometry2D.is_point_in_polygon(p, arch) or Geometry2D.is_point_in_polygon(p + nrm * 1.0, arch):
					continue
				cap_samples += 1
				var start := p + nrm * 1.0
				var t := Transform3D(Basis.IDENTITY, Vector3(start.x, GROUND + 0.9, -start.y))
				var motion := Vector3(-nrm.x, 0, nrm.y) * 2.0
				# Steht die Kapsel am Start schon in Wand oder Ding (enge Gasse zwischen zwei Häusern), sagt die Probe nichts.
				var sq := PhysicsShapeQueryParameters3D.new()
				sq.shape = shape
				sq.transform = t
				sq.collision_mask = 1
				var inside_wall := false
				for r in space.intersect_shape(sq, 64):
					if _is_wall(r["collider"]) or _is_prop(r["collider"]):
						inside_wall = true
						if OS.get_environment("DBG") != "" and covered < 6:
							print("DBG bedeckt von ", (r["collider"] as Node).get_path(), " bei ", p, " Start ", start)
				if inside_wall:
					covered += 1
					continue
				# Wie im Spiel: in kleinen Schritten (7 m/s bei 60 Hz = 0,12 m) gegen die Wand laufen, nicht in einem Sprung.
				body.global_transform = t
				var walked := 0.0
				var dirv := motion.normalized()
				while walked < motion.length():
					var col := body.move_and_collide(dirv * 0.12)
					if col != null:
						break
					walked += 0.12
				# Die Kapsel (r 0,34) muss vor der Wand stehen bleiben; ein Ding davor (Kiste) bremst sie schon früher. Als
				# Lücke zählt, wenn ihre Mitte danach im Grundriss steht (mehr als 15 cm hinter der Wandfläche).
				var centre := Vector2(body.global_position.x, -body.global_position.z)
				var free := Geometry2D.is_point_in_polygon(centre, pts) and Geometry2D.is_point_in_polygon(centre - nrm * 0.15, pts)
				if free:
					capsule_gaps += 1
					if examples.size() < 8:
						examples.append("Kapsel frei durch %s bei (%.1f, %.1f)" % [ring["name"], p.x, p.y])
					if OS.get_environment("GAPS") != "":
						print("  KAPSEL %.1f %.1f" % [p.x, p.y])
						var names := []
						for r3 in space.intersect_shape(sq, 16):
							names.append(str((r3["collider"] as Node).get_path()).trim_prefix("/root/Main/World/"))
						print("    Start überlappt: ", names, " Start ", t.origin, " Weg ", motion, " gelaufen ", walked)
	# Die Durchfahrt muss offen sein: Kapsel von einem Ende zum anderen.
	var ends := [(arch[0] + arch[1]) * 0.5, (arch[2] + arch[3]) * 0.5]
	var from_e: Vector2 = ends[0]
	var to_e: Vector2 = ends[1]
	var pass_ok := true
	var pt := Transform3D(Basis.IDENTITY, Vector3(from_e.x, GROUND + 1.0, -from_e.y))
	var pm := Vector3(to_e.x - from_e.x, 0, -(to_e.y - from_e.y))
	body.global_transform = pt
	var pw := 0.0
	var pdir := pm.normalized()
	while pw < pm.length():
		var pcol := body.move_and_collide(pdir * 0.12)
		if pcol != null:
			pass_ok = false
			print("  Durchfahrt blockiert von ", (pcol.get_collider() as Node).get_path(), " bei ", pcol.get_position())
			break
		pw += 0.12
	print("Durchfahrt der Burg: %s (Kapsel einmal hindurch)" % ("offen" if pass_ok else "ZU"))
	print("Kollision: %d Strahlproben, %d Lücken, %d Kapselproben (%d übersprungen: Start schon in Wand oder Ding), Kapsel %d Lücken, Durchfahrt offen an %d Strahlen (erlaubt)" % [samples, gaps, cap_samples, covered, capsule_gaps, arch_open])
	if OS.get_environment("GAPS") != "":
		for k in gap_by_ring:
			print("  Ring %d (%s): %d Lücken, erster Punkt %s" % [k, rings[k]["name"], gap_by_ring[k], rings[k]["pts"].slice(0, 2)])
	for e in examples:
		print("  ", e)
	quit(1 if gaps + capsule_gaps > 0 or not pass_ok else 0)


func _poly(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		out.append(Vector2(flat[i], flat[i + 1]))
	return out


func _is_wall(collider: Object) -> bool:
	var n := collider as Node
	while n != null:
		if n.name in ["Bounds", "Buildings", "BuildingSolids", "Severinstorburg", "Burgmauer", "BurgSolids", "RandWand"]:
			return true
		n = n.get_parent()
	return false


func _offsets(length: float, step: float) -> Array:
	if length <= 0.7:
		return [length * 0.5]
	var n := int(ceil((length - 0.6) / step))
	var out: Array = []
	for k in n + 1:
		out.append(0.3 + (length - 0.6) * float(k) / float(n))
	return out


func _is_prop(collider: Object) -> bool:
	var n := collider as Node
	while n != null:
		if n.name in ["PropColliders", "Trees", "Ladenfronten", "SquareSolids"]:
			return true
		n = n.get_parent()
	return false

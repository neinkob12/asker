extends SceneTree
## Prüft die Karte der Südstadt (Auftrag 56): Grenzen in allen Dateien gleich, überall Boden (Raster), Straßen zusammenhängend,
## Navigationsnetz erreicht alle Straßen, der Verkehr fährt auch in den neuen Teilen und Passanten kommen mit.
##   godot --headless --path godot --script tools/check_map.gd            Exit-Code 1 bei Fehlern
## Die Werkzeuge in Python (tools/kiez_data.py) und Godot (scripts/world_area.gd) haben die Grenze je einmal als Zahl; hier steht, dass sie gleich sind.

const GRID := 7.0              # Raster für den Boden (Meter): rund 20 000 Strahlen
const PLACES := [
	["Severinskirchplatz", Vector3(-45.0, 0.6, -170.0)], ["Severinstraße Nord", Vector3(-78.0, 0.6, -330.0)],
	["Bonner Straße Süd", Vector3(35.0, 0.6, 270.0)], ["Ubierring", Vector3(330.0, 0.6, -18.0)],
	["Rheinufer", Vector3(560.0, 0.6, -190.0)], ["Sachsenring", Vector3(-360.0, 0.6, -100.0)],
	["Ulrepforte", Vector3(-470.0, 0.6, -230.0)], ["Volksgartenstraße", Vector3(-560.0, 0.6, 130.0)],
	["Merowingerstraße", Vector3(-250.0, 0.6, 175.0)], ["Alteburger Straße", Vector3(170.0, 0.6, 210.0)],
	["Bottmühle", Vector3(215.0, 0.6, -75.0)],
]

var failures := 0
var checks := 0
var main: Node


func ok(cond: bool, text: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  ok    " if cond else "  FEHLER ", text)


func _initialize() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_map_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "14"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 3000:
		await process_frame
		n += 1
	main.player.set_physics_process(false)
	main.safety.enabled = false
	_areas()
	_surface()
	await _ground()
	_lanes()
	_nav()
	await _places()
	gs.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


static func _rect_of(a: Array) -> Rect2:
	# placement.json und lanes.json: [x0, z0, x1, z1] in Godot-Lage (z nach Süden)
	return Rect2(float(a[0]), float(a[1]), float(a[2]) - float(a[0]), float(a[3]) - float(a[1]))


func _areas() -> void:
	print("-- Grenzen")
	var r := WorldArea.RECT
	ok(_rect_of(main.world.placement["area"]).is_equal_approx(r), "placement.json: %s" % str(main.world.placement["area"]))
	var lanes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/lanes.json"))
	ok(_rect_of(lanes["area"]).is_equal_approx(r), "lanes.json: %s" % str(lanes["area"]))
	var py := FileAccess.get_file_as_string("res://tools/kiez_data.py")
	var re := RegEx.create_from_string("(?m)^AREA\\s*=\\s*\\(([^)]*)\\)")
	var m := re.search(py)
	var a := m.get_string(1).split_floats(",") if m != null else PackedFloat64Array([0, 0, 0, 0])       # y nach Norden
	ok(m != null and _rect_of([a[0], -a[3], a[2], -a[1]]).is_equal_approx(r), "kiez_data.py: %s" % (m.get_string(1) if m != null else "?"))
	var img := (load("res://assets/ui/kiez_map.png") as Texture2D).get_size()
	ok(img.is_equal_approx(MapMath.IMAGE_SIZE), "Kartenbild %s passt zu MapMath" % str(img))


func _ray(x: float, z: float) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 4.0, z), Vector3(x, -9.0, z), 1))


func _on_water(p: Vector2) -> bool:
	for ring: Array in main.world.placement["water"]:
		var poly := PackedVector2Array()
		for i in range(0, ring.size(), 2):
			poly.append(Vector2(ring[i], -float(ring[i + 1])))
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	return false


## Was man sieht, trägt auch: An der Mitte jeder größeren waagerechten Bodenfläche liegt die Kollision höchstens 6 cm unter dem Bild
## (so dick sind Farbstriche, Rillen und Einlagen). Fund aus Strang kleinleben: Die ganze Wiese fehlte in der Kollision, man stand 16 cm zu tief.
func _surface() -> void:
	print("-- Sichtbarer Boden trägt")
	var space := root.world_3d.direct_space_state
	var total := 0
	var deep := {}
	for tile in main.world.get_node("Ground").get_children():
		var mi := tile as MeshInstance3D
		if mi == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for t in floori(ix.size() / 3.0):
				var a := vs[ix[t * 3]]
				var b := vs[ix[t * 3 + 1]]
				var c := vs[ix[t * 3 + 2]]
				if absf(a.y - b.y) > 0.01 or absf(a.y - c.y) > 0.01 or (b - a).cross(c - a).length() < 2.0:
					continue
				var m := (a + b + c) / 3.0
				total += 1
				# nur die Bodenkachel selbst: Häuser, Autos und Möbel stehen auf anderen Körpern
				var q := PhysicsRayQueryParameters3D.create(m + Vector3(0, 0.5, 0), m - Vector3(0, 1.0, 0), 1)
				var y := -99.0
				for n in 8:
					var hit := space.intersect_ray(q)
					if hit.is_empty():
						break
					if String((hit["collider"] as Node).name) == "Boden":          # auch die Nachbarkachel: Auflagen ragen über die Kachelgrenze
						y = hit["position"].y
						break
					q.exclude = q.exclude + [hit["rid"]]
				if y < m.y - 0.06:
					var key := "%.3f" % m.y
					deep[key] = int(deep.get(key, 0)) + 1
					if deep[key] <= 5:
						print("  tief ", key, " ", m, " -> ", y)
	ok(total > 5000 and deep.is_empty(), "%d waagerechte Flächen tragen, zu tief (je Höhe): %s" % [total, str(deep)])


## Raster über die ganze Karte: Jeder Punkt hat Boden (oder ist ein Haus, der Rhein oder eine Treppe der U-Bahn). Zusätzlich fallen Kapseln
## an Stichproben 2 s lang und müssen liegen bleiben.
func _ground() -> void:
	print("-- Boden")
	var r := WorldArea.RECT.grow(-3.5)
	var holes: Array = []
	var total := 0
	var x := r.position.x
	while x < r.end.x:
		var z := r.position.y
		while z < r.end.y:
			total += 1
			if _ray(x, z).is_empty() and not _on_water(Vector2(x, z)):
				holes.append(Vector2(x, z))
			z += GRID
		x += GRID
	ok(holes.is_empty(), "%d Rasterpunkte, ohne Boden: %d %s" % [total, holes.size(), str(holes.slice(0, 6))])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5600
	var bodies: Array = []
	while bodies.size() < 60:
		var p := WorldArea.random_point(rng, 6.0)
		if _on_water(Vector2(p.x, p.z)):
			continue
		var b := RigidBody3D.new()
		b.collision_mask = 1
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.34
		cap.height = 1.76
		cs.shape = cap
		b.add_child(cs)
		main.add_child(b)
		var hit := _ray(p.x, p.z)
		b.global_position = p + Vector3(0, (float((hit["position"] as Vector3).y) if not hit.is_empty() else 0.0) + 1.6, 0)
		bodies.append(b)
	for i in 150:
		await physics_frame
	var fallen := 0
	for b: RigidBody3D in bodies:
		if b.global_position.y < -0.6:
			fallen += 1
			print("         fällt bei ", b.global_position)
		b.queue_free()
	ok(fallen == 0, "60 Kapseln an Zufallsorten: durchgefallen %d" % fallen)


## Jede Spur hat Nachfolger (oder ist Ausfahrt) und die meisten erreichen einander: von einer Spur am Platz aus alles außer reinen Einfahrten.
func _lanes() -> void:
	print("-- Straßennetz")
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/lanes.json"))
	var lanes: Array = doc["lanes"]
	var dead := 0
	var next := {}
	var prev := {}
	for l: Dictionary in lanes:
		var id := int(l["id"])
		next[id] = l["next"]
		if (l["next"] as Array).is_empty() and not bool(l["exit"]):
			dead += 1
		for k in l["next"]:
			if not prev.has(int(k)):
				prev[int(k)] = []
			(prev[int(k)] as Array).append(id)
	ok(dead == 0, "%d Spuren, Sackgassen ohne Ausfahrt: %d" % [lanes.size(), dead])
	# Schwacher Zusammenhang: ohne Rücksicht auf die Richtung hängt alles an einem Netz
	var seen := {}
	var start := -1
	var best := INF
	for l: Dictionary in lanes:
		var pts: Array = l["pts"]
		var d := Vector2(float(pts[0]), float(pts[1])).length()
		if d < best:
			best = d
			start = int(l["id"])
	var queue := [start]
	seen[start] = true
	while not queue.is_empty():
		var id: int = queue.pop_back()
		for k in (next[id] as Array) + (prev.get(id, []) as Array):
			if not seen.has(int(k)):
				seen[int(k)] = true
				queue.append(int(k))
	var share := float(seen.size()) / float(lanes.size())
	ok(share > 0.97, "Straßen hängen zusammen: %.1f %% der Spuren vom Platz aus erreichbar" % (100.0 * share))


## Neben jeder Straße liegt ein Gehweg im Netz, auf dem man gehen kann (das Netz besteht aus Blöcken: Passanten queren keine Fahrbahn).
func _nav() -> void:
	print("-- Gehwege")
	var map: RID = main.peds.region.get_world_3d().navigation_map
	var doc: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/drive_routes.json"))
	var far: Array = []
	var tested := 0
	for r: Dictionary in doc:
		var pts: Array = r["pts"]
		var mid: Array = pts[floori(pts.size() / 2.0)]
		var q := Vector3(float(mid[0]), 0.14, float(mid[1]))
		if not WorldArea.has(q, 12.0):
			continue
		tested += 1
		var target := NavPoints.closest(map, q)
		var side := NavPoints.closest(map, target + Vector3(6.0, 0.0, 6.0))
		var path := NavigationServer3D.map_get_path(map, target, side, true)
		if String(r["name"]).strip_edges() == "":
			continue                               # Zufahrten in geschlossene Höfe: dort kommt zu Fuß niemand hin
		if target.distance_to(q) > 16.0 or path.is_empty():
			far.append("%s %s" % [r["name"], str(Vector2(q.x, q.z))])
	ok(far.size() == 0, "%d Straßen mit Gehweg im Netz, ohne: %d %s" % [tested, far.size(), str(far.slice(0, 8))])


## An jedem neuen Ort: Verkehr im Fenster fährt, Passanten werden nachgesetzt, der Boden trägt.
func _places() -> void:
	print("-- Neue Orte")
	var sim = main.systems["traffic"].sim
	for pl: Array in PLACES:
		var p: Vector3 = pl[1]
		main.player.global_position = p
		main.player.velocity = Vector3.ZERO
		for i in 240:
			await physics_frame
		var near := 0
		var moving := 0
		for v in sim.vehicles:
			if Vector2(v.pos.x - p.x, v.pos.y - p.z).length() < 285.0:
				near += 1
				if v.speed > 1.0:
					moving += 1
		var walkers := 0
		for r: Dictionary in main.peds.pool:
			if Vector2((r["pos"] as Vector3).x - p.x, (r["pos"] as Vector3).z - p.z).length() < ActorBalance.RECYCLE_OUT:
				walkers += 1
		for w in main.peds.peds:
			if Vector2(w.global_position.x - p.x, w.global_position.z - p.z).length() < ActorBalance.RECYCLE_OUT:
				walkers += 1
		ok(near >= 10 and moving >= 4 and walkers >= int(main.peds.total * 0.7) and not _ray(p.x, p.z).is_empty(),
				"%s: %d Fahrzeuge (%d fahren), %d von %d Passanten in der Nähe" % [pl[0], near, moving, walkers, main.peds.total])

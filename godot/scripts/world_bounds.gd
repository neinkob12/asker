class_name WorldBounds
extends RefCounted
## Weltrand und Bodenkollision ohne Fallen (Auftrag „Festhängen“):
##  - `clean_ground(world)`: Farbstriche (Mittellinien, Parkstreifen, Rinne, Schienenrillen) liegen 6 bis 20 mm über der Fahrbahn und
##    waren Teil der Bodenkollision; ihre Kanten und hauchdünnen Splitterdreiecke hielten den Spieler fest (er lief auf der Stelle).
##    Hier werden sie aus der Kollision genommen, der Boden darunter trägt weiter.
##  - `build_edge(world)`: sichtbarer, glatter Rand (Bauzaun, am Rhein ein Geländer) etwas vor dem Ende des Bodens statt unsichtbarer Kästen an der Kante.

## Rein optische Auflagen: Rinne, Gleiskörper, Markierungen, Rillen und Schienenköpfe (1,5 bis 4,5 cm) über dem Asphalt, die
## Granit-Einlage (2,5 cm, also 0,165 m) über dem Gehweg. Sie tragen nichts; ihre Kanten sind Stolperkanten für `move_and_slide`.
## Die Wiese liegt auf 0,16 m und gehört **nicht** dazu: Unter ihr ist kein Gehweg, sie trägt selbst (`check_map` prüft das).
const DECAL_BANDS := [Vector2(0.004, 0.06), Vector2(0.1625, 0.1675)]   # (von, bis) Höhe in Metern
const MAX_EDGE := 8.0              # längste Kante eines Boden-Dreiecks in der Kollision (Meter); unter Jolt reichen 8 (vorher 4, doppelte Ladezeit)
const SLIVER_WIDTH := 0.02          # schmaler als 2 cm gilt als Splitter
const DOOR_ROOM := Vector2(1.2, 2.2)       # Platz vor einer Ladentür: halbe Breite, Tiefe (Meter)
const EDGE_INSET := 3.0           # Abstand der Randfläche zum Ende des Bodens (Meter)


## Baut die Kollision jeder Bodenkachel ohne Farbstriche und Splitter. Gibt die Zahl der entfernten Dreiecke zurück.
## `_tiles` legt für den Boden selbst keine Kollision an (Auftrag 56, das wäre doppelte Arbeit); wer nur die Welt baut, ruft auch das hier.
static func clean_ground(world: Node) -> int:
	return clean_ground_finish(clean_ground_start(world))


## Erste Hälfte (Auftrag 56, Leistung): holt die Netze und lässt die Dreiecke in anderen Fäden sortieren, während der Hauptfaden weiterlädt.
## Das Ergebnis gehört in `clean_ground_finish`; erst danach trägt der Boden.
static func clean_ground_start(world: Node) -> Dictionary:
	var ground := world.get_node_or_null("Ground")
	if ground == null:
		return {"jobs": [], "task": -1}
	var jobs: Array = []
	for tile in ground.get_children():
		var mi := tile as MeshInstance3D
		if mi == null:
			continue
		var arrays: Array = []
		for s in mi.mesh.get_surface_count():
			arrays.append(mi.mesh.surface_get_arrays(s))
		jobs.append({"mi": mi, "arrays": arrays, "faces": PackedVector3Array(), "removed": 0})
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void: _clean_tile(jobs[i]), jobs.size(), -1, true, "Bodenkollision") if not jobs.is_empty() else -1
	return {"jobs": jobs, "task": task}


static func clean_ground_finish(work: Dictionary) -> int:
	if int(work["task"]) >= 0:
		WorkerThreadPool.wait_for_group_task_completion(int(work["task"]))
	var jobs: Array = work["jobs"]
	var removed := 0
	for job: Dictionary in jobs:
		removed += int(job["removed"])
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(job["faces"])
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var body := StaticBody3D.new()
		body.name = "Boden"
		body.add_child(cs)
		(job["mi"] as Node).add_child(body)
	return removed


static func _clean_tile(job: Dictionary) -> void:
	var faces := PackedVector3Array()
	var removed := 0
	for arr: Array in job["arrays"]:
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count := ix.size() if ix.size() > 0 else vs.size()
		for t in floori(count / 3.0):
			var a: Vector3 = vs[ix[t * 3]] if ix.size() > 0 else vs[t * 3]
			var b: Vector3 = vs[ix[t * 3 + 1]] if ix.size() > 0 else vs[t * 3 + 1]
			var c: Vector3 = vs[ix[t * 3 + 2]] if ix.size() > 0 else vs[t * 3 + 2]
			if _is_decal(a, b, c) or _is_sliver(a, b, c):
				removed += 1
				continue
			_split(faces, a, b, c, 0)
	job["faces"] = faces
	job["removed"] = removed


## Teilt lange Dreiecke an der Mitte der längsten Kante, bis keine Kante länger als MAX_EDGE ist. Die Bodenflächen waren Fächer aus
## bis zu 100 m langen, schmalen Dreiecken; der Körper blieb an ihren Kanten stehen (Rechengenauigkeit der Kollision).
static func _split(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, depth: int) -> void:
	var ab := a.distance_to(b)
	var bc := b.distance_to(c)
	var ca := c.distance_to(a)
	var longest := maxf(ab, maxf(bc, ca))
	if longest <= MAX_EDGE or depth >= 14:
		faces.append(a)
		faces.append(b)
		faces.append(c)
		return
	if ab >= bc and ab >= ca:
		var m := (a + b) * 0.5
		_split(faces, a, m, c, depth + 1)
		_split(faces, m, b, c, depth + 1)
	elif bc >= ca:
		var m2 := (b + c) * 0.5
		_split(faces, a, b, m2, depth + 1)
		_split(faces, a, m2, c, depth + 1)
	else:
		var m3 := (c + a) * 0.5
		_split(faces, a, b, m3, depth + 1)
		_split(faces, m3, b, c, depth + 1)


static func _is_decal(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var hi := maxf(a.y, maxf(b.y, c.y))
	var lo := minf(a.y, minf(b.y, c.y))
	for band: Vector2 in DECAL_BANDS:
		if lo >= band.x and hi <= band.y:
			return true
	return false


## Dreieck, dessen kürzeste Höhe unter SLIVER_WIDTH liegt (zwei Ecken fast auf einer Linie).
static func _is_sliver(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var area2 := (b - a).cross(c - a).length()
	var longest := maxf((b - a).length(), maxf((c - b).length(), (a - c).length()))
	return longest > 0.0 and area2 / longest < SLIVER_WIDTH


## Breite der Lücke im sichtbaren Zaun für eine Straße bzw. ein Gleis (Meter). Die Wand für den Spieler bleibt trotzdem lückenlos.
const GAP_ROAD := 11.0
const GAP_TRACK := 6.5
const GAPS_PATH := "res://data/edge_gaps.json"
const WATER_LEVEL := -2.4           # Wasserspiegel des Rheins unter der Straße (Meter)


## Stellen am Rand, an denen Straßen (Verkehr) und Gleise die Karte verlassen: [{side, at, width}]. `side` 0 = +X, 1 = −X, 2 = +Z, 3 = −Z,
## `at` die Lage entlang des Randes. Kommt fertig aus data/edge_gaps.json (tools/build_lanes.py); fehlt die Datei, bleibt der Zaun zu.
static func edge_gaps() -> Array:
	var f := FileAccess.open(GAPS_PATH, FileAccess.READ)
	if f == null:
		return []
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d.get("gaps", []) if typeof(d) == TYPE_DICTIONARY else []


## Abschnitte des Randes, die im Rhein liegen: dort steht kein Zaun. [{side, from, to}] aus den Wasserflächen (Ringe in Daten-Koordinaten).
static func _water_cuts(water: Array) -> Array:
	var out: Array = []
	var r := WorldArea.RECT
	for ring: Array in water:
		var n := floori(ring.size() / 2.0)
		for i in n:
			var a := Vector2(float(ring[i * 2]), -float(ring[i * 2 + 1]))
			var j := (i + 1) % n
			var b := Vector2(float(ring[j * 2]), -float(ring[j * 2 + 1]))
			for side in 4:
				var line: float = [r.end.x, r.position.x, r.end.y, r.position.y][side]
				var va := a.x if side < 2 else a.y
				var vb := b.x if side < 2 else b.y
				if absf(va - line) < 0.1 and absf(vb - line) < 0.1:
					var pa := a.y if side < 2 else a.x
					var pb := b.y if side < 2 else b.x
					out.append({"side": side, "from": minf(pa, pb), "to": maxf(pa, pb)})
	return out


## Ladenräume, durch die ein Streifen am Kartenrand liefe: [von, bis] entlang des Streifens. Häuser stehen auch auf dem Rand, und in ihren Läden
## darf keine unsichtbare Wand stehen (Auftrag 67); dicht ist es dort durch die Wände des Raums. `strip`: x = entlang, y = quer.
static func room_cuts(strip: Rect2, along_x: bool) -> Array:
	var out: Array = []
	if not RoomPlan.on():
		return out
	var a := strip.position
	var e := strip.end
	var poly := PackedVector2Array([a, Vector2(e.x, a.y), e, Vector2(a.x, e.y)])
	if not along_x:
		for i in 4:
			poly[i] = Vector2(poly[i].y, poly[i].x)
	for id: String in RoomPlan.all():
		for q: PackedVector2Array in Geometry2D.intersect_polygons(poly, RoomPlan.outline(RoomPlan.of(id))):
			var lo := INF
			var hi := -INF
			for p in q:
				lo = minf(lo, p.x if along_x else p.y)
				hi = maxf(hi, p.x if along_x else p.y)
			out.append(Vector2(lo, hi))
	return out


## Ladentüren, deren Platz auf dem Gehweg an oder hinter der Randwand liegt: [von, bis] entlang der Seite. Dort weicht die Wand bis zum Ende des
## Bodens zurück, sonst käme man an diese Türen von der Straße nicht heran.
static func door_bays(side: int) -> Array:
	var out: Array = []
	var area := WorldArea.RECT.grow(-EDGE_INSET)
	for id: String in RoomPlan.all():
		var plan := RoomPlan.of(id)
		var t := RoomPlan.xf(plan)
		var x := float(plan["door_x"])
		var z := float(plan["d"]) * 0.5 + RoomPlan.wall
		var box := Rect2()
		for p: Vector3 in [Vector3(x - DOOR_ROOM.x, 0, z), Vector3(x + DOOR_ROOM.x, 0, z), Vector3(x - DOOR_ROOM.x, 0, z + DOOR_ROOM.y), Vector3(x + DOOR_ROOM.x, 0, z + DOOR_ROOM.y)]:
			var w := t * p
			box = Rect2(w.x, w.z, 0, 0) if box == Rect2() else box.expand(Vector2(w.x, w.z))
		var over: bool = [box.end.x > area.end.x, box.position.x < area.position.x, box.end.y > area.end.y, box.position.y < area.position.y][side]
		if over:
			out.append(Vector2(box.position.x, box.end.x) if side >= 2 else Vector2(box.position.y, box.end.y))
	out.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var joined: Array = []                       # benachbarte Türen teilen sich eine Ausbuchtung
	for b: Vector2 in out:
		if not joined.is_empty() and b.x < (joined[-1] as Vector2).y + 1.0:
			joined[-1].y = maxf((joined[-1] as Vector2).y, b.y)
		else:
			joined.append(b)
	return joined


## Unsichtbare Wand über einem Streifen (x = entlang, y = quer), ohne Ladenräume und ohne `cuts`.
static func _add_wall(body: StaticBody3D, strip: Rect2, along_x: bool, cuts: Array) -> void:
	for pc: Vector2 in pieces_around_rooms(strip, along_x, cuts):
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var across := strip.get_center().y
		box.size = Vector3(pc.y - pc.x, 12.0, strip.size.y) if along_x else Vector3(strip.size.y, 12.0, pc.y - pc.x)
		cs.shape = box
		cs.position = Vector3((pc.x + pc.y) * 0.5, 5.0, across) if along_x else Vector3(across, 5.0, (pc.x + pc.y) * 0.5)
		body.add_child(cs)


static func _add_fence(root: Node3D, mat: Material, strip: Rect2, along_x: bool) -> void:
	for pc: Vector2 in pieces_around_rooms(strip, along_x):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var across := strip.get_center().y
		bm.size = Vector3(pc.y - pc.x, 2.6, strip.size.y) if along_x else Vector3(strip.size.y, 2.6, pc.y - pc.x)
		mi.mesh = bm
		mi.material_override = mat
		mi.position = Vector3((pc.x + pc.y) * 0.5, 1.3, across) if along_x else Vector3(across, 1.3, (pc.x + pc.y) * 0.5)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


## Räume, die über den Rand ragen, bekommen dort immer einen Boden und feste Wände, auch solange der Raum selbst noch nicht gebaut ist:
## Durch eine offene Tür käme man sonst hinter den Rand und fiele von der Karte.
static func _close_rooms(body: StaticBody3D) -> void:
	if not RoomPlan.on():
		return
	var inner := WorldArea.RECT.grow(-EDGE_INSET)
	for id: String in RoomPlan.all():
		var plan := RoomPlan.of(id)
		var pts := RoomPlan.outline(plan)
		var over := false
		for p in pts:
			over = over or not inner.has_point(p)
		if not over:
			continue
		var top := float(plan["y"]) - 0.01
		for part: PackedVector2Array in Geometry2D.decompose_polygon_in_convex(pts):
			var hull := PackedVector3Array()
			for p in part:
				hull.append(Vector3(p.x, top, p.y))
				hull.append(Vector3(p.x, top - 0.4, p.y))
			var slab := CollisionShape3D.new()
			var convex := ConvexPolygonShape3D.new()
			convex.points = hull
			slab.shape = convex
			body.add_child(slab)
		for i in pts.size():
			var a := pts[i]
			var b := pts[(i + 1) % pts.size()]
			var mid := RoomPlan.xf(plan).affine_inverse() * Vector3((a.x + b.x) * 0.5, 0, (a.y + b.y) * 0.5)
			if inner.has_point(a) and inner.has_point(b) or mid.z > float(plan["d"]) * 0.5 - 0.05 or a.distance_to(b) < 0.05:
				continue                                 # drinnen, oder die Seite mit Tür und Schaufenster
			var along := (b - a).normalized()
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(a.distance_to(b), 3.0, 0.08)
			cs.shape = box
			cs.transform = Transform3D(Basis(Vector3(along.x, 0, along.y), Vector3.UP, Vector3(-along.y, 0, along.x)), Vector3((a.x + b.x) * 0.5, 1.5, (a.y + b.y) * 0.5))
			body.add_child(cs)


## Der Streifen in Stücken, mit Lücken für die Ladenräume.
static func pieces_around_rooms(strip: Rect2, along_x: bool, more: Array = []) -> Array:
	var cuts := room_cuts(strip, along_x) + more
	cuts.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var out: Array = []
	var at := strip.position.x
	for c: Vector2 in cuts:
		if c.x > at:
			out.append(Vector2(at, c.x))
		at = maxf(at, c.y)
	if at < strip.end.x:
		out.append(Vector2(at, strip.end.x))
	return out


## Glatter, durchgehender Rand: vier Wände ohne Nischen, `EDGE_INSET` Meter vor dem Ende des Bodens, dazu ein sichtbarer Bauzaun.
## Die alten unsichtbaren Kästen (`Bounds`) liegen dahinter; der Boden endet am Rand von `WorldArea.RECT`, zwischen Boden und Kästen klaffte
## eine Lücke, in die der Spieler fiel. Der **sichtbare** Zaun hat Lücken dort, wo Straßen und Gleise die Karte verlassen (`edge_gaps`),
## mit Leitkegeln daneben, und dort, wo der Rhein liegt; die Wand für den Spieler (Kollision) bleibt ohne Lücke.
static func build_edge(world: Node) -> Node3D:
	var root := Node3D.new()
	root.name = "Rand"
	var body := StaticBody3D.new()
	body.name = "RandWand"
	body.collision_layer = 1
	root.add_child(body)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/fence.gdshader")
	var area := WorldArea.RECT.grow(-EDGE_INSET)
	var gaps := edge_gaps()
	var placement: Dictionary = world.get("placement") if world.get("placement") != null else {}
	var wet := _water_cuts(placement.get("water", []))
	var cone_spots: Array = []
	for side in 4:
		var dir: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][side]
		var line: float = [area.end.x, -area.position.x, area.end.y, -area.position.y][side]     # Abstand der Wand vom Ursprung längs `dir`
		var along_x := dir.z != 0.0
		var tangent := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		var from_a := (area.position.x if along_x else area.position.y) - 0.3
		var to_b := (area.end.x if along_x else area.end.y) + 0.3
		var length := to_b - from_a + 0.6            # die Wände überlappen an den Ecken: keine Spalte, keine Nische
		var mid := (from_a + to_b) * 0.5
		var strip := Rect2(mid - length * 0.5, dir.dot(Vector3.ONE) * (line + 0.3) - 0.3, length, 0.6)      # entlang, quer
		var bays := door_bays(side)
		_add_wall(body, strip, along_x, bays)
		# Sichtbarer Zaun: Abschnitte zwischen den Lücken
		var cuts: Array = room_cuts(Rect2(strip.position.x, dir.dot(Vector3.ONE) * (line - 0.03) - 0.05, length, 0.1), along_x)
		cuts.append_array(bays)
		for bay: Vector2 in bays:                # Ausbuchtung: zwei kurze Wände nach außen und eine auf dem Rand der Karte, mit Zaun davor
			var out_at := line + EDGE_INSET + 0.25
			var a := minf(dir.dot(Vector3.ONE) * line, dir.dot(Vector3.ONE) * out_at)
			_add_wall(body, Rect2(bay.x - 0.3, dir.dot(Vector3.ONE) * (out_at + 0.15) - 0.15, bay.y - bay.x + 0.6, 0.3), along_x, [])
			_add_fence(root, mat, Rect2(bay.x, dir.dot(Vector3.ONE) * (out_at - 0.03) - 0.03, bay.y - bay.x, 0.06), along_x)
			for end: Vector2 in [Vector2(bay.x - 0.3, bay.x - 0.06), Vector2(bay.y, bay.y)]:
				_add_wall(body, Rect2(a, end.x, EDGE_INSET + 0.25, 0.3), not along_x, [])
				_add_fence(root, mat, Rect2(a, end.y, EDGE_INSET + 0.25, 0.06), not along_x)
		for g in gaps:
			if int(g["side"]) != side:
				continue
			cuts.append(Vector2(float(g["at"]) - float(g["width"]) * 0.5, float(g["at"]) + float(g["width"]) * 0.5))
			var base := dir * (line - 0.1) + tangent * float(g["at"])
			for k in [-1.0, 1.0]:
				for o in [0.0, 1.3, 2.6]:
					var off: float = k * (float(g["width"]) * 0.5 + 0.4 + o)
					if not bays.any(func(b: Vector2) -> bool: return float(g["at"]) + off > b.x - 0.4 and float(g["at"]) + off < b.y + 0.4):      # nicht vor eine Ladentür
						cone_spots.append(base + tangent * off - dir * 0.6)
		for w in wet:
			if int(w["side"]) == side:
				cuts.append(Vector2(float(w["from"]), float(w["to"])))
		cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var pieces: Array = []
		var cursor := from_a
		for c: Vector2 in cuts:
			if c.x > cursor:
				pieces.append(Vector2(cursor, c.x))
			cursor = maxf(cursor, c.y)
		if cursor < to_b:
			pieces.append(Vector2(cursor, to_b))
		for pc: Vector2 in pieces:
			var seg := pc.y - pc.x
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(seg, 2.6, 0.06) if along_x else Vector3(0.06, 2.6, seg)
			mi.mesh = bm
			mi.material_override = mat
			mi.position = dir * (line - 0.03) + tangent * ((pc.x + pc.y) * 0.5) + Vector3(0, 1.3, 0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
	_close_rooms(body)
	_add_cones(root, cone_spots)
	var shore := StaticBody3D.new()                    # eigener Körper: Das Teil `water` (Auftrag 67) ersetzt Wand und Geländer
	shore.name = "UferWand"
	shore.collision_layer = 1
	shore.add_to_group("shore_wall")
	root.add_child(shore)
	_add_shore(root, shore, placement.get("water", []))
	world.add_child(root)
	return root


## Ufer des Rheins: Geländer auf der Kaimauer (je Uferstück Pfosten und zwei Rohre, ein Netz) und eine unsichtbare Wand dahinter, damit
## niemand ins Wasser fällt. Die Kaimauer selbst steckt in assets/world/far.glb (tools/build_world.py).
static func _add_shore(root: Node3D, body: StaticBody3D, water: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for ring: Array in water:
		var n := floori(ring.size() / 2.0)
		var centre := Vector2.ZERO
		for i in n:
			centre += Vector2(float(ring[i * 2]), -float(ring[i * 2 + 1])) / float(n)
		for i in n:
			var j := (i + 1) % n
			var a := Vector3(float(ring[i * 2]), 0.0, -float(ring[i * 2 + 1]))
			var b := Vector3(float(ring[j * 2]), 0.0, -float(ring[j * 2 + 1]))
			if WorldArea.rim_distance((a + b) * 0.5) < 0.2:
				continue                      # Kante auf dem Kartenrand: Wasser geht draußen weiter
			var along := (b - a).normalized()
			var land := Vector3(-along.z, 0.0, along.x)          # zeigt vom Wasser weg an Land
			if land.dot(Vector3(centre.x, 0.0, centre.y) - a) > 0.0:
				land = -land
			var length := a.distance_to(b)
			var turn := Basis(along, Vector3.UP, along.cross(Vector3.UP))
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(length + 0.8, 14.0, 0.5)
			cs.shape = box
			cs.transform = Transform3D(turn, (a + b) * 0.5 + land * 0.35 + Vector3(0, 4.0, 0))
			body.add_child(cs)
			for h in [0.62, 1.12]:
				_rail_box(st, Transform3D(turn, (a + b) * 0.5 + land * 0.35 + Vector3(0, h, 0)), Vector3(length, 0.05, 0.05))
			var posts := maxi(1, roundi(length / 2.4))
			for k in posts:
				var p := a.lerp(b, (float(k) + 0.5) / float(posts)) + land * 0.35
				_rail_box(st, Transform3D(turn, p + Vector3(0, 0.62, 0)), Vector3(0.06, 1.05, 0.06))
			any = true
	if not any:
		return
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Gelaender"
	mi.add_to_group("shore_rail")
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.23, 0.26)
	m.metallic = 0.4
	m.roughness = 0.55
	mi.material_override = m
	root.add_child(mi)


## Ein Kasten (Mitte und Drehung in `t`) in das Netz des Geländers.
static func _rail_box(st: SurfaceTool, t: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	var c := PackedVector3Array()
	for i in 8:
		c.append(t * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	for q in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]:
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(c[q[k]])


## Leitkegel (orange mit weißem Streifen aus Vertexfarbe) an den Lücken, ein MultiMesh.
static func _add_cones(root: Node3D, spots: Array) -> void:
	if spots.is_empty():
		return
	var cone := CylinderMesh.new()
	cone.top_radius = 0.03
	cone.bottom_radius = 0.17
	cone.height = 0.6
	cone.radial_segments = 8
	cone.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.42, 0.08)
	m.roughness = 0.7
	cone.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cone
	mm.instance_count = spots.size()
	for i in spots.size():
		var p: Vector3 = spots[i]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, 0.3, p.z)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Leitkegel"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)

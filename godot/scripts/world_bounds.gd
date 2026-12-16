class_name WorldBounds
extends RefCounted
## Weltrand und Bodenkollision ohne Fallen (Auftrag „Festhängen“):
##  - `clean_ground(world)`: Farbstriche (Mittellinien, Parkstreifen, Rinne, Schienenrillen) liegen 6 bis 20 mm über der Fahrbahn und
##    waren Teil der Bodenkollision; ihre Kanten und hauchdünnen Splitterdreiecke hielten den Spieler fest (er lief auf der Stelle).
##    Hier werden sie aus der Kollision genommen, der Boden darunter trägt weiter.
##  - `build_edge(world)`: sichtbarer, glatter Rand (Bauzaun) etwas vor dem Ende des Bodens statt unsichtbarer Kästen an der Kante.

## Rein optische Auflagen: Rinne, Gleiskörper, Markierungen, Rillen und Schienenköpfe (1,5 bis 4,5 cm) über dem Asphalt, die
## Granit-Einlage (2,5 cm) über dem Gehweg. Sie tragen nichts; ihre Kanten sind Stolperkanten für `move_and_slide`.
const DECAL_BANDS := [Vector2(0.004, 0.06), Vector2(0.144, 0.175)]   # (von, bis) Höhe in Metern
const MAX_EDGE := 4.0              # längste Kante eines Boden-Dreiecks in der Kollision (Meter)
const SLIVER_WIDTH := 0.02          # schmaler als 2 cm gilt als Splitter
const EDGE_INSET := 3.0           # Abstand der Randfläche zum Ende des Bodens (Meter)


## Ersetzt die Kollision jeder Bodenkachel durch eine ohne Farbstriche und Splitter. Gibt die Zahl der entfernten Dreiecke zurück.
static func clean_ground(world: Node) -> int:
	var removed := 0
	var ground := world.get_node_or_null("Ground")
	if ground == null:
		return 0
	for tile in ground.get_children():
		var mi := tile as MeshInstance3D
		if mi == null:
			continue
		var body: StaticBody3D = null
		for ch in mi.get_children():
			if ch is StaticBody3D:
				body = ch
		if body == null:
			continue
		var faces := PackedVector3Array()
		var mesh := mi.mesh
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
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
		for ch in body.get_children():
			if ch is CollisionShape3D:
				var shape := ConcavePolygonShape3D.new()
				shape.set_faces(faces)
				(ch as CollisionShape3D).shape = shape
	return removed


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


## Glatter, durchgehender Rand: vier Wände ohne Nischen, `EDGE_INSET` Meter vor dem Ende des Bodens, dazu ein sichtbarer Bauzaun.
## Die alten unsichtbaren Kästen (`Bounds`) liegen dahinter; der Boden endet bei `bounds`, zwischen Boden und Kästen klaffte eine Lücke,
## in die der Spieler fiel.
static func build_edge(world: Node, half: float) -> Node3D:
	var line := half - EDGE_INSET
	var root := Node3D.new()
	root.name = "Rand"
	var body := StaticBody3D.new()
	body.name = "RandWand"
	body.collision_layer = 1
	root.add_child(body)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/fence.gdshader")
	var reach := line + 0.6                      # die Wände überlappen an den Ecken: keine Spalte, keine Nische
	for side in 4:
		var dir := Vector3.ZERO
		match side:
			0: dir = Vector3(1, 0, 0)
			1: dir = Vector3(-1, 0, 0)
			2: dir = Vector3(0, 0, 1)
			_: dir = Vector3(0, 0, -1)
		var along_x := dir.z != 0.0
		var size := Vector3(2.0 * reach, 12.0, 0.6) if along_x else Vector3(0.6, 12.0, 2.0 * reach)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position = dir * (line + 0.3) + Vector3(0, 5.0, 0)
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.0 * line + 0.6, 2.6, 0.06) if along_x else Vector3(0.06, 2.6, 2.0 * line + 0.6)
		mi.mesh = bm
		mi.material_override = mat
		mi.position = dir * (line - 0.03) + Vector3(0, 1.3, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	world.add_child(root)
	return root

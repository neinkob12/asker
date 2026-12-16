class_name Greenery
extends RefCounted
## Grün im Kiez, im Code erzeugt (Low Poly, flächige Facetten): Grasbüschel, Büsche, Hecken und Efeu aus
## data/placement.json (Listen `tufts` und `bushes`), dazu Baumscheiben mit Einfassung für die Straßenbäume.
## Je Form und Ton ein MultiMesh, so bleiben es wenige Draw Calls.

const CURB := 0.14
## Töne des Grüns (Grasbüschel, Büsche, Efeu), gedämpft wie der Rest der Szene.
const TONES := [Color(0.30, 0.48, 0.16), Color(0.40, 0.56, 0.20), Color(0.20, 0.34, 0.14)]
const PIT_SOIL := Color(0.09, 0.075, 0.06)
const RING_STONE := Color(0.33, 0.31, 0.28)


static func build(parent: Node3D, placement: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Gruen"
	parent.add_child(root)
	_tufts(root, placement.get("tufts", []))
	_bushes(root, placement.get("bushes", []))
	_pits(root, placement.get("trees", []))


static func _material(color_tint: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(color_tint, color_tint, color_tint)
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _add(root: Node3D, node_name: String, mm: MultiMesh, mat: StandardMaterial3D, shadows: bool) -> void:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)


## Grasbüschel: [x, y, Drehung, Größe, Ton]
static func _tufts(root: Node3D, items: Array) -> void:
	for tone in TONES.size():
		var list: Array = items.filter(func(it): return int(it[4]) == tone)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _tuft_mesh(tone)
		mm.instance_count = list.size()
		for i in list.size():
			var it: Array = list[i]
			var s: float = it[3]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, it[2]).scaled(Vector3(s, s, s)),
					Vector3(it[0], CURB, -it[1])))
		_add(root, "Grasbueschel%d" % tone, mm, _material(), false)


## Büsche und Hecken, Efeu: [x, y, Drehung, sx, sy, sz, Ton]. Die Form sitzt halb im Boden.
static func _bushes(root: Node3D, items: Array) -> void:
	for tone in TONES.size():
		var list: Array = items.filter(func(it): return int(it[6]) == tone)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _bush_mesh(tone)
		mm.instance_count = list.size()
		for i in list.size():
			var it: Array = list[i]
			var size := Vector3(it[3], it[4], it[5])
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, it[2]).scaled(size),
					Vector3(it[0], CURB + 0.42 * size.y, -it[1])))
		_add(root, "Buesche%d" % tone, mm, _material(), true)


## Baumscheibe: dunkle Erde und ein niedriger Einfassungsring aus Stein, je Straßenbaum.
static func _pits(root: Node3D, trees: Array) -> void:
	var soil := MultiMesh.new()
	soil.transform_format = MultiMesh.TRANSFORM_3D
	soil.mesh = _disc_mesh(0.9, 0.02)
	soil.instance_count = trees.size()
	var ring := MultiMesh.new()
	ring.transform_format = MultiMesh.TRANSFORM_3D
	ring.mesh = _ring_mesh(0.9, 1.22, 0.09)
	ring.instance_count = trees.size()
	for i in trees.size():
		var t: Dictionary = trees[i]
		var origin := Vector3(t["x"], CURB, -t["y"])
		soil.set_instance_transform(i, Transform3D(Basis.IDENTITY, origin + Vector3(0, 0.005, 0)))
		ring.set_instance_transform(i, Transform3D(Basis.IDENTITY, origin))
	_add(root, "Baumerde", soil, _material_color(PIT_SOIL), false)
	_add(root, "Baumeinfassung", ring, _material_color(RING_STONE), true)


static func _material_color(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Ein Grasbüschel aus fünf schmalen, verdrehten Klingen. Die Farbe je Klinge: unten dunkel, oben hell.
static func _tuft_mesh(tone: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + tone
	var base: Color = TONES[tone]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for _b in 5:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.07)
		var root_p := Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		var h := rng.randf_range(0.18, 0.4)
		var lean := Vector3(cos(ang + 1.0) * 0.1, 0.0, sin(ang + 1.0) * 0.1)
		var side := Vector3(-sin(ang), 0.0, cos(ang)) * 0.025
		var tip := root_p + Vector3(0.0, h, 0.0) + lean
		var dark := base * 0.6
		var light := base * 1.2
		st.set_color(dark)
		st.add_vertex(root_p - side)
		st.set_color(dark)
		st.add_vertex(root_p + side)
		st.set_color(light)
		st.add_vertex(tip)
	st.generate_normals()
	return st.commit()


## Ein Busch: gestauchte Kugel aus Facetten, Ränder leicht verwürfelt, oben heller.
static func _bush_mesh(tone: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 200 + tone
	var base: Color = TONES[tone]
	var rings := 4
	var segs := 7
	var jitter: Array = []
	for r in rings + 1:
		var row: Array = []
		for s in segs:
			row.append(rng.randf_range(0.84, 1.12))
		jitter.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings:
		for s in segs:
			var a := _sphere_point(r, s, rings, segs, jitter)
			var b := _sphere_point(r, s + 1, rings, segs, jitter)
			var c := _sphere_point(r + 1, s, rings, segs, jitter)
			var d := _sphere_point(r + 1, s + 1, rings, segs, jitter)
			_facet(st, a, c, b, base, rng)
			_facet(st, b, c, d, base, rng)
	st.generate_normals()
	return st.commit()


static func _sphere_point(r: int, s: int, rings: int, segs: int, jitter: Array) -> Vector3:
	var phi := PI * float(r) / float(rings)
	var th := TAU * float(s) / float(segs) + (0.2 if r % 2 == 1 else 0.0)
	var p := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th)) * 0.5
	return p * jitter[r][s % segs]


## Ein Dreieck, dessen Normale nach außen zeigt (von der Mitte des Busches weg), mit Farbe nach Höhe.
static func _facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, base: Color, rng: RandomNumberGenerator) -> void:
	var centroid := (a + b + c) / 3.0
	if (b - a).cross(c - a).dot(centroid) < 0.0:
		var t := b
		b = c
		c = t
	var lift := clampf((centroid.y + 0.5) / 1.0, 0.0, 1.0)
	var col := base * (0.7 + 0.5 * lift) * rng.randf_range(0.9, 1.1)
	for v in [a, b, c]:
		st.set_color(col)
		st.add_vertex(v)


## Kreisscheibe in der Ebene (flach), für Erde unter dem Baum.
static func _disc_mesh(radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 16
	for k in n:
		var a0 := TAU * float(k) / n
		var a1 := TAU * float(k + 1) / n
		st.set_color(Color.WHITE)
		st.add_vertex(Vector3(0, height, 0))
		st.set_color(Color.WHITE)
		st.add_vertex(Vector3(cos(a0) * radius, height, sin(a0) * radius))
		st.set_color(Color.WHITE)
		st.add_vertex(Vector3(cos(a1) * radius, height, sin(a1) * radius))
	st.generate_normals()
	return st.commit()


## Ring aus Stein: Deckfläche zwischen zwei Radien und eine niedrige Außenwand.
static func _ring_mesh(r0: float, r1: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 20
	for k in n:
		var a0 := TAU * float(k) / n
		var a1 := TAU * float(k + 1) / n
		var i0 := Vector3(cos(a0) * r0, height, sin(a0) * r0)
		var i1 := Vector3(cos(a1) * r0, height, sin(a1) * r0)
		var o0 := Vector3(cos(a0) * r1, height, sin(a0) * r1)
		var o1 := Vector3(cos(a1) * r1, height, sin(a1) * r1)
		for v in [i0, o0, o1, i0, o1, i1]:
			st.set_color(Color.WHITE)
			st.add_vertex(v)
		var f0 := Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
		var f1 := Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
		for v in [o0, f0, f1, o0, f1, o1]:
			st.set_color(Color.WHITE)
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

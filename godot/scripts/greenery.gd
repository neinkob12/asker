class_name Greenery
extends RefCounted
## Grün im Kiez, im Code erzeugt (seit Auftrag 58 mit einzelnen Blättern und weichen Normalen): Grasbüschel, Büsche, Hecken und Efeu aus
## data/placement.json (Listen `tufts` und `bushes`), dazu Baumscheiben mit Einfassung für die Straßenbäume.
## Je Form und Ton ein MultiMesh, so bleiben es wenige Draw Calls.

const CURB := 0.14
## Töne des Grüns (Grasbüschel, Büsche, Efeu), gedämpft wie der Rest der Szene.
const TONES := [Color(0.30, 0.48, 0.16), Color(0.40, 0.56, 0.20), Color(0.20, 0.34, 0.14)]
const PIT_SOIL := Color(0.09, 0.075, 0.06)
const RING_STONE := Color(0.33, 0.31, 0.28)


## Je Zelle (`StreamBalance.CELL`) ein MultiMesh mit Sichtweite (Auftrag 55): Blickkegel und Reichweite schneiden ab, was fern ist,
## und der Streamer (`stream`, darf fehlen) schaltet ganze Zellen unsichtbar.
static var _stream: StreamCells


static func build(parent: Node3D, placement: Dictionary, stream: StreamCells = null) -> void:
	_stream = stream
	var root := Node3D.new()
	root.name = "Gruen"
	parent.add_child(root)
	_tufts(root, placement.get("tufts", []))
	_bushes(root, placement.get("bushes", []))
	_pits(root, placement.get("trees", []))
	_stream = null


## Teilt Einträge nach Zelle. `fx`/`fy` liefern Datenkoordinaten (x nach Osten, y nach Norden), die Zelle zählt in Godot-Lage (z = −y).
static func _by_cell(items: Array, get_xy: Callable) -> Dictionary:
	var out := {}
	for it in items:
		var xy: Vector2 = get_xy.call(it)
		var key := StreamCells.key_of(Vector3(xy.x, 0.0, -xy.y))
		if not out.has(key):
			out[key] = []
		(out[key] as Array).append(it)
	return out


static func _material(color_tint: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(color_tint, color_tint, color_tint)
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _add(root: Node3D, node_name: String, mm: MultiMesh, mat: Material, shadows: bool, range_end := 0.0, at_pos := Vector3.ZERO) -> void:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		mmi.visibility_range_end = range_end
		mmi.visibility_range_end_margin = StreamBalance.FADE_MARGIN
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(mmi)
	if _stream != null:
		_stream.add_visual(mmi, at_pos)


## Grasbüschel: [x, y, Drehung, Größe, Ton]
static func _tufts(root: Node3D, items: Array) -> void:
	for tone in TONES.size():
		var list: Array = items.filter(func(it): return int(it[4]) == tone)
		var mesh := _tuft_mesh(tone)
		var mat := _material()
		var cells := _by_cell(list, func(it): return Vector2(it[0], it[1]))
		for ck in cells:
			var cl: Array = cells[ck]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = cl.size()
			for i in cl.size():
				var it: Array = cl[i]
				var s: float = it[3]
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, it[2]).scaled(Vector3(s, s, s)),
						Vector3(it[0], CURB, -it[1])))
			var f: Array = cl[0]
			_add(root, "Grasbueschel%d_%d_%d" % [tone, ck.x, ck.y], mm, mat, false, StreamBalance.TUFT_RANGE, Vector3(f[0], CURB, -f[1]))


## Büsche und Hecken, Efeu: [x, y, Drehung, sx, sy, sz, Ton]. Die Form sitzt halb im Boden.
static func _bushes(root: Node3D, items: Array) -> void:
	for tone in TONES.size():
		var list: Array = items.filter(func(it): return int(it[6]) == tone)
		var mesh := _bush_mesh(tone)
		var mat := Mats.leaves()
		var cells := _by_cell(list, func(it): return Vector2(it[0], it[1]))
		for ck in cells:
			var cl: Array = cells[ck]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = cl.size()
			for i in cl.size():
				var it: Array = cl[i]
				var size := Vector3(it[3], it[4], it[5])
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, it[2]).scaled(size),
						Vector3(it[0], CURB + 0.42 * size.y, -it[1])))
			var f: Array = cl[0]
			_add(root, "Buesche%d_%d_%d" % [tone, ck.x, ck.y], mm, mat, true, StreamBalance.BUSH_RANGE, Vector3(f[0], CURB, -f[1]))


## Baumscheibe: dunkle Erde und ein niedriger Einfassungsring aus Stein, je Straßenbaum.
static func _pits(root: Node3D, trees: Array) -> void:
	var soil_mesh := _disc_mesh(0.9, 0.02)
	var ring_mesh := _ring_mesh(0.9, 1.22, 0.09)
	var soil_mat := _material_color(PIT_SOIL)
	var ring_mat := _material_color(RING_STONE)
	var cells := _by_cell(trees, func(t): return Vector2(t["x"], t["y"]))
	for ck in cells:
		var cl: Array = cells[ck]
		var soil := MultiMesh.new()
		soil.transform_format = MultiMesh.TRANSFORM_3D
		soil.mesh = soil_mesh
		soil.instance_count = cl.size()
		var ring := MultiMesh.new()
		ring.transform_format = MultiMesh.TRANSFORM_3D
		ring.mesh = ring_mesh
		ring.instance_count = cl.size()
		for i in cl.size():
			var t: Dictionary = cl[i]
			var origin := Vector3(t["x"], CURB, -t["y"])
			soil.set_instance_transform(i, Transform3D(Basis.IDENTITY, origin + Vector3(0, 0.005, 0)))
			ring.set_instance_transform(i, Transform3D(Basis.IDENTITY, origin))
		var f: Dictionary = cl[0]
		var at_pos := Vector3(f["x"], CURB, -f["y"])
		_add(root, "Baumerde_%d_%d" % [ck.x, ck.y], soil, soil_mat, false, StreamBalance.PIT_RANGE, at_pos)
		_add(root, "Baumeinfassung_%d_%d" % [ck.x, ck.y], ring, ring_mat, true, StreamBalance.PIT_RANGE, at_pos)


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
	for _b in 11:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.09)
		var root_p := Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		var h := rng.randf_range(0.16, 0.4)
		var lean := Vector3(cos(ang + 0.6), 0.0, sin(ang + 0.6)) * rng.randf_range(0.05, 0.16)
		var side := Vector3(-sin(ang), 0.0, cos(ang)) * 0.012
		var mid := root_p + Vector3(0.0, h * 0.6, 0.0) + lean * 0.35         # Knick: der Halm biegt sich
		var tip := root_p + Vector3(0.0, h, 0.0) + lean
		var dark := base * 0.6
		var half := base * rng.randf_range(0.85, 1.05)
		for v: Array in [[root_p - side, dark], [root_p + side, dark], [mid + side * 0.8, half], [root_p - side, dark], [mid + side * 0.8, half], [mid - side * 0.8, half],
				[mid - side * 0.8, half], [mid + side * 0.8, half], [tip, base * 1.2]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	st.generate_normals()
	return st.commit()


## Ein Busch: dunkler, weich schattierter Kern und darüber einzelne Blätter, oben heller. Die Normalen zeigen von der Mitte weg.
static func _bush_mesh(tone: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 200 + tone
	var base := (TONES[tone] as Color).srgb_to_linear()
	var rings := 7
	var segs := 12
	var jitter: Array = []
	for r in rings + 1:
		var row: Array = []
		for s in segs:
			row.append(rng.randf_range(0.86, 1.06))
		jitter.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings:
		for s in segs:
			var a := _sphere_point(r, s, rings, segs, jitter)
			var b := _sphere_point(r, s + 1, rings, segs, jitter)
			var c := _sphere_point(r + 1, s, rings, segs, jitter)
			var d := _sphere_point(r + 1, s + 1, rings, segs, jitter)
			for v: Vector3 in [a, c, b, b, c, d]:
				_leaf_vertex(st, v, v.normalized(), base * (0.8 + 0.5 * clampf(v.y + 0.5, 0.0, 1.0)))
	for k in 420:
		var n := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var p := n * rng.randf_range(0.42, 0.53)
		var side := n.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
		var along := (n.cross(side) * 0.8 + n * rng.randf_range(0.2, 0.9)).normalized()
		var size := rng.randf_range(0.07, 0.13)
		var tint := base * (0.9 + 0.8 * clampf(p.y + 0.5, 0.0, 1.0)) * rng.randf_range(0.75, 1.3)
		tint.a = 0.0                      # einzelnes Blatt, ohne gemaltes Laub (leaf.gdshader)
		var from := p - along * size * 0.5
		var tip := p + along * size * 0.7
		var mid := p + n * size * 0.12
		for v: Vector3 in [from, mid + side * size * 0.36, tip, from, tip, mid - side * size * 0.36]:
			_leaf_vertex(st, v, n, tint)
	return st.commit()


static func _leaf_vertex(st: SurfaceTool, at: Vector3, n: Vector3, c: Color) -> void:
	st.set_color(c)
	st.set_normal(n)
	st.add_vertex(at)


static func _sphere_point(r: int, s: int, rings: int, segs: int, jitter: Array) -> Vector3:
	var phi := PI * float(r) / float(rings)
	var th := TAU * float(s % segs) / float(segs)
	var p := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th)) * 0.45
	return p * float(jitter[r][0 if r == 0 or r == rings else s % segs])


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

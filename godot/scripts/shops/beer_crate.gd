class_name BeerCrate
extends RefCounted
## Getränkekasten aus dem Code (Auftrag 56): dünne Wände mit Griffmulden an den Schmalseiten, Gefache, zwanzig Flaschen mit Kronkorken,
## auf den Längsseiten ein Etikett einer erfundenen Brauerei. Außen 0,4 × 0,3 × 0,3 m, Ursprung am Boden; ein Material, ein Draw Call.

const SIZE := Vector3(0.4, 0.3, 0.3)
const WALL := 0.014
const RED := Color(0.62, 0.13, 0.1)
const RED_DARK := Color(0.4, 0.08, 0.07)
const CREAM := Color(0.93, 0.88, 0.74)
const GLASS := Color(0.42, 0.23, 0.09)
const GLASS_LIGHT := Color(0.56, 0.33, 0.13)
const CAPS := [Color(0.86, 0.72, 0.3), Color(0.8, 0.8, 0.78)]
const BRAND := "Büdchenbräu"             # erfunden

const SIDES := 9

static var _mesh: ArrayMesh


static func mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := SIZE.x * 0.5
	var hz := SIZE.z * 0.5
	var top := 0.285
	_box(st, Vector3(0, 0.0075, 0), Vector3(SIZE.x, 0.015, SIZE.z), RED_DARK)
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(0, top * 0.5, s * (hz - WALL * 0.5)), Vector3(SIZE.x, top, WALL), RED)
		# Schmalseite: unten geschlossen, oben links und rechts vom Griffloch, darüber die Griffleiste
		var x := s * (hx - WALL * 0.5)
		_box(st, Vector3(x, 0.0975, 0), Vector3(WALL, 0.195, SIZE.z), RED)
		for t: float in [-1.0, 1.0]:
			_box(st, Vector3(x, 0.22, t * 0.105), Vector3(WALL, 0.05, 0.09), RED)
		_box(st, Vector3(x, 0.265, 0), Vector3(WALL + 0.012, 0.04, SIZE.z), RED)
		_box(st, Vector3(s * (hx + 0.001), 0.1, 0), Vector3(0.006, 0.02, SIZE.z - 0.03), RED_DARK)           # Rippe
		_box(st, Vector3(0, 0.275, s * (hz - 0.004)), Vector3(SIZE.x + 0.008, 0.022, 0.022), RED)          # Rand oben
		_box(st, Vector3(0, 0.02, s * (hz - 0.004)), Vector3(SIZE.x + 0.006, 0.03, 0.02), RED_DARK)
	for ix in 4:
		_box(st, Vector3(-0.114 + ix * 0.076, 0.1, 0), Vector3(0.005, 0.18, SIZE.z - 0.03), RED_DARK)
	for iz in 3:
		_box(st, Vector3(0, 0.1, -0.07 + iz * 0.07), Vector3(SIZE.x - 0.03, 0.18, 0.005), RED_DARK)
	for ix in 5:
		for iz in 4:
			var at := Vector3(-0.152 + ix * 0.076, 0, -0.105 + iz * 0.07)
			var cap: Color = CAPS[0 if (ix * 3 + iz * 5) % 7 > 0 else 1]
			_ring(st, at, 0.15, 0.19, 0.031, 0.026, GLASS)
			_ring(st, at, 0.19, 0.225, 0.026, 0.0125, GLASS_LIGHT)
			_ring(st, at, 0.225, 0.262, 0.0125, 0.012, GLASS)
			_ring(st, at, 0.262, 0.271, 0.017, 0.0155, cap)
			_ring(st, at, 0.271, 0.2715, 0.0155, 0.0, cap)
	for s: float in [-1.0, 1.0]:
		_label(st, Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), Vector3(0, 0.155, s * hz)))
	_mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = Mats.shader("prop")
	mat.set_shader_parameter("roughness", 0.5)
	_mesh.surface_set_material(0, mat)
	return _mesh


## Ovales Schild mit Rand und Schriftzug.
static func _label(st: SurfaceTool, xf: Transform3D) -> void:
	for ring: Array in [[0.165, 0.068, 0.0015, CREAM], [0.156, 0.06, 0.0025, RED_DARK], [0.151, 0.056, 0.0035, CREAM]]:
		var n := 16
		for k in n:
			var a := TAU * k / n
			var b := TAU * (k + 1) / n
			var z: float = ring[2]
			_tri(st, xf * Vector3(0, 0, z), xf * Vector3(cos(a) * float(ring[0]), sin(a) * float(ring[1]), z), xf * Vector3(cos(b) * float(ring[0]), sin(b) * float(ring[1]), z), ring[3])
	var text := TextMesh.new()
	text.text = BRAND
	text.font_size = 24
	text.pixel_size = 0.0017
	text.depth = 0.0
	text.curve_step = 6.0
	var arr := text.get_mesh_arrays()
	var wide := text.get_aabb().size.x
	var k := minf(0.25 / maxf(wide, 0.01), 1.0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: Variant = arr[Mesh.ARRAY_INDEX]
	var order: PackedInt32Array = idx if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty() else PackedInt32Array(range(v.size()))
	st.set_color(RED_DARK.srgb_to_linear())
	st.set_normal(xf.basis.z)
	for i in order:
		st.add_vertex(xf * (v[i] * Vector3(k, k, 0.0) + Vector3(0, 0.004, 0.0045)))
	for s: float in [-1.0, 1.0]:                 # Raute oben und unten
		var c := Vector3(0, s * 0.036, 0.0045)
		_tri(st, xf * (c + Vector3(-0.014, 0, 0)), xf * (c + Vector3(0.014, 0, 0)), xf * (c + Vector3(0, 0.009, 0)), RED)
		_tri(st, xf * (c + Vector3(0.014, 0, 0)), xf * (c + Vector3(-0.014, 0, 0)), xf * (c - Vector3(0, 0.009, 0)), RED)


static func _box(st: SurfaceTool, at: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var w := n.cross(u)
			_tri(st, at + (n - u - w) * h, at + (n + u - w) * h, at + (n + u + w) * h, col)
			_tri(st, at + (n - u - w) * h, at + (n + u + w) * h, at + (n - u + w) * h, col)


static func _ring(st: SurfaceTool, at: Vector3, y0: float, y1: float, r0: float, r1: float, col: Color) -> void:
	for k in SIDES:
		var a := TAU * k / SIDES
		var b := TAU * (k + 1) / SIDES
		var p := Vector3(sin(a), 0, cos(a))
		var q := Vector3(sin(b), 0, cos(b))
		var lo := at + Vector3(0, y0, 0)
		var hi := at + Vector3(0, y1, 0)
		var lean := Vector3(0, (r0 - r1) / maxf(y1 - y0, 0.0001), 0)
		var np := (p + lean).normalized()          # runde Flächen haben die Normale der Rundung, nicht die des Dreiecks (Auftrag 59)
		var nq := (q + lean).normalized()
		_tri(st, lo + p * r0, lo + q * r0, hi + q * r1, col, np, nq, nq)
		if r1 > 0.0:
			_tri(st, lo + p * r0, hi + q * r1, hi + p * r1, col, np, nq, np)


## Dreieck, von vorn gesehen gegen den Uhrzeigersinn (Godot will es andersherum).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, na := Vector3.ZERO, nb := Vector3.ZERO, nc := Vector3.ZERO) -> void:
	var flat_n := (b - a).cross(c - a).normalized()
	st.set_color(col.srgb_to_linear())
	st.set_normal(na if na != Vector3.ZERO else flat_n)
	st.add_vertex(a)
	st.set_normal(nc if nc != Vector3.ZERO else flat_n)
	st.add_vertex(c)
	st.set_normal(nb if nb != Vector3.ZERO else flat_n)
	st.add_vertex(b)

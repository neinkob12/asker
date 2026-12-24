class_name PanelBay
extends RefCounted
## Was man hinter einer offenen Tür, Haube oder Klappe sieht (Auftrag 67): Innenraum mit Sitzen und Armaturenbrett, Motorraum, Kofferraum. Aus
## Grundformen in den Maßen des Modells (`PanelCut`), je Modell und Raum ein Netz mit Farben an den Punkten, höchstens rund 900 Dreiecke.

const SEAT := Color(0.085, 0.085, 0.095)
const TRIM := Color(0.045, 0.045, 0.05)
const CARPET := Color(0.05, 0.05, 0.055)
const LINING := Color(0.30, 0.30, 0.29)
const STEEL := Color(0.24, 0.25, 0.27)
const IRON := Color(0.10, 0.10, 0.11)
const WOOD := Color(0.36, 0.27, 0.17)

static var _mat: StandardMaterial3D
static var _cache := {}

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.78
	return _mat


static func mesh(cut: PanelCut, bay: String) -> ArrayMesh:
	var key := cut.model + ":" + bay
	if not _cache.has(key):
		var b := PanelBay.new()
		b.call("_" + bay, cut)
		_cache[key] = b._commit()
	return _cache[key]


func _commit() -> ArrayMesh:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, material())
	return m


## Viereck a-b-c-d, das nach `to` zeigt.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, to: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot(to) < 0.0:
		n = -n
	else:                                       # Godot: vorn ist im Uhrzeigersinn
		var t := b
		b = d
		d = t
	for p: Vector3 in [a, b, c, a, c, d]:
		_v.append(p)
		_n.append(n)
		_c.append(col)


func _box(mid: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	var b := Basis.from_euler(rot)
	var h := size * 0.5
	for ax in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = s
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var w := Vector3.ZERO
			w[(ax + 2) % 3] = h[(ax + 2) % 3]
			var o := n * h[ax]
			_quad(mid + b * (o - u - w), mid + b * (o + u - w), mid + b * (o + u + w), mid + b * (o - u + w), b * n, col)


func _tube(a: Vector3, b: Vector3, r: float, col: Color, seg := 7) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := d.cross(u)
	for i in seg:
		var p := (u * cos(TAU * i / seg) + w * sin(TAU * i / seg)) * r
		var q := (u * cos(TAU * (i + 1) / seg) + w * sin(TAU * (i + 1) / seg)) * r
		_quad(a + p, a + q, b + q, b + p, p + q, col)
		_quad(b, b + p, b + q, b, d, col)
		_quad(a, a + p, a + q, a, -d, col)


## Größte Breite eines Teils in einem Höhenband (die Haut der Tür).
func _x_at(cut: PanelCut, y0: float, y1: float) -> float:
	var out := 0.0
	var body: ArrayMesh = CarModels.parts(cut.model)["body"]
	for s in body.get_surface_count():
		if body.surface_get_name(s) not in ["paint", "glass"]:
			continue
		var a := cut.panel_arrays(body.surface_get_name(s), CarDamage._source_arrays(body, s), "door_r")
		if a.is_empty():
			continue
		for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
			if v.y >= y0 and v.y <= y1 and (y0 > 0.7 or v.y < 0.7) and v.x < float(cut._spec["hw"]) * 0.99:
				out = maxf(out, v.x)
	return out


# ------------------------------------------------------------------------------------------------------ Innenraum

func _cabin(cut: PanelCut) -> void:
	var first: Dictionary = cut._doors[0]
	var last: Dictionary = first
	for d: Dictionary in cut._doors:
		if not bool(d["slide"]):
			last = d
	var low: float = first["low"]
	var z0: float = (first["front"] as PackedVector2Array)[0].x - 0.05
	var z1: float = (last["back"] as PackedVector2Array)[-1].x + 0.06
	var zb: float = (first["back"] as PackedVector2Array)[2].x                  # B-Säule
	var belt: float = cut._belt(zb)
	var top := (cut.kinds["door_r"]["box"] as AABB).end.y
	var x0 := maxf(_x_at(cut, low, low + 0.14), 0.5) - 0.012
	var x1 := maxf(_x_at(cut, belt - 0.10, belt + 0.03), 0.5) - 0.012
	var x2 := maxf(_x_at(cut, top - 0.10, top + 0.02), 0.35) - 0.012
	var y0 := low - 0.015
	var y2 := top + 0.035
	var sec := [Vector2(x0, y0), Vector2(x1, belt), Vector2(x2, y2)]
	# Windschutz- und Heckscheibe liegen schräg: oben ist der Raum kürzer
	var ends := [Vector2(z0, z1), Vector2(z0, z1), Vector2(z0 + 0.9, z1)]
	var roof_z := _glass_ends(cut, top)
	ends[2] = Vector2(roof_z.x - 0.02, minf(z1, roof_z.y + 0.05))
	for s: float in [-1.0, 1.0]:                                                # Seitenwände, nach innen
		for i in 2:
			var a: Vector2 = sec[i]
			var b: Vector2 = sec[i + 1]
			_quad(Vector3(s * a.x, a.y, ends[i].x), Vector3(s * a.x, a.y, ends[i].y), Vector3(s * b.x, b.y, ends[i + 1].y), Vector3(s * b.x, b.y, ends[i + 1].x), Vector3(-s, 0, 0), TRIM if i == 0 else Color(0.02, 0.025, 0.03))
	_quad(Vector3(-x0, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(-x0, y0, z1), Vector3.UP, CARPET)
	_quad(Vector3(-x2, y2, ends[2].x), Vector3(x2, y2, ends[2].x), Vector3(x2, y2, ends[2].y), Vector3(-x2, y2, ends[2].y), Vector3.DOWN, LINING)
	for k in 2:
		for i in 2:
			var a: Vector2 = sec[i]
			var b: Vector2 = sec[i + 1]
			var za: float = ends[i][k]
			var zb2: float = ends[i + 1][k]
			_quad(Vector3(-a.x, a.y, za), Vector3(a.x, a.y, za), Vector3(b.x, b.y, zb2), Vector3(-b.x, b.y, zb2), Vector3(0, -0.2, 1.0 - 2.0 * k), Color(0.03, 0.03, 0.035))
	# Armaturenbrett, Lenkrad, Mitteltunnel
	var dash := belt - 0.06
	_box(Vector3(0, dash - 0.09, z0 + 0.17), Vector3(x1 * 1.92, 0.20, 0.34), TRIM)
	_box(Vector3(0, dash - 0.26, z0 + 0.12), Vector3(x1 * 1.90, 0.18, 0.24), Color(0.035, 0.035, 0.04))
	_box(Vector3(0.02, dash + 0.015, z0 + 0.30), Vector3(0.26, 0.13, 0.03), Color(0.01, 0.012, 0.016))
	_box(Vector3(0, y0 + 0.16, z0 + 0.62), Vector3(0.20, 0.30, 0.9), TRIM)
	var hub := Vector3(-x1 * 0.46, dash - 0.02, z0 + 0.42)
	var tilt := Basis(Vector3.RIGHT, -0.42)
	for i in 12:
		var a := tilt * Vector3(cos(TAU * i / 12.0), sin(TAU * i / 12.0), 0) * 0.18
		var b := tilt * Vector3(cos(TAU * (i + 1) / 12.0), sin(TAU * (i + 1) / 12.0), 0) * 0.18
		_tube(hub + a, hub + b, 0.013, Color(0.03, 0.03, 0.035), 5)
	_box(hub, Vector3(0.30, 0.055, 0.03), IRON, Vector3(-0.42, 0, 0))
	_tube(hub, hub + tilt * Vector3(0, 0, -0.24), 0.028, IRON, 6)
	# Sitze
	var hip := y0 + 0.30
	for s: float in [-1.0, 1.0]:
		_seat(Vector3(s * x1 * 0.47, hip, zb - 0.36), 0.50, top)
	if z1 - zb > 0.55:                                                          # Rückbank
		var rz := z1 - 0.46
		_box(Vector3(0, hip - 0.05, rz), Vector3(x0 * 1.86, 0.20, 0.50), SEAT)
		_box(Vector3(0, hip + 0.25, z1 - 0.14), Vector3(x1 * 1.84, 0.56, 0.15), SEAT, Vector3(0.22, 0, 0))
		for x: float in [-0.5, 0.0, 0.5]:
			_box(Vector3(x * x1 * 1.1, minf(hip + 0.60, top - 0.09), z1 - 0.07), Vector3(0.24, 0.13, 0.08), SEAT)


## Vorderes und hinteres Ende der Seitenscheiben der Türen knapp unter dem Dach.
func _glass_ends(cut: PanelCut, top: float) -> Vector2:
	var out := Vector2(INF, -INF)
	var body: ArrayMesh = CarModels.parts(cut.model)["body"]
	for s in body.get_surface_count():
		if body.surface_get_name(s) != "glass":
			continue
		var arr := CarDamage._source_arrays(body, s)
		for kind: String in ["door_r", "door_rr"]:
			var a := cut.panel_arrays("glass", arr, kind)
			if a.is_empty():
				continue
			for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
				out.y = maxf(out.y, v.z)
				if v.y > top - 0.10:
					out.x = minf(out.x, v.z)
	return out


func _seat(at: Vector3, w: float, top: float) -> void:
	_box(at + Vector3(0, -0.14, 0.02), Vector3(w * 0.7, 0.16, 0.42), IRON)
	_box(at, Vector3(w, 0.13, 0.50), SEAT, Vector3(-0.07, 0, 0))
	for s: float in [-1.0, 1.0]:
		_box(at + Vector3(s * w * 0.46, 0.035, 0.0), Vector3(0.07, 0.13, 0.46), Color(0.065, 0.065, 0.075))
		_box(at + Vector3(s * w * 0.44, 0.33, 0.25), Vector3(0.07, 0.46, 0.12), Color(0.065, 0.065, 0.075), Vector3(0.24, 0, 0))
	_box(at + Vector3(0, 0.33, 0.28), Vector3(w * 0.86, 0.58, 0.11), SEAT, Vector3(0.24, 0, 0))
	var head := minf(at.y + 0.72, top - 0.08)
	_box(Vector3(at.x, head, at.z + 0.38), Vector3(0.25, 0.16, 0.09), SEAT, Vector3(0.15, 0, 0))


# ------------------------------------------------------------------------------------------------------ Motorraum

func _engine(cut: PanelCut) -> void:
	var h: Dictionary = cut._spec["hood"]
	var hinge := Vector2(float(h["hinge"][0]), float(h["hinge"][1]))
	var y_f := float(h["y"])
	var rim: Array = h["rim"]
	var z_f := float(rim[0][1]) + 0.03
	var floor_y := 0.30
	var high := func(z: float) -> float: return lerpf(y_f, hinge.x, clampf((z - z_f) / (hinge.y - z_f), 0.0, 1.0)) - 0.022
	var w := 0.0
	for s: float in [-1.0, 1.0]:                                                # Wände unter dem Kotflügel
		for i in range(2, rim.size() - 1):
			var a := Vector3(s * (float(rim[i][0]) + 0.035), 0, maxf(float(rim[i][1]), z_f))
			var b := Vector3(s * (float(rim[i + 1][0]) + 0.035), 0, float(rim[i + 1][1]))
			w = maxf(w, absf(b.x))
			_quad(Vector3(a.x, floor_y, a.z), Vector3(b.x, floor_y, b.z), Vector3(b.x, high.call(b.z), b.z), Vector3(a.x, high.call(a.z), a.z), Vector3(-s, 0, 0), Color(0.055, 0.055, 0.06))
	_quad(Vector3(-w, floor_y, z_f - 0.05), Vector3(w, floor_y, z_f - 0.05), Vector3(w, floor_y, hinge.y), Vector3(-w, floor_y, hinge.y), Vector3.UP, Color(0.02, 0.02, 0.022))
	_quad(Vector3(-w, floor_y, hinge.y), Vector3(w, floor_y, hinge.y), Vector3(w, hinge.x - 0.02, hinge.y), Vector3(-w, hinge.x - 0.02, hinge.y), Vector3(0, 0, -1), Color(0.07, 0.07, 0.075))
	var fw := float(rim[2][0]) + 0.03
	_quad(Vector3(-fw, floor_y, z_f), Vector3(fw, floor_y, z_f), Vector3(fw, y_f - 0.012, z_f), Vector3(-fw, y_f - 0.012, z_f), Vector3(0, 0, 1), Color(0.03, 0.03, 0.035))
	var len_z := hinge.y - z_f
	var mid := z_f + len_z * 0.52
	var up: float = high.call(mid) - 0.10
	_box(Vector3(0, y_f - 0.06, z_f + 0.10), Vector3(fw * 1.9, 0.07, 0.09), IRON)                       # Schlossträger
	_box(Vector3(0, (floor_y + y_f) * 0.5, z_f + 0.17), Vector3(fw * 1.6, y_f - floor_y - 0.12, 0.05), Color(0.05, 0.05, 0.055))       # Kühler
	_box(Vector3(0.02, (floor_y + up) * 0.5, mid), Vector3(0.52, up - floor_y, len_z * 0.42), STEEL)                 # Block
	_box(Vector3(0.02, up + 0.025, mid), Vector3(0.44, 0.06, len_z * 0.36), IRON)                                    # Abdeckung
	for i in 4:
		_box(Vector3(0.02, up + 0.06, mid + (i - 1.5) * len_z * 0.075), Vector3(0.34, 0.016, 0.028), Color(0.16, 0.16, 0.17))
	for s: float in [-1.0, 1.0]:                                                # Federbeindome
		var at := Vector3(s * (w - 0.17), 0, hinge.y - 0.30)
		var y: float = high.call(at.z) - 0.05
		_tube(Vector3(at.x, floor_y, at.z), Vector3(at.x, y - 0.03, at.z), 0.115, Color(0.075, 0.075, 0.08), 9)
		_tube(Vector3(at.x, y - 0.03, at.z), Vector3(at.x, y, at.z), 0.05, STEEL, 7)
	var by: float = high.call(z_f + 0.38) - 0.13
	_box(Vector3(w - 0.20, by, z_f + 0.40), Vector3(0.18, 0.18, 0.26), Color(0.02, 0.02, 0.025))                    # Batterie
	_box(Vector3(w - 0.20, by + 0.10, z_f + 0.32), Vector3(0.04, 0.03, 0.04), Color(0.45, 0.04, 0.03))
	_box(Vector3(-w + 0.24, by, z_f + 0.42), Vector3(0.26, 0.17, 0.30), Color(0.035, 0.035, 0.04))                  # Luftfilter
	_tube(Vector3(-w + 0.30, by + 0.02, z_f + 0.55), Vector3(-0.20, up, mid - 0.02), 0.045, Color(0.03, 0.03, 0.034))
	_tube(Vector3(0.18, up - 0.04, mid - len_z * 0.2), Vector3(0.30, y_f - 0.15, z_f + 0.19), 0.026, Color(0.025, 0.025, 0.03))
	_tube(Vector3(w - 0.26, high.call(hinge.y - 0.16) - 0.10, hinge.y - 0.12), Vector3(w - 0.26, high.call(hinge.y - 0.16) - 0.03, hinge.y - 0.12), 0.06, Color(0.5, 0.5, 0.46))


# ------------------------------------------------------------------------------------------------------ Kofferraum

func _boot(cut: PanelCut) -> void:
	var b: Dictionary = cut._spec["back"]
	var kind := String(b["kind"])
	var low := float(b["low"])
	var rear := (CarModels.parts(cut.model)["aabb"] as AABB).end.z - 0.075
	var x := 0.0
	for p: Array in b["face"]:
		x = maxf(x, float(p[0]))
	x += 0.03
	var g: Vector3 = cut._spec["glass_x"]
	var z0 := float(b["hinge"][1]) - 0.04
	var y1 := float(b["hinge"][0]) - 0.03
	var floor_y := low - 0.12
	var wall := CARPET
	if kind == "hatch":
		z0 = maxf(((cut._doors[-1]["back"] as PackedVector2Array)[-1]).x + 0.05, rear - 1.05)
		y1 = g.y + 0.02
		x = maxf(x, g.x + 0.05)
		floor_y = low - 0.02
	elif kind == "doors":
		z0 = -0.2
		y1 = g.y + 0.12
		floor_y = low - 0.01
		wall = WOOD
		x += 0.02
	var shelf := cut._belt(9.0) - 0.02
	for s: float in [-1.0, 1.0]:
		if kind == "hatch":                                      # unten gerade, oben mit den Scheiben nach innen
			_quad(Vector3(s * x, floor_y, z0), Vector3(s * x, floor_y, rear), Vector3(s * x, shelf, rear), Vector3(s * x, shelf, z0), Vector3(-s, 0, 0), wall)
			_quad(Vector3(s * x, shelf, z0), Vector3(s * x, shelf, rear), Vector3(s * (g.x + 0.04), y1, g.z + 0.1), Vector3(s * (g.x + 0.04), y1, z0), Vector3(-s, -0.2, 0), Color(0.03, 0.03, 0.035))
		else:
			_quad(Vector3(s * x, floor_y, z0), Vector3(s * x, floor_y, rear), Vector3(s * x, y1, rear), Vector3(s * x, y1, z0), Vector3(-s, 0, 0), wall)
	_quad(Vector3(-x, floor_y, z0), Vector3(x, floor_y, z0), Vector3(x, floor_y, rear), Vector3(-x, floor_y, rear), Vector3.UP, wall * 0.8)
	_quad(Vector3(-x, floor_y, z0), Vector3(x, floor_y, z0), Vector3(x, y1, z0), Vector3(-x, y1, z0), Vector3(0, 0, 1), Color(0.05, 0.05, 0.055))
	_quad(Vector3(-x, floor_y, rear), Vector3(x, floor_y, rear), Vector3(x, low, rear), Vector3(-x, low, rear), Vector3(0, 0, -1), TRIM)
	_quad(Vector3(-x, low, rear), Vector3(x, low, rear), Vector3(x, low - 0.004, rear + 0.075), Vector3(-x, low - 0.004, rear + 0.075), Vector3.UP, TRIM)      # Ladekante
	if kind != "lid":
		_quad(Vector3(-x, y1, z0), Vector3(x, y1, z0), Vector3(x, y1, rear), Vector3(-x, y1, rear), Vector3.DOWN, LINING * 0.6)
	# Was so drinliegt
	_box(Vector3(-x * 0.5, floor_y + 0.10, rear - 0.34), Vector3(0.36, 0.20, 0.26), Color(0.30, 0.22, 0.13), Vector3(0, 0.2, 0))       # Karton
	_box(Vector3(x * 0.45, floor_y + 0.07, rear - 0.28), Vector3(0.34, 0.14, 0.20), Color(0.32, 0.05, 0.04), Vector3(0, -0.3, 0))      # Verbandskasten
	_tube(Vector3(-0.1, floor_y + 0.02, rear - 0.12), Vector3(0.26, floor_y + 0.02, rear - 0.16), 0.014, STEEL, 6)                      # Radkreuz
	if kind == "doors":
		for w: Dictionary in CarModels.parts(cut.model)["wheels"]:                  # Radkästen
			if not bool(w["steer"]):
				var at: Vector3 = w["pos"]
				var r := float(w["radius"]) + 0.07
				_box(Vector3(signf(at.x) * (x - 0.13), (floor_y + at.y + r) * 0.5, at.z), Vector3(0.28, at.y + r - floor_y, r * 1.7), STEEL)
		for e: Array in [[-0.45, 0.6, 0.55, 0.5], [0.4, 0.9, 0.7, 0.6], [0.1, 0.25, 0.5, 0.8]]:
			_box(Vector3(e[0], floor_y + float(e[2]) * 0.5, e[1]), Vector3(0.6, e[2], e[3]), Color(0.34, 0.25, 0.15))

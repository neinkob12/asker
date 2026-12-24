class_name ContactShape
extends RefCounted
## Berührt ein Fahrzeug ein Ding wirklich (Auftrag 66, docs/kontakt.md)? Beide so, wie sie gezeichnet sind: das Fahrzeug als Umriss je
## Höhenband (`CarOutline`), das Ding als gewölbte Scheiben aus seinen Netzen, je bewegliches Teil für sich. Gerechnet wird der Weg eines
## ganzen Physikschritts am Stück: Auch bei 200 km/h rutscht nichts durch, und wer nicht berührt wird, bleibt in Ruhe. Ohne Autoloads.

const CUTS := [-0.05, 0.12, 0.3, 0.4, 0.5, 0.7, 0.82, 0.92, 0.96, 1.0, 1.04, 1.09, 1.15, 1.4, 1.8]
const RIDER_HALF := Vector3(0.23, 0.0, 0.3)        # Fahrer auf dem Sattel: halbe Breite und Tiefe …
const RIDER_FROM := 0.8                            # … von hier …
const RIDER_TO := 1.72                             # … bis hier

static var _things := {}


## Scheiben eines Dings: [{pts: PackedVector3Array (Raum des Dings), low, high}], dazu `r` (Umkreis um den Ursprung).
## `rider`: Es sitzt jemand darauf.
static func of(thing: Node3D, rider := false) -> Dictionary:
	var key := _key(thing)
	if rider:
		key += "|fahrer"
	if _things.has(key):
		return _things[key]
	var slabs: Array = thing.get_meta("contact_slabs", [])       # wer seine Form kennt, spart das Zerlegen der Netze
	var model: Node3D = thing.get("model") if thing is TwoWheeler else ((thing as FallenBike).two.model if thing is FallenBike else null)
	if not slabs.is_empty():
		pass
	elif model != null:
		for part: Array in _bike_parts(model):
			slabs.append_array(_slabs(part))
	else:
		var tris := PackedVector3Array()
		for ch in thing.get_children():
			var mi := ch as MeshInstance3D
			if mi != null and mi.mesh != null:
				tris.append_array(mi.transform * CarOutline.triangles(mi.mesh))
		if tris.is_empty():
			tris = _box(0.3)
		slabs = _slabs(tris)
	if rider:
		var h := PackedVector3Array()
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				for y: float in [RIDER_FROM, RIDER_TO]:
					h.append(Vector3(RIDER_HALF.x * sx, y, 0.1 + RIDER_HALF.z * sz))
		slabs.append(h)
	var r := 0.0
	for s: PackedVector3Array in slabs:
		for v in s:
			r = maxf(r, v.length())
	_things[key] = {"slabs": slabs, "r": r}
	return _things[key]


## Gleiche Dinge teilen sich eine Form. Ein Wrack behält die des heilen Rads: Es liegt schon und wird nur noch geschoben.
static func _key(thing: Node3D) -> String:
	if thing.has_meta("contact_key"):
		return thing.get_meta("contact_key")
	var two: TwoWheeler = thing if thing is TwoWheeler else ((thing as FallenBike).two if thing is FallenBike else null)
	if two != null:
		return "zweirad|%s|%s" % [two.kind, str(two.get("look"))]
	for ch in thing.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null:
			return "ding|%d|%.2v" % [(ch as MeshInstance3D).mesh.get_instance_id(), (ch as MeshInstance3D).scale]
	return "ding|leer"


## Gabel mit Vorderrad und der Rest getrennt: Sonst zählte der leere Winkel zwischen Lenker und Hinterrad als Blech.
static func _bike_parts(model: Node3D) -> Array:
	var front := PackedVector3Array()
	var rest := PackedVector3Array()
	var back := model.global_transform.affine_inverse() if model.is_inside_tree() else Transform3D.IDENTITY
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.visible or mi.skin != null or mi.has_meta("rider"):
			continue
		var at := model.transform * (back * mi.global_transform if model.is_inside_tree() else _up_to(mi, model))
		var n := String(mi.name)
		if n.begins_with("Fork") or n.begins_with("WheelF"):
			front.append_array(at * CarOutline.triangles(mi.mesh))
		elif n.begins_with("Frame") or n.begins_with("Wheel") or n.begins_with("Crank") or n.begins_with("Stand"):
			rest.append_array(at * CarOutline.triangles(mi.mesh))
	var out: Array = []
	for p: PackedVector3Array in [front, rest]:
		if not p.is_empty():
			out.append(p)
	return out


static func _up_to(n: Node3D, top: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != null and n != top:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


static func _box(h: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for y: float in [0.0, h]:
		for p: Vector2 in [Vector2(-0.15, -0.15), Vector2(0.15, -0.15), Vector2(0.15, 0.15), Vector2(-0.15, -0.15), Vector2(0.15, 0.15), Vector2(-0.15, 0.15)]:
			out.append(Vector3(p.x, y, p.y))
	return out


static func _slabs(tris: PackedVector3Array) -> Array:
	var low := INF
	var high := -INF
	for v in tris:
		low = minf(low, v.y)
		high = maxf(high, v.y)
	var cuts := PackedFloat32Array([minf(low, 0.0) - 0.01])
	for c: float in CUTS:
		if c > cuts[0] + 0.05 and c < high - 0.04:
			cuts.append(c)
	cuts.append(high + 0.001)
	var out: Array = []
	for b: Dictionary in ShapeBands.of_triangles(tris, cuts):
		var h := ShapeBands.simplify(b["hull"], 0.006, 9)
		var pts := PackedVector3Array()
		for y: float in [maxf(b["y0"], low), minf(b["y1"], high)]:
			for v in h:
				pts.append(Vector3(v.x, y, v.y))
		out.append(pts)
	return out


## Berührt das Fahrzeug `model` das Ding irgendwo auf dem Weg dieses Schritts? `from`/`to`: Lage des Fahrzeugs am Anfang und Ende,
## `at`/`then`: Lage des Dings. Ergebnis leer oder {point (Welt), normal (Welt, vom Wagen weg), depth, local (im Raum des Wagens)}.
static func touch(model: String, from: Transform3D, to: Transform3D, thing: Dictionary, at: Transform3D, then: Transform3D) -> Dictionary:
	return touch_bands(CarOutline.bands(model), CarOutline.size_of(model), from, to, thing, at, then)


## Zweirad samt Fahrer als Treffender: ein schmaler Kasten, so lang wie das Rad.
static func touch_bike(half_length: float, from: Transform3D, to: Transform3D, thing: Dictionary, at: Transform3D, then: Transform3D) -> Dictionary:
	var bands: Array = []
	for b: Array in [[0.05, 0.7, 0.1], [0.7, RIDER_TO, 0.24]]:           # Räder, Lenker mit Fahrer
		var w: float = b[2]
		var l := half_length if b[0] < 0.5 else half_length * 0.55
		bands.append({"y0": b[0], "y1": b[1], "hull": PackedVector2Array([Vector2(-w, -l), Vector2(w, -l), Vector2(w, l), Vector2(-w, l)])})
	return touch_bands(bands, Vector3(0.5, RIDER_TO, half_length * 2.0), from, to, thing, at, then)


static func touch_bands(bands: Array, size: Vector3, from: Transform3D, to: Transform3D, thing: Dictionary, at: Transform3D, then: Transform3D) -> Dictionary:
	if bands.is_empty():
		return {}
	var a := from.affine_inverse() * at
	var b := to.affine_inverse() * then
	# grob: Umkreis gegen den Kasten des Wagens
	var r: float = thing["r"]
	if minf(absf(a.origin.x), absf(b.origin.x)) > size.x * 0.5 + r and a.origin.x * b.origin.x > 0.0:
		return {}
	if minf(absf(a.origin.z), absf(b.origin.z)) > size.z * 0.5 + r and a.origin.z * b.origin.z > 0.0:
		return {}
	var still := a.is_equal_approx(b)
	var best := {}
	for s: PackedVector3Array in thing["slabs"]:
		var p := a * s
		var q := p if still else b * s
		var low := INF
		var high := -INF
		var flat := PackedVector2Array()
		flat.resize(p.size() * (1 if still else 2))
		for i in p.size():
			low = minf(low, minf(p[i].y, q[i].y))
			high = maxf(high, maxf(p[i].y, q[i].y))
			flat[i] = Vector2(p[i].x, p[i].z)
			if not still:
				flat[p.size() + i] = Vector2(q[i].x, q[i].z)
		var swept := Geometry2D.convex_hull(flat)
		for band: Dictionary in bands:
			if band["y1"] < low + 0.004 or band["y0"] > high - 0.004:        # nur aneinandergrenzende Bänder zählen nicht
				continue
			var cut := Geometry2D.intersect_polygons(band["hull"], swept)
			if cut.is_empty():
				continue
			var sep := ShapeBands.separation(band["hull"], ShapeBands.hull(swept))
			var depth := -float(sep[0])
			if best.is_empty() or depth > best["depth"]:
				var mid := ShapeBands.center(cut[0])
				var y := clampf((low + high) * 0.5, band["y0"], band["y1"])
				best = {"depth": depth, "local": Vector3(mid.x, y, mid.y), "n": sep[1]}
	if best.is_empty():
		return {}
	var n: Vector2 = best["n"]
	best["point"] = from * (best["local"] as Vector3)
	best["normal"] = (from.basis * Vector3(n.x, 0, n.y)).normalized()
	return best


## Trifft ein Pfosten (Kreis mit Radius `r`, im Raum des Wagens von `p0` nach `p1` unterwegs) den Umriss? Gibt den Abstand zum Blech zurück, ≤ 0 = Treffer.
static func post_gap(hull: PackedVector2Array, p0: Vector2, p1: Vector2, r: float) -> float:
	if Geometry2D.is_point_in_polygon(p0, hull) or Geometry2D.is_point_in_polygon(p1, hull):
		return -r
	var best := INF
	for i in hull.size():
		var q := Geometry2D.get_closest_points_between_segments(hull[i], hull[(i + 1) % hull.size()], p0, p1)
		best = minf(best, q[0].distance_to(q[1]))
	return best - r


## Lage eines Körpers nach einem Schritt mit seinem Tempo.
static func ahead(b: Node3D, delta: float) -> Transform3D:
	var v: Vector3 = b.get("linear_velocity") if b.get("linear_velocity") != null else Vector3.ZERO
	var w: Vector3 = b.get("angular_velocity") if b.get("angular_velocity") != null else Vector3.ZERO
	return moved(b.global_transform, v, w, delta)


static func moved(t: Transform3D, v: Vector3, w: Vector3, delta: float) -> Transform3D:
	var turn := w.length() * delta
	var basis := Basis(w.normalized(), turn) * t.basis if turn > 0.0001 else t.basis
	return Transform3D(basis, t.origin + v * delta)

class_name CarOutline
extends RefCounted
## Trefferfläche der Fahrzeuge aus dem gezeichneten Blech (Auftrag 66, docs/kontakt.md): runde Ecken, in jeder Höhe so breit wie im Bild,
## Spiegel zählen nicht. Die Umrisse stehen fertig in `data/car_outlines.json` (gebaut von `tools/build_outlines.gd`, nach jeder Änderung an
## einem Fahrzeugmodell). Fehlt ein Modell dort, wird es einmal aus dem Netz gerechnet. Ohne Autoloads.

const FILE := "res://data/car_outlines.json"
## Grenzen der Höhenbänder (m)
const CUTS := [0.12, 0.3, 0.4, 0.5, 0.7, 0.82, 0.92, 0.96, 1.0, 1.04, 1.09, 1.15, 1.25, 1.4, 1.7, 2.1, 2.6, 3.4]
const BELT := 0.92                      # Oberkante des Rumpfs in der Physik
const FLOOR := 0.3                      # Unterkante: darunter rollen die Räder über Bordsteine

static var _data := {}
static var _bands := {}
static var _shapes := {}
static var _loaded := false


## [{y0, y1, hull}] in Metern im Raum des Modells (vorn = −Z), leer, wenn es das Modell nicht gibt.
static func bands(model: String) -> Array:
	if _bands.has(model):
		return _bands[model]
	if not _loaded:
		_loaded = true
		if FileAccess.file_exists(FILE):
			_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var out: Array = []
	if _data.has(model):
		for e: Array in _data[model]["bands"]:
			var h := PackedVector2Array()
			for i in range(2, e.size(), 2):
				h.append(Vector2(e[i], e[i + 1]))
			out.append({"y0": float(e[0]), "y1": float(e[1]), "hull": h})
	else:
		var mesh := mesh_of(model)
		if mesh != null:
			push_warning("Umriss von „%s“ fehlt in %s: tools/build_outlines.gd laufen lassen" % [model, FILE])
			out = measure(mesh)
	_bands[model] = out
	return out


static func baked(model: String) -> bool:
	bands(model)
	return _data.has(model)


## Kennzahl eines Netzes: Passt sie nicht mehr zur Datei, ist das Modell neuer als sein Umriss (`check_contacts`).
static func key_of(mesh: Mesh) -> String:
	var n := 0
	for s in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var b := mesh.get_aabb()
	return "%d %.3f %.3f %.3f" % [n, b.size.x, b.size.y, b.size.z]


static func baked_key(model: String) -> String:
	bands(model)
	return String(_data[model]["key"]) if _data.has(model) else ""


static func mesh_of(model: String) -> Mesh:
	if CarModels.NAMES.has(model) or model == "bus_solo" or model != "" and ResourceLoader.exists("res://assets/vehicles/%s.glb" % model):      # Dienstwagen (Auftrag 69)
		return CarModels.merged(model)
	return null


## Umriss eines Netzes, ohne Spiegel.
static func measure(mesh: Mesh) -> Array:
	var out := ShapeBands.of_triangles(without_mirrors(mesh), PackedFloat32Array(CUTS))
	for b: Dictionary in out:
		b["hull"] = ShapeBands.simplify(b["hull"], 0.004, 28)
	return out


static func triangles(mesh: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if a[Mesh.ARRAY_INDEX] == null:
			out.append_array(v)
			continue
		for i: int in a[Mesh.ARRAY_INDEX]:
			out.append(v[i])
	return out


## Dreiecke der Karosserie ohne alles, was wie ein Spiegel seitlich absteht: ein eigenes kleines Stück, das über die Flanke hinausragt.
static func without_mirrors(mesh: Mesh) -> PackedVector3Array:
	var tris := triangles(mesh)
	var box := AABB(tris[0], Vector3.ZERO)
	for v in tris:
		box = box.expand(v)
	# zusammenhängende Stücke über gemeinsame Ecken
	var ids := {}
	var parent := PackedInt32Array()
	var corner := PackedInt32Array()
	corner.resize(tris.size())
	for i in tris.size():
		var key := Vector3i((tris[i] * 2000.0).round())
		if not ids.has(key):
			ids[key] = parent.size()
			parent.append(parent.size())
		corner[i] = ids[key]
	for t in range(0, tris.size(), 3):
		var r := _root(parent, corner[t])
		parent[_root(parent, corner[t + 1])] = r
		parent[_root(parent, corner[t + 2])] = r
	var boxes := {}
	for i in tris.size():
		var r := _root(parent, corner[i])
		boxes[r] = (boxes[r] as AABB).expand(tris[i]) if boxes.has(r) else AABB(tris[i], Vector3.ZERO)
	# Breite der Flanke: das Größte, was nicht klein und abstehend ist
	var side := 0.0
	for r: int in boxes:
		var b: AABB = boxes[r]
		if b.get_longest_axis_size() > 0.7:
			side = maxf(side, maxf(absf(b.position.x), absf(b.end.x)))
	if side < box.size.x * 0.3:
		side = box.size.x * 0.5
	var out := PackedVector3Array()
	for t in range(0, tris.size(), 3):
		var b: AABB = boxes[_root(parent, corner[t])]
		var inner := minf(absf(b.position.x), absf(b.end.x))
		var reach := maxf(absf(b.position.x), absf(b.end.x))
		if b.get_longest_axis_size() < 0.75 and b.position.y > 0.6 and b.position.x * b.end.x > 0.0 and reach > side - 0.02 and inner > side * 0.6 and b.get_center().z < 0.0:
			continue
		out.append(tris[t])
		out.append(tris[t + 1])
		out.append(tris[t + 2])
	return out


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


## Umriss über mehrere Bänder zusammen (Draufsicht).
static func hull(model: String, y0 := 0.0, y1 := 99.0) -> PackedVector2Array:
	var p := PackedVector2Array()
	for b: Dictionary in bands(model):
		if b["y1"] > y0 + 0.001 and b["y0"] < y1 - 0.001:
			p.append_array(b["hull"])
	return ShapeBands.hull(p)


## Kasten der Karosserie ohne Spiegel.
static func size_of(model: String) -> Vector3:
	var h := hull(model)
	if h.is_empty():
		return Vector3.ZERO
	var r := Rect2(h[0], Vector2.ZERO)
	for v in h:
		r = r.expand(v)
	return Vector3(maxf(absf(r.position.x), absf(r.end.x)) * 2.0, float(bands(model)[-1]["y1"]), r.size.y)


## Körper für die Physik: Rumpf und Aufbau, zwei gewölbte Klötze mit der Form des Blechs. `roof`: Oberkante des Aufbaus.
static func shapes(model: String, roof: float) -> Array:
	var key := "%s|%.2f" % [model, roof]
	if not _shapes.has(key):
		var out: Array = []
		var low := ShapeBands.simplify(hull(model, FLOOR, BELT), 0.01, 16)
		if low.size() >= 3:
			out.append(_prism([[low, FLOOR], [low, BELT]]))
		var rows: Array = []
		for b: Dictionary in bands(model):
			if b["y0"] >= BELT - 0.01 and b["y0"] < roof - 0.02:
				var h := ShapeBands.simplify(b["hull"], 0.015, 10)
				rows.append([h, b["y0"]])
				if b["y1"] >= roof - 0.02:
					rows.append([h, roof])
		if rows.size() == 1:
			rows.append([rows[0][0], roof])
		if rows.size() >= 2:
			out.append(_prism(rows))
		_shapes[key] = out
	return _shapes[key]


## Nur der Rumpf, oben glatt auf der Höhe `top` (Haube und Dach kommen beim Klettern als eigene Kästen dazu, `CarProfile`).
static func trunk(model: String, top: float) -> ConvexPolygonShape3D:
	var key := "%s|rumpf|%.2f" % [model, top]
	if not _shapes.has(key):
		var low := ShapeBands.simplify(hull(model, FLOOR, BELT), 0.01, 16)
		_shapes[key] = [_prism([[low, 0.18], [low, top]])] if low.size() >= 3 else [null]
	return _shapes[key][0]


## Dasselbe in einem Stück, für geparkte Autos (je Modell geteilt): unten der Rumpf, oben der Aufbau.
static func whole(model: String, roof: float) -> ConvexPolygonShape3D:
	var key := "%s|ganz|%.2f" % [model, roof]
	if not _shapes.has(key):
		var low := ShapeBands.simplify(hull(model, FLOOR, BELT), 0.01, 16)
		var top := ShapeBands.simplify(hull(model, minf(BELT + 0.25, roof - 0.1), roof), 0.02, 10)
		_shapes[key] = [_prism([[low, 0.12], [low, BELT], [top, roof]])]
	return _shapes[key][0]


static func _prism(rows: Array) -> ConvexPolygonShape3D:
	var pts := PackedVector3Array()
	for r: Array in rows:
		for v: Vector2 in r[0]:
			pts.append(Vector3(v.x, r[1], v.y))
	var s := ConvexPolygonShape3D.new()
	s.points = pts
	return s

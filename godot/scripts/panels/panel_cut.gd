class_name PanelCut
extends RefCounted
## Türen, Haube und Heckklappe eines Automodells (Auftrag 67, docs/details-autos.md). Die Modelle sind aus einem Stück, aber ihre Fugen sind echte
## Kanten im Netz: Welche Dreiecke zu welchem Teil gehören, entscheiden die Fugen aus `data/car_panels.json` (`tools/build_car_panels.py`). Je Modell
## einmal gerechnet, beim Laden im Hintergrund (`warm`). Dazu Scharniere und die Hohlräume dahinter (`PanelBay`).
##
## Teile: "door_l", "door_r" (vorn), "door_rl", "door_rr" (hinten), "hood", "trunk" (Deckel oder Heckklappe), "back_l", "back_r" (Hecktüren).

const FILE := "res://data/car_panels.json"
const DOORS := ["door_l", "door_r", "door_rl", "door_rr"]
const GAP := 0.014                       # m zwischen Blech und Verkleidung

static var _data := {}
static var _cache := {}
static var _task := -1
static var _todo: Array = []

var model := ""
var kinds := {}                          # Teil -> {hinge, axis (Vector3, mit Vorzeichen: positiv = auf), mid, max, box}
var bays := {}                           # Teil -> "cabin", "engine", "boot"
var _picks := {}                         # "<Fläche>:<Teil>" -> [benutzte Punkte, Dreiecke darauf]
var _rest := {}                          # Fläche -> {Teil: PackedInt32Array}; Dreiecke im Original, "" = Karosserie
var _spec := {}
var _doors: Array = []


static func has(name: String) -> bool:
	_read()
	return _data.has(name)


static func _read() -> void:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		_data = parsed if parsed is Dictionary else {"-": {}}


static func of(name: String) -> PanelCut:
	if not has(name):
		return null
	if _task >= 0 and not _cache.has(name):
		PoolWait.done(_task)
		_task = -1
	if not _cache.has(name):
		var c := PanelCut.new()
		c._build(name, _surfaces_of(name))
		_cache[name] = c
	return _cache[name]


## Alle Modelle im Hintergrund vorbereiten (sonst rechnet der erste Unfall je Modell rund 60 ms).
static func warm() -> void:
	_read()
	if _task >= 0:
		return
	_todo.clear()
	for name: String in _data:
		if not _cache.has(name) and CarModels.SPECS.has(name):
			_todo.append([name, _surfaces_of(name)])
	if _todo.is_empty():
		return
	_task = WorkerThreadPool.add_task(func() -> void:
		var got := {}
		for e: Array in _todo:
			var c := PanelCut.new()
			c._build(e[0], e[1])
			got[e[0]] = c
		for name: String in got:
			_cache[name] = got[name], false, "Autotüren schneiden")


## Mitte der Vordertür entlang des Wagens, ohne das Modell zu zerschneiden.
static func door_mid(name: String, otherwise: float) -> float:
	_read()
	if not _data.has(name):
		return otherwise
	var d: Dictionary = _data[name]["doors"][0]
	return (float(d["front"][0][0]) + float(d["back"][0][0])) * 0.5


static func _surfaces_of(name: String) -> Array:
	var body: ArrayMesh = CarModels.parts(name)["body"]
	var out: Array = []
	for s in body.get_surface_count():
		var a := CarDamage._source_arrays(body, s)
		out.append([body.surface_get_name(s), a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_INDEX]])
	return out


# ------------------------------------------------------------------------------------------------------ Zuordnen

func _build(name: String, surfaces: Array) -> void:
	model = name
	_spec = _data[name]
	for d: Dictionary in _spec["doors"]:
		_doors.append({"front": _line(d["front"]), "back": _line(d["back"]), "low": float(d["low"]), "slide": bool(d["slide"]), "window": Vector2(d["window"][0], d["window"][1])})
	var hw := 0.0
	var rear := 0.0
	for e: Array in surfaces:
		for v: Vector3 in e[1]:
			hw = maxf(hw, absf(v.x))
			rear = maxf(rear, v.z)
	_spec["rear"] = rear
	_spec["hw"] = hw
	_spec["glass_x"] = _rear_glass(surfaces)
	var boxes := {}
	for e: Array in surfaces:
		var vs: PackedVector3Array = e[1]
		var ns: PackedVector3Array = e[2]
		var idx: PackedInt32Array = e[3]
		var by := {}
		for t in range(0, idx.size(), 3):
			var c := (vs[idx[t]] + vs[idx[t + 1]] + vs[idx[t + 2]]) / 3.0
			var kind := _kind(c, ns[idx[t]] + ns[idx[t + 1]] + ns[idx[t + 2]], String(e[0]))
			if kind != "" and not (_fits(kind, vs[idx[t]]) and _fits(kind, vs[idx[t + 1]]) and _fits(kind, vs[idx[t + 2]])):
				kind = ""                            # ein Splitter, der über die Fuge hinausragt
			if not by.has(kind):
				by[kind] = []
			(by[kind] as Array).append_array([idx[t], idx[t + 1], idx[t + 2]])
			if kind != "":
				for j in 3:
					boxes[kind] = AABB(vs[idx[t]], Vector3.ZERO) if not boxes.has(kind) else (boxes[kind] as AABB).expand(vs[idx[t + j]])
		var packed := {}
		for kind: String in by:
			packed[kind] = PackedInt32Array(by[kind])
		_rest["%s:%d" % [e[0], vs.size()]] = packed
	for kind: String in boxes:
		_hinge(kind, boxes[kind])


static func _line(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in a:
		out.append(Vector2(p[0], p[1]))               # (z, y)
	return out


## Breite der Heckscheibe: So breit ist die Klappe eines Kombis oben.
static func _rear_glass(surfaces: Array) -> Vector3:
	var x := 0.0
	var top := 0.0
	var z := INF
	for e: Array in surfaces:
		if e[0] != "glass":
			continue
		var vs: PackedVector3Array = e[1]
		var ns: PackedVector3Array = e[2]
		for i in vs.size():
			if ns[i].z > 0.45 and vs[i].z > 0.0:
				x = maxf(x, absf(vs[i].x))
				top = maxf(top, vs[i].y)
				z = minf(z, vs[i].z)
	return Vector3(x, top, z)


## z einer Fuge auf Höhe `y`; darüber und darunter senkrecht weiter.
static func _at(line: PackedVector2Array, y: float) -> float:
	if y <= line[0].y:
		return line[0].x
	for i in line.size() - 1:
		if y <= line[i + 1].y:
			return lerpf(line[i].x, line[i + 1].x, (y - line[i].y) / maxf(line[i + 1].y - line[i].y, 0.001))
	return line[line.size() - 1].x


func _belt(z: float) -> float:
	var pts: Array = _spec["belt"]
	if z <= float(pts[0][0]):
		return pts[0][1]
	for i in pts.size() - 1:
		if z <= float(pts[i + 1][0]):
			return lerpf(pts[i][1], pts[i + 1][1], (z - float(pts[i][0])) / (float(pts[i + 1][0]) - float(pts[i][0])))
	return pts[-1][1]


func _kind(c: Vector3, n: Vector3, surface: String) -> String:
	var side := "l" if c.x < 0.0 else "r"
	var ax := absf(c.x)
	var hw: float = _spec["hw"]
	# Türen
	if ax > hw * 0.5:
		var belt := _belt(c.z)
		for i in _doors.size():
			var d: Dictionary = _doors[i]
			var kind: String = ("door_" if i == 0 else "door_r") + side
			if c.y < float(d["low"]) or bool(d["slide"]):
				continue
			if c.y < belt + 0.012:
				if c.z > _at(d["front"], c.y) and c.z < _at(d["back"], c.y) and (absf(n.x) > 0.25 * n.length() or ax > hw * 0.78):
					return kind
			elif surface == "glass" and absf(n.x) > 0.5 * n.length():
				var up := clampf((c.y - belt) / 0.45, 0.0, 1.0)
				var win: Vector2 = d["window"]
				var from: Vector2 = _doors[i - 1]["window"] if i > 0 else Vector2(-9, -9)
				if c.z < lerpf(win.x, win.y, up) and c.z > lerpf(from.x, from.y, up):
					return kind
			elif i == 0 and ax > hw * 0.86 and c.z > float((d["front"] as PackedVector2Array)[-1].x) - 0.25 and c.z < 0.3 and c.y < belt + 0.45:
				return kind                              # Außenspiegel
	# Haube
	if _spec.has("hood"):
		var h: Dictionary = _spec["hood"]
		if c.y > float(h["y"]) - 0.03 and c.z < float(h["hinge"][1]) and _in_hood(h, ax, c.z):
			return "hood"
	# Heck
	var b: Dictionary = _spec["back"]
	var low := float(b["low"])
	match String(b["kind"]):
		"lid":
			if c.y > low + 0.004 and c.z > float(b["hinge"][1]):
				if n.normalized().y > 0.6 and c.y > _belt(9.0) - 0.12:
					return "trunk" if _in_rim(b["rim"], ax, c.z) or ax < _rim_x(b["rim"], c.z) else ""
				if ax < _face_x(b["face"], c.y) and c.z > float(b["rim"][-1][1]) - 0.25:
					return "trunk"
		"hatch":
			var g: Vector3 = _spec["glass_x"]
			if c.z > g.z - 0.02 and n.normalized().z > 0.2 and c.y > low + 0.004:
				if c.y > _belt(9.0) + 0.03:
					return "trunk" if ax < g.x + 0.03 and c.y < g.y + 0.03 else ""
				if ax < _face_x(b["face"], c.y):
					return "trunk"
		"doors":
			if c.z > float(_spec["rear"]) - 0.16 and absf(c.y - _belt(9.0)) < 0.09 and ax < float(b["face"][1][0]) + 0.004 and n.z > 0.0:
				return "back_" + side                    # Kante unter den Heckscheiben
			if n.normalized().z > (0.6 if c.y < 1.7 else 0.3) and c.y > low + 0.01 and ax < float(b["face"][1][0]) + 0.004 and c.z > 1.5:
				return "back_" + side
	return ""


## Liegt der Punkt höchstens `SLACK` neben der Fuge? (Die Seiten; ob das Dreieck dazugehört, hat `_kind` an seiner Mitte entschieden.)
const SLACK := 0.03
func _fits(kind: String, p: Vector3) -> bool:
	if kind == "hood" or kind == "trunk" and _spec["back"]["kind"] == "lid" and p.y > _belt(9.0) - 0.05:
		var rim: Array = _spec["hood" if kind == "hood" else "back"]["rim"]
		var x := 0.0
		for i in rim.size() - 1:
			if p.z >= float(rim[i][1]) - 0.001:
				x = maxf(x, maxf(rim[i][0], rim[i + 1][0]) if p.z < float(rim[i + 1][1]) + SLACK else 0.0)
		return absf(p.x) < maxf(x, float(rim[-1][0]) if p.z > float(rim[-1][1]) else 0.0) + SLACK * 0.5 or p.z < float(rim[2][1]) + SLACK
	if kind.begins_with("door") and p.y < _belt(p.z):
		var d: Dictionary = _doors[0 if kind.length() == 6 else 1]
		return p.z > _at(d["front"], p.y) - SLACK and p.z < _at(d["back"], p.y) + SLACK and p.y > float(d["low"]) - SLACK or absf(p.x) > float(_spec["hw"]) * 0.9 and p.y > 0.6
	return true


static func _in_hood(h: Dictionary, ax: float, z: float) -> bool:
	var front: Array = h["front"]
	for i in front.size() - 1:
		if ax >= float(front[i][0]) and ax < float(front[i + 1][0]):
			return z > lerpf(front[i][1], front[i + 1][1], (ax - float(front[i][0])) / (float(front[i + 1][0]) - float(front[i][0])))
	return _in_rim(h["rim"], ax, z)


static func _in_rim(rim: Array, ax: float, z: float) -> bool:
	for i in rim.size() - 1:
		var a := Vector2(rim[i][0], rim[i][1])
		var b := Vector2(rim[i + 1][0], rim[i + 1][1])
		if absf(b.y - a.y) > 0.06 and z >= minf(a.y, b.y) and z < maxf(a.y, b.y):
			return ax < lerpf(a.x, b.x, (z - a.y) / (b.y - a.y))
		if absf(b.y - a.y) <= 0.06 and b.x > a.x and ax >= a.x and ax < b.x and z > lerpf(a.y, b.y, (ax - a.x) / (b.x - a.x)) and z < float(rim[-1][1]):
			return true
	return false


static func _rim_x(rim: Array, z: float) -> float:
	return float(rim[-1][0]) if z >= float(rim[-1][1]) else 0.0


static func _face_x(face: Array, y: float) -> float:
	var x := 0.0
	for i in face.size() - 1:
		if y >= minf(face[i][1], face[i + 1][1]) - 0.001:
			var dy: float = float(face[i + 1][1]) - float(face[i][1])
			x = lerpf(face[i][0], face[i + 1][0], clampf((y - float(face[i][1])) / dy, 0.0, 1.0)) if absf(dy) > 0.01 else maxf(face[i][0], face[i + 1][0])
	return x


func _hinge(kind: String, box: AABB) -> void:
	var e := {"box": box, "mid": box.get_center()}
	var s := -1.0 if kind.ends_with("l") else 1.0
	if kind.begins_with("door"):
		var d: Dictionary = _doors[0 if kind.length() == 6 else 1]
		var front: PackedVector2Array = d["front"]
		var x := box.end.x if s > 0.0 else -box.position.x
		e["hinge"] = Vector3(s * (minf(x, float(_spec["hw"]) * 0.97) - 0.05), 0.0, front[2].x + 0.015)
		e["axis"] = Vector3(0, s, 0)
		e["max"] = 1.16
		e["mid"] = Vector3(s * (x - 0.05), 0.6, (front[2].x + (d["back"] as PackedVector2Array)[2].x) * 0.5)
		bays[kind] = "cabin"
	elif kind.begins_with("back"):
		e["hinge"] = Vector3(s * (box.end.x if s > 0.0 else -box.position.x), 0.0, box.end.z - 0.02)
		e["axis"] = Vector3(0, s, 0)
		e["max"] = 2.3
		bays[kind] = "boot"
	elif kind == "hood":
		e["hinge"] = Vector3(0, float(_spec["hood"]["hinge"][0]) - 0.02, float(_spec["hood"]["hinge"][1]))
		e["axis"] = Vector3(1, 0, 0)
		e["max"] = 1.25
		bays[kind] = "engine"
	else:
		var hatch: bool = _spec["back"]["kind"] == "hatch"
		var g: Vector3 = _spec["glass_x"]
		e["hinge"] = Vector3(0, g.y, g.z) if hatch else Vector3(0, float(_spec["back"]["hinge"][0]) - 0.02, float(_spec["back"]["hinge"][1]))
		e["axis"] = Vector3(-1, 0, 0)
		e["max"] = 1.35 if hatch else 1.15
		bays[kind] = "boot"
	kinds[kind] = e


# ------------------------------------------------------------------------------------------------------ Netze

## Dreiecke der Fläche `surface` (erkannt an Name und Punktzahl), die ohne die Teile `off` an der Karosserie bleiben. `base` = ihr eigener Index (die
## Scheinwerfer teilt `CarDamage` in links und rechts).
func body_index(surface: String, base: PackedInt32Array, verts: int, off: Dictionary) -> PackedInt32Array:
	var packed: Dictionary = _rest.get("%s:%d" % [surface, verts], {})
	var any := false
	for kind: String in packed:
		any = any or off.has(kind)
	if not any:
		return base
	var out := PackedInt32Array()
	for kind: String in packed:
		if not off.has(kind):
			out.append_array(packed[kind])
	return out


## Felder einer Fläche für ein Teil, auf die benutzten Punkte zusammengestrichen; leer, wenn die Fläche dort nichts hat.
func panel_arrays(surface: String, arrays: Array, kind: String) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var key := "%s:%d:%s" % [surface, verts.size(), kind]
	if not _picks.has(key):
		var idx: PackedInt32Array = (_rest.get("%s:%d" % [surface, verts.size()], {}) as Dictionary).get(kind, PackedInt32Array())
		var to := {}
		var used := PackedInt32Array()
		var re := PackedInt32Array()
		for i in idx:
			if not to.has(i):
				to[i] = used.size()
				used.append(i)
			re.append(to[i])
		_picks[key] = [used, re]
	var pick: Array = _picks[key]
	var use: PackedInt32Array = pick[0]
	if use.is_empty():
		return []
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_MAX:
		if a == Mesh.ARRAY_INDEX or arrays[a] == null:
			continue
		var src: Variant = arrays[a]
		var step := roundi(float(src.size()) / verts.size())
		var dst: Variant = src.duplicate()
		dst.resize(use.size() * step)
		for i in use.size():
			for q in step:
				dst[i * step + q] = src[use[i] * step + q]
		out[a] = dst
	out[Mesh.ARRAY_INDEX] = pick[1]
	return out


## Hängt ans Netz `into` die Verkleidung (Rückseite) zu den Feldern `parts` an.
static func add_liner(into: ArrayMesh, parts: Array, tint: Color) -> void:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var idx := PackedInt32Array()
	for a: Array in parts:
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var at := vs.size()
		for i in v.size():
			vs.append(v[i] - n[i] * GAP)
			ns.append(-n[i])
		for t in range(0, ix.size(), 3):
			idx.append_array([at + ix[t], at + ix[t + 2], at + ix[t + 1]])
	if vs.is_empty():
		return
	var cols := PackedColorArray()
	cols.resize(vs.size())
	cols.fill(tint)
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vs
	out[Mesh.ARRAY_NORMAL] = ns
	out[Mesh.ARRAY_COLOR] = cols
	out[Mesh.ARRAY_INDEX] = idx
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	into.surface_set_name(into.get_surface_count() - 1, "liner")
	into.surface_set_material(into.get_surface_count() - 1, PanelBay.material())


static func liner_tint(kind: String, paint: Color) -> Color:
	return Color(0.045, 0.045, 0.05) if kind.begins_with("door") else Color(paint.r * 0.35, paint.g * 0.35, paint.b * 0.35).srgb_to_linear()


## Ein heiles Auto (Verkehr) in Karosserie und Teile zerlegt: {"body": Mesh, <Teil>: Mesh}. Je Modell und Auswahl einmal.
static var _split := {}
static func split(name: String, off: Array) -> Dictionary:
	var key := name + "|" + ",".join(PackedStringArray(off))
	if _split.has(key):
		return _split[key]
	var c := of(name)
	var src: ArrayMesh = CarModels.parts(name)["body"]
	var gone := {}
	for k: String in off:
		gone[k] = true
	var out := {"body": ArrayMesh.new()}
	var liner := {}
	for k: String in off:
		out[k] = ArrayMesh.new()
		liner[k] = []
	for s in src.get_surface_count():
		var a := CarDamage._source_arrays(src, s)
		var nm := src.surface_get_name(s)
		var mat := src.surface_get_material(s)
		var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for k: String in off:
			var p := c.panel_arrays(nm, a, k)
			if p.is_empty():
				continue
			_add(out[k], p, nm, mat)
			(liner[k] as Array).append(p)
		a[Mesh.ARRAY_INDEX] = c.body_index(nm, a[Mesh.ARRAY_INDEX], n, gone)
		if not (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			_add(out["body"], a, nm, mat)
	for k: String in off:
		add_liner(out[k], liner[k], liner_tint(k, Color(0.3, 0.3, 0.3)))
	_split[key] = out
	return out


## Teilt einen dünnen Streifen auf der Flanke an den Türfugen: Teil -> Netz, "" ist, was am Wagen bleibt. Fein nachgeteilt, damit die Kante
## der Fuge folgt.
static func split_strip(name: String, strip: Mesh, off: Array) -> Dictionary:
	var key := "%s|%d|%s" % [name, strip.get_instance_id(), ",".join(PackedStringArray(off))]
	if _split.has(key):
		return _split[key]
	var c := of(name)
	var tools := {}
	var tris := strip.get_faces()
	for t in range(0, tris.size(), 3):
		var stack: Array = [[tris[t], tris[t + 1], tris[t + 2]]]
		while not stack.is_empty():
			var q: Array = stack.pop_back()
			var side := Vector3(signf(q[0].x), 0, 0)
			var where: Array = [q[0], q[1], q[2]].map(func(p: Vector3) -> String: return c._kind(p, side, "paint"))
			var long := 0
			for i in 3:
				if (q[i] as Vector3).distance_squared_to(q[(i + 1) % 3]) > (q[long] as Vector3).distance_squared_to(q[(long + 1) % 3]):
					long = i
			var a: Vector3 = q[long]
			var b: Vector3 = q[(long + 1) % 3]
			if (where[0] != where[1] or where[1] != where[2]) and a.distance_to(b) > 0.012:
				var m := (a + b) * 0.5
				var o: Vector3 = q[(long + 2) % 3]
				stack.append([a, m, o])
				stack.append([m, b, o])
				continue
			var kind := c._kind((q[0] + q[1] + q[2]) / 3.0, side, "paint")
			if not off.has(kind):
				kind = ""
			if not tools.has(kind):
				tools[kind] = SurfaceTool.new()
				(tools[kind] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
			for p: Vector3 in q:
				(tools[kind] as SurfaceTool).set_normal(side)
				(tools[kind] as SurfaceTool).add_vertex(p)
	var out := {}
	for kind: String in tools:
		out[kind] = (tools[kind] as SurfaceTool).commit()
	_split[key] = out
	return out


static func _add(mesh: ArrayMesh, arrays: Array, nm: String, mat: Material) -> void:
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_name(mesh.get_surface_count() - 1, nm)
	if mat != null:
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

class_name CarScreen
extends RefCounted
## Frontscheibe, Wischer und nasses Glas der Autos (Auftrag 67, docs/details.md). Beim Laden eines Modells werden Lage und Wölbung der
## Frontscheibe gemessen, die festen Wischer des Modells gegen zwei drehbare getauscht und Glas und Kunststoff auf ihre Shader gesetzt.
## Je Modell ein Material für alle Autos; was ein einzelnes Auto unterscheidet (Schmutz, Wischer an), sind Werte je Instanz.

static var _mats := {}                   # Modell → {glass, plastic}


static func all_materials() -> Array:
	return _mats.values()


## Kleidet ein Netz ein und gibt es zurück (dasselbe oder ein neues). `near`: die nahe Stufe, nur sie hat Wischer.
static func dress(mesh: ArrayMesh, model: String, near: bool) -> ArrayMesh:
	var glass := -1
	var plastic := -1
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		if m != null and m.resource_name == "glass":
			glass = s
		elif m != null and m.resource_name == "plastic":
			plastic = s
	if glass < 0:
		return mesh
	if not _mats.has(model):
		var f := _measure(mesh.surface_get_arrays(glass))
		if f.is_empty():
			return mesh
		var old := mesh.surface_get_material(glass) as StandardMaterial3D
		f["w_farbe"] = _linear(old.albedo_color) if old != null else Vector3(0.045, 0.06, 0.075)
		_mats[model] = {"glass": _make("autoscheibe", "glass", f), "plastic": _make("autoplastik", "plastic", f), "frame": f}
	mesh.surface_set_material(glass, _mats[model]["glass"])
	if plastic < 0 or not near:
		return mesh
	var frame: Dictionary = _mats[model]["frame"]
	var arr := _with_wipers(mesh.surface_get_arrays(plastic), frame)
	# eine Fläche tauschen heißt: das Netz neu aufbauen, Reihenfolge, Namen und Materialien bleiben. Ein neues Netz, denn das geladene hält
	# noch ein zweites für die Schatten, das nach `clear_surfaces` nicht mehr passt.
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr if s == plastic else mesh.surface_get_arrays(s))
		out.surface_set_material(s, _mats[model]["plastic"] if s == plastic else mesh.surface_get_material(s))
		out.surface_set_name(s, mesh.surface_get_name(s))
	return out


## Lage der Frontscheibe und Farbe des Glases vom Material des Modells in ein eigenes übernehmen (`CarGlass`).
static func copy_frame(src: ArrayMesh, to: ShaderMaterial) -> void:
	for s in src.get_surface_count():
		var m := src.surface_get_material(s) as ShaderMaterial
		if m == null or src.surface_get_name(s) != "glass":
			continue
		for key: String in ["w_farbe", "w_mitte", "w_n", "w_v", "w_bauch", "w_unten", "w_dreh", "w_lang"]:
			if m.get_shader_parameter(key) != null:
				to.set_shader_parameter(key, m.get_shader_parameter(key))
		return


static func _linear(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)


static func _make(shader: String, label: String, frame: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = label
	m.shader = Mats.shader(shader)
	for k: String in frame:
		if k.begins_with("w_"):
			m.set_shader_parameter(k, frame[k])
	return m


## Ebene, Wölbung und Größe der Frontscheibe aus den Dreiecken, die nach vorn schauen.
static func _measure(arr: Array) -> Dictionary:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var list: Array[Vector3] = []
	var n := Vector3.ZERO
	for i in vs.size():
		if ns[i].z < -0.3 and absf(ns[i].x) < 0.5:
			list.append(vs[i])
			n += ns[i]
	if list.size() < 3:
		return {}
	n = Vector3(0.0, n.y, n.z).normalized()
	var v := Vector3(0.0, -n.z, n.y)
	var lo := Vector2.ONE * INF
	var hi := -lo
	for p in list:
		lo = lo.min(Vector2(p.x, p.dot(v)))
		hi = hi.max(Vector2(p.x, p.dot(v)))
	# Tiefe über x²: Ausgleichsgerade
	var sx := 0.0
	var sy := 0.0
	var sxx := 0.0
	var sxy := 0.0
	for p in list:
		var x := p.x * p.x
		var y := p.dot(n)
		sx += x
		sy += y
		sxx += x * x
		sxy += x * y
	var c := float(list.size())
	var div := c * sxx - sx * sx
	var k := (c * sxy - sx * sy) / div if absf(div) > 1e-6 else 0.0
	var d := (sy - k * sx) / c
	var mid := v * (lo.y + hi.y) * 0.5 + n * d
	var half := (hi - lo) * 0.5
	var long := minf(half.y * 2.0 * 0.90, half.x * 0.86)
	return {"w_mitte": mid, "w_n": n, "w_v": v, "w_bauch": -k, "w_unten": -half.y + 0.015, "w_dreh": Vector2(0.03, minf(half.x - 0.06, 0.03 + long * 1.06)), "w_lang": long,
		"half": half}


## Nimmt die festen Wischer aus dem Kunststoff (Teile, die ganz dicht über dem unteren Scheibenrand liegen) und hängt drehbare an.
static func _with_wipers(arr: Array, f: Dictionary) -> Array:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var mid: Vector3 = f["w_mitte"]
	var n: Vector3 = f["w_n"]
	var v: Vector3 = f["w_v"]
	var half: Vector2 = f["half"]
	# zusammenhängende Teile
	var ids := {}
	var weld := PackedInt32Array()
	for p in vs:
		var key := Vector3i((p * 4000.0).round())
		if not ids.has(key):
			ids[key] = ids.size()
		weld.append(ids[key])
	var parent := PackedInt32Array(range(ids.size()))
	for t in range(0, idx.size(), 3):
		var r := _root(parent, weld[idx[t]])
		parent[_root(parent, weld[idx[t + 1]])] = r
		parent[_root(parent, weld[idx[t + 2]])] = r
	var out_of := {}
	for i in vs.size():
		var q := vs[i] - mid
		var off := q.dot(n) + float(f["w_bauch"]) * q.x * q.x
		var h := q.dot(v)
		if absf(q.x) > half.x + 0.08 or off < -0.03 or off > 0.06 or h < -half.y - 0.12 or h > -half.y + 0.42:
			out_of[_root(parent, weld[i])] = true
	var left := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if out_of.has(_root(parent, weld[idx[t]])):
			left.append_array([idx[t], idx[t + 1], idx[t + 2]])
	f["taken"] = int((idx.size() - left.size()) / 3.0)
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cs := PackedColorArray()
	if arr[Mesh.ARRAY_COLOR] != null:
		cs = arr[Mesh.ARRAY_COLOR]
	else:
		cs.resize(vs.size())
		cs.fill(Color.WHITE)
	var uv2 := PackedVector2Array()
	uv2.resize(vs.size())
	var long: float = f["w_lang"]
	var turn: Vector2 = f["w_dreh"]
	for w in 2:
		var px := turn.x if w == 0 else turn.y
		var base := Vector2(px, f["w_unten"])
		var dir := Vector2(-cos(0.05), sin(0.05))
		var side := Vector2(-dir.y, dir.x)
		# Lager, Arm (läuft über dem Blatt), Blatt, Gummi
		for bar: Array in [[-0.018, 0.018, 0.017, 0.017, 0.0, 0.026, Color(0.03, 0.03, 0.032)], [0.0, long * 0.60, 0.009, 0.006, 0.014, 0.024, Color(0.035, 0.035, 0.038)],
				[long * 0.17, long, 0.0065, 0.0065, 0.006, 0.014, Color(0.02, 0.02, 0.022)], [long * 0.17, long, 0.0022, 0.0022, 0.001, 0.006, Color(0.012, 0.012, 0.012)]]:
			var parts := 1 if float(bar[1]) - float(bar[0]) < 0.1 else 5             # gewölbte Scheibe: das Blatt biegt sich mit
			for k in parts:
				var a := lerpf(bar[0], bar[1], float(k) / parts)
				var b := lerpf(bar[0], bar[1], float(k + 1) / parts)
				var wa := lerpf(bar[2], bar[3], float(k) / parts)
				var wb := lerpf(bar[2], bar[3], float(k + 1) / parts)
				var c: Array[Vector3] = []
				for e: Array in [[a, wa], [b, wb]]:
					for s2: float in [-1.0, 1.0]:
						for z: float in [bar[4], bar[5]]:
							var p2: Vector2 = base + dir * float(e[0]) + side * float(e[1]) * s2
							c.append(mid + Vector3(p2.x, 0, 0) + v * p2.y + n * (z - float(f["w_bauch"]) * p2.x * p2.x))
				for face: Array in [[1, 3, 7, 5], [0, 4, 6, 2], [0, 1, 5, 4], [2, 6, 7, 3], [0, 2, 3, 1], [4, 5, 7, 6]]:
					var nn := (c[face[1]] - c[face[0]]).cross(c[face[2]] - c[face[0]]).normalized()
					var ctr := (c[0] + c[7]) * 0.5
					var flip := nn.dot((c[face[0]] + c[face[2]]) * 0.5 - ctr) < 0.0
					nn = -nn if flip else nn
					var o := vs.size()
					for q: int in face:
						vs.append(c[q])
						ns.append(nn)
						cs.append(bar[6])
						uv2.append(Vector2(w + 1, 0))
					# Vorderseite ist im Uhrzeigersinn
					left.append_array([o, o + 1, o + 2, o, o + 2, o + 3] if flip else [o, o + 2, o + 1, o, o + 3, o + 2])
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vs
	out[Mesh.ARRAY_NORMAL] = ns
	out[Mesh.ARRAY_COLOR] = cs
	out[Mesh.ARRAY_TEX_UV2] = uv2
	out[Mesh.ARRAY_INDEX] = left
	return out


static func _root(parent: PackedInt32Array, x: int) -> int:
	while parent[x] != x:
		x = parent[x]
	return x

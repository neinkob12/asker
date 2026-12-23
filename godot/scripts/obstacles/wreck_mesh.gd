class_name WreckMesh
extends RefCounted
## Zerstört Netze (Auftrag 65, docs/hindernisse.md): schneidet ein Rohr mit gezacktem Rand durch, biegt einen Pfosten, staucht ein Rad.
## Gerechnet wird mit einer „Suppe“: je Fläche {mat, v, n, uv, c}, drei Ecken je Dreieck, ohne Index. Alles rein, ohne Szenenbaum.

static var _torn: StandardMaterial3D


## Rohes Metall an der Bruchkante und die Kabel: Farbe je Ecke, von beiden Seiten sichtbar.
static func torn_material() -> StandardMaterial3D:
	if _torn == null:
		_torn = StandardMaterial3D.new()
		_torn.vertex_color_use_as_albedo = true
		_torn.vertex_color_is_srgb = true
		_torn.metallic = 0.35
		_torn.roughness = 0.5
		_torn.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _torn


static func soup(mesh: Mesh) -> Array:
	var out: Array = []
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var e := {"mat": mesh.surface_get_material(s), "v": v, "n": a[Mesh.ARRAY_NORMAL], "uv": a[Mesh.ARRAY_TEX_UV], "c": a[Mesh.ARRAY_COLOR]}
		if not idx.is_empty():
			for k: String in ["v", "n", "uv", "c"]:
				if e[k] == null or e[k].size() != v.size():
					e[k] = null
					continue
				var src: Variant = e[k]
				var dst: Variant = src.duplicate()
				dst.resize(idx.size())
				for i in idx.size():
					dst[i] = src[idx[i]]
				e[k] = dst
		out.append(e)
	return out


static func copy(s: Array) -> Array:
	var out: Array = []
	for e: Dictionary in s:
		out.append(_like(e, false))
	return out


static func _like(e: Dictionary, empty: bool) -> Dictionary:
	var o := {"mat": e["mat"]}
	for k: String in ["v", "n", "uv", "c"]:
		o[k] = null if e[k] == null else (e[k].slice(0, 0) if empty else e[k].duplicate())
	return o


static func build(s: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	for e: Dictionary in s:
		if (e["v"] as PackedVector3Array).is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = e["v"]
		a[Mesh.ARRAY_NORMAL] = e["n"]
		a[Mesh.ARRAY_TEX_UV] = e["uv"]
		a[Mesh.ARRAY_COLOR] = e["c"]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, e["mat"])
	return m


## Trennt an der waagerechten Ebene `h`: [unten, oben]. In `edges` landen die Schnittkanten (Punktpaare) für den Bruchrand.
static func split(s: Array, h: float, edges: PackedVector3Array = PackedVector3Array()) -> Array:
	var low: Array = []
	var high: Array = []
	for e: Dictionary in s:
		var lo := _like(e, true)
		var hi := _like(e, true)
		var v: PackedVector3Array = e["v"]
		for t in range(0, v.size(), 3):
			var up := int(v[t].y > h) + int(v[t + 1].y > h) + int(v[t + 2].y > h)
			if up == 0 or up == 3:
				var to := hi if up == 3 else lo
				for i in 3:
					_push(to, e, t + i)
				continue
			# eine Ecke liegt allein auf ihrer Seite: `a`, die anderen beiden der Reihe nach
			var alone := 0
			for i in 3:
				if (v[t + i].y > h) == (up == 1):
					alone = i
			var a := t + alone
			var b := t + (alone + 1) % 3
			var c := t + (alone + 2) % 3
			var fb := (h - v[a].y) / (v[b].y - v[a].y)
			var fc := (h - v[a].y) / (v[c].y - v[a].y)
			var one := hi if up == 1 else lo
			var two := lo if up == 1 else hi
			_push(one, e, a)
			_mix(one, e, a, b, fb)
			_mix(one, e, a, c, fc)
			_mix(two, e, a, b, fb)
			_push(two, e, b)
			_push(two, e, c)
			_mix(two, e, a, b, fb)
			_push(two, e, c)
			_mix(two, e, a, c, fc)
			edges.append(v[a].lerp(v[b], fb))
			edges.append(v[a].lerp(v[c], fc))
		low.append(lo)
		high.append(hi)
	return [low, high, edges]


static func _push(to: Dictionary, e: Dictionary, i: int) -> void:
	for k: String in ["v", "n", "uv", "c"]:
		if e[k] != null:
			to[k].append(e[k][i])


static func _mix(to: Dictionary, e: Dictionary, a: int, b: int, f: float) -> void:
	for k: String in ["v", "n", "uv", "c"]:
		if e[k] != null:
			to[k].append(e[k][a].lerp(e[k][b], f))


## Teilt die Dreiecke an mehreren Höhen, damit sich ein glattes Rohr dort biegen kann. Die Teile bleiben zusammen.
static func sliced(s: Array, heights: Array) -> Array:
	var rest := s
	var out: Array = []
	for h: float in heights:
		var r := split(rest, h)
		out.append_array(r[0])
		rest = r[1]
	out.append_array(rest)
	return _merged(out)


## Flächen mit demselben Material wieder zusammenlegen (sonst je Scheibe ein Zeichenaufruf).
static func _merged(s: Array) -> Array:
	var by := {}
	var out: Array = []
	for e: Dictionary in s:
		if (e["v"] as PackedVector3Array).is_empty():
			continue
		var key: Variant = e["mat"]
		if not by.has(key):
			by[key] = e
			out.append(e)
			continue
		for k: String in ["v", "n", "uv", "c"]:
			if by[key][k] != null and e[k] != null:
				by[key][k].append_array(e[k])
	return out


## Zackenhöhe der Bruchkante an der Stelle `p` (m, um 0), rund um die Achse `mid`.
static func jag(p: Vector3, mid: Vector3, amp: float) -> float:
	var a := atan2(p.z - mid.z, p.x - mid.x)
	return amp * (0.55 * sin(a * 3.0 + 0.7) + 0.6 * sin(a * 7.0 + 2.1) + 0.35 * sin(a * 11.0))


## Ein Rohr reißt bei `h` ab: {"stump", "top"} als Suppen, beide mit passendem Zackenrand, rohem Metall und dunkler Innenwand.
## `cables`: so viele Kabel hängen aus beiden Enden.
static func tear(s: Array, h: float, amp: float, cables: int) -> Dictionary:
	var edges := PackedVector3Array()
	var parts := split(s, h, edges)
	var box := AABB(edges[0], Vector3.ZERO) if not edges.is_empty() else AABB(Vector3(0, h, 0), Vector3.ZERO)
	for p in edges:
		box = box.expand(p)
	var mid := box.get_center()
	var r := maxf(box.size.x, box.size.z) * 0.5
	for half in 2:
		for e: Dictionary in parts[half]:
			var v: PackedVector3Array = e["v"]
			for i in v.size():
				if absf(v[i].y - h) < 0.0002:
					v[i].y += jag(v[i], mid, amp)
			e["v"] = v
	for half in 2:
		var down := -1.0 if half == 0 else 1.0
		var rim := {"mat": torn_material(), "v": PackedVector3Array(), "n": PackedVector3Array(), "uv": null, "c": PackedColorArray()}
		for i in range(0, edges.size(), 2):
			var a := edges[i]
			var b := edges[i + 1]
			if a.distance_squared_to(b) < 1e-8:
				continue
			a.y += jag(a, mid, amp)
			b.y += jag(b, mid, amp)
			var ai := mid + (a - mid) * 0.8
			var bi := mid + (b - mid) * 0.8
			ai.y = a.y
			bi.y = b.y
			var deep := Vector3(0, down * 0.16, 0)
			_quad(rim, a, b, bi, ai, Vector3(0, -down, 0), Color(0.62, 0.61, 0.58), Color(0.62, 0.61, 0.58))
			_quad(rim, ai, bi, bi + deep, ai + deep, (mid - (ai + bi) * 0.5).normalized(), Color(0.34, 0.31, 0.28), Color(0.05, 0.045, 0.04))
		if cables > 0:
			_cables(rim, Vector3(mid.x, h, mid.z), r, -down, cables)
		(parts[half] as Array).append(rim)
	return {"stump": _merged(parts[0]), "top": _merged(parts[1]), "mid": mid, "r": r}


static func _quad(e: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, near: Color, far: Color) -> void:
	for p: Array in [[a, near], [b, near], [c, far], [a, near], [c, far], [d, far]]:
		e["v"].append(p[0])
		e["n"].append(n)
		e["c"].append(p[1])


## Kabel aus dem Rohr: Mantel schwarz, blau, gelbgrün, die Spitze ist blankes Kupfer. `up`: Richtung aus dem Rohr heraus.
static func _cables(e: Dictionary, at: Vector3, r: float, up: float, count: int) -> void:
	var coats := [Color(0.05, 0.05, 0.055), Color(0.10, 0.22, 0.62), Color(0.55, 0.60, 0.08), Color(0.36, 0.17, 0.08)]
	for k in count:
		var a := 2.4 * k + 0.5
		var out := Vector3(cos(a), 0, sin(a))
		var rad := 0.0075
		var last := PackedVector3Array()
		var steps := 7
		for i in steps + 1:
			var t := float(i) / steps
			var high := 0.20 + 0.05 * (k % 3)
			var p := at + out * (r * 0.3 + (r * 1.3 + 0.05) * t * t) + Vector3(0, up * (-0.10 + high * (t * 1.7 - t * t * (0.85 + 0.12 * k))), 0)
			var side := out.cross(Vector3.UP)
			var ring := PackedVector3Array()
			for j in 5:
				var w := TAU * j / 5.0
				var thin := 0.45 if t > 0.86 else 1.0
				ring.append(p + (side * cos(w) + (out * 0.6 + Vector3.UP * 0.6) * sin(w)) * rad * thin)
			if i > 0:
				var col: Color = Color(0.80, 0.42, 0.20) if t > 0.86 else coats[k % 4]
				for j in 5:
					var j2 := (j + 1) % 5
					_quad(e, last[j], last[j2], ring[j2], ring[j], ((last[j] + ring[j2]) * 0.5 - p).normalized(), col, col)
			last = ring


## Biegt alles über `y0` zur Seite `dir` (waagerecht), der Bogen läuft bis `y1`, darüber geht es gerade weiter. `angle` in rad.
static func bend(s: Array, y0: float, y1: float, angle: float, dir: Vector3) -> Array:
	var out := copy(s)
	if absf(angle) < 0.001:
		return out
	var r := (y1 - y0) / angle
	for e: Dictionary in out:
		var v: PackedVector3Array = e["v"]
		var n: Variant = e["n"]
		for i in v.size():
			var p := v[i]
			if p.y <= y0:
				continue
			var th := angle * minf((p.y - y0) / (y1 - y0), 1.0)
			var beyond := maxf(p.y - y1, 0.0)
			var c := cos(th)
			var sn := sin(th)
			var d := p.x * dir.x + p.z * dir.z
			var along := r * (1.0 - c) + beyond * sn + d * c
			var up := r * sn + beyond * c - d * sn
			v[i] = Vector3(p.x + dir.x * (along - d), y0 + up, p.z + dir.z * (along - d))
			if n != null:
				var q: Vector3 = n[i]
				var nd := q.x * dir.x + q.z * dir.z
				var nn := nd * c + q.y * sn
				n[i] = Vector3(q.x + dir.x * (nn - nd), q.y * c - nd * sn, q.z + dir.z * (nn - nd))
		e["v"] = v
		e["n"] = n
	return out


## Eine Delle: Ecken um die Höhe `y` auf der Seite `-dir` werden eingedrückt.
static func dent(s: Array, y: float, reach: float, depth: float, dir: Vector3) -> Array:
	var out := copy(s)
	for e: Dictionary in out:
		var v: PackedVector3Array = e["v"]
		for i in v.size():
			var k := 1.0 - absf(v[i].y - y) / reach
			var side := v[i].x * dir.x + v[i].z * dir.z
			if k > 0.0 and side < 0.0:
				v[i] += dir * minf(depth * k, -side * 1.4)
		e["v"] = v
	return out


## Staucht und verbeult: `flat` = Anteil der Höhe, der bleibt, `mess` = Stärke der Beulen (m). `seed_value` macht jedes Wrack anders.
static func crush(s: Array, flat: float, mess: float, seed_value: float) -> Array:
	var out := copy(s)
	for e: Dictionary in out:
		var v: PackedVector3Array = e["v"]
		for i in v.size():
			var p := v[i]
			var a := sin(p.z * 5.1 + seed_value) + 0.6 * sin(p.y * 8.3 + seed_value * 2.0)
			var b := sin(p.x * 6.7 + p.z * 3.1 + seed_value * 1.7)
			v[i] = Vector3(p.x + mess * a, p.y * flat + absf(mess) * 0.35 * (b + 1.0) * minf(p.y * 4.0, 1.0), p.z + mess * 0.7 * b)
		e["v"] = v
	return out

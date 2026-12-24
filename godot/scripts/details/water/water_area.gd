class_name WaterArea
extends RefCounted
## Wo der Rhein ist (Auftrag 67, docs/wasser.md): Fläche, Ufer, Strömung und die Stellen, an denen man herauskommt. Reine Rechnung aus
## `placement["water"]`, ohne Knoten und Autoloads; Spieler, Personen, Autos, Spritzer und Prüfungen fragen dasselbe.
## `s` zählt Meter am Ufer entlang von Süden nach Norden (wie tools/riverside.py), `land` zeigt vom Wasser weg.

const B := preload("res://scripts/details/water/water_balance.gd")

static var ring := PackedVector2Array()
static var edges: Array[Dictionary] = []          # {a, b, along, land, len, s0}
static var exits: Array[Dictionary] = []          # {kind, at (am Ufer, y 0), land, along, s}
static var length := 0.0
static var _rect := Rect2()


static func setup(water: Array) -> void:
	clear()
	for raw: Array in water:                          # es gibt einen Fluss; der größte Ring zählt
		var r := PackedVector2Array()
		for i in floori(raw.size() / 2.0):
			r.append(Vector2(float(raw[i * 2]), -float(raw[i * 2 + 1])))
		if r.size() > ring.size():
			ring = r
	if ring.is_empty():
		return
	_rect = Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		_rect = _rect.expand(p)
	_build_edges()
	_build_exits()
	WorldDepth.water = ring


static func clear() -> void:
	ring = PackedVector2Array()
	edges.clear()
	exits.clear()
	length = 0.0
	WorldDepth.water = PackedVector2Array()


static func ready() -> bool:
	return not edges.is_empty()


static func _build_edges() -> void:
	var n := ring.size()
	var centre := Vector2.ZERO
	for p in ring:
		centre += p / float(n)
	var list: Array[Dictionary] = []
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		if WorldArea.rim_distance(Vector3((a.x + b.x) * 0.5, 0.0, (a.y + b.y) * 0.5)) < 0.2:
			continue
		if b.y > a.y:                                 # immer von Süden (+Z) nach Norden
			var t := a
			a = b
			b = t
		list.append({"a": Vector3(a.x, 0.0, a.y), "b": Vector3(b.x, 0.0, b.y)})
	list.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return (p["a"] as Vector3).z > (q["a"] as Vector3).z)
	for e in list:
		var a: Vector3 = e["a"]
		var b: Vector3 = e["b"]
		var along := (b - a).normalized()
		var land := Vector3(-along.z, 0.0, along.x)
		if land.dot(Vector3(centre.x, 0.0, centre.y) - a) > 0.0:
			land = -land
		e.merge({"along": along, "land": land, "len": a.distance_to(b), "s0": length})
		length += a.distance_to(b)
		edges.append(e)


static func _build_exits() -> void:
	var used: Array[Vector2] = []
	for s0: float in B.STAIRS_AT:
		if s0 + 7.0 > length:
			continue
		used.append(Vector2(s0 - 1.5, s0 + 8.5))
		var f := frame(s0 + B.STAIR_MID)
		var u: Vector3 = f["along"]
		exits.append({"kind": "stairs", "at": (f["at"] as Vector3) + u * 2.9, "land": f["land"], "along": u, "s": s0 + 6.4, "mid": f["at"]})
	var k := 0
	var s := float(B.FIX_FROM)
	while s < length:
		if not used.any(func(r: Vector2) -> bool: return s > r.x and s < r.y):
			var f := frame(s)
			exits.append({"kind": "ladder" if k % 3 == 1 else "tyre", "at": f["at"], "land": f["land"], "along": f["along"], "s": s})
		s += B.FIX_EVERY
		k += 1


## Uferpunkt bei `s` mit den Richtungen dort.
static func frame(s: float) -> Dictionary:
	for e in edges:
		if s <= float(e["s0"]) + float(e["len"]) or e == edges.back():
			return {"at": (e["a"] as Vector3) + (e["along"] as Vector3) * (s - float(e["s0"])), "along": e["along"], "land": e["land"]}
	return {}


static func inside(p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	return _rect.has_point(q) and Geometry2D.is_point_in_polygon(q, ring)


## Nächster Uferpunkt: {at, along, land, d (Meter, immer positiv), s}. Leer ohne Fluss.
static func shore(p: Vector3) -> Dictionary:
	var best := {}
	var bd := INF
	var q := Vector3(p.x, 0.0, p.z)
	for e in edges:
		var a: Vector3 = e["a"]
		var t := clampf((q - a).dot(e["along"]), 0.0, e["len"])
		var at := a + (e["along"] as Vector3) * t
		var d := at.distance_to(q)
		if d < bd:
			bd = d
			best = {"at": at, "along": e["along"], "land": e["land"], "d": d, "s": float(e["s0"]) + t}
	return best


## Grobe Vorprüfung ohne Schleife: Ist `p` näher als `r` am Fluss (Rechteck)?
static func near(p: Vector3, r: float) -> bool:
	return not ring.is_empty() and _rect.grow(r).has_point(Vector2(p.x, p.z))


## Strömung (m/s, waagerecht): längs des Ufers nach Norden, an der Mauer langsam, vor dem Kartenrand dreht sie um.
static func flow(p: Vector3) -> Vector3:
	var sh := shore(p)
	if sh.is_empty():
		return Vector3.ZERO
	var v: Vector3 = (sh["along"] as Vector3) * B.FLOW * lerpf(B.FLOW_BANK, 1.0, smoothstep(0.5, B.FLOW_FULL, float(sh["d"])))
	var r := WorldArea.RECT
	for side in [[p.x - r.end.x, Vector3.LEFT], [r.position.y - p.z, Vector3.BACK], [p.z - r.end.y, Vector3.FORWARD]]:
		var d := -float(side[0])                      # Abstand zum Rand
		if d < B.RIM_FROM:
			var back: Vector3 = side[1]
			var out := minf(v.dot(back), 0.0)
			v -= back * out * (1.0 - smoothstep(B.RIM_STOP, B.RIM_FROM, d))
			v += back * B.RIM_PUSH * (1.0 - smoothstep(B.RIM_STOP * 0.45, B.RIM_STOP, d))
	return v


## Wasserspiegel mit den trägen Wellen (nur zum Schaukeln; der Shader rechnet seine eigenen).
static func level_at(p: Vector3, t: float) -> float:
	return B.LEVEL + sin(p.x * 0.55 + t * 1.3) * 0.022 + sin(p.z * 0.4 - t * 0.9) * 0.028


## Nächster Ausstieg am Ufer; `kinds` leer = alle.
static func exit_near(p: Vector3, kinds: Array = []) -> Dictionary:
	var best := {}
	var bd := INF
	for e in exits:
		if not kinds.is_empty() and not kinds.has(e["kind"]):
			continue
		var d := Vector2(p.x - (e["at"] as Vector3).x, p.z - (e["at"] as Vector3).z).length()
		if d < bd:
			bd = d
			best = e
	if not best.is_empty():
		best = best.duplicate()
		best["d"] = bd
	return best


## Die Stelle vor dem Ausstieg, an der man im Wasser ist.
static func exit_water(e: Dictionary) -> Vector3:
	var at: Vector3 = e["at"]
	var land: Vector3 = e["land"]
	if String(e["kind"]) == "stairs":
		return Vector3(at.x, B.LEVEL, at.z) - land * 0.95 + (e["along"] as Vector3) * 1.0
	return Vector3(at.x, B.LEVEL, at.z) - land * 0.5


## Kreuzt der Weg von `a` nach `b` die Linie des Geländers (`RAIL_OFF` landeinwärts)? {at, along, land, s} oder leer.
static func rail_cross(a: Vector3, b: Vector3) -> Dictionary:
	for e in edges:
		var o: Vector3 = (e["a"] as Vector3) + (e["land"] as Vector3) * B.RAIL_OFF
		var da := (a - o).dot(e["land"])
		var db := (b - o).dot(e["land"])
		if da > 0.0 and db <= 0.0:
			var at := a.lerp(b, da / maxf(da - db, 0.0001))
			var t := (at - o).dot(e["along"])
			if t >= -0.3 and t <= float(e["len"]) + 0.3:
				return {"at": at, "along": e["along"], "land": e["land"], "s": float(e["s0"]) + t}
	return {}

extends RefCounted
## Prüfstand für Läden (Auftrag 67): baut einen Raum ohne Stadt und misst nach, ob er Sinn ergibt. Benutzt von tools/plan_shops.gd (sucht je Laden die
## beste Einrichtung) und tools/check_shop_layout.gd (Prüfung für jeden Laden). Gemessen wird an den Modellen, die wirklich dastehen, nicht an den
## Kästen, mit denen `RoomLayout` gerechnet hat.

const SLACK := 0.05


## Baut den Raum: {info, puts, node, ms}. Den Knoten räumt der Aufrufer weg.
static func build(shop: Dictionary, plan: Dictionary, salt: int) -> Dictionary:
	var kd := ShopKinds.def_of(shop)
	var node := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(shop["id"])) + salt
	RoomKit.plan_thread = OS.get_thread_caller_id()
	RoomKit.plan = plan
	RoomKit.solids = []
	ShopModels.protocol = []
	var t0 := Time.get_ticks_usec()
	var info := Rooms.build(ShopKinds.interior(shop, kd), node, String(shop["name"]), rng, Color(String(kd["sign"]["bg"])))
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var out := {"info": info, "puts": ShopModels.protocol, "node": node, "ms": ms, "solids": RoomKit.solids}
	ShopModels.protocol = null
	RoomKit.solids = []
	RoomKit.plan = {}
	RoomKit.plan_thread = -1
	return out


static func outline(key: String, xf: Transform3D, less := 0.0) -> PackedVector2Array:
	var b := RoomLayout._bulk(key)
	var out := PackedVector2Array()
	var lx := minf(less, b.size.x * 0.4)
	var lz := minf(less, b.size.z * 0.4)
	for c: Vector2 in [Vector2(b.position.x + lx, b.position.z + lz), Vector2(b.end.x - lx, b.position.z + lz), Vector2(b.end.x - lx, b.end.z - lz), Vector2(b.position.x + lx, b.end.z - lz)]:
		var p := xf * Vector3(c.x, 0, c.y)
		out.append(Vector2(p.x, p.z))
	return out


static func overlap(a: PackedVector2Array, c: PackedVector2Array) -> float:
	var s := 0.0
	for q: PackedVector2Array in Geometry2D.intersect_polygons(a, c):
		for i in q.size():
			s += q[i].cross(q[(i + 1) % q.size()]) * 0.5
	return absf(s)


static func out_by(poly: PackedVector2Array, pts: PackedVector2Array) -> float:
	var worst := 0.0
	for p in pts:
		if not Geometry2D.is_point_in_polygon(p, poly):
			var best := INF
			for i in poly.size():
				best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])))
			worst = maxf(worst, best)
	return worst


## Alle Mängel eines gebauten Raums als Sätze.
static func faults(r: Dictionary, plan: Dictionary) -> Array[String]:
	var bad: Array[String] = []
	var info: Dictionary = r["info"]
	if not info.has("counter"):
		bad.append("keine Theke mit Kasse")
		return bad
	var poly: PackedVector2Array = plan["poly2"]
	var h := float(info["h"])
	var bodies: Array = info["bodies"]
	var shapes: Array = []
	for q: Array in r["puts"]:
		var xf: Transform3D = q[1]
		var box := xf * ShopModels.size_of(q[0])
		var turned := absf(xf.basis.get_euler().x) > 0.02 or absf(xf.basis.get_euler().z) > 0.02
		shapes.append([outline(q[0], xf, SLACK), box.position.y, box.end.y, turned])
	var said := {}
	var say := func(txt: String) -> void:
		if not said.has(txt):
			said[txt] = true
			bad.append(txt)
	# nichts ragt durch Wand oder Decke
	for i in shapes.size():
		var q: Array = r["puts"][i]
		var s: Array = shapes[i]
		var far := 0.0 if s[3] else out_by(poly, s[0])
		if far > 0.0:
			var c := (q[1] as Transform3D).origin
			if c.z < float(plan["d"]) * 0.5 - 0.1 or far > 0.1:
				say.call("%s ragt %.0f cm durch die Wand" % [q[0], (far + SLACK) * 100.0])
		if float(s[2]) > h + 0.03:
			say.call("%s ragt durch die Decke" % q[0])
		if float(s[1]) < -0.06:
			say.call("%s steckt im Boden" % q[0])
	# nichts steckt in einem fremden Möbel
	for i in shapes.size():
		var own := int(r["puts"][i][2])
		var s: Array = shapes[i]
		if s[3] or own < 0:
			continue
		for k in bodies.size():
			var o: Array = bodies[k]
			if k == own or String(o[3]) == String(bodies[own][3]) and String(o[3]) == "theke" or float(o[1]) >= float(s[2]) - 0.02 or float(o[2]) <= float(s[1]) + 0.02:
				continue
			if overlap(s[0], o[0]) > 0.004:
				say.call("%s (%s) steckt in %s" % [r["puts"][i][0], bodies[own][3], o[3]])
	# Theke: Kasse steht darauf, zeigt zum Mitarbeiter; er steht dahinter
	var frame: Transform3D = info["counter_xf"]
	var back := frame.affine_inverse()
	var tills := 0
	var on_top: Array = []
	for i in shapes.size():
		var key: String = r["puts"][i][0]
		var local: Transform3D = back * (r["puts"][i][1] as Transform3D)
		var on := absf(local.origin.y - ShopModels.TOP) < 0.05 and absf(local.origin.z) < 0.4 and absf(local.origin.x) < float(info["counter_len"]) * 0.5
		if on and not key.begins_with("platte_"):
			on_top.append(i)
		if key in ["kasse", "kasse_alt"] and on:
			tills += 1
			var half := ShopModels.size_of(key).size.x * 0.5
			if absf(local.origin.x) + half > float(info["counter_len"]) * 0.5 + 0.01:
				say.call("Kasse ragt über das Thekenende")
			if local.basis.z.normalized().z < 0.96:
				say.call("Kasse zeigt nicht zum Mitarbeiter")
	if tills == 0 and not info.get("no_till", false):
		say.call("keine Kasse auf der Theke")
	for i in on_top.size():
		for k in range(i + 1, on_top.size()):
			var a: Array = shapes[on_top[i]]
			var c: Array = shapes[on_top[k]]
			if float(a[1]) < float(c[2]) - 0.02 and float(c[1]) < float(a[2]) - 0.02:
				var pa := outline(r["puts"][on_top[i]][0], r["puts"][on_top[i]][1], 0.012)
				var pc := outline(r["puts"][on_top[k]][0], r["puts"][on_top[k]][1], 0.012)
				if overlap(pa, pc) > 0.0006:
					say.call("auf der Theke ineinander: %s und %s" % [r["puts"][on_top[i]][0], r["puts"][on_top[k]][0]])
	var me := back * (info["clerk"] as Vector3)
	if me.z > -0.5 or me.z < -1.0 or absf(me.x) > float(info["counter_len"]) * 0.5:
		say.call("Mitarbeiter steht nicht hinter der Theke (%.2f, %.2f)" % [me.x, me.z])
	if (info["till"] as Dictionary).is_empty() and not info.get("no_till", false):
		say.call("Überfall findet keine Kasse")
	# Eingang und Weg frei
	for q: Rect2 in rects(info["path"], plan):
		var lane := PackedVector2Array([q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)])
		if q.end.y < float(plan["d"]) * 0.5 and out_by(poly, lane) > 0.03:
			say.call("Weg läuft durch die Wand")
		for i in shapes.size():
			var s: Array = shapes[i]
			if float(s[1]) < 1.7 and float(s[2]) > 0.14 and not s[3] and overlap(s[0], lane) > 0.01:
				say.call("%s steht im Weg zur Theke" % r["puts"][i][0])
	for p: String in info["problems"]:
		if p.begins_with("Mitarbeiter") or p.begins_with("Kasse"):
			say.call(p)
	# Schrift: im Raum, unter der Decke, nicht in der Wand
	for n in (r["node"] as Node3D).find_children("*", "Label3D", true, false):
		var l := n as Label3D
		var at := Vector2(l.position.x, l.position.z)
		if out_by(poly, PackedVector2Array([at])) > 0.0 or l.position.y > h - 0.05:
			say.call("Schrift „%s“ liegt nicht im Raum" % l.text.left(20))
	return bad


## Laufwege als Rechtecke, die sich an ganzen Kanten berühren (für das Wegenetz): Vereinigung der Streifen entlang `path`, an allen Kanten zerteilt.
static func rects(path: Array, plan: Dictionary) -> Array[Rect2]:
	var legs: Array[Rect2] = []
	var half := RoomPlan.NAV_HALF
	var top := float(plan["d"]) * 0.5 + RoomPlan.NAV_OUT
	for i in path.size() - 1:
		var a: Vector2 = path[i]
		var c: Vector2 = path[i + 1]
		if i == 0:
			a.y = top - 0.24
		var r := Rect2(a, Vector2.ZERO).expand(c)
		if a.distance_to(c) < 0.02:
			continue
		legs.append(r.grow_individual(half, 0.24, half, 0.24) if absf(a.x - c.x) < 0.02 else r.grow_individual(0.24, half, 0.24, half))
	var xs: Array = []
	var zs: Array = []
	for r in legs:
		for v: float in [r.position.x, r.end.x]:
			if not xs.any(func(q: float) -> bool: return absf(q - v) < 0.03):
				xs.append(v)
		for v: float in [r.position.y, r.end.y]:
			if not zs.any(func(q: float) -> bool: return absf(q - v) < 0.03):
				zs.append(v)
	xs.sort()
	zs.sort()
	var out: Array[Rect2] = []
	for i in xs.size() - 1:
		for k in zs.size() - 1:
			var mid := Vector2((xs[i] + xs[i + 1]) * 0.5, (zs[k] + zs[k + 1]) * 0.5)
			if legs.any(func(r: Rect2) -> bool: return r.has_point(mid)):
				out.append(Rect2(xs[i], zs[k], xs[i + 1] - xs[i], zs[k + 1] - zs[k]))
	return out


## Länge der Wände (ohne die Vorderwand), an denen etwas steht oder hängt, als Anteil.
static func filled(info: Dictionary) -> float:
	return float(info.get("used", 0.0)) / maxf(float(info.get("wall_len", 1.0)), 1.0)

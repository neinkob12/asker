class_name RoomShell
extends RefCounted
## Hülle eines Ladens mit beliebigem Grundriss (Auftrag 67): Boden und Decke als Vielecke, je Kante eine Wand, vorn die Wand mit Tür und Fenstern,
## Säulen, Türstürze über Durchgängen, Leisten und dunkle Ecken. Farben und Muster wie `ShopModels.shell` (shaders/shop_shell.gdshader).

const FLOOR := 0.03                        # so hoch ist der Boden gezeichnet (man geht auf 0, das Pflaster der Straße läuft darunter weiter)
const DOOR_H := 2.12                       # Höhe eines Durchgangs


static func build(L: RoomLayout, look: Dictionary) -> void:
	var mats := {}
	var wall: Dictionary = look["wall"]
	mats["floor"] = material(look["floor"], Vector4(L.door.x, L.door.y, float(look.get("weg", 0.0)), 1.0))
	mats["wall"] = material(wall)
	mats["ceil"] = material(look["ceil"])
	mats["accent"] = material(look["accent"]) if look.has("accent") else mats["wall"]
	var trim: Color = look.get("trim", (wall["farbe1"] as Color).darkened(0.45))
	var h := L.h
	var outer := PackedVector2Array()
	for q: Array in L.plan["outer"]:
		outer.append(Vector2(q[0], q[1]))
	if outer.is_empty():
		outer = Geometry2D.offset_polygon(L.poly, 0.1, Geometry2D.JOIN_MITER)[0]
	var tri := Geometry2D.triangulate_polygon(outer)
	# Man sieht den Boden 3 cm höher, als man darauf geht: Das Pflaster läuft unter den Häusern weiter und schiene sonst durch
	_flat(L, outer, tri, FLOOR, Vector3.UP, mats["floor"])
	_flat(L, outer, tri, h, Vector3.DOWN, mats["ceil"])
	_ground_edge(L, mats["floor"])
	for part: PackedVector2Array in Geometry2D.decompose_polygon_in_convex(outer):
		RoomKit.add_solid(_slab(part, -0.2, 0.0), Transform3D.IDENTITY)
		RoomKit.add_solid(_slab(part, h, h + 0.12), Transform3D.IDENTITY)
	if L.plan.has("frame"):
		RoomKit.add_solid(Vector3(float(L.plan["door_w"]), 0.2, 0.8), Transform3D(Basis.IDENTITY, Vector3(L.door.x, -0.1, L.door.y + RoomPlan.wall + 0.35)))      # Schwelle
	# Wände
	var plain := Quads.new()
	var special := Quads.new()
	var chosen := _accent_wall(L) if look.has("accent") else -1
	for i in L.walls.size():
		var wl: Dictionary = L.walls[i]
		var next: Dictionary = L.walls[(i + 1) % L.walls.size()]
		var last: Dictionary = L.walls[(i + L.walls.size() - 1) % L.walls.size()]
		if wl["tag"] == "vorn":
			continue
		var n3 := Vector3(wl["n"].x, 0, wl["n"].y)
		var a := Vector3(wl["a"].x, 0, wl["a"].y)
		var c := a + Vector3(wl["t"].x, 0, wl["t"].y) * float(wl["len"])
		(special if i == chosen else plain).wall(a, c, h, n3)
		# Körper 10 cm nach außen, an Ecken, die in den Raum ragen, nicht länger als die Wand
		var e0 := 0.1 if (last["t"] as Vector2).cross(wl["t"]) > 0.1 else 0.0
		var e1 := 0.1 if (wl["t"] as Vector2).cross(next["t"]) > 0.1 else 0.0
		var line: Transform3D = wl["xf"]
		RoomKit.add_solid(Vector3(float(wl["len"]) + e0 + e1, h, 0.1), line * Transform3D(Basis.IDENTITY, Vector3((float(wl["len"]) + e1 - e0) * 0.5, h * 0.5, -0.05)))
		_trims(L, line, float(wl["len"]), h, trim)
		var t3 := Vector3(wl["t"].x, 0, wl["t"].y)
		var mid := (a + c) * 0.5
		var long := float(wl["len"])
		for y: float in [0.034, h - 0.004]:
			L.m._strip(mid + Vector3(0, y, 0), t3, n3, long, 0.42, 0.4 if y < 1.0 else 0.32)
		L.m._strip(mid + n3 * 0.034, t3, Vector3.UP, long, 0.34, 0.28)
		L.m._strip(mid + n3 * 0.004 + Vector3(0, h, 0), t3, Vector3.DOWN, long, 0.42, 0.24)
		if e1 > 0.0:
			L.m._strip(c + n3 * 0.004 + Vector3(0, h * 0.5, 0), Vector3.UP, -t3, h, 0.42, 0.28)
		if e0 > 0.0:
			L.m._strip(a + n3 * 0.004 + Vector3(0, h * 0.5, 0), Vector3.UP, t3, h, 0.42, 0.28)
	_front(L, plain, h, trim, mats["wall"])
	# Säulen und Türstürze
	for q: Array in L.plan.get("columns", []):
		var s := float(q[2])
		var pts := RoomLayout.rect(Vector2(q[0], q[1]), Vector2(s, s), 0.0)
		for k in 4:
			var p := pts[k]
			var r := pts[(k + 1) % 4]
			var n := (r - p).orthogonal().normalized() * -1.0
			if n.dot((p + r) * 0.5 - Vector2(q[0], q[1])) < 0.0:
				n = -n
			plain.wall(Vector3(p.x, 0, p.y), Vector3(r.x, 0, r.y), h, Vector3(n.x, 0, n.y))
		RoomKit.add_solid(Vector3(s * 2.0, h, s * 2.0), Transform3D(Basis.IDENTITY, Vector3(q[0], h * 0.5, q[1])))
		L.b.box(Vector3(s * 2.0 + 0.04, 0.1, s * 2.0 + 0.04), Vector3(q[0], 0.05, q[1]), trim)
		L.m.shade(Vector3(q[0], 0.032, q[1]), Vector2.ONE * (s * 2.0 + 0.3), 0.15, 0.5)
	for q: Array in L.plan.get("lintels", []):
		var x := (float(q[0]) + float(q[2])) * 0.5
		var z := (float(q[1]) + float(q[3])) * 0.5
		var wide := absf(float(q[2]) - float(q[0]))
		var thick := absf(float(q[3]) - float(q[1]))
		if L.h - DOOR_H > 0.1:
			for s: float in [-1.0, 1.0]:
				plain.quad(Vector3(x - s * wide * 0.5, DOOR_H, z + s * thick * 0.5), Vector3(s * wide, 0, 0), Vector3(0, h - DOOR_H, 0), Vector3(0, 0, s))
			plain.quad(Vector3(x - wide * 0.5, DOOR_H, z - thick * 0.5), Vector3(wide, 0, 0), Vector3(0, 0, thick), Vector3.DOWN)
			RoomKit.add_solid(Vector3(wide, h - DOOR_H, thick), Transform3D(Basis.IDENTITY, Vector3(x, (h + DOOR_H) * 0.5, z)))
		for s: float in [-1.0, 1.0]:                       # Zarge
			L.b.box(Vector3(0.05, DOOR_H, thick + 0.06), Vector3(x + s * (wide * 0.5 - 0.02), DOOR_H * 0.5, z), trim.lightened(0.1))
		L.b.box(Vector3(wide, 0.06, thick + 0.06), Vector3(x, DOOR_H - 0.02, z), trim.lightened(0.1))
	plain.commit(L, mats["wall"], "Waende")
	special.commit(L, mats["accent"], "Wand_besonders")


## Die Wand in anderer Farbe: die, auf die man beim Hereinkommen schaut.
static func _accent_wall(L: RoomLayout) -> int:
	var best := -1
	var score := 0.0
	for i in L.walls.size():
		var wl: Dictionary = L.walls[i]
		var mid: Vector2 = (wl["a"] as Vector2) + (wl["t"] as Vector2) * float(wl["len"]) * 0.5
		var s := float(wl["len"]) * (1.4 if wl["tag"] == "hinten" else 0.7) * (1.0 if L.sees(L.door + Vector2(0, -0.3), mid + (wl["n"] as Vector2) * 0.1) else 0.2)
		if wl["tag"] != "vorn" and s > score:
			score = s
			best = i
	return best


static func material(style: Dictionary, way := Vector4.ZERO) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = "huelle"
	m.shader = preload("res://shaders/shop_shell.gdshader")
	m.set_shader_parameter("spuren_bild", load(ShopModels.DIR + "spuren.png"))
	m.set_shader_parameter("oberflaechen", load(ShopModels.DIR + "oberflaechen.jpg"))
	m.set_shader_parameter("putz", load("res://assets/materials/farbe.jpg"))
	m.set_shader_parameter("putz_relief", load("res://assets/materials/flaeche.jpg"))
	for key: String in style:
		m.set_shader_parameter(key, style[key])
	if way.w > 0.0:
		m.set_shader_parameter("weg", way)
	return m


static func _flat(L: RoomLayout, pts: PackedVector2Array, tri: PackedInt32Array, y: float, n: Vector3, mat: Material) -> void:
	var q := Quads.new()
	for p in pts:
		q.pos.append(Vector3(p.x, y, p.y))
		q.nor.append(n)
	for i in range(0, tri.size(), 3):
		var a := q.pos[tri[i]]
		var up := (q.pos[tri[i + 1]] - a).cross(q.pos[tri[i + 2]] - a).y > 0.0
		# Godot zeichnet Dreiecke im Uhrzeigersinn
		if up == (n.y > 0.0):
			q.idx.append_array([tri[i], tri[i + 2], tri[i + 1]])
		else:
			q.idx.append_array([tri[i], tri[i + 1], tri[i + 2]])
	q.commit(L, mat, "Boden" if n.y > 0.0 else "Decke")


static func _ground_edge(L: RoomLayout, mat: Material) -> void:
	var f: Array = L.plan["front"]
	var q := Quads.new()
	q.quad(Vector3(float(f[0]), -0.15, L.d * 0.5 + RoomPlan.wall), Vector3(float(f[1]) - float(f[0]), 0, 0), Vector3(0, 0.18, 0), Vector3.BACK)
	q.commit(L, mat, "Schwelle")


static func _slab(part: PackedVector2Array, y0: float, y1: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in part:
		out.append(Vector3(p.x, y0, p.y))
		out.append(Vector3(p.x, y1, p.y))
	return out


static func _trims(L: RoomLayout, line: Transform3D, length: float, h: float, c: Color) -> void:
	L.b.push(line.origin, line.basis.get_euler().y)
	L.b.box(Vector3(length, 0.1, 0.03), Vector3(length * 0.5, 0.05, 0.015), c)
	L.b.box(Vector3(length, 0.07, 0.05), Vector3(length * 0.5, h - 0.035, 0.025), c.lightened(0.1))
	L.b.pop()


## Vorderwand: Stücke zwischen den Öffnungen, Scheiben und Fensterbänke. Die Laibungen gehören zur Wand.
static func _front(L: RoomLayout, q: Quads, h: float, trim: Color, _wall: Material) -> void:
	var plan := L.plan
	var v := RoomPlan.wall
	var z := L.d * 0.5
	var sill := float(plan["sill"])
	var head := float(plan["head"])
	var f: Array = plan["front"]
	var x0 := float(f[0])
	var x1 := float(f[1])
	var gaps: Array = (plan["spans"] as Array).duplicate()
	gaps.append([L.door.x - float(plan["door_w"]) * 0.5, L.door.x + float(plan["door_w"]) * 0.5, true])
	gaps.sort_custom(func(p: Array, r: Array) -> bool: return float(p[0]) < float(r[0]))
	var solid := func(a: float, c: float, y0: float, y1: float) -> void:
		q.quad(Vector3(c, y0, z), Vector3(a - c, 0, 0), Vector3(0, y1 - y0, 0), Vector3.FORWARD)
		RoomKit.add_solid(Vector3(c - a, y1 - y0, v), Transform3D(Basis.IDENTITY, Vector3((a + c) * 0.5, (y0 + y1) * 0.5, z + v * 0.5)))
	var wide := func(a: float, c: float, y0: float, y1: float) -> void:
		RoomKit.add_solid(Vector3(c - a, y1 - y0, v), Transform3D(Basis.IDENTITY, Vector3((a + c) * 0.5, (y0 + y1) * 0.5, z + v * 0.5)))
	solid.call(x0, x1, head, h)
	wide.call(x0 - 0.1, x0, 0.0, h)
	wide.call(x1, x1 + 0.1, 0.0, h)
	var x := x0
	for g: Array in gaps + [[x1, x1]]:
		var a := float(g[0])
		var c := float(g[1])
		if a - x > 0.005:
			solid.call(x, a, 0.0, head)
			L.b.box(Vector3(a - x, 0.1, 0.03), Vector3((x + a) * 0.5, 0.05, z - 0.015), trim)
		if c - a > 0.05:
			var low := 0.0 if g.size() == 3 else sill
			for s: float in [1.0, -1.0]:                   # Laibung links und rechts, oben
				var at := a if s > 0.0 else c
				q.quad(Vector3(at, low, z + (v if s > 0.0 else 0.0)), Vector3(0, 0, -s * v), Vector3(0, head - low, 0), Vector3(s, 0, 0))
			q.quad(Vector3(a, head, z), Vector3(c - a, 0, 0), Vector3(0, 0, v), Vector3.DOWN)
			if g.size() == 2:
				solid.call(a, c, 0.0, sill)
				L.b.box(Vector3(c - a + 0.04, 0.04, v + 0.06), Vector3((a + c) * 0.5, sill + 0.005, z + v * 0.5 - 0.03), trim.lightened(0.25))
				RoomKit.glass(L.root, Vector3(c - a, head - sill - 0.02, 0.02), Vector3((a + c) * 0.5, (sill + head) * 0.5 + 0.01, z + v + RoomKit.GLASS_OUT))
		x = maxf(x, c)
	L.b.box(Vector3(x1 - x0, 0.07, 0.05), Vector3((x0 + x1) * 0.5, h - 0.035, z - 0.025), trim.lightened(0.1))
	L.b.box(Vector3(float(plan["door_w"]) - 0.1, 0.02, 0.7), Vector3(L.door.x, 0.032, z - 0.42), Color(0.2, 0.2, 0.22), 0.0, false)   # Fußmatte


## Sammler für ebene Flächen.
class Quads:
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var idx := PackedInt32Array()

	## Rechteck aus Ecke und zwei Kanten, sichtbar von der Seite, in die `n` zeigt.
	func quad(at: Vector3, u: Vector3, v: Vector3, n: Vector3) -> void:
		var i := pos.size()
		pos.append_array([at, at + u, at + u + v, at + v])
		nor.append_array([n, n, n, n])
		if u.cross(v).dot(n) > 0.0:
			idx.append_array([i, i + 2, i + 1, i, i + 3, i + 2])
		else:
			idx.append_array([i, i + 1, i + 2, i, i + 2, i + 3])

	func wall(a: Vector3, c: Vector3, h: float, n: Vector3) -> void:
		quad(a, c - a, Vector3(0, h, 0), n)

	func commit(L: RoomLayout, mat: Material, title: String) -> void:
		if pos.is_empty():
			return
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nor
		arr[Mesh.ARRAY_INDEX] = idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = title
		mi.mesh = am
		mi.material_override = mat
		mi.layers = RoomKit.LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_instance_shader_parameter("spuren", L.m.worn)
		L.root.add_child(mi)

extends RefCounted
## Misst, wie tief die Haut einer Hand in der **sichtbaren** Waffe steckt (nicht in den groben Griffformen): Strahlen in sechs Richtungen zählen die
## Flächen mit Vorzeichen, tief ist der kürzeste Weg ins Freie. Teile, die ineinander stecken, zählen als ein Körper.
## Benutzt von `check_hands.gd`. (Auftrag 66, Rückmeldung „die Hände packen in das Modell der Waffe rein“)

const CELL := 0.004
var grids: Array = [{}, {}, {}]                 # je Achse: Feld -> [Ecken a, b, c]
var box := AABB()


## `item`: der Gegenstand, `scale`: sein Maßstab (nicht aus der Welt gelesen: Das Ego-Bild ist gestaucht), `skip`: Teile, die nicht zählen (Magazin, Verschluss)
func _init(item: Node3D, scale: float, skip: Array = []) -> void:
	var first := true
	for m in item.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or skip.any(func(s: String) -> bool: return String(item.get_path_to(mi)).contains(s)):
			continue
		var xf := Transform3D(Basis().scaled(Vector3.ONE * scale), Vector3.ZERO) * item.global_transform.affine_inverse() * mi.global_transform
		var f := mi.mesh.get_faces()
		for t in range(0, f.size(), 3):
			var tri := [xf * f[t], xf * f[t + 1], xf * f[t + 2]]
			for p: Vector3 in tri:
				box = AABB(p, Vector3.ZERO) if first else box.expand(p)
				first = false
			for ax in 3:
				var u := (ax + 1) % 3
				var v := (ax + 2) % 3
				var u0 := floori(minf(tri[0][u], minf(tri[1][u], tri[2][u])) / CELL)
				var u1 := floori(maxf(tri[0][u], maxf(tri[1][u], tri[2][u])) / CELL)
				var v0 := floori(minf(tri[0][v], minf(tri[1][v], tri[2][v])) / CELL)
				var v1 := floori(maxf(tri[0][v], maxf(tri[1][v], tri[2][v])) / CELL)
				for a in range(u0, u1 + 1):
					for b in range(v0, v1 + 1):
						var k := Vector2i(a, b)
						if not (grids[ax] as Dictionary).has(k):
							grids[ax][k] = []
						(grids[ax][k] as Array).append(tri)


## Tiefe eines Punkts (m, Raum des Gegenstands in echten Metern): 0 = draußen
func depth(p: Vector3) -> float:
	if not box.has_point(p):
		return 0.0
	var best := 9.0
	for ax in 3:
		var u := (ax + 1) % 3
		var v := (ax + 2) % 3
		var hits: Array = []
		for tri: Array in (grids[ax] as Dictionary).get(Vector2i(floori(p[u] / CELL), floori(p[v] / CELL)), []):
			var a: Vector3 = tri[0]
			var b: Vector3 = tri[1]
			var c: Vector3 = tri[2]
			var area := (b[u] - a[u]) * (c[v] - a[v]) - (b[v] - a[v]) * (c[u] - a[u])
			if absf(area) < 1e-12:
				continue
			var w1 := ((p[u] - a[u]) * (c[v] - a[v]) - (p[v] - a[v]) * (c[u] - a[u])) / area
			var w2 := ((b[u] - a[u]) * (p[v] - a[v]) - (b[v] - a[v]) * (p[u] - a[u])) / area
			if w1 < 0.0 or w2 < 0.0 or w1 + w2 > 1.0:
				continue
			hits.append([a[ax] + w1 * (b[ax] - a[ax]) + w2 * (c[ax] - a[ax]) - p[ax], 1 if area > 0.0 else -1])
		hits.sort_custom(func(q: Array, r: Array) -> bool: return q[0] < r[0])
		var up := 0
		for h in hits:
			up += int(h[1]) if float(h[0]) > 0.0 else 0
		if up == 0:
			return 0.0                                  # in dieser Richtung liegt gleich viel rein wie raus: draußen
		var n := up
		for h in hits:
			if float(h[0]) > 0.0:
				n -= int(h[1])
				if n == 0:
					best = minf(best, float(h[0]))
					break
		n = up
		for q in range(hits.size() - 1, -1, -1):
			if float(hits[q][0]) <= 0.0:
				n += int(hits[q][1])
				if n == 0:
					best = minf(best, -float(hits[q][0]))
					break
	return best if best < 8.0 else 0.0


## Tiefste Stelle der Haut: {depth (m), at (Raum des Gegenstands), hand (Raum der Hand in Ruhe), bone}. `to_item`: Hand -> Gegenstand
func deepest(sk: Skeleton3D, to_item: Transform3D) -> Dictionary:
	var arr := ((sk.get_node("Hand") as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := floori(float(bs.size()) / vs.size())
	var mats: Array = []
	for b in sk.get_bone_count():
		mats.append(to_item * HandGrip.bone_xf(sk, b) * sk.get_bone_global_rest(b).affine_inverse())
	var out := {"depth": 0.0, "at": Vector3.ZERO, "hand": Vector3.ZERO, "bone": -1}
	for k in range(0, vs.size(), 2):
		if vs[k].z > 0.02:
			continue
		var p := Vector3.ZERO
		for q in per:
			if ws[k * per + q] > 0.0:
				p += ((mats[bs[k * per + q]] as Transform3D) * vs[k]) * ws[k * per + q]
		var d := depth(p)
		if d > float(out["depth"]):
			d = _shortest(p, d)
		if d > float(out["depth"]):
			out = {"depth": d, "at": p, "hand": vs[k], "bone": bs[k * per]}
	return out


## Kürzester Weg ins Freie, auch schräg (die sechs Achsen allein überschätzen an Kanten): Kugeln in Schritten von 0,5 mm um den Punkt
func _shortest(p: Vector3, most: float) -> float:
	var r := 0.0005
	while r < most:
		for x in range(-2, 3):
			for y in range(-2, 3):
				for z in range(-2, 3):
					if maxi(absi(x), maxi(absi(y), absi(z))) == 2 and depth(p + Vector3(x, y, z).normalized() * r) == 0.0:
						return r
		r += 0.0005
	return most

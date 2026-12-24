extends SceneTree
## Prüft die Modelle der eigenen Wohnung und ihre Lage (Auftrag 67, docs/wohnung.md). Ohne Bild, ohne Stadt, Sekunden:
##
##   godot --headless --path godot --script tools/check_home_models.gd
##
## 1. Maße: Türen, Möbel und Geräte haben echte Größen, jedes Modell bleibt im Budget und hat eine einfachere Stufe.
## 2. Lage: Jedes Stück berührt Boden, Wand, Decke oder ein anderes Stück, das selbst Halt hat (über Ketten). Sonst schwebt es. Nichts ragt durch
##    eine Wand.
## 3. Treppe: Modell (tools/home_bau.py) und Wände (home_stairs.gd) rechnen mit denselben Zahlen, die Stufen sind begehbar hoch.
## 4. Budget je Raum. `--kreuzt=1` listet Stücke, die ineinander stecken (zum Ansehen, kein Fehler: Bettzeug, Töpfe mit Erde …).
## Lose Teile innerhalb eines Modells findet tools/check_shop_joints.py (zimmer, kueche, bau).

const B := preload("res://scripts/home/home_balance.gd")
const ROOMS := ["bau", "room", "kitchen", "bath", "lamp_room_on", "lamp_room_off", "lamp_kitchen_on", "lamp_kitchen_off", "lamp_bath_on", "lamp_bath_off"]
const TRIS_MODEL := 8000
const TRIS_WIDE := 13000
const TRIS_ROOM := 260000
const SLACK := 0.012
const OUT := 0.03                                    # so weit darf ein Stück in den Putz reichen
## Modell: [Achse, kleinstes, größtes Maß in m]
const SIZES := {
	"bau_tuer_wohnung": ["y", 2.05, 2.15], "bau_tuer_kueche": ["y", 2.0, 2.1], "bau_tuer_bad": ["y", 2.0, 2.1], "bau_haustuer": ["y", 2.15, 2.3],
	"bau_tor_fuss": ["y", 2.4, 2.5], "bau_gelaender": ["y", 3.8, 4.4], "bau_treppe": ["y", 3.2, 3.4], "bau_kammertuer": ["y", 1.55, 1.75],
	"bau_schalter": ["x", 0.07, 0.09], "bau_briefkasten0": ["x", 0.28, 0.34],
}

var _ok := 0
var _bad := 0
var _cache := {}


func ok(cond: bool, text: String) -> void:
	if cond:
		_ok += 1
	else:
		_bad += 1
		print("  FEHLER ", text)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cross := OS.get_cmdline_user_args().has("--kreuzt=1")
	ShopModels.warm()
	var home: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/placement.json")) as Dictionary)["home"]
	_models()
	_stairs()
	var sh := HomeShell.new()
	HomeBuilder.shell(sh, home)
	var box := Node3D.new()
	root.add_child(box)
	sh.commit(box, "Huelle")
	var walls: Array[TriangleMesh] = []
	for n: MeshInstance3D in box.find_children("*", "MeshInstance3D", true, false):
		walls.append(n.mesh.generate_triangle_mesh())
	var puts: Array = []
	var where: Array[String] = []
	for at: String in ROOMS:
		ShopModels.protocol = []
		var made: Array = HomeRooms.make(at, home)
		for p: Array in ShopModels.protocol:
			if not at.ends_with("_off"):
				puts.append(p)
				where.append(at)
		_budget(at, made[0], ShopModels.protocol)
		_bodies(at, made[1], ShopModels.protocol)
		ShopModels.protocol = null
		(made[0] as Node).free()
	_places(puts, where, walls)
	if cross:
		_cross(puts, where)
	print("check_home_models: %d ok, %d Fehler" % [_ok, _bad])
	quit(1 if _bad > 0 else 0)


func _models() -> void:
	for key: String in SIZES:
		if not ShopModels.has(key):
			ok(false, "Modell fehlt: " + key)
			continue
		var v: Array = SIZES[key]
		var size: Vector3 = ShopModels.size_of(key).size
		var m := size.x if v[0] == "x" else (size.y if v[0] == "y" else size.z)
		ok(m >= v[1] and m <= v[2], "%s: Maß %s = %.3f m, erwartet %.2f bis %.2f" % [key, v[0], m, v[1], v[2]])
	for key: String in ShopModels._lib.keys():
		if not key.substr(0, 3) in ["bau", "wz_", "wk_", "wb_"]:
			continue
		var tris: int = ShopModels.triangles_of(key)
		var size := ShopModels.size_of(key).size
		var most := TRIS_WIDE if maxf(size.x, maxf(size.y, size.z)) >= 0.9 else TRIS_MODEL
		ok(tris > 0 and tris <= most, "%s: %d Dreiecke (höchstens %d)" % [key, tris, most])
		var i := ShopModels.info(key)
		if tris > 1500:
			ok(int(i.get("far", tris)) * 3 <= tris, "%s: ferne Stufe hat %s von %d Dreiecken" % [key, i.get("far", "keine"), tris])
		if i.has("ground"):
			ok(absf(ShopModels.size_of(key).position.y) < SLACK, "%s: unterster Punkt %.3f statt 0" % [key, ShopModels.size_of(key).position.y])


func _stairs() -> void:
	var m: Array = ShopModels.info("bau_treppe").get("marks", {}).get("masse", [])
	var S := HomeStairs
	var want := [S.INNER, S.OUTER, S.LOW, S.BEND, S.HIGH, S.GOING, S.RISE, S.LANDING]
	ok(m.size() == want.size(), "Treppe: Modell nennt seine Maße nicht")
	for i in mini(m.size(), want.size()):
		ok(absf(float(m[i]) - float(want[i])) < 0.001, "Treppe: Modell und home_stairs.gd sind verschieden (Wert %d: %s, %s)" % [i, m[i], want[i]])
	ok(S.RISE <= 0.2 and S.GOING >= 0.24, "Treppe: Stufen %.3f hoch, %.2f tief" % [S.RISE, S.GOING])


func _budget(at: String, node: Node, placed: Array) -> void:
	var tris := 0
	var meshes := 0
	for n in node.find_children("*", "GeometryInstance3D", true, false):
		if String(n.name).begins_with("Fern_"):
			continue
		if n is MultiMeshInstance3D:
			meshes += 1
			tris += _tris((n as MultiMeshInstance3D).multimesh.mesh) * (n as MultiMeshInstance3D).multimesh.instance_count
		elif n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			meshes += 1
			tris += _tris((n as MeshInstance3D).mesh)
	print("  %-18s %4d Stücke  %3d Netze  %7d Dreiecke" % [at, placed.size(), meshes, tris])
	ok(tris <= TRIS_ROOM, "%s: %d Dreiecke (höchstens %d)" % [at, tris, TRIS_ROOM])


## Unsichtbare Körper liegen dort, wo ein Modell steht: Mitte in der Hülle eines Stücks desselben Raums (oder in der eines Ausbauteils).
func _bodies(at: String, b: RoomBatch, placed: Array) -> void:
	for q: Array in b._solids:
		var c := (q[1] as Transform3D).origin
		var near := INF
		for p: Array in placed:
			var box := (p[1] as Transform3D) * ShopModels.size_of(p[0])
			near = minf(near, c.distance_to(c.clamp(box.position, box.end)))
		ok(near < 0.3, "%s: Körper %s steht %.2f m neben jedem Modell" % [at, q[0], near])


func _tris(m: Mesh) -> int:
	return m.get_faces().size() / 3


## Halt über Ketten: erst alles, was die Hülle berührt, dann alles, was daran hängt.
func _places(puts: Array, where: Array[String], walls: Array[TriangleMesh]) -> void:
	var boxes: Array[AABB] = []
	var held: Array[bool] = []
	for p: Array in puts:
		boxes.append((p[1] as Transform3D) * ShopModels.size_of(p[0]))
		held.append(false)
	var todo: Array[int] = []
	for i in puts.size():
		if String(puts[i][0]).begins_with("bau_"):        # Ausbau sitzt an der Hülle oder am Häuserblock (Fenster)
			held[i] = true
			todo.append(i)
			continue
		for w in walls:
			if _touch(_pts(puts[i]), w, Transform3D.IDENTITY):
				held[i] = true
				todo.append(i)
				break
	while not todo.is_empty():
		var j: int = todo.pop_back()
		var inv := (puts[j][1] as Transform3D).affine_inverse()
		for i in puts.size():
			if held[i] or not boxes[j].grow(SLACK).intersects(boxes[i]):
				continue
			if _touch(_pts(puts[i]), _tm(puts[j][0]), inv) or _touch(_pts(puts[j]), _tm(puts[i][0]), (puts[i][1] as Transform3D).affine_inverse()):
				held[i] = true
				todo.append(i)
	for i in puts.size():
		var c := B.FLAT.affine_inverse() * boxes[i].get_center()
		ok(held[i], "%s: %s schwebt bei (%.2f %.2f %.2f)" % [where[i], puts[i][0], c.x, boxes[i].position.y, c.z])
		if not String(puts[i][0]).begins_with("bau_"):
			var far := _outside(_pts(puts[i]))
			ok(far < OUT, "%s: %s ragt %.0f mm aus dem Raum" % [where[i], puts[i][0], far * 1000.0])


## Berührt einer der Punkte die Fläche? Kurze Strecken in sechs Richtungen.
func _touch(pts: PackedVector3Array, tm: TriangleMesh, inv: Transform3D) -> bool:
	for p in pts:
		for d: Vector3 in [Vector3.DOWN, Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			if not tm.intersect_segment(inv * (p - d * SLACK * 0.5), inv * (p + d * SLACK)).is_empty():
				return true
	return false


## Punkte eines Stücks im Haus, höchstens rund 260: immer dabei sind die äußersten.
func _pts(put: Array) -> PackedVector3Array:
	var id := "p%s%s" % [put[0], put[1]]
	if _cache.has(id):
		return _cache[id]
	var out := PackedVector3Array()
	var vs := _verts(put[0])
	var ends := {}
	for a in 6:
		var best := -INF
		for v in vs:
			var q := v[a / 2] * (1.0 if a % 2 == 0 else -1.0)
			if q > best:
				best = q
				ends[a] = v
	for v: Vector3 in ends.values():
		out.append((put[1] as Transform3D) * v)
	var step := maxi(vs.size() / 250, 1)
	for k in range(0, vs.size(), step):
		out.append((put[1] as Transform3D) * vs[k])
	_cache[id] = out
	return out


## Wie weit reicht ein Stück durch die Wände der Wohnung? Gerechnet im Grundriss (Zimmer mit Schräge, Küche, Bad), Fensternischen zählen mit.
func _outside(pts: PackedVector3Array) -> float:
	var areas := [
		PackedVector2Array([Vector2(B.ROOM_X0, B.ROOM_Z0), Vector2(B.SPLIT_X, B.ROOM_Z0), Vector2(B.SPLIT_X, 0.58), Vector2(B.SLANT.x, B.ROOM_Z1), Vector2(B.ROOM_X0, B.ROOM_Z1)]),
		PackedVector2Array([Vector2(B.KITCHEN_X0, B.KITCHEN_Z0), Vector2(B.KITCHEN_X1, B.KITCHEN_Z0), Vector2(B.KITCHEN_X1, B.KITCHEN_Z1 + 0.3), Vector2(B.KITCHEN_X0, B.KITCHEN_Z1 + 0.3)]),
		PackedVector2Array([Vector2(B.BATH_X0, B.KITCHEN_Z0), Vector2(B.END_X, B.KITCHEN_Z0), Vector2(B.END_X, B.KITCHEN_Z1), Vector2(B.BATH_X0, B.KITCHEN_Z1)]),
	]
	var inv := B.FLAT.affine_inverse()
	var best := INF
	for a: PackedVector2Array in areas:
		var worst := 0.0
		for p in pts:
			var l := inv * p
			var q := Vector2(l.x, l.z)
			if Geometry2D.is_point_in_polygon(q, a):
				continue
			var near := INF
			for k in a.size():
				near = minf(near, q.distance_to(Geometry2D.get_closest_point_to_segment(q, a[k], a[(k + 1) % a.size()])))
			worst = maxf(worst, near)
		best = minf(best, worst)
	return best


## Stücke, deren Kanten tief durch ein anderes laufen.
func _cross(puts: Array, where: Array[String]) -> void:
	var seen := {}
	for i in puts.size():
		var vs := _verts(puts[i][0])
		var xi: Transform3D = puts[i][1]
		var bi := xi * ShopModels.size_of(puts[i][0])
		for j in puts.size():
			if i == j or not bi.intersects((puts[j][1] as Transform3D) * ShopModels.size_of(puts[j][0])):
				continue
			var inv := (puts[j][1] as Transform3D).affine_inverse() * xi
			var tm := _tm(puts[j][0])
			var n := 0
			for k in range(0, vs.size() - 2, 3 * maxi(vs.size() / 3000, 1)):
				var a := inv * vs[k]
				var b := inv * vs[k + 1]
				var hit := tm.intersect_segment(a, b)
				if not hit.is_empty() and minf((hit["position"] as Vector3).distance_to(a), (hit["position"] as Vector3).distance_to(b)) > 0.012:
					n += 1
			if n > 2:
				seen["%s: %s durch %s" % [where[i], puts[i][0], puts[j][0]]] = n
	for s: String in seen:
		print("  kreuzt  %s (%d)" % [s, seen[s]])


func _tm(key: String) -> TriangleMesh:
	if not _cache.has(key):
		_cache[key] = (ShopModels._lib[key]["mesh"] as Mesh).generate_triangle_mesh()
	return _cache[key]


func _verts(key: String) -> PackedVector3Array:
	if not _cache.has("v" + key):
		_cache["v" + key] = (ShopModels._lib[key]["mesh"] as Mesh).get_faces()
	return _cache["v" + key]

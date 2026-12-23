extends SceneTree
## Prüft die Modelle der Läden und ihre Lage im Raum (Auftrag 64, docs/laeden-innen.md). Ohne Bild, ohne Stadt, Sekunden:
##
##   godot --headless --path godot --script tools/check_shop_models.gd [-- --raeume=doener,kneipe]
##
## 1. Maße: bekannte Dinge haben ihre echte Größe, Standmodelle stehen auf 0, jedes Modell bleibt im Budget und hat eine einfachere Stufe.
## 2. Räume: Jedes aufgestellte Stück steht auf dem Boden, liegt auf einem anderen, hängt an Wand oder Decke. Sonst schwebt es.
## 3. Budget je Raum: Netze, Dreiecke, Lampen, Bauzeit.
## Lose Teile innerhalb eines Modells findet tools/check_shop_joints.py.

const RoomsScript = preload("res://scripts/shops/interiors/rooms.gd")
const RAEUME := ["doener", "imbiss", "nudel", "baeckerei", "baeckerei_cafe", "cafe", "kneipe", "kiosk", "spaeti", "supermarkt"]
const TRIS_MODEL := 8000                              # Einzelstück
const TRIS_WIDE := 13000                              # ganze Möbel ab 0,9 m samt Ware (Obststand, Brillenwand, Kleiderstange)
const TRIS_ROOM := 260000
const LAMPS := 14
const SLACK := 0.012                                  # so viel Luft fällt nicht auf
## Modell: [Achse, kleinstes, größtes Maß in m]
const SIZES := {
	"theke_holz": ["y", 0.93, 0.97], "kasse": ["x", 0.38, 0.46], "kartengeraet": ["y", 0.12, 0.2], "doener_grill": ["y", 0.8, 1.15],
	"doener_messer": ["x", 0.3, 0.7], "salattheke": ["y", 1.2, 1.42], "fladenbrot": ["x", 0.24, 0.34], "pizza_salami": ["x", 0.26, 0.36],
	"pizzakartons": ["x", 0.31, 0.36], "fritteuse": ["y", 0.85, 1.2], "koelsch": ["y", 0.14, 0.17], "kranz": ["x", 0.24, 0.36],
	"bierdeckel": ["x", 0.09, 0.11], "zapfanlage": ["y", 0.45, 0.75], "dartscheibe": ["y", 0.45, 0.8], "spielautomat": ["y", 1.5, 2.0],
	"musikbox": ["y", 1.3, 1.65], "fass": ["y", 0.8, 1.0], "kuehlschrank_getraenke": ["y", 1.8, 2.1], "barhocker": ["y", 0.7, 0.85],
	"stuhl_holz": ["y", 0.8, 0.95], "tisch_holz": ["y", 0.72, 0.78], "winkekatze": ["y", 0.12, 0.3],
}

var _ok := 0
var _bad := 0


func ok(cond: bool, text: String) -> void:
	if cond:
		_ok += 1
	else:
		_bad += 1
		print("  FEHLER ", text)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rooms := RAEUME
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--raeume="):
			rooms = Array(a.substr(9).split(","))
	ShopModels.warm()
	_models()
	for r: String in rooms:
		for sd: int in [7, 4711]:
			_room(r, sd)
			await process_frame
	print("check_shop_models: %d ok, %d Fehler" % [_ok, _bad])
	quit(1 if _bad > 0 else 0)


func _models() -> void:
	var all := ShopModels._lib.keys()
	ok(all.size() > 100, "es gibt nur %d Modelle" % all.size())
	for key: String in SIZES:
		if not ShopModels.has(key):
			ok(false, "Modell fehlt: " + key)
			continue
		var v: Array = SIZES[key]
		var size: Vector3 = ShopModels.size_of(key).size
		var m := size.x if v[0] == "x" else (size.y if v[0] == "y" else size.z)
		ok(m >= v[1] and m <= v[2], "%s: Maß %s = %.3f m, erwartet %.2f bis %.2f" % [key, v[0], m, v[1], v[2]])
	for key: String in all:
		var tris: int = ShopModels.triangles_of(key)
		var size := ShopModels.size_of(key).size
		var most := TRIS_WIDE if maxf(size.x, maxf(size.y, size.z)) >= 0.9 else TRIS_MODEL
		ok(tris > 0 and tris <= most, "%s: %d Dreiecke (höchstens %d)" % [key, tris, most])
		var i := ShopModels.info(key)
		if tris > 1500:
			ok(int(i.get("far", tris)) * 3 <= tris, "%s: ferne Stufe hat %s von %d Dreiecken" % [key, i.get("far", "keine"), tris])
		if i.has("ground"):
			ok(absf(ShopModels.size_of(key).position.y) < SLACK, "%s: unterster Punkt %.3f statt 0" % [key, ShopModels.size_of(key).position.y])


func _room(kind: String, sd: int) -> void:
	var node := Node3D.new()
	root.add_child(node)
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	ShopModels.protocol = []
	var t := Time.get_ticks_usec()
	var info: Dictionary = RoomsScript.build(kind, node, "Prüfung", rng, Color(0.7, 0.2, 0.15))
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	var puts: Array = ShopModels.protocol
	ShopModels.protocol = null
	if puts.is_empty():
		print("  %-15s noch ohne neue Modelle" % kind)
		node.queue_free()
		return
	var w := float(info["w"])
	var d := float(info["d"])
	var h := ShopBalance.ROOM_HEIGHT
	for n in node.get_children():                       # die Decke liegt oft tiefer als die Raumhülle
		if n is MeshInstance3D and (n as MeshInstance3D).material_override != null and (n as MeshInstance3D).material_override.resource_name == "huelle_ceil":
			h = minf(h, ((n as MeshInstance3D).transform * (n as MeshInstance3D).get_aabb()).position.y)
	h = float(info.get("h", h))                         # Räume mit der Hülle aus RoomKit nennen ihre Deckenhöhe selbst
	var boxes: Array[AABB] = []
	for p: Array in puts:
		boxes.append((p[1] as Transform3D) * ShopModels.size_of(p[0]))
	var floating := {}
	for i in puts.size():
		var gap := _support(i, puts, boxes, w, d, h)
		if gap > 0.0:
			floating["%s bei (%.2f %.2f %.2f)" % [puts[i][0], boxes[i].get_center().x, boxes[i].position.y, boxes[i].get_center().z]] = true
		ok(boxes[i].position.y > -0.05 and boxes[i].end.y < h + 0.06, "%s: %s steckt in Boden oder Decke (%.2f bis %.2f)" % [kind, puts[i][0], boxes[i].position.y, boxes[i].end.y])
		ok(absf(boxes[i].get_center().x) < w * 0.5 + 0.02 and absf(boxes[i].get_center().z) < d * 0.5 + 0.05, "%s: %s steht außerhalb des Raums" % [kind, puts[i][0]])
	for f: String in floating:
		ok(false, "%s: schwebt, %s" % [kind, f])
	ok(floating.is_empty(), "%s: %d Stücke schweben" % [kind, floating.size()])
	var meshes := 0
	var lamps := 0
	var tris := 0
	for n in node.find_children("*", "", true, false):
		if n is Light3D:
			lamps += 1
			ok(not (n as Light3D).shadow_enabled, "%s: Lampe mit Schatten" % kind)
		elif n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			meshes += 1
			if not String(n.name).begins_with("Fern_"):
				tris += _tris((n as MeshInstance3D).mesh)
		elif n is MultiMeshInstance3D:
			meshes += 1
			tris += _tris((n as MultiMeshInstance3D).multimesh.mesh) * (n as MultiMeshInstance3D).multimesh.instance_count
	print("  %-15s %4d Stücke  %3d Netze  %7d Dreiecke  %2d Lampen  %5.1f ms" % [kind, puts.size(), meshes, tris, lamps, ms])
	ok(tris <= TRIS_ROOM, "%s: %d Dreiecke (höchstens %d)" % [kind, tris, TRIS_ROOM])
	ok(lamps <= LAMPS, "%s: %d Lampen (höchstens %d)" % [kind, lamps, LAMPS])
	node.queue_free()


func _tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var am := m as ArrayMesh
		if am == null:
			n += m.get_faces().size() / 3
			break
		var idx := am.surface_get_array_index_len(s)
		n += (idx if idx > 0 else am.surface_get_array_len(s)) / 3
	return n


## 0 = hat Halt, sonst 1. Halt: Boden, Decke, Wand oder die Oberfläche eines anderen Stücks dicht unter der Unterseite.
func _support(i: int, puts: Array, boxes: Array[AABB], w: float, d: float, h: float) -> float:
	var b := boxes[i]
	if b.position.y < SLACK + 0.01 or b.end.y > h - 0.03:
		return 0.0
	var o: Vector3 = (puts[i][1] as Transform3D).origin  # Wandstücke haben ihren Ursprung an der Wand
	if absf(o.x) > w * 0.5 - 0.03 or absf(o.z) > d * 0.5 - 0.03:
		return 0.0
	# Unterste Punkte des Stücks, von dort ein kurzer Strahl nach unten
	var pts := PackedVector3Array()
	var xf: Transform3D = puts[i][1]
	var vs := _verts(puts[i][0])
	for k in range(0, vs.size() - 2, 3):
		for p: Vector3 in [xf * vs[k], xf * ((vs[k] + vs[k + 1] + vs[k + 2]) / 3.0)]:
			if p.y < b.position.y + 0.006:
				pts.append(p)
	var step := maxi(pts.size() / 24, 1)
	# Was nicht zum Hinstellen gebaut ist (Preisschiene, Schild), darf auch mit dem Rücken (−z) an einem Möbel klemmen
	var clamps := not ShopModels.info(puts[i][0]).has("ground")
	var back := -xf.basis.z.normalized()
	var rear := PackedVector3Array()
	if clamps:
		var bz := ShopModels.size_of(puts[i][0]).position.z
		for k in range(0, vs.size() - 2, 3):
			for q: Vector3 in [vs[k], (vs[k] + vs[k + 1] + vs[k + 2]) / 3.0]:
				if q.z < bz + 0.004:
					rear.append(xf * q)
	var rstep := maxi(rear.size() / 24, 1)
	for j in puts.size():
		if j == i or not boxes[j].grow(SLACK).intersects(b):
			continue
		var tm := _tm(puts[j][0])
		var inv := (puts[j][1] as Transform3D).affine_inverse()
		for k in range(0, pts.size(), step):
			var a := inv * (pts[k] + Vector3(0, 0.03, 0))
			var z := inv * (pts[k] - Vector3(0, SLACK, 0))
			if not tm.intersect_segment(a, z).is_empty():
				return 0.0
		for k in range(0, rear.size(), rstep):
			if not tm.intersect_segment(inv * (rear[k] - back * 0.02), inv * (rear[k] + back * SLACK)).is_empty():
				return 0.0
	return 1.0


var _cache := {}


func _mesh(key: String) -> Mesh:
	return ShopModels._lib[key]["mesh"]


func _tm(key: String) -> TriangleMesh:
	if not _cache.has(key):
		_cache[key] = _mesh(key).generate_triangle_mesh()
	return _cache[key]


func _verts(key: String) -> PackedVector3Array:
	if not _cache.has("v" + key):
		_cache["v" + key] = _mesh(key).get_faces()
	return _cache["v" + key]

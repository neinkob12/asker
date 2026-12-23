class_name ShopFronts
extends Node3D
## Ladenfronten aus einer .bin-Datei von tools/shop_fronts.py bzw. shop_city.py (Auftrag 56). Die Straße ist in Zellen von 48 m geteilt, je Zelle
## und Stufe ein Netz mit einem gemeinsamen Material:
##   fern   wenige Flächen je Laden (Wand, Scheiben, Schildband, Markise), alle beim Start geladen, solange die nahe Stufe fehlt sichtbar
##   nah    alles, ab `ShopBalance.FRONT_LOAD` Metern; ein Thread packt aus und legt das Netz an (wie Godots eigenes Laden im Hintergrund),
##          das Bild danach hängt es nur noch ein
## Je Bild kommt höchstens ein Netz oder ein Körper dazu (Budget: kein Bild wird um mehr als etwa 2 ms länger).
## Dazu Rollgitter und Auslagen der einzelnen Läden (`part`): das eine zeigt sich, solange zu ist, das andere, solange offen ist
## (`ShopFront` im System `shops` entscheidet das).
##
##   var fronts := ShopFronts.new()
##   add_child(fronts)
##   fronts.open("res://data/shop_fronts.bin")          # false, wenn die Datei fehlt oder nicht passt
##   fronts.follow = true                                # lädt selbst nach der Kamera; sonst update(ort) rufen

const VERTEX_BYTES := 8                  # Lage im Kasten: 4 x uint16
const ATTR_BYTES := 8                    # CUSTOM0 (Farbe, Lichtschein) und CUSTOM1 (Normale, Leuchten)
const GROUP := "shop_fronts"
const IDLE_FRAMES := 12                  # so viele Bilder Ruhe, wenn alles geladen ist (im Auto sind das höchstens 6 m)

var items: Array = []                    # je Front: key, shop, kind, x, z, yaw, w, door_x, gate, goods
var tables: Array = []                   # Tische draußen: [x, z, [[x, z] je Stuhl]] (Gäste: life/ambient/street_people.gd)
var pieces: Array = []                   # Auftrag 56: die Stühle und Tische daraus einzeln, siehe „Einzelne Möbel“ unten
var guests: Array = []                   # je Tisch die Sitze der Gäste [{"taken", …}] (setzt street_people.gd), leer = niemand sitzt draußen
var cells: Array = []                    # je Zelle: Kopf aus der Datei, dazu "node", "far_node", "task", "ready"
var follow := false
var tris := 0                            # Dreiecke der gerade geladenen nahen Zellen (Prüfskript)
var last_build_ms := 0.0                 # so lange hielt der letzte Schritt das Bild auf
var worst_build_ms := 0.0
var _data: PackedByteArray
var _base := 0
var _by_key := {}
var _wait := 0
static var _quads := PackedByteArray()   # Indizes für Vierecke, für alle Netze dieselben


func open(path: String) -> bool:
	_data = FileAccess.get_file_as_bytes(path)
	if _data.size() < 8:
		return false
	var length := _data.decode_u32(0)
	if length == 0 or length > _data.size() - 4:
		return false
	var head: Variant = JSON.parse_string(_data.slice(4, 4 + length).get_string_from_utf8())
	if not head is Dictionary or not (head as Dictionary).has("cells"):
		return false
	_base = 4 + length
	cells = head["cells"]
	items = head["items"]
	tables = head.get("tables", [])
	_prepare_quads()
	for c in cells:
		c["node"] = null
		c["task"] = -1
		c["ready"] = {}
		c["far_node"] = null
		if c["far"] is Dictionary:
			c["far_node"] = _instance(c, _mesh(_unpack(c["far"])))
	for it in items:
		_by_key[String(it["key"])] = it
	_prepare_pieces()
	add_to_group(GROUP)
	return true


func item(key: String) -> Dictionary:
	return _by_key.get(key, {})


func _process(_delta: float) -> void:
	_wait -= 1
	if not follow or _wait > 0:
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null and absf(cam.global_position.x) < ShopBalance.FRONT_WORLD:      # in den Innenräumen bleibt draußen alles, wie es ist
		_wait = 2 if update(cam.global_position) else IDLE_FRAMES      # nichts zu laden: seltener nachsehen (Auftrag 56, Leistung)


## Ein Schritt: höchstens ein Netz oder ein Körper. Gibt true zurück, solange noch etwas zu laden ist.
func update(at: Vector3) -> bool:
	var best: Dictionary = {}
	var best_d := INF
	var fresh: Dictionary = {}
	var waiting := 0
	var running := 0
	for c in cells:
		var d := _distance(c, at)
		var node: Node3D = c["node"]
		if node == null and int(c["task"]) >= 0:
			waiting += 1
			if WorkerThreadPool.is_task_completed(int(c["task"])):
				if fresh.is_empty():
					fresh = c
			else:
				running += 1
		elif node == null:
			if d < ShopBalance.FRONT_LOAD:
				waiting += 1
				if d < best_d:
					best_d = d
					best = c
		elif node.get_child_count() == 0 and not (c["solid"] as Array).is_empty():
			waiting += 1
			if fresh.is_empty():
				fresh = c
		elif d > ShopBalance.FRONT_LOAD + ShopBalance.FRONT_KEEP:
			tris -= _tris_of(c["near"])
			node.queue_free()
			c["node"] = null
			if c["far_node"] != null:
				(c["far_node"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not best.is_empty() and running < ShopBalance.FRONT_THREADS:
		best["task"] = WorkerThreadPool.add_task(_load_near.bind(best), false, "Ladenfronten")
	if not fresh.is_empty():
		var t0 := Time.get_ticks_usec()
		_step(fresh)
		last_build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
		worst_build_ms = maxf(worst_build_ms, last_build_ms)
	return waiting > 0


## Im Thread: auspacken. Hauptthread liest "ready" erst, wenn der Auftrag fertig ist.
func _load_near(c: Dictionary) -> void:
	var surface := _unpack(c["near"])
	c["ready"] = {"mesh": _mesh(surface), "runs": _find_runs(c, surface)}


## Erst das Netz, im nächsten Bild die Körper.
func _step(c: Dictionary) -> void:
	if c["node"] != null:
		_solids(c["node"], c["solid"], -(c["node"] as Node3D).position)
		_hide_pieces(c)
		return
	if int(c["task"]) >= 0:
		WorkerThreadPool.wait_for_task_completion(int(c["task"]))
		c["task"] = -1
	if (c["ready"] as Dictionary).is_empty():
		_load_near(c)
	c["node"] = _instance(c, c["ready"]["mesh"])
	_take_runs(c["ready"]["runs"])
	_hide_pieces(c)
	c["ready"] = {}
	tris += _tris_of(c["near"])
	if c["far_node"] != null:                        # die ferne Stufe wirft weiter den Schatten (Auftrag 56, Leistung): die nahe hat zehnmal so viele Dreiecke
		(c["far_node"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		(c["node"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Lädt sofort alles in der Nähe (Start des Spiels, hinter dem Ladebild).
func load_near(at: Vector3) -> void:
	for c in cells:
		if _distance(c, at) < ShopBalance.FRONT_LOAD:
			_finish(c)


func load_all() -> void:
	for c in cells:
		_finish(c)


func _finish(c: Dictionary) -> void:
	if c["node"] == null:
		_step(c)
	if (c["node"] as Node).get_child_count() == 0:
		_step(c)


func _exit_tree() -> void:
	for c in cells:
		if int(c["task"]) >= 0:
			WorkerThreadPool.wait_for_task_completion(int(c["task"]))
			c["task"] = -1


func _distance(c: Dictionary, at: Vector3) -> float:
	var half := ShopBalance.FRONT_CELL / 2.0
	return Vector2(maxf(absf(at.x - float(c["x"])) - half, 0.0), maxf(absf(at.z - float(c["z"])) - half, 0.0)).length()


static func _tris_of(h: Dictionary) -> int:
	return int(h["q"]) * 2 + int(float(h["i"]) / 3.0)


func _instance(c: Dictionary, mesh: ArrayMesh) -> MeshInstance3D:
	var inst := _mesh_node(mesh)
	inst.position = Vector3(float(c["x"]), 0.0, float(c["z"]))
	add_child(inst)
	return inst


static func _mesh(surface: Dictionary) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.set("_surfaces", [surface])
	return m


func _mesh_node(mesh: ArrayMesh) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = Mats.shop_front_mesh()
	return inst


## Tische, Obstkisten, Ständer: Kästen, durch die niemand läuft.
func _solids(inst: Node3D, solids: Array, shift: Vector3) -> void:
	if solids.is_empty():
		return
	var body := StaticBody3D.new()
	body.position = shift
	for s in solids:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(float(s[3]), float(s[4]), float(s[5]))
		shape.shape = box
		shape.position = Vector3(float(s[0]), float(s[1]), float(s[2]))
		shape.rotation.y = float(s[6])
		body.add_child(shape)
	inst.add_child(body)                 # erst mit allen Formen in die Welt: So baut die Physik den Körper nur einmal


## Ein Teil eines Ladens in Laden-Koordinaten (x längs, y hoch, z aus der Wand) als fertiger Knoten mit Kollision: "gate" = das
## heruntergelassene Rollgitter, "goods" = die Auslage vor der Tür. null, wenn der Laden so etwas nicht hat.
func part(key: String, what: String) -> MeshInstance3D:
	var it := item(key)
	if it.is_empty() or not it.get(what) is Dictionary:
		return null
	var h: Dictionary = it[what]
	var inst := _mesh_node(_mesh(_unpack(h)))
	inst.name = {"gate": "Rollgitter", "inner": "Schaufenster"}.get(what, "Auslage")
	inst.position = Vector3(float(it["x"]), 0.0, float(it["z"]))
	inst.rotation.y = float(it["yaw"])
	_solids(inst, h["solid"], Vector3.ZERO)
	if what == "goods":
		for b in inst.get_children():
			b.set_meta("front_goods", key)       # Auftrag 56: Obstkisten lassen sich herausnehmen (`crates_of`)
	return inst


static func _prepare_quads() -> void:
	if not _quads.is_empty():
		return
	var idx := PackedInt32Array()
	idx.resize(ShopBalance.FRONT_QUADS * 3)          # je Viereck 6 Indizes zu 2 Byte, paarweise in ein int32 gelegt
	for k in ShopBalance.FRONT_QUADS:
		var a := k * 4
		idx[k * 3] = a | ((a + 2) << 16)
		idx[k * 3 + 1] = (a + 1) | (a << 16)
		idx[k * 3 + 2] = (a + 3) | ((a + 2) << 16)
	_quads = idx.to_byte_array()


## Aus der Datei fertige Puffer für die Grafikkarte machen (läuft im Thread; `_data` und `_quads` werden nur gelesen).
func _unpack(h: Dictionary) -> Dictionary:
	var n := int(h["n"])
	var q := int(h["q"])
	var rest := int(h["i"])
	var at := _base + int(h["at"])
	var raw := _data.slice(at, at + int(h["len"])).decompress(n * (VERTEX_BYTES + ATTR_BYTES) + rest * 2, FileAccess.COMPRESSION_BROTLI)
	var index := _quads.slice(0, q * 12)
	index.append_array(raw.slice(n * (VERTEX_BYTES + ATTR_BYTES)))
	var b: Array = h["box"]
	return {
		"primitive": Mesh.PRIMITIVE_TRIANGLES,
		"format": FORMAT,
		"vertex_data": raw.slice(0, n * VERTEX_BYTES),
		"attribute_data": raw.slice(n * VERTEX_BYTES, n * (VERTEX_BYTES + ATTR_BYTES)),
		"vertex_count": n,
		"index_data": index,
		"index_count": q * 6 + rest,
		"aabb": AABB(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5])),
	}


const FORMAT := Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1 | Mesh.ARRAY_FORMAT_INDEX \
		| (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
		| Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | (1 << 35)       # 1 << 35: Fassung des Formats seit Godot 4.2


# --- Einzelne Möbel (Auftrag 56) ---
#
# Stühle und Tische stecken im Netz ihrer Zelle. Damit man sie anfassen kann, merkt sich `pieces`, wo ihre Ecken liegen (der Thread sucht sie
# beim ersten Laden der Zelle). `hide_piece` lässt nur diese Ecken in einem Punkt zusammenfallen, das Netz bleibt sonst, wie es ist; den Körper
# macht `PhysProps`. Je Stück: {"kind", "xf" (Welt), "cell", "table", "seat" (-1 beim Tisch), "solid", "runs" [[erste Ecke, Lage]], "variant", "hidden"}

const FLOOR := 0.14                       # Oberkante Gehweg (WALK in tools/shop_fronts.py)
const TABLE_BOX := Vector3(0.7, 0.9, 0.7)      # Kollision eines Tischs
const TABLE_TOPS := [0xCEDADE, 0x425C78]     # Farben der Teile eines Tischs (0xBBGGRR): Platten …
const TABLE_PARTS := [0x403C3C, 0x71787A, 0x243342, 0x16223A]     # … Fuß, Ränder der beiden Platten, Kaffee …
const TABLE_CUP := 0xE6EEF0                  # … und Tasse (tools/shop_fronts.py, table_set)
const CRATE_CORE := [0x233747, 0x1C2F3F]     # Obstkisten: dunkler Kern, das erste Teil von crate_frame (goods_crates, goods_fruit)
const CRATE_FRAME := 256                     # Ecken von Kern, Brettern und Pfosten, danach 8 vom Boden
const FRUIT_VERTS := 84                      # Ecken einer Frucht (ball, 7 x 3 Vierecke)


func _prepare_pieces() -> void:
	for c in cells:
		c["pieces"] = []
	for ti in tables.size():
		var t: Array = tables[ti]
		var at := Vector3(float(t[0]), FLOOR, float(t[1]))
		for c in cells:
			var solid: Array = c["solid"]
			for k in solid.size():
				var s: Array = solid[k]
				if absf(float(s[0]) - at.x) > 0.03 or absf(float(s[2]) - at.z) > 0.03 or absf(float(s[4]) - TABLE_BOX.y) > 0.01:
					continue
				_add_piece(c, "table", Transform3D(Basis(Vector3.UP, float(s[6])), at), ti, -1, k)
				var seats: Array = t[2]
				for ci in seats.size():
					var p := Vector3(float(seats[ci][0]), FLOOR, float(seats[ci][1]))
					_add_piece(c, "chair", Transform3D(Basis(Vector3.UP, atan2(at.x - p.x, at.z - p.z)), p), ti, ci, -1)


func _add_piece(c: Dictionary, kind: String, xf: Transform3D, table: int, seat: int, solid: int) -> void:
	(c["pieces"] as Array).append(pieces.size())
	pieces.append({"kind": kind, "xf": xf, "cell": c, "table": table, "seat": seat, "solid": solid, "runs": [], "variant": 0, "hidden": false})


## Im Thread: welche Ecken des Netzes gehören zu welchem Stück? Nur beim ersten Mal, danach leer. {Nummer: {"runs", "variant"}}
func _find_runs(c: Dictionary, surface: Dictionary) -> Dictionary:
	var out := {}
	var grid := {}                        # Meterraster -> Stücke, die dort liegen können
	for i in c["pieces"]:
		var p: Dictionary = pieces[i]
		if not (p["runs"] as Array).is_empty():
			return {}
		out[i] = {"runs": [], "variant": 0, "last": -2}
		var at := (p["xf"] as Transform3D).origin - Vector3(float(c["x"]), 0.0, float(c["z"]))
		for dx in [-0.4, 0.4]:
			for dz in [-0.4, 0.4]:
				var g := Vector2i(floori(at.x + dx), floori(at.z + dz))
				if not grid.has(g):
					grid[g] = []
				if not (grid[g] as Array).has(i):
					(grid[g] as Array).append(i)
	if grid.is_empty():
		return {}
	var pos: PackedByteArray = surface["vertex_data"]
	var attr: PackedByteArray = surface["attribute_data"]
	var box: AABB = surface["aabb"]
	var step := box.size / 65535.0
	var inv := {}
	for i in out:
		inv[i] = (Transform3D(Basis.IDENTITY, Vector3(-float(c["x"]), 0.0, -float(c["z"]))) * (pieces[i]["xf"] as Transform3D)).affine_inverse()
	for v in int(surface["vertex_count"]):
		var o := v * VERTEX_BYTES
		var x := box.position.x + pos.decode_u16(o) * step.x
		var z := box.position.z + pos.decode_u16(o + 4) * step.z
		var g := Vector2i(floori(x), floori(z))
		if not grid.has(g):
			continue
		var y := box.position.y + pos.decode_u16(o + 2) * step.y
		for i in grid[g]:
			var q: Vector3 = (inv[i] as Transform3D) * Vector3(x, y, z)
			if q.y < -0.02 or q.y > 0.92:
				continue
			var col := attr.decode_u32(v * ATTR_BYTES) & 0xFFFFFF
			var found: Dictionary = out[i]
			if pieces[i]["kind"] == "chair":
				if absf(q.x) > 0.235 or q.z > 0.235 or q.z < -0.262:         # die Lehne ist nach hinten geschwungen
					continue
			else:
				if q.x * q.x + q.z * q.z > 0.36 * 0.36:
					continue
				if TABLE_TOPS.has(col):
					found["variant"] = int(found["variant"]) | col
				elif col == TABLE_CUP:
					found["variant"] = int(found["variant"]) | (1 << 24)
				elif not TABLE_PARTS.has(col):
					continue                         # der Schirm steht oft mitten im Tisch
			var runs: Array = found["runs"]
			if int(found["last"]) != v - 1 or int(runs[-1][2]) != col:
				runs.append([v, v, col])
			runs[-1][1] = v
			found["last"] = v
			break
	for i in out:
		if pieces[i]["kind"] == "chair":
			_only_chair(out[i])
		for r in out[i]["runs"]:
			r[1] = pos.slice(int(r[0]) * VERTEX_BYTES, (int(r[1]) + 1) * VERTEX_BYTES)
	return out


## Manchmal ragt etwas anderes in den Platz eines Stuhls: Dazu gehören nur Sitz (116 Ecken einer Farbe), Lehne und die dunkleren Beine.
static func _only_chair(found: Dictionary) -> void:
	var runs: Array = found["runs"]
	for r in runs:
		var leg := FrontModels.shade(int(r[2]), 0.6)
		if int(r[1]) - int(r[0]) == 115 and runs.any(func(o: Array) -> bool: return int(o[2]) == leg):
			found["variant"] = r[2]
			found["runs"] = runs.filter(func(o: Array) -> bool: return int(o[2]) == int(r[2]) or int(o[2]) == leg)
			return


func _take_runs(found: Dictionary) -> void:
	for i in found:
		pieces[i]["runs"] = found[i]["runs"]
		pieces[i]["variant"] = found[i]["variant"]


## Steht das Stück gerade im geladenen Netz, und kennt man seine Ecken?
func piece_ready(p: Dictionary) -> bool:
	var node: Node = p["cell"]["node"]
	return node != null and (node.get_child_count() > 0 or int(p["solid"]) < 0) and not (p["runs"] as Array).is_empty()


## Sitzt jemand darauf bzw. daran (oder ist auf dem Weg dorthin)?
func piece_occupied(p: Dictionary) -> bool:
	if int(p["table"]) >= guests.size():
		return false
	var seats: Array = guests[p["table"]]
	for ci in seats.size():
		if (int(p["seat"]) < 0 or int(p["seat"]) == ci) and bool(seats[ci]["taken"]) and not bool(seats[ci].get("gone", false)):
			return true
	return false


## Nimmt ein Stück aus dem Bild der Straße (`on`) oder stellt es wieder hin. Seine Plätze sind so lange vergeben.
func hide_piece(p: Dictionary, on: bool) -> void:
	p["hidden"] = on
	_show_piece(p)
	if int(p["table"]) >= guests.size():
		return
	var gone := {}
	for i in p["cell"]["pieces"]:
		var q: Dictionary = pieces[i]
		if q["table"] == p["table"] and q["hidden"]:
			gone[q["seat"]] = true
	var seats: Array = guests[p["table"]]
	for ci in seats.size():
		var lost: bool = gone.has(-1) or gone.has(ci)
		var s: Dictionary = seats[ci]
		if lost and not bool(s["taken"]):
			s["taken"] = true
			s["gone"] = true
		elif not lost and bool(s.get("gone", false)):
			s["taken"] = false
			s["gone"] = false


func _hide_pieces(c: Dictionary) -> void:
	for i in c["pieces"]:
		if pieces[i]["hidden"]:
			_show_piece(pieces[i])


func _show_piece(p: Dictionary) -> void:
	var node := p["cell"]["node"] as MeshInstance3D
	if node == null:
		return
	_write_runs(node.mesh, p["runs"], p["hidden"])
	if int(p["solid"]) >= 0 and node.get_child_count() > 0:
		(node.get_child(0).get_child(int(p["solid"])) as CollisionShape3D).set_deferred("disabled", p["hidden"])


static func _write_runs(mesh: Mesh, runs: Array, hidden: bool) -> void:
	for r in runs:
		var bytes: PackedByteArray = r[1]
		if hidden:
			bytes = PackedByteArray()
			bytes.resize((r[1] as PackedByteArray).size())      # alle Ecken an einer Stelle: nichts zu sehen
		RenderingServer.mesh_surface_update_vertex_region(mesh.get_rid(), 0, int(r[0]) * VERTEX_BYTES, bytes)


## Die Obstkisten einer Auslage in Laden-Koordinaten: [{"xf", "variant", "runs"}]. Sucht beim ersten Mal (rund 1 bis 2 ms), sonst fertig.
func crates_of(key: String) -> Array:
	var it := item(key)
	if it.is_empty() or not it.get("goods") is Dictionary:
		return []
	if it.has("crates"):
		return it["crates"]
	var out: Array = []
	it["crates"] = out
	var surface := _unpack(it["goods"])
	var pos: PackedByteArray = surface["vertex_data"]
	var attr: PackedByteArray = surface["attribute_data"]
	var box: AABB = surface["aabb"]
	var n := int(surface["vertex_count"])
	var v := 0
	# Reihenfolge der Ecken einer Kiste (goods_crates, goods_fruit): Rahmen (zuerst der Kern mit 16), Boden, Früchte
	while v + CRATE_FRAME + 8 <= n:
		var col := attr.decode_u32(v * ATTR_BYTES) & 0xFFFFFF
		var style := CRATE_CORE.find(col)
		if style < 0 or (attr.decode_u32((v + 15) * ATTR_BYTES) & 0xFFFFFF) != col:
			v += 4
			continue
		var count := CRATE_FRAME + 8 + (12 if style == 0 else 9) * FRUIT_VERTS
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for k in 16:
			var o := (v + k) * VERTEX_BYTES
			var q := box.position + Vector3(pos.decode_u16(o), pos.decode_u16(o + 2), pos.decode_u16(o + 4)) / 65535.0 * box.size
			lo = lo.min(q)
			hi = hi.max(q)
		if hi.x - lo.x < 0.5 or v + count > n:       # nur ein Brett
			v += 16
			continue
		var tilt := Basis(Vector3.RIGHT, 0.2 if style == 0 else 0.18)
		var fruit := attr.decode_u32((v + CRATE_FRAME + 8) * ATTR_BYTES) & 0xFFFFFF
		var half := 0.075 if style == 0 else 0.08
		out.append({"xf": Transform3D(tilt, (lo + hi) * 0.5 - tilt.y * half), "variant": fruit | (style << 24),
				"runs": [[v, pos.slice(v * VERTEX_BYTES, (v + count) * VERTEX_BYTES)]]})
		v += count
	return out


## Nimmt eine Obstkiste aus dem Bild einer Auslage.
static func take_crate(goods: MeshInstance3D, crate: Dictionary) -> void:
	_write_runs(goods.mesh, crate["runs"], true)

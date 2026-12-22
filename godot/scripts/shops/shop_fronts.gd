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

var items: Array = []                    # je Front: key, shop, kind, x, z, yaw, w, door_x, gate, goods
var tables: Array = []                   # Tische draußen: [x, z, [[x, z] je Stuhl]] (Gäste: life/ambient/street_people.gd)
var cells: Array = []                    # je Zelle: Kopf aus der Datei, dazu "node", "far_node", "task", "ready"
var follow := false
var tris := 0                            # Dreiecke der gerade geladenen nahen Zellen (Prüfskript)
var last_build_ms := 0.0                 # so lange hielt der letzte Schritt das Bild auf
var worst_build_ms := 0.0
var _data: PackedByteArray
var _base := 0
var _by_key := {}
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
	add_to_group(GROUP)
	return true


func item(key: String) -> Dictionary:
	return _by_key.get(key, {})


func _process(_delta: float) -> void:
	if not follow or Engine.get_process_frames() % 2 == 1:
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null and absf(cam.global_position.x) < ShopBalance.FRONT_WORLD:      # in den Innenräumen bleibt draußen alles, wie es ist
		update(cam.global_position)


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
				(c["far_node"] as Node3D).visible = true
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
	c["ready"] = {"mesh": _mesh(_unpack(c["near"]))}


## Erst das Netz, im nächsten Bild die Körper.
func _step(c: Dictionary) -> void:
	if c["node"] != null:
		_solids(c["node"], c["solid"], -(c["node"] as Node3D).position)
		return
	if int(c["task"]) >= 0:
		WorkerThreadPool.wait_for_task_completion(int(c["task"]))
		c["task"] = -1
	if (c["ready"] as Dictionary).is_empty():
		_load_near(c)
	c["node"] = _instance(c, c["ready"]["mesh"])
	c["ready"] = {}
	tris += _tris_of(c["near"])
	if c["far_node"] != null:
		(c["far_node"] as Node3D).visible = false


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
	inst.name = "Rollgitter" if what == "gate" else "Auslage"
	inst.position = Vector3(float(it["x"]), 0.0, float(it["z"]))
	inst.rotation.y = float(it["yaw"])
	_solids(inst, h["solid"], Vector3.ZERO)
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

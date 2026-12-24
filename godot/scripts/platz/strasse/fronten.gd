class_name PlatzFronten
extends Node3D
## Neue Ladenfronten am Platz (Auftrag 68, tools/platz/build_fronten.py). Sie stehen dort, wo die alten stehen; die alten weichen im Shader
## (shaders/platz/front_weg.gdshaderinc). Rollgitter, Auslage auf dem Gehweg, Tische und Kollision bleiben die alten.
## Hinter dem Glas steht ein gerechnetes Bild mit Tiefe. Kommt der Spieler nah heran, blendet es in den echten Raum über.

const DATA := "res://data/platz_fronten"
const ART := "res://assets/platz/strasse/"
const NEAR_ROOM := 9.0                    # m: ab hier sieht man den echten Raum statt des Bildes
const FAR_ROOM := 11.5                    # m: ab hier wieder das Bild
const FADE_TIME := 0.7                    # s fürs Überblenden
const LIST_TICK := 0.25                   # s zwischen zwei Blicken auf alle Läden

var game: Node
var fronts: Array = []                    # {key, shop, kind, x, z, yaw, w} aus der Datei, dazu glass, door, real
var by_shop := {}                         # Laden -> Nummern
var ready_to_show := false
var wall_mat: ShaderMaterial
var glass_mat: ShaderMaterial
var _task := -1
var _meshes: Array = []                   # im Hintergrund gelesen: [Name, Lage, Listen bzw. Netz, ist Glas]
var _on := false
var _t := 0.0
var _map: Texture2D
var _map_at := Vector3.ZERO


func setup(g: Node) -> void:
	game = g
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA + ".json"))
	if not info is Dictionary:
		push_warning("Vorzeige-Platz: %s.json fehlt" % DATA)
		return
	fronts = info["fronten"]
	var k: Array = info["karte"]
	_map_at = Vector3(k[0], k[1], k[2])
	for nr in fronts.size():
		var f: Dictionary = fronts[nr]
		f["real"] = 0.0
		by_shop.get_or_add(String(f["shop"]), []).append(nr)


func _load() -> void:
	_map = load(ART + "fronten_nr.png")
	wall_mat = ShaderMaterial.new()
	wall_mat.shader = load("res://shaders/platz/front.gdshader")
	glass_mat = ShaderMaterial.new()
	glass_mat.shader = load("res://shaders/platz/schaufenster.gdshader")
	glass_mat.set_shader_parameter("raum", load(ART + "schaufenster_raum.webp"))
	glass_mat.set_shader_parameter("auslage", load(ART + "schaufenster_auslage.webp"))
	Mats._glows.append(wall_mat)
	Mats._glows.append(glass_mat)
	for m: ShaderMaterial in [wall_mat, glass_mat]:
		m.set_shader_parameter("night", Mats.lamp_level(game.day_night.night) if game != null else 0.0)
	_task = PoolWait.add(_build.bind(DATA + ".bin", _meshes), "Platz: Fronten")


## Im Hintergrund: Datei auspacken. Netze legt erst `step` im Hauptfaden an: Ein Auftrag, der dafür auf den Hauptfaden wartet, kann das Spiel
## beim Start für immer anhalten, wenn der gerade selbst auf Shader wartet (gefunden mit vier Kernen).
static func _build(path: String, out: Array) -> void:
	var data := FileAccess.get_file_as_bytes(path)
	var length := data.decode_u32(0)
	var head: Dictionary = JSON.parse_string(data.slice(4, 4 + length).get_string_from_utf8())
	var raw := data.slice(4 + length).decompress(int(head["roh"]), FileAccess.COMPRESSION_BROTLI)
	for d: Dictionary in head["netze"]:
		var at := int(d["von"])
		var n := int(d["n"])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = raw.slice(at, at + n * 12).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = raw.slice(at + n * 12, at + n * 24).to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV] = raw.slice(at + n * 24, at + n * 32).to_vector2_array()
		arrays[Mesh.ARRAY_TEX_UV2] = raw.slice(at + n * 32, at + n * 40).to_vector2_array()
		if not bool(d["glas"]):
			var bytes := raw.slice(at + n * 40, at + n * 44)
			var colors := PackedColorArray()
			colors.resize(n)
			for i in n:
				colors[i] = Color8(bytes[i * 4], bytes[i * 4 + 1], bytes[i * 4 + 2], bytes[i * 4 + 3])
			arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = raw.slice(at + n * 44, at + n * 44 + int(d["i"]) * 4).to_int32_array()
		var p: Array = d["at"]
		out.append([String(d["name"]), Vector3(p[0], p[1], p[2]), arrays, bool(d["glas"])])


## Macht aus den Listen Netze, höchstens `ms` je Aufruf. true, wenn alle fertig sind.
static func step(list: Array, ms := 3.0) -> bool:
	var until := Time.get_ticks_usec() + int(minf(ms, 1e6) * 1000.0)
	for d: Array in list:
		if d[2] is Array:
			if Time.get_ticks_usec() > until:
				return false
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, d[2], [], d[4] if d.size() > 4 else {})
			d[2] = mesh
	return true


func _place() -> void:
	for m: Array in _meshes:
		var mi := MeshInstance3D.new()
		mi.name = m[0]
		mi.mesh = m[2]
		mi.position = m[1]
		mi.material_override = glass_mat if m[3] else wall_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if m[3] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		var bits := String(m[0]).split("_")
		if bits[0] == "glas":
			fronts[int(bits[1])]["glass"] = mi
		elif bits[0] == "tuer":
			fronts[int(bits[1])]["door"] = mi
	_meshes.clear()
	var at := PackedVector4Array()
	var far := PackedFloat32Array()
	for f: Dictionary in fronts:
		at.append(Vector4(f["x"], f["z"], f["yaw"], float(f["w"]) * 0.5 * (-1.0 if f["corner"] != "" else 1.0)))
		far.append(1.45 if f["schirm"] else 1.68)
	var old := Mats.shop_front_mesh()
	old.set_shader_parameter("platz_karte", _map)
	old.set_shader_parameter("platz_karte_ort", _map_at)
	old.set_shader_parameter("platz_front", at)
	old.set_shader_parameter("platz_weit", far)
	ready_to_show = true
	_show()


func _show() -> void:
	var on := _on and ready_to_show
	visible = on
	Mats.shop_front_mesh().set_shader_parameter("platz_neu", 1.0 if on else 0.0)
	_inner_parts()


func apply(on: bool) -> void:
	_on = on
	if on and _task == -1 and not fronts.is_empty() and not ready_to_show:
		_load()
	_show()


## Wartet auf die Netze (Bilder, Prüfskripte).
func finish() -> void:
	if _task != -1:
		PoolWait.done(_task)
		_task = -1
		step(_meshes, INF)
		_place()


func tick(delta: float) -> void:
	if _task != -1:
		if WorkerThreadPool.is_task_completed(_task) and step(_meshes):
			finish()
		return
	if not visible:
		return
	_t -= delta
	if _t <= 0.0:
		_t = LIST_TICK
		_look()
		_inner_parts()
	for f: Dictionary in fronts:
		var want := float(f.get("want", 0.0))
		if float(f["real"]) != want:
			f["real"] = move_toward(float(f["real"]), want, delta / FADE_TIME)
			_set_real(f)


## Welche Läden zeigen den echten Raum? Nur, wenn er steht und der Spieler nah ist oder gerade jemand durch die Tür geht.
func _look() -> void:
	var shops: Node = game.systems.get("shops")
	if shops == null or game.player == null:
		return
	var at: Vector3 = game.player.global_position
	for f: Dictionary in fronts:
		var shop := String(f["shop"])
		var want := 0.0
		if bool(shops.call("room_ready", shop)):
			var d := Vector2(float(f["x"]) - at.x, float(f["z"]) - at.z).length() - float(f["w"]) * 0.35
			var near := d < (FAR_ROOM if float(f.get("want", 0.0)) > 0.5 else NEAR_ROOM)
			want = 1.0 if near or float(shops.rooms[shop].door_open) > 0.0 else 0.0
		elif float(f["real"]) > 0.0:
			f["real"] = 0.0                    # der Raum ist weg: sofort zurück, sonst sähe man ins Leere
			_set_real(f)
		f["want"] = want
		var place: Node = shops.call("shop_by_id", shop)
		var open: bool = place == null or bool(shops.call("open_now", place))
		if f.get("open") != open:
			f["open"] = open
			if f.has("glass"):
				(f["glass"] as MeshInstance3D).set_instance_shader_parameter("offen", 1.0 if open else 0.0)


func _set_real(f: Dictionary) -> void:
	if f.has("glass"):
		(f["glass"] as MeshInstance3D).set_instance_shader_parameter("echt", float(f["real"]))
	if f.has("door"):
		var door: MeshInstance3D = f["door"]
		door.set_instance_shader_parameter("weg", float(f["real"]))
		door.visible = float(f["real"]) < 1.0


## Die gemalte Auslage der alten Front (`ShopFront`, Teil „inner“) steht im Weg, solange die neuen Fronten da sind.
func _inner_parts() -> void:
	var on := visible
	for n in get_tree().get_nodes_in_group("front_inner"):
		var shop := String(n.get_meta("shop", ""))
		if by_shop.has(shop):
			(n as MeshInstance3D).layers = 0 if on else 1


func check() -> Array[String]:
	finish()
	var out: Array[String] = []
	if fronts.is_empty():
		out.append("keine neuen Fronten")
	for f: Dictionary in fronts:
		if not f.has("glass"):
			out.append("Front ohne Glas: %s" % f["key"])
	if fronts.size() > 128:
		out.append("mehr als 128 Fronten: platz_front in front_weg.gdshaderinc vergrößern")
	return out


func _exit_tree() -> void:
	if _task != -1:
		PoolWait.done(_task)
		_task = -1

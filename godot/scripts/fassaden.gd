class_name Fassaden
extends Node3D
## Neue Hausfassaden (Auftrag 61, docs/haeuser.md): Häuser mit eigener Höhe, Fenstern mit Tiefe, Rahmungen, Erkern, Balkonen und Gauben.
## Daten: tools/build_facades.py (assets/world/houses_neu.glb, fassade_kit.glb, data/fassaden.bin, data/fassaden.json).
## Der alte Stand bleibt daneben erhalten: `-- --fassaden=alt|neu`, im Pausenmenü „Neue Häuser“. Beide Fassungen hängen unter einem eigenen
## Knoten (`Neu`, `Alt`); was zur ausgeschalteten gehört, entsteht erst beim Umschalten.

const KIT_KINDS := ["win_up_w", "win_up_d", "win_gr_w", "win_gr_d", "shop_a", "shop_b", "shop_c", "door_a", "door_b", "dormer"]
const KIT_CELL := StreamBalance.CELL     # Zellen der alten Fassadenteile: gleich den Zellen des Streamers
const KIT_RANGE := 70.0                  # Sichtweite der alten Fenster, Türen, Schaufenster
const KIT_RANGE_DORMER := 130.0
const CELL := 32.0                       # Zellen der neuen Teile (teilt StreamBalance.CELL)
const NEAR := 42.0                       # bis hier volle Teile, danach die einfache Fassung `<Name>_m`
const RANGE_SMALL := 62.0                # Rohre, Schellen, Kästen, Lüfter
const RANGE_MID := 85.0                  # Fensterrahmungen, Türen, Friese
const RANGE_BIG := 130.0                 # Balkone, Gauben, Schornsteine
const BIG := ["b_", "g_", "kamin", "efeu", "loggia", "quader", "erkerkonsole", "dachluke", "lichtkuppel", "solar", "dachfenster"]
const SMALL := ["schelle", "rohr_", "luefter", "wandlampe", "blumen", "gitter", "sat", "klima", "antenne", "dachrohr", "briefkasten"]
const SHADOWS := ["b_", "g_", "kamin", "klima"]
const ROW := 32                          # float32 je Wand (Wandtafel)
const PART := 11                         # float32 je Bauteil

static var on := true
static var current: Fassaden
static var _mats := {}
static var _tex: ImageTexture
static var _ecken: ImageTexture          # Auftrag 68: Hausecken je Wand (data/platz_kanten.bin)

var world: WorldBuilder
var info := {}
var sun: DirectionalLight3D
var stats := {"teile": 0, "waende": 0}
var _roots := {}                         # true: neu, false: alt -> Node3D
var _waiting := {true: [], false: []}    # Bauaufträge der gerade ausgeschalteten Fassung
var _tiles := {true: [], false: []}
var _tick := 0.0
var _kanten := {}                        # Auftrag 68: Netzname -> [Bytes, Beginn, Zahl der Ecken], nur beim Bauen


static func wanted() -> bool:
	return not OS.get_cmdline_user_args().has("--fassaden=alt")


## Aus WorldBuilder.build: alte Teile (placement["facade"], facade_instances.bin) und neue Häuser.
static func build(w: WorldBuilder) -> Fassaden:
	var f := Fassaden.new()
	f.name = "Fassaden"
	f.world = w
	current = f
	on = wanted() and FileAccess.file_exists("res://data/fassaden.json") and ResourceLoader.exists("res://assets/world/houses_neu.glb")
	RoomPlan.holes = on
	w.add_child(f)
	for neu: bool in [true, false]:
		var root := Node3D.new()
		root.name = "Neu" if neu else "Alt"
		root.visible = neu == on
		f.add_child(root)
		f._roots[neu] = root
	if FileAccess.file_exists("res://data/fassaden.json"):
		f.info = JSON.parse_string(FileAccess.get_file_as_string("res://data/fassaden.json"))
	f._old_parts()
	f._old_kit()
	if not f.info.is_empty():
		f._read_edges()
		f._new_houses()
		f._new_parts()
		f._kanten.clear()
	return f


## Schalter im Pausenmenü und Sonne für die gerechneten Schatten in den Fenstern.
static func setup(main: Node) -> void:
	if current == null:
		return
	current.sun = main.day_night.sun
	main.menus.add_pause_toggle("Neue Häuser", func() -> int: return 1 if on else 0, func(v: int) -> void: current.switch(v == 1), ["aus", "an"])


func switch(v: bool) -> void:
	if v == on or info.is_empty():
		return
	on = v
	RoomPlan.holes = v
	for neu: bool in _roots:
		(_roots[neu] as Node3D).visible = neu == on
		for t: Node3D in _tiles[neu]:
			t.visible = neu == on
	var list: Array = _waiting[on]
	_waiting[on] = []
	for b: Callable in list:
		b.call()
	_swap_occluder()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0 or not on:
		return
	_tick = 0.2
	push_light()


## Nacht, Fensterlicht und Nässe wie bei den übrigen Häusern (Mats.facade), dazu die Richtung der Sonne.
func push_light() -> void:
	var src := Mats.facade()
	for m: ShaderMaterial in _mats.values():
		for key: String in ["night", "lit_share", "tv_flicker", "wet"]:
			var v: Variant = src.get_shader_parameter(key)
			if v != null and v != m.get_shader_parameter(key):
				m.set_shader_parameter(key, v)
	if sun != null and _mats.has("fassade"):
		var dir := sun.global_basis.z.normalized()
		var old: Variant = _mats["fassade"].get_shader_parameter("sonne")
		if old == null or (old as Vector3).distance_to(dir) > 0.002:
			_mats["fassade"].set_shader_parameter("sonne", dir)


# --- Neue Häuser ------------------------------------------------------------------------------------------------------

static func material(key: String) -> ShaderMaterial:
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % ("fassade" if key == "fassade" else "fassade_teil"))
		if key == "zier":
			m.set_shader_parameter("leiste", 1.0)
		_mats[key] = m
	return _mats[key]


## Auftrag 68: Wo Kanten sind (tools/platz/build_kanten.py). Ohne die Datei bleibt alles scharf wie bisher.
func _read_edges() -> void:
	var path := "res://data/platz_kanten.bin"
	var n := 1
	var px := PackedByteArray()
	if FileAccess.file_exists(path):
		var data := FileAccess.get_file_as_bytes(path)
		var length := data.decode_u32(0)
		var head: Dictionary = JSON.parse_string(data.slice(4, 4 + length).get_string_from_utf8())
		var raw := data.slice(4 + length).decompress(int(head["roh"]), FileAccess.COMPRESSION_BROTLI)
		if int(head["waende"]) == FileAccess.get_file_as_bytes("res://data/fassaden.bin").decode_u32(0):
			n = int(head["waende"])
			px = raw.slice(0, n * 8)
			for d: Dictionary in head["netze"]:
				_kanten[String(d["name"])] = [raw, int(d["von"]), int(d["n"])]
		else:
			push_warning("data/platz_kanten.bin gehört zu anderen Häusern: python3 tools/platz/build_kanten.py")
	var rows := ceili(n / 256.0)
	var all := PackedFloat32Array()
	all.resize(rows * 512)
	for i in rows * 256:
		all[i * 2] = -999.0
		all[i * 2 + 1] = 999.0
	var bytes := all.to_byte_array()
	if not px.is_empty():
		bytes = px + bytes.slice(px.size())
	_ecken = ImageTexture.create_from_image(Image.create_from_data(256, rows, false, Image.FORMAT_RGF, bytes))
	material("fassade").set_shader_parameter("ecken", _ecken)


## Dieselben Dreiecke, jedes mit eigenen Ecken und dem Abstand zu seinen Kanten; null, wenn die Datei das Netz nicht kennt.
func _edge_arrays(key: String) -> Array:
	if not _kanten.has(key):
		return []
	var k: Array = _kanten[key]
	var raw: PackedByteArray = k[0]
	var at: int = k[1]
	var n: int = k[2]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = raw.slice(at, at + n * 12).to_vector3_array()
	var colors := PackedColorArray()
	colors.resize(n)
	for i in n:
		colors[i] = Color.hex(raw.decode_u8(at + n * 12 + i * 4) << 24 | raw.decode_u8(at + n * 12 + i * 4 + 1) << 16 | raw.decode_u8(at + n * 12 + i * 4 + 2) << 8 | raw.decode_u8(at + n * 12 + i * 4 + 3))
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = raw.slice(at + n * 28, at + n * 36)
	arrays[Mesh.ARRAY_NORMAL] = raw.slice(at + n * 16, at + n * 28).to_vector3_array()
	return arrays


## Prüfung: Schauen die Dreiecke nach außen wie ihre Normalen (Anteil 0 bis 1), und haben die Kacheln mit Kanten noch alle Materialien?
func edges_ok() -> String:
	_read_edges()
	var good := 0
	var all := 0
	for key: String in _kanten:
		var a := _edge_arrays(key)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in range(0, v.size(), 33):
			var out := (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
			if nr[i].length_squared() > 0.5 and out.length_squared() > 1e-12:
				all += 1
				good += int(out.dot(nr[i]) > 0.0)
	_kanten.clear()
	if all == 0 or good < all * 0.97:
		return "Hauskanten: nur %d von %d Dreiecken schauen nach außen (build_kanten.py)" % [good, all]
	for t in find_children("*", "MeshInstance3D", true, false):
		var m := (t as MeshInstance3D).mesh
		for s in m.get_surface_count() if m != null and m.resource_path == "" else 0:
			if m.surface_get_material(s) == null or (t.get_parent().name == "Neu" and m.surface_get_material(s) is StandardMaterial3D and m.surface_get_material(s).resource_name in ["dach", "roof", "zier"]):
				return "Hauskanten: %s hat eine Fläche ohne richtiges Material" % t.name
	return ""


const EDGE_FORMAT := Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT


func _with_edges(mesh: ArrayMesh, key: String, surface: int) -> ArrayMesh:
	var fine := _edge_arrays(key)
	if fine.is_empty():
		return mesh
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		if s == surface:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fine, [], {}, EDGE_FORMAT)
		else:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s))
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


func _new_houses() -> void:
	var raw := FileAccess.get_file_as_bytes("res://data/fassaden.bin")
	var n := raw.decode_u32(0)
	stats["waende"] = n
	# Wandtafel: 8 Texel je Wand, 256 Wände je Bildzeile
	var rows := ceili(n / 256.0)
	var px := raw.slice(8, 8 + n * ROW * 4)
	px.resize(rows * 256 * ROW * 4)
	_tex = ImageTexture.create_from_image(Image.create_from_data(256 * 8, rows, false, Image.FORMAT_RGBAF, px))
	material("fassade").set_shader_parameter("tafel", _tex)
	var scene := (load("res://assets/world/houses_neu.glb") as PackedScene).instantiate() as Node3D
	var old := world.get_node_or_null("Buildings")
	for tile in scene.get_children():
		var mi := tile as MeshInstance3D
		if mi == null:
			continue
		var mesh := mi.mesh as ArrayMesh
		var trim := -1
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s)
			var key := mat.resource_name if mat else ""
			var use: Material = material(key) if key in ["fassade", "zier"] else Mats.world_material("roof" if key == "dach" else key)
			if use:
				mesh.surface_set_material(s, use)
			if key == "zier":
				trim = s
		if trim >= 0:                       # erst, wenn alle Flächen ihr Material haben
			mi.mesh = _with_edges(mesh, String(mi.name), trim)
		scene.remove_child(mi)
		mi.owner = null
		mi.visible = on
		(_roots[true] as Node3D).add_child(mi)
		_tiles[true].append(mi)
		var twin := old.get_node_or_null(NodePath(mi.name)) as Node3D if old != null else null
		if twin != null:
			twin.visible = not on
			_tiles[false].append(twin)
	scene.free()
	if on:
		_swap_occluder()


func _swap_occluder() -> void:
	var node := world.get_node_or_null("Verdeckung") as OccluderInstance3D
	var path := "res://data/occluders_neu.bin" if on else "res://data/occluders.bin"
	if node == null or not FileAccess.file_exists(path):
		return
	var raw := FileAccess.get_file_as_bytes(path)
	var n := raw.decode_u32(0) * 12
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(raw.slice(8, 8 + n).to_vector3_array(), raw.slice(8 + n).to_int32_array())
	node.occluder = occ


static func _starts(part: String, list: Array) -> bool:
	return list.any(func(p: String) -> bool: return part.begins_with(p))


static func range_of(part: String) -> float:
	return RANGE_BIG if _starts(part, BIG) else (RANGE_SMALL if _starts(part, SMALL) else RANGE_MID)


## Alle neuen Bauteile als Liste: {name, xf, color}.
static func read_parts() -> Array:
	var raw := FileAccess.get_file_as_bytes("res://data/fassaden.bin")
	var names: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/fassaden.json")) as Dictionary)["teile"]
	var d := raw.slice(8 + raw.decode_u32(0) * ROW * 4).to_float32_array()
	var out := []
	for i in raw.decode_u32(4):
		var o := i * PART
		var part_basis := Basis(Vector3.UP, d[o + 4]).scaled_local(Vector3(d[o + 5], d[o + 6], 1.0))
		out.append({"name": String(names[int(d[o])]), "xf": Transform3D(part_basis, Vector3(d[o + 1], d[o + 2], d[o + 3])), "color": Color(d[o + 7], d[o + 8], d[o + 9], d[o + 10])})
	return out


func _new_parts() -> void:
	var scene := (load("res://assets/world/fassade_kit.glb") as PackedScene).instantiate() as Node3D
	var meshes := {}
	var fine := {}                        # Auftrag 68: dieselben Netze mit bekannten Kanten (nur für die Nähe)
	for c in scene.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		for s in mi.mesh.get_surface_count():
			mi.mesh.surface_set_material(s, material("teil"))
		meshes[String(mi.name)] = mi.mesh
		fine[String(mi.name)] = _with_edges(mi.mesh, "teil:" + String(mi.name), 0)
	scene.free()
	var cells := {}
	var merged := {}                      # "klein|i|j" und "fern|i|j": viele verschiedene kleine Teile, zusammen ein Netz (ein Zeichenaufruf)
	for it: Dictionary in read_parts():
		var at: Vector3 = (it["xf"] as Transform3D).origin
		var part: String = it["name"]
		if not meshes.has(part):
			push_warning("Bauteil fehlt: %s" % part)
			continue
		var place := "|%d|%d" % [floori(at.x / CELL), floori(at.z / CELL)]
		var reach := range_of(part)
		if reach == RANGE_SMALL:
			(merged.get_or_add("klein" + place, []) as Array).append(it)
		else:
			(cells.get_or_add(part + place, []) as Array).append(it)
			if reach == RANGE_MID:
				(merged.get_or_add("fern" + place, []) as Array).append(it)
		stats["teile"] += 1
	for key: String in cells:
		var part: String = key.split("|")[0]
		var list: Array = cells[key]
		var at: Vector3 = (list[0]["xf"] as Transform3D).origin
		var far_end := range_of(part)
		var simple: Mesh = meshes.get(part + "_m")
		_later(true, at, func() -> void:
			var a := _multi(part, fine[part], list, at)
			_range(a, 0.0, NEAR if simple != null or far_end == RANGE_MID else far_end)
			if simple != null and far_end != RANGE_MID:
				_range(_multi(part + "_m", simple, list, at), NEAR, far_end))
	for key: String in merged:
		var list: Array = merged[key]
		var at: Vector3 = (list[0]["xf"] as Transform3D).origin
		var small := key.begins_with("klein")
		_later(true, at, func() -> void:
			var mi := MeshInstance3D.new()
			mi.name = "Klein" if small else "Fern"
			mi.mesh = _merge(meshes, list, "" if small else "_m")
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_range(mi, 0.0 if small else NEAR, RANGE_SMALL if small else RANGE_MID)
			(_roots[true] as Node3D).add_child(mi)
			world.stream.add_visual(mi, at))


## Alle Teile der Liste als ein Netz, Schmuckfarbe eingerechnet.
static func _merge(meshes: Dictionary, list: Array, suffix: String) -> ArrayMesh:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	var cache := {}
	for it: Dictionary in list:
		var part: String = it["name"]
		if not cache.has(part):
			cache[part] = (meshes.get(part + suffix, meshes[part]) as Mesh).surface_get_arrays(0)
		var a: Array = cache[part]
		var base := verts.size()
		verts.append_array((it["xf"] as Transform3D) * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		var tint: Color = it["color"]
		var cols: PackedColorArray = (a[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
		for i in cols.size():
			var c := cols[i]
			if c.a > 0.75:
				cols[i] = Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, 0.0)
		colors.append_array(cols)
		for i: int in a[Mesh.ARRAY_INDEX]:
			index.append(base + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material("zier"))
	return mesh


## Ein Bauauftrag für die Fassung `neu`; ist sie aus, wartet er bis zum Umschalten.
func _later(neu: bool, at: Vector3, b: Callable) -> void:
	world.stream.add_lazy(at, func() -> void:
		if on == neu or info.is_empty():
			b.call()
		else:
			(_waiting[neu] as Array).append(b))


func _multi(part: String, mesh: Mesh, list: Array, at: Vector3) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i]["xf"])
		mm.set_instance_custom_data(i, list[i]["color"])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = part
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _starts(part, SHADOWS) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(_roots[true] as Node3D).add_child(mmi)
	world.stream.add_visual(mmi, at, -1.0)
	return mmi


func _range(g: GeometryInstance3D, from: float, to: float) -> void:
	g.visibility_range_begin = from
	g.visibility_range_begin_margin = StreamBalance.FADE_MARGIN if from > 0.0 else 0.0
	g.visibility_range_end = to
	g.visibility_range_end_margin = StreamBalance.FADE_MARGIN
	g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


# --- Alter Stand --------------------------------------------------------------------------------------------------------

## Bauteile (Balkone, Schornsteine, Fallrohre): je Teil ein MultiMesh, Lage aus placement["facade"].
## Eintrag: [Name, x, y, z, tx, tz, nx, nz], Basis = (Wandrichtung, hoch, heraus).
func _old_parts() -> void:
	var items: Array = world.placement.get("facade", [])
	if items.is_empty():
		return
	var gone := _set_of("alt_teile")
	var scene := (load("res://assets/props/facade_parts.glb") as PackedScene).instantiate() as Node3D
	var root := Node3D.new()
	root.name = "Fassadenteile"
	world.add_child(root)
	var by_key := {}
	for i in items.size():
		var it: Array = items[i]
		var ck := StreamCells.key_of(Vector3(it[1], 0.0, it[3]), StreamBalance.CELL)
		var key := "%s|%d|%d|%d" % [it[0], ck.x, ck.y, 1 if gone.has(i) else 0]
		if not by_key.has(key):
			by_key[key] = []
		(by_key[key] as Array).append(it)
	var meshes := _flat_meshes(scene)
	for key: String in by_key:
		var k := key.split("|")
		var mesh: Mesh = meshes.get(k[0])
		if mesh == null:
			push_warning("Bauteil fehlt: %s" % k[0])
			continue
		var list: Array = by_key[key]
		var first := Vector3(list[0][1], list[0][2], list[0][3])
		var range_end := StreamBalance.FACADE_PIPE_RANGE if k[0].begins_with("pipe") else StreamBalance.FACADE_PART_RANGE
		var parent: Node3D = _roots[false] if k[3] == "1" else root
		var make := func() -> void:
			var xfs: Array = list.map(func(it: Array) -> Transform3D:
				return Transform3D(Basis(Vector3(it[4], 0.0, it[5]), Vector3.UP, Vector3(it[6], 0.0, it[7])), Vector3(it[1], it[2], it[3])))
			var mmi := WorldBuilder.multimesh_node("%s_%s_%s" % [k[0], k[1], k[2]], mesh, xfs)
			_range(mmi, 0.0, range_end)
			parent.add_child(mmi)
			world.stream.add_visual(mmi, first)
		if k[3] == "1":
			_later(false, first, make)
		else:
			world.stream.add_lazy(first, make)
	scene.free()


## Fenster, Türen, Schaufenster und Gauben: Lage aus data/facade_instances.bin (je Teil sechs float32: Art, x, y, z, Drehung um Y,
## Breitenfaktor), Modelle aus assets/world/facade_kit.glb.
func _old_kit() -> void:
	var f := FileAccess.open("res://data/facade_instances.bin", FileAccess.READ)
	if f == null:
		return
	var data := f.get_buffer(f.get_length()).to_float32_array()
	f.close()
	var gone := _set_of("alt_kit")
	var scene := (load("res://assets/world/facade_kit.glb") as PackedScene).instantiate() as Node3D
	var meshes := _flat_meshes(scene)
	scene.free()
	var cells := {}   # "Art|i|j|gehört zu einem neuen Haus" -> Array of Transform3D
	for n in floori(data.size() / 6.0):
		var x := data[n * 6 + 1]
		var z := data[n * 6 + 3]
		var key := "%d|%d|%d|%d" % [int(data[n * 6]), floori(x / KIT_CELL), floori(z / KIT_CELL), 1 if gone.has(n) else 0]
		if not cells.has(key):
			cells[key] = []
		var xf_basis := Basis(Vector3.UP, data[n * 6 + 4]).scaled_local(Vector3(data[n * 6 + 5], 1.0, 1.0))
		(cells[key] as Array).append(Transform3D(xf_basis, Vector3(x, data[n * 6 + 2], z)))
	var root := Node3D.new()
	root.name = "Fassadenkit"
	world.add_child(root)
	for key: String in cells:
		var k := key.split("|")
		var kind: String = KIT_KINDS[int(k[0])]
		if not meshes.has(kind):
			push_warning("Fassadenteil fehlt: %s" % kind)
			continue
		var list: Array = cells[key]
		var first := (list[0] as Transform3D).origin
		var parent: Node3D = _roots[false] if k[3] == "1" else root
		var make := func() -> void:
			var mmi := WorldBuilder.multimesh_node(kind, meshes[kind], list)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_range(mmi, 0.0, KIT_RANGE_DORMER if kind == "dormer" else KIT_RANGE)
			parent.add_child(mmi)
			world.stream.add_visual(mmi, first)
		if k[3] == "1":
			_later(false, first, make)
		else:
			world.stream.add_lazy(first, make)
		world.stats["kit"] = int(world.stats.get("kit", 0)) + list.size()


func _set_of(key: String) -> Dictionary:
	var out := {}
	for i: float in info.get(key, []):
		out[int(i)] = true
	return out


static func _flat_meshes(scene: Node3D) -> Dictionary:
	var out := {}
	for c in scene.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if m:
				mi.mesh.surface_set_material(s, Mats.flat_from(m))
		out[String(mi.name)] = mi.mesh
	return out

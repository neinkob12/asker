class_name PersonModel
extends RefCounted
## Figuren: das Skelett und die Animationen der Quaternius-Bibliothek (CC0), aber ein eigener, angezogener Körper darüber.
## Die Teile (Körper, Kleidung, Kopf, Frisur …) liegen in assets/characters/people/parts.bin (gebaut von tools/build_people.py),
## je Person setzt `instance()` daraus ein Mesh mit einer Draw-Call-Fläche und einer Palette zusammen.
## Auftrag 55 (figures): drei Detailstufen (Nah, Mittel, Fern) als Geschwister-Meshes mit Sichtweiten (kein Skript pro Bild),
## weiche Normalen und Ruhelage-Koordinaten für den Shader, ein Material je Person (Nacht, Nässe, Wunden), Deckel für
## die Zahl der Figuren und für den Mesh-Zwischenspeicher.

const LIB_PATH := "res://assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf"
const DIR := "res://assets/characters/people/"

## Eigene Bewegungen (Stand, Gehen, Rennen, Flucht), gebaut von tools/build_gaits.gd
const GAITS := preload("res://assets/characters/people/gaits.res")

static var _scene: PackedScene
static var _bytes := PackedByteArray()
static var _index: Dictionary = {}
static var _bones: Array = []
static var _parts: Dictionary = {}        # Teilname -> Mesh-Felder (Array wie für `add_surface_from_arrays`), nur im Arbeitsspeicher
static var _mesh_cache: Dictionary = {}   # "<Stufe>#<Schlüssel>" -> ArrayMesh
static var _mesh_order: Array = []        # Reihenfolge des Einfügens (ältester zuerst) für den Deckel
static var _skin: Skin
static var _shader: Shader
static var _mats: Array = []              # WeakRef auf die ShaderMaterial der lebenden Figuren
static var live_count := 0                # wie viele Figuren gerade instanziiert sind (für den Deckel)
static var created_total := 0
static var night := 0.0                   # 0 Tag .. 1 Nacht (hellt die Figuren leicht auf)
static var wetness := 0.0                 # 0 trocken .. 1 nass
## Leistung (20.12.2026): Entstehen mehrere Figuren im selben Bild (Gruppe, Fahrgäste, Streife), bekommt nur die erste sofort alle
## drei Stufen; bei den weiteren zeigen Mittel und Fern zunächst das nahe Mesh und werden in den folgenden Bildern nachgebaut
## (`_drain_lods`, höchstens `LOD_BUILDS_PER_FRAME` je Bild). Ein Zusammensetzen kostet einige Millisekunden; vier auf einmal
## gaben einen sichtbaren Ruckler.
## Auftrag 56: auch die erste Figur eines Bildes baut nur ihr nahes Mesh, die beiden groben folgen einzeln in den nächsten Bildern.
const FULL_BUILDS_PER_FRAME := 0
const LOD_BUILDS_PER_FRAME := 1
static var _frame := -1
static var _full_builds := 0
static var _lod_queue: Array = []        # [WeakRef auf MeshInstance3D, look, Stufe]
static var _drain_hooked := false


static func _load_lib() -> void:
	if _scene == null:
		_scene = load(LIB_PATH) as PackedScene
	if _index.is_empty():
		var j := JSON.parse_string(FileAccess.get_file_as_string(DIR + "parts.json")) as Dictionary
		_bytes = FileAccess.get_file_as_bytes(DIR + "parts.bin").decompress(int(j["size"]), FileAccess.COMPRESSION_GZIP)
		_index = j["parts"]
		_bones = j["bones"]
		_shader = load(DIR + "person.gdshader") as Shader


## Ein Teil als Mesh-Felder (nicht als Mesh: siehe `_make_mesh`), mit weichen Normalen und der Ruhelage in UV/UV2 für den Shader. Alles
## steht fertig in der Datei (build_people.py, `pack`): Hier wird nur ausgeschnitten, keine Schleife über die Punkte.
static func _part(name: String) -> Array:
	if _parts.has(name):
		return _parts[name]
	var d: Dictionary = _index[name]
	var n: int = d["v"]
	var t: int = d["t"]
	var off: int = d["off"]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _bytes.slice(off, off + n * 12).to_vector3_array()
	off += n * 12
	arrays[Mesh.ARRAY_NORMAL] = _bytes.slice(off, off + n * 12).to_vector3_array()
	off += n * 12
	arrays[Mesh.ARRAY_WEIGHTS] = _bytes.slice(off, off + n * 16).to_float32_array()
	off += n * 16
	arrays[Mesh.ARRAY_BONES] = _bytes.slice(off, off + n * 16).to_int32_array()
	off += n * 16
	arrays[Mesh.ARRAY_COLOR] = _bytes.slice(off, off + n * 16).to_color_array()
	off += n * 16
	arrays[Mesh.ARRAY_TEX_UV] = _bytes.slice(off, off + n * 8).to_vector2_array()
	off += n * 8
	arrays[Mesh.ARRAY_TEX_UV2] = _bytes.slice(off, off + n * 8).to_vector2_array()
	off += n * 8
	arrays[Mesh.ARRAY_INDEX] = _bytes.slice(off, off + t * 12).to_int32_array()
	_parts[name] = arrays
	return arrays


const JOINED := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]


## Hängt die Felder eines Teils an `to` an.
static func _append(to: Array, part: Array) -> void:
	if to[Mesh.ARRAY_VERTEX] == null:
		for k in JOINED + [Mesh.ARRAY_INDEX]:
			to[k] = part[k].duplicate()
		return
	var base: int = to[Mesh.ARRAY_VERTEX].size()
	for k: int in JOINED:
		var joined = to[k]
		joined.append_array(part[k])
		to[k] = joined
	var idx: PackedInt32Array = to[Mesh.ARRAY_INDEX]
	idx.append_array(_shifted(part[Mesh.ARRAY_INDEX], base))
	to[Mesh.ARRAY_INDEX] = idx


## Alle Einträge um `base` erhöht. Eine Schleife über 25.000 Einträge kostet in GDScript Millisekunden, deshalb rechnet der Kern: Die
## Ganzzahlen werden als (winzige) Kommazahlen gelesen, dort ist Addieren unter 2^23 dasselbe wie bei Ganzzahlen. Rechnet eine
## Maschine mit solchen Zahlen nicht, merkt es die Probe am Anfang und Ende, dann zählt die Schleife.
static func _shifted(idx: PackedInt32Array, base: int) -> PackedInt32Array:
	if idx.is_empty() or base == 0:
		return idx
	var b := PackedInt32Array([base, base, base]).to_byte_array().to_vector3_array()[0]
	var out := (Transform3D(Basis.IDENTITY, b) * idx.to_byte_array().to_vector3_array()).to_byte_array().to_int32_array()
	var last := idx.size() - 1
	if out.size() == idx.size() and out[0] == idx[0] + base and out[1] == idx[1] + base and out[last] == idx[last] + base:
		return out
	out = idx.duplicate()
	for i in out.size():
		out[i] += base
	return out


## Namen der Teile einer Person für eine Detailstufe: 0 nah, 1 mittel ("@1", ausgedünnt aus denselben Formen), 2 fern ("@2", eigene
## einfache Formen, ohne Bart, Brille, Schal und Beiwerk).
static func part_names(look: Dictionary, lod := 0) -> Array:
	var names: Array = PersonLook.part_list(look)
	if lod == 0:
		return names
	var out := []
	for n in names:
		var s := String(n)
		if lod == 2 and (s.begins_with("beard_") or s.begins_with("glasses_") or s.begins_with("acc_scarf") or s.begins_with("extra_")):
			continue
		out.append(s + "@%d" % lod)
	return out


static func _cache_key(look: Dictionary, lod: int) -> String:
	return "%d#%s" % [lod, PersonLook.key(look)]


static func _queue_lod(mi: MeshInstance3D, look: Dictionary, lod: int) -> void:
	_lod_queue.append([weakref(mi), look, lod])
	if not _drain_hooked:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			tree.process_frame.connect(_drain_lods)
			_drain_hooked = true


## Baut die zurückgestellten Stufen nach (wenige je Bild; Figuren, die schon wieder weg sind, fallen heraus).
static func _drain_lods() -> void:
	var built := 0
	while not _lod_queue.is_empty() and built < LOD_BUILDS_PER_FRAME:
		var job: Array = _lod_queue.pop_front()
		var mi := (job[0] as WeakRef).get_ref() as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.is_queued_for_deletion():
			continue
		var had := _mesh_cache.has(_cache_key(job[1], int(job[2])))
		if mi.has_meta(LeuteModell.OLD):          # trägt gerade das neue Aussehen (Auftrag 68): das alte Netz nur merken
			mi.get_meta(LeuteModell.OLD)[0] = _make_mesh(job[1], int(job[2]))
		else:
			mi.mesh = _make_mesh(job[1], int(job[2]))
		if not had:
			built += 1


## Setzt die Teile einer Person zu einem Mesh mit einer Fläche zusammen. Ein Teil kann andere mitbringen ("with" im Verzeichnis: die Haut
## die Hände ihres Körperbaus, die nur einmal in der Datei liegen). Auftrag 56 (`tempo`): ohne `SurfaceTool.append_from`, das jedes
## Teil von der Grafikkarte zurückliest (vier Puffer je Teil, und die Karte muss dafür jedes Mal leerlaufen: der größte Teil des
## Rucklers, wenn Polizei kommt; ohne Grafikkarte misst man ihn nicht).
static func _make_mesh(look: Dictionary, lod := 0) -> ArrayMesh:
	var ck := _cache_key(look, lod)
	if _mesh_cache.has(ck):
		return _mesh_cache[ck]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	for n in part_names(look, lod):
		_append(arrays, _part(n))
		for w in _index[n].get("with", []):
			_append(arrays, _part(String(w)))
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh_cache[ck] = m
	_mesh_order.append(ck)
	# Deckel: den ältesten Eintrag vergessen (wer das Mesh noch benutzt, behält es durch die Zählung der Referenzen)
	while _mesh_order.size() > FiguresBalance.MESH_CACHE_MAX:
		_mesh_cache.erase(_mesh_order.pop_front())
	return m


## Baut eine Detailstufe im Voraus in den Zwischenspeicher (Vorrat, gestaffeltes Aufwachen): `instance` findet sie dann fertig vor.
static func prepare(look: Dictionary, lod: int) -> void:
	_load_lib()
	_make_mesh(look, lod)


## Ort und Richtung des Namensschilds an einem Teil: [x, y, z, nx, ny, nz] in der Ruhelage, sonst leer (Auftrag 64).
static func tag_of(part_name: String) -> Array:
	_load_lib()
	return _index.get(part_name, {}).get("tag", [])


## Dreiecke eines Meshes (mit oder ohne Index).
static func triangles(mesh: ArrayMesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	var idx = arrays[Mesh.ARRAY_INDEX]
	if idx != null and (idx as PackedInt32Array).size() > 0:
		return int((idx as PackedInt32Array).size() / 3.0)
	return int((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3.0)


## Dreiecke einer Person in einer Detailstufe (ohne eine Figur zu bauen).
static func triangles_of(look: Dictionary, lod := 0) -> int:
	_load_lib()
	return triangles(_make_mesh(look, lod))


static func make_material(look: Dictionary) -> ShaderMaterial:
	var img := Image.create(PersonLook.SLOTS.size(), 1, false, Image.FORMAT_RGB8)
	var cols: Dictionary = look["colors"]
	for i in PersonLook.SLOTS.size():
		img.set_pixel(i, 0, cols[PersonLook.SLOTS[i]])
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("pal", ImageTexture.create_from_image(img))
	m.set_shader_parameter("wrinkle", float(look.get("wrinkle", 0.3)))
	m.set_shader_parameter("grime", float(look.get("grime", 0.0)))
	m.set_shader_parameter("lift", FiguresBalance.NIGHT_LIFT * night)
	m.set_shader_parameter("wet", wetness)
	m.set_shader_parameter("smooth_amount", FiguresBalance.SMOOTH_AMOUNT)
	var work: Dictionary = look.get("work", {})          # Auftrag 64: Flecken, Mehl, Tattoos der Mitarbeiter (`ClerkLook`)
	for k: String in work:
		m.set_shader_parameter(k, work[k])
	_mats.append(weakref(m))
	if _mats.size() > FiguresBalance.MAX_FIGURES * 4:
		_prune_mats()          # ohne das System `figures` ruft niemand `set_environment`: die Liste würde mit jeder neuen Figur wachsen
	return m


## Skin mit den Bindungen aller Knochen aus parts.json, in der Reihenfolge der Datei.
static func _make_skin(skeleton: Skeleton3D) -> Skin:
	if _skin != null:
		return _skin
	var s := Skin.new()
	s.set_bind_count(_bones.size())
	for i in _bones.size():
		var bi := skeleton.find_bone(_bones[i])
		s.set_bind_name(i, _bones[i])
		s.set_bind_pose(i, skeleton.get_bone_global_rest(bi).affine_inverse())
	_skin = s
	return s


## Neue Kopie: Wurzel (Node3D) mit Rig/Skeleton3D, eigenem Körper und AnimationPlayer. `look` aus PersonLook.roll().
## Der Körper besteht aus drei Geschwister-Meshes (Nah "Body", Mittel "BodyL1", Fern "BodyL2"); welches zu sehen ist,
## entscheidet die Sichtweite (`visibility_range_*`) im Renderer.
static func instance(look: Dictionary) -> Node3D:
	_load_lib()
	var root := _scene.instantiate() as Node3D
	var skeleton := root.find_child("Skeleton3D", true, false) as Skeleton3D
	var old := root.find_child("Mannequin", true, false) as MeshInstance3D
	var parent := old.get_parent()
	parent.remove_child(old)
	old.free()
	var mat := make_material(look)
	var skin := _make_skin(skeleton)
	var l1 := FiguresBalance.LOD1_DIST
	var l2 := FiguresBalance.LOD2_DIST
	var now_frame := Engine.get_process_frames()
	if now_frame != _frame:
		_frame = now_frame
		_full_builds = 0
	var full := _full_builds < FULL_BUILDS_PER_FRAME
	_full_builds += 1
	var near_mesh: ArrayMesh = null
	for lv in 3:
		var mi := MeshInstance3D.new()
		mi.name = "Body" if lv == 0 else "BodyL%d" % lv
		if lv == 0 or full or _mesh_cache.has(_cache_key(look, lv)):
			mi.mesh = _make_mesh(look, lv)
		else:
			mi.mesh = near_mesh
			_queue_lod(mi, look, lv)
		if lv == 0:
			near_mesh = mi.mesh
		mi.skin = skin
		mi.material_override = mat
		mi.extra_cull_margin = 1.0
		if lv == 2:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if FiguresBalance.FAR_NO_SHADOW else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if FiguresBalance.LOD_ENABLED:
			mi.visibility_range_begin = 0.0 if lv == 0 else (l1 if lv == 1 else l2)
			mi.visibility_range_end = l1 if lv == 0 else (l2 if lv == 1 else 0.0)
			mi.visibility_range_begin_margin = FiguresBalance.LOD_MARGIN if lv > 0 else 0.0
			mi.visibility_range_end_margin = FiguresBalance.LOD_MARGIN if lv < 2 else 0.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		else:
			mi.visible = lv == 0
		skeleton.add_child(mi)
		mi.skeleton = NodePath("..")
		if lv == 0:
			mi.set_meta("look", look)
	root.set_meta("look", look)
	# Laufen, Stehen usw. wiederholen sich
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not ap.has_animation_library(&"gait"):
		ap.add_animation_library(&"gait", GAITS)         # eigene Bewegungen (Auftrag 56, tools/build_gaits.gd)
	for a in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Sitting_Idle", "Idle_Talking", "Crouch_Idle", "Walk_Formal"]:
		# Nur beim ersten Mal setzen: Die Animationen gehören allen Figuren gemeinsam, und jedes Setzen (auch desselben Werts) wirft den
		# Zwischenspeicher **aller** Animationsbäume weg. Jede neue Figur kostete so im Bild danach rund 15 ms (Auftrag 56, Leistung).
		if ap.has_animation(a) and ap.get_animation(a).loop_mode != Animation.LOOP_LINEAR:
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	live_count += 1
	created_total += 1
	root.tree_exited.connect(_on_gone)
	root.tree_entered.connect(LeuteModell.sync.bind(root))        # Auftrag 68: realistische Leute (Schalter „Vorzeige-Platz“)
	return root


static func _on_gone() -> void:
	live_count = maxi(live_count - 1, 0)


## true, wenn schon so viele Figuren stehen, wie der Deckel erlaubt (Aufrufer können dann sparen).
static func at_cap() -> bool:
	return live_count >= FiguresBalance.MAX_FIGURES


## Die Obergrenze selbst (für Anzeigen).
static func cap() -> int:
	return FiguresBalance.MAX_FIGURES


## Das Material einer Figur (gemeinsam für alle drei Stufen), z. B. für Wunden.
static func material_of(model: Node) -> ShaderMaterial:
	var mi := model.find_child("Body", true, false) as MeshInstance3D
	if mi != null and mi.has_meta(LeuteModell.OLD):
		return mi.get_meta(LeuteModell.OLD)[2]
	return mi.material_override as ShaderMaterial if mi != null else null


## Die Mesh-Knoten einer Figur (Nah, Mittel, Fern).
static func lod_nodes(model: Node) -> Array:
	var out := []
	for n in ["Body", "BodyL1", "BodyL2"]:
		var mi := model.find_child(n, true, false)
		if mi != null:
			out.append(mi)
	return out


## Wirft die Verweise auf schon freigegebene Materialien aus der Liste.
static func _prune_mats() -> void:
	var alive := []
	for w in _mats:
		if (w as WeakRef).get_ref() != null:
			alive.append(w)
	_mats = alive


## Nacht und Nässe für alle lebenden Figuren (vom System `figures` aufgerufen, wenn sich der Tag ändert).
static func set_environment(new_night: float, new_wet: float) -> void:
	night = clampf(new_night, 0.0, 1.0)
	wetness = clampf(new_wet, 0.0, 1.0)
	var alive := []
	for w in _mats:
		var m := (w as WeakRef).get_ref() as ShaderMaterial
		if m == null:
			continue
		alive.append(w)
		m.set_shader_parameter("lift", FiguresBalance.NIGHT_LIFT * night)
		m.set_shader_parameter("wet", maxf(wetness, float(m.get_meta("soaked", 0.0))))
	_mats = alive


## Eine Figur ist nass geworden (Rhein, Pfütze; Auftrag 67): 0 trocken .. 1 triefend. Trocknet mit `dry` (Anteil je Aufruf).
static var _soaked: Array = []
static var _dry_acc := 0.0


static func soak(model: Node, amount: float) -> void:
	if model == null:
		return
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for m: Material in [mi.material_override, mi.get_surface_override_material(0) if mi.get_surface_override_material_count() > 0 else null, mi.mesh.surface_get_material(0) if mi.mesh != null and mi.mesh.get_surface_count() > 0 else null]:
			var sm := m as ShaderMaterial
			if sm != null and sm.shader == _shader:
				_soak(sm, amount)
	var old := material_of(model)
	for sm: ShaderMaterial in LeuteModell.materials_of(model) + ([old] if old != null else []):
		_soak(sm, amount)


static func _soak(sm: ShaderMaterial, amount: float) -> void:
	sm.set_meta("soaked", maxf(float(sm.get_meta("soaked", 0.0)), amount))
	sm.set_shader_parameter("wet", maxf(wetness, float(sm.get_meta("soaked"))))
	if not _soaked.any(func(w: WeakRef) -> bool: return w.get_ref() == sm):
		_soaked.append(weakref(sm))


## Ein weiteres Material soll Nacht und Nässe mitbekommen (Auftrag 68).
static func follow(sm: ShaderMaterial) -> void:
	sm.set_shader_parameter("lift", FiguresBalance.NIGHT_LIFT * night)
	sm.set_shader_parameter("wet", wetness)
	_mats.append(weakref(sm))


static func dry(share: float) -> void:
	_dry_acc += share
	if _soaked.is_empty() or _dry_acc < 0.02:
		_dry_acc = 0.0 if _soaked.is_empty() else _dry_acc
		return
	var left := []
	for w: WeakRef in _soaked:
		var m := w.get_ref() as ShaderMaterial
		if m == null:
			continue
		var v := maxf(float(m.get_meta("soaked", 0.0)) - _dry_acc, 0.0)
		m.set_meta("soaked", v)
		m.set_shader_parameter("wet", maxf(wetness, v))
		if v > 0.0:
			left.append(w)
	_soaked = left
	_dry_acc = 0.0


## Blick und Lidschlag einer Figur setzen (Instanz-Werte des Shaders, nur an der nahen Stufe).
## gaze: -1..1 in der Ebene des Kopfes; head_right/head_up: Achsen des Kopfes im Skelettraum.
static func set_eyes(model: Node, gaze: Vector2, blink: float, head_right: Vector3, head_up: Vector3) -> void:
	var mi := model as GeometryInstance3D
	if mi == null:
		mi = model.find_child("Body", true, false) as GeometryInstance3D
	if mi == null:
		return
	mi.set_instance_shader_parameter("gaze", gaze)
	mi.set_instance_shader_parameter("blink", blink)
	mi.set_instance_shader_parameter("head_r", head_right)
	mi.set_instance_shader_parameter("head_u", head_up)

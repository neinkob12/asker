class_name LeuteModell
extends RefCounted
## Vorzeige-Platz, Leute: zieht einer Figur (`PersonModel.instance`) das realistische Aussehen an und wieder aus. Dieselben drei Knoten
## „Body“, „BodyL1“, „BodyL2“ bekommen andere Netze und Materialien; Skelett, Bewegungen, Treffer und Wunden merken davon nichts.
## Was vorher dran war, liegt als Marke am Knoten und kommt beim Ausziehen unverändert zurück.

const DIR := LeuteDaten.DIR
const SHADER := {
	"skin": preload("res://shaders/platz/leute_haut.gdshader"),
	"eye": preload("res://shaders/platz/leute_auge.gdshader"),
	"hair": preload("res://shaders/platz/leute_haar.gdshader"),
	"brow": preload("res://shaders/platz/leute_braue.gdshader"),
	"zeug": preload("res://shaders/platz/leute_zeug.gdshader"),
	"cloth": preload("res://shaders/platz/leute_stoff.gdshader"),
	"fern": preload("res://shaders/platz/leute_fern.gdshader"),
}
const NODES := ["Body", "BodyL1", "BodyL2"]
const SHADOW := "BodyS"        # wirft den Schatten für die nahe und die mittlere Stufe: zwei Flächen statt sechs bis acht
const CAST := &"schatten"      # Marke am Knoten: so wirft er Schatten, wenn die Figur nah ist (`Pedestrian._set_shadows`)
const RANGES := {2: [3.2, 11.0], 1: [2.0, 7.0]}      # Güte der Grafikstufe: bis hier die feine, bis hier die mittlere Stufe, m
const MARGIN := 1.0
const BONES := ["DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head"]
const SIDED := ["DEF-shoulder", "DEF-upper_arm", "DEF-forearm", "DEF-hand", "DEF-thigh", "DEF-shin", "DEF-foot", "DEF-toe",
	"DEF-thumb.01", "DEF-thumb.02", "DEF-thumb.03", "DEF-f_index.01", "DEF-f_index.02", "DEF-f_index.03", "DEF-f_middle.01", "DEF-f_middle.02", "DEF-f_middle.03",
	"DEF-f_ring.01", "DEF-f_ring.02", "DEF-f_ring.03", "DEF-f_pinky.01", "DEF-f_pinky.02", "DEF-f_pinky.03"]

const OLD := &"leute_alt"      # Marke am Knoten: was vorher dran war
const GROUP := &"leute_modelle"
const HULLS := DIR + "huellen.bin"
## Schürze, Kittel oder Jacke eines Mitarbeiters (`ClerkLook`, Ebene) -> Rolle der Leute
const LAYERS := {"bib": "latz", "work": "latz", "apron": "latz", "half": "halb", "kittel": "kittel", "blazer": "anzug"}
const COVERED := &"leute_deckt"   # Marke an Schrift und Ausrüstung, die das neue Aussehen schon im Netz hat
const SNUG := &"leute_sitz"       # Marke an Ausrüstung mit zwei Lagen: [am alten Körper, am neuen]

const ZEUG_MITTE := 0.5
const MUTE := 0.62                # echter Stoff ist blasser als die alten Figurenfarben

static var active := OS.get_cmdline_user_args().has("--leute")     # sonst schaltet nur `scripts/platz/figuren.gd`; `-- --leute` für Prüf- und Bildskripte
static var _hulls := {}
static var _pools := {}
static var _tags := {}
static var _last: Array[String] = []   # die zuletzt vergebenen Personen
static var _given := {}              # Seed einer Figur -> Person
static var _skin: Skin
static var _tex := {}
static var _mesh := {}                # Person -> Netze der vier Stufen


## Für Bilder ohne Grafikkarte (`shot_leute.gd`): Bilder entpackt und um `step` Stufen kleiner in den Zwischenspeicher legen.
static func raw(step: int) -> void:
	for f in ResourceLoader.list_directory(DIR):
		if not f.ends_with(".webp"):
			continue
		var img := (load(DIR + f) as Texture2D).get_image()
		img.decompress()
		if step > 1:
			img.resize(img.get_width() >> (step - 1), img.get_height() >> (step - 1))
		img.generate_mipmaps()
		_tex[f.get_basename()] = ImageTexture.create_from_image(img)


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load(DIR + name + ".webp")
	return _tex[name]


static func mesh(id: String, lv: int) -> ArrayMesh:
	if not _mesh.has(id):
		var f := FileAccess.open(DIR + id + ".netz", FileAccess.READ)
		var size := f.get_64()
		var lods: Array = bytes_to_var(f.get_buffer(f.get_length() - 8).decompress(size, FileAccess.COMPRESSION_ZSTD))
		var out: Array[ArrayMesh] = []
		for l: Array in lods:
			var m := ArrayMesh.new()
			m.set("_surfaces", l)
			out.append(m)
		_mesh[id] = out
	return _mesh[id][lv]


static func bone_names() -> Array:
	var names := BONES.duplicate()
	for b: String in SIDED:
		names.append(b + ".L")
		names.append(b + ".R")
	return names


## Alle Flächen des nahen Netzes in einem Feld (für die Trefferhüllen). Ohne Haar: Durch abstehende Strähnen geht eine Kugel durch.
static func joined(id: String) -> Array:
	var m := mesh(id, 0)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	out[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array()
	out[Mesh.ARRAY_BONES] = PackedInt32Array()
	out[Mesh.ARRAY_INDEX] = PackedInt32Array()
	for i in m.get_surface_count():
		if m.surface_get_name(i) in ["hair", "zeug"]:
			continue
		var a := m.surface_get_arrays(i)
		var base: int = out[Mesh.ARRAY_VERTEX].size()
		for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_BONES]:
			out[k].append_array(a[k])
		for q: int in a[Mesh.ARRAY_INDEX]:
			out[Mesh.ARRAY_INDEX].append(q + base)
	return out


static func hulls(id: String) -> Dictionary:
	if _hulls.is_empty():
		var f := FileAccess.open(HULLS, FileAccess.READ)
		if f != null:
			_hulls = f.get_var()
	return _hulls.get(id, {})


## Wofür dieses Aussehen gedacht ist: "" Passanten, sonst die Rolle aus `LeuteDaten.PEOPLE`.
static func role_of(look: Dictionary) -> String:
	match String(look.get("outfit", "")):
		"officer":
			return "streife" if String(look.get("hat", "")) != "" else "einsatzzug"
		"worker":
			if String(look.get("hat", "")) == "":          # nur die Rettung ist ohne Helm unterwegs; die Feuerwehr trägt dunkle Hosen
				return "crew_ems"
			return "crew_fire" if (look["colors"]["bottom"] as Color).is_equal_approx(Color(0.10, 0.12, 0.17)) else "worker"
		"driver":
			return "driver"
		"clerk":
			return LAYERS.get(String(look.get("layer", "")), "")
	return ""


## Welcher Mensch zu diesem Aussehen gehört. Kunden und Personal stehen fest (gleicher Seed = gleiche Person); Passanten bekommen beim ersten
## Mal, wer gerade am seltensten herumläuft, und behalten das, solange das Spiel läuft.
static func id_of(look: Dictionary) -> String:
	if look.is_empty():
		return ""
	var seed_value := int(look["seed"])
	var role := role_of(look)
	var list := pool_of(look)
	var at := hash("leute%d" % seed_value) % list.size()
	if role != "" or String(look.get("outfit", "")) != "civil":
		return list[at]
	if not _given.has(seed_value) or not _wide(look).has(_given[seed_value]):
		var used := _in_use()
		var best := 1 << 30
		for i in list.size():
			var id: String = list[(at + i) % list.size()]
			if int(used.get(id, 0)) < best:
				best = int(used.get(id, 0))
				_given[seed_value] = id
		if best > 0:                                  # alle Passenden sind schon da: lieber ein anderer Mensch als ein Zwilling
			var wide := _wide(look)
			for i in wide.size():
				var id: String = wide[(at + i) % wide.size()]
				if int(used.get(id, 0)) < best:
					best = int(used.get(id, 0))
					_given[seed_value] = id
		_last.append(_given[seed_value])
		if _last.size() > 12:
			_last.pop_front()
	return _given[seed_value]


## Alle Passanten dieses Geschlechts, gleich welchen Alters und Hauttons.
static func _wide(look: Dictionary) -> Array:
	var key := "alle" + String(look["sex"])
	if not _pools.has(key):
		_pools[key] = LeuteDaten.PEOPLE.keys().filter(func(id: String) -> bool:
			return LeuteDaten.who(id)["role"] == "" and LeuteDaten.who(id)["sex"] == look["sex"])
	return _pools[key]


static func pool_of(look: Dictionary) -> Array:
	var role := role_of(look)
	var key := "%s%s%d%d" % [role, look["sex"], int(look["age"]), _shade_of(look)]
	if not _pools.has(key):
		_pools[key] = _pool(role, String(look["sex"]), int(look["age"]), _shade_of(look))
	return _pools[key]


## Wer im Umkreis der Kamera herumläuft, wie oft; die zuletzt Vergebenen zählen mit (sie stehen oft noch nirgends).
static func _in_use() -> Dictionary:
	var out := {}
	for id: String in _last:
		out[id] = 1
	var tree := Engine.get_main_loop() as SceneTree
	var cam := tree.root.get_camera_3d()
	for m: Node3D in tree.get_nodes_in_group(GROUP):
		var id := String(m.get_meta("leute", ""))
		if id != "" and (cam == null or m.global_position.distance_to(cam.global_position) < 60.0):
			out[id] = int(out.get(id, 0)) + 1
	return out


## Zieht eine Passantin oder einen Passanten um: jemand, der in `near` (Kennung -> da) nicht vorkommt. Nur aufrufen, wenn es keiner sieht.
static func change(model: Node, near: Dictionary) -> bool:
	var look: Dictionary = model.get_meta("look", {})
	if not active or not dressed(model) or String(look.get("outfit", "")) != "civil" or model.has_meta(&"leute_fest"):
		return false
	for id: String in pool_of(look) + _wide(look):
		if not near.has(id):
			_given[int(look["seed"])] = id
			dress(model, id, colors_of(look, id))
			return true
	return false


## Hautstufe 0 hell, 1 mittel, 2 dunkel.
static func _shade_of(look: Dictionary) -> int:
	var l := (look["colors"]["skin"] as Color).get_luminance()
	return 0 if l > 0.62 else (1 if l > 0.40 else 2)


## Alle Menschen dieser Rolle, die am besten passen: erst das Geschlecht, dann der Hautton; beim Alter liegen Nachbarn mit im Topf,
## Alte bleiben unter sich.
static func _pool(role: String, sex: String, age: int, shade: int) -> Array:
	var best := 1 << 30
	var out := []
	for id: String in LeuteDaten.PEOPLE:
		var b: Dictionary = LeuteDaten.who(id)
		if not String(b["role"]).split(" ").has(role):
			continue
		var d := (100 if b["sex"] != sex else 0) + absi(int(b.get("shade", 0)) - shade) * 10
		if role == "":
			d = d if maxi(shade, int(b.get("shade", 0))) == 2 else (0 if d < 100 else 100)          # helle und mittlere Haut teilen sich einen Topf
			d += 3 if (int(b.get("age", 1)) == 2) != (age == 2) else 0
		elif role != "streife":
			d = 0 if d < 100 else 100          # Personal gibt es wenige: Der Hautton entscheidet dort nicht
		else:
			d = 0
		if d < best:
			best = d
			out.clear()
		if d == best:
			out.append(id)
	return out


## Farben aus dem alten Aussehen, damit dieselbe Person ihre Haar- und Kleiderfarbe behält.
static func colors_of(look: Dictionary, id: String) -> Dictionary:
	var out := {}
	var c: Dictionary = look["colors"]
	var b: Dictionary = LeuteDaten.who(id)
	if int(b.get("shade", 0)) == 0 and not b.has("grey"):
		var h: Color = c["hair"]
		if h.g > h.r or h.b > h.g or h.s > 0.72:          # Blau, Grün, Pink: gefärbtes Haar sieht an diesen Köpfen nach Perücke aus
			h = (b["hair"] as Color).linear_to_srgb()
		out["hair"] = h.srgb_to_linear().lerp(b["hair"], 0.4).linear_to_srgb()
	var p: Dictionary = LeuteDaten.PEOPLE[id]
	for k: String in p.get("dye", {}):
		var d: Color = c[p["dye"][k]]
		out[k] = Color.from_hsv(d.h, d.s * (MUTE if role_of(look) == "" else 0.9), minf(d.v * 0.92, 0.78))
	out.merge(p.get("fest", {}), true)
	return out


## Bringt eine Figur auf den Stand des Schalters (beim Betreten des Baums und beim Umschalten).
static func sync(model: Node) -> void:
	if model.has_meta(&"leute_fest"):         # Bildwerkzeug `shot_leute.gd`
		return
	if not model.is_in_group(GROUP):
		model.add_to_group(GROUP)
	if active == dressed(model):
		if active:                                # „hoch“ und „mittel“ unterscheiden sich nur in den Abständen
			fit(PersonModel.lod_nodes(model)[0].get_parent())
		return
	if not active:
		undress(model)
		return
	var look: Dictionary = model.get_meta("look", {})
	if look.is_empty():
		return
	var id := id_of(look)
	dress(model, id, colors_of(look, id))


static func materials_of(model: Node) -> Array:
	return model.get_meta("leute_mats", [])


static func skin_of(sk: Skeleton3D) -> Skin:
	if _skin == null:
		var names := bone_names()
		_skin = Skin.new()
		_skin.set_bind_count(names.size())
		for i in names.size():
			_skin.set_bind_name(i, names[i])
			_skin.set_bind_pose(i, sk.get_bone_global_rest(sk.find_bone(names[i])).affine_inverse())
	return _skin


## Netz für den Schatten.
static func shadow_mesh(id: String) -> ArrayMesh:
	var m := mesh(id, 3)
	if m.surface_get_material(0) == null:
		var solid := StandardMaterial3D.new()
		solid.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.surface_set_material(0, solid)
		if m.get_surface_count() > 1:
			var hair := StandardMaterial3D.new()
			hair.cull_mode = BaseMaterial3D.CULL_DISABLED
			hair.albedo_texture = tex("haar")
			hair.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			hair.alpha_scissor_threshold = 0.35
			m.surface_set_material(1, hair)
	return m


## Material der fernen Stufe: dieselben Farben wie nah, je Stück ein Eintrag in der Reihenfolge der Flächen des nahen Netzes.
static func far_material(id: String, colors := {}) -> ShaderMaterial:
	var b: Dictionary = LeuteDaten.who(id)
	var teil: Array[Vector4] = [Vector4(b["tone"].x, b["tone"].y, b["tone"].z, 0.0)]
	var hair := (colors.get("hair", b["hair"]) as Color).srgb_to_linear()
	teil.append(Vector4(hair.r, hair.g, hair.b, 0.0))
	var art: Array[Vector2] = [Vector2(1.0, 0.55), Vector2(1.0, 0.6)]
	var m := mesh(id, 0)
	for i in m.get_surface_count():
		var k := m.surface_get_name(i)
		if k in ["skin", "eye", "brow", "hair"]:
			continue
		if k == "zeug":                # zwei Farben, zwei Einträge
			for q: String in ["zeug", "zeug2"]:
				var z := (colors.get(q, Color.WHITE) as Color).srgb_to_linear()
				teil.append(Vector4(z.r, z.g, z.b, 1.0))
				art.append(Vector2(ZEUG_MITTE, 0.8))
			continue
		var f: Dictionary = LeuteDaten.FABRICS.get(k, {})
		var c := (colors.get(k, Color.WHITE) as Color).srgb_to_linear()
		teil.append(Vector4(c.r, c.g, c.b, 1.0 if colors.has(k) else 0.0))
		art.append(Vector2(f.get("mitte", 0.3), f.get("rau", 0.85)))
	while teil.size() < 8:
		teil.append(Vector4.ZERO)
		art.append(Vector2.ONE)
	var out := ShaderMaterial.new()
	out.shader = SHADER["fern"]
	out.set_shader_parameter("strang", tex("haar"))
	out.set_shader_parameter("teil", teil)
	out.set_shader_parameter("art", art)
	out.set_shader_parameter("grau", b.get("grey", 0.0))
	return out


## Materialien einer Person: Fläche -> ShaderMaterial (je Figur eigene, wegen Nässe und Nacht).
static func materials(id: String, kinds: Array, colors := {}) -> Dictionary:
	var b: Dictionary = LeuteDaten.who(id)
	var hair: Color = colors.get("hair", b["hair"])
	var out := {}
	for k: String in kinds:
		if out.has(k):
			continue
		if k == "fern":
			out[k] = far_material(id, colors)
			continue
		var m := ShaderMaterial.new()
		m.shader = SHADER.get(k, SHADER["cloth"])
		match k:
			"skin":
				m.set_shader_parameter("farbe", tex("haut_" + b["skin"]))
				m.set_shader_parameter("relief", tex("haut_" + b["skin"] + "_n"))
				m.set_shader_parameter("bart", tex("bart"))
				m.set_shader_parameter("ton", b["tone"])
				m.set_shader_parameter("haar", hair)
				m.set_shader_parameter("stoppel", b["stubble"])
			"eye":
				m.set_shader_parameter("iris", tex("augen"))
				m.set_shader_parameter("farbton", b["eye"])
			"hair":
				m.set_shader_parameter("strang", tex("haar"))
				m.set_shader_parameter("haar", hair)
				m.set_shader_parameter("spitze", hair.lerp(hair * 1.7, 0.7))
				m.set_shader_parameter("grau", b.get("grey", 0.0))
			"brow":
				m.set_shader_parameter("bild", tex("brauen"))
				m.set_shader_parameter("dichte", b.get("braue", 1.0))
				m.set_shader_parameter("haar", hair)
			"zeug":
				m.set_shader_parameter("farbe", tex("stoff_zeug"))
				m.set_shader_parameter("relief", tex("stoff_zeug_n"))
				m.set_shader_parameter("mitte", ZEUG_MITTE)
				m.set_shader_parameter("ton", colors.get("zeug", Color.WHITE))
				m.set_shader_parameter("ton2", colors.get("zeug2", Color.WHITE))
			_:
				m.set_shader_parameter("farbe", tex("stoff_" + k))
				m.set_shader_parameter("relief", tex("stoff_" + k + "_n"))
				var f: Dictionary = LeuteDaten.FABRICS.get(k, {})
				for q: String in f:
					m.set_shader_parameter(q, f[q])
				if colors.has(k):
					m.set_shader_parameter("ton", colors[k])
					m.set_shader_parameter("faerben", 1.0)
		out[k] = m
	return out


static func dressed(model: Node) -> bool:
	return model.has_meta("leute")


static func dress(model: Node, id: String, colors := {}) -> void:
	if dressed(model):
		undress(model)
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var mats := {}
	for lv in 3:
		var mi := sk.get_node_or_null(NODES[lv]) as MeshInstance3D
		if mi == null:
			continue
		mi.set_meta(OLD, [mi.mesh, mi.skin, mi.material_override, mi.visibility_range_begin, mi.visibility_range_end, mi.visibility_range_begin_margin, mi.visibility_range_end_margin, mi.cast_shadow])
		var m := mesh(id, lv)
		var kinds := []
		for i in m.get_surface_count():
			kinds.append(m.surface_get_name(i))
		for k: String in kinds:
			if not mats.has(k):
				mats.merge(materials(id, [k], colors))
		mi.material_override = null
		mi.mesh = m
		mi.skin = skin_of(sk)
		for i in kinds.size():
			mi.set_surface_override_material(i, mats[kinds[i]])
	_add_shadow(sk, id)
	fit(sk)
	model.set_meta("leute", id)
	sk.set_meta(&"leute", id)
	model.set_meta("leute_mats", mats.values())
	_name_tag(model, id)
	cover(model)
	for m: ShaderMaterial in mats.values():
		PersonModel.follow(m)


## Schrift und Ausrüstung, die am alten Körper hängen und beim neuen schon im Netz stecken (Marke `COVERED`), aus- und wieder einblenden.
static func cover(model: Node) -> void:
	for n: Node in model.find_children("*", "Node3D", true, false):
		if n.has_meta(COVERED):
			(n as Node3D).visible = dressed(model) != bool(n.get_meta(COVERED))
		if n.has_meta(SNUG):
			(n as Node3D).transform = n.get_meta(SNUG)[1 if dressed(model) else 0]


## Gibt einem Stück Ausrüstung eine eigene Lage am neuen Körper (der Kopf dort ist schmaler, die Schultern liegen tiefer).
static func snug(n: Node3D, shift: Vector3, size: Vector3) -> void:
	n.set_meta(SNUG, [n.transform, Transform3D(n.transform.basis * Basis.from_scale(size), n.position + shift)])


## Namensschild der Ladenleute: eine kleine Plakette auf der linken Brust, da, wo der Stoff dieser Person liegt (nur aus der Nähe zu sehen).
static func _name_tag(model: Node, id: String) -> void:
	var look: Dictionary = model.get_meta("look", {})
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if look.is_empty() or ClerkLook.tag_part(look) == "" or sk == null or sk.has_node("Schild"):
		return
	if not _tags.has(id):
		var m := mesh(id, 0)
		var best := Vector3(0.075, 1.32, 0.0)
		for i in m.get_surface_count():
			for p: Vector3 in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				if absf(p.x - 0.085) < 0.035 and absf(p.y - 1.31) < 0.03 and p.z > best.z:
					best.z = p.z
		_tags[id] = best
	var bone := sk.find_bone("DEF-spine.003")
	var holder := BoneAttachment3D.new()
	holder.name = "Schild"
	holder.bone_name = "DEF-spine.003"
	holder.set_meta(COVERED, false)
	sk.add_child(holder)
	var at := sk.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis(Vector3.UP, 0.22) * Basis(Vector3.RIGHT, -0.16), _tags[id] + Vector3(0.010, 0, 0.003))
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.062, 0.021, 0.003)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.86, 0.84)
	mat.roughness = 0.4
	box.material = mat
	plate.mesh = box
	plate.transform = at
	plate.visibility_range_end = 12.0
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(plate)
	var l := Label3D.new()
	l.text = look["tag_name"]
	l.font_size = 48
	l.outline_size = 0
	l.pixel_size = 0.00033 if l.text.length() < 7 else 0.00026
	l.modulate = Color(0.08, 0.09, 0.12)
	l.shaded = true
	l.double_sided = false
	l.visibility_range_end = 4.0
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.transform = at * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0019))
	holder.add_child(l)


## Der Schatten hängt an einem eigenen Knoten; die beiden nahen Stufen werfen keinen. Die ferne wirft ihren eigenen.
static func _add_shadow(sk: Skeleton3D, id: String) -> void:
	var near := sk.get_node(NODES[0]) as MeshInstance3D
	var on := near.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          # aus: `Pedestrian` hat die Schatten in der Ferne abgestellt
	var s := MeshInstance3D.new()
	s.name = SHADOW
	s.mesh = shadow_mesh(id)
	s.skin = near.skin
	s.extra_cull_margin = near.extra_cull_margin
	sk.add_child(s)
	s.skeleton = NodePath("..")
	for e in [[NODES[0], GeometryInstance3D.SHADOW_CASTING_SETTING_OFF], [NODES[1], GeometryInstance3D.SHADOW_CASTING_SETTING_OFF],
			[NODES[2], GeometryInstance3D.SHADOW_CASTING_SETTING_ON], [SHADOW, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY]]:
		var mi := sk.get_node_or_null(String(e[0])) as MeshInstance3D
		if mi != null:
			mi.set_meta(CAST, e[1])
			mi.cast_shadow = e[1] if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.visible = on


## Setzt einen Wert des Gesichts (Blick, Lid, Miene, Kopfachsen) an der nahen und der mittleren Stufe.
static func set_face(near: GeometryInstance3D, key: StringName, value: Variant) -> void:
	near.set_instance_shader_parameter(key, value)
	if near.has_meta(OLD):
		var mid := near.get_parent().get_node_or_null(NODES[1]) as GeometryInstance3D
		if mid != null:
			mid.set_instance_shader_parameter(key, value)


## Abstände der Stufen nach der Grafikstufe. Ohne Übergangszonen: In einer Zone ist eine frisch umgezogene Figur in beiden Stufen unsichtbar, bis
## sie sich bewegt. Das Ende der fernen Stufe gehört dem Streamer (`actor_stream.gd`) und bleibt, wie es ist.
static func fit(sk: Node) -> void:
	var r: Array = RANGES.get(PlatzLook.quality, RANGES[2])
	for lv in 3:
		var mi := sk.get_node_or_null(NODES[lv]) as MeshInstance3D
		if mi == null:
			continue
		mi.visibility_range_begin = 0.0 if lv == 0 else float(r[lv - 1])
		mi.visibility_range_begin_margin = 0.0
		if lv < 2:
			mi.visibility_range_end = r[lv]
			mi.visibility_range_end_margin = 0.0
	var s := sk.get_node_or_null(SHADOW) as MeshInstance3D
	if s != null:
		s.visibility_range_end = r[1]


static func undress(model: Node) -> void:
	if not dressed(model):
		return
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var dark := (sk.get_node(NODES[2]) as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var s := sk.get_node_or_null(SHADOW)
	if s != null:
		sk.remove_child(s)
		s.queue_free()
	for n: String in NODES:
		var mi := sk.get_node_or_null(n) as MeshInstance3D
		if mi == null or not mi.has_meta(OLD):
			continue
		var a: Array = mi.get_meta(OLD)
		for i in mi.get_surface_override_material_count():
			mi.set_surface_override_material(i, null)
		mi.mesh = a[0]
		mi.skin = a[1]
		mi.material_override = a[2]
		mi.visibility_range_begin = a[3]
		mi.visibility_range_begin_margin = a[5]
		if n != NODES[2]:
			mi.visibility_range_end = a[4]
			mi.visibility_range_end_margin = a[6]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if dark else (a[7] if n == NODES[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		mi.remove_meta(CAST)
		mi.remove_meta(OLD)
	LeuteHandy.release(sk)
	sk.remove_meta(&"leute")
	model.remove_meta("leute")
	model.remove_meta("leute_mats")
	cover(model)

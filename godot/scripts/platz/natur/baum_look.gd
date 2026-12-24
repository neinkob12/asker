class_name BaumLook
extends RefCounted
## Netze und Materialien der neuen Bäume am Vorzeige-Platz (Auftrag 68, docs/platz/natur.md). Kennt kein Autoload, damit Bilder ohne Stadt gehen.

const DIR := "res://assets/platz/natur/"
## Rinde je Zweigbild: [Bild, Borke am Fuß, Ton]
const BARK := {"platane": ["platane", true, Color(1, 1, 1)], "linde": ["rinde", false, Color(1.42, 1.38, 1.30)], "ahorn": ["rinde", false, Color(1.48, 1.44, 1.36)],
	"robinie": ["rinde", false, Color(1.36, 1.29, 1.18)], "birke": ["birke", false, Color(1, 1, 1)]}
## Ton des Laubs (Faktor auf das Blattfoto)
const LEAF := {"platane": Color(1.06, 1.04, 1.06), "linde": Color(1.10, 1.07, 1.05), "ahorn": Color(1.12, 1.08, 1.08), "robinie": Color(1, 1, 1), "birke": Color(1, 1, 1)}

## Nummer `variant` in placement.json -> neue Bäume (abwechselnd). Der junge Baum mit Pfählen (6) bleibt, wie er ist.
const KINDS := {0: ["linde"], 1: ["pappel"], 2: ["platane_a", "platane_c"], 3: ["ahorn"], 4: ["birke"], 5: ["platane_b"], 7: ["robinie"]}
## Stufen: bis zu diesen Abständen (m) nah und mittel, dann fern bis zum Ende. Je Güte (1 mittel, 2 hoch); dazwischen lösen sich die Stufen auf 5 m auf.
const RANGES := {2: [22.0, 46.0, 230.0], 1: [12.0, 38.0, 180.0]}
const BAND := 5.0

static var _mats := {}
static var _meshes := {}


## Steht dieser Baum (Eintrag aus placement.json) am Vorzeige-Platz und hat ein neues Modell? Hängt nicht am Schalter.
static func replaces(t: Dictionary) -> bool:
	return KINDS.has(int(t["variant"])) and in_place(Vector3(float(t["x"]), 0.0, -float(t["y"])))


static func in_place(p: Vector3) -> bool:
	return Vector2(p.x - PlatzLook.CENTER.x, p.z - PlatzLook.CENTER.z).length() < PlatzLook.RADIUS + PlatzLook.FADE


## Baum als Knoten mit drei Stufen, Höhe in Metern.
static func tree(kind: String, height: float) -> Node3D:
	var out := Node3D.new()
	var list := meshes(kind)
	out.scale = Vector3.ONE * (height / (list[0] as Mesh).get_aabb().end.y)
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.name = "Stufe%d" % i
		mi.mesh = list[i]
		if i < 2:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.add_child(mi)
	for i in 2:                                          # Schatten: unter dem eigenen Baum die mittlere Stufe, sonst die ferne; das spart viele Dreiecke
		var mi := MeshInstance3D.new()
		mi.name = "Schatten%d" % i
		mi.mesh = list[i + 1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		out.add_child(mi)
	return out


## Setzt die Abstände der Stufen (Güte 1 oder 2). Die Auflösung rechnet der Shader (`stufe`), die Engine schaltet nur ganz ab.
static func set_ranges(tree_node: Node3D, quality: int) -> void:
	var r: Array = RANGES[clampi(quality, 1, 2)]
	for i in 3:
		var mi := tree_node.get_child(i) as MeshInstance3D
		var from: float = 0.0 if i == 0 else r[i - 1]
		mi.visibility_range_begin = maxf(from - BAND, 0.0)
		mi.visibility_range_end = r[i] + BAND
		mi.set_instance_shader_parameter("stufe", Vector2(from, r[i]))
	for i in 2:
		var mi := tree_node.get_child(3 + i) as MeshInstance3D
		mi.visibility_range_begin = 0.0 if i == 0 else float(r[0]) * 0.5
		mi.visibility_range_end = float(r[0]) * 0.5 if i == 0 else float(r[1])


## Die drei Stufen (nah, mittel, fern) eines Baums; Oberfläche 0 Holz, 1 Laub.
static func meshes(kind: String) -> Array:
	if not _meshes.has(kind):
		var scene := (load(DIR + "baum_%s.glb" % kind) as PackedScene).instantiate()
		var out: Array = [null, null, null]
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var mesh := mi.mesh as ArrayMesh
			for s in mesh.get_surface_count():
				mesh.surface_set_material(s, material(mesh.surface_get_material(s).resource_name))
			out[int(String(mi.name).right(1))] = mesh
		scene.free()
		_meshes[kind] = out
	return _meshes[kind]


static func material(id: String) -> ShaderMaterial:
	if _mats.has(id):
		return _mats[id]
	var m := ShaderMaterial.new()
	m.resource_name = id
	var art := id.get_slice("_", 0)
	if id.ends_with("_holz"):
		var b: Array = BARK[art]
		m.shader = preload("res://shaders/platz/rinde.gdshader")
		m.set_shader_parameter("farbe", load(DIR + b[0] + "_farbe.jpg"))
		m.set_shader_parameter("flaeche", load(DIR + b[0] + "_flaeche.jpg"))
		m.set_shader_parameter("ton", b[2])
		if b[1]:
			m.set_shader_parameter("mit_borke", 1.0)
			m.set_shader_parameter("borke", load(DIR + "borke_farbe.jpg"))
			m.set_shader_parameter("borke_flaeche", load(DIR + "borke_flaeche.jpg"))
	else:
		m.shader = preload("res://shaders/platz/laub.gdshader")
		m.set_shader_parameter("farbe", load(DIR + id + ".webp"))
		m.set_shader_parameter("relief", load(DIR + id + "_normale.webp"))
		m.set_shader_parameter("ton", LEAF[art])
		m.set_shader_parameter("bogen", 1024.0 if id.ends_with("_fern") else 2048.0)
	_mats[id] = m
	return m

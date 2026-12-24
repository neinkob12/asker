class_name AutoLook
extends RefCounted
## Feine Autos am Vorzeige-Platz (Auftrag 68, docs/platz/natur.md): Netze aus `tools/platz/build_autos.py`, Materialien und die Maße des Innenraums
## für das Glas. Hängt nicht am Spiel, damit das Labor (`tools/platz/shot_auto.gd`) dieselben Wagen zeigt.

const DIR := "res://assets/platz/natur/"
const SHADERS := "res://shaders/platz/"
## Modelle mit feiner Fassung; alle anderen behalten ihr Netz und bekommen nur Lack, Kunststoff und Glas.
const FINE := ["limousine", "kombi", "klein", "suv", "kompakt", "coupe", "minivan", "van", "taxi"]
## Kleinteile: [metall, rau, glanz, spiegel, staubig]
const PARTS := {
	"metal": [0.9, 0.16, 0.5, 0.9, 0.0],
	"felge": [0.75, 0.30, 0.5, 0.45, 1.0],
	"reflektor": [1.0, 0.10, 0.5, 0.9, 0.35],
	"gloss": [0.0, 0.06, 0.5, 0.9, 0.0],
	"linse": [0.0, 0.05, 0.6, 1.2, 0.0],
	"light_rear": [0.0, 0.12, 0.5, 0.5, 0.0],
	"kunst": [0.0, 0.55, 0.45, 0.15, 0.0],
	"rad_gummi": [0.0, 0.82, 0.32, 0.0, 0.0],
	"light_front": [0.0, 0.08, 0.5, 0.8, 0.0],
	"sign": [0.0, 0.5, 0.5, 0.0, 0.0],
}

static var _meshes := {}
static var _mats := {}


static func has(model: String) -> bool:
	return model in FINE and ResourceLoader.exists(DIR + "auto_%s.glb" % model)


## Ganzes Auto der feinen Stufe (Räder eingebacken) für die Sammelbilder der geparkten Wagen.
static func mesh(model: String) -> ArrayMesh:
	if _meshes.has(model):
		return _meshes[model]
	var root := (load(DIR + "auto_%s.glb" % model) as PackedScene).instantiate()
	var src := (root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh as ArrayMesh
	var old := CarModels.merged(model)                   # baut nebenbei Glas und Kunststoff des Modells (`CarScreen`)
	var shared := {}
	for s in old.get_surface_count():
		shared[old.surface_get_name(s)] = old.surface_get_material(s)
	for s in src.get_surface_count():
		var m := src.surface_get_material(s)
		var key := m.resource_name if m != null else ""
		src.surface_set_name(s, key)
		src.surface_set_material(s, shared[key] if key in ["paint", "glass", "plastic"] and shared.has(key) else material(key, model))
	root.free()
	_meshes[model] = src
	return src


static func material(key: String, model: String) -> ShaderMaterial:
	var id := key + model if key == "gummi" else key
	if _mats.has(id):
		return _mats[id]
	var m := ShaderMaterial.new()
	m.resource_name = key
	match key:
		"gummi":
			m.shader = load(SHADERS + "reifen.gdshader")
			m.set_shader_parameter("breite", 0.099)
		"schild":
			m.shader = load(SHADERS + "schild.gdshader")
			m.set_shader_parameter("bogen", load(DIR + "schilder.webp"))
		"deckel", "deckel_rot":
			m.shader = load(SHADERS + "autodeckel.gdshader")
			m.set_shader_parameter("toenung", Vector3(0.42, 0.006, 0.008) if key == "deckel_rot" else Vector3(0.02, 0.02, 0.022))
			m.set_shader_parameter("deckung", 0.80 if key == "deckel_rot" else 0.05)
			m.set_shader_parameter("riffel", 1.0 if key == "deckel_rot" else 0.0)
		_:
			m.shader = load(SHADERS + "autoteil.gdshader")
			var v: Array = PARTS.get(key, PARTS["gloss"])
			for i in 5:
				m.set_shader_parameter(["metall", "rau", "glanz", "spiegel", "staubig"][i], v[i])
			m.set_shader_parameter("linse", 1.0 if key in ["linse", "light_front"] else 0.0)
	_mats[id] = m
	return m


## Gibt dem Glas eines Modells die Maße seines Innenraums; das alte Bild benutzt sie nicht.
static func furnish(model: String) -> void:
	var body: ArrayMesh = CarModels.parts(model)["body"]
	var lay := CarGlass.layout_of(body, body.get_aabb().position.y)
	for s in body.get_surface_count():
		if body.surface_get_name(s) != "glass":
			continue
		var m := body.surface_get_material(s) as ShaderMaterial
		if m == null:
			return
		for key: String in ["cab_min", "cab_max", "belt", "seat"]:
			m.set_shader_parameter(key, lay[key])
		m.set_shader_parameter("bench", 1.0 if lay["bench"] else 0.0)
		m.set_shader_parameter("rear", Vector2((lay["rear"] as Vector3).y, (lay["rear"] as Vector3).z))
		m.set_shader_parameter("cab_da", 1.0)
		return


## Scheiben von Bahn und Bus: ein zweiter Durchgang spiegelt Himmel und Häuserzeile darüber. Aus nimmt ihn wieder weg.
static func glaze(glass: StandardMaterial3D, on: bool) -> void:
	glass.next_pass = material("deckel", "") if on else null

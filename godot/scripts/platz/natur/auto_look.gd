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

const SHADOW_Y := 0.022                      # m über dem Boden

static var _meshes := {}
static var _mats := {}
static var _plates := {}
static var _shadows := {}


static func has(model: String) -> bool:
	return model in FINE and ResourceLoader.exists(DIR + "auto_%s.glb" % model)


## Netze einer feinen Fassung: {"Auto": ganzes Auto mit Rädern (Sammelbilder der geparkten Wagen), "rad_l", "rad_r", "bremse_l", "bremse_r" mit der
## Nabe im Ursprung (fahrende Autos)}. Die Ecken tragen die Nummer ihres Teils, `teile` im Shader blendet sie aus.
static func meshes(model: String) -> Dictionary:
	if _meshes.has(model):
		return _meshes[model]
	var old := CarModels.merged(model)                   # baut nebenbei Glas und Kunststoff des Modells (`CarScreen`)
	var shared := {}
	for from: ArrayMesh in [old, CarModels.parts(model)["body"]]:            # der Kunststoff des nahen Modells kennt Wischer, Beulen und Teile
		for s in from.get_surface_count():
			if from == old or from.surface_get_name(s) == "plastic":
				shared[from.surface_get_name(s)] = from.surface_get_material(s)
	var root := (load(DIR + "auto_%s.glb" % model) as PackedScene).instantiate()
	var out := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var src := mi.mesh as ArrayMesh
		for s in src.get_surface_count():
			var m := src.surface_get_material(s)
			var key := m.resource_name if m != null else ""
			src.surface_set_name(s, key)
			src.surface_set_material(s, shared[key] if key in ["paint", "glass", "plastic"] and shared.has(key) else material(key, model))
		out[String(mi.name)] = src
	root.free()
	_add_shadow(out["Auto"], model)
	_meshes[model] = out
	return out


static func mesh(model: String) -> ArrayMesh:
	return meshes(model)["Auto"]


## Weicher Schatten am Boden, eine Fläche im Netz der geparkten; fahrende tragen ihn als eigenen Knoten, sonst taucht er beim Einfedern ab.
static func shadow_arrays(half: Vector2) -> Array:
	var h := half + Vector2(0.45, 0.45)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-h.x, SHADOW_Y, -h.y), Vector3(h.x, SHADOW_Y, -h.y), Vector3(h.x, SHADOW_Y, h.y), Vector3(-h.x, SHADOW_Y, h.y)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	return arr


static func _add_shadow(m: ArrayMesh, model: String) -> void:
	var box := m.get_aabb()
	var half := Vector2(box.end.x * 0.90, box.size.z * 0.5)                   # ohne die Spiegel
	var mat := ShaderMaterial.new()
	mat.resource_name = "schatten"
	mat.shader = load(SHADERS + "autoschatten.gdshader")
	mat.set_shader_parameter("halb", half)
	mat.render_priority = -1
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shadow_arrays(half))
	m.surface_set_name(m.get_surface_count() - 1, "schatten")
	m.surface_set_material(m.get_surface_count() - 1, mat)
	var alone := ArrayMesh.new()
	alone.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shadow_arrays(half))
	alone.surface_set_material(0, mat)
	_shadows[model] = alone


static func shadow(model: String) -> ArrayMesh:
	meshes(model)
	return _shadows[model]


## Mitte der Kennzeichen vorn und hinten; weit weg, wenn es keines gibt.
static func plates(model: String) -> Array:
	if not _plates.has(model):
		var out := [Vector3(0, -9, 0), Vector3(0, -9, 0)]
		var m := mesh(model)
		for s in m.get_surface_count():
			if m.surface_get_name(s) != "schild":
				continue
			var n := [0, 0]
			var sum := [Vector3.ZERO, Vector3.ZERO]
			for v: Vector3 in m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var i := 0 if v.z < 0.0 else 1
				n[i] += 1
				sum[i] += v
			for i in 2:
				if n[i] > 0:
					out[i] = sum[i] / n[i]
		_plates[model] = out
	return _plates[model]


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
			m.set_shader_parameter("toenung", Vector3(0.12, 0.002, 0.003) if key == "deckel_rot" else Vector3(0.02, 0.02, 0.022))
			m.set_shader_parameter("deckung", 0.70 if key == "deckel_rot" else 0.05)
			m.set_shader_parameter("riffel", 1.0 if key == "deckel_rot" else 0.0)
		_:
			m.shader = load(SHADERS + "autoteil.gdshader")
			var v: Array = PARTS.get(key, PARTS["gloss"])
			for i in 5:
				m.set_shader_parameter(["metall", "rau", "glanz", "spiegel", "staubig"][i], v[i])
			m.set_shader_parameter("lampe", {"light_front": 1.0, "linse": 1.0, "light_rear": 2.0}.get(key, 0.0))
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

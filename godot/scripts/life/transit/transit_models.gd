extends RefCounted
## Modelle von Stadtbahn und Bus (Auftrag 56): lädt die GLB-Dateien aus `tools/build_transit.py`, trennt feste Flächen und Glas
## (Glas wirft keinen Schatten, sonst käme kein Tageslicht hinein) und legt die gemeinsamen Materialien an. Dazu die Maße aus
## `data/transit_layout.json` (dieselbe Quelle wie die Modelle).

const SHADER := preload("res://scripts/life/transit/transit_body.gdshader")
const INSIDE := preload("res://scripts/life/transit/transit_inside.gdshader")
const DIR := "res://assets/vehicles/"
const SHOPS := "res://assets/shops/"    # die gemeinsamen Oberflächen und Spuren der Läden

static var _parts := {}                 # "name/Knoten" -> {"solid": ArrayMesh, "glass": ArrayMesh}
static var _layout := {}
static var _mat: ShaderMaterial
static var _bellow_mat: ShaderMaterial
static var _glass: StandardMaterial3D
static var _inside := {}                # Material des genauen Innenraums je Knoten von transit_innen.glb
static var _night := 0.0


static func layout(kind: String) -> Dictionary:
	if _layout.is_empty():
		var f := FileAccess.open("res://data/transit_layout.json", FileAccess.READ)
		_layout = JSON.parse_string(f.get_as_text())
	return _layout[kind]


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func bellow_material() -> ShaderMaterial:
	if _bellow_mat == null:
		_bellow_mat = ShaderMaterial.new()
		_bellow_mat.shader = SHADER
		_bellow_mat.set_shader_parameter("bend_half", float(layout("tram")["bellow"]) + 0.01)
	return _bellow_mat


## Material des genauen Innenraums (Knoten `name` in transit_innen.glb).
static func inside_material(name: String) -> ShaderMaterial:
	if not _inside.has(name):
		var m := ShaderMaterial.new()
		m.shader = INSIDE
		m.set_shader_parameter("oberflaechen", load(SHOPS + "oberflaechen.jpg"))
		m.set_shader_parameter("relief", load(SHOPS + "oberflaechen_relief.jpg"))
		m.set_shader_parameter("spuren_bild", load(SHOPS + "spuren.png"))
		m.set_shader_parameter("bilder", load(DIR + "transit_innen.jpg"))
		m.set_shader_parameter("night", _night)
		if name == "transit_bellows":
			m.set_shader_parameter("bend_half", float(layout("tram")["bellow"]) + 0.01)
		var bus := name.begins_with("bus")
		m.set_shader_parameter("licht_y", float(layout("bus" if bus else "tram")["ceil"]))
		_inside[name] = m
	return _inside[name]


## Der genaue Innenraum eines Teils (nur in der Nähe gezeichnet, siehe `B.INNER_RANGE`).
static func inside(name: String) -> ArrayMesh:
	return part("transit_innen", name)["solid"]


static func glass() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.03, 0.045, 0.06, 0.42)
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.roughness = 0.06
		_glass.metallic = 0.0
		_glass.metallic_specular = 0.7
		_glass.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
	return _glass


## Nachtanteil 0..1 für alle Fahrzeuge (Innenlicht, Lampen).
static func set_night(v: float) -> void:
	material().set_shader_parameter("night", v)
	bellow_material().set_shader_parameter("night", v)
	_night = v
	for k in _inside:
		(_inside[k] as ShaderMaterial).set_shader_parameter("night", v)


## Knoten `node` der Datei `name` als {"solid", "glass"} (je ein Mesh mit einer Fläche, oder null).
static func part(name: String, node := "Body") -> Dictionary:
	var key := name + "/" + node
	if _parts.has(key):
		return _parts[key]
	var out := {"solid": null, "glass": null}
	var root := (load(DIR + name + ".glb") as PackedScene).instantiate()
	var mi := root.find_child(node, true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			var is_glass: bool = mi.mesh.surface_get_material(s).resource_name == "glass"
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mi.mesh.surface_get_arrays(s))
			var mat: Material = glass()
			if not is_glass:
				mat = bellow_material()
				if name == "transit_innen":
					mat = inside_material(node)
				elif name != "transit_bellows":
					mat = material()
			m.surface_set_material(0, mat)
			out["glass" if is_glass else "solid"] = m
	root.free()
	_parts[key] = out
	return out


## Kasten und einfacher Innenraum als ein Netz (Knoten „Body“ und „Mitte“): So kostet die mittlere Entfernung keinen zweiten Aufruf.
static func whole(name: String) -> ArrayMesh:
	var key := name + "/ganz"
	if not _parts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for node in ["Body", "Mitte"]:
			var m: ArrayMesh = part(name, node)["solid"]
			if m != null:
				st.append_from(m, 0, Transform3D.IDENTITY)
		var out := st.commit()
		out.surface_set_material(0, material())
		_parts[key] = {"solid": out, "glass": null}
	return _parts[key]["solid"]


## Alle Netze einmal laden (für das Aufwärmen der Shader und gegen einen Ruckler beim ersten Fahrzeug).
static func warm() -> Array:
	var out := []
	for e in [["tram_nf_cab", ["Body", "Mitte", "ShutL", "ShutR", "Far"]], ["tram_nf_mid", ["Body", "Mitte", "ShutL", "ShutR", "Far"]], ["bus_solo", ["Body", "Mitte", "ShutR", "Far"]],
			["transit_innen", ["tram_nf_cab", "tram_nf_mid", "bus_solo", "transit_bellows"]], ["transit_leaf_tram", ["Body"]], ["transit_leaf_bus", ["Body"]], ["transit_bellows", ["Body"]], ["transit_wheel", ["Body"]]]:
		for n in e[1]:
			var p := part(e[0], n)
			for k in p:
				if p[k] != null:
					out.append(p[k])
	for n in ["tram_nf_cab", "tram_nf_mid", "bus_solo"]:
		out.append(whole(n))
	return out

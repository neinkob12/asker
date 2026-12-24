class_name Mats
extends RefCounted
## Gemeinsame Materialien. Alles, was nachts anders aussieht (Fenster, Lichter), hängt an `set_night`.

static var _shaders: Dictionary = {}
static var _facade: ShaderMaterial
static var _roof: ShaderMaterial
static var _ground: Dictionary = {}
static var _emissive: Array = []   # [material, tagesenergie, nachtenergie]

const GROUND_KINDS := {
	"asphalt": 0, "sidewalk": 1, "curb": 2, "lawn": 3, "trackbed": 4, "rail": 5, "marking": 6, "plaza": 7,
	"gutter": 8, "groove": 9, "setts": 10, "ballast": 11, "cobbles": 12, "slabs": 13,
}


static func shader(name: String) -> Shader:
	if not _shaders.has(name):
		_shaders[name] = load("res://shaders/%s.gdshader" % name)
	return _shaders[name]


static func facade() -> ShaderMaterial:
	if _facade == null:
		_facade = ShaderMaterial.new()
		_facade.shader = shader("facade")
	return _facade


static func roof() -> ShaderMaterial:
	if _roof == null:
		_roof = ShaderMaterial.new()
		_roof.shader = shader("roof")
	return _roof


static func ground(kind_name: String) -> ShaderMaterial:
	if not _ground.has(kind_name):
		var m := ShaderMaterial.new()
		m.shader = shader({"marking": "ground_marking", "curb": "ground_edge", "gutter": "ground_edge"}.get(kind_name, "ground"))     # nur Striche brauchen Alpha
		m.set_shader_parameter("kind", GROUND_KINDS[kind_name])
		if kind_name == "lawn":
			Wiese.dress(m)                    # Auftrag 67: eigener Shader mit Bildern, `Wiese.switch` schaltet ihn
			if Wiese.on:
				m.shader = shader("wiese")
		if kind_name == "marking":
			m.render_priority = 1
		_ground[kind_name] = m
	return _ground[kind_name]


## Einzelne Bordsteine in der Nähe (Auftrag 66, `CurbStones`). Steht bei den Böden, damit Nässe und Pfützen auch hier ankommen.
static func curb_stone() -> ShaderMaterial:
	if not _ground.has("curb_stone"):
		var m := ShaderMaterial.new()
		m.shader = shader("curb_stone")
		_ground["curb_stone"] = m
	return _ground["curb_stone"]


## Erde in den Baumscheiben an der Straße (Auftrag 67). Steht bei den Böden, damit die Nässe ankommt.
static func soil() -> ShaderMaterial:
	if not _ground.has("soil"):
		var m := ShaderMaterial.new()
		m.shader = shader("wiese")
		Wiese.dress(m)
		m.set_shader_parameter("nur_erde", 1.0)
		_ground["soil"] = m
	return _ground["soil"]


## Belag der Bahnsteige (Auftrag 66, `bahnsteig.gdshader`): Noppenplatten, Rillenstreifen, Pflaster. Steht bei den Böden wegen der Nässe.
const PLATFORM_KINDS := {"studs": 0, "groove": 1, "paver": 2}
static func platform(src: StandardMaterial3D) -> ShaderMaterial:
	var key := "bahnsteig_" + src.resource_name
	if not _ground.has(key):
		var m := ShaderMaterial.new()
		m.shader = shader("bahnsteig")
		m.set_shader_parameter("albedo", src.albedo_color)
		m.set_shader_parameter("muster", PLATFORM_KINDS[src.resource_name])
		_ground[key] = m
	return _ground[key]


## Erde in den Baumscheiben an der Straße (Auftrag 67). Steht bei den Böden, damit die Nässe ankommt.
static func soil() -> ShaderMaterial:
	if not _ground.has("soil"):
		var m := ShaderMaterial.new()
		m.shader = shader("wiese")
		Wiese.dress(m)
		m.set_shader_parameter("nur_erde", 1.0)
		_ground["soil"] = m
	return _ground["soil"]


## Material für einen Teil eines Welt-Meshes anhand seines Namens aus der GLB-Datei.
static func world_material(material_name: String) -> Material:
	match material_name:
		"facade":
			return facade()
		"roof":
			return roof()
		"trim":
			return trim()
		_:
			if GROUND_KINDS.has(material_name):
				return ground(material_name)
	return null


## Leisten an den Häusern (Sockel, Gesims, Rinne, Attika): flächig, Farbe je Ecke.
static var _trim: ShaderMaterial
static func trim() -> ShaderMaterial:
	if _trim == null:
		_trim = ShaderMaterial.new()
		_trim.shader = shader("flat")
		_trim.set_shader_parameter("albedo", Color(1, 1, 1))
		_trim.set_shader_parameter("use_vertex_color", 1.0)
		_trim.set_shader_parameter("roughness", 0.9)
		_trim.set_shader_parameter("stoff", 1.0)
		_trim.set_shader_parameter("stoff_size", 1.4)
	return _trim


## Flächig geschattete Variante eines importierten Materials (Auftrag: kräftige Facetten, matte Farben).
static var _flat_cache := {}
static func flat_from(src: StandardMaterial3D) -> ShaderMaterial:
	if src.resource_name == "kit_glass":
		return pane()
	var stoff: Array = STOFFE.get(src.resource_name, [-1.0, 1.0])
	var key := "%s|%s|%s|%s" % [src.albedo_color.to_html(), src.vertex_color_use_as_albedo, src.roughness, stoff[0]]
	if _flat_cache.has(key):
		return _flat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = shader("flat")
	m.set_shader_parameter("albedo", src.albedo_color)
	m.set_shader_parameter("use_vertex_color", 1.0 if src.vertex_color_use_as_albedo else 0.0)
	m.set_shader_parameter("roughness", clampf(maxf(src.roughness, 0.8), 0.0, 1.0))
	m.set_shader_parameter("stoff", stoff[0])
	m.set_shader_parameter("stoff_size", stoff[1])
	_flat_cache[key] = m
	return m


## Gegenstände mit weichen Normalen aus dem Modell (Auftrag 59, `prop.gdshader`): Straßenmöbel aus `tools/build_props.py`.
static var _prop_cache := {}
static func prop_from(src: StandardMaterial3D) -> ShaderMaterial:
	var stoff: Array = STOFFE.get(src.resource_name, [-1.0, 1.0])
	var key := "%s|%s|%s|%s|%s" % [src.resource_name, src.albedo_color.to_html(), src.vertex_color_use_as_albedo, src.roughness, src.metallic]
	if _prop_cache.has(key):
		return _prop_cache[key]
	if src.resource_name == "grid":           # Gittermatte der Parkbank
		var g := ShaderMaterial.new()
		g.shader = shader("gitter")
		_prop_cache[key] = g
		return g
	var m := ShaderMaterial.new()
	m.shader = shader("prop")
	m.set_shader_parameter("albedo", src.albedo_color)
	m.set_shader_parameter("use_vertex_color", 1.0 if src.vertex_color_use_as_albedo else 0.0)
	m.set_shader_parameter("roughness", src.roughness)
	m.set_shader_parameter("metallic", src.metallic)
	m.set_shader_parameter("dirt", 0.35 if src.resource_name in ["print", "fabric"] else (0.45 if src.metallic > 0.5 else 0.7))
	m.set_shader_parameter("grain", 1.0 if src.resource_name.begins_with("wood") else 0.0)
	m.set_shader_parameter("upright", 1.0 if src.resource_name == "wood_up" else 0.0)
	m.set_shader_parameter("stoff", stoff[0])
	m.set_shader_parameter("stoff_size", stoff[1])
	_prop_cache[key] = m
	return m


## Laub der Bäume und Büsche (Auftrag 59): weiche Normalen, von beiden Seiten sichtbar, leicht durchscheinend, wiegt sich im Wind.
## `core` = Kern der Krone mit gemaltem Laub, sonst nur einzelne Blätter.
static var _leaves: Array[ShaderMaterial] = [null, null]
static func leaves(core := true) -> ShaderMaterial:
	var i := 1 if core else 0
	if _leaves[i] == null:
		_leaves[i] = ShaderMaterial.new()
		_leaves[i].shader = shader("leaf")
		_leaves[i].set_shader_parameter("core", float(i))
	return _leaves[i]


## Blätter der Büsche, Hecken und des Efeus: wie das Laub der Bäume, mit Blattadern aus einem Foto (Auftrag 67).
static var _bush: ShaderMaterial
static func bush() -> ShaderMaterial:
	if _bush == null:
		_bush = ShaderMaterial.new()
		_bush.shader = shader("leaf")
		_bush.set_shader_parameter("blatt", Wiese.leaf_picture())
		_bush.set_shader_parameter("mit_blatt", 1.0)
		_bush.set_shader_parameter("wiegen", Vector2(-0.2, 1.0))
	return _bush


## Oberfläche je Materialname der GLB-Dateien (Auftrag 57): Feld der Materialkarte (M_* in material.gdshaderinc), Größe in Metern.
const STOFFE := {
	"wood": [14.0, 1.3], "wood_up": [14.0, 1.3], "bark": [2.0, 1.1], "concrete": [2.0, 1.8], "slab": [1.0, 1.0], "stone": [1.0, 1.4], "sill": [1.0, 0.9], "roofing": [12.0, 1.7],
}


## Scheiben der Türen und Schaufenster aus dem Fassadenbaukasten: spiegeln Himmel und Häuserzeile (Auftrag 57).
static var _pane: ShaderMaterial
static func pane() -> ShaderMaterial:
	if _pane == null:
		_pane = ShaderMaterial.new()
		_pane.shader = shader("scheibe")
	return _pane


## Lichtkegel unter den Laternen (Auftrag 57); folgt der Tageszeit wie die Lichtscheine.
static var _cone: ShaderMaterial
static func lamp_cone() -> ShaderMaterial:
	if _cone == null:
		_cone = ShaderMaterial.new()
		_cone.shader = shader("lichtkegel")
		_glows.append(_cone)
	return _cone


## Lack eines Autos als eigenes ShaderMaterial (für fahrbare Autos); im MultiMesh kommt die Farbe aus INSTANCE_CUSTOM.
static func paint(color: Color = Color(0.5, 0.5, 0.5)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader("paint")
	m.set_shader_parameter("tint", color)
	return m


## Merkt ein leuchtendes Material: Energie bei Tag und bei Nacht.
static func register_emissive(m: StandardMaterial3D, day: float, night: float) -> void:
	m.emission_enabled = true
	if m.emission.get_luminance() < 0.01:
		m.emission = Color(1, 0.85, 0.6)
	_emissive.append([m, day, night])


## Lichtschein der Laternen (Material mit dem Shader lampglow): leuchtet ab der Dämmerung.
static var _glows: Array = []
static func lamp_glow(billboard: bool, tint := Color(1.0, 0.6, 0.28)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader("lampglow")
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("billboard", 1.0 if billboard else 0.0)
	if billboard:
		m.set_shader_parameter("strength", 0.9)
		m.set_shader_parameter("power", 3.0)
	else:
		m.set_shader_parameter("strength", 0.5)
	_glows.append(m)
	return m


## Ladenfronten (shaders/shopfront.gdshader): Farbe je Ecke, abends warmer Schein vom Schaufenster; folgt der Tageszeit wie die Lichtscheine.
static var _shopfront: ShaderMaterial
static func shopfront() -> ShaderMaterial:
	if _shopfront == null:
		_shopfront = ShaderMaterial.new()
		_shopfront.shader = shader("shopfront")
		_glows.append(_shopfront)
	return _shopfront


## Ladenfronten mit Schrift, Auslage und Markise (Auftrag 56, shaders/shop_front.gdshader); folgt der Tageszeit wie die Lichtscheine.
static var _shop_front_mesh: ShaderMaterial
static func shop_front_mesh() -> ShaderMaterial:
	if _shop_front_mesh == null:
		_shop_front_mesh = ShaderMaterial.new()
		_shop_front_mesh.shader = shader("shop_front")
		_glows.append(_shop_front_mesh)
	return _shop_front_mesh


## Wie stark die Laternen brennen (0 Tag .. 1 Nacht): schon in der Dämmerung gut sichtbar.
static func lamp_level(amount: float) -> float:
	return clampf(amount * 1.8, 0.0, 1.0)


static func set_night(amount: float) -> void:
	RenderingServer.global_shader_parameter_set("probe_nacht", amount)
	for g in _glows:
		g.set_shader_parameter("night", lamp_level(amount))
	if _facade:
		_facade.set_shader_parameter("night", amount)
	for e in _emissive:
		var m: StandardMaterial3D = e[0]
		m.emission_energy_multiplier = lerpf(e[1], e[2], amount)


static func set_wetness(amount: float) -> void:
	Halme.set_wet(amount)
	for k in _ground:
		_ground[k].set_shader_parameter("wetness", amount)


## Pfützen und Regenringe auf dem Boden (Wetter, Strang life). Unabhängig vom nassen Boden der Nacht.
static var _puddles_set := Vector2(-1.0, -1.0)
static var _puddles_n := 0
static func set_puddles(puddle: float, ripples: float) -> void:
	# Auftrag 56 (`tempo`): nur bei merklicher Änderung (oder neuem Material) setzen, sonst erneuert die Karte jedes Mal zehn Puffer
	var v := Vector2(puddle, ripples)
	if v.distance_to(_puddles_set) < 0.004 and _puddles_n == _ground.size() and (puddle > 0.0) == (_puddles_set.x > 0.0):
		return
	_puddles_set = v
	if _cone:
		_cone.set_shader_parameter("dunst", clampf(puddle, 0.0, 1.0))
	_puddles_n = _ground.size()
	for k in _ground:
		_ground[k].set_shader_parameter("puddle", puddle)
		_ground[k].set_shader_parameter("ripples", ripples)


## Fenster nach Uhrzeit und nasse Wände (Wetter, Strang life): Anteil beleuchteter Fenster, Fernseher-Flackern, Nässe 0 bis 1.
static var _facade_life := Vector3(-1.0, -1.0, -1.0)
static func set_facade_life(lit_share: float, tv_flicker: float, wet: float) -> void:
	var v := Vector3(lit_share, tv_flicker, wet)
	if v.distance_to(_facade_life) < 0.002:
		return
	ItemLook.set_wet(wet)
	HomeBlock.set_wet(wet)
	if _facade:
		_facade_life = v
		_facade.set_shader_parameter("lit_share", lit_share)
		_facade.set_shader_parameter("tv_flicker", tv_flicker)
		_facade.set_shader_parameter("wet", wet)

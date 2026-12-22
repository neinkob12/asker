class_name ItemLook
extends RefCounted
## Neue Gegenstände (Auftrag 58, docs/waffen.md): Formen und Oberflächen für alle Waffen, Bierflasche, Handy, Ware, Geld und Wurfdinge.
## Formen: assets/items/gegenstaende.glb (tools/build_items.py), Bilder: farbe.png und flaeche.png (tools/build_item_textures.py),
## Shader: gegenstand*.gdshader. Alles teilt sich diese beiden Sammelbilder und wenige Materialien.
##
## Schalter „Neue Gegenstände“ im Pausenmenü, `-- --gegenstaende=0` startet mit den alten. Wer ein Modell selbst hält und beim Umschalten
## neu bauen muss, steht in der Gruppe `item_look` und hat `item_look_changed(rebuild: bool)`; `rebuild` ist falsch, wenn sich nur die
## Grafikstufe geändert hat.

const GROUP := "item_look"
const PATH := "res://assets/items/gegenstaende.glb"
const NEAR := 7.0                       # ab hier (m) die einfache Fassung ohne Durchsicht
## Teile einer Waffe: Knoten im Modell -> Netz
const WEAPONS := {
	"pistol": {"Body": "pistole_koerper", "Slide": "pistole_schlitten", "Mag": "pistole_magazin"},
	"knife": {"Body": "messer"},
	"revolver": {"Body": "revolver_koerper", "Cylinder": "revolver_trommel", "Hammer": "revolver_hahn"},
	"shotgun": {"Body": "flinte_koerper", "Pump": "flinte_schaft", "Bolt": "flinte_verschluss"},
	"smg": {"Body": "mp_koerper", "Mag": "mp_magazin", "Bolt": "mp_verschluss"},
	"bat": {"Body": "schlaeger"},
	"crowbar": {"Body": "brechstange"},
	"plank": {"Body": "latte"},
	"broken_bottle": {"Body": "scherbe_rand"},
	"knuckles": {"Body": "schlagring"},
}
const HAND_LIFT := 0.25
const BOTTLE_COLORS: Array[Color] = [Color(0.62, 0.36, 0.1), Color(0.2, 0.52, 0.26), Color(0.74, 0.84, 0.82)]   # braun, grün, klar

static var on := true
static var wet := 0.0
static var _low := false                 # Grafikstufe niedrig (`probe_guete` 0)
static var _meshes := {}
static var _mats := {}
static var _tree: SceneTree


## Kennt weder Autoloads noch PhysProps oder HudIcons: Hände und Waffen hängen daran, und die werden auch in Prüfskripten ohne Autoloads gebaut.
static func setup(main: Node) -> void:
	_tree = main.get_tree()
	on = String(main.args.get("gegenstaende", "1")) != "0"
	main.menus.add_pause_toggle("Neue Gegenstände", func() -> int: return 1 if on else 0, func(v: int) -> void: switch(v == 1), ["aus", "an"])


static func switch(v: bool) -> void:
	if v == on:
		return
	on = v
	if _tree != null:
		_tree.call_group(GROUP, "item_look_changed", true)


## Die Grafikstufe hat gewechselt (`GraphicsLevel.apply`).
static func level_changed(quality: int) -> void:
	_low = quality == 0
	if _tree != null:
		_tree.call_group(GROUP, "item_look_changed", false)


## Niedrige Grafikstufe: nichts Durchsichtiges, einfache Formen.
static func simple() -> bool:
	return _low


static func set_wet(v: float) -> void:
	if absf(v - wet) < 0.02 and (v > 0.0) == (wet > 0.0):
		return
	wet = v
	for m: ShaderMaterial in _mats.values():
		m.set_shader_parameter("naesse", v)


static func mesh(key: String) -> ArrayMesh:
	if _meshes.is_empty():
		var root := (load(PATH) as PackedScene).instantiate()
		for n in root.get_children():
			if n is MeshInstance3D:
				_meshes[String(n.name)] = (n as MeshInstance3D).mesh
		root.free()
	return _meshes.get(key)


static func _mat(key: String, shader_name: String, params := {}) -> ShaderMaterial:
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = Mats.shader(shader_name)
		m.set_shader_parameter("farbe", load("res://assets/items/farbe.png"))
		m.set_shader_parameter("flaeche", load("res://assets/items/flaeche.png"))
		m.set_shader_parameter("naesse", wet)
		for k: String in params:
			m.set_shader_parameter(k, params[k])
		_mats[key] = m
	return _mats[key]


## Undurchsichtiges: in der Hand mit etwas Eigenhelligkeit (nachts lesbar), in der Welt ohne.
static func solid(in_hand := false) -> ShaderMaterial:
	return _mat("hand", "gegenstand", {"lift": HAND_LIFT}) if in_hand else _mat("welt", "gegenstand")


# --- Waffen ---

## Tauscht Netze und Material einer fertigen Waffe aus `WeaponModels`. Marker, Ruhelagen und die groben Formen für den Griff bleiben, deshalb
## sitzen die Finger genau wie vorher.
static func dress_weapon(root: Node3D, id: String) -> void:
	if not on or not WEAPONS.has(id):
		return
	var parts: Dictionary = WEAPONS[id]
	for part: String in parts:
		var mi := root.find_child(part, true, false) as MeshInstance3D
		var m := mesh(parts[part])
		if mi != null and m != null:
			mi.mesh = m
			mi.material_override = solid(true)
	if id == "broken_bottle":
		_dress_shard(root.find_child("Body", true, false) as MeshInstance3D)


## Abgebrochene Flasche: leeres braunes Glas über Bruchkante und Halsband; auf der Grafikstufe niedrig undurchsichtig.
static func _dress_shard(body: MeshInstance3D) -> void:
	var glass := MeshInstance3D.new()
	glass.name = "Glas"
	glass.mesh = mesh("scherbe_einfach" if simple() else "scherbe_glas")
	glass.material_override = bottle_far(0) if simple() else _mat("glas_leer", "gegenstand_glas", {"glas": BOTTLE_COLORS[0], "voll": 0.0, "beschlag": 0.0})
	glass.cast_shadow = body.cast_shadow
	glass.layers = body.layers
	body.add_child(glass)


## Kleinteile an festen Knoten (Hülse, Geld und Joint in der Hand, Zigarette): Netz und Material tauschen, wenn der Schalter an ist.
static func dress(mi: MeshInstance3D, key: String, in_hand := false) -> void:
	if on:
		mi.mesh = mesh(key)
		mi.material_override = solid(in_hand)


## Dienstpistole der Beamten: die einfache Fassung derselben Pistole, in einem Netz. Lauf nach +Y, oben nach +Z (Raum der Figurenhand).
static func police_pistol() -> ArrayMesh:
	if not _meshes.has("_dienst"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var turn := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(0, 0, -0.045))
		for part: Array in [["pistole_koerper_fern", 0.0], ["pistole_schlitten_fern", 0.077], ["pistole_magazin_fern", 0.0]]:
			st.append_from(mesh(part[0]), 0, turn * Transform3D(Basis.IDENTITY, Vector3(0, float(part[1]), 0)))
		var m := st.commit()
		m.surface_set_material(0, solid())
		_meshes["_dienst"] = m
	return _meshes["_dienst"]


# --- Bierflasche ---

static func bottle_glass(variant: int) -> ShaderMaterial:
	var v := variant % BOTTLE_COLORS.size()
	return _mat("glas%d" % v, "gegenstand_glas", {"glas": BOTTLE_COLORS[v]})


static func bottle_far(variant: int) -> ShaderMaterial:
	var v := variant % BOTTLE_COLORS.size()
	return _mat("glas_fern%d" % v, "gegenstand", {"faerbung": BOTTLE_COLORS[v].darkened(0.25)})


# --- Handy ---

## Netz und Material eines fertigen Handys tauschen (Kinder „Body“ und „Screen“); Maße und Lage bleiben.
static func dress_phone(root: Node3D, glow: float) -> void:
	if not on:
		return
	var body := root.get_node("Body") as MeshInstance3D
	body.mesh = mesh("handy")
	body.material_override = solid(true)
	var screen := root.get_node("Screen") as MeshInstance3D
	screen.mesh = mesh("handy_schirm")
	screen.material_override = _mat("schirm", "gegenstand_schirm", {"glow": glow})


## Handy in der Hand der Passanten: wenige Dreiecke, das Bild auf dem Schirm wie beim eigenen Handy. Flach in X-Z, der Schirm nach −Y (zum Gesicht).
static func passer_phone() -> Node3D:
	var root := Node3D.new()
	var turn := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)).scaled(Vector3.ONE * 0.76)
	for e: Array in [["handy_fern", solid(), 0.0], ["handy_schirm", _mat("schirm_fern", "gegenstand_schirm", {"glow": 1.0}), -0.0047]]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh(e[0])
		mi.material_override = e[1]
		mi.transform = Transform3D(turn, Vector3(0, float(e[2]), 0))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


# --- Warentütchen ---

## Was im Tütchen liegt: Kennung der Sorte -> Form. Alles andere sind Blüten, gefärbt wie die Sorte in der Anzeige.
const GOODS := {"Platanenharz": "harz", "Veedelsmische": "krume"}


## Tütchen (X quer, Y hoch, Z dick, Verschluss oben) als Kinder von `root`: Folie, Verschluss, Ware. `color` = Farbe der Sorte.
static func build_bag(root: Node3D, sort: String, color: Color) -> void:
	var kind := String(GOODS.get(sort, "bluete"))
	# Ware ist dunkler und stumpfer als die Farbe in der Anzeige
	var c := color.lerp(Color(color.get_luminance(), color.get_luminance(), color.get_luminance()), 0.12).darkened(0.18 if kind == "bluete" else 0.1)
	var parts := [["tuete_verschluss", solid(true)], ["ware_" + kind, _mat("ware_" + color.to_html(), "gegenstand", {"lift": HAND_LIFT, "faerbung": c})], ["tuete_folie", _mat("folie", "gegenstand_folie")]]
	for p: Array in parts:
		var mi := MeshInstance3D.new()
		mi.name = String(p[0])
		mi.mesh = mesh(p[0])
		mi.material_override = p[1]
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

class_name WeaponModels
extends RefCounted
## Modelle der Waffen für die Ego-Hände (Auftrag 55, Strang „hands“). `build(id)` liefert ein `Node3D` aus wenigen Meshes
## (je beweglichem Teil eines, alles andere in `Body`), Maße in Metern wie in echt, Vorbilder frei erfunden (keine Marken).
##
## Aufbau jedes Modells: **+Y** liegt in Richtung der Griffachse (Pistole: Griff nach unten, Schläger: Kopf nach oben),
## **−Z** ist vorn (Lauf, Klinge), +X die rechte Seite. Der Ursprung ist der Mittelpunkt der Faust der rechten Hand.
## Marker (leere `Node3D`): `Muzzle` (Mündung bzw. Spitze/Schlagpunkt), `Grip` (rechte Hand, = Ursprung), `Support` (linke Hand,
## bei Einhandwaffen nur ein Vorschlag), `EjectPort` (Auswurf). Bewegliche Teile: `Slide`, `Hammer`, `Cylinder`, `Pump`, `Bolt`, `Mag`
## (nur die, die die Waffe hat). Die Hand verschiebt sie für Rückstoß, Repetieren und Nachladen.
## Meta am Wurzelknoten: `weapon_id`, `tris` (Dreiecke), `parts` (Meshes), `kind` ("pistol", "revolver", "long", "melee", "knife", "fist").

const IDS := ["pistol", "revolver", "shotgun", "smg", "bat", "knife", "crowbar", "plank", "broken_bottle", "knuckles"]

# Farben (Metall dunkel gebläut, Polymer fast schwarz, Holz warm); das Alpha trägt die Materialart
const STEEL := Color(0.17, 0.18, 0.2, ModelKit.METAL)
const STEEL_LIGHT := Color(0.42, 0.43, 0.45, ModelKit.METAL)
const STEEL_DARK := Color(0.09, 0.095, 0.105, ModelKit.METAL)
const POLY := Color(0.085, 0.085, 0.095, ModelKit.POLY)
const POLY_GRAY := Color(0.2, 0.2, 0.21, ModelKit.POLY)
const GRIP_RUBBER := Color(0.06, 0.055, 0.055, ModelKit.POLY)
const WOOD_DARK := Color(0.28, 0.16, 0.085, ModelKit.WOOD)
const WOOD_LIGHT := Color(0.58, 0.4, 0.22, ModelKit.WOOD)
const WOOD_STOCK := Color(0.17, 0.075, 0.04, ModelKit.WOOD)     # dunkles Nussholz (Schrotflinte): Helles Holz sah im Licht dicht vor der Kamera wie Haut aus
const SIGHT_DOT := Color(0.93, 0.93, 0.85, ModelKit.POLY)
const BORE := Color(0.01, 0.01, 0.012, ModelKit.POLY)


static func has(id: String) -> bool:
	return IDS.has(id)


## Baut das Modell zu `id`; für eine unbekannte Kennung gibt es `null`.
static func build(id: String) -> Node3D:
	var root: Node3D
	match id:
		"pistol":
			root = _pistol()
		"revolver":
			root = _revolver()
		"shotgun":
			root = _shotgun()
		"smg":
			root = _smg()
		"bat":
			root = _bat()
		"knife":
			root = _knife()
		"crowbar":
			root = _crowbar()
		"plank":
			root = _plank()
		"broken_bottle":
			root = _broken_bottle()
		"knuckles":
			root = _knuckles()
		_:
			return null
	ItemLook.dress_weapon(root, id)          # Auftrag 58: neue Formen, Marker und Griffe bleiben
	root.name = "Weapon_" + id
	root.set_meta("weapon_id", id)
	var tris := 0
	var parts := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			parts += 1
			tris += floori(mi.mesh.get_faces().size() / 3.0)
	root.set_meta("tris", tris)
	root.set_meta("parts", parts)
	return root


# --- gemeinsame Hilfen ---

static func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Mats.shader("hand_gun")
	m.set_shader_parameter("lift", HandsBalance.GUN_LIFT)
	return m


static func _mesh_node(kit: ModelKit, node_name: String, parent: Node3D, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = kit.to_mesh()
	mi.material_override = _material()
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.set_meta("shapes", kit.shapes)      # grobe Formen für den Griff-Rechner (`HandGrip`)
	parent.add_child(mi)
	return mi


static func _marker(parent: Node3D, marker_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = marker_name
	n.position = pos
	parent.add_child(n)
	return n


static func _tilt(deg: float) -> Basis:
	return Basis(Vector3.RIGHT, deg_to_rad(deg))


static func _grooves(kit: ModelKit, pos: Vector3, count: int, step: float, size: Vector3, col: Color, basis := Basis.IDENTITY) -> void:
	for k in count:
		kit.box(pos + basis * Vector3(0, step * k, 0), size, col, 0.0, basis)


# --- Pistole ---

static func _pistol() -> Node3D:
	var root := Node3D.new()
	var tilt := _tilt(-15.0)
	var body := ModelKit.new()
	# Griffstück (Polymer), 15 Grad nach hinten geneigt, vorn und hinten gerillt
	body.box(Vector3.ZERO, Vector3(0.03, 0.098, 0.044), POLY, 0.004, tilt)
	for k in 5:
		var y := 0.034 - 0.015 * k
		body.box(tilt * Vector3(0, y, -0.0225), Vector3(0.032, 0.0045, 0.002), GRIP_RUBBER, 0.0, tilt)       # vorn
		body.box(tilt * Vector3(0, y, 0.0225), Vector3(0.032, 0.0045, 0.002), GRIP_RUBBER, 0.0, tilt)        # hinten
	body.box(tilt * Vector3(0, 0.028, 0.0), Vector3(0.0315, 0.036, 0.0415), POLY_GRAY, 0.0, tilt)           # Griffschale (etwas heller, Fingermulden)
	# Rahmen vor dem Griff und Abzugsbügel
	body.box(Vector3(0, 0.052, -0.052), Vector3(0.026, 0.02, 0.152), POLY, 0.003)
	# Der Abzug sitzt dort, wo der Zeigefinger der (kräftigen) Hand quer durch den Bügel greift: rund 5 cm vor dem Griff
	body.box(Vector3(0, 0.0335, -0.082), Vector3(0.008, 0.032, 0.007), POLY, 0.001)                         # Bügel vorn
	body.box(Vector3(0, 0.0195, -0.052), Vector3(0.008, 0.007, 0.062), POLY, 0.001)                         # Bügel unten
	body.box(Vector3(0, 0.033, -0.05), Vector3(0.006, 0.022, 0.007), STEEL_LIGHT, 0.001, _tilt(12.0))       # Abzug
	body.box(Vector3(0.0, 0.056, 0.026), Vector3(0.01, 0.016, 0.012), STEEL_DARK, 0.001)                    # Schlagstück hinten
	_mesh_node(body, "Body", root)
	# Schlitten (eigener Knoten: Rückstoß, Repetieren)
	var sl := ModelKit.new()
	sl.box(Vector3(0, 0, -0.065), Vector3(0.029, 0.03, 0.185), STEEL, 0.0035)
	sl.box(Vector3(0, 0.0165, -0.065), Vector3(0.016, 0.004, 0.185), ModelKit.lighten(STEEL, 0.06), 0.001)   # Oberkante
	for k in 6:
		sl.box(Vector3(0, 0.0, 0.0 + 0.0065 * k - 0.008), Vector3(0.0305, 0.026, 0.0028), STEEL_DARK)        # Rillen hinten
	sl.box(Vector3(0.0138, 0.008, -0.045), Vector3(0.002, 0.012, 0.05), BORE)                              # Auswurffenster
	sl.box(Vector3(0, -0.0035, -0.1665), Vector3(0.0165, 0.0165, 0.012), STEEL_LIGHT, 0.002)                 # Laufspitze
	sl.box(Vector3(0, -0.0035, -0.1731), Vector3(0.0085, 0.0085, 0.0014), BORE)                             # Mündung (dunkles Loch)
	sl.box(Vector3(-0.0095, 0.0185, 0.0235), Vector3(0.006, 0.008, 0.01), STEEL_DARK, 0.001)                # Kimme links
	sl.box(Vector3(0.0095, 0.0185, 0.0235), Vector3(0.006, 0.008, 0.01), STEEL_DARK, 0.001)                 # Kimme rechts
	sl.box(Vector3(0, 0.0185, -0.1455), Vector3(0.005, 0.009, 0.008), SIGHT_DOT, 0.001)                     # Korn (heller Punkt)
	var slide := _mesh_node(sl, "Slide", root, Vector3(0, 0.077, 0))
	slide.set_meta("rest", slide.position)
	# Magazin
	var mg := ModelKit.new()
	mg.box(tilt * Vector3(0, -0.013, 0.0), Vector3(0.0235, 0.082, 0.0345), STEEL_DARK, 0.002, tilt)
	mg.box(tilt * Vector3(0, -0.058, 0.0035), Vector3(0.0335, 0.009, 0.0485), POLY_GRAY, 0.002, tilt)       # Magazinboden
	var mag := _mesh_node(mg, "Mag", root)
	mag.set_meta("rest", mag.position)
	_marker(root, "Muzzle", Vector3(0, 0.0735, -0.174))
	_marker(root, "Grip", Vector3.ZERO)
	_marker(root, "Support", Vector3(-0.018, 0.0, -0.012))
	_marker(root, "EjectPort", Vector3(0.0155, 0.085, -0.045))
	root.set_meta("kind", "pistol")
	return root


# --- Revolver ---

static func _revolver() -> Node3D:
	var root := Node3D.new()
	var tilt := _tilt(-18.0)
	var body := ModelKit.new()
	# Griff aus Holz mit Fingerrillen und Kappe
	body.box(Vector3.ZERO, Vector3(0.032, 0.1, 0.042), WOOD_DARK, 0.005, tilt)
	for k in 4:
		body.box(tilt * Vector3(0, 0.03 - 0.014 * k, -0.022), Vector3(0.0285, 0.004, 0.0025), WOOD_LIGHT, 0.0, tilt)
	body.box(tilt * Vector3(0, -0.0525, 0.002), Vector3(0.034, 0.008, 0.048), STEEL, 0.002, tilt)            # Kappe
	body.box(tilt * Vector3(0, 0.043, 0.0), Vector3(0.0265, 0.02, 0.046), STEEL, 0.003, tilt)                # Rahmen über dem Griff
	# Rahmen, Oberbügel, Lauf mit Schiene, Auswerferhülse
	body.box(Vector3(0, 0.07, 0.0), Vector3(0.026, 0.05, 0.062), STEEL, 0.004)
	body.box(Vector3(0, 0.1, -0.075), Vector3(0.016, 0.012, 0.155), STEEL, 0.002)                           # Oberbügel
	body.cyl(Vector3(0, 0.082, -0.147), 2, 0.0095, 0.105, STEEL, 10, 0.0095, false)                        # Lauf
	body.box(Vector3(0, 0.0645, -0.135), Vector3(0.015, 0.016, 0.08), STEEL, 0.002)                        # Auswerferhülse
	body.box(Vector3(0, 0.0945, -0.1925), Vector3(0.005, 0.0115, 0.011), SIGHT_DOT, 0.0008)                  # Korn
	body.box(Vector3(0, 0.0965, 0.0255), Vector3(0.012, 0.007, 0.01), STEEL_DARK, 0.001)                     # Kimme
	body.box(Vector3(0, 0.0825, -0.2005), Vector3(0.0105, 0.0105, 0.0014), BORE)                            # Mündung
	# Abzugsbügel und Abzug
	body.box(Vector3(0, 0.0455, -0.058), Vector3(0.014, 0.007, 0.066), STEEL, 0.001)                        # Rahmen unter der Trommel
	body.box(Vector3(0, 0.0345, -0.084), Vector3(0.008, 0.024, 0.007), STEEL, 0.001)                        # Bügel vorn
	body.box(Vector3(0, 0.0225, -0.047), Vector3(0.008, 0.007, 0.081), STEEL, 0.001)                        # Bügel unten
	body.box(Vector3(0, 0.034, -0.055), Vector3(0.006, 0.02, 0.006), STEEL_LIGHT, 0.001, _tilt(10.0))       # Abzug
	_mesh_node(body, "Body", root)
	# Trommel (sechs Kammern, dreht sich)
	var cy := ModelKit.new()
	cy.cyl(Vector3.ZERO, 2, 0.0235, 0.046, STEEL, 12)
	cy.cyl(Vector3(0, 0, 0.0), 2, 0.0245, 0.007, STEEL_LIGHT, 12)                                            # Kranz hinten
	for k in 6:
		var a := TAU * float(k) / 6.0
		cy.cyl(Vector3(cos(a) * 0.0145, sin(a) * 0.0145, -0.0231), 2, 0.0053, 0.0016, BORE, 8)             # Kammern vorn
		cy.box(Vector3(cos(a + PI / 6.0) * 0.0232, sin(a + PI / 6.0) * 0.0232, 0.0), Vector3(0.0045, 0.0045, 0.03), STEEL_DARK, 0.0, Basis(Vector3(0, 0, 1), a + PI / 6.0))   # Nuten
	_mesh_node(cy, "Cylinder", root, Vector3(0, 0.0725, -0.07))
	# Hahn
	var hk := ModelKit.new()
	hk.box(Vector3(0, 0.012, 0.004), Vector3(0.008, 0.026, 0.01), STEEL_DARK, 0.001, _tilt(-18.0))
	hk.box(Vector3(0, 0.026, 0.01), Vector3(0.011, 0.005, 0.014), STEEL, 0.001)                              # Sporn
	var hammer := _mesh_node(hk, "Hammer", root, Vector3(0, 0.092, 0.027))
	hammer.set_meta("rest", hammer.rotation)
	_marker(root, "Muzzle", Vector3(0, 0.082, -0.2025))
	_marker(root, "Grip", Vector3.ZERO)
	_marker(root, "Support", Vector3(-0.019, 0.0, -0.012))
	_marker(root, "EjectPort", Vector3(0.02, 0.0725, -0.07))
	root.set_meta("kind", "revolver")
	return root


# --- Schrotflinte (Pumpe) ---

static func _shotgun() -> Node3D:
	var root := Node3D.new()
	var body := ModelKit.new()
	# Pistolengriff (am Ursprung, unter dem Gehäuseende) und Schaft aus Holz dahinter: Hals auf Höhe des Gehäuses, Backe, Kappe
	# aus Gummi. Mit dem alten geraden Schaft ließ sich die Schusshand nicht glaubhaft setzen (der Unterarm kommt von unten).
	var tilt := _tilt(-14.0)
	body.box(Vector3(0, -0.03, 0.0), Vector3(0.036, 0.115, 0.048), WOOD_STOCK, 0.006, tilt)
	for k in 5:
		body.box(Vector3(0, -0.03, 0.0) + tilt * Vector3(0, 0.03 - 0.016 * k, -0.0245), Vector3(0.038, 0.004, 0.002), WOOD_DARK, 0.0, tilt)
	body.box(Vector3(0, 0.04, 0.12), Vector3(0.032, 0.045, 0.17), WOOD_STOCK, 0.006, _tilt(-9.0))
	body.box(Vector3(0, 0.0, 0.25), Vector3(0.038, 0.1, 0.1), WOOD_STOCK, 0.007, _tilt(-6.0))
	body.box(Vector3(0, -0.006, 0.305), Vector3(0.038, 0.11, 0.014), GRIP_RUBBER, 0.003, _tilt(-6.0))    # Schaftkappe
	# Gehäuse aus Stahl mit Auswurföffnung rechts
	body.box(Vector3(0, 0.057, -0.058), Vector3(0.034, 0.064, 0.19), STEEL, 0.004)
	body.box(Vector3(0.0175, 0.062, -0.045), Vector3(0.0022, 0.022, 0.07), BORE)                           # Auswurföffnung
	body.box(Vector3(0, 0.0905, -0.058), Vector3(0.012, 0.004, 0.19), STEEL_DARK, 0.001)                    # Schiene
	# Abzugsbügel
	# (ein echter Bügel unter dem Gehäuse mit Platz für den Finger; vorher lag der Abzug im Gehäuse, 20.12.2026)
	body.box(Vector3(0, 0.0, -0.052), Vector3(0.008, 0.005, 0.09), STEEL, 0.001)
	body.box(Vector3(0, 0.0125, -0.094), Vector3(0.008, 0.03, 0.006), STEEL, 0.001)
	body.box(Vector3(0, 0.012, -0.058), Vector3(0.006, 0.022, 0.007), STEEL_LIGHT, 0.001, _tilt(10.0))
	# Lauf und Magazinrohr
	body.cyl(Vector3(0, 0.07, -0.385), 2, 0.0125, 0.58, STEEL, 12, 0.0125, false)
	body.cyl(Vector3(0, 0.037, -0.33), 2, 0.0105, 0.46, STEEL_DARK, 10, 0.0105, false)
	body.box(Vector3(0, 0.0845, -0.62), Vector3(0.006, 0.0075, 0.012), SIGHT_DOT, 0.001)                     # Perlkorn
	body.box(Vector3(0, 0.0555, -0.66), Vector3(0.022, 0.022, 0.012), STEEL_LIGHT, 0.002)                    # Mündungsring
	body.box(Vector3(0, 0.07, -0.6665), Vector3(0.0165, 0.0165, 0.0014), BORE)                              # Mündung
	body.box(Vector3(0, 0.03, -0.455), Vector3(0.016, 0.016, 0.014), STEEL, 0.002)                          # Rohrkappe
	_mesh_node(body, "Body", root)
	# Vorderschaft (Pumpe), die Stützhand greift von unten
	var pk := ModelKit.new()
	pk.box(Vector3.ZERO, Vector3(0.054, 0.048, 0.19), WOOD_STOCK, 0.007)
	for k in 7:
		pk.box(Vector3(0, -0.0245, -0.075 + 0.025 * k), Vector3(0.044, 0.0025, 0.007), WOOD_DARK)
	var pump := _mesh_node(pk, "Pump", root, Vector3(0, 0.032, -0.31))
	pump.set_meta("rest", pump.position)
	_marker(pump, "Support", Vector3(0, -0.016, 0.0))
	# Verschlussstück, hinter der Auswurföffnung sichtbar
	var bk := ModelKit.new()
	bk.box(Vector3.ZERO, Vector3(0.002, 0.016, 0.034), STEEL_LIGHT, 0.0005)
	var bolt := _mesh_node(bk, "Bolt", root, Vector3(0.0188, 0.062, -0.045))
	bolt.set_meta("rest", bolt.position)
	_marker(root, "Muzzle", Vector3(0, 0.07, -0.6725))
	_marker(root, "Grip", Vector3.ZERO)
	_marker(root, "EjectPort", Vector3(0.019, 0.065, -0.03))
	root.set_meta("kind", "long")
	return root


# --- Maschinenpistole ---

static func _smg() -> Node3D:
	var root := Node3D.new()
	var tilt := _tilt(-12.0)
	var body := ModelKit.new()
	body.box(Vector3.ZERO, Vector3(0.032, 0.095, 0.04), POLY, 0.004, tilt)                                  # Pistolengriff
	for k in 5:
		body.box(tilt * Vector3(0, 0.03 - 0.014 * k, -0.0205), Vector3(0.034, 0.004, 0.002), GRIP_RUBBER, 0.0, tilt)
	# Gehäuse aus zwei Teilen (Unterteil Polymer, Deckel Stahl) mit Schiene
	body.box(Vector3(0, 0.062, -0.06), Vector3(0.04, 0.03, 0.27), POLY, 0.004)
	body.box(Vector3(0, 0.0875, -0.06), Vector3(0.036, 0.022, 0.26), STEEL, 0.004)
	for k in 8:
		body.box(Vector3(0, 0.1005, -0.17 + 0.0285 * k), Vector3(0.017, 0.0035, 0.012), STEEL_DARK, 0.0006)  # Schienenrippen
	body.box(Vector3(0.0188, 0.088, -0.02), Vector3(0.0022, 0.012, 0.045), BORE)                            # Auswurffenster
	# Laufmantel mit Lüftungsschlitzen, Lauf, Visier
	body.cyl(Vector3(0, 0.082, -0.255), 2, 0.0185, 0.13, STEEL, 12, 0.0185, true)
	for k in 5:
		body.box(Vector3(0.0, 0.082, -0.215 - 0.02 * k), Vector3(0.0388, 0.007, 0.007), BORE)
		body.box(Vector3(0.0, 0.082, -0.215 - 0.02 * k), Vector3(0.007, 0.0388, 0.007), BORE)
	body.cyl(Vector3(0, 0.082, -0.325), 2, 0.0065, 0.04, STEEL_LIGHT, 8)
	body.box(Vector3(0, 0.0845, -0.3455), Vector3(0.0105, 0.0105, 0.0014), BORE)
	body.box(Vector3(0, 0.1085, -0.285), Vector3(0.005, 0.016, 0.008), SIGHT_DOT, 0.001)                     # Korn
	body.box(Vector3(0, 0.106, 0.052), Vector3(0.022, 0.012, 0.014), STEEL_DARK, 0.001)                      # Kimme
	# Vordergriff mit Rillen
	body.box(Vector3(0, 0.032, -0.205), Vector3(0.028, 0.074, 0.034), POLY, 0.004, _tilt(8.0))
	for k in 4:
		body.box(Vector3(0, 0.014 + 0.014 * k, -0.2255), Vector3(0.03, 0.004, 0.002), GRIP_RUBBER)
	# Schulterstütze eingeklappt an der linken Seite, hinten nur eine Kappe (20.12.2026: die zwei Drähte nach hinten wirkten im
	# Visier leer, ein fester Schaft verdeckte das halbe Bild)
	body.box(Vector3(0, 0.074, 0.079), Vector3(0.038, 0.052, 0.008), POLY, 0.003)
	body.box(Vector3(0, 0.06, 0.085), Vector3(0.012, 0.008, 0.005), STEEL, 0.001)
	body.box(Vector3(-0.0225, 0.07, -0.05), Vector3(0.005, 0.012, 0.23), STEEL_DARK, 0.0015)
	body.box(Vector3(-0.0235, 0.066, -0.172), Vector3(0.007, 0.05, 0.014), GRIP_RUBBER, 0.002)
	body.box(Vector3(-0.0215, 0.07, 0.066), Vector3(0.007, 0.018, 0.014), STEEL, 0.001)
	# Abzugsbügel, Abzug
	# (Abzug gut einen Fingerbreit vor dem Griff, das Magazin sitzt vor dem Bügel: Platz für den Zeigefinger, 20.12.2026)
	body.box(Vector3(0, 0.0345, -0.075), Vector3(0.008, 0.03, 0.007), POLY, 0.001)
	body.box(Vector3(0, 0.02, -0.04), Vector3(0.008, 0.007, 0.076), POLY, 0.001)
	body.box(Vector3(0, 0.033, -0.05), Vector3(0.006, 0.022, 0.006), STEEL_LIGHT, 0.001, _tilt(10.0))
	_mesh_node(body, "Body", root)
	# Magazin (gebogen: zwei Stücke)
	var mg := ModelKit.new()
	mg.box(Vector3(0, -0.03, -0.1), Vector3(0.024, 0.11, 0.034), STEEL_DARK, 0.002, _tilt(-6.0))
	mg.box(Vector3(0, -0.092, -0.0945), Vector3(0.03, 0.0095, 0.042), POLY_GRAY, 0.002, _tilt(-6.0))
	var mag := _mesh_node(mg, "Mag", root)
	mag.set_meta("rest", mag.position)
	# Spanngriff / Verschluss oben hinten
	var bk := ModelKit.new()
	bk.box(Vector3.ZERO, Vector3(0.013, 0.012, 0.03), STEEL_LIGHT, 0.0015)
	bk.box(Vector3(0, 0.0075, 0.0), Vector3(0.019, 0.004, 0.034), POLY_GRAY, 0.0008)
	var bolt := _mesh_node(bk, "Bolt", root, Vector3(0.0, 0.108, 0.0))
	bolt.set_meta("rest", bolt.position)
	_marker(root, "Muzzle", Vector3(0, 0.082, -0.348))
	_marker(root, "Grip", Vector3.ZERO)
	_marker(root, "Support", Vector3(0, 0.03, -0.205))
	_marker(root, "EjectPort", Vector3(0.02, 0.088, -0.02))
	root.set_meta("kind", "long")
	return root


# --- Schläger ---

static func _bat() -> Node3D:
	var root := Node3D.new()
	var body := ModelKit.new()
	var wood := Callable(WeaponModels, "_bat_color")
	# Profil von unten (Knauf) nach oben (Schlagkopf): [y, Radius]
	var profile := [[-0.17, 0.0], [-0.168, 0.012], [-0.158, 0.0185], [-0.14, 0.0205], [-0.12, 0.0165], [-0.095, 0.0135],
		[-0.04, 0.0125], [0.1, 0.0128], [0.25, 0.0165], [0.38, 0.0235], [0.5, 0.0305], [0.6, 0.0345], [0.68, 0.0352],
		[0.72, 0.0335], [0.745, 0.0235], [0.76, 0.0], ]
	body.lathe(Vector3.ZERO, profile, WOOD_LIGHT, 12, wood)
	# Griffband (dunkel, leicht dicker) vom Knauf bis über die Hand
	var wrap_profile := [[-0.118, 0.0], [-0.117, 0.0145], [-0.095, 0.0145], [-0.04, 0.0138], [0.14, 0.0143], [0.141, 0.0]]
	body.lathe(Vector3.ZERO, wrap_profile, GRIP_RUBBER, 12, Callable(WeaponModels, "_wrap_color"))
	_mesh_node(body, "Body", root)
	_marker(root, "Muzzle", Vector3(0, 0.64, 0.0))
	_marker(root, "Grip", Vector3.ZERO)
	_marker(root, "Support", Vector3(0, 0.125, 0.0))
	_marker(root, "EjectPort", Vector3.ZERO)
	root.set_meta("kind", "melee")
	return root


static func _bat_color(p: Vector3, _ring: int) -> Color:
	# Maserung: Streifen entlang des Holzes, leichte Schwankung nach Winkel und Höhe
	var g := 0.5 + 0.5 * sin(atan2(p.z, p.x) * 5.0 + p.y * 9.0)
	var c := WOOD_LIGHT.lerp(WOOD_DARK, 0.25 + 0.3 * g)
	# Schlagkopf dunkler (lackiert), Hals heller
	if p.y > 0.5:
		c = c.lerp(WOOD_DARK, 0.35)
	return Color(c.r, c.g, c.b, ModelKit.WOOD)


static func _wrap_color(p: Vector3, _ring: int) -> Color:
	# schräge Bänder des Griffbands
	var band := 0.5 + 0.5 * sin(atan2(p.z, p.x) * 3.0 + p.y * 70.0)
	var c := GRIP_RUBBER.lerp(Color(0.14, 0.13, 0.12), band * 0.7)
	return Color(c.r, c.g, c.b, ModelKit.POLY)


# --- Messer ---

static func _knife() -> Node3D:
	var root := Node3D.new()
	var body := ModelKit.new()
	# Griff (Holz mit Nieten), Parierstange, Klinge mit Bauch und Rückenschliff
	body.cyl(Vector3(0, 0.014, 0.0), 1, 0.0135, 0.126, WOOD_DARK, 8, 0.0115, true)
	body.box(Vector3(0, -0.05, 0.0), Vector3(0.0265, 0.008, 0.0265), STEEL, 0.002)                          # Kappe
	for k in 3:
		body.cyl(Vector3(0, -0.01 + 0.03 * k, 0.0), 0, 0.0028, 0.03, STEEL_LIGHT, 6, 0.0028, true)         # Nieten
	body.box(Vector3(0, 0.0805, 0.0), Vector3(0.012, 0.009, 0.034), STEEL, 0.0015)                          # Parierstange
	var outline := [[0.085, 0.0075], [0.085, -0.0155], [0.17, -0.0182], [0.225, -0.0165], [0.268, -0.004], [0.245, 0.0058], [0.12, 0.0075]]
	body.prism(outline, [1, 2, 3, 4], 0.0034, STEEL_LIGHT)
	body.box(Vector3(0.0, 0.176, 0.0072), Vector3(0.0036, 0.15, 0.002), STEEL, 0.0004)                       # Rücken
	_mesh_node(body, "Body", root)
	_marker(root, "Muzzle", Vector3(0, 0.268, -0.004))
	_marker(root, "Grip", Vector3.ZERO)
	_marker(root, "Support", Vector3(0, 0.0, 0.0))
	_marker(root, "EjectPort", Vector3.ZERO)
	root.set_meta("kind", "knife")
	return root


# --- Brechstange, Holzlatte, abgebrochene Flasche, Schlagring (Auftrag 56) ---

const PAINT_BLUE := Color(0.1, 0.17, 0.3, ModelKit.METAL)
const GLASS_GREEN := Color(0.2, 0.42, 0.24, ModelKit.METAL)
const GLASS_EDGE := Color(0.5, 0.72, 0.56, ModelKit.METAL)
const NAIL := Color(0.5, 0.48, 0.45, ModelKit.METAL)
const PLANK_RAW := Color(0.36, 0.25, 0.155, ModelKit.WOOD)
const PLANK_WET := Color(0.24, 0.165, 0.1, ModelKit.WOOD)


static func _finish(root: Node3D, tip: float, support := 0.0, kind := "melee") -> Node3D:
	_marker(root, "Muzzle", Vector3(0, tip, 0.0))
	_marker(root, "Grip", Vector3.ZERO)
	_marker(root, "Support", Vector3(0, support, 0.0))
	_marker(root, "EjectPort", Vector3.ZERO)
	root.set_meta("kind", kind)
	return root


## Sechskantstahl, dunkelblau lackiert, oben der gebogene Haken mit gespaltener Klaue (zeigt nach vorn), unten der flache Meißel.
static func _crowbar() -> Node3D:
	var root := Node3D.new()
	var body := ModelKit.new()
	body.cyl(Vector3(0, 0.155, 0), 1, 0.0115, 0.51, PAINT_BLUE, 6, 0.0115, true)
	body.cyl(Vector3(0, 0.005, 0), 1, 0.0135, 0.15, GRIP_RUBBER, 8, 0.0135, true)               # Griffband
	body.box(Vector3(0, -0.12, -0.004), Vector3(0.024, 0.06, 0.009), STEEL_LIGHT, 0.002, Basis(Vector3.RIGHT, 0.12))
	# Haken: vier kurze Stücke im Bogen, dann die Klaue
	var at := Vector3(0, 0.405, 0)
	var ang := 0.0
	for k in 5:
		ang += deg_to_rad(30.0)
		var dir := Vector3(0, cos(ang), -sin(ang))
		body.cyl(at + dir * 0.014, 1, 0.0118, 0.034, PAINT_BLUE, 6, 0.0112, true, Basis(Vector3.RIGHT, -ang))
		at += dir * 0.026
	var tip_dir := Vector3(0, cos(ang), -sin(ang))
	for sx in [-1.0, 1.0]:
		body.box(at + tip_dir * 0.022 + Vector3(0.0075 * sx, 0, 0), Vector3(0.0105, 0.05, 0.008), STEEL_LIGHT, 0.0015, Basis(Vector3.RIGHT, -ang))
	_mesh_node(body, "Body", root)
	return _finish(root, 0.46)


## Raues Kantholz mit Schmalstelle zum Greifen, gesplittertem Ende und zwei krummen Nägeln.
static func _plank() -> Node3D:
	var root := Node3D.new()
	var body := ModelKit.new()
	body.box(Vector3(0, 0.045, 0), Vector3(0.032, 0.36, 0.05), PLANK_RAW, 0.003)
	body.box(Vector3(0, 0.5, 0), Vector3(0.034, 0.56, 0.074), PLANK_RAW, 0.003)
	body.box(Vector3(0.0172, 0.46, 0.008), Vector3(0.001, 0.4, 0.018), PLANK_WET)
	body.box(Vector3(-0.0172, 0.52, -0.016), Vector3(0.001, 0.36, 0.012), PLANK_WET)
	# Bruchkante: Splitter verschieden lang
	var cuts := [[-0.027, 0.05], [-0.009, 0.085], [0.01, 0.035], [0.027, 0.066]]
	for c in cuts:
		body.box(Vector3(0, 0.78 + float(c[1]) * 0.5 - 0.004, float(c[0])), Vector3(0.026, float(c[1]), 0.0165), PLANK_WET.lerp(WOOD_LIGHT, 0.6), 0.004)
	for k in 2:
		body.cyl(Vector3(0.0, 0.66 + 0.06 * k, 0.014 - 0.03 * k), 0, 0.0022, 0.085, NAIL, 5, 0.0014, true, Basis(Vector3(0, 0, 1), 0.2 - 0.3 * k))
	_mesh_node(body, "Body", root)
	return _finish(root, 0.72, 0.12)


## Flaschenhals in der Faust, darüber die Schulter und ein Kranz aus Zacken.
static func _broken_bottle() -> Node3D:
	var root := Node3D.new()
	var body := ModelKit.new()
	body.lathe(Vector3.ZERO, [[-0.075, 0.0], [-0.074, 0.0155], [-0.06, 0.0155], [-0.058, 0.0128], [0.055, 0.0135], [0.075, 0.02], [0.1, 0.034], [0.118, 0.036]], GLASS_GREEN, 9)
	var n := 9
	for k in n:
		var a := TAU * float(k) / float(n)
		var h: float = [0.05, 0.022, 0.066, 0.03, 0.045, 0.018, 0.058, 0.026, 0.038][k]
		var half := 0.0125
		var out := Vector3(cos(a), 0, sin(a))
		var tan_dir := Vector3(-sin(a), 0, cos(a))
		var base := out * 0.036 + Vector3(0, 0.117, 0)
		var tip := out * 0.037 + Vector3(0, 0.117 + h, 0) + tan_dir * (0.006 if k % 2 == 0 else -0.004)
		var inner := out * 0.0325 + Vector3(0, 0.117, 0)
		body.tri_flat(base - tan_dir * half, base + tan_dir * half, tip, GLASS_EDGE, out)
		body.tri_flat(inner - tan_dir * half, inner + tan_dir * half, tip, GLASS_GREEN, -out)
	_mesh_node(body, "Body", root)
	return _finish(root, 0.16, 0.0, "knife")


## Schlagring: vier Ringe über den Fingern, davor ein kantiger Bügel. Sitzt am Knochen des Mittelfingers (−Z zur Fingerspitze,
## +Y zum Handrücken, +X zum kleinen Finger), nicht im Griff einer Faust.
static func _knuckles() -> Node3D:
	var root := Node3D.new()
	var body := ModelKit.new()
	var brass := Color(0.62, 0.48, 0.2, ModelKit.METAL)
	for k in 4:
		var x := -0.031 + 0.0285 * k
		var y: float = [0.0, 0.002, 0.0, -0.004][k]
		var segs := 8
		for q in segs:
			var a := TAU * float(q) / float(segs)
			var c := Vector3(x + cos(a) * 0.0165, y + sin(a) * 0.0178, 0.0)
			body.box(c, Vector3(0.0055, 0.0148, 0.011), brass, 0.001, Basis(Vector3(0, 0, 1), a))
		body.box(Vector3(x, y + 0.0215, -0.001), Vector3(0.017, 0.0095, 0.0125), brass, 0.003)         # Schlagkante
	_mesh_node(body, "Body", root)
	return _finish(root, 0.03, 0.0, "fist")

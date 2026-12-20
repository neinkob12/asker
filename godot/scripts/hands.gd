class_name Hands
extends Node3D
## Zwei Hände in Ego-Sicht (Auftrag 55, Strang „hands“): geformte Hände aus `HandMesh` (Handfläche, Daumenballen, Finger mit drei
## Gliedern und Nagel, Unterarm mit Muskelform, Ärmel mit Falten und Saum, Uhr, Armband, Ring, Tattoo) statt Quadern.
## Haltungen: Ruhe, Deckung, Block, Schlag (abwechselnd links und rechts), Übergabe (offene Hand mit Ware oder Geld), Joint und
## Waffe (`set_weapon`): einhändig/beidhändig mit Stützhand, Schläger- und Messerhiebe (`swing`), Rückstoß, Nachladen je Waffe,
## Mündungsfeuer, Hülsen. Dazu kleine Bewegungen: Atmen, Zittern bei Schwäche, Landestoß, Zurückweichen vor Wänden.
## Alles wird aus Zahlen gerechnet (Posen als Daten, Stellwerte in `HandsBalance`). Sitzt als Kind der Kamera.
## Waffenmodelle: `WeaponModels` (`scripts/weapons/weapon_models.gd`). Beschreibung: `godot/docs/haende.md`.

signal swing_hit(kind: String)          # mitten im Hieb: hier zählt der Treffer
signal swing_finished(kind: String)

enum Mode { REST, GUARD, BLOCK, HANDOVER, JOINT, GUN, PHONE }

const GUARD_HOLD := 2.2        # so lange bleiben die Fäuste nach einem Schlag oben

# Haltung je Hand: Handgelenk-Ort (rechte Hand, linke wird gespiegelt), Winkel in Grad (Nicken, Gieren, Rollen), Krümmung 0..1
const POSE_REST := {"p": Vector3(0.25, -0.37, -0.38), "r": Vector3(32, 8, -14), "c": 0.5}
const POSE_GUARD := {"p": Vector3(0.135, -0.065, -0.42), "r": Vector3(46, 14, -70), "c": 1.0}
const POSE_PUNCH := {"p": Vector3(0.05, -0.13, -0.66), "r": Vector3(8, 3, -60), "c": 1.0}
const POSE_BLOCK := {"p": Vector3(0.09, -0.04, -0.42), "r": Vector3(64, 26, -76), "c": 1.0}
const SPREAD_DIR := [1.0, 0.35, -0.35, -1.0]

var mode := Mode.REST
var arms: Array[Node3D] = []           # 0 links, 1 rechts
var uppers: Array[Node3D] = []         # Oberarm je Hand (hinter dem Ellbogen, zeigt aus dem Bild heraus)
var skeletons: Array = [null, null]    # je Hand: Skelett mit 16 Knochen (Wurzel, 4 Finger zu 3 Gliedern, Daumen zu 3), Haut daran (`HandMesh.skinned`)
var cur_p: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var cur_r: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var cur_f: Array = [PackedFloat32Array([0.5, 0.5, 0.5, 0.5, 0.5]), PackedFloat32Array([0.5, 0.5, 0.5, 0.5, 0.5])]   # Krümmung: 4 Finger, Daumen
var cur_spread: Array[float] = [0.0, 0.0]
var fores: Array[Node3D] = []          # Unterarm je Hand (Ärmel, Oberarm, Uhr, Armband): dreht im Handgelenk gegen die Hand
var cur_j: Array = [PackedFloat32Array(), PackedFloat32Array()]     # Gelenkwinkel je Hand (`HandGrip`), geglättet
var cur_ik: Array[float] = [0.0, 0.0]  # Anteil des gerechneten Arms: 0 = Unterarm starr an der Hand (Ruhe, Fäuste), 1 = Ellbogen aus Schulter und Hand
var wrist_over: Array[float] = [0.0, 0.0]   # Grad, um die das Handgelenk mehr knicken müsste, als es kann (für die Prüfung: soll klein bleiben)
var wrist_want: Array[Vector3] = [Vector3(0, 0, 1), Vector3(0, 0, 1)]   # wohin der Unterarm von der Hand aus gehen möchte (Raum der Hand; (0, 0, 1) = gerade), zum Abstimmen der Griffe
var cur_grip: Array[float] = [0.0, 0.0]   # 1 = die Hand umschließt etwas (dann stehen die Finger still)
var grip_key: Array[String] = ["", ""]    # Griff, den die Hand gerade hat ("" = keiner), für Prüfung und Bildskript
var prop_shapes: Dictionary = {}       # Formen der Requisiten für den Griff-Rechner, im Raum des Requisits
static var _grip_cache: Dictionary = {}   # gerechnete Griffe: Schlüssel, Seite, Stil → Haltung
static var _grip_miss: Dictionary = {}       # je Griff: Rest-Abstand der Kuppen mit Zielpunkt (m), siehe `HandGrip.last_miss`
var look: Dictionary = HandsBalance.LOOK.duplicate()     # auch vor `_ready` gültig: `set_look` darf vor dem Einhängen kommen
var punch_t := -1.0
var punch_side := 1
var punch_len := 0.3
var guard_time := 0.0
var handover_left := 0.0
var joint_left := 0.0
var phone_left := 0.0
var phone_hold := false              # Handy bleibt oben, bis `stop_phone` kommt
var _handover_goods := true          # Übergabe mit Ware (true) oder Geld (false), für den Umbau der Arme
var _pending: Array = []             # Waffe, die vor dem Einhängen verlangt wurde: [Kennung, Haltung], kommt in `_ready` in die Hand
var blocking := false
var sway_t := 0.0
var walk_amount := 0.0
var bob := 0.0
var prop_cash: Node3D
var prop_goods: Node3D
var prop_joint: Node3D
var prop_phone: Node3D
var joint_glow: MeshInstance3D
var punched_at := 0.0        # Zeit des Treffers im Schlag (0..1), für den Spieler

# Waffe
var weapon_id := ""                 # Kennung der Waffe in der Hand ("" = keine)
var weapon_hold := ""               # "pistol", "two_hand", "melee_swing", "knife"
var weapon_node: Node3D             # das Modell aus `WeaponModels`
var weapon_mount: Node3D            # sitzt an der rechten Hand, trägt das Modell
var gun_drawn := false              # Waffe in der Hand
var aim_amount := 0.0               # 0 Hüfte, 1 Visier (Zielen)
var recoil := 0.0                   # 1 direkt nach dem Schuss, fällt schnell auf 0
var recoil_dist := 0.05             # Weg der Hand nach hinten bei vollem Rückstoß
var reload_progress := -1.0         # 0..1 beim Nachladen, sonst −1
var swing_t := -1.0                 # 0..1 im Hieb, sonst −1
var swing_kind := ""
var wall_amount := 0.0              # 0..1: wie dicht vor einer Wand die Hände sind
var wall_dist := 99.0               # gemerkter Abstand zur Wand vor der Kamera (m), 99 = keine in Reichweite
var land_amount := 0.0              # Landestoß, fällt von selbst
var strain := 0.0                   # von außen: Anstrengung/Angst 0..1 (zusätzlich zur Gesundheit)
var muzzle_flash: Node3D            # Mündungsfeuer an der Mündung der Waffe
var shells_live := 0

var _wp: Dictionary = {}            # Daten der Waffe aus `HandsBalance.WEAPONS`
var _parts: Dictionary = {}         # bewegliche Teile des Modells: Slide, Hammer, Cylinder, Pump, Bolt, Mag
var _marks: Dictionary = {}         # Marker: Muzzle, Grip, Support, EjectPort (im Waffen-Raum, als Vektoren)
var _flash_t := 0.0
var _flash_light: OmniLight3D
var _draw_cur := 0.0                # 0 weggesteckt (unter dem Bild), 1 in der Hand
var _holstering := false
var _aim_cur := 0.0
var _hit_sent := false
var _rack_wait := -1.0
var _rack_t := -1.0
var _cyl_angle := 0.0
var _rng := RandomNumberGenerator.new()
var _shell_nodes: Array[MeshInstance3D] = []
var _shell_vel: Array[Vector3] = []
var _shell_spin: Array[Vector3] = []
var _shell_age: Array[float] = []
var _shell_next := 0
var _glow_mat: StandardMaterial3D
var _light: OmniLight3D
var _skin_material: ShaderMaterial
var _was_floor := true
var _fall_speed := 0.0
var _player_body: Node
static var _flash_tex: ImageTexture


func _ready() -> void:
	_rng.seed = HandsBalance.SHELL_SEED
	HandStyle.from_args()
	# Größe im Bild: quer und hoch strecken, die Tiefe bleibt. Das wirkt wie ein engerer Blickwinkel nur für die Hände
	# (der übliche Kniff in Ego-Spielen), ohne zweite Kamera; Haltungen, Wandschutz und Ausblenden rechnen weiter in echten Metern.
	scale = Vector3(HandStyle.f("view"), HandStyle.f("view"), 1.0)
	position.y = HandStyle.f("lift")       # die Streckung schiebt die Hände nach unten aus dem Bild, das holt sie zurück
	_build_all()
	_light = OmniLight3D.new()
	_light.light_cull_mask = 2
	_light.omni_range = 2.5
	# Ohne Abfall mit der Entfernung: Sonst bekommt alles dicht an der Kamera ein Vielfaches (der Holzschaft der Schrotflinte
	# leuchtete beim Zielen hautfarben). 1,4 ist die alte Helligkeit auf Höhe der Hände (0,9 m vom Licht).
	_light.omni_attenuation = 0.0
	_light.light_energy = 1.4
	_light.light_color = Color(1.0, 0.92, 0.82)
	_light.shadow_enabled = false
	_light.position = Vector3(0.0, 0.25, 0.3)
	add_child(_light)
	_build_shell_pool()
	for i in 2:
		var pose := _pose_for(i)
		cur_p[i] = pose["p"]
		cur_r[i] = pose["r"]
		cur_f[i] = _fingers_of(pose)
		cur_j[i] = HandGrip.from_curl(cur_f[i])
	_apply()
	if HandsBalance.WARM_GRIPS:
		warm_grips()
	if not _pending.is_empty():
		var want: Array = _pending
		_pending = []
		set_weapon(String(want[0]), String(want[1]))       # z. B. beim Laden eines Spielstands, bevor der Spieler im Baum steht


## Marker eines Waffenmodells (Mündung, Griff, Stützhand, Auswurf) im Raum des Modells.
static func _marks_of(node: Node3D) -> Dictionary:
	var out := {}
	for m in ["Muzzle", "Grip", "Support", "EjectPort"]:
		var mn := node.find_child(m, true, false) as Node3D
		if mn != null:
			var pos := Vector3.ZERO
			var cur: Node3D = mn
			while cur != null and cur != node:
				pos += cur.position
				cur = cur.get_parent() as Node3D
			out[m] = pos
	return out


## Alle Griffe einmal vorrechnen (Waffen, Handy, Ware, Geld, Joint). Ein Griff kostet beim ersten Mal 25 bis 100 ms: Das soll
## beim Laden passieren, nicht beim ersten Ziehen einer Waffe mitten im Spiel. Die Ergebnisse merkt sich `_grip_cache`.
func warm_grips() -> void:
	if weapon_node != null or skeletons.size() < 2 or skeletons[0] == null or skeletons[1] == null:
		return
	var keep_wp := _wp
	var keep_marks := _marks
	for id in (HandsBalance.WEAPONS as Dictionary).keys():
		var wp: Dictionary = HandsBalance.WEAPONS[id]
		var open := false
		for hand_key in [["r", 1], ["l", 0], ["l_reload", 0]]:
			if wp.has(hand_key[0]) and not _grip_cache.has("%s:%d:%s" % [wp[hand_key[0]], hand_key[1], HandStyle.id]):
				open = true
		if not open or not WeaponModels.has(String(id)):
			continue
		var node := WeaponModels.build(String(id))
		if node == null:
			continue
		_wp = wp
		_marks = _marks_of(node)             # die Stützhand sitzt am Marker `Support`
		weapon_node = node                   # nur zum Messen der Formen, hängt nie im Baum
		for hand_key in [["r", 1], ["l", 0], ["l_reload", 0]]:
			if wp.has(hand_key[0]):
				_grip_of(String(wp[hand_key[0]]), int(hand_key[1]))
		weapon_node = null
		node.free()
	_wp = keep_wp
	_marks = keep_marks
	for key in prop_shapes.keys():
		_grip_of(String(key), 1)


## Baut beide Arme neu (beim Start und wenn sich der Look ändert); eine gezogene Waffe bleibt in der Hand.
func _build_all() -> void:
	var keep := weapon_id
	for a in arms:
		a.queue_free()
		remove_child(a)
	arms.clear()
	uppers.clear()
	fores.clear()
	skeletons = [null, null]
	weapon_node = null
	weapon_mount = null
	muzzle_flash = null
	_parts.clear()
	_skin_material = null
	var sleeve_mesh: ArrayMesh = null
	var kind := String(look.get("sleeve_kind", "jacket"))
	if kind != "tee":
		var roll := clampf(float(look.get("sleeve_roll", 0.0)), 0.0, 1.0)
		sleeve_mesh = HandMesh.sleeve(kind, look["sleeve"], look["cuff"], 0.04 + roll * 0.2)
	for side in 2:
		var arm := _build_arm(side, sleeve_mesh)
		add_child(arm)
		arms.append(arm)
	# was die Hand gerade hielt (Handy, Joint, Ware, Geld), bleibt auch nach dem Umbau da
	if prop_phone != null:
		prop_phone.visible = mode == Mode.PHONE
	if prop_joint != null:
		prop_joint.visible = mode == Mode.JOINT
	if prop_goods != null:
		prop_goods.visible = mode == Mode.HANDOVER and _handover_goods
	if prop_cash != null:
		prop_cash.visible = mode == Mode.HANDOVER and not _handover_goods
	if keep != "":
		var h := weapon_hold
		var drawn := _draw_cur
		weapon_id = ""
		if _install_weapon(keep, h):
			_draw_cur = drawn          # die Waffe wird beim Umbau nicht noch einmal gezogen


## Aussehen setzen (alle Schlüssel aus `HandsBalance.LOOK` sind erlaubt, fehlende bleiben); baut die Arme neu.
func set_look(d: Dictionary) -> void:
	for k in d:
		look[k] = d[k]
	if is_inside_tree():
		_build_all()
		_apply()


# --- Material und Bausteine ---

func _fade(m: ShaderMaterial) -> void:
	if HandsBalance.NEAR_FADE:
		m.set_shader_parameter("fade_near", HandsBalance.FADE_NEAR)
		m.set_shader_parameter("fade_far", HandsBalance.FADE_FAR)


func _skin_mat() -> ShaderMaterial:
	if _skin_material == null:
		var m := ShaderMaterial.new()
		m.shader = Mats.shader("hand_skin")
		var skin: Color = look["skin"]
		m.set_shader_parameter("albedo", skin)
		m.set_shader_parameter("nail", skin.lerp(Color(0.97, 0.76, 0.74), 0.55))
		m.set_shader_parameter("lift", HandsBalance.HAND_LIFT)
		m.set_shader_parameter("direct_cap", HandsBalance.HAND_SUN_CAP)
		m.set_shader_parameter("flat_shade", 1.0 if HandStyle.flag("flat") else 0.0)
		m.set_shader_parameter("toon", HandStyle.f("toon"))
		m.set_shader_parameter("gloss", HandStyle.f("gloss"))
		m.set_shader_parameter("facet", 1.0 if HandStyle.flag("asset") else 0.0)
		_fade(m)
		_skin_material = m
	return _skin_material


func _cloth_mat(col := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Mats.shader("hand")
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("lift", HandsBalance.CLOTH_LIFT)
	m.set_shader_parameter("smooth_normals", 0.0 if HandStyle.flag("flat") else 1.0)
	_fade(m)
	return m


func _mat(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Mats.shader("hand")
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("lift", HandsBalance.CLOTH_LIFT)
	return m


func _gun_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Mats.shader("hand_gun")
	m.set_shader_parameter("lift", HandsBalance.GUN_LIFT)
	return m


func _mi(parent: Node3D, mesh: Mesh, mat: Material, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := _mi(parent, bm, _mat(color), "Box")
	mi.position = pos
	return mi


func _cyl(parent: Node3D, top: float, bottom: float, length: float, pos: Vector3, color: Color, segments := 6) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = length
	cm.radial_segments = segments
	cm.rings = 1
	var mi := _mi(parent, cm, _mat(color), "Cyl")
	mi.position = pos
	mi.rotation = Vector3(deg_to_rad(90), 0, 0)    # Länge entlang Z
	return mi


## Eine Hand: Ursprung am Handgelenk, Finger zeigen nach −Z, der Unterarm liegt nach +Z (zur Kamera hin).
## Knoten je Arm: Unterarm, Ärmel, Oberarm, Handfläche, Daumenballen, 12 Fingerglieder, 3 Daumenglieder, Uhr bzw. Armband, Ring.
func _build_arm(side: int, sleeve_mesh: ArrayMesh) -> Node3D:
	var arm := Node3D.new()
	arm.name = "ArmL" if side == 0 else "ArmR"
	var tattoo := bool(look.get("tattoo", true)) and HandsBalance.SHOW_TATTOO
	var skin := _skin_mat()
	# Unterarm: eigener Knoten am Handgelenk, damit die Hand gegen ihn abknicken kann (Ärmel, Oberarm, Uhr und Armband hängen daran)
	var fore := Node3D.new()
	fore.name = "Fore"
	arm.add_child(fore)
	fores.append(fore)
	if sleeve_mesh != null:
		_mi(fore, sleeve_mesh, _cloth_mat(), "Sleeve")
	# Oberarm hinter dem Ellbogen: läuft aus dem Bild (Richtung wird in `_apply` gesetzt)
	var upper := Node3D.new()
	upper.name = "Upper"
	upper.position = Vector3(0, 0, HandMesh.elbow_z())
	fore.add_child(upper)
	var up_col: Color = look["skin"] if String(look.get("sleeve_kind", "jacket")) == "tee" else look["sleeve"]
	var um := CylinderMesh.new()
	var thick := HandStyle.f("arm")
	var round_segs := 8 if HandStyle.flag("flat") else 14
	um.top_radius = HandsBalance.UPPER_START_R * thick
	um.bottom_radius = HandsBalance.UPPER_END_R * thick
	um.height = HandsBalance.UPPER_LEN
	um.radial_segments = round_segs
	um.rings = 1
	var bare := String(look.get("sleeve_kind", "jacket")) == "tee" and HandStyle.flag("asset")       # nackter Arm: gleiche Haut wie die Hand
	var upper_mat: Material = skin if bare else _cloth_mat(up_col)
	var upper_mi := _mi(upper, um, upper_mat, "UpperMesh")
	upper_mi.position = Vector3(0, 0, HandsBalance.UPPER_LEN * 0.5)
	upper_mi.rotation = Vector3(deg_to_rad(90), 0, 0)    # Länge entlang Z
	# Ellbogen: eine Kugel verdeckt den Übergang vom Unterarm zum dickeren Oberarm
	var sphere := SphereMesh.new()
	sphere.radius = HandsBalance.UPPER_START_R * thick + 0.003
	sphere.height = (HandsBalance.UPPER_START_R * thick + 0.003) * 2.0
	sphere.radial_segments = round_segs
	sphere.rings = 4 if HandStyle.flag("flat") else 8
	_mi(upper, sphere, upper_mat, "Elbow")
	uppers.append(upper)
	# Hand: eine Haut (Unterarm, Handfläche, Daumenballen, Finger, Daumen) an einem Skelett mit Knochen je Glied
	var skel := HandMesh.skeleton(side)
	arm.add_child(skel)
	var hand_mi := _mi(skel, HandMesh.skinned(side, tattoo and side == 0), skin, "Hand")
	hand_mi.skeleton = NodePath("..")
	hand_mi.skin = skel.create_skin_from_rest_transforms()
	skeletons[side] = skel
	if side == 1 and bool(look.get("ring", true)) and HandsBalance.SHOW_RING:
		var att := BoneAttachment3D.new()
		att.name = "RingBone"
		skel.add_child(att)
		att.bone_idx = HandMesh.bone_of_finger(2, 0)
		var ring := _mi(att, HandMesh.ring(HandMesh.finger_r(2) * 0.99 * 1.04, Color(0.78, 0.7, 0.45, ModelKit.METAL)), _gun_mat(), "Ring")
		ring.position = Vector3(0, 0, -float(HandMesh.finger_len(2)[0]) * 0.46)
	if side == 0 and bool(look.get("watch", true)) and HandsBalance.SHOW_WATCH:
		_mi(fore, HandMesh.watch(Color(0.07, 0.07, 0.08, ModelKit.POLY), Color(0.55, 0.56, 0.58, ModelKit.METAL)), _gun_mat(), "Watch")
	if side == 1 and bool(look.get("bracelet", true)) and HandsBalance.SHOW_BRACELET:
		_mi(fore, HandMesh.bracelet(Color(0.55, 0.12, 0.1, ModelKit.POLY), Color(0.88, 0.84, 0.7, ModelKit.POLY)), _gun_mat(), "Bracelet")
	if side == 1:
		# Requisiten der rechten Hand: Geldscheine, Tütchen, Joint, Handy; dazu der Halter für die Waffe. Jedes Requisit liegt so in
		# der Hand, wie sein Griff es sagt (`HandsBalance.GRIPS`), und merkt sich seine Formen für den Griff-Rechner.
		prop_shapes.clear()
		# Geldscheine: gefaltetes Bündel, hochkant (X quer, Y hoch, Z dick), eine Banderole
		prop_cash = _prop("cash")
		_box(prop_cash, Vector3(0.066, 0.124, 0.011), Vector3.ZERO, Color(0.42, 0.55, 0.38))
		_box(prop_cash, Vector3(0.068, 0.022, 0.0125), Vector3(0, 0.012, 0), Color(0.82, 0.78, 0.6))
		_box(prop_cash, Vector3(0.062, 0.12, 0.0035), Vector3(0.004, 0.004, 0.0072), Color(0.5, 0.63, 0.45))
		prop_shapes["cash"] = [{"k": "box", "xf": Transform3D.IDENTITY, "h": Vector3(0.033, 0.062, 0.0056)}]
		arm.add_child(prop_cash)
		# Tütchen: kleiner Beutel mit Ware, oben der Verschluss
		prop_goods = _prop("goods")
		_box(prop_goods, Vector3(0.058, 0.07, 0.02), Vector3.ZERO, Color(0.86, 0.88, 0.82))
		_box(prop_goods, Vector3(0.046, 0.046, 0.0215), Vector3(0, -0.008, 0), Color(0.42, 0.62, 0.28))
		_box(prop_goods, Vector3(0.06, 0.008, 0.008), Vector3(0, 0.037, 0), Color(0.7, 0.74, 0.7))
		prop_shapes["goods"] = [{"k": "box", "xf": Transform3D.IDENTITY, "h": Vector3(0.029, 0.035, 0.0105)}]
		arm.add_child(prop_goods)
		# Joint: Länge entlang Z, das Mundstück bei +Z, die Glut bei −Z
		prop_joint = _prop("joint")
		_cyl(prop_joint, 0.0052, 0.0072, 0.092, Vector3.ZERO, Color(0.92, 0.9, 0.84), 6)
		joint_glow = _cyl(prop_joint, 0.0076, 0.0076, 0.012, Vector3(0, 0, -0.05), Color(1.0, 0.5, 0.15), 6)
		prop_shapes["joint"] = [{"k": "rod", "a": Vector3(0, 0, -0.054), "b": Vector3(0, 0, 0.046), "ra": 0.0072, "rb": 0.0052}]
		arm.add_child(prop_joint)
		if HandsBalance.SHOW_PHONE:
			prop_phone = _build_phone()
			arm.add_child(prop_phone)
		weapon_mount = Node3D.new()
		weapon_mount.name = "WeaponMount"
		arm.add_child(weapon_mount)
	return arm


## Leerer Knoten für ein Requisit der rechten Hand, schon an seinem Platz in der Hand (aus dem Griff gleichen Namens).
func _prop(key: String) -> Node3D:
	var n := Node3D.new()
	n.name = key.capitalize()
	n.transform = _hand_in_item(key, 1.0).affine_inverse()
	n.visible = false
	return n


## Das Handy: dunkler Körper mit abgerundeten Kanten (X quer, Y hoch, Z dick), der leuchtende Bildschirm schaut nach +Z.
func _build_phone() -> Node3D:
	var size: Vector3 = HandsBalance.PHONE_SIZE
	var root := _prop("phone")
	var kit := ModelKit.new()
	kit.box(Vector3.ZERO, size, Color(0.07, 0.07, 0.085, ModelKit.POLY), 0.004)
	kit.box(Vector3(size.x * 0.24, size.y * 0.36, -size.z * 0.5 - 0.001), Vector3(0.026, 0.03, 0.003), Color(0.11, 0.11, 0.13, ModelKit.POLY), 0.001)   # Kamerainsel hinten
	_mi(root, kit.to_mesh(), _gun_mat(), "Body")
	prop_shapes["phone"] = [{"k": "box", "xf": Transform3D.IDENTITY, "h": size * 0.5}]
	var screen := MeshInstance3D.new()
	screen.name = "Screen"
	var quad := QuadMesh.new()
	quad.size = Vector2(size.x - 0.007, size.y - 0.009)
	screen.mesh = quad
	screen.layers = 2
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.position = Vector3(0, 0, size.z * 0.5 + 0.0004)        # die Fläche schaut nach +Z, zum Gesicht
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = _screen_texture()
	sm.albedo_color = Color(1, 1, 1)
	sm.emission_enabled = true
	sm.emission_texture = sm.albedo_texture
	sm.emission_energy_multiplier = HandsBalance.PHONE_GLOW
	screen.material_override = sm
	root.add_child(screen)
	return root


static func _screen_texture() -> ImageTexture:
	var w := 24
	var h := 48
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var t := float(y) / float(h - 1)
		var base := Color(0.16, 0.3, 0.52).lerp(Color(0.05, 0.1, 0.22), t)
		for x in w:
			img.set_pixel(x, y, base)
	for bar in [[6, 14, 0.9], [10, 20, 0.6], [14, 17, 0.6], [30, 20, 0.35], [34, 14, 0.35], [38, 20, 0.35]]:
		for y in range(int(bar[0]), int(bar[0]) + 2):
			for x in range(2, 2 + int(bar[1])):
				img.set_pixel(x, y, Color(0.8, 0.88, 1.0) * float(bar[2]))
	return ImageTexture.create_from_image(img)


# --- Haltungen ---

func _fingers_of(pose: Dictionary) -> PackedFloat32Array:
	if pose.has("f"):
		var f: Array = pose["f"]
		return PackedFloat32Array([float(f[0]), float(f[1]), float(f[2]), float(f[3]), float(f[4])])
	var c := float(pose["c"])
	return PackedFloat32Array([c, c, c, c, c])


func _pose_for(i: int) -> Dictionary:
	var right := i == 1
	var base: Dictionary = POSE_REST
	var item := ""
	match mode:
		Mode.GUARD:
			base = POSE_GUARD
		Mode.BLOCK:
			base = POSE_BLOCK
		Mode.HANDOVER:
			item = ("goods" if _handover_goods else "cash") if right else ""
		Mode.JOINT:
			item = "joint" if right else ""
		Mode.PHONE:
			item = "phone" if right else ""
	if item != "":
		# etwas in der Hand: vom Gegenstand aus gedacht (er liegt richtig im Bild), die Hand ergibt sich aus dem Griff
		var ps: Dictionary = HandsBalance.PROPS[item]
		# Ausrichtung als Winkel `a` oder als Richtungen: `d` = wohin die Y-Achse des Gegenstands zeigt, `e` = wohin seine −Z-Achse
		var pb := _melee_basis(ps["d"], ps["e"]) if ps.has("d") else _angles_basis(ps["a"])
		var h := Transform3D(pb, ps["p"]) * _hand_in_item(item, 1.0)
		return {"p": h.origin, "r": _euler_deg(h.basis), "f": PackedFloat32Array([0.5, 0.5, 0.5, 0.5, 0.5]), "s": 0.0, "j": _grip_of(item, 1), "ik": 1.0, "g": item}
	var p: Vector3 = base["p"]
	var r: Vector3 = base["r"]
	if not right:
		p = Vector3(-p.x, p.y, p.z)
		r = Vector3(r.x, -r.y, -r.z)
	return {"p": p, "r": r, "f": _fingers_of(base), "s": float(base.get("s", 0.0)), "ik": float(base.get("ik", 0.0))}


# --- Griffe ---

## Lage der Hand im Raum des Gegenstands (in echten Metern, `s` ist der Maßstab des Gegenstands): Achsen der Hand `x` und `z`,
## der Punkt `palm` der Hand liegt auf `at` (siehe `HandsBalance.GRIPS`). `extra` verschiebt den Griffpunkt (bewegliche Teile).
func _hand_in_item(key: String, s: float, extra := Vector3.ZERO) -> Transform3D:
	var g: Dictionary = (HandsBalance.GRIPS as Dictionary).get(key, {})
	if g.is_empty():
		return Transform3D.IDENTITY
	var b: Basis
	if g.has("ix"):
		# Achsen des Gegenstands im Raum der Hand (so denkt man beim Handy: wie liegt es in der Hand)
		var ix := (g["ix"] as Vector3).normalized()
		var iyr: Vector3 = g["iy"]
		var iy := (iyr - ix * iyr.dot(ix)).normalized()
		b = Basis(ix, iy, ix.cross(iy)).inverse()
	elif g.has("axis"):
		# Griff um einen Stiel (Pistolengriff, Vordergriff, Heft): `axis` zeigt am Stiel entlang zum kleinen Finger, `side` vom
		# Stiel zur Handfläche. `psi` dreht die Hand um den Stiel (bei der rechten Hand an der rechten Seite: + = weiter nach
		# hinten), `lean` kippt die Knöchelreihe gegen den Stiel (+ = kleiner Finger nach vorn, der Unterarm kommt tiefer).
		var sgn := -1.0 if int(g.get("hand", 1)) == 0 else 1.0
		var ax := (g["axis"] as Vector3).normalized()
		var sr: Vector3 = g["side"]
		var n := (sr - ax * sr.dot(ax)).normalized().rotated(ax, sgn * deg_to_rad(float(g.get("psi", 0.0))))
		var x := ax.rotated(n, sgn * deg_to_rad(float(g.get("lean", 0.0)))) * sgn
		b = Basis(x, n, x.cross(n))
	else:
		var x := (g["x"] as Vector3).normalized()
		var zr: Vector3 = g["z"]
		var z := (zr - x * zr.dot(x)).normalized()
		b = Basis(x, z.cross(x), z)
	var at: Vector3 = g["at"]
	if g.has("mark"):
		at += _marks.get(String(g["mark"]), Vector3.ZERO)
	return Transform3D(b, (at + extra) * s - b * (g["palm"] as Vector3))


## Die Gelenkwinkel eines Griffs (einmal gerechnet, dann gemerkt): Die Finger schließen sich um die Formen des Gegenstands.
func _grip_of(key: String, side: int) -> PackedFloat32Array:
	var ck := "%s:%d:%s" % [key, side, HandStyle.id]
	if _grip_cache.has(ck):
		return _grip_cache[ck]
	var g: Dictionary = (HandsBalance.GRIPS as Dictionary).get(key, {})
	var open := HandGrip.from_curl(PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0]))
	var out := open
	if g.has("curl"):
		out = HandGrip.from_curl(PackedFloat32Array(g["curl"] as Array))
	elif not g.is_empty() and skeletons[side] != null:
		out = HandGrip.solve(skeletons[side], side, grip_shapes(key, side), _grip_spec(key, g, side), open)
		_grip_miss[ck] = HandGrip.last_miss.duplicate()
	_grip_cache[ck] = out
	return out


## Angaben eines Griffs für den Rechner: Zielpunkte der Kuppen (`tip`) stehen in den Daten im Raum des Gegenstands (in dessen
## Maßen, mit `mark` ab dem Marker) und kommen hier in den Raum der Hand.
func _grip_spec(key: String, g: Dictionary, side: int) -> Dictionary:
	var s := 1.0 if prop_shapes.has(key) else float(_wp.get("scale", 1.0))
	var to_hand := _hand_in_item(key, s).affine_inverse()
	var base := Vector3.ZERO
	if g.has("mark"):
		base = _marks.get(String(g["mark"]), Vector3.ZERO)
	var spec := g.duplicate(true)
	var fingers: Array = spec.get("fingers", [])
	for f in fingers.size():
		if fingers[f] != null and (fingers[f] as Dictionary).has("tip"):
			(fingers[f] as Dictionary)["tip"] = to_hand * ((((fingers[f] as Dictionary)["tip"] as Vector3) + base) * s)
	if spec.has("thumb") and (spec["thumb"] as Dictionary).has("tip"):
		(spec["thumb"] as Dictionary)["tip"] = to_hand * ((((spec["thumb"] as Dictionary)["tip"] as Vector3) + base) * s)
	elif spec.has("thumb") and (spec["thumb"] as Dictionary).has("tip_hand"):
		# Zielpunkt schon im Raum der Hand (rechte Hand; für die linke gespiegelt): der Daumen legt sich über die Finger
		var th: Vector3 = (spec["thumb"] as Dictionary)["tip_hand"]
		(spec["thumb"] as Dictionary)["tip"] = Vector3(th.x * (-1.0 if side == 0 else 1.0), th.y, th.z)
	return spec


## Messwerte der Griffe, die die Hände gerade haben (für Prüfung und Bildskript): je Hand der Schlüssel, wie viele der fünf
## Kuppen anliegen, wie tief Haut im Gegenstand steckt (mm) und an welchem Knochen. Misst die Haltung, die auf dem Skelett liegt.
func grip_report() -> Array:
	var out: Array = []
	for i in 2:
		var key := grip_key[i]
		if key == "" or (HandsBalance.GRIPS as Dictionary).get(key, {}).has("curl"):
			continue
		var shapes := grip_shapes(key, i)
		HandGrip.pose(skeletons[i], i, _grip_of(key, i))
		var mesh := (skeletons[i].get_node("Hand") as MeshInstance3D).mesh as ArrayMesh
		var deep := HandGrip.deepest(skeletons[i], mesh, shapes)
		out.append({"hand": i, "key": key, "touching": HandGrip.touching(skeletons[i], shapes), "depth_mm": float(deep["depth"]) * 1000.0, "bone": int(deep["bone"]), "angles": _grip_of(key, i),
			"miss": _grip_miss.get("%s:%d:%s" % [key, i, HandStyle.id], PackedFloat32Array())})
	return out


## Formen des gegriffenen Gegenstands im Raum der Hand `side` (für den Griff-Rechner und die Prüfung).
func grip_shapes(key: String, side: int) -> Array:
	var g: Dictionary = (HandsBalance.GRIPS as Dictionary).get(key, {})
	if prop_shapes.has(key):
		return HandGrip.place(prop_shapes[key] as Array, _hand_in_item(key, 1.0).affine_inverse())
	if weapon_node == null:
		return []
	var s := float(_wp.get("scale", 1.0))
	var inv := _hand_in_item(key, s).affine_inverse()
	var shapes := HandGrip.shapes_of(weapon_node, Transform3D(inv.basis.scaled(Vector3.ONE * s), inv.origin), g.get("skip", []) as Array)
	if bool(g.get("wrap", false)) and side == 0 and skeletons[1] != null:
		# die Linke umfasst die Rechte: deren Finger zählen als Formen mit
		var rkey := String(_wp.get("r", ""))
		HandGrip.pose(skeletons[1], 1, _grip_of(rkey, 1))
		var to_left := inv * _hand_in_item(rkey, s)
		for c in 4:
			var pts := HandGrip.chain_points(skeletons[1], c)
			var radii: Array = HandGrip.FINGER_R[c]
			for l in 3:
				shapes.append(HandGrip.rod(to_left * pts[l], to_left * pts[l + 1], float(radii[l])))
	return shapes


## Alles, was die rechte Hand sonst noch hält, weglegen (Handy, Joint, Ware, Geld): Wer etwas Neues in die Hand nimmt, lässt das
## Alte nicht sichtbar zurück (sonst blieb z. B. der Joint nach dem Ziehen einer Waffe für immer im Bild).
func _clear_props() -> void:
	phone_hold = false
	phone_left = 0.0
	handover_left = 0.0
	joint_left = 0.0
	for p in [prop_phone, prop_cash, prop_goods, prop_joint]:
		if p != null:
			(p as Node3D).visible = false
	if mode == Mode.PHONE or mode == Mode.HANDOVER or mode == Mode.JOINT:
		mode = Mode.REST


## Schlag mit der angegebenen Hand (0 links, 1 rechts). Gibt die Dauer zurück.
func punch(side: int) -> float:
	if mode == Mode.PHONE:
		stop_phone()                      # wer zuschlägt, steckt das Handy weg
	punch_t = 0.0
	punch_side = side
	guard_time = GUARD_HOLD
	return punch_len


## Waffe ziehen oder wegstecken: die alte Schnittstelle, `true` zieht die Pistole (neuer Code ruft `set_weapon`).
func set_gun(on: bool) -> void:
	if on:
		set_weapon("pistol")
	else:
		set_weapon("")


## Waffe in die Hand nehmen (`id` aus `WeaponModels.IDS`) oder wegstecken (`""`, `"fists"` oder unbekannt).
## `hold` ("pistol", "two_hand", "melee_swing", "knife") überschreibt die Haltung aus `WeaponDefs` (Feld `hold`).
func set_weapon(id: String, hold := "") -> void:
	if weapon_mount == null:
		# die Hände sind noch nicht gebaut: merken, was verlangt wurde, `_ready` zieht die Waffe dann
		_pending = [id, hold] if (id != "" and WeaponModels.has(id)) else []
		return
	if id == "" or not WeaponModels.has(id):
		gun_drawn = false
		if weapon_id != "" and _draw_cur > 0.0:
			_holstering = true            # die Waffe wandert erst nach unten aus dem Bild, dann geht es zurück in die Ruhe
		else:
			_remove_weapon()
		return
	if id == weapon_id and gun_drawn and not _holstering:
		return
	_clear_props()                    # wer eine Waffe zieht, steckt Handy, Joint und Ware weg
	if id == weapon_id and weapon_node != null and _holstering:
		# dieselbe Waffe wandert gerade nach unten: zurückholen, nichts neu bauen
		_holstering = false
		gun_drawn = true
		mode = Mode.GUN
		punch_t = -1.0
		return
	if not _install_weapon(id, hold):
		gun_drawn = false                 # ohne Modell (Hände noch nicht gebaut): nichts halb gezogen lassen
		return
	gun_drawn = true
	mode = Mode.GUN
	punch_t = -1.0
	_holstering = false


func _hold_of(id: String, hold: String) -> String:
	var known: Array = HandsBalance.HOLDS
	if hold != "" and known.has(hold):
		return hold
	var h := String(WeaponDefs.get_def(id).get("hold", ""))
	if h != "" and known.has(h):
		return h
	return String((HandsBalance.DEFAULT_HOLD as Dictionary).get(id, "pistol"))


func _remove_weapon() -> void:
	if weapon_node != null and is_instance_valid(weapon_node):
		weapon_node.queue_free()
		if weapon_mount != null:
			weapon_mount.remove_child(weapon_node)
	weapon_node = null
	muzzle_flash = null
	_flash_light = null
	_parts.clear()
	_marks.clear()
	_wp = {}
	var cut_swing := swing_t >= 0.0
	var cut_kind := swing_kind
	weapon_id = ""
	weapon_hold = ""
	reload_progress = -1.0
	swing_t = -1.0
	_rack_wait = -1.0
	_rack_t = -1.0
	_draw_cur = 0.0
	_holstering = false
	if mode == Mode.GUN:
		mode = Mode.REST
	if cut_swing:
		swing_finished.emit(cut_kind)        # wer auf das Ende des Hiebs wartet, hängt sonst für immer


## Ein laufender Hieb endet hier ohne Treffer, das Ende wird gemeldet (sonst wartet der Aufrufer für immer darauf).
func _cancel_swing() -> void:
	if swing_t < 0.0:
		return
	var k := swing_kind
	swing_t = -1.0
	swing_finished.emit(k)


## Baut das Modell in die Hand. Gibt `false` zurück, wenn es nichts zu bauen gab (unbekannte Kennung, Hände noch nicht gebaut).
func _install_weapon(id: String, hold: String) -> bool:
	var was := weapon_id
	if weapon_node != null:
		_remove_weapon()
	var node := WeaponModels.build(id)
	if node == null:
		return false
	if weapon_mount == null:
		node.free()                          # nirgends eingehängt: gleich freigeben statt liegen lassen
		return false
	weapon_id = id
	weapon_hold = _hold_of(id, hold)
	_wp = (HandsBalance.WEAPONS as Dictionary).get(id, {})
	weapon_node = node
	weapon_mount.add_child(node)
	_parts.clear()
	for part in ["Slide", "Hammer", "Cylinder", "Pump", "Bolt", "Mag"]:
		var pn := node.find_child(part, true, false) as Node3D
		if pn != null:
			_parts[part] = pn
	_marks = _marks_of(node)
	_make_flash()
	weapon_mount.transform = _mount_xf()
	for hand_key in [["r", 1], ["l", 0], ["l_reload", 0]]:
		if _wp.has(hand_key[0]):
			_grip_of(String(_wp[hand_key[0]]), int(hand_key[1]))      # jetzt rechnen: alle Teile stehen in Ruhe
	recoil = 0.0
	reload_progress = -1.0
	_cancel_swing()
	_cyl_angle = 0.0
	_rack_wait = -1.0
	_rack_t = -1.0
	if was != id:
		_draw_cur = 0.0          # eine andere Waffe wird neu gezogen
	_apply_weapon_pose()
	return true


func _make_flash() -> void:
	muzzle_flash = null
	_flash_light = null
	var size := float(_wp.get("flash", 0.0))
	if size <= 0.0 or weapon_node == null:
		return
	var muzzle := weapon_node.find_child("Muzzle", true, false) as Node3D
	if muzzle == null:
		return
	if _flash_tex == null:
		_flash_tex = _make_flash_texture()
	var f := Node3D.new()
	f.name = "Flash"
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.albedo_texture = _flash_tex
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fmat.no_depth_test = false
	fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fm := _mi(f, qm, fmat, "Star")
	fm.scale = Vector3.ONE * size * HandsBalance.FLASH_SCALE
	fm.position = Vector3(0, 0, -size * 0.6)
	if HandsBalance.MUZZLE_LIGHT:
		var li := OmniLight3D.new()
		li.light_color = Color(1.0, 0.82, 0.55)
		li.light_energy = 5.0
		li.omni_range = 9.0
		li.shadow_enabled = false
		f.add_child(li)
		_flash_light = li
	f.visible = false
	muzzle.add_child(f)
	muzzle_flash = f


static func _make_flash_texture() -> ImageTexture:
	var img := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		for x in 48:
			var dx := (float(x) - 23.5) / 24.0
			var dy := (float(y) - 23.5) / 24.0
			var r := sqrt(dx * dx + dy * dy)
			var a := atan2(dy, dx)
			var spike := 0.45 + 0.55 * pow(absf(cos(a * 3.0)), 5.0)
			var v := clampf(1.0 - r / spike, 0.0, 1.0)
			v *= v
			var core := clampf(1.0 - r / 0.3, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.72 + 0.25 * core, 0.3 + 0.6 * core, clampf(v + core, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func _build_shell_pool() -> void:
	for k in HandsBalance.SHELL_POOL:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0034
		cm.bottom_radius = 0.0034
		cm.height = 0.015
		cm.radial_segments = 6
		cm.rings = 1
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.82, 0.62, 0.26)
		m.metallic = 0.75
		m.roughness = 0.35
		m.emission_enabled = true
		m.emission = Color(0.25, 0.17, 0.05)
		var mi := _mi(self, cm, m, "Shell%d" % k)
		mi.visible = false
		_shell_nodes.append(mi)
		_shell_vel.append(Vector3.ZERO)
		_shell_spin.append(Vector3.ZERO)
		_shell_age.append(0.0)


## Lässt eine Hülse aus dem Auswurf springen (rechts, hoch und etwas nach hinten, wie ein Teilchen, gedeckelt durch den Pool).
func eject_shell() -> void:
	if not HandsBalance.SHELLS or weapon_node == null or _shell_nodes.is_empty() or not is_inside_tree() or not weapon_node.is_inside_tree():
		return
	var port := weapon_node.find_child("EjectPort", true, false) as Node3D
	if port == null:
		return
	var k := _shell_next
	_shell_next = (_shell_next + 1) % _shell_nodes.size()
	var origin := to_local(port.global_position)
	var right := to_local(port.global_position + port.global_basis.x) - origin
	var up := to_local(port.global_position + port.global_basis.y) - origin
	var back := to_local(port.global_position + port.global_basis.z) - origin
	var node := _shell_nodes[k]
	node.position = origin
	node.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0.0)
	node.visible = true
	_shell_vel[k] = right * _rng.randf_range(1.5, 2.3) + up * _rng.randf_range(1.0, 1.8) + back * _rng.randf_range(0.3, 0.8)
	_shell_spin[k] = Vector3(_rng.randf_range(-14, 14), _rng.randf_range(-14, 14), _rng.randf_range(-14, 14))
	_shell_age[k] = 0.0


func _step_shells(delta: float) -> void:
	var live := 0
	for k in _shell_nodes.size():
		var node := _shell_nodes[k]
		if not node.visible:
			continue
		_shell_age[k] += delta
		if _shell_age[k] > HandsBalance.SHELL_LIFE:
			node.visible = false
			continue
		live += 1
		_shell_vel[k].y -= HandsBalance.SHELL_GRAVITY * delta
		node.position += _shell_vel[k] * delta
		node.rotation += _shell_spin[k] * delta
	shells_live = live


## Zielen (1) oder aus der Hüfte (0).
func set_aim(amount: float) -> void:
	aim_amount = clampf(amount, 0.0, 1.0) if is_finite(amount) else 0.0


## Gleiche Funktion unter dem Namen „Visier“ (ADS): 0 Hüfte, 1 Zielfernrohr-/Kimme-Korn-Haltung.
func set_ads(amount: float) -> void:
	set_aim(amount)


## Rückstoß und Mündungsfeuer eines Schusses. `distance` ist der Weg der Hand nach hinten in m.
func fire_kick(distance := 0.05) -> void:
	recoil = 1.0
	recoil_dist = clampf(distance, 0.0, 0.3) if is_finite(distance) else 0.05      # NaN würde die Hände für immer verschwinden lassen
	_flash_t = HandsBalance.FLASH_TIME
	if muzzle_flash != null:
		muzzle_flash.visible = true
		(muzzle_flash.get_child(0) as Node3D).rotation.z = _rng.randf() * TAU
	if _flash_light != null:
		_flash_light.visible = true
	match String(_wp.get("eject", "")):
		"fire":
			eject_shell()
		"pump":
			_rack_wait = float(_wp.get("pump_delay", 0.3))
	if _wp.get("reload", "") == "cylinder":
		_cyl_angle += 60.0


## Fortschritt des Nachladens 0..1 (Waffe kippt, Hand wandert nach unten); −1 = nicht am Nachladen.
func set_reload(progress: float) -> void:
	var was := reload_progress
	reload_progress = progress if is_finite(progress) else -1.0
	progress = reload_progress
	if progress >= 0.0 and was < 0.0 and String(_wp.get("reload", "")) == "cylinder" and HandsBalance.SHELLS:
		# beim Öffnen der Trommel fallen die Hülsen heraus
		for k in 3:
			eject_shell()


## Hieb mit Schläger oder Messer (gehört immer zur Waffe in der Hand, `_kind` ist nur zur Lesbarkeit beim Aufrufer). Gibt die
## Dauer zurück, 0 wenn es nichts zu schwingen gibt.
func swing(_kind := "") -> float:
	if weapon_id == "" or weapon_hold == "pistol" or weapon_hold == "two_hand" or swing_t >= 0.0:
		return 0.0
	# die Bewegung gehört zur Waffe in der Hand: eine andere `kind` ändert daran nichts, das Signal meldet die wirkliche Art
	var k := weapon_id if (HandsBalance.SWING_TIMES as Dictionary).has(weapon_id) else ""
	if k == "":
		return 0.0
	swing_kind = k
	swing_t = 0.0
	_hit_sent = false
	return float((HandsBalance.SWING_TIMES as Dictionary)[k])


## Von außen: Anstrengung oder Angst (0..1), lässt die Hände zittern (zusätzlich zur niedrigen Gesundheit).
func set_strain(amount: float) -> void:
	strain = clampf(amount, 0.0, 1.0) if is_finite(amount) else 0.0


## Landestoß: die Hände sinken kurz und kippen (`amount` 0..1). Wird auch von selbst erkannt, wenn der Spieler landet.
func land_kick(amount := 1.0) -> void:
	if HandsBalance.LANDING and is_finite(amount):
		land_amount = maxf(land_amount, clampf(amount, 0.0, 1.0))


func start_handover(duration: float, goods := true) -> void:
	if arms.size() < 2:
		return
	_clear_props()
	_handover_goods = goods
	mode = Mode.HANDOVER
	handover_left = duration
	prop_goods.visible = goods
	prop_cash.visible = not goods


func start_joint(duration: float) -> void:
	if arms.size() < 2:
		return
	_clear_props()
	mode = Mode.JOINT
	joint_left = duration
	prop_joint.visible = true


## Handy in die offene Hand nehmen (nur ohne Waffe). `duration` 0 = bleibt, bis `stop_phone` kommt. Gibt zurück, ob es geklappt hat.
func start_phone(duration := 0.0) -> bool:
	if not HandsBalance.SHOW_PHONE or prop_phone == null or gun_drawn or _holstering or is_busy():
		return false
	mode = Mode.PHONE
	phone_hold = duration <= 0.0
	phone_left = duration
	prop_phone.visible = true
	punch_t = -1.0
	return true


func stop_phone() -> void:
	phone_hold = false
	phone_left = 0.0
	if prop_phone != null:
		prop_phone.visible = false
	if mode == Mode.PHONE:
		mode = Mode.REST


func is_busy() -> bool:
	return mode == Mode.HANDOVER or mode == Mode.JOINT or mode == Mode.PHONE


func update_motion(delta: float, move_speed: float, bob_phase: float, block_held: bool) -> void:
	if arms.size() < 2 or not is_finite(delta) or delta < 0.0:
		return                        # Hände noch nicht gebaut oder unsinniger Schritt: nichts rechnen (und nichts vergiften)
	delta = minf(delta, 0.25)         # nach einem langen Ruckler nicht in einem Sprung durch Hiebe und Nachladen
	if not is_finite(move_speed):
		move_speed = 0.0
	if not is_finite(bob_phase):
		bob_phase = 0.0
	sway_t += delta
	walk_amount = lerpf(walk_amount, clampf(move_speed / 7.0, 0.0, 1.0), clampf(delta * 6.0, 0.0, 1.0))
	bob = bob_phase
	blocking = block_held
	if mode == Mode.HANDOVER:
		handover_left -= delta
		if handover_left <= 0.0:
			mode = Mode.REST
			prop_goods.visible = false
			prop_cash.visible = false
	elif mode == Mode.JOINT:
		joint_left -= delta
		if joint_left <= 0.0:
			mode = Mode.REST
			prop_joint.visible = false
	elif mode == Mode.PHONE:
		if not phone_hold:
			phone_left -= delta
			if phone_left <= 0.0:
				stop_phone()
	elif gun_drawn or _holstering:
		mode = Mode.GUN
	else:
		if blocking:
			mode = Mode.BLOCK
		elif punch_t >= 0.0 or guard_time > 0.0:
			mode = Mode.GUARD
		else:
			mode = Mode.REST
	if guard_time > 0.0 and punch_t < 0.0 and not blocking:
		guard_time -= delta
	if punch_t >= 0.0:
		punch_t += delta / punch_len
		if punch_t >= 1.0:
			punch_t = -1.0
	if mode != Mode.GUN and gun_drawn and not is_busy():
		mode = Mode.GUN
	_draw_cur = move_toward(_draw_cur, 1.0 if gun_drawn else 0.0, delta / HandsBalance.DRAW_TIME)
	if _holstering and _draw_cur <= 0.0:
		_holstering = false
		_remove_weapon()
		mode = Mode.REST
	recoil = move_toward(recoil, 0.0, delta * HandsBalance.RECOIL_DECAY)
	_aim_cur = move_toward(_aim_cur, aim_amount if mode == Mode.GUN else 0.0, delta * HandsBalance.AIM_RATE)
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			if muzzle_flash != null:
				muzzle_flash.visible = false
			if _flash_light != null:
				_flash_light.visible = false
	_step_swing(delta)
	_step_rack(delta)
	land_amount = move_toward(land_amount, 0.0, delta * HandsBalance.LAND_RECOVER)
	_watch_landing()
	_watch_wall(delta)
	_step_shells(delta)
	_blend(delta)
	_heal()
	_apply()


func _step_swing(delta: float) -> void:
	if swing_t < 0.0:
		return
	var dur := float((HandsBalance.SWING_TIMES as Dictionary).get(swing_kind, 0.6))
	swing_t += delta / dur
	var hit_at := float((HandsBalance.SWING_HIT_AT as Dictionary).get(swing_kind, 0.5))
	if not _hit_sent and swing_t >= hit_at:
		_hit_sent = true
		swing_hit.emit(swing_kind)
	if swing_t >= 1.0:
		var k := swing_kind
		swing_t = -1.0
		swing_finished.emit(k)


func _step_rack(delta: float) -> void:
	if _rack_wait >= 0.0:
		_rack_wait -= delta
		if _rack_wait <= 0.0:
			_rack_wait = -1.0
			_rack_t = 0.0
	if _rack_t >= 0.0:
		var before := _rack_t
		_rack_t += delta / 0.4
		if before < 0.5 and _rack_t >= 0.5:
			eject_shell()
		if _rack_t >= 1.0:
			_rack_t = -1.0


## Landung des Spielers von selbst erkennen (Körper in der Elternkette mit `is_on_floor`).
func _watch_landing() -> void:
	if not HandsBalance.LANDING or not is_inside_tree():
		return
	if _player_body == null or not is_instance_valid(_player_body):
		_player_body = null
		var n: Node = get_parent()
		while n != null:
			if n.has_method("is_on_floor") and "velocity" in n:
				_player_body = n
				break
			n = n.get_parent()
		if _player_body == null:
			return
	var on_floor: bool = _player_body.call("is_on_floor")
	var vy: float = (_player_body.get("velocity") as Vector3).y
	if not on_floor:
		_fall_speed = maxf(_fall_speed, -vy)
	elif not _was_floor:
		if _fall_speed > HandsBalance.LAND_MIN_SPEED:
			land_kick(clampf((_fall_speed - HandsBalance.LAND_MIN_SPEED) / (HandsBalance.LAND_FULL_SPEED - HandsBalance.LAND_MIN_SPEED), 0.2, 1.0))
		_fall_speed = 0.0
	_was_floor = on_floor


## Strahl nach vorn: Ist vor der Kamera eine Wand, weichen die Hände (und die Waffe) zurück, statt hineinzuragen.
func _watch_wall(delta: float) -> void:
	if not HandsBalance.WALL_GUARD or not is_inside_tree():
		return
	var target := 0.0
	var seen := 99.0
	var world := get_world_3d()
	if world != null:
		var from := global_position
		# der Strahl reicht so weit wie die Waffe lang ist (die Schrotflinte ragt über einen Meter vor die Kamera)
		var reach := maxf(HandsBalance.WALL_REACH, _weapon_reach() + HandsBalance.WALL_MARGIN + 0.1)
		var to := from + (-global_basis.z).normalized() * reach
		var q := PhysicsRayQueryParameters3D.create(from, to, HandsBalance.WALL_MASK)
		q.collide_with_areas = false
		var hit := world.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var d := from.distance_to(hit["position"] as Vector3)
			seen = d
			target = clampf(1.0 - d / HandsBalance.WALL_REACH, 0.0, 1.0)
	wall_amount = move_toward(wall_amount, target, delta * HandsBalance.WALL_SPEED)
	# näher kommen gilt sofort (die Spitze darf nie in die Wand ragen), Weggehen mit Verzögerung (kein Zucken an Kanten)
	wall_dist = seen if seen < wall_dist else move_toward(wall_dist, seen, delta * HandsBalance.WALL_OPEN_SPEED)


## Abstand der Waffenspitze von der Kamera in der Hüfthaltung (aus den Daten, 0 ohne Waffe).
func _weapon_reach() -> float:
	return float(_wp.get("reach", 0.0)) if weapon_id != "" else 0.0


## So weit (m) muss die Waffe zurückrücken, damit ihre Spitze vor der Wand bleibt (0 ohne Wand oder ohne Waffe).
func _wall_retreat() -> float:
	var reach := _weapon_reach()
	if reach <= 0.0:
		return 0.0
	return clampf(reach + HandsBalance.WALL_MARGIN - wall_dist, 0.0, reach + 0.3)


## Stärke des Zitterns 0..1 aus niedriger Gesundheit und `strain`.
func tremor_amount() -> float:
	if not HandsBalance.TREMOR:
		return 0.0
	var t := strain
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs != null:
		var hp = gs.get("health")
		if hp != null:
			var frac := float(hp) / Balance.HEALTH_MAX
			t = maxf(t, clampf((HandsBalance.TREMOR_FROM_HEALTH - frac) / HandsBalance.TREMOR_FROM_HEALTH, 0.0, 1.0))
	return t


# --- Berechnung der Haltung ---

static func _lerp_rot(a: Vector3, b: Vector3, k: float) -> Vector3:
	return Vector3(rad_to_deg(lerp_angle(deg_to_rad(a.x), deg_to_rad(b.x), k)), rad_to_deg(lerp_angle(deg_to_rad(a.y), deg_to_rad(b.y), k)),
		rad_to_deg(lerp_angle(deg_to_rad(a.z), deg_to_rad(b.z), k)))


static func _euler_deg(b: Basis) -> Vector3:
	var e := b.orthonormalized().get_euler(EULER_ORDER_YXZ)
	return Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))


static func _arm_basis(r_deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(r_deg.x), deg_to_rad(r_deg.y), deg_to_rad(r_deg.z)), EULER_ORDER_YXZ)


## Winkel im Bild (Nicken hoch, Gieren nach links, Kanten nach links; Grad) → Ausrichtung eines Gegenstands.
static func _angles_basis(a: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(a.x), deg_to_rad(a.y), deg_to_rad(a.z)), EULER_ORDER_YXZ)


## Ausrichtung von Schläger und Messer im Bild: Die Spitze (Y der Waffe) zeigt nach `d`, die Schneide bzw. die Fingerknöchel
## (−Z der Waffe) möglichst nach `e`.
static func _melee_basis(d: Vector3, e: Vector3) -> Basis:
	var y := d.normalized()
	var eo := e - y * e.dot(y)
	if eo.length() < 0.0001:
		eo = Vector3.FORWARD - y * Vector3.FORWARD.dot(y)
	var z := -eo.normalized()
	return Basis(y.cross(z), y, z)


## Zwischenpose aus den Schlüsseln (`t` 0..1): Ort `p` und Lage `b`. Die Lage dreht auf dem kürzesten Weg von Schlüssel zu
## Schlüssel (Quaternion): Zwei gemischte Richtungen laufen bei einer halben Drehung durch null, dann kippt das Bild.
static func _key_pose(keys: Array, t: float) -> Dictionary:
	for i in keys.size() - 1:
		var a: Dictionary = keys[i]
		var b: Dictionary = keys[i + 1]
		var ta := float(a["t"])
		var tb := float(b["t"])
		if t >= ta and t <= tb:
			var u := (t - ta) / maxf(tb - ta, 0.0001)
			u = u * u * (3.0 - 2.0 * u)
			var qa := _melee_basis(a["d"], a["e"]).get_rotation_quaternion()
			var qb := _melee_basis(b["d"], b["e"]).get_rotation_quaternion()
			return {"p": (a["p"] as Vector3).lerp(b["p"], u), "b": Basis(qa.slerp(qb, u))}
	var last: Dictionary = keys[keys.size() - 1]
	return {"p": last["p"], "b": _melee_basis(last["d"], last["e"])}


## Lage der Waffe im Raum der rechten Hand: Kehrwert des Griffs (`HandsBalance.GRIPS`), dazu der Maßstab der Waffe.
func _mount_xf() -> Transform3D:
	var s := float(_wp.get("scale", 1.0))
	var inv := _hand_in_item(String(_wp.get("r", "")), s).affine_inverse()
	return Transform3D(inv.basis.scaled(Vector3.ONE * s), inv.origin)


## Lage der Waffe im Raum der Hände (ohne Maßstab), von der Waffe aus gedacht: Hüfte oder Visier, Rückstoß, Nachladen, Hieb,
## Ziehen und Wandschutz. Die Hände ergeben sich daraus über ihre Griffe (`_weapon_pose`).
func _weapon_frame() -> Transform3D:
	var wp := _wp
	var dr := 1.0 - _draw_cur
	var eased := dr * dr * (3.0 - 2.0 * dr)
	var wall := wall_amount
	var back := maxf(HandsBalance.WALL_PULL_BACK * wall, _wall_retreat())       # Zurückrücken vor einer Wand: mindestens der feste Anteil, bei langen Waffen mehr
	var w: Transform3D
	if weapon_hold == "pistol" or weapon_hold == "two_hand":
		var hip: Dictionary = wp.get("hip", {"p": Vector3(0.17, -0.2, -0.45), "a": Vector3.ZERO})
		var aim: Dictionary = wp.get("aim", {"z": -0.45, "a": Vector3.ZERO})
		var hb := _angles_basis(hip["a"])
		var ab := _angles_basis(aim["a"])
		var hp: Vector3 = hip["p"]
		var ap := Vector3(0.0, hp.y, float(aim["z"]))
		if _marks.has("Muzzle"):
			# beim Zielen liegt die Mündung in der Bildmitte (x = 0, Höhe `ads_y`)
			var m: Vector3 = ab * ((_marks["Muzzle"] as Vector3) * float(wp.get("scale", 1.0)))
			ap = Vector3(-m.x, float(wp.get("ads_y", -0.02)) - m.y, float(aim["z"]))
		w = Transform3D(hb.slerp(ab, _aim_cur), hp.lerp(ap, _aim_cur))
		w.origin.z += recoil_dist * recoil
		var pitch := float(wp.get("kick_deg", 9.0)) * recoil
		if reload_progress >= 0.0:
			# Nachladen: Die Waffe kommt hoch und kippt, der Schacht dreht sich zur linken Hand
			var rw := sin(clampf(reload_progress, 0.0, 1.0) * PI)
			w.origin += Vector3(0.02, 0.05, 0.0) * rw
			pitch += 22.0 * rw
			w.basis = w.basis * Basis(Vector3(0, 0, 1), deg_to_rad(-16.0 * rw))
		w.basis = Basis(Vector3.RIGHT, deg_to_rad(pitch)) * w.basis
	else:
		# Schläger und Messer: Schlüssel (Ruhe, Ausholen, Hieb)
		var keys: Array = HandsBalance.BAT_KEYS if weapon_id == "bat" else HandsBalance.KNIFE_KEYS
		var rdy: Dictionary = HandsBalance.BAT_READY if weapon_id == "bat" else HandsBalance.KNIFE_READY
		var kp: Dictionary
		if swing_t >= 0.0:
			kp = _key_pose(keys, clampf(swing_t, 0.0, 1.0))
		else:
			kp = {"p": (rdy["p"] as Vector3) + Vector3(0, sin(sway_t * 1.4) * HandsBalance.MELEE_BREATH, 0), "b": _melee_basis(rdy["d"], rdy["e"])}
		w = Transform3D(kp["b"], kp["p"])
	w.origin += Vector3(0.0, -0.34 * eased - HandsBalance.WALL_DROP * wall, 0.12 * eased + back)
	w.basis = Basis(Vector3.RIGHT, deg_to_rad(38.0 * eased + HandsBalance.WALL_TILT * wall)) * w.basis
	return w


## Zwei Haltungen mischen (Ort, Winkel, Gelenke, Arm).
static func _mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var ja: PackedFloat32Array = a["j"]
	var jb: PackedFloat32Array = b["j"]
	var j := ja.duplicate()
	for q in j.size():
		j[q] = lerpf(ja[q], jb[q], k)
	return {"p": (a["p"] as Vector3).lerp(b["p"], k), "r": _lerp_rot(a["r"], b["r"], k), "f": a["f"], "s": 0.0, "j": j, "ik": lerpf(float(a["ik"]), float(b["ik"]), k)}


## Hand `side` am Griff `key` der Waffe, die im Bild bei `w` liegt.
func _hand_at(w: Transform3D, key: String, side: int, extra := Vector3.ZERO) -> Dictionary:
	var h := w * _hand_in_item(key, float(_wp.get("scale", 1.0)), extra)
	return {"p": h.origin, "r": _euler_deg(h.basis), "f": PackedFloat32Array([0.9, 0.9, 0.9, 0.9, 0.6]), "s": 0.0, "j": _grip_of(key, side), "ik": 1.0, "g": key}


## Waffe in der Hand: Pose beider Hände (ohne Zittern, Atmen und Glätten, das macht `_blend`).
func _weapon_pose(i: int) -> Dictionary:
	var wp := _wp
	var w := _weapon_frame()
	if i == 1:
		return _hand_at(w, String(wp.get("r", "")), 1)
	# die freie Linke: unter dem Bild, beim Messer als lockere Deckung; sie weicht beim Ziehen und vor der Wand mit
	var dr := 1.0 - _draw_cur
	var eased := dr * dr * (3.0 - 2.0 * dr)
	var idle_src: Dictionary = HandsBalance.LEFT_GUARD if weapon_hold == "knife" else HandsBalance.LEFT_LOW
	var ip: Vector3 = idle_src["p"]
	var ir: Vector3 = idle_src["r"]
	ip += Vector3(0.0, -0.34 * eased - HandsBalance.WALL_DROP * wall_amount, 0.12 * eased + HandsBalance.WALL_PULL_BACK * wall_amount)
	ir.x += 38.0 * eased + HandsBalance.WALL_TILT * wall_amount
	var ifl := _fingers_of(idle_src)
	var idle := {"p": ip, "r": ir, "f": ifl, "s": 0.0, "j": HandGrip.from_curl(ifl), "ik": 0.0}
	var lkey := String(wp.get("l", ""))
	var t := clampf(reload_progress, 0.0, 1.0) if reload_progress >= 0.0 else -1.0
	var kind := String(wp.get("reload", ""))
	if lkey == "" or not HandsBalance.SUPPORT_TRACKING:
		# einhändig: Die Linke kommt nur zum Nachladen hoch
		var rkey := String(wp.get("l_reload", ""))
		if t >= 0.0 and rkey != "":
			var m := smoothstep(0.05, 0.25, t) * (1.0 - smoothstep(0.78, 0.96, t))
			var dip := -0.07 * smoothstep(0.2, 0.42, t) * (1.0 - smoothstep(0.55, 0.8, t))      # Magazin heraus und wieder hinein
			return _mix(idle, _hand_at(w, rkey, 0, Vector3(0, dip, 0)), m)
		return idle
	# Stützhand: sitzt an ihrem Griff; bewegliche Teile (Pumpe) nehmen sie mit
	var extra := Vector3.ZERO
	var g: Dictionary = (HandsBalance.GRIPS as Dictionary).get(lkey, {})
	if _parts.has("Pump") and String(g.get("mark", "")) == "Support":
		extra = (_parts["Pump"] as Node3D).position - ((_parts["Pump"] as Node3D).get_meta("rest") as Vector3)
	var pose := _hand_at(w, lkey, 0, extra)
	if t >= 0.0 and kind == "mag" and wp.has("l_reload"):
		var m2 := smoothstep(0.08, 0.26, t) * (1.0 - smoothstep(0.78, 0.95, t))
		var dip2 := -0.07 * smoothstep(0.2, 0.42, t) * (1.0 - smoothstep(0.55, 0.8, t))
		pose = _mix(pose, _hand_at(w, String(wp["l_reload"]), 0, Vector3(0, dip2, 0)), m2)
	elif t >= 0.0 and kind == "shells" and wp.has("l_reload"):
		# Patronen einzeln in die Ladeklappe: Die Hand geht unter das Gehäuse und stößt im Takt nach
		var m3 := smoothstep(0.06, 0.2, t) * (1.0 - smoothstep(0.8, 0.92, t))
		pose = _mix(pose, _hand_at(w, String(wp["l_reload"]), 0, Vector3(0, 0, 0.012 * sin(t * PI * 9.0))), m3)
	elif t >= 0.0 and kind == "cylinder" and wp.has("l_reload"):
		var m4 := smoothstep(0.08, 0.24, t) * (1.0 - smoothstep(0.72, 0.9, t))
		pose = _mix(pose, _hand_at(w, String(wp["l_reload"]), 0), m4)
	return pose


func _blend(delta: float) -> void:
	var swinging := swing_t >= 0.0
	var rate := 12.0
	if mode == Mode.BLOCK or punch_t >= 0.0:
		rate = 22.0
	elif swinging:
		rate = 48.0
	var k := 1.0 - exp(-delta * rate)
	for i in 2:
		var pose := _pose_for(i)
		var p: Vector3 = pose["p"]
		var r: Vector3 = pose["r"]
		var f: PackedFloat32Array = pose["f"]
		var spread := float(pose["s"])
		var tj: PackedFloat32Array = pose.get("j", PackedFloat32Array())      # Gelenkwinkel eines Griffs (leer = aus der Krümmung)
		var tik := float(pose.get("ik", 0.0))
		var tg := String(pose.get("g", ""))
		# Schlag: wirft die schlagende Hand vor und zurück
		if punch_t >= 0.0 and i == punch_side and mode != Mode.GUN:
			var t := punch_t
			var fk := sin(clampf(t / 0.45, 0.0, 1.0) * PI * 0.5) if t < 0.45 else cos(clampf((t - 0.45) / 0.55, 0.0, 1.0) * PI * 0.5)
			var pp: Dictionary = (HandStyle.STYLES[HandStyle.id] as Dictionary).get("punch", POSE_PUNCH)      # gestreckte Hände: Schlag höher, Unterarm schräg im Bild
			var pv: Vector3 = pp["p"]
			var rv: Vector3 = pp["r"]
			if i == 0:
				pv = Vector3(-pv.x, pv.y, pv.z)
				rv = Vector3(rv.x, -rv.y, -rv.z)
			p = p.lerp(pv, fk)
			r = r.lerp(rv, fk)
			cur_p[i] = p
			cur_r[i] = r
			cur_f[i] = PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0])
			cur_j[i] = HandGrip.from_curl(cur_f[i])
			cur_ik[i] = lerpf(cur_ik[i], 0.0, k)
			cur_grip[i] = 0.0
			grip_key[i] = ""
			continue
		if mode == Mode.GUN and weapon_id != "":
			var wpse := _weapon_pose(i)
			p = wpse["p"]
			r = wpse["r"]
			f = wpse["f"]
			spread = float(wpse["s"])
			tj = wpse.get("j", PackedFloat32Array())
			tik = float(wpse.get("ik", 0.0))
			tg = String(wpse.get("g", ""))
		# Atmen, Gehen, Landen
		var breathe := sin(sway_t * HandsBalance.BREATHE_RATE + i * 1.3) * HandsBalance.BREATHE_AMP
		p.y += breathe + sin(bob * 2.0 + i * PI) * 0.012 * walk_amount
		p.x += sin(bob + i * PI) * 0.01 * walk_amount
		p.z += cos(bob * 2.0 + i * PI) * 0.01 * walk_amount
		if land_amount > 0.0:
			p.y -= HandsBalance.LAND_DIP * land_amount
			p.z += HandsBalance.LAND_DIP * 0.4 * land_amount
			r.x += HandsBalance.LAND_TILT * land_amount
		if mode != Mode.GUN or weapon_id == "":
			if wall_amount > 0.0:
				p.z += HandsBalance.WALL_PULL_BACK * wall_amount * 0.5
				p.y -= HandsBalance.WALL_DROP * wall_amount * 0.6
		cur_p[i] = cur_p[i].lerp(p, k)
		cur_r[i] = _lerp_rot(cur_r[i], r, k)
		var cf: PackedFloat32Array = cur_f[i]
		for fi in 5:
			cf[fi] = lerpf(cf[fi], f[fi], k)
		cur_f[i] = cf
		cur_spread[i] = lerpf(cur_spread[i], spread, k)
		grip_key[i] = tg
		cur_grip[i] = lerpf(cur_grip[i], 0.0 if tj.is_empty() else 1.0, k)
		if tj.is_empty():
			tj = HandGrip.from_curl(f, spread)
		var cj: PackedFloat32Array = cur_j[i]
		if cj.size() != tj.size():
			cj = tj.duplicate()
		for q in tj.size():
			cj[q] = lerpf(cj[q], tj[q], k)
		cur_j[i] = cj
		cur_ik[i] = lerpf(cur_ik[i], tik, k)


## Sicherung: Ist irgendein Zustand ungültig (NaN, unendlich), geht es mit der Ruhehaltung weiter statt mit unsichtbaren Händen
## (aus einem NaN rechnet jede Glättung wieder ein NaN, es käme nie zurück).
func _heal() -> void:
	var sane := is_finite(walk_amount) and is_finite(wall_amount) and is_finite(land_amount) and is_finite(_aim_cur) \
		and is_finite(recoil) and is_finite(recoil_dist) and is_finite(sway_t) and is_finite(bob)
	if not sane:
		walk_amount = 0.0
		wall_amount = 0.0
		land_amount = 0.0
		_aim_cur = 0.0
		recoil = 0.0
		recoil_dist = 0.05
		bob = 0.0
		if not is_finite(sway_t):
			sway_t = 0.0
	for i in 2:
		var cf: PackedFloat32Array = cur_f[i]
		var good: bool = (cur_p[i] as Vector3).is_finite() and (cur_r[i] as Vector3).is_finite() and is_finite(cur_spread[i])
		for fi in 5:
			good = good and is_finite(cf[fi])
		for v in (cur_j[i] as PackedFloat32Array):
			good = good and is_finite(v)
		good = good and is_finite(cur_ik[i]) and is_finite(cur_grip[i]) and (cur_j[i] as PackedFloat32Array).size() == HandGrip.SIZE
		if not good:
			var pose := _pose_for(i)
			cur_p[i] = pose["p"]
			cur_r[i] = pose["r"]
			cur_f[i] = pose["f"]
			cur_j[i] = HandGrip.from_curl(pose["f"])
			cur_ik[i] = 0.0
			cur_grip[i] = 0.0
			cur_spread[i] = 0.0


# --- Anwenden auf die Knoten ---

func _apply() -> void:
	# Stil mit Streckung: beim Zielen wandert die Anhebung so, dass die Mündung wieder genau auf Zielhöhe (`ads_y`) liegt
	var view := HandStyle.f("view")
	if view != 1.0:
		position.y = lerpf(HandStyle.f("lift"), float(_wp.get("ads_y", 0.0)) * (1.0 - view), _aim_cur)
	var trem := tremor_amount()
	for i in 2:
		var arm := arms[i]
		var jp := Vector3.ZERO
		var jr := Vector3.ZERO
		if trem > 0.0:
			var tt := sway_t * HandsBalance.TREMOR_RATE + float(i) * 2.1
			jp = Vector3(sin(tt) + 0.6 * sin(tt * 2.3), cos(tt * 1.17), sin(tt * 0.81)) * HandsBalance.TREMOR_AMP * trem
			jr = Vector3(cos(tt * 1.3), sin(tt * 0.9), sin(tt * 1.9)) * HandsBalance.TREMOR_ROT * trem
		arm.position = cur_p[i] + jp
		arm.basis = _arm_basis(cur_r[i] + jr).scaled(Vector3.ONE * HandsBalance.ARM_SCALE)     # `basis` setzt auch den Maßstab
		# Finger: Gelenkwinkel der Haltung; offene Finger sind nie ganz still, eine Hand am Griff hält still
		var a: PackedFloat32Array = (cur_j[i] as PackedFloat32Array).duplicate()
		for fi in 4:
			var open := clampf(1.0 - a[fi * 3] / HandsBalance.PROX_MAX, 0.0, 1.0) * (1.0 - cur_grip[i])
			var idle := sin(sway_t * 0.9 + float(i) * 1.7 + float(fi) * 0.8) * HandsBalance.IDLE_FINGER_MOTION * open
			a[fi * 3] += idle
			a[fi * 3 + 1] += idle * 0.6
		HandGrip.pose(skeletons[i], i, a)
		_solve_arm(i)
	_apply_weapon_pose()
	if prop_joint != null and prop_joint.visible and joint_glow != null:
		if _glow_mat == null:
			_glow_mat = StandardMaterial3D.new()
			_glow_mat.albedo_color = Color(1.0, 0.45, 0.12)
			_glow_mat.emission_enabled = true
			_glow_mat.emission = Color(1.0, 0.4, 0.1)
		if joint_glow.material_override != _glow_mat:
			joint_glow.material_override = _glow_mat       # auch nach `set_look` (die Arme wurden neu gebaut)
		_glow_mat.emission_energy_multiplier = 2.0 + sin(sway_t * 5.0) * 0.8


## Arm aus Schulter und Hand: Der Ellbogen hängt unten außen, der Unterarm zeigt von der Hand dorthin, und das Handgelenk
## knickt nur so weit, wie ein echtes kann (zur Seite weniger als auf und ab). Mit `cur_ik` 0 bleibt der Unterarm starr an der
## Hand wie früher (Ruhe, Fäuste), und der Oberarm zeigt in die feste Richtung `ELBOW_DIR`.
func _solve_arm(i: int) -> void:
	var sx := -1.0 if i == 0 else 1.0
	var hb := arms[i].basis.orthonormalized()
	var wrist := arms[i].position
	var dir := Vector3(0, 0, 1)
	var l2 := HandMesh.elbow_z()
	var sh := Vector3(HandsBalance.SHOULDER.x * sx, HandsBalance.SHOULDER.y, HandsBalance.SHOULDER.z)
	var sk: Skeleton3D = skeletons[i]
	var jointed := sk.get_bone_count() > HandMesh.BONE_FOREARM       # nur die Modell-Hand hat ein Handgelenk
	var k := cur_ik[i] if jointed else 0.0
	var long_right := i == 1 and mode == Mode.GUN and weapon_hold == "two_hand"      # Schusshand an einer langen Waffe
	if long_right:
		sh = sh.lerp(HandsBalance.SHOULDER_LONG, _aim_cur)
	if k > 0.001:
		var l1 := HandsBalance.UPPER_ARM
		var to := wrist - sh
		var d := to.length()
		var reach := (l1 + l2) * 0.97
		if d > reach:
			sh = wrist - to / d * reach          # weiter weg als der Arm lang ist: Die Schulter rückt nach (üblicher Kniff in Ego-Sicht)
			d = reach
		d = maxf(d, absf(l1 - l2) + 0.02)
		var n := (wrist - sh).normalized()
		var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var out := sqrt(maxf(l1 * l1 - along * along, 0.0))
		var pole := Vector3(HandsBalance.ELBOW_POLE.x * sx, HandsBalance.ELBOW_POLE.y, HandsBalance.ELBOW_POLE.z)
		if long_right:
			pole = HandsBalance.ELBOW_POLE_LONG
		var side := pole - n * pole.dot(n)
		side = side.normalized() if side.length() > 0.001 else Vector3.DOWN
		var elbow := sh + n * along + side * out
		var want := (hb.inverse() * (elbow - wrist)).normalized()
		wrist_want[i] = want
		var ang := Vector3(0, 0, 1).angle_to(want)
		if ang > 0.0001:
			var az := atan2(want.y, want.x)
			var limit := 1.0 / sqrt(pow(cos(az) / deg_to_rad(HandsBalance.WRIST_SIDE), 2.0) + pow(sin(az) / deg_to_rad(HandsBalance.WRIST_FLEX), 2.0))
			wrist_over[i] = maxf(rad_to_deg(ang - limit), 0.0)
			dir = Vector3(0, 0, 1).rotated(Vector3(0, 0, 1).cross(want).normalized(), minf(ang, limit) * k)
	else:
		wrist_over[i] = 0.0
	var q := Quaternion(Vector3(0, 0, 1), dir)
	fores[i].basis = Basis(q)
	if jointed:
		sk.set_bone_pose_rotation(HandMesh.BONE_FOREARM, q)
	# Oberarm: vom Ellbogen zur Schulter (gerechnet) bzw. im Kamerabild nach unten (starr), egal wie der Unterarm gedreht ist
	var fixed_dir := Vector3(HandsBalance.ELBOW_DIR.x * sx, HandsBalance.ELBOW_DIR.y, HandsBalance.ELBOW_DIR.z).normalized()
	var to_shoulder := sh - (wrist + hb * dir * l2)
	var up_dir := fixed_dir if to_shoulder.length() < 0.001 else fixed_dir.lerp(to_shoulder.normalized(), k).normalized()
	var local_dir := (hb * Basis(q)).inverse() * up_dir
	uppers[i].basis = Basis(Quaternion(Vector3(0, 0, 1), local_dir)) if local_dir.z > -0.999 else Basis(Vector3.RIGHT, PI)


## Waffe: Lage in der Hand und bewegliche Teile (Schlitten/Verschluss, Hammer, Trommel, Pumpe, Magazin).
func _apply_weapon_pose() -> void:
	if weapon_node == null or weapon_mount == null:
		return
	var xf := _mount_xf()
	weapon_mount.transform = xf
	weapon_node.visible = mode == Mode.GUN and (gun_drawn or _holstering)
	var back := float(_wp.get("slide_back", 0.0))
	var t := clampf(reload_progress, 0.0, 1.0) if reload_progress >= 0.0 else -1.0
	var kind := String(_wp.get("reload", ""))
	var slide_z := back * recoil
	var mag_y := 0.0
	var mag_on := true
	if t >= 0.0 and kind == "mag":
		if t >= 0.2 and t < 0.42:
			mag_y = -0.16 * smoothstep(0.2, 0.42, t)         # das alte Magazin fällt
			mag_on = t < 0.38
		elif t >= 0.42 and t < 0.55:
			mag_on = false
		elif t >= 0.55 and t < 0.8:
			mag_y = -0.16 * (1.0 - smoothstep(0.55, 0.8, t))  # das neue kommt von unten
		if t > 0.82 and t < 0.96:
			slide_z = maxf(slide_z, back * sin((t - 0.82) / 0.14 * PI))   # repetieren
	if _parts.has("Slide"):
		var sl := _parts["Slide"] as Node3D
		var rest: Vector3 = sl.get_meta("rest")
		sl.position = rest + Vector3(0, 0, slide_z)
	if _parts.has("Bolt") and weapon_id != "shotgun":
		var bo := _parts["Bolt"] as Node3D
		bo.position = (bo.get_meta("rest") as Vector3) + Vector3(0, 0, slide_z)
	if _parts.has("Mag"):
		var mg := _parts["Mag"] as Node3D
		mg.position = (mg.get_meta("rest") as Vector3) + Vector3(0, mag_y, 0)
		mg.visible = mag_on
	if _parts.has("Hammer"):
		var hm := _parts["Hammer"] as Node3D
		hm.rotation.x = deg_to_rad(-38.0) * (1.0 - clampf(recoil * 2.0, 0.0, 1.0))
	if _parts.has("Cylinder"):
		var cy := _parts["Cylinder"] as Node3D
		var open := 0.0
		if t >= 0.0 and kind == "cylinder":
			open = smoothstep(0.1, 0.24, t) * (1.0 - smoothstep(0.7, 0.84, t))
		cy.rotation.z = lerp_angle(cy.rotation.z, deg_to_rad(_cyl_angle), 0.45)
		cy.position.x = -0.038 * open
		cy.rotation.y = deg_to_rad(-34.0) * open
	if _parts.has("Pump"):
		var pu := _parts["Pump"] as Node3D
		var pz := 0.0
		if _rack_t >= 0.0:
			pz = back * sin(clampf(_rack_t, 0.0, 1.0) * PI)       # Pumpe zurück und wieder vor
		if t >= 0.82 and t < 0.97 and kind == "shells":
			pz = back * sin((t - 0.82) / 0.15 * PI)
		pu.position = (pu.get_meta("rest") as Vector3) + Vector3(0, 0, pz)
		if _parts.has("Bolt"):
			var b2 := _parts["Bolt"] as Node3D
			b2.position = (b2.get_meta("rest") as Vector3) + Vector3(0, 0, pz * 0.45)


## Prüfung für Skripte: Wie viele offene Stellen des Oberarms liegen im Bild (Endkappe oder Schnitt an der nahen Ebene der Kamera)?
## Soll in jeder Haltung 0 sein. `fov` senkrecht in Grad, `aspect` Breite zu Höhe, `near` wie die Kamera.
func visible_cuts(fov := 78.0, aspect := 21.0 / 9.0, near := 0.06) -> int:
	var cuts := 0
	var half_h := tan(deg_to_rad(fov) * 0.5)
	var fading: bool = HandsBalance.NEAR_FADE
	if fading:
		near = maxf(near, HandsBalance.FADE_NEAR)       # was näher liegt, ist ausgeblendet: dort bleibt nichts offen
	var inv := global_transform.affine_inverse()
	for i in 2:
		var xf: Transform3D = inv * uppers[i].global_transform
		var dir := xf.basis.z.normalized()
		var sc := xf.basis.z.length()
		var length := HandsBalance.UPPER_LEN * sc
		var origin := xf.origin
		# Endkappe: Mittelpunkt und Rand
		var end := origin + dir * length
		var side := dir.cross(Vector3.UP).normalized()
		var up_v := dir.cross(side).normalized()
		var r_end := HandsBalance.UPPER_END_R * sc
		var pts: Array[Vector3] = [end]
		for k in 8:
			var a := TAU * float(k) / 8.0
			pts.append(end + (side * cos(a) + up_v * sin(a)) * r_end)
		for pt in pts:
			if pt.z < -near and absf(pt.y) < -pt.z * half_h and absf(pt.x) < -pt.z * half_h * aspect:
				cuts += 1
				break
		# Schnitt an der nahen Ebene
		if not fading and absf(dir.z) > 0.001:
			var t := (-near - origin.z) / dir.z
			if t >= 0.0 and t <= length:
				var c := origin + dir * t
				var r := lerpf(HandsBalance.UPPER_START_R, HandsBalance.UPPER_END_R, t / length) * sc * 1.4
				if absf(c.y) - r < near * half_h and absf(c.x) - r < near * half_h * aspect:
					cuts += 1
	return cuts

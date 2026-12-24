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
## Kontaktbild eines Faustschlags, Stoßes oder Wurfs (`HandFight.STRIKES`): genau in dem Bild, in dem die Faust am Fadenkreuz steht.
## Wer den Treffer auswertet, tut es hier und meldet mit `strike_landed` zurück, dass getroffen wurde (Halt, Rückprall, Kamerastoß).
signal strike_contact(kind: String, side: int, power: float)

const PIN_ARC := 0.05                # so hoch schwingt die Hand auf dem Weg zur Kante (m)
enum Mode { REST, GUARD, BLOCK, HANDOVER, JOINT, GUN, PHONE, CARRY }

const GUARD_HOLD := 2.2        # so lange bleiben die Fäuste nach einem Schlag oben

const SPREAD_DIR := [1.0, 0.35, -0.35, -1.0]

var mode := Mode.REST
var taker: HandTake = null
var arms: Array[Node3D] = []           # 0 links, 1 rechts
var tubes: Array = [null, null]        # Skelett des biegsamen Oberarms je Hand
var upper_len: Array = [HandsBalance.UPPER_LEN, HandsBalance.UPPER_LEN]     # Länge des Oberarms je Hand (vor dem Maßstab)
var sleeves: Array = [null, null]      # Ärmel aus einem Stück (`HandSleeve`, echte Hände), sonst null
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
var punch_len := 0.4                  # Dauer des laufenden Schlags (s); `punch_t` läuft darin von 0 bis 1
var punch_kind := ""                 # Art aus `HandFight.STRIKES` ("" = nach der Seite: links Jab, rechts Cross)
var punch_power := 0.0               # Kraft eines schweren Schlags 0..1
var punch_depth := 0.0               # Tiefe des Trefferpunkts vor der Kamera (m), 0 = aus den Daten
var charge := 0.0                    # 0..1: wie weit die rechte Faust für einen schweren Schlag ausholt (`set_charge`)
var windup := 0.0                    # 0..1: wie weit der Schläger ausholt (`set_windup`, vom Arsenal beim Halten der Taste)
var cam_rot := Vector3.ZERO          # Kamerabewegung aus Schlag, Treffer, Ausweichen: Nicken, Gieren, Rollen (Grad), der Spieler legt sie auf
var cam_pos := Vector3.ZERO          # dazu Versatz der Kamera (m)
var guard_time := 0.0
var carry_mass := 0.4                 # Gewicht des getragenen Dings (kg), nur fürs Bild
var handover_left := 0.0
var joint_left := 0.0
var phone_left := 0.0
var phone_hold := false              # Handy bleibt oben, bis `stop_phone` kommt
var _handover_goods := true          # Übergabe mit Ware (true) oder Geld (false), für den Umbau der Arme
var _goods_sort := ""                 # Sorte im Tütchen (`set_goods`), `_goods_shown` = was gebaut ist
var _goods_shown := ""
var _pending: Array = []             # Waffe, die vor dem Einhängen verlangt wurde: [Kennung, Haltung], kommt in `_ready` in die Hand
var blocking := false
var sway_t := 0.0
var walk_amount := 0.0
var bob := 0.0
var prop_cash: Node3D
var prop_goods: Node3D
var prop_joint: Node3D
var prop_lighter: Node3D             # Feuerzeug in der linken Hand (Auftrag 66)
var joint_body: Node3D               # Papier und Glut: Ursprung am Mundstück, wird beim Rauchen kürzer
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
var muzzle_flash: MuzzleFx          # Mündungsfeuer an der Mündung der Waffe
var shells_live := 0
signal shell_landed(pos: Vector3, red: bool)      # eine Hülse schlägt auf dem Boden auf (Ton in `Armory`)

var _wp: Dictionary = {}            # Daten der Waffe aus `HandsBalance.WEAPONS`
var _parts: Dictionary = {}         # bewegliche Teile des Modells: Slide, Hammer, Cylinder, Pump, Bolt, Mag
var _marks: Dictionary = {}         # Marker: Muzzle, Grip, Support, EjectPort (im Waffen-Raum, als Vektoren)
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
var _shell_floor: Array[float] = []
var _shell_hops: Array[int] = []
var _shell_age: Array[float] = []
var _shell_next := 0
var _glow_mat: StandardMaterial3D
var _light: OmniLight3D
var _skin_material: ShaderMaterial
var _was_floor := true
var _fall_speed := 0.0
var _player_body: Node

# Tragen (Auftrag 56): Etwas liegt in einer Hand (klein, hängt an der Hand) oder in beiden (groß, die Hände folgen dem Ding)
var carry_key := ""                  # "" = nichts, sonst die Art des Dings
var carry_two := false
var carry_node: Node3D               # Bild des Dings (Kind der rechten Hand bzw. der Hände)
var carry_grab := 0.0                # 0..1: wie weit die Hände am Ding sind (beim Hochheben)
var carry_charge := 0.0              # 0..1: Ausholen zum Wurf
var pins: Array = [null, null]       # Hände, die an einem Ort der Welt liegen (Klettern): {pose, w, from, out}, siehe `pin`
var carry_frame := Callable()        # beidhändig: `() -> Transform3D`, Lage des Dings in der Welt
var _carry_raw: Array = []
static var _real_grips: Dictionary = {}
var _carry_grips: Dictionary = {}    # Griffe des Getragenen (wie `HandsBalance.GRIPS`, unter eigenen Schlüsseln)
var _carry_from: Array = [{}, {}]    # Haltung beider Hände beim Zugreifen
var _carry_xf := Transform3D.IDENTITY   # Lage des Dings im Raum der Hände
var _fist_node: Node3D               # Schlagring an der rechten Faust
var fist_id := ""

# Faustkampf und Trägheit (Auftrag 56): Zustände von Schlag, Halt, Rückprall, Kamera und Nachlaufen beim Umsehen
var cur_e: Array = [Vector3(-0.3, -0.5, 0.0), Vector3(0.3, -0.5, 0.0)]     # Ellbogen je Hand (Raum der Hände), aus der Haltung
var cur_el: Array = [0.0, 0.0]       # Anteil 0..1, mit dem der Ellbogen aus der Haltung kommt (sonst gerechnet)
var cur_s: Array = [1.0, 1.0]        # Größe je Hand
var cur_sh: Array = [HandsBalance.SHOULDER * Vector3(-1, 1, 1), HandsBalance.SHOULDER]     # Schulter je Hand (Raum der Hände): dreht sich im Schlag mit dem Körper vor
var variation := true                # kleine Abweichung je Schlag (Prüf- und Bildskripte schalten sie ab)
var _vary := HandFight.vary()
var _vary_rng := RandomNumberGenerator.new()
var _strike_on := false              # Schlag läuft und ist erfasst (`_strike_from` gilt)
var _strike_from: Array = [{}, {}]   # Lage beider Hände am Beginn des Schlags: Der Weg beginnt dort, nicht mit einem Sprung
var _strike_sent := false
var _strike_landed := false
var _stop_left := 0.0                # Halt beim Treffer (s)
var _shock := Vector3.ZERO           # Rückprall der Faust bzw. des Schlägers im Kamerabild (m)
var _shock_v := Vector3.ZERO
var _cam_v := Vector3.ZERO
var _cam_shock := Vector3.ZERO
var _cam_shock_v := Vector3.ZERO
var stab := HandStab.new(self)       # Auftrag 66: Stechen und Werfen mit dem Messer
var smoke := HandSmoke.new(self)     # Auftrag 66: Joint oder Kippe rauchen
var _cam_follow := Vector3.ZERO
var _cam_p := Vector3.ZERO
var _cam_pv := Vector3.ZERO
var _lean := 0.0                     # Ausweichschritt: Seite (−1 links, 1 rechts), solange `_lean_left` läuft
var _lean_left := 0.0
var _charge_cur := 0.0
var _windup_cur := 0.0
var _block_push := 0.0               # abgefangener Schlag: die Deckung gibt nach
var _swing_from := Transform3D.IDENTITY
var _swing_landed := false
var _swing_emit := false
var _look_prev := Basis.IDENTITY
var _look_seen := false
var free_view := false               # Bildskripte stellen Maßstab und Drehung der Hände selbst ein (dann kein Nachlaufen)
var sway_rot := Vector3.ZERO         # Nachlaufen der Hände beim Umsehen (Grad)
var _sway_v := Vector3.ZERO
## Griffe einer Waffe in `HandsBalance.WEAPONS`: Schlüssel, Hand
const GRIP_KEYS := [["r", 1], ["r_stab", 1], ["l", 0], ["l_reload", 0], ["l_mag", 0], ["l_rack", 0], ["l_open", 0], ["l_eject", 0], ["l_load", 0], ["l_shell", 0]]
const CYL_HOME := Vector3(0, 0.0725, -0.07)      # Trommel im Rahmen (Raum der Waffe)
const GRAB_SEEN := 0.45              # Anteil des Griffs in die Tasche, ab dem das neue Ding in der Hand zu sehen ist
var motion: HandMotion               # neue Bewegung (Auftrag 59, `--anim=neu`), null = wie bisher
var box: HandBox                     # Schläge aus Aufnahmen (Auftrag 67, `--schlag=neu`), null = Gelenkkette
var free_p: Array = [Vector3.ZERO, Vector3.ZERO]      # was Schritte und Atem gerade auf die leere Hand legen (Prüfskripte)
var _look_rate := Vector2.ZERO       # Drehrate der Kamera (rad/s: Nicken, Gieren)


func _ready() -> void:
	add_to_group(ItemLook.GROUP)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			stop_smoke())                  # Auto, Bahnsitz …: Hände weg, Joint weg
	_rng.seed = HandsBalance.SHELL_SEED
	_vary_rng.randomize()                  # nur Bild: kein Schlag gleicht dem letzten
	HandStyle.from_args()
	if HandMotion.enabled():
		motion = HandMotion.new(self)
	HandFight.neu = motion != null
	set_boxing(HandBox.enabled())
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
		_snap(i, _pose_for(i))
	_apply()
	if HandsBalance.WARM_GRIPS:
		warm_grips()
	if not _pending.is_empty():
		var want: Array = _pending
		_pending = []
		set_weapon(String(want[0]), String(want[1]))       # z. B. beim Laden eines Spielstands, bevor der Spieler im Baum steht


## Schläge aus Aufnahmen an oder aus (Pausenmenü, Filme, Prüfungen).
func set_boxing(yes: bool) -> void:
	box = HandBox.new(self) if yes and motion != null else null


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
		var wp: Dictionary = HandsBalance.weapon(String(id))
		var open := false
		for hand_key in GRIP_KEYS:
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
		for hand_key in GRIP_KEYS:
			if wp.has(hand_key[0]):
				_grip_of(String(wp[hand_key[0]]), int(hand_key[1]))
		weapon_node = null
		node.free()
	_wp = keep_wp
	_marks = keep_marks
	for key in prop_shapes.keys():
		_grip_of(String(key), int(grip_data(String(key)).get("hand", 1)))
	GripStore.save()


## Baut beide Arme neu (beim Start und wenn sich der Look ändert); eine gezogene Waffe bleibt in der Hand.
## Schalter „Neue Gegenstände“ (Auftrag 58): Hände samt Waffe, Handy und Tütchen neu bauen. Die Grafikstufe regelt der Shader selbst.
func item_look_changed(rebuild: bool) -> void:
	if rebuild or weapon_id == "broken_bottle":          # ihr Glas hängt an der Grafikstufe
		for mi in _shell_nodes:
			_shell_look(mi)
		_build_all()


func _build_all() -> void:
	var keep := weapon_id
	var keep_fist := fist_id
	if carry_node != null and is_instance_valid(carry_node) and carry_node.get_parent() != self and carry_node.get_parent() != null:
		carry_node.get_parent().remove_child(carry_node)       # das Ding in der Hand überlebt den Umbau
	_fist_node = null
	for a in arms:
		a.queue_free()
		remove_child(a)
	arms.clear()
	uppers.clear()
	fores.clear()
	skeletons = [null, null]
	for sl: HandSleeve in sleeves:
		if sl != null:
			sl.node.free()
	sleeves = [null, null]
	weapon_node = null
	weapon_mount = null
	muzzle_flash = null
	_parts.clear()
	_skin_material = null
	var sleeve_mesh: ArrayMesh = null
	var kind := String(look.get("sleeve_kind", "jacket"))
	if kind != "tee" and not HandStyle.flag("real"):
		var roll := clampf(float(look.get("sleeve_roll", 0.0)), 0.0, 1.0)
		sleeve_mesh = HandMesh.sleeve(kind, look["sleeve"], look["cuff"], 0.04 + roll * 0.2)
	for side in 2:
		var arm := _build_arm(side, sleeve_mesh)
		add_child(arm)
		arms.append(arm)
	if HandStyle.flag("real"):
		var tee := kind == "tee"
		var from := 0.23 if tee else 0.04 + clampf(float(look.get("sleeve_roll", 0.0)), 0.0, 1.0) * 0.12
		var whole := HandSleeve.build(kind, from)
		for side in 2:
			var ms: Array[ShaderMaterial] = []
			if tee:
				var bare := ShaderMaterial.new()
				bare.shader = Mats.shader("hand_oberarm")
				bare.set_shader_parameter("falten", 0.12)
				bare.set_shader_parameter("ton", _skin_mat().get_shader_parameter("ton"))
				bare.set_shader_parameter("lift", HandsBalance.HAND_LIFT * 0.6)
				bare.set_shader_parameter("direct_cap", HandsBalance.HAND_SUN_CAP)
				bare.set_shader_parameter("fade_near", 0.062)
				ms.append(bare)
			var m := _cloth_mat()
			m.shader = Mats.shader("hand_aermel")
			m.set_shader_parameter("fade_near", 0.062)           # ohne offenes Ende muss nichts ausdünnen, nur der Schnitt an der Kamera
			m.set_shader_parameter("fade_far", 0.075)
			m.set_shader_parameter("stoff", look["sleeve"])
			m.set_shader_parameter("bund", look["sleeve"] if tee else look["cuff"])
			ms.append(m)
			sleeves[side] = HandSleeve.new(side, self, whole, ms, from)
			uppers[side].visible = false
	# was die Hand gerade hielt (Handy, Joint, Ware, Geld), bleibt auch nach dem Umbau da
	if prop_phone != null:
		prop_phone.visible = mode == Mode.PHONE
	if prop_joint != null:
		prop_joint.visible = mode == Mode.JOINT
	if prop_goods != null:
		prop_goods.visible = mode == Mode.HANDOVER and _handover_goods
	if prop_cash != null:
		prop_cash.visible = mode == Mode.HANDOVER and not _handover_goods
	if carry_key != "":
		prop_shapes[_carry_grip_key(1)] = _carry_raw
		if not carry_two:
			arms[1].add_child(carry_node)
	if keep_fist != "":
		_set_fist(keep_fist)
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


## Beim Rauchen ist die Hand am Mund: Dort soll sie zu sehen sein und nicht ausdünnen (nur Haut, der Ärmel bleibt beim Alten).
func show_close(on: bool) -> void:
	if _skin_material != null and HandsBalance.NEAR_FADE:
		_skin_material.set_shader_parameter("fade_near", 0.06 if on else HandsBalance.FADE_NEAR)
		_skin_material.set_shader_parameter("fade_far", 0.066 if on else HandsBalance.FADE_FAR)


func _skin_mat() -> ShaderMaterial:
	if _skin_material == null:
		var m := ShaderMaterial.new()
		var skin: Color = look["skin"]
		if HandStyle.flag("real"):
			m.shader = Mats.shader("hand_echt")
			for t: String in {"farbe": 0, "normalen": 0, "orm": 0}:
				m.set_shader_parameter(t, load("res://assets/hands/haut_%s.webp" % ("normal" if t == "normalen" else t)))
			var a := skin.srgb_to_linear()
			var b := HandsBalance.REAL_SKIN.srgb_to_linear()
			m.set_shader_parameter("ton", Vector3(a.r / b.r, a.g / b.g, a.b / b.b))
			m.set_shader_parameter("lift", HandsBalance.HAND_LIFT * 0.6)
			m.set_shader_parameter("direct_cap", HandsBalance.HAND_SUN_CAP)
			_fade(m)
			_skin_material = m
			return m
		m.shader = Mats.shader("hand_skin")
		m.set_shader_parameter("albedo", skin)
		m.set_shader_parameter("nail", skin.lerp(Color(0.97, 0.76, 0.74), 0.55))
		m.set_shader_parameter("lift", HandsBalance.HAND_LIFT)
		m.set_shader_parameter("direct_cap", HandsBalance.HAND_SUN_CAP)
		m.set_shader_parameter("flat_shade", 1.0 if HandStyle.flag("flat") else 0.0)
		m.set_shader_parameter("toon", HandStyle.f("toon"))
		m.set_shader_parameter("gloss", HandStyle.f("gloss"))
		m.set_shader_parameter("facet", (1.0 if HandStyle.flag("flat") else 0.35) if HandStyle.flag("asset") else 0.0)
		_fade(m)
		_skin_material = m
	return _skin_material


func _cloth_mat(col := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Mats.shader("hand_stoff" if HandStyle.flag("real") else "hand")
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
	var thick := HandStyle.f("arm")
	var round_segs := 8 if HandStyle.flag("flat") else 14
	var bare := String(look.get("sleeve_kind", "jacket")) == "tee" and HandStyle.flag("asset")       # nackter Arm: gleiche Haut wie die Hand
	var upper_mat: Material = skin if bare else _cloth_mat(up_col)
	# Biegsamer Schlauch: ein Knochen je Ring, `_bend_upper` legt ihn als Bogen vom Ellbogen zur Schulter
	var tube := Skeleton3D.new()
	tube.name = "Tube"
	upper.add_child(tube)
	for ring_i in HandsBalance.UPPER_RINGS.size():
		var bone := tube.add_bone("R%d" % ring_i)
		tube.set_bone_rest(bone, Transform3D(Basis.IDENTITY, Vector3(0, 0, float(HandsBalance.UPPER_RINGS[ring_i]) * HandsBalance.UPPER_LEN)))
	var upper_mi := _mi(tube, _tube_mesh(thick, round_segs), upper_mat, "UpperMesh")
	upper_mi.skeleton = NodePath("..")
	upper_mi.skin = tube.create_skin_from_rest_transforms()
	upper_mi.custom_aabb = AABB(Vector3(-1.2, -1.2, -1.2), Vector3(2.4, 2.4, 2.4))
	tubes[side] = tube
	# Ellbogen: eine Kugel verdeckt den Übergang vom Unterarm zum dickeren Oberarm
	var sphere := SphereMesh.new()
	sphere.radius = HandsBalance.UPPER_START_R * thick + 0.003
	sphere.height = (HandsBalance.UPPER_START_R * thick + 0.003) * 2.0
	sphere.radial_segments = round_segs
	sphere.rings = 4 if HandStyle.flag("flat") else 8
	_mi(upper, sphere, upper_mat, "Elbow")
	uppers.append(upper)
	_bend_upper(side, Vector3(0, 0, 1), HandsBalance.UPPER_LEN, 0.0)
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
	if side == 1 and bool(look.get("bracelet", true)) and HandsBalance.SHOW_BRACELET and not HandStyle.flag("tailored"):
		_mi(fore, HandMesh.bracelet(Color(0.55, 0.12, 0.1, ModelKit.POLY), Color(0.88, 0.84, 0.7, ModelKit.POLY)), _gun_mat(), "Bracelet")
	if side == 1:
		# Requisiten der rechten Hand: Geldscheine, Tütchen, Joint, Handy; dazu der Halter für die Waffe. Jedes Requisit liegt so in
		# der Hand, wie sein Griff es sagt (`HandsBalance.GRIPS`), und merkt sich seine Formen für den Griff-Rechner.
		# Geldscheine: gefaltetes Bündel, hochkant (X quer, Y hoch, Z dick), eine Banderole
		prop_cash = _prop("cash")
		_box(prop_cash, Vector3(0.066, 0.124, 0.011), Vector3.ZERO, Color(0.42, 0.55, 0.38))
		_box(prop_cash, Vector3(0.068, 0.022, 0.0125), Vector3(0, 0.012, 0), Color(0.82, 0.78, 0.6))
		_box(prop_cash, Vector3(0.062, 0.12, 0.0035), Vector3(0.004, 0.004, 0.0072), Color(0.5, 0.63, 0.45))
		if ItemLook.on:                              # Auftrag 58: ein Bündel mit Banderole statt der drei Quader
			for c in prop_cash.get_children():
				c.free()
			ItemLook.dress(_mi(prop_cash, null, null, "Buendel"), "geldhand", true)
		prop_shapes["cash"] = [{"k": "box", "xf": Transform3D.IDENTITY, "h": Vector3(0.033, 0.062, 0.0056)}]
		arm.add_child(prop_cash)
		# Tütchen: kleiner Beutel mit Ware, oben der Verschluss
		prop_goods = _prop("goods")
		_goods_shown = ""
		set_goods(_goods_sort)
		prop_shapes["goods"] = [{"k": "box", "xf": Transform3D.IDENTITY, "h": Vector3(0.029, 0.035, 0.0105)}]
		arm.add_child(prop_goods)
		# Joint: Länge entlang Z, das Mundstück bei +Z, die Glut bei −Z
		prop_joint = _prop("joint")
		joint_body = Node3D.new()
		joint_body.position.z = HandSmoke.HALF
		prop_joint.add_child(joint_body)
		var paper := _cyl(joint_body, 0.0052, 0.0072, 0.092, Vector3(0, 0, -HandSmoke.HALF), Color(0.92, 0.9, 0.84), 6)
		if ItemLook.on:
			paper.rotation = Vector3.ZERO
			ItemLook.dress(paper, "joint", true)
			var pm := (paper.material_override as ShaderMaterial).duplicate() as ShaderMaterial      # so nah am Auge wäre das helle Papier überstrahlt
			pm.set_shader_parameter("lift", 0.03)
			pm.set_shader_parameter("daempfen", 0.34)
			paper.material_override = pm
		joint_glow = _cyl(joint_body, 0.0076, 0.0076, 0.012, Vector3(0, 0, -0.05 - HandSmoke.HALF), Color(1.0, 0.5, 0.15), 6)
		if ItemLook.on:                              # Glut an der Spitze statt eines Rings davor
			joint_glow.position.z = -0.0425 - HandSmoke.HALF
			joint_glow.scale = Vector3(1.03, 1.0, 1.03)
		prop_shapes["joint"] = [{"k": "rod", "a": Vector3(0, 0, -0.054), "b": Vector3(0, 0, 0.046), "ra": 0.0072, "rb": 0.0052}]
		arm.add_child(prop_joint)
		if HandsBalance.SHOW_PHONE:
			prop_phone = _build_phone()
			arm.add_child(prop_phone)
		weapon_mount = Node3D.new()
		weapon_mount.name = "WeaponMount"
		arm.add_child(weapon_mount)
	else:
		prop_shapes.clear()                      # die Linke wird zuerst gebaut
		prop_lighter = _build_lighter()
		arm.add_child(prop_lighter)
	return arm


## Feuerzeug (Auftrag 66): Körper, Metallkappe, Rad und Drücker; oben ist +Y, dort steht die Flamme.
func _build_lighter() -> Node3D:
	var n := _prop("lighter")
	_box(n, Vector3(0.023, 0.058, 0.011), Vector3.ZERO, Color(0.12, 0.42, 0.43))
	_box(n, Vector3(0.021, 0.011, 0.0112), Vector3(0, 0.0345, 0), Color(0.72, 0.72, 0.74))
	var wheel := _cyl(n, 0.0042, 0.0042, 0.007, Vector3(0.0, 0.0405, 0.003), Color(0.34, 0.34, 0.36), 8)
	wheel.rotation = Vector3(0, 0, PI * 0.5)
	_box(n, Vector3(0.009, 0.004, 0.0085), Vector3(-0.0085, 0.0395, 0.001), Color(0.75, 0.2, 0.13))
	prop_shapes["lighter"] = [{"k": "box", "xf": Transform3D(Basis.IDENTITY, Vector3(0, 0.004, 0)), "h": Vector3(0.0115, 0.034, 0.0056)}]
	return n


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
	ItemLook.dress_phone(root, HandsBalance.PHONE_GLOW)      # Auftrag 58
	return root


## Welche Sorte im Tütchen steckt (Kennung aus `Sorts`, "" = die übliche). Das Bild wird nur bei einem Wechsel neu gebaut.
func set_goods(sort: String) -> void:
	_goods_sort = sort if Sorts.has(sort) else Sorts.BASE
	if prop_goods == null or _goods_shown == _goods_sort:
		return
	_goods_shown = _goods_sort
	for c in prop_goods.get_children():
		prop_goods.remove_child(c)
		c.queue_free()
	if ItemLook.on:
		ItemLook.build_bag(prop_goods, _goods_sort, Sorts.color(_goods_sort))
		return
	_box(prop_goods, Vector3(0.058, 0.07, 0.02), Vector3.ZERO, Color(0.86, 0.88, 0.82))
	_box(prop_goods, Vector3(0.046, 0.046, 0.0215), Vector3(0, -0.008, 0), Color(0.42, 0.62, 0.28))
	_box(prop_goods, Vector3(0.06, 0.008, 0.008), Vector3(0, 0.037, 0), Color(0.7, 0.74, 0.7))


static func _screen_texture() -> ImageTexture:
	var w := 24
	var h := 48
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var t := float(y) / float(h - 1)
		var base := Color(0.07, 0.36, 0.35).lerp(Color(0.03, 0.08, 0.09), t)
		for x in w:
			img.set_pixel(x, y, base)
	for bar in [[6, 14, 0.9], [10, 20, 0.6], [14, 17, 0.6], [30, 20, 0.35], [34, 14, 0.35], [38, 20, 0.35]]:
		for y in range(int(bar[0]), int(bar[0]) + 2):
			for x in range(2, 2 + int(bar[1])):
				img.set_pixel(x, y, Color(0.9, 0.78, 0.6) * float(bar[2]))
	return ImageTexture.create_from_image(img)


# --- Haltungen ---

## Ort im Kamerabild (m) → Raum der Hände (ihre Streckung und Anhebung herausgerechnet).
static func from_cam(v: Vector3) -> Vector3:
	var view := HandStyle.f("view")
	return Vector3(v.x / view, (v.y - HandStyle.f("lift")) / view, v.z)


## Faustfront im Raum der Hand: Mitte der Knöchel bei geballter Faust (dort trifft der Schlag auf).
static func knuckle() -> Vector3:
	return Vector3(0.0, -0.012, HandMesh.finger_origin(1, 1.0).z - 0.012)


## Haltung aus `HandFight` (aufgelöst, im Kamerabild) → Pose für `_blend`: Handgelenk, Winkel, Finger, Ellbogen, Größe.
func _fist_pose(res: Dictionary) -> Dictionary:
	var b := Basis(res["q"] as Quaternion)
	var sc := float(res["s"])
	var c := clampf(float(res["c"]), 0.0, 1.0)
	var f := PackedFloat32Array([c, c, c, c, c])
	var out := {"p": from_cam(res["k"]) - b * knuckle() * sc, "r": _euler_deg(b), "f": f, "s": 0.0, "j": HandGrip.from_curl(f), "ik": 1.0, "e": from_cam(res["e"]), "el": 1.0, "sc": sc, "fist": true}
	if res.has("sh"):
		out["sh"] = res["sh"]
	return out


## Schulter in Ruhe (Raum der Hände), links gespiegelt.
static func rest_shoulder(i: int) -> Vector3:
	return HandsBalance.SHOULDER * Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)


## Haltung beider Hände ohne Waffe (`i` 0 links, 1 rechts): Ruhe, Laufen, Deckung, Block, Ausholen, Requisiten.
func _pose_for(i: int) -> Dictionary:
	var right := i == 1
	var item := ""
	match mode:
		Mode.HANDOVER:
			item = ("goods" if _handover_goods else "cash") if right else ""
		Mode.JOINT:
			item = "joint" if right else ""
		Mode.PHONE:
			item = "phone" if right else ""
	if mode == Mode.CARRY:
		return _carry_pose(i)
	if item != "":
		# etwas in der Hand: vom Gegenstand aus gedacht (er liegt richtig im Bild), die Hand ergibt sich aus dem Griff
		var ps: Dictionary = HandsBalance.PROPS[item]
		# Ausrichtung als Winkel `a` oder als Richtungen: `d` = wohin die Y-Achse des Gegenstands zeigt, `e` = wohin seine −Z-Achse
		var pb := _melee_basis(ps["d"], ps["e"]) if ps.has("d") else _angles_basis(ps["a"])
		var h := Transform3D(pb, from_cam(ps["p"])) * _hand_in_item(item, 1.0)
		return {"p": h.origin, "r": _euler_deg(h.basis), "f": PackedFloat32Array([0.5, 0.5, 0.5, 0.5, 0.5]), "s": 0.0, "j": _grip_of(item, 1), "ik": 1.0, "g": item}
	return _fist_pose(_stance(i))


## Haltung der leeren Hand im Kamerabild.
func _stance(i: int, as_mode := -1) -> Dictionary:
	var m := mode if as_mode < 0 else as_mode
	if m == Mode.BLOCK:
		var bl := HandFight.resolve(HandFight.BLOCK, i)
		bl["k"] = (bl["k"] as Vector3) + Vector3(0.0, -0.02, 0.06) * _block_push
		return bl
	if m == Mode.GUARD:
		var g := HandFight.resolve(HandFight.GUARD, i)
		var k: Vector3 = g["k"]
		# Deckung federt im Stand: beide Fäuste kreisen klein und versetzt, wie bei jemandem, der auf den Ballen steht
		var ph := sway_t * HandsBalance.GUARD_BOUNCE_RATE
		k += Vector3(sin(ph + i * 0.7) * 0.4, sin(ph * 2.0 + i * 1.1), 0.0) * HandsBalance.GUARD_BOUNCE if motion == null else motion.guard_offset(i)
		if motion != null and punch_t >= 0.0 and _strike_on and i != punch_side:
			# Gegenzug: Beim Ausholen kommt die andere Faust vor, mit dem Schlag reißt der Körper sie zurück (und aus dem Weg der Schlagfaust)
			var turn := HandFight.body(punch_kind, punch_t * HandFight.length(punch_kind, false), _strike_landed)
			k += Vector3(0.09 if i == 1 else -0.09, -0.05, 0.13) * minf(turn, 1.0) if turn > 0.0 else Vector3(-0.01 if i == 1 else 0.01, 0.0, 0.07) * turn
		if punch_t >= 0.0 and i != punch_side:
			k += HandFight.COVER * Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)      # die andere Faust bleibt am Kinn
		g["k"] = k
		if _charge_cur > 0.0:
			if i == 1:
				var cw := smoothstep(0.0, 1.0, _charge_cur)
				var ch := HandFight.arm(HandFight.CHARGE)
				g = HandFight.mix(g, ch, cw)
				g["sh"] = rest_shoulder(1).lerp(ch["sh"], cw)
				# Spannung: bei voller Kraft zittert die Faust
				g["k"] = (g["k"] as Vector3) + Vector3(sin(sway_t * 47.0), cos(sway_t * 39.0), 0.0) * 0.0022 * _charge_cur
			else:
				g["k"] = (g["k"] as Vector3) + Vector3(0.03, 0.02, -0.05) * _charge_cur
		return g
	var out := HandFight.resolve(HandFight.REST, i)
	var run := smoothstep(HandsBalance.RUN_FROM, 1.0, walk_amount)
	if run > 0.0 and m == Mode.REST:
		# Rennen: Die Arme pumpen gegengleich, die Fäuste kommen im Takt der Schritte von unten ins Bild
		out = HandFight.mix(out, HandFight.resolve(HandFight.RUN, i), run)
		var sw := sin(bob + i * PI)
		out["k"] = (out["k"] as Vector3) + Vector3((0.05 if i == 0 else -0.05) * maxf(sw, 0.0), HandsBalance.RUN_PUMP * sw, -HandsBalance.RUN_PUMP * 0.8 * sw) * run
	return out


# --- Griffe ---

## Angaben eines Griffs: aus den Daten oder vom Ding, das gerade getragen wird.
func grip_data(key: String) -> Dictionary:
	if _carry_grips.has(key):
		return _carry_grips[key]
	if HandStyle.flag("real") and (HandsBalance.REAL_GRIPS as Dictionary).has(key):
		if not _real_grips.has(key):
			var g: Dictionary = ((HandsBalance.GRIPS as Dictionary).get(key, {}) as Dictionary).duplicate(true)
			var own: Dictionary = (HandsBalance.REAL_GRIPS as Dictionary)[key]
			if own.has("pose"):
				for k in ["axis", "side", "psi", "lean", "ix", "iy", "mark", "fingers", "thumb"]:      # fertige Haltung aus `tools/fit_grips.py`: gilt ganz
					g.erase(k)
			g.merge(own, true)
			g["real"] = true                    # Punkte stehen schon in den Maßen der echten Hand
			_real_grips[key] = g
		return _real_grips[key]
	return (HandsBalance.GRIPS as Dictionary).get(key, {})


## Der Punkt der Hand, der am Gegenstand liegt (im Stil `echt` umgerechnet oder eigens angegeben).
func _palm_of(g: Dictionary) -> Vector3:
	if HandStyle.flag("real") and g.has("real_palm"):
		return g["real_palm"]
	return g["palm"] if g.has("real") else HandsBalance.real_palm(g["palm"])


## Lage der Hand im Raum des Gegenstands (in echten Metern, `s` ist der Maßstab des Gegenstands): Achsen der Hand `x` und `z`,
## der Punkt `palm` der Hand liegt auf `at` (siehe `HandsBalance.GRIPS`). `extra` verschiebt den Griffpunkt (bewegliche Teile).
func _hand_in_item(key: String, s: float, extra := Vector3.ZERO) -> Transform3D:
	var g: Dictionary = grip_data(key)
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
	return Transform3D(b, (at + extra) * s - b * _palm_of(g))


## Die Gelenkwinkel eines Griffs (einmal gerechnet, dann gemerkt): Die Finger schließen sich um die Formen des Gegenstands.
func _grip_of(key: String, side: int) -> PackedFloat32Array:
	var ck := "%s:%d:%s" % [key, side, HandStyle.id]
	if _grip_cache.has(ck):
		return _grip_cache[ck]
	var g: Dictionary = grip_data(key)
	var open := HandGrip.from_curl(PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0]))
	var out := open
	if g.has("pose"):
		out = PackedFloat32Array(g["pose"] as Array)
	elif g.has("curl"):
		out = HandGrip.from_curl(PackedFloat32Array(g["curl"] as Array))
	elif not g.is_empty() and skeletons[side] != null:
		var shapes := grip_shapes(key, side)
		var spec := _grip_spec(key, g, side)
		var sk: Skeleton3D = skeletons[side]
		var stored_key := GripStore.key_of(sk, side, shapes, spec)      # Auftrag 56: Ergebnis vom letzten Programmlauf
		var stored := GripStore.find(stored_key)
		if stored.is_empty():
			out = HandGrip.solve(sk, side, shapes, spec, open)
			_grip_miss[ck] = HandGrip.last_miss.duplicate()
			GripStore.put(stored_key, out, _grip_miss[ck])
		else:
			out = stored["pose"]
			_grip_miss[ck] = stored["miss"]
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
		if not g.has("real"):
			th = HandsBalance.real_palm(th)
		(spec["thumb"] as Dictionary)["tip"] = Vector3(th.x * (-1.0 if side == 0 else 1.0), th.y, th.z)
	return spec


## Messwerte der Griffe, die die Hände gerade haben (für Prüfung und Bildskript): je Hand der Schlüssel, wie viele der fünf
## Kuppen anliegen, wie tief Haut im Gegenstand steckt (mm) und an welchem Knochen. Misst die Haltung, die auf dem Skelett liegt.
func grip_report() -> Array:
	var out: Array = []
	for i in 2:
		var key := grip_key[i]
		if key == "" or grip_data(key).has("curl"):
			continue
		var shapes := grip_shapes(key, i)
		HandGrip.pose(skeletons[i], i, _grip_of(key, i))
		var mesh := (skeletons[i].get_node("Hand") as MeshInstance3D).mesh as ArrayMesh
		var deep := HandGrip.deepest(skeletons[i], mesh, shapes)
		out.append({"hand": i, "key": key, "touching": HandGrip.touching(skeletons[i], shapes), "depth_mm": float(deep["depth"]) * 1000.0, "bone": int(deep["bone"]), "angles": _grip_of(key, i),
			"miss": _grip_miss.get("%s:%d:%s" % [key, i, HandStyle.id], PackedFloat32Array()) if not grip_data(key).has("pose") else _index_miss(key, i)})
	return out


## Fertige Haltung (`pose`): Wie weit liegt die Haut des Zeigefingers vom Abzug weg? (−1: kein Ziel für diesen Finger)
func _index_miss(key: String, side: int) -> PackedFloat32Array:
	var out := PackedFloat32Array([-1.0, -1.0, -1.0, -1.0, -1.0])
	var goals: Array = ((HandsBalance.GRIPS as Dictionary).get(key, {}) as Dictionary).get("fingers", [])
	if goals.is_empty() or not (goals[0] as Dictionary).has("tip") or side == 0:
		return out
	var s := float(_wp.get("scale", 1.0))
	var goal := _hand_in_item(key, s).affine_inverse() * (((goals[0] as Dictionary)["tip"] as Vector3) * s)
	var pts := HandGrip.chain_points(skeletons[side], 0)
	var near := Geometry3D.get_closest_point_to_segment(goal, pts[2], pts[3])
	out[0] = maxf(near.distance_to(goal) - float(HandMesh.asset_radii(0)[2]), 0.0)
	return out


## Formen des gegriffenen Gegenstands im Raum der Hand `side` (für den Griff-Rechner und die Prüfung).
func grip_shapes(key: String, side: int) -> Array:
	var g: Dictionary = grip_data(key)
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
			var radii: Array = HandGrip.FINGER_R[c] if HandMesh.asset_radii(c).is_empty() else HandMesh.asset_radii(c)
			for l in 3:
				shapes.append(HandGrip.rod(to_left * pts[l], to_left * pts[l + 1], float(radii[l])))
	return shapes


## Alles, was die rechte Hand sonst noch hält, weglegen (Handy, Joint, Ware, Geld): Wer etwas Neues in die Hand nimmt, lässt das
## Alte nicht sichtbar zurück (sonst blieb z. B. der Joint nach dem Ziehen einer Waffe für immer im Bild).
func _clear_props() -> void:
	smoke.stop()
	phone_hold = false
	phone_left = 0.0
	handover_left = 0.0
	joint_left = 0.0
	if motion != null:
		motion.daily.stop()
	for p in [prop_phone, prop_cash, prop_goods, prop_joint]:
		if p != null:
			(p as Node3D).visible = false
	if mode == Mode.PHONE or mode == Mode.HANDOVER or mode == Mode.JOINT:
		mode = Mode.REST


## Schlag mit der angegebenen Hand (0 links, 1 rechts). `kind` aus `HandFight.STRIKES` (leer: links Haken, rechts Überhand), `power` 0..1
## macht einen schweren Schlag wuchtiger, `depth` ist die Tiefe des Ziels vor der Kamera (m, 0 = aus den Daten). Gibt die Dauer
## zurück (0 = geht gerade nicht). Das Signal `strike_contact` kommt genau im Trefferbild.
func punch(side: int, kind := "", power := 0.0, depth := 0.0) -> float:
	stop_smoke()                          # wer zuschlägt, lässt den Joint fallen
	if mode == Mode.PHONE:
		stop_phone()                      # wer zuschlägt, steckt das Handy weg
	if motion != null:
		motion.daily.stop()
	if mode == Mode.HANDOVER or mode == Mode.JOINT or arms.size() < 2:
		return 0.0
	punch_t = 0.0
	punch_side = clampi(side, 0, 1)
	punch_kind = kind if HandFight.has(kind) else _default_kind(punch_side)
	punch_power = clampf(power, 0.0, 1.0) if is_finite(power) else 0.0
	punch_depth = _safe_depth(depth)
	_vary = HandFight.vary(_vary_rng if variation else null)
	punch_len = HandFight.length(punch_kind, false) / float(_vary["speed"])
	guard_time = GUARD_HOLD if not _throws_new() else 0.0
	_strike_on = false
	_stop_left = 0.0
	if box != null and HandBox.has(punch_kind):
		box.strike(punch_kind, punch_side, _vary_rng if variation else null)
	return punch_len


## Läuft gerade ein Wurf nach der neuen Art (Auftrag 59)?
func _throws_new() -> bool:
	return motion != null and punch_t >= 0.0 and punch_kind == "throw"


## Ding noch in der Wurfhand? (bis zum Trefferbild, dann übernimmt `ActionThrow`)
func _throw_holds() -> bool:
	return _throws_new() and not _strike_sent and carry_key != "" and not carry_two


static func _default_kind(side: int) -> String:
	return "hook" if side == 0 else "over"


## Beide Hände stoßen vor (Schubsen).
func shove() -> float:
	return punch(1, "shove")


## Tiefe des Trefferpunkts: nie in eine Wand hinein, die schon vor der Kamera steht.
func _safe_depth(depth: float) -> float:
	var d := depth if is_finite(depth) and depth > 0.0 else HandFight.hit_depth(punch_kind)
	if wall_dist < 90.0:
		d = minf(d, wall_dist - HandsBalance.WALL_MARGIN * 0.5)
	return clampf(d, HandFight.DEPTH_MIN, HandFight.DEPTH_MAX)


## Der Schlag hat getroffen (Antwort auf `strike_contact`): kurzer Halt, die Faust prallt zurück, die Kamera bekommt einen Stoß.
func strike_landed(strength := 1.0) -> void:
	if punch_t < 0.0:
		return
	var s := clampf(strength, 0.0, 2.0) if is_finite(strength) else 1.0
	_strike_landed = true
	_stop_left = float(HandFight.data(punch_kind)["stop"]) * (0.75 + 0.25 * s + 0.5 * punch_power) if HandsBalance.HIT_STOP else 0.0
	# Der Körper gibt nach: Die Faust federt gegen ihre Schlagrichtung und etwas zu dir zurück, dann zieht sie weiter durch
	var against := -((HandFight.data(punch_kind)["v1"] as Vector3).normalized()) * Vector3(-1.0 if punch_side == 0 else 1.0, 1.0, 1.0)
	_shock_v += (against * 0.6 + Vector3(0.0, 0.0, 0.5)) * HandsBalance.HIT_BOUNCE * (0.7 + 0.3 * s)
	_cam_shock_v += HandFight.cam_shock(punch_kind, punch_side) * HandsBalance.CAM_SHOCK * (0.7 + 0.3 * s)


## Der Schlag ging ins Leere (Auftrag 67): Nichts hält die Faust auf, Oberkörper und Blick kippen ein kleines Stück hinterher.
func whiff(strength := 1.0) -> void:
	_cam_shock_v += Vector3(-0.55, 0.45 if punch_side == 1 else -0.45, 0.0) * HandsBalance.CAM_SHOCK * strength


## Ausholen für den schweren Schlag 0..1 (solange die Taste gehalten wird).
func set_charge(amount: float) -> void:
	charge = clampf(amount, 0.0, 1.0) if is_finite(amount) else 0.0


## Ausholen mit dem Schläger 0..1 (ruft das Arsenal, solange die Taste gehalten wird).
func set_windup(amount: float) -> void:
	windup = clampf(amount, 0.0, 1.0) if is_finite(amount) else 0.0


## Ein Schlag wurde mit der Deckung abgefangen: Die Unterarme geben nach und federn zurück.
func block_hit(strength := 1.0) -> void:
	var s := clampf(strength, 0.0, 2.0) if is_finite(strength) else 1.0
	_block_push = clampf(_block_push + 0.8 * s, 0.0, 1.4)
	if box != null:
		box.block_hit(s)
	else:
		_shock_v += Vector3(0.0, -0.25, 0.7) * s
	_cam_shock_v += Vector3(1.1, 0.0, 0.8) * HandsBalance.CAM_SHOCK * s


## Ausweichschritt zur Seite (`dir` −1 links bis 1 rechts): Kopf und Hände legen sich hinein.
func lean(dir: float, time := 0.2) -> void:
	if is_finite(dir):
		_lean = clampf(dir, -1.0, 1.0)
		_lean_left = clampf(time, 0.0, 1.0)


## Zeit des Trefferbilds als Anteil der Schlagdauer (für Standbilder: `punch_t` darauf setzen).
func contact_ratio(kind := "", side := 1) -> float:
	var k := kind if HandFight.has(kind) else _default_kind(side)
	return HandFight.hit_time(k) / HandFight.length(k, false)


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
	var fist := WeaponDefs.is_fist(id)
	if fist_id != "" and not (fist and id == fist_id):
		_set_fist("")
	if fist and fist_id == "":
		_set_fist(id)
	if fist or id == "" or not WeaponModels.has(id):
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
	if motion != null:
		motion.bump()


## Einhändige Nahkampfwaffe: Die freie Linke hält die Deckung.
func _one_handed() -> bool:
	return weapon_hold == "knife" or weapon_hold == "melee_one"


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
	_parts.clear()
	_marks.clear()
	_wp = {}
	stab.cancel()
	stab.gone = false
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
	_wp = HandsBalance.weapon(id)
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
	for hand_key in GRIP_KEYS:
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
	var muzzle := weapon_node.find_child("Muzzle", true, false) as Node3D if weapon_node != null else null
	if muzzle != null:
		muzzle_flash = MuzzleFx.create(weapon_id)
		if muzzle_flash != null:
			muzzle.add_child(muzzle_flash)


func _build_shell_pool() -> void:
	for k in HandsBalance.SHELL_POOL:
		var mi := _mi(self, null, null, "Shell%d" % k)
		_shell_look(mi)
		mi.visible = false
		_shell_nodes.append(mi)
		_shell_vel.append(Vector3.ZERO)
		_shell_spin.append(Vector3.ZERO)
		_shell_floor.append(-1.0e6)
		_shell_hops.append(0)
		mi.top_level = true                # Hülsen fliegen in der Welt, nicht mit dem Kopf
		_shell_age.append(0.0)


## Bild einer Hülse: die neue mit Rille und Boden (Auftrag 58) oder der einfache Zylinder.
func _shell_look(mi: MeshInstance3D) -> void:
	if ItemLook.on:
		ItemLook.dress(mi, "huelse", true)
		return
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
	mi.mesh = cm
	mi.material_override = m


## Lässt eine Hülse aus dem Auswurf springen (rechts, hoch und etwas nach hinten, wie ein Teilchen, gedeckelt durch den Pool).
## `kick` (Raum der Waffe, m/s) ersetzt den Auswurf nach rechts.
func eject_shell(kick := Vector3.ZERO) -> void:
	if not HandsBalance.SHELLS or weapon_node == null or _shell_nodes.is_empty() or not is_visible_in_tree() or not weapon_node.is_inside_tree():
		return
	var port := weapon_node.find_child("EjectPort", true, false) as Node3D
	if port == null:
		return
	var k := _shell_next
	_shell_next = (_shell_next + 1) % _shell_nodes.size()
	var b := port.global_basis.orthonormalized()
	var node := _shell_nodes[k]
	if _moves_new():
		motion.loading.dress(node, weapon_id)
	node.global_transform = Transform3D(b * Basis(Vector3.RIGHT, PI * 0.5 + _rng.randf_range(-0.3, 0.3)).scaled(Vector3.ONE * HandsBalance.SHELL_SIZE), port.global_position)
	node.visible = true
	var v := Vector3(_rng.randf_range(1.7, 2.7), _rng.randf_range(1.2, 2.1), _rng.randf_range(0.2, 0.9))
	if kick != Vector3.ZERO:
		v = kick * _rng.randf_range(0.6, 1.2) + Vector3(_rng.randf_range(-0.2, 0.2), 0, 0)
	_shell_vel[k] = b * v
	if _player_body != null and is_instance_valid(_player_body):
		_shell_vel[k] += _player_body.get("velocity") as Vector3
	_shell_spin[k] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 40.0
	_shell_age[k] = 0.0
	_shell_hops[k] = 0
	_shell_floor[k] = GunFx.floor_below(get_world_3d(), port.global_position + _shell_vel[k] * 0.3, 3.0)


func _step_shells(delta: float) -> void:
	var live := 0
	for k in _shell_nodes.size():
		var node := _shell_nodes[k]
		if not node.visible:
			continue
		_shell_age[k] += delta
		if _shell_age[k] > HandsBalance.SHELL_LIFE:
			_rest_shell(k)
			continue
		live += 1
		var v := _shell_vel[k]
		node.global_position += v * delta - Vector3(0, 0.5 * HandsBalance.SHELL_GRAVITY * delta * delta, 0)
		v.y -= HandsBalance.SHELL_GRAVITY * delta
		var spin := _shell_spin[k]
		if spin.length() > 0.1:
			node.global_basis = Basis(spin.normalized(), spin.length() * delta) * node.global_basis
		if node.global_position.y < _shell_floor[k] + 0.008 and v.y < 0.0:
			node.global_position.y = _shell_floor[k] + 0.008
			if _shell_hops[k] == 0:
				shell_landed.emit(node.global_position, node.has_meta("rot"))
			_shell_hops[k] += 1
			v = Vector3(v.x * 0.45 + _rng.randf_range(-0.3, 0.3), -v.y * 0.34, v.z * 0.45 + _rng.randf_range(-0.3, 0.3))
			_shell_spin[k] = spin * 0.6
			if _shell_hops[k] >= 3 or v.y < 0.35:
				_rest_shell(k)
				live -= 1
		_shell_vel[k] = v
	shells_live = live


## Hülse aus der Luft nehmen; liegt sie am Boden, bleibt dort eine liegen (`GunFx`).
func _rest_shell(k: int) -> void:
	var node := _shell_nodes[k]
	node.visible = false
	if _shell_hops[k] > 0 and GunFx.current != null:
		GunFx.current.casing(Transform3D(node.global_basis, Vector3(node.global_position.x, _shell_floor[k], node.global_position.z)), node.has_meta("rot"))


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
	if motion != null:
		motion.fire()
	if muzzle_flash != null and is_visible_in_tree():      # im Auto zeigt `ActionDriveBy` das Feuer am Fenster
		muzzle_flash.fire()
	match String(_wp.get("eject", "")):
		"fire":
			eject_shell()
		"pump":
			_rack_wait = float(_wp.get("pump_delay", 0.3))
	if _wp.get("reload", "") == "cylinder":
		_cyl_angle += 60.0


## Leeres Magazin: Der Finger zieht durch, die Waffe ruckt nur ein wenig.
func dry_fire() -> void:
	if motion != null:
		motion.push("kick_r", Vector3(-38, 14, 0))


## Fortschritt des Nachladens 0..1 (Waffe kippt, Hand wandert nach unten); −1 = nicht am Nachladen.
func set_reload(progress: float) -> void:
	var was := reload_progress
	reload_progress = progress if is_finite(progress) else -1.0
	progress = reload_progress
	if progress >= 0.0 and was < 0.0 and String(_wp.get("reload", "")) == "cylinder" and HandsBalance.SHELLS and not _moves_new():
		# beim Öffnen der Trommel fallen die Hülsen heraus
		for k in 3:
			eject_shell()


## Hieb mit Schläger oder Messer (gehört immer zur Waffe in der Hand, `_kind` ist nur zur Lesbarkeit beim Aufrufer). Gibt die
## Dauer zurück, 0 wenn es nichts zu schwingen gibt.
func swing(_kind := "") -> float:
	if weapon_id == "" or weapon_hold == "pistol" or weapon_hold == "two_hand" or (swing_t >= 0.0 and swing_t < HandsBalance.SWING_AGAIN):
		return 0.0
	if stab.throw_t >= 0.0:
		return 0.0
	stab.t = -1.0
	if swing_t >= 0.0:
		_cancel_swing()                   # der Nachschwung ist fast vorbei: Der nächste Hieb setzt dort an
	# die Bewegung gehört zur Waffe in der Hand: eine andere `kind` ändert daran nichts, das Signal meldet die wirkliche Art
	var k := weapon_id if (HandsBalance.SWING_TIMES as Dictionary).has(weapon_id) else ""
	if k == "":
		return 0.0
	swing_kind = k
	swing_t = 0.0
	_hit_sent = false
	_swing_landed = false
	_swing_emit = false
	_stop_left = 0.0
	# Der Hieb beginnt dort, wo die Waffe gerade im Bild ist (Ruhe, halb ausgeholt, noch im Nachschwung)
	_swing_from = weapon_now()
	if motion != null:
		motion.swing_start(k)
	return float((HandsBalance.SWING_TIMES as Dictionary)[k])


## Der Hieb hat etwas getroffen (Antwort auf `swing_hit`): kurzer Halt, die Waffe prallt zurück, die Kamera bekommt einen Stoß.
func swing_landed(strength := 1.0) -> void:
	if swing_t < 0.0:
		return
	var s := clampf(strength, 0.0, 2.0) if is_finite(strength) else 1.0
	_swing_landed = true
	_stop_left = float((HandsBalance.SWING_STOP as Dictionary).get(swing_kind, 0.05)) * (0.75 + 0.25 * s) if HandsBalance.HIT_STOP else 0.0
	_shock_v += Vector3(0.1, 0.05, HandsBalance.HIT_BOUNCE) * (0.7 + 0.3 * s)
	_cam_shock_v += (HandsBalance.SWING_CAM[swing_kind]["shock"] as Vector3) * HandsBalance.CAM_SHOCK * (0.7 + 0.3 * s)


## Von außen: Anstrengung oder Angst (0..1), lässt die Hände zittern (zusätzlich zur niedrigen Gesundheit).
func set_strain(amount: float) -> void:
	strain = clampf(amount, 0.0, 1.0) if is_finite(amount) else 0.0


## Landestoß: die Hände sinken kurz und kippen (`amount` 0..1). Wird auch von selbst erkannt, wenn der Spieler landet.
func land_kick(amount := 1.0) -> void:
	if HandsBalance.LANDING and is_finite(amount):
		if motion != null:
			motion.land(clampf(amount, 0.0, 1.0))
		land_amount = maxf(land_amount, clampf(amount, 0.0, 1.0))


func start_handover(duration: float, goods := true, sort := "") -> void:
	if arms.size() < 2:
		return
	if goods:
		set_goods(sort)
	_clear_props()
	_handover_goods = goods
	mode = Mode.HANDOVER
	handover_left = duration
	prop_goods.visible = goods
	prop_cash.visible = not goods
	if motion != null:
		motion.daily.start("goods" if goods else "cash", duration)


## Der Spieler hat etwas benutzt (Signal `interact`): Die freie Hand greift danach.
func _on_used(what: Node) -> void:
	if motion != null and not (is_instance_valid(what) and what is CharacterBody3D):
		motion.daily.reach()


## Geld vom Tresen, Scheine oder Geldbörse aus einer fremden Hand nehmen (`HandTake`): Das Ding gehört ab jetzt der Hand.
func take_thing(what: Node3D) -> void:
	if taker == null:
		taker = HandTake.new(self)
		add_child(taker)
	taker.take(what)


func start_joint(duration: float) -> void:
	if arms.size() < 2:
		return
	_clear_props()
	mode = Mode.JOINT
	joint_left = duration
	prop_joint.visible = true
	if motion != null:
		motion.daily.start("joint", duration)


## Rauchen mit allem Drum und Dran (Auftrag 66): `which` "stand" oder "down" (am Boden, kürzer), `haze` mit Wirkung im Bild. Gibt die Dauer
## zurück (0 = geht nicht). Die Hände gelten dabei als frei (`is_busy` ist falsch): Alles andere bricht es ab.
func start_smoke(which := "stand", haze := true) -> float:
	if arms.size() < 2 or prop_joint == null or prop_lighter == null:
		return 0.0
	_clear_props()
	punch_t = -1.0
	mode = Mode.JOINT
	joint_left = smoke.start(which, haze)
	return joint_left


func stop_smoke() -> void:
	if not smoke.active():
		return
	smoke.stop()
	joint_left = 0.0
	if mode == Mode.JOINT:
		mode = Mode.REST


## Handy in die offene Hand nehmen (nur ohne Waffe). `duration` 0 = bleibt, bis `stop_phone` kommt. Gibt zurück, ob es geklappt hat.
func start_phone(duration := 0.0) -> bool:
	if not HandsBalance.SHOW_PHONE or prop_phone == null or gun_drawn or _holstering or is_busy():
		return false
	mode = Mode.PHONE
	_strike_on = false
	phone_hold = duration <= 0.0
	phone_left = duration
	prop_phone.visible = true
	punch_t = -1.0
	if motion != null:
		motion.daily.start("phone", duration)
	return true


func stop_phone() -> void:
	phone_hold = false
	phone_left = 0.0
	if prop_phone != null:
		prop_phone.visible = false
	if mode == Mode.PHONE:
		mode = Mode.REST
		if motion != null:
			motion.daily.leave()


# --- Tragen (Auftrag 56) ---

## Nimmt ein Ding in die Hände. `node` ist sein Bild (Ursprung wie beim Körper), `raw` die groben Formen (`CarryBalance.raw_shapes`),
## `grips` die Griffe {"r": …, "l": …} (nur `r` = eine Hand, das Ding hängt an ihr; dann gilt `held` als Lage im Bild). Beidhändig
## liefert `frame` je Bild die Lage des Dings in der Welt, die Hände folgen ihr. Gibt false zurück, wenn gerade etwas anderes läuft.
func start_carry(key: String, node: Node3D, raw: Array, grips: Dictionary, held := {}, frame := Callable()) -> bool:
	if arms.size() < 2 or is_busy():
		return false
	stop_smoke()
	stop_carry()
	carry_key = key
	carry_two = grips.has("l")
	carry_node = node
	carry_frame = frame
	carry_grab = 0.0
	carry_charge = 0.0
	_carry_raw = raw
	_carry_grips = {_carry_grip_key(1): grips["r"]}
	prop_shapes[_carry_grip_key(1)] = raw
	if carry_two:
		_carry_grips[_carry_grip_key(0)] = grips["l"]
		prop_shapes[_carry_grip_key(0)] = raw
		add_child(node)
		carry_frame_now()
	else:
		_carry_grips["held"] = held
		arms[1].add_child(node)
		node.transform = _hand_in_item(_carry_grip_key(1), 1.0).affine_inverse()
	for i in 2:
		_carry_from[i] = {"p": cur_p[i], "r": cur_r[i], "j": (cur_j[i] as PackedFloat32Array).duplicate(), "e": cur_e[i], "el": cur_el[i], "ik": cur_ik[i], "s": 0.0, "f": cur_f[i]}
	punch_t = -1.0
	_strike_on = false
	guard_time = 0.0
	return true


## Legt das Bild des Dings weg (der Körper gehört dem Aufrufer).
func stop_carry() -> void:
	carry_grab = 0.0
	carry_charge = 0.0
	if carry_node != null and is_instance_valid(carry_node):
		carry_node.queue_free()
		if carry_node.get_parent() != null:
			carry_node.get_parent().remove_child(carry_node)
	carry_node = null
	for side in 2:
		prop_shapes.erase(_carry_grip_key(side))
	carry_key = ""
	carry_two = false
	carry_frame = Callable()
	_carry_grips = {}
	if mode == Mode.CARRY:
		mode = Mode.REST


# --- Hände an einem festen Ort der Welt (Klettern) ---

## Hand `i` liegt mit dem Punkt `palm` (Raum der Hand) auf `at` (Welt), gedreht wie `basis` (Welt), Finger `j` (Gelenkwinkel). `w` 0..1 blendet
## aus der Haltung von eben hinein und beim Loslassen (`leaving`) in die Ruhehaltung hinaus. Gilt, bis `unpin` kommt.
func pin(i: int, pose: Dictionary, w: float, leaving := false) -> void:
	if arms.size() < 2:
		return
	stop_smoke()
	if pins[i] == null:
		pins[i] = {"from": {"p": cur_p[i], "r": cur_r[i], "j": (cur_j[i] as PackedFloat32Array).duplicate(), "e": cur_e[i], "el": cur_el[i], "ik": cur_ik[i]}}
		punch_t = -1.0
		_strike_on = false
		guard_time = 0.0
	var d: Dictionary = pins[i]
	d["pose"] = pose
	d["w"] = w
	if leaving and not d.has("out"):
		d["out"] = true
		d["from"] = _pose_for(i)


func unpin(i: int) -> void:
	pins[i] = null


## Der Ort liegt neben oder hinter den Augen: Die Hand ist schon aus dem Bild und kommt in Ruhe von unten zurück, statt den Arm hindurchzuziehen.
func pin_passed(i: int) -> bool:
	if pins[i] == null or float((pins[i] as Dictionary)["w"]) < 0.5:
		return false
	var at: Vector3 = global_transform.affine_inverse() * (((pins[i] as Dictionary)["pose"] as Dictionary)["at"] as Vector3)
	return at.z > -0.24 and at.y < -0.3


func drop_pin(i: int) -> void:
	pins[i] = null
	var rest := _pose_for(i)
	cur_p[i] = (rest["p"] as Vector3) + Vector3(0.0, -0.3, 0.1)
	cur_r[i] = rest["r"]
	cur_j[i] = (rest["j"] as PackedFloat32Array).duplicate()
	cur_e[i] = rest.get("e", cur_e[i])
	cur_ik[i] = 0.0
	cur_grip[i] = 0.0


## Noch einmal genau ausrichten, nachdem sich die Kamera in diesem Schritt weiterbewegt hat.
func repin() -> void:
	if arms.size() == 2 and (pins[0] != null or pins[1] != null):
		_apply()


func _place_pin(i: int) -> void:
	var d: Dictionary = pins[i]
	var pose: Dictionary = d["pose"]
	var from: Dictionary = d["from"]
	var w := float(d["w"])
	var inv := global_transform.affine_inverse()
	# Drehung ohne die Streckung des Bildes, der Berührpunkt genau
	var hb := global_transform.basis.orthonormalized().inverse() * (pose["basis"] as Basis)
	var at: Vector3 = inv * (pose["at"] as Vector3)
	if not at.is_finite():
		return
	var p := at - hb * (pose["palm"] as Vector3)
	var fp: Vector3 = from["p"]
	cur_p[i] = fp.lerp(p, w) + Vector3(0.0, PIN_ARC * sin(PI * w), 0.0)
	cur_r[i] = _euler_deg(Basis(_arm_basis(from["r"]).get_rotation_quaternion().slerp(hb.get_rotation_quaternion(), w)))
	cur_e[i] = from.get("e", cur_e[i])
	cur_el[i] = float(from.get("el", 0.0)) * (1.0 - w)
	cur_ik[i] = lerpf(float(from.get("ik", 0.0)), 1.0, minf(w * 2.0, 1.0))
	cur_sh[i] = rest_shoulder(i)
	cur_s[i] = 1.0
	cur_grip[i] = w
	grip_key[i] = ""
	var ja: PackedFloat32Array = from["j"]
	var jb: PackedFloat32Array = pose["j"]
	var j := jb.duplicate()
	for q in j.size():
		j[q] = lerpf(ja[q], jb[q], w)
	cur_j[i] = j


func _carry_grip_key(side: int) -> String:
	return "carry_%s_%s" % [carry_key, "l" if side == 0 else "r"]


## Lage des Dings im Raum der Hände aus seiner Lage in der Welt holen und das Bild dorthin legen.
func carry_frame_now() -> void:
	if not carry_two or not carry_frame.is_valid() or not is_inside_tree():
		return
	var xf: Transform3D = carry_frame.call()
	if not xf.is_finite():
		return
	_carry_xf = global_transform.affine_inverse() * xf
	if carry_node != null and is_instance_valid(carry_node):
		carry_node.transform = _carry_xf


func _carry_pose(i: int) -> Dictionary:
	if not carry_two:
		if i == 0:
			var free := _fist_pose(_stance(0, Mode.BLOCK if blocking else Mode.REST))
			if motion != null and carry_charge > 0.0:
				free = _mix(free, _fist_pose(HandFight.resolve(HandFight.THROW_AIM, 0)), smoothstep(0.0, 0.8, carry_charge))    # die freie Hand zeigt zum Ziel
			return free
		var ps: Dictionary = _carry_grips["held"]
		var c := smoothstep(0.0, 1.0, carry_charge)
		if motion != null:
			return _held_new(ps, c)
		# Ausholen: Die Hand geht neben den Kopf zurück, das Ding kippt nach hinten
		var pb := Basis(Vector3.RIGHT, deg_to_rad(HandsBalance.CARRY_COCK_TILT * c)) * _melee_basis(ps["d"], ps["e"])
		var at := from_cam((ps["p"] as Vector3) + HandsBalance.CARRY_COCK * c)
		at.y -= 0.3 * (1.0 - carry_grab)
		var key := _carry_grip_key(1)
		var h := Transform3D(pb, at) * _hand_in_item(key, 1.0)
		return {"p": h.origin, "r": _euler_deg(h.basis), "f": PackedFloat32Array([0.5, 0.5, 0.5, 0.5, 0.5]), "s": 0.0, "j": _grip_of(key, 1), "ik": 1.0, "g": key}
	# beidhändig: Der Griffpunkt am Ding (in der Welt richtig) bestimmt die Hand, die Drehung ohne die Streckung des Bildes
	var k2 := _carry_grip_key(i)
	var g := grip_data(k2)
	var hb := _carry_xf.basis.orthonormalized() * _hand_in_item(k2, 1.0).basis
	var hp := _carry_xf * (g["at"] as Vector3) - hb * (g["palm"] as Vector3)
	var pose := {"p": hp, "r": _euler_deg(hb), "f": PackedFloat32Array([0.4, 0.4, 0.4, 0.4, 0.4]), "s": 0.0, "j": _grip_of(k2, i), "ik": 1.0, "g": k2, "e": cur_e[i], "el": 0.0, "exact": true}
	if carry_grab < 1.0:
		# Zugreifen: aus der Haltung von eben zum Ding, nie weiter als der Arm reicht
		var sh := rest_shoulder(i)
		pose["p"] = sh + ((pose["p"] as Vector3) - sh).limit_length(HandsBalance.CARRY_REACH)
		pose = _mix(_carry_from[i], pose, smoothstep(0.0, 1.0, carry_grab))
		pose["g"] = k2
		pose["exact"] = true
	return pose


## Kleines Ding in der Hand, neue Bewegung: aus der Tasche geholt, getragen, zum Wurf neben den Kopf genommen (`c` 0..1).
func _held_new(ps: Dictionary, c: float) -> Dictionary:
	var up := smoothstep(GRAB_SEEN, 1.0, carry_grab)
	var pb := Basis(Vector3.RIGHT, deg_to_rad(-30.0 * (1.0 - up))) * _melee_basis(ps["d"], ps["e"])
	var at := from_cam(ps["p"])
	var heavy := clampf((carry_mass - 0.4) / 1.0, 0.0, 1.0)          # Flasche 0, Ziegel 1
	at += Vector3(0.06, -0.52, 0.14) * (1.0 - up) + Vector3(0.0, -0.035, 0.02) * heavy
	var key := _carry_grip_key(1)
	var h := Transform3D(pb, at) * _hand_in_item(key, 1.0)
	var pose := {"p": h.origin, "r": _euler_deg(h.basis), "f": PackedFloat32Array([0.5, 0.5, 0.5, 0.5, 0.5]), "s": 0.0, "j": _grip_of(key, 1), "ik": 1.0, "g": key}
	if c > 0.0:
		var ch := HandFight.arm(HandFight.THROW_COCK)
		var cock := _fist_pose(ch)
		var w := c * up
		var grip: PackedFloat32Array = pose["j"]
		pose = _mix(pose, cock, w)
		pose["j"] = grip
		pose["g"] = key
		pose["e"] = cock["e"]
		pose["sh"] = rest_shoulder(1).lerp(cock["sh"], w)
		pose["p"] = (pose["p"] as Vector3) + Vector3(0.05, 0.0, 0.02) * sin(PI * w)      # im Bogen außen herum
		pose["p"] = (pose["p"] as Vector3) + Vector3(0.02, -0.075, 0.03) * heavy * w      # Schweres liegt tiefer auf der Schulter
	return pose


## Schlagring: ein Bügel mit vier Ringen über den Grundgliedern der rechten Faust. Er ändert nichts an den Schlägen, nur am Bild.
func _set_fist(id: String) -> void:
	if _fist_node != null and is_instance_valid(_fist_node):
		_fist_node.queue_free()
	_fist_node = null
	fist_id = id
	if id == "" or skeletons.size() < 2 or skeletons[1] == null:
		return
	var att := BoneAttachment3D.new()
	att.name = "Schlagring"
	skeletons[1].add_child(att)
	att.bone_idx = HandMesh.bone_of_finger(1, 0)
	var node := WeaponModels.build(id)
	if node != null:
		att.add_child(node)
		node.position = HandsBalance.KNUCKLES_AT
	_fist_node = att


func is_busy() -> bool:
	return mode == Mode.HANDOVER or (mode == Mode.JOINT and not smoke.active()) or mode == Mode.PHONE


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
	if smoke.active():
		if blocking or mode != Mode.JOINT:
			stop_smoke()
		else:
			smoke.step(delta)
	if mode == Mode.HANDOVER:
		handover_left -= delta
		if handover_left <= 0.0:
			mode = Mode.REST
			prop_goods.visible = false
			prop_cash.visible = false
			if motion != null:
				motion.daily.leave()
	elif mode == Mode.JOINT:
		joint_left -= delta
		if joint_left <= 0.0:
			mode = Mode.REST
			prop_joint.visible = false
			smoke.stop()
			if motion != null:
				motion.daily.leave()
	elif mode == Mode.PHONE:
		if not phone_hold:
			phone_left -= delta
			if phone_left <= 0.0:
				stop_phone()
	elif gun_drawn or _holstering:
		mode = Mode.GUN
	elif carry_key != "" and (punch_t < 0.0 or carry_two):
		mode = Mode.CARRY
	else:
		if blocking and punch_t < 0.0:
			mode = Mode.BLOCK                # ein begonnener Schlag läuft zu Ende, dann geht die Deckung hoch
		elif punch_t >= 0.0 or guard_time > 0.0 or charge > 0.0:
			mode = Mode.GUARD if not _throws_new() else Mode.REST
		else:
			mode = Mode.REST
	if guard_time > 0.0 and punch_t < 0.0 and charge <= 0.0 and not blocking:
		guard_time -= delta
	if carry_node != null and is_instance_valid(carry_node):
		carry_node.visible = mode == Mode.CARRY or _throw_holds()
		if motion != null and not carry_two and mode == Mode.CARRY and carry_grab < GRAB_SEEN:
			carry_node.visible = false           # erst greift die Hand in die Tasche
	carry_frame_now()
	var contact := _step_strike(delta)
	if mode != Mode.GUN and gun_drawn and not is_busy():
		mode = Mode.GUN
	_draw_cur = move_toward(_draw_cur, 1.0 if gun_drawn else 0.0, delta / HandsBalance.DRAW_TIME)
	if _holstering and _draw_cur <= 0.0:
		_holstering = false
		_remove_weapon()
		mode = Mode.REST
	recoil = move_toward(recoil, 0.0, delta * HandsBalance.RECOIL_DECAY)
	_aim_cur = move_toward(_aim_cur, aim_amount if mode == Mode.GUN else 0.0, delta * HandsBalance.AIM_RATE)
	if muzzle_flash != null:
		muzzle_flash.step(delta)
	_step_swing(delta)
	_step_rack(delta)
	land_amount = move_toward(land_amount, 0.0, delta * HandsBalance.LAND_RECOVER)
	_watch_landing()
	_watch_wall(delta)
	_step_shells(delta)
	_step_sway(delta)
	_step_motion(delta, move_speed)
	_step_body(delta)
	_blend(delta)
	_heal()
	_apply()
	# Treffer erst melden, wenn das Trefferbild steht: Ton, Schaden und Rückprall gehören zu genau diesem Bild
	if contact:
		strike_contact.emit(punch_kind, punch_side, punch_power)
	if _swing_emit:
		_swing_emit = false
		if swing_t >= 0.0:
			swing_hit.emit(swing_kind)


## Neue Bewegung (Auftrag 59) ein Bild weiter rechnen.
func _step_motion(delta: float, move_speed: float) -> void:
	if motion == null:
		return
	var vel := Vector3.ZERO
	if _player_body != null and is_instance_valid(_player_body):
		vel = (_player_body.get("velocity") as Vector3) * (_player_body as Node3D).global_basis
		motion.ground = _was_floor
	motion.step(delta, move_speed, bob, _look_rate, vel, _wp)
	if not motion.sane():
		motion = HandMotion.new(self)
	motion.daily.step(delta)


## Bewegt sich die Waffe in der Hand schon nach der neuen Art?
func _moves_new() -> bool:
	return motion != null and motion.handles(weapon_id)


## Anteil des Visiers, der gerade im Bild gilt.
func _aim_shown() -> float:
	return motion.aim_shown() if _moves_new() else _aim_cur


## Schlag weiterlaufen lassen. Gibt `true` in dem Schritt zurück, in dem das Trefferbild erreicht ist (die Zeit bleibt genau dort stehen).
func _step_strike(delta: float) -> bool:
	if punch_t < 0.0:
		_strike_on = false
		return false
	if gun_drawn or mode == Mode.GUN:
		punch_t = -1.0
		_strike_on = false
		return false
	if punch_kind == "" or not HandFight.has(punch_kind):
		punch_kind = _default_kind(punch_side)
	var total := HandFight.length(punch_kind, false)
	var at := HandFight.hit_time(punch_kind) / total
	if not _strike_on:
		_strike_on = true
		_strike_landed = false
		_strike_sent = punch_t > at               # Standbild hinter dem Treffer: nichts mehr melden
		for i in 2:
			_strike_from[i] = {"p": cur_p[i], "r": cur_r[i], "e": cur_e[i], "el": cur_el[i], "s": cur_s[i], "sh": cur_sh[i], "t": punch_t}
	if _stop_left > 0.0:
		_stop_left -= delta
		delta *= HandFight.STOP_CREEP         # im Halt läuft der Schlag ganz langsam weiter, statt einzufrieren
	punch_t += delta / maxf(punch_len, 0.0001)
	if not _strike_sent and punch_t >= at:
		punch_t = at
		_strike_sent = true
		return true
	if punch_t * total >= HandFight.length(punch_kind, _strike_landed):
		punch_t = -1.0
		_strike_on = false
	return false


## Kamera und Körper: Ausholen und Treffer drehen den Kopf mit, ein Treffer gibt einen Stoß, der Ausweichschritt legt sich hinein.
func _step_body(delta: float) -> void:
	_charge_cur = move_toward(_charge_cur, charge if punch_t < 0.0 else 0.0, delta * HandsBalance.CHARGE_RATE)
	_windup_cur = move_toward(_windup_cur, windup if swing_t < 0.0 else 0.0, delta * HandsBalance.CHARGE_RATE)
	_block_push = move_toward(_block_push, 0.0, delta * 6.0)
	_lean_left = maxf(_lean_left - delta, 0.0)
	var target := Vector3.ZERO
	var tp := Vector3.ZERO
	if punch_t >= 0.0 and _strike_on:
		var b := HandFight.body(punch_kind, punch_t * HandFight.length(punch_kind, false), _strike_landed)
		target = HandFight.cam_target(punch_kind, punch_side, b)
		tp.z = -HandsBalance.CAM_PUSH * clampf(b, -0.4, 1.4)
		tp.y = -HandFight.dip(punch_kind, b)
		if box != null and box.drives():      # der Kopf des Boxers, gedämpft
			target = box.cam_rot
			tp = box.cam_pos
		elif motion != null:
			tp.x = 0.03 * b * (1.0 if punch_side == 0 else -1.0)      # Gewicht geht vom einen auf den anderen Fuß
	elif swing_t >= 0.0:
		var cam: Dictionary = HandsBalance.SWING_CAM[swing_kind]
		var hit := _swing_hit_at()
		if swing_t < hit:
			target = (cam["wind"] as Vector3).lerp(cam["hit"], smoothstep(0.3, 1.0, swing_t / hit))
		else:
			target = (cam["hit"] as Vector3) * (1.0 if _swing_landed else 1.4) * (1.0 - smoothstep(hit, 1.0, swing_t))
		if _moves_new():                       # der Rumpf dreht zuerst und nimmt den Kopf mit, das Gewicht geht nach vorn
			var into := smoothstep(0.35, 1.0, swing_t / hit) * (1.0 - smoothstep(hit, 0.95, swing_t))
			target *= Vector3(1.4, 1.7, 1.4) * (Vector3(1, -1, -1) if motion.path == "back" else Vector3.ONE)
			tp = Vector3(0.0, -0.012, -HandsBalance.CAM_PUSH) * into
	elif motion != null and carry_charge > 0.0 and not carry_two:
		target = Vector3(0.6, -1.8, 0.9) * smoothstep(0.0, 1.0, carry_charge)
		tp = Vector3(0.012, 0.0, 0.025) * smoothstep(0.0, 1.0, carry_charge)
	elif _charge_cur > 0.0:
		target = ((HandFight.data("heavy")["cam"] as Dictionary)["wind"] as Vector3) * smoothstep(0.0, 1.0, _charge_cur)
		tp.z = 0.02 * _charge_cur
	if _lean_left > 0.0:
		target += Vector3(0.0, 0.0, -HandsBalance.LEAN_ROLL * _lean)
		tp.y -= HandsBalance.LEAN_DIP
	if not HandsBalance.CAM_FEEL:
		target = Vector3.ZERO
		tp = Vector3.ZERO
	var a := HandFight.spring(_cam_follow, _cam_v, target, 26.0, 1.0, delta)
	_cam_follow = a[0]
	_cam_v = a[1]
	a = HandFight.spring(_cam_shock, _cam_shock_v, Vector3.ZERO, 30.0, 0.42, delta)
	_cam_shock = a[0]
	_cam_shock_v = a[1]
	a = HandFight.spring(_cam_p, _cam_pv, tp, 24.0, 1.0, delta)
	_cam_p = a[0]
	_cam_pv = a[1]
	a = HandFight.spring(_shock, _shock_v, Vector3.ZERO, 42.0, 0.36, delta)
	_shock = a[0]
	_shock_v = a[1]
	cam_rot = _cam_follow + (_cam_shock if HandsBalance.CAM_FEEL else Vector3.ZERO)
	cam_pos = _cam_p
	if motion != null:
		cam_rot *= HandMotion.amount()
		cam_pos *= HandMotion.amount()
		cam_rot += motion.cam_rot
		cam_pos += motion.cam_pos


## Trägheit: Beim Umsehen laufen die Hände der Kamera nach und schwingen aus, beim Seitwärtsgehen neigen sie sich leicht.
func _step_sway(delta: float) -> void:
	var target := Vector3.ZERO
	var cam := get_parent() as Node3D
	if HandsBalance.LOOK_SWAY and cam != null and cam.is_inside_tree() and delta > 0.0:
		var now := cam.global_basis.orthonormalized()
		if _look_seen:
			var e := (_look_prev.inverse() * now).get_euler()
			var rate := Vector2(e.x, e.y) / delta                   # rad/s: Nicken, Gieren
			_look_rate = rate.limit_length(12.0)
			var lim := HandsBalance.SWAY_MAX
			target.x = clampf(-rate.x * HandsBalance.SWAY_GAIN, -lim, lim)
			target.y = clampf(-rate.y * HandsBalance.SWAY_GAIN, -lim, lim)
			target.z = clampf(-rate.y * HandsBalance.SWAY_GAIN * 0.5, -lim, lim)
		_look_prev = now
		_look_seen = true
		if _player_body != null and is_instance_valid(_player_body):
			var side_v: float = now.x.dot(_player_body.get("velocity") as Vector3)
			target.z -= clampf(side_v / 7.0, -1.0, 1.0) * HandsBalance.STRAFE_ROLL
	target *= lerpf(1.0, HandsBalance.SWAY_AIM, _aim_cur)
	var a := HandFight.spring(sway_rot, _sway_v, target, HandsBalance.SWAY_FREQ, 0.62, delta)
	sway_rot = a[0]
	_sway_v = a[1]


func _swing_hit_at() -> float:
	return float((HandsBalance.SWING_HIT_AT as Dictionary).get(swing_kind, 0.5))


func _step_swing(delta: float) -> void:
	stab.step(delta)
	if swing_t < 0.0:
		return
	if _stop_left > 0.0:
		_stop_left -= delta
		return
	var dur := float((HandsBalance.SWING_TIMES as Dictionary).get(swing_kind, 0.6))
	swing_t += delta / dur
	if not _hit_sent and swing_t >= _swing_hit_at():
		_hit_sent = true
		_swing_emit = true
		swing_t = _swing_hit_at()          # das Trefferbild steht genau in diesem Bild, danach wird der Treffer gemeldet
	if swing_t >= 1.0:
		var k := swing_kind
		if _moves_new():
			motion.swing_done()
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
		var out_at := 0.3 if _moves_new() else 0.5       # die Hülse fliegt, wenn die Pumpe hinten anschlägt
		if before < out_at and _rack_t >= out_at:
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

## Zwei Winkel-Lagen mischen: über den kürzesten Weg der Drehung (Quaternion), einzeln gemischte Winkel machen Umwege.
static func _lerp_rot(a: Vector3, b: Vector3, k: float) -> Vector3:
	if not a.is_finite() or not b.is_finite():
		return b if b.is_finite() else Vector3.ZERO
	return _euler_deg(Basis(_arm_basis(a).get_rotation_quaternion().slerp(_arm_basis(b).get_rotation_quaternion(), k)))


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
			# Tempo im Abschnitt (`ease` am Ziel-Schlüssel): weich an beiden Enden (Standard), "in" beschleunigt, "lin" läuft durch,
			# "out" bremst ab. Ein Hieb darf zwischen Ausholen und Treffer nie stehen bleiben.
			match String(b.get("ease", "")):
				"in":
					u = u * u
				"lin":
					pass
				"out":
					u = u * (2.0 - u)
				_:
					u = u * u * (3.0 - 2.0 * u)
			var qa := _melee_basis(a["d"], a["e"]).get_rotation_quaternion()
			var qb := _melee_basis(b["d"], b["e"]).get_rotation_quaternion()
			return {"p": (a["p"] as Vector3).lerp(b["p"], u), "b": Basis(qa.slerp(qb, u))}
	var last: Dictionary = keys[keys.size() - 1]
	return {"p": last["p"], "b": _melee_basis(last["d"], last["e"])}


## Lage der Waffe im Raum der rechten Hand: Kehrwert des Griffs (`HandsBalance.GRIPS`), dazu der Maßstab der Waffe.
func _mount_xf() -> Transform3D:
	var s := float(_wp.get("scale", 1.0))
	var inv := _hold_r().affine_inverse()
	return Transform3D(inv.basis.scaled(Vector3.ONE * s), inv.origin)


## Lage der Waffe im Raum der Hände (ohne Maßstab), von der Waffe aus gedacht: Hüfte oder Visier, Rückstoß, Nachladen, Hieb,
## Ziehen und Wandschutz. Die Hände ergeben sich daraus über ihre Griffe (`_weapon_pose`).
func _weapon_frame() -> Transform3D:
	var w := _weapon_base()
	return stab.frame(w) if stab.active() or stab.raise > 0.0 else w


## Wo die Waffe gerade gezeichnet ist (Raum der Hände, ohne Maßstab): von hier setzt die nächste Bewegung an.
func weapon_now() -> Transform3D:
	return Transform3D(_arm_basis(cur_r[1]), cur_p[1]) * _hold_r().affine_inverse()


## Rechte Hand im Raum der Waffe. Beim Stich dreht sich das Messer in der Hand nach vorn, bis die Klinge den Unterarm verlängert.
func _hold_r() -> Transform3D:
	var s := float(_wp.get("scale", 1.0))
	var a := _hand_in_item(String(_wp.get("r", "")), s)
	if stab.sabre <= 0.0 or not _wp.has("r_stab"):
		return a
	return HandStab._mix(a, _hand_in_item(String(_wp["r_stab"]), s), stab.sabre)


## Spitze der Waffe im Raum der Waffe (m, mit Maßstab).
func weapon_tip() -> Vector3:
	return (_marks.get("Muzzle", Vector3(0, 0.268, 0)) as Vector3) * float(_wp.get("scale", 1.0))


func _weapon_base() -> Transform3D:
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
		var hp := from_cam(hip["p"])
		var ap := Vector3(0.0, hp.y, float(aim["z"]))
		if _marks.has("Muzzle"):
			# beim Zielen liegt die Mündung in der Bildmitte (x = 0, Höhe `ads_y`)
			var m: Vector3 = ab * ((_marks["Muzzle"] as Vector3) * float(wp.get("scale", 1.0)))
			ap = Vector3(-m.x, float(wp.get("ads_y", -0.02)) - m.y, float(aim["z"]))
		if _moves_new():
			w = motion.weapon_frame(Transform3D(hb, hp), Transform3D(ab, ap))
			w.origin += Vector3(0.0, -HandsBalance.WALL_DROP * wall, back)
			w.basis = Basis(Vector3.RIGHT, deg_to_rad(HandsBalance.WALL_TILT * wall)) * w.basis
			return w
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
	elif _moves_new() and HandSwing.has(weapon_id):
		w = motion.melee_frame()
		w.origin += Vector3(0.0, -HandsBalance.WALL_DROP * wall, back)
		w.basis = Basis(Vector3.RIGHT, deg_to_rad(HandsBalance.WALL_TILT * wall)) * w.basis
		return w
	else:
		# Schläger und Messer: Schlüssel (Ruhe, Ausholen, Hieb)
		var keys: Array = (HandsBalance.MELEE_KEYS as Dictionary).get(weapon_id, HandsBalance.KNIFE_KEYS)
		var rdy: Dictionary = keys[0]
		var kp: Dictionary
		if swing_t >= 0.0:
			kp = _key_pose(keys, clampf(swing_t, 0.0, 1.0))
			w = Transform3D(kp["b"], from_cam(kp["p"]))
			# Rest der Ausgangslage: klingt bis zum Ende des Ausholens ab, so springt nichts
			var rest := 1.0 - smoothstep(0.0, 1.0, swing_t / maxf(float((keys[1] as Dictionary)["t"]), 0.001))
			if rest > 0.0:
				var first := _key_pose(keys, 0.0)
				w.origin += (_swing_from.origin - from_cam(first["p"])) * rest
				var dq := (_swing_from.basis.orthonormalized() * (first["b"] as Basis).inverse()).get_rotation_quaternion()
				w.basis = Basis(Quaternion.IDENTITY.slerp(dq, rest)) * w.basis
			w.origin += _shock
			w.basis = Basis(Vector3.RIGHT, _shock.z * 4.0) * w.basis
		else:
			kp = {"p": (rdy["p"] as Vector3) + Vector3(0, sin(sway_t * 1.4) * HandsBalance.MELEE_BREATH, 0), "b": _melee_basis(rdy["d"], rdy["e"])}
			if _windup_cur > 0.0:
				var wk: Dictionary = keys[1]
				var u := smoothstep(0.0, 1.0, _windup_cur)
				kp["p"] = (kp["p"] as Vector3).lerp(wk["p"], u)
				kp["b"] = Basis((kp["b"] as Basis).get_rotation_quaternion().slerp(_melee_basis(wk["d"], wk["e"]).get_rotation_quaternion(), u))
			w = Transform3D(kp["b"], from_cam(kp["p"]))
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
	return {"p": (a["p"] as Vector3).lerp(b["p"], k), "r": _lerp_rot(a["r"], b["r"], k), "f": a["f"], "s": 0.0, "j": j, "ik": lerpf(float(a["ik"]), float(b["ik"]), k),
		"e": (a["e"] as Vector3).lerp(b["e"], k) if a.has("e") and b.has("e") else a.get("e", b.get("e", Vector3.ZERO)), "el": lerpf(float(a.get("el", 0.0)), float(b.get("el", 0.0)), k)}


## Hand `side` am Griff `key` der Waffe, die im Bild bei `w` liegt.
func _hand_at(w: Transform3D, key: String, side: int, extra := Vector3.ZERO) -> Dictionary:
	var h := w * _hand_in_item(key, float(_wp.get("scale", 1.0)), extra)
	return {"p": h.origin, "r": _euler_deg(h.basis), "f": PackedFloat32Array([0.9, 0.9, 0.9, 0.9, 0.6]), "s": 0.0, "j": _grip_of(key, side), "ik": 1.0, "g": key}


## Gerades Handgelenk an der Schusswaffe (Rückmeldung des Spielers, 23.12.2026: „jeder hält die gerade“): Der Unterarm verlängert die Hand
## nach hinten, der Ellbogen folgt daraus. Vorher kam er steil von der Schulter hoch und das Handgelenk knickte nach vorn ab.
func _straight_arm(d: Dictionary, w: Transform3D) -> Dictionary:
	if not HandStyle.flag("real") or (weapon_hold != "pistol" and weapon_hold != "two_hand"):
		return d
	var back := (_arm_basis(d["r"]) * Vector3(0, 0, 1)).slerp((w.basis * Vector3(0, 0, 1)).normalized(), HandsBalance.ARM_IN_LINE)
	d["e"] = (d["p"] as Vector3) + (back + Vector3(0, -HandsBalance.ELBOW_SINK, 0)).normalized() * HandMesh.elbow_z()
	d["el"] = smoothstep(0.72, 0.93, back.z)          # nur solange die Waffe nach vorn zeigt: Beim Nachladen kippt sie, dann führt wieder die Schulter den Arm
	return d


## Waffe in der Hand: Pose beider Hände (ohne Zittern, Atmen und Glätten, das macht `_blend`).
func _weapon_pose(i: int) -> Dictionary:
	var wp := _wp
	var w := _weapon_frame()
	if i == 1:
		if stab.sabre <= 0.0 and not stab.gone:
			return _straight_arm(_hand_at(w, String(wp.get("r", "")), 1), w)
		var h := w * _hold_r()
		var key := String(wp.get("r_stab" if stab.sabre > 0.5 else "r", ""))
		var j := _grip_of(key, 1) if not stab.gone else HandGrip.from_curl(PackedFloat32Array([0.32, 0.38, 0.42, 0.46, 0.25]))       # geworfen: Die Hand ist offen
		return {"p": h.origin, "r": _euler_deg(h.basis), "f": PackedFloat32Array([0.9, 0.9, 0.9, 0.9, 0.6]), "s": 0.0, "j": j, "ik": 1.0, "g": key}
	# die freie Linke: unter dem Bild, beim Messer als lockere Deckung; sie weicht beim Ziehen und vor der Wand mit
	var dr := 1.0 - _draw_cur
	var eased := dr * dr * (3.0 - 2.0 * dr)
	var free := HandFight.resolve(HandFight.GUARD if _one_handed() else HandFight.REST, 0)
	if _one_handed():
		free["k"] = (free["k"] as Vector3) + HandsBalance.KNIFE_LEFT
	var idle := _fist_pose(free)
	var drop := Vector3(0.0, -0.34 * eased - HandsBalance.WALL_DROP * wall_amount, 0.12 * eased + HandsBalance.WALL_PULL_BACK * wall_amount)
	idle["p"] = (idle["p"] as Vector3) + drop
	idle["e"] = (idle["e"] as Vector3) + drop
	if _moves_new() and String(wp.get("l", "")) != "":
		var sup := Vector3.ZERO
		if _parts.has("Pump"):
			sup = (_parts["Pump"] as Node3D).position - ((_parts["Pump"] as Node3D).get_meta("rest") as Vector3)
		# Ziehen: Die Rechte holt die Waffe hoch, die Linke greift erst unterwegs dazu
		var both := _mix(idle, _straight_arm(_hand_at(w, String(wp["l"]), 0, sup), w), smoothstep(0.35, 0.9, _draw_cur))
		both["g"] = String(wp["l"])
		return motion.left_pose(w, both, wp)
	if _moves_new():
		if motion.run > 0.001:                        # Rennen: Der freie Arm pumpt mit, wie ohne Waffe
			idle = _mix(idle, _fist_pose(_stance(0, Mode.REST)), motion.run)
		if _one_handed():
			idle = motion.free_left(idle)
		return motion.left_pose(w, idle, wp)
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


## Zustand einer Hand ohne Übergang auf eine Haltung setzen.
func _snap(i: int, pose: Dictionary) -> void:
	cur_p[i] = pose["p"]
	cur_r[i] = pose["r"]
	cur_f[i] = (pose["f"] as PackedFloat32Array).duplicate()
	cur_j[i] = (pose.get("j", HandGrip.from_curl(pose["f"])) as PackedFloat32Array).duplicate()
	cur_ik[i] = float(pose.get("ik", 0.0))
	cur_e[i] = pose.get("e", cur_e[i])
	cur_el[i] = float(pose.get("el", 0.0))
	cur_s[i] = float(pose.get("sc", 1.0))
	cur_sh[i] = pose.get("sh", rest_shoulder(i))
	cur_grip[i] = 0.0
	cur_spread[i] = 0.0


## Schlagende Hand: Die Bahn aus `HandFight` gilt genau (keine Glättung, sonst käme die Faust nie am Fadenkreuz an). Sie beginnt
## dort, wo die Hand gerade ist; der Abstand zur Deckung klingt vor dem Treffer ab.
func _strike_hand(i: int, delta: float) -> void:
	var t := punch_t * HandFight.length(punch_kind, false)
	var home := HandFight.resolve(HandFight.REST if _throws_new() else HandFight.GUARD, i)       # nach dem Wurf fällt die Hand herunter, zum nächsten Ding
	var res := HandFight.strike_pose(punch_kind, i, t, _strike_landed, punch_depth, home, rest_shoulder(i), _vary)
	if punch_power > 0.0:
		res["s"] = float(res["s"]) + 0.08 * punch_power * (1.0 if t >= HandFight.hit_time(punch_kind) * 0.5 else 0.0) * (float(res["s"]) - 1.0) / 0.28
	res["k"] = (res["k"] as Vector3) + _shock
	var pose := _fist_pose(res)
	var holds := i == 1 and _throw_holds()
	if holds:
		pose["j"] = _grip_of(_carry_grip_key(1), 1)       # bis zum Loslassen bleibt die Hand am Ding
	var from: Dictionary = _strike_from[i]
	var at: Array = HandFight.data(punch_kind)["at"]
	var w := 1.0 - smoothstep(0.0, minf(maxf(float(at[0]), 0.1), float(at[1]) * 0.7), t)
	if float(from.get("t", 1.0)) > 0.0:
		w = 0.0                         # Standbild mitten im Schlag
	cur_p[i] = (pose["p"] as Vector3).lerp(from["p"], w)
	cur_r[i] = _euler_deg(Basis(_arm_basis(pose["r"]).get_rotation_quaternion().slerp(_arm_basis(from["r"]).get_rotation_quaternion(), w)))
	cur_e[i] = (pose["e"] as Vector3).lerp(from["e"], w)
	cur_s[i] = lerpf(float(pose["sc"]), float(from["s"]), w)
	cur_sh[i] = (pose["sh"] as Vector3).lerp(from["sh"], w)
	cur_el[i] = lerpf(1.0, float(from.get("el", 1.0)), w)
	cur_ik[i] = lerpf(cur_ik[i], 1.0, 1.0 - exp(-delta * 30.0))
	var k := 1.0 - exp(-delta * HandsBalance.STRIKE_CURL_RATE)
	_mix_fingers(i, pose["f"], pose["j"], 0.0, k)
	cur_grip[i] = lerpf(cur_grip[i], 0.0, k)
	grip_key[i] = ""


## Hand `i` aus der Aufnahme (`HandBox`): Schulter, Ellbogen, Handgelenk und Drehung gelten genau, nur die Finger schließen sich weich.
func _box_hand(i: int, delta: float) -> void:
	var a: Dictionary = box.out[i]
	var off := _shock * (1.0 if i == punch_side and punch_t >= 0.0 else 0.25)
	off.z += HandsBalance.WALL_PULL_BACK * wall_amount * 0.5 if punch_t < 0.0 else 0.0
	cur_p[i] = (a["w"] as Vector3) + off
	cur_e[i] = (a["e"] as Vector3) + off
	cur_sh[i] = (a["sh"] as Vector3) + off
	cur_r[i] = _euler_deg(Basis(a["q"] as Quaternion))
	cur_el[i] = 1.0
	cur_ik[i] = 1.0
	cur_s[i] = 1.0
	var k := 1.0 - exp(-delta * HandsBalance.STRIKE_CURL_RATE)
	var f := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0])
	_mix_fingers(i, f, HandBox.fist(), 0.0, k)
	cur_grip[i] = lerpf(cur_grip[i], 0.0, k)
	grip_key[i] = ""


func _mix_fingers(i: int, f: PackedFloat32Array, tj: PackedFloat32Array, spread: float, k: float) -> void:
	var cf: PackedFloat32Array = cur_f[i]
	for fi in 5:
		cf[fi] = lerpf(cf[fi], f[fi], k)
	cur_f[i] = cf
	cur_spread[i] = lerpf(cur_spread[i], spread, k)
	var cj: PackedFloat32Array = cur_j[i]
	if cj.size() != tj.size():
		cj = tj.duplicate()
	for q in tj.size():
		cj[q] = lerpf(cj[q], tj[q], k)
	cur_j[i] = cj


## Hand nach der neuen Bewegung setzen: Die Bahn gilt genau (Federn und Übergänge stecken schon darin), nur die Finger schließen sich weich.
func _place(i: int, pose: Dictionary, delta: float) -> void:
	var xf := motion.settle(i, pose["p"], _arm_basis(pose["r"]), cur_p[i], _arm_basis(cur_r[i]))
	var k := 1.0 - exp(-delta * 20.0)
	cur_p[i] = xf.origin
	cur_r[i] = _euler_deg(xf.basis)
	cur_e[i] = (cur_e[i] as Vector3).lerp(pose.get("e", cur_e[i]), k)
	cur_el[i] = lerpf(cur_el[i], float(pose.get("el", 0.0)), k)
	cur_s[i] = lerpf(cur_s[i], float(pose.get("sc", 1.0)), k)
	cur_sh[i] = (cur_sh[i] as Vector3).lerp(pose.get("sh", rest_shoulder(i)), k)
	cur_ik[i] = lerpf(cur_ik[i], float(pose.get("ik", 0.0)), k)
	grip_key[i] = String(pose.get("g", ""))
	_mix_fingers(i, pose["f"], pose["j"], float(pose["s"]), k)
	cur_grip[i] = lerpf(cur_grip[i], 0.0 if bool(pose.get("fist", false)) else 1.0, k)


func _blend(delta: float) -> void:
	var swinging := swing_t >= 0.0 or stab.active()
	var armed := mode == Mode.GUN and weapon_id != ""
	var rate := HandsBalance.BLEND_RATE
	if mode == Mode.BLOCK:
		rate = HandsBalance.BLEND_RATE_BLOCK
	elif punch_t >= 0.0 or charge > 0.0:
		rate = HandsBalance.BLEND_RATE_FIGHT
	var k := 1.0 - exp(-delta * rate)
	if swinging and armed:
		k = 1.0                         # Hieb: Die Schlüssel gelten genau, der Übergang steckt schon in der Bahn (`_weapon_frame`)
	var both := punch_t >= 0.0 and bool(HandFight.data(punch_kind).get("both", false))
	var boxing := box != null and box.drives()
	if box != null:
		if boxing:
			box.step(delta)
		else:
			box.idle(delta)
	for i in 2:
		if pins[i] != null and float((pins[i] as Dictionary)["w"]) > 0.0:
			continue                    # liegt auf einer Kante: `_apply` rechnet sie aus der Lage der Kamera
		if boxing:
			_box_hand(i, delta)
			continue
		if punch_t >= 0.0 and _strike_on and mode != Mode.GUN and (i == punch_side or both):
			_strike_hand(i, delta)
			continue
		if motion != null and smoke.active():
			var sp := smoke.pose(i)
			if not sp.is_empty():
				_place(i, sp, delta)
				continue
		if i == 1 and motion != null and motion.daily.active():
			_place(1, motion.daily.pose(), delta)
			continue
		var pose := _weapon_pose(i) if armed else _pose_for(i)
		var grabs := motion != null and motion.daily.reaching(i)
		if grabs:
			pose = motion.daily.reach_pose(i, pose)
		if armed and _moves_new():
			_place(i, pose, delta)
			continue
		var ki := k
		if swinging and armed and _one_handed() and i == 0:
			ki = 1.0 - exp(-delta * HandsBalance.BLEND_RATE_FIGHT)       # die freie Hand folgt weich
		if grabs:
			ki = 1.0 - exp(-delta * 26.0)
		var p: Vector3 = pose["p"]
		var r: Vector3 = pose["r"]
		var e: Vector3 = pose.get("e", cur_e[i])
		var off := Vector3.ZERO
		if not swinging and motion == null:
			# Atmen und Gehen: eine liegende Acht im Takt der Schritte. Mit Waffe bewegen sich beide Hände zusammen (sonst rutscht die
			# Stützhand am Griff), leere Hände gegengleich.
			var ph := 0.0 if armed else float(i) * PI
			var amp := walk_amount * lerpf(1.0, HandsBalance.SWAY_AIM, _aim_cur)
			off.y = sin(sway_t * HandsBalance.BREATHE_RATE + (0.0 if armed else i * 1.3)) * HandsBalance.BREATHE_AMP
			off.x = sin(bob + ph) * HandsBalance.WALK_SWING.x * amp
			off.y -= absf(sin(bob + ph * 0.5)) * HandsBalance.WALK_SWING.y * amp
			off.z = cos(bob * 2.0) * HandsBalance.WALK_SWING.z * amp
		if land_amount > 0.0 and motion == null:
			off.y -= HandsBalance.LAND_DIP * land_amount
			off.z += HandsBalance.LAND_DIP * 0.4 * land_amount
			r.x += HandsBalance.LAND_TILT * land_amount
		if bool(pose.get("exact", false)):
			ki = 1.0                    # beide Hände am Ding: Es schwingt und federt selbst, die Hände sitzen fest daran
			off = Vector3.ZERO
			r = pose["r"]
		elif not armed:
			off += _shock * (0.6 if mode == Mode.BLOCK else 0.25)
			if wall_amount > 0.0:
				off.z += HandsBalance.WALL_PULL_BACK * wall_amount * 0.5
				off.y -= HandsBalance.WALL_DROP * wall_amount * 0.6
		cur_p[i] = (cur_p[i] as Vector3).lerp(p + off, ki)
		cur_r[i] = _lerp_rot(cur_r[i], r, ki)
		cur_e[i] = (cur_e[i] as Vector3).lerp(e + off, ki)
		cur_el[i] = lerpf(cur_el[i], float(pose.get("el", 0.0)), ki)
		cur_s[i] = lerpf(cur_s[i], float(pose.get("sc", 1.0)), ki)
		cur_sh[i] = (cur_sh[i] as Vector3).lerp(pose.get("sh", rest_shoulder(i)), ki)
		grip_key[i] = String(pose.get("g", ""))
		_mix_fingers(i, pose["f"], pose["j"], float(pose["s"]), ki)
		cur_grip[i] = lerpf(cur_grip[i], 0.0 if bool(pose.get("fist", false)) else 1.0, ki)
		cur_ik[i] = lerpf(cur_ik[i], float(pose.get("ik", 0.0)), ki)


## Sicherung: Ist irgendein Zustand ungültig (NaN, unendlich), geht es mit der Ruhehaltung weiter statt mit unsichtbaren Händen
## (aus einem NaN rechnet jede Glättung wieder ein NaN, es käme nie zurück).
func _heal() -> void:
	var sane := is_finite(walk_amount) and is_finite(wall_amount) and is_finite(land_amount) and is_finite(_aim_cur) \
		and is_finite(recoil) and is_finite(recoil_dist) and is_finite(sway_t) and is_finite(bob) \
		and cam_rot.is_finite() and cam_pos.is_finite() and _shock.is_finite() and sway_rot.is_finite()
	if not sane:
		walk_amount = 0.0
		wall_amount = 0.0
		land_amount = 0.0
		_aim_cur = 0.0
		recoil = 0.0
		recoil_dist = 0.05
		bob = 0.0
		for field in ["cam_rot", "cam_pos", "_shock", "_shock_v", "_cam_v", "_cam_shock", "_cam_shock_v", "_cam_follow", "_cam_p", "_cam_pv", "sway_rot", "_sway_v"]:
			set(field, Vector3.ZERO)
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
		good = good and (cur_e[i] as Vector3).is_finite() and (cur_sh[i] as Vector3).is_finite() and is_finite(cur_el[i]) and is_finite(cur_s[i])
		if not good:
			_snap(i, _pose_for(i))


# --- Anwenden auf die Knoten ---

func _apply() -> void:
	# Stil mit Streckung: beim Zielen wandert die Anhebung so, dass die Mündung wieder genau auf Zielhöhe (`ads_y`) liegt
	var view := HandStyle.f("view")
	if view != 1.0:
		position.y = lerpf(HandStyle.f("lift"), float(_wp.get("ads_y", 0.0)) * (1.0 - view), _aim_shown())
	if HandsBalance.LOOK_SWAY and not free_view:
		basis = Basis.from_euler(sway_rot * (PI / 180.0)) * Basis.from_scale(Vector3(view, view, 1.0))
	var trem := tremor_amount()
	for i in 2:
		var arm := arms[i]
		var held_fast: bool = pins[i] != null and float((pins[i] as Dictionary)["w"]) > 0.0
		if held_fast:
			_place_pin(i)
		var jp := Vector3.ZERO
		var jr := Vector3.ZERO
		free_p[i] = Vector3.ZERO
		if trem > 0.0:
			var tt := sway_t * HandsBalance.TREMOR_RATE + float(i) * 2.1
			jp = Vector3(sin(tt) + 0.6 * sin(tt * 2.3), cos(tt * 1.17), sin(tt * 0.81)) * HandsBalance.TREMOR_AMP * trem
			jr = Vector3(cos(tt * 1.3), sin(tt * 0.9), sin(tt * 1.9)) * HandsBalance.TREMOR_ROT * trem
		if motion != null and not held_fast and mode != Mode.GUN and not (mode == Mode.CARRY and carry_two) and not (_strike_on and i == punch_side):
			var fo := motion.free_offset(i)
			var calm := 0.35 if mode == Mode.PHONE else 1.0
			free_p[i] = (fo[0] as Vector3) * calm
			jp += free_p[i]
			jr += (fo[1] as Vector3) * calm
		arm.position = cur_p[i] + jp
		arm.basis = _arm_basis(cur_r[i] + jr).scaled(Vector3.ONE * HandsBalance.ARM_SCALE * float(cur_s[i]))     # `basis` setzt auch den Maßstab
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
	if joint_glow != null:
		joint_glow.visible = not smoke.active() or smoke.lit          # vor dem Anzünden glimmt nichts
	if prop_joint != null and prop_joint.visible and joint_glow != null:
		if _glow_mat == null:
			_glow_mat = StandardMaterial3D.new()
			_glow_mat.albedo_color = Color(1.0, 0.45, 0.12)
			_glow_mat.emission_enabled = true
			_glow_mat.emission = Color(1.0, 0.4, 0.1)
		if joint_glow.material_override != _glow_mat:
			joint_glow.material_override = _glow_mat       # auch nach `set_look` (die Arme wurden neu gebaut)
		_glow_mat.emission_energy_multiplier = 2.0 + sin(sway_t * 5.0) * 0.8
		if motion != null:                     # beim Ziehen glimmt er auf
			_glow_mat.emission_energy_multiplier = lerpf(0.7, 3.4, motion.daily.glow) + sin(sway_t * 11.0) * 0.15
			if smoke.active():                 # Auftrag 66: tiefes Orange, das beim Zug auflodert, sonst dunkel verascht
				_glow_mat.albedo_color = Color(0.42, 0.2, 0.12).lerp(Color(1.0, 0.36, 0.06), smoke.glow)
				_glow_mat.emission = Color(1.0, 0.24, 0.03)
				_glow_mat.emission_energy_multiplier = lerpf(0.25, 1.7, smoke.glow) + sin(sway_t * 11.0) * 0.08


## Gelenke des Arms `i` im Raum der Hände: [Schulter, Ellbogen, Handgelenk] (Prüf- und Bildskripte).
func arm_joints(i: int) -> Array[Vector3]:
	var hb := arms[i].basis.orthonormalized()
	var wrist := arms[i].position
	return [cur_sh[i], wrist + hb * fores[i].basis * Vector3(0, 0, HandMesh.elbow_z() * float(cur_s[i])), wrist]


## Arm aus Schulter und Hand: Der Ellbogen hängt unten außen, der Unterarm zeigt von der Hand dorthin, und das Handgelenk
## knickt nur so weit, wie ein echtes kann (zur Seite weniger als auf und ab). Mit `cur_ik` 0 bleibt der Unterarm starr an der
## Hand wie früher (Ruhe, Fäuste), und der Oberarm zeigt in die feste Richtung `ELBOW_DIR`.
func _solve_arm(i: int) -> void:
	var sx := -1.0 if i == 0 else 1.0
	var hb := arms[i].basis.orthonormalized()
	var wrist := arms[i].position
	var dir := Vector3(0, 0, 1)
	var l2 := HandMesh.elbow_z() * float(cur_s[i])
	var sh: Vector3 = cur_sh[i]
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
		var reach := (l1 + l2) * (0.97 if cur_el[i] < 1.0 or box == null else 1.3)      # Aufnahme: Der Rumpf ist außer Bild, der Oberarm darf länger sein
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
		var elbow := (sh + n * along + side * out).lerp(cur_e[i], cur_el[i])       # Fäuste geben den Ellbogen selbst vor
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
	# Faust: Der Oberarm endet kurz hinter der Schulter (sonst liefe er am Kopf vorbei wieder ins Bild) und biegt weich aus dem Unterarm heraus
	var w: float = k * float(cur_el[i])
	var long := lerpf(HandsBalance.UPPER_LEN, minf((to_shoulder.length() + HandsBalance.UPPER_OVER) / float(cur_s[i]), HandsBalance.UPPER_LEN), w)
	if sleeves[i] != null:
		var elbow_at := wrist + hb * dir * l2
		(sleeves[i] as HandSleeve).update(wrist, elbow_at, elbow_at + up_dir * clampf(to_shoulder.length(), 0.2, 0.6), hb * Basis(q))
		upper_len[i] = long
		return
	(uppers[i].get_node("Elbow") as Node3D).scale = Vector3.ONE * lerpf(1.0, 0.9, w)       # im Bogen verschwindet die Kugel im Schlauch
	_bend_upper(i, uppers[i].basis.inverse() * Vector3(0, 0, 1), long, HandsBalance.ELBOW_BEND * w)


## Oberarm als Bogen: beginnt am Ellbogen in Richtung `start` (Verlängerung des Unterarms, Raum des Oberarms), `bend` weit (m), und läuft
## dann zur Schulter (`length` auf der Z-Achse). `bend` 0 = gerade.
func _bend_upper(i: int, start: Vector3, length: float, bend: float) -> void:
	upper_len[i] = length
	var tube := tubes[i] as Skeleton3D
	if tube == null:
		return
	var p1 := start * bend if bend > 0.0001 else Vector3(0, 0, length * 0.5)
	var p2 := Vector3(0, 0, length)
	var last := Vector3(0, 0, 1)
	var q := Quaternion.IDENTITY
	for n in HandsBalance.UPPER_RINGS.size():
		var u := float(HandsBalance.UPPER_RINGS[n])
		var tan_v := (p1 * (1.0 - u) + (p2 - p1) * u).normalized()
		if last.dot(tan_v) > -0.999:
			q = Quaternion(last, tan_v) * q              # mitgeführt, damit der Stoff sich nicht verdreht
		last = tan_v
		tube.set_bone_pose_position(n, p1 * 2.0 * u * (1.0 - u) + p2 * u * u)
		tube.set_bone_pose_rotation(n, q)


## Schlauch des Oberarms: Ringe um die Z-Achse, jeder an seinem Knochen, hinten zu.
static func _tube_mesh(thick: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := HandsBalance.UPPER_RINGS.size()
	for n in rings:
		var r := lerpf(HandsBalance.UPPER_START_R, HandsBalance.UPPER_END_R, float(HandsBalance.UPPER_RINGS[n])) * thick
		for j in segs:
			var a := TAU * j / segs
			st.set_bones(PackedInt32Array([n, 0, 0, 0]))
			st.set_weights(PackedFloat32Array([1, 0, 0, 0]))
			st.set_normal(Vector3(cos(a), sin(a), 0))
			st.set_color(Color.WHITE)
			st.add_vertex(Vector3(cos(a) * r, sin(a) * r, float(HandsBalance.UPPER_RINGS[n]) * HandsBalance.UPPER_LEN))
	for n in rings - 1:
		for j in segs:
			var a0 := n * segs + j
			var a1 := n * segs + (j + 1) % segs
			for v in [a0, a0 + segs, a1, a1, a0 + segs, a1 + segs]:
				st.add_index(v)
	# Deckel hinten mit eigenen Ecken (die Normale zeigt nach hinten)
	for j in segs:
		var a := TAU * j / segs
		st.set_bones(PackedInt32Array([rings - 1, 0, 0, 0]))
		st.set_weights(PackedFloat32Array([1, 0, 0, 0]))
		st.set_normal(Vector3(0, 0, 1))
		st.set_color(Color.WHITE)
		st.add_vertex(Vector3(cos(a), sin(a), 0) * HandsBalance.UPPER_END_R * thick + Vector3(0, 0, HandsBalance.UPPER_LEN))
	for j in range(1, segs - 1):
		for v in [rings * segs, rings * segs + j + 1, rings * segs + j]:
			st.add_index(v)
	return st.commit()


## Waffe: Lage in der Hand und bewegliche Teile (Schlitten/Verschluss, Hammer, Trommel, Pumpe, Magazin).
## Waffe im Raum der Hände, so wie sie gerade in der rechten Hand liegt (ohne Maßstab).
func _held_xf() -> Transform3D:
	return Transform3D(arms[1].basis.orthonormalized(), arms[1].position) * _hold_r().affine_inverse()


func _apply_weapon_pose() -> void:
	if weapon_node == null or weapon_mount == null:
		return
	var xf := _mount_xf()
	weapon_mount.transform = xf
	weapon_node.visible = mode == Mode.GUN and (gun_drawn or _holstering) and not stab.gone
	if _moves_new():
		weapon_node.visible = weapon_node.visible and _draw_cur > 0.12       # erst greifen, dann ziehen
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
	if _moves_new():
		slide_z = motion.slide(back)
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
		if _moves_new():
			var off := motion.mag_xf(_held_xf(), Transform3D(arms[0].basis.orthonormalized(), arms[0].position), _wp)
			mg.transform = off * Transform3D(Basis.IDENTITY, mg.get_meta("rest"))
			mg.visible = motion.mag_visible()
	if _moves_new() and motion.loading.loader != null:
		motion.loading.place(_held_xf(), Transform3D(arms[0].basis.orthonormalized(), arms[0].position), _wp, motion.reload_t, kind)
	if _parts.has("Hammer"):
		var hm := _parts["Hammer"] as Node3D
		var cocked := 1.0 - clampf(recoil * 2.0, 0.0, 1.0)
		if _moves_new():
			cocked = motion.hammer()
		hm.rotation.x = deg_to_rad(-38.0) * cocked
	if _parts.has("Cylinder"):
		var cy := _parts["Cylinder"] as Node3D
		var open := 0.0
		if t >= 0.0 and kind == "cylinder":
			open = smoothstep(0.1, 0.24, t) * (1.0 - smoothstep(0.7, 0.84, t))
		cy.rotation.z = lerp_angle(cy.rotation.z, deg_to_rad(_cyl_angle), 0.45)
		if _moves_new():
			cy.position = CYL_HOME + HandReload.CYL_SWING * motion.loading.cylinder_open(motion.reload_t)
			cy.rotation.y = 0.0
		else:
			cy.position.x = -0.038 * open
			cy.rotation.y = deg_to_rad(-34.0) * open
	if _parts.has("Pump"):
		var pu := _parts["Pump"] as Node3D
		var pz := 0.0
		if _rack_t >= 0.0:
			pz = back * sin(clampf(_rack_t, 0.0, 1.0) * PI)       # Pumpe zurück und wieder vor
		if t >= 0.82 and t < 0.97 and kind == "shells":
			pz = back * sin((t - 0.82) / 0.15 * PI)
		if _moves_new():
			pz = back * motion.pump_path(_rack_t)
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
		var length := float(upper_len[i]) * sc
		var origin := xf.origin
		# Endkappe: Mittelpunkt und Rand
		var end := origin + dir * length
		var side := dir.cross(Vector3.UP).normalized()
		var up_v := dir.cross(side).normalized()
		var r_end := HandsBalance.UPPER_END_R * xf.basis.x.length()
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

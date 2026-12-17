class_name Hands
extends Node3D
## Zwei Hände in Ego-Sicht: Unterarm mit Ärmel, Handfläche, Finger und Daumen aus flach schattierten Quadern.
## Haltungen: Ruhe, Deckung, Schlag (abwechselnd links und rechts), Übergabe (offene Hand mit Ware oder Geld), Joint.
## Alles wird aus Zahlen gerechnet (kein Modell, keine Animationsdatei). Sitzt als Kind der Kamera.

enum Mode { REST, GUARD, BLOCK, HANDOVER, JOINT, GUN }

const SKIN := Color(0.7, 0.52, 0.41)
const SLEEVE := Color(0.24, 0.29, 0.2)
const CUFF := Color(0.36, 0.4, 0.3)
const ARM_SCALE := 1.32          # Hände wirken in Ego-Sicht größer als in echt, das liest sich besser
const HAND_LIFT := 0.06         # Eigenhelligkeit der Hände: abends bleiben Haut und Ärmel lesbar (Shader `hand`)
const UPPER_END_R := 0.088
const UPPER_LEN := 0.95          # Oberarm hinter dem Unterarm (Länge vor ARM_SCALE): Der Ansatz liegt immer außerhalb des Bildes
const ELBOW_DIR := Vector3(0.18, -0.8, 0.57)    # Richtung des Oberarms im Kamerabild: nach unten und zur Kamera hin, leicht nach außen
const GUN_AIM_SHIFT := Vector3(-0.145, 0.075, 0.05)   # beim Zielen wandert die Waffe zur Bildmitte (rechte Hand, Versatz zur Hüfthaltung)
const GUN_RECOIL_DEG := 9.0       # so weit kippt die Hand beim Rückstoß nach oben
const GUN_FLASH_TIME := 0.06
const GUN_COLORS := {"slide": Color(0.17, 0.18, 0.21), "frame": Color(0.36, 0.37, 0.4), "grip": Color(0.07, 0.07, 0.08), "sight": Color(0.62, 0.62, 0.58), "mag": Color(0.1, 0.1, 0.11)}
const GUN_LIFT := 0.3             # Eigenhelligkeit der Waffe: nachts bleibt sie lesbar
const GUN_HOLD := Vector3(-0.072, -0.045, -0.085)    # Ort der Waffe im Maßstab des Arms (Griff in der Faust)
const GUN_GRIP_TILT := 15.0       # Griff ist so viele Grad nach hinten geneigt
const GUN_YAW_HIP := 30.0         # aus der Hüfte zeigt der Lauf so viele Grad zur Bildmitte
const GUN_YAW_AIM := 0.0
const GUN_DRAW_TIME := 0.3        # Ziehen und Wegstecken in Sekunden
const GUN_SUPPORT_FOLLOW := 0.9  # so stark folgt die Stützhand dem Zielen
const GUN_SCALE := 1.3           # die Waffe ist größer als echt, so liest sie sich in Ego-Sicht
const GUN_SLIDE_BACK := 0.034     # so weit läuft der Schlitten beim Schuss zurück
const GUARD_HOLD := 2.2        # so lange bleiben die Fäuste nach einem Schlag oben

# Haltung je Hand: Handgelenk-Ort (rechte Hand, linke wird gespiegelt), Winkel in Grad (Nicken, Gieren, Rollen), Krümmung 0..1
const POSE_REST := {"p": Vector3(0.25, -0.37, -0.38), "r": Vector3(32, 8, -14), "c": 0.5}
const POSE_GUARD := {"p": Vector3(0.17, -0.22, -0.48), "r": Vector3(46, 14, -70), "c": 1.0}
const POSE_PUNCH := {"p": Vector3(0.05, -0.13, -0.66), "r": Vector3(8, 3, -60), "c": 1.0}
const POSE_BLOCK := {"p": Vector3(0.09, -0.04, -0.42), "r": Vector3(64, 26, -76), "c": 1.0}
const POSE_HAND := {"p": Vector3(0.13, -0.2, -0.5), "r": Vector3(14, 8, 172), "c": 0.1}
const POSE_GUN := {"p": Vector3(0.2, -0.22, -0.46), "r": Vector3(3, 3, -88), "c": 0.95}
const POSE_GUN_SUPPORT := {"p": Vector3(-0.065, -0.235, -0.4), "r": Vector3(40, 10, -78), "c": 0.9}   # linke Hand umfasst die rechte von unten
const POSE_JOINT := {"p": Vector3(0.03, -0.1, -0.32), "r": Vector3(66, 14, -58), "c": 0.62}

var mode := Mode.REST
var arms: Array[Node3D] = []           # 0 links, 1 rechts
var uppers: Array[Node3D] = []         # Oberarm je Hand (hinter dem Ellbogen, zeigt aus dem Bild heraus)
var fingers: Array = [[], []]          # je Hand: Liste von [Gelenk1, Gelenk2]
var thumbs: Array[Node3D] = []
var thumb_tips: Array[Node3D] = []
var cur_p: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var cur_r: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var cur_c: Array[float] = [0.3, 0.3]
var punch_t := -1.0
var punch_side := 1
var punch_len := 0.3
var guard_time := 0.0
var handover_left := 0.0
var joint_left := 0.0
var blocking := false
var sway_t := 0.0
var walk_amount := 0.0
var bob := 0.0
var prop_cash: Node3D
var prop_goods: Node3D
var prop_joint: Node3D
var prop_gun: Node3D
var gun_flash: Node3D
var gun_slide: Node3D
var gun_mag: Node3D
var gun_drawn := false              # Waffe in der Hand (der Spieler setzt es über `set_gun`)
var aim_amount := 0.0               # 0 Hüfte, 1 Visier (Zielen)
var recoil := 0.0                   # 1 direkt nach dem Schuss, fällt schnell auf 0
var recoil_dist := 0.05             # Weg der Hand nach hinten bei vollem Rückstoß
var reload_progress := -1.0         # 0..1 beim Nachladen, sonst −1
var _flash_t := 0.0
var _draw_cur := 0.0                # 0 weggesteckt (unter dem Bild), 1 in der Hand
var _holstering := false
var _aim_cur := 0.0
var joint_glow: MeshInstance3D
var punched_at := 0.0        # Zeit des Treffers im Schlag (0..1), für den Spieler
var _light: OmniLight3D
var _glow_mat: StandardMaterial3D


func _ready() -> void:
	for side in 2:
		var arm := _build_arm(side)
		add_child(arm)
		arms.append(arm)
	_light = OmniLight3D.new()
	_light.light_cull_mask = 2
	_light.omni_range = 2.5
	_light.light_energy = 1.3
	_light.light_color = Color(1.0, 0.92, 0.82)
	_light.shadow_enabled = false
	_light.position = Vector3(0.0, 0.25, 0.3)
	add_child(_light)
	for i in 2:
		var pose := _pose_for(i)
		cur_p[i] = pose["p"]
		cur_r[i] = pose["r"]
		cur_c[i] = pose["c"]
	_apply()


func _mat(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Mats.shader("hand")
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("lift", HAND_LIFT)
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(color)
	mi.position = pos
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, top: float, bottom: float, length: float, pos: Vector3, color: Color, segments := 6) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = length
	cm.radial_segments = segments
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(color)
	mi.position = pos
	mi.rotation = Vector3(deg_to_rad(90), 0, 0)    # Länge entlang Z
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _sphere(parent: Node3D, radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	mi.material_override = _mat(color)
	mi.position = pos
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Eine Hand: Ursprung am Handgelenk, Finger zeigen nach −Z, der Unterarm liegt nach +Z (zur Kamera hin).
func _build_arm(side: int) -> Node3D:
	var sx := -1.0 if side == 0 else 1.0
	var arm := Node3D.new()
	arm.name = "ArmL" if side == 0 else "ArmR"
	# Ärmel (nach hinten dicker) und Manschette
	_cyl(arm, 0.05, 0.064, 0.3, Vector3(0, 0, 0.21), SLEEVE)
	_cyl(arm, 0.056, 0.056, 0.05, Vector3(0, 0, 0.055), CUFF)
	# Ellbogen und Oberarm: geschlossene Körper, die nach unten aus dem Bild laufen (Richtung wird in `_apply` gesetzt)
	var elbow := _sphere(arm, 0.066, Vector3(0, 0, 0.36), SLEEVE)
	elbow.name = "Elbow"
	var upper := Node3D.new()
	upper.name = "Upper"
	upper.position = Vector3(0, 0, 0.36)
	arm.add_child(upper)
	_cyl(upper, 0.064, UPPER_END_R, UPPER_LEN, Vector3(0, 0, UPPER_LEN * 0.5), SLEEVE)
	uppers.append(upper)
	# Handgelenk bis Handfläche
	_cyl(arm, 0.033, 0.035, 0.05, Vector3(0, 0, 0.0), SKIN)
	_box(arm, Vector3(0.094, 0.042, 0.09), Vector3(0, 0.002, -0.066), SKIN)
	# vier Finger, je zwei Glieder
	var list: Array = []
	var xs := [-0.035, -0.0117, 0.0117, 0.035]
	var lens := [0.034, 0.04, 0.038, 0.03]
	for i in 4:
		var j1 := Node3D.new()
		j1.position = Vector3(xs[i], 0.0, -0.11)
		arm.add_child(j1)
		_box(j1, Vector3(0.023, 0.024, lens[i]), Vector3(0, 0, -lens[i] * 0.5), SKIN)
		var j2 := Node3D.new()
		j2.position = Vector3(0, 0, -lens[i])
		j1.add_child(j2)
		_box(j2, Vector3(0.021, 0.021, lens[i] * 0.8), Vector3(0, 0, -lens[i] * 0.4), SKIN)
		list.append([j1, j2])
	fingers[side] = list
	# Daumen an der Innenseite
	var th := Node3D.new()
	th.position = Vector3(-sx * 0.05, -0.006, -0.065)
	th.rotation = Vector3(0, sx * deg_to_rad(28), 0)
	arm.add_child(th)
	_box(th, Vector3(0.026, 0.026, 0.042), Vector3(0, 0, -0.021), SKIN)
	var th2 := Node3D.new()
	th2.position = Vector3(0, 0, -0.042)
	th.add_child(th2)
	_box(th2, Vector3(0.024, 0.024, 0.03), Vector3(0, 0, -0.015), SKIN)
	thumbs.append(th)
	thumb_tips.append(th2)
	if side == 1:
		# Requisiten der rechten Hand: Geldbündel, Tütchen, Joint
		prop_cash = Node3D.new()
		prop_cash.position = Vector3(0, 0.03, -0.1)
		_box(prop_cash, Vector3(0.07, 0.02, 0.11), Vector3(0, 0, 0), Color(0.42, 0.55, 0.38))
		_box(prop_cash, Vector3(0.072, 0.008, 0.03), Vector3(0, 0.012, 0), Color(0.82, 0.78, 0.6))
		prop_cash.visible = false
		arm.add_child(prop_cash)
		prop_goods = Node3D.new()
		prop_goods.position = Vector3(0, 0.035, -0.09)
		_box(prop_goods, Vector3(0.07, 0.028, 0.085), Vector3(0, 0, 0), Color(0.86, 0.88, 0.82))
		_box(prop_goods, Vector3(0.05, 0.03, 0.05), Vector3(0, 0.004, 0), Color(0.42, 0.62, 0.28))
		prop_goods.visible = false
		arm.add_child(prop_goods)
		prop_joint = Node3D.new()
		prop_joint.position = Vector3(-0.02, 0.0, -0.1)
		prop_joint.rotation = Vector3(0, deg_to_rad(80), 0)
		_cyl(prop_joint, 0.007, 0.007, 0.09, Vector3(0, 0.0, 0), Color(0.92, 0.9, 0.84), 6)
		joint_glow = _cyl(prop_joint, 0.0075, 0.0075, 0.012, Vector3(0, 0, -0.05), Color(1.0, 0.5, 0.15), 6)
		prop_joint.visible = false
		arm.add_child(prop_joint)
		_build_gun(arm)
	return arm


## Pistole aus einfachen Formen in der rechten Hand. Maße in m, Waffe selbst: Lauf nach −Z, oben +Y, Seite +X.
## Teile: Schlitten (dunkel, mit Rillen, Auswurffenster, Kimme und Korn, Laufspitze), Griffstück (heller, mit Abzugsbügel
## und Abzug), schräger Griff (15 Grad) mit Rillen, Magazin mit Boden. Schlitten und Magazin sind eigene Knoten
## (Rückstoß, Nachladen). `prop_gun` ist um 90 Grad gerollt, damit „oben“ der Waffe bei der gerollten Hand nach oben zeigt;
## die Drehung zur Bildmitte (Gieren) setzt `_apply` je nach Zielen.
func _gmat(color: Color) -> ShaderMaterial:
	var m := _mat(color)
	m.set_shader_parameter("lift", GUN_LIFT)
	return m


func _gbox(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := _box(parent, size, pos, color)
	mi.material_override = _gmat(color)
	return mi


func _build_gun(arm: Node3D) -> void:
	prop_gun = Node3D.new()
	prop_gun.name = "Pistole"
	prop_gun.position = GUN_HOLD
	arm.add_child(prop_gun)
	var slide_c: Color = GUN_COLORS["slide"]
	var frame_c: Color = GUN_COLORS["frame"]
	var dark_c: Color = GUN_COLORS["grip"]
	var sight_c: Color = GUN_COLORS["sight"]
	# Griffstück (heller als der Schlitten) mit Abzugsbügel und Abzug
	_gbox(prop_gun, Vector3(0.028, 0.022, 0.15), Vector3(0, 0.0, -0.045), frame_c)
	_gbox(prop_gun, Vector3(0.01, 0.034, 0.009), Vector3(0, -0.024, -0.062), frame_c)       # Bügel vorn
	_gbox(prop_gun, Vector3(0.01, 0.009, 0.05), Vector3(0, -0.039, -0.04), frame_c)         # Bügel unten
	_gbox(prop_gun, Vector3(0.008, 0.02, 0.008), Vector3(0, -0.02, -0.018), dark_c)         # Abzug
	# Schlitten als eigener Knoten
	gun_slide = Node3D.new()
	gun_slide.position = Vector3(0, 0.028, 0)
	prop_gun.add_child(gun_slide)
	_gbox(gun_slide, Vector3(0.031, 0.034, 0.19), Vector3(0, 0, -0.06), slide_c)
	_gbox(gun_slide, Vector3(0.016, 0.006, 0.19), Vector3(0, 0.019, -0.06), frame_c.lerp(slide_c, 0.5))   # Oberkante heller
	for k in 5:
		_gbox(gun_slide, Vector3(0.033, 0.028, 0.004), Vector3(0, 0, 0.003 + 0.007 * k), dark_c)   # Rillen hinten
	_gbox(gun_slide, Vector3(0.012, 0.004, 0.045), Vector3(0.007, 0.0185, -0.045), dark_c)        # Auswurffenster
	_gbox(gun_slide, Vector3(0.007, 0.01, 0.012), Vector3(-0.011, 0.022, 0.028), sight_c)          # Kimme links
	_gbox(gun_slide, Vector3(0.007, 0.01, 0.012), Vector3(0.011, 0.022, 0.028), sight_c)           # Kimme rechts
	_gbox(gun_slide, Vector3(0.006, 0.011, 0.01), Vector3(0, 0.0225, -0.148), Color(0.92, 0.92, 0.86))   # Korn (hell)
	_gbox(gun_slide, Vector3(0.016, 0.016, 0.012), Vector3(0, -0.004, -0.161), frame_c.lerp(sight_c, 0.35))   # Laufspitze
	_gbox(gun_slide, Vector3(0.009, 0.009, 0.004), Vector3(0, -0.004, -0.1675), Color(0.01, 0.01, 0.012))    # Mündung (dunkles Loch)
	# Griff, 15 Grad nach hinten geneigt
	var grip := Node3D.new()
	grip.name = "Griff"
	grip.position = Vector3(0, -0.008, 0.012)
	grip.rotation = Vector3(deg_to_rad(-GUN_GRIP_TILT), 0, 0)
	prop_gun.add_child(grip)
	_gbox(grip, Vector3(0.032, 0.088, 0.044), Vector3(0, -0.044, 0), frame_c)
	for k in 5:
		_gbox(grip, Vector3(0.034, 0.005, 0.046), Vector3(0, -0.018 - 0.012 * k, 0), dark_c)      # Rillen
	gun_mag = Node3D.new()
	gun_mag.position = Vector3.ZERO
	grip.add_child(gun_mag)
	_gbox(gun_mag, Vector3(0.026, 0.08, 0.036), Vector3(0, -0.05, 0), dark_c)                   # Magazin (steckt im Griff)
	_gbox(gun_mag, Vector3(0.036, 0.011, 0.048), Vector3(0, -0.093, 0.002), GUN_COLORS["mag"])   # Magazinboden
	gun_flash = Node3D.new()
	gun_flash.position = Vector3(0, 0.024, -0.178)
	var fm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.09
	sm.radial_segments = 6
	sm.rings = 3
	fm.mesh = sm
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.86, 0.5)
	fm.material_override = fmat
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fm.layers = 2
	fm.scale = Vector3(1, 1, 1.8)
	gun_flash.add_child(fm)
	var li := OmniLight3D.new()
	li.light_color = Color(1.0, 0.82, 0.55)
	li.light_energy = 5.0
	li.omni_range = 9.0
	li.shadow_enabled = false
	gun_flash.add_child(li)
	gun_flash.visible = false
	prop_gun.add_child(gun_flash)
	prop_gun.visible = false


func _pose_for(i: int) -> Dictionary:
	var right := i == 1
	var base: Dictionary = POSE_REST
	match mode:
		Mode.GUARD:
			base = POSE_GUARD
		Mode.BLOCK:
			base = POSE_BLOCK
		Mode.HANDOVER:
			base = POSE_HAND if right else POSE_REST
		Mode.JOINT:
			base = POSE_JOINT if right else POSE_GUARD
		Mode.GUN:
			base = POSE_GUN if right else POSE_GUN_SUPPORT
	var p: Vector3 = base["p"]
	var r: Vector3 = base["r"]
	var c: float = base["c"]
	if not right:
		p = Vector3(-p.x, p.y, p.z)
		r = Vector3(r.x, -r.y, -r.z)
	return {"p": p, "r": r, "c": c}


## Schlag mit der angegebenen Hand (0 links, 1 rechts). Gibt die Dauer zurück.
func punch(side: int) -> float:
	punch_t = 0.0
	punch_side = side
	guard_time = GUARD_HOLD
	return punch_len


## Waffe ziehen oder wegstecken (die Hände wandern weich dorthin).
func set_gun(on: bool) -> void:
	gun_drawn = on
	if on:
		mode = Mode.GUN
		punch_t = -1.0
		_holstering = false
	elif mode == Mode.GUN and _draw_cur > 0.0:
		_holstering = true            # die Waffe wandert erst nach unten aus dem Bild, dann geht es zurück in die Ruhe


## Zielen (1) oder aus der Hüfte (0).
func set_aim(amount: float) -> void:
	aim_amount = clampf(amount, 0.0, 1.0)


## Rückstoß und Mündungsfeuer eines Schusses. `distance` ist der Weg der Hand nach hinten in m.
func fire_kick(distance := 0.05) -> void:
	recoil = 1.0
	recoil_dist = distance
	_flash_t = GUN_FLASH_TIME
	if gun_flash != null:
		gun_flash.visible = true


## Fortschritt des Nachladens 0..1 (Waffe kippt, Hand wandert nach unten); −1 = nicht am Nachladen.
func set_reload(progress: float) -> void:
	reload_progress = progress


func start_handover(duration: float, goods := true) -> void:
	mode = Mode.HANDOVER
	handover_left = duration
	prop_goods.visible = goods
	prop_cash.visible = not goods


func start_joint(duration: float) -> void:
	mode = Mode.JOINT
	joint_left = duration
	prop_joint.visible = true


func is_busy() -> bool:
	return mode == Mode.HANDOVER or mode == Mode.JOINT


func update_motion(delta: float, move_speed: float, bob_phase: float, block_held: bool) -> void:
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
	_draw_cur = move_toward(_draw_cur, 1.0 if gun_drawn else 0.0, delta / GUN_DRAW_TIME)
	if _holstering and _draw_cur <= 0.0:
		_holstering = false
		mode = Mode.REST
	recoil = move_toward(recoil, 0.0, delta * 9.0)
	_aim_cur = move_toward(_aim_cur, aim_amount if mode == Mode.GUN else 0.0, delta * 7.0)
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0 and gun_flash != null:
			gun_flash.visible = false
	if prop_gun != null:
		prop_gun.visible = mode == Mode.GUN
	_blend(delta)
	_apply()


func _blend(delta: float) -> void:
	var k := 1.0 - exp(-delta * (22.0 if mode == Mode.BLOCK or punch_t >= 0.0 else 12.0))
	for i in 2:
		var pose := _pose_for(i)
		var p: Vector3 = pose["p"]
		var r: Vector3 = pose["r"]
		var c: float = pose["c"]
		# Schlag: wirft die schlagende Hand vor und zurück
		if punch_t >= 0.0 and i == punch_side:
			var t := punch_t
			var f := sin(clampf(t / 0.45, 0.0, 1.0) * PI * 0.5) if t < 0.45 else cos(clampf((t - 0.45) / 0.55, 0.0, 1.0) * PI * 0.5)
			var pp: Dictionary = POSE_PUNCH
			var pv: Vector3 = pp["p"]
			var rv: Vector3 = pp["r"]
			if i == 0:
				pv = Vector3(-pv.x, pv.y, pv.z)
				rv = Vector3(rv.x, -rv.y, -rv.z)
			p = p.lerp(pv, f)
			r = r.lerp(rv, f)
			c = 1.0
			cur_p[i] = p
			cur_r[i] = r
			cur_c[i] = c
			continue
		if mode == Mode.GUN:
			# Waffe: ziehen von unten, beim Zielen zur Mitte, Rückstoß nach hinten und oben, Nachladen mit dem Magazin
			var dr := 1.0 - _draw_cur
			var eased := dr * dr * (3.0 - 2.0 * dr)
			p.y -= 0.34 * eased
			p.z += 0.12 * eased
			r.x += 38.0 * eased
			p += GUN_AIM_SHIFT * _aim_cur * (1.0 if i == 1 else GUN_SUPPORT_FOLLOW)
			p.z += recoil_dist * recoil
			r.x += GUN_RECOIL_DEG * recoil
			if reload_progress >= 0.0:
				var w := sin(clampf(reload_progress, 0.0, 1.0) * PI)
				p.y += 0.05 * w
				p.x += (0.03 * w) if i == 1 else (-0.02 * w)
				r.x += 20.0 * w
				r.z += (-12.0 * w) if i == 1 else 0.0
				if i == 0:
					# die Stützhand greift zum Griff, um das Magazin zu wechseln
					var m := smoothstep(0.1, 0.3, reload_progress) * (1.0 - smoothstep(0.7, 0.9, reload_progress))
					p.x += 0.07 * m
					p.y -= 0.05 * m
		# Gehen: Hände schwingen leicht, Atmen im Stand
		var breathe := sin(sway_t * 1.7 + i * 1.3) * 0.004
		p.y += breathe + sin(bob * 2.0 + i * PI) * 0.012 * walk_amount
		p.x += sin(bob + i * PI) * 0.01 * walk_amount
		p.z += cos(bob * 2.0 + i * PI) * 0.01 * walk_amount
		cur_p[i] = cur_p[i].lerp(p, k)
		cur_r[i] = cur_r[i].lerp(r, k)
		cur_c[i] = lerpf(cur_c[i], c, k)


func _apply() -> void:
	for i in 2:
		var arm := arms[i]
		arm.scale = Vector3.ONE * ARM_SCALE
		arm.position = cur_p[i]
		arm.basis = Basis.from_euler(Vector3(deg_to_rad(cur_r[i].x), deg_to_rad(cur_r[i].y), deg_to_rad(cur_r[i].z)), EULER_ORDER_YXZ)
		# Oberarm im Kamerabild nach unten richten, egal wie der Unterarm gedreht ist (Deckung rollt ihn um 70 Grad)
		var want := Vector3(ELBOW_DIR.x * (-1.0 if i == 0 else 1.0), ELBOW_DIR.y, ELBOW_DIR.z).normalized()
		var local_dir := arm.basis.orthonormalized().inverse() * want
		uppers[i].basis = Basis(Quaternion(Vector3(0, 0, 1), local_dir))
		var c := cur_c[i]
		var list: Array = fingers[i]
		for fi in list.size():
			var pair: Array = list[fi]
			(pair[0] as Node3D).rotation.x = deg_to_rad(-c * 82.0)
			(pair[1] as Node3D).rotation.x = deg_to_rad(-c * 92.0)
		# Daumen legt sich beim Faust-Ballen quer über die Finger
		var tsx := -1.0 if i == 0 else 1.0
		thumbs[i].rotation = Vector3(deg_to_rad(-c * 38.0), tsx * deg_to_rad(28.0 + c * 42.0), 0)
		thumb_tips[i].rotation.x = deg_to_rad(-c * 55.0)
	_apply_gun()
	if prop_joint != null and prop_joint.visible and joint_glow != null:
		if _glow_mat == null:
			_glow_mat = StandardMaterial3D.new()
			_glow_mat.albedo_color = Color(1.0, 0.45, 0.12)
			_glow_mat.emission_enabled = true
			_glow_mat.emission = Color(1.0, 0.4, 0.1)
			joint_glow.material_override = _glow_mat
		_glow_mat.emission_energy_multiplier = 2.0 + sin(sway_t * 5.0) * 0.8


## Waffe: Drehung zur Bildmitte, Schlitten (Rückstoß, Repetieren), Magazin (fällt, neues steigt).
func _apply_gun() -> void:
	if prop_gun == null:
		return
	var yaw := lerpf(GUN_YAW_HIP, GUN_YAW_AIM, _aim_cur)
	var pitch := 3.0 * (1.0 - _aim_cur)
	prop_gun.basis = (Basis(Vector3(0, 0, 1), PI * 0.5) * Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0.0), EULER_ORDER_YXZ)).scaled(Vector3.ONE * GUN_SCALE)
	var slide := GUN_SLIDE_BACK * recoil
	var mag_y := 0.0
	var mag_on := true
	if reload_progress >= 0.0:
		var t := clampf(reload_progress, 0.0, 1.0)
		if t < 0.2:
			pass
		elif t < 0.42:
			mag_y = -0.16 * smoothstep(0.2, 0.42, t)       # altes Magazin fällt
			mag_on = t < 0.38
		elif t < 0.55:
			mag_on = false
		elif t < 0.8:
			mag_y = -0.16 * (1.0 - smoothstep(0.55, 0.8, t))    # neues kommt von unten
		if t > 0.82 and t < 0.96:
			slide = maxf(slide, GUN_SLIDE_BACK * sin((t - 0.82) / 0.14 * PI))   # repetieren
	gun_slide.position.z = slide
	gun_mag.position.y = mag_y
	gun_mag.visible = mag_on


## Prüfung für Skripte: Wie viele offene Stellen des Oberarms liegen im Bild (Endkappe oder Schnitt an der nahen Ebene der Kamera)?
## Soll in jeder Haltung 0 sein. `fov` senkrecht in Grad, `aspect` Breite zu Höhe, `near` wie die Kamera.
func visible_cuts(fov := 78.0, aspect := 21.0 / 9.0, near := 0.06) -> int:
	var cuts := 0
	var half_h := tan(deg_to_rad(fov) * 0.5)
	var inv := global_transform.affine_inverse()
	for i in 2:
		var xf: Transform3D = inv * uppers[i].global_transform
		var dir := xf.basis.z.normalized()
		var sc := xf.basis.z.length()
		var length := UPPER_LEN * sc
		var origin := xf.origin
		# Endkappe: Mittelpunkt und Rand
		var end := origin + dir * length
		var side := dir.cross(Vector3.UP).normalized()
		var up_v := dir.cross(side).normalized()
		var r_end := UPPER_END_R * sc
		var pts: Array[Vector3] = [end]
		for k in 8:
			var a := TAU * float(k) / 8.0
			pts.append(end + (side * cos(a) + up_v * sin(a)) * r_end)
		for pt in pts:
			if pt.z < -near and absf(pt.y) < -pt.z * half_h and absf(pt.x) < -pt.z * half_h * aspect:
				cuts += 1
				break
		# Schnitt an der nahen Ebene
		if absf(dir.z) > 0.001:
			var t := (-near - origin.z) / dir.z
			if t >= 0.0 and t <= length:
				var c := origin + dir * t
				var r := lerpf(0.064, UPPER_END_R, t / length) * sc * 1.4
				if absf(c.y) - r < near * half_h and absf(c.x) - r < near * half_h * aspect:
					cuts += 1
	return cuts

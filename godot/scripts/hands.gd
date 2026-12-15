class_name Hands
extends Node3D
## Zwei Hände in Ego-Sicht: Unterarm mit Ärmel, Handfläche, Finger und Daumen aus flach schattierten Quadern.
## Haltungen: Ruhe, Deckung, Schlag (abwechselnd links und rechts), Übergabe (offene Hand mit Ware oder Geld), Joint.
## Alles wird aus Zahlen gerechnet (kein Modell, keine Animationsdatei). Sitzt als Kind der Kamera.

enum Mode { REST, GUARD, BLOCK, HANDOVER, JOINT }

const SKIN := Color(0.82, 0.64, 0.52)
const SLEEVE := Color(0.38, 0.42, 0.3)
const CUFF := Color(0.5, 0.54, 0.4)
const ARM_SCALE := 1.32          # Hände wirken in Ego-Sicht größer als in echt, das liest sich besser
const GUARD_HOLD := 2.2        # so lange bleiben die Fäuste nach einem Schlag oben

# Haltung je Hand: Handgelenk-Ort (rechte Hand, linke wird gespiegelt), Winkel in Grad (Nicken, Gieren, Rollen), Krümmung 0..1
const POSE_REST := {"p": Vector3(0.25, -0.37, -0.38), "r": Vector3(32, 8, -14), "c": 0.5}
const POSE_GUARD := {"p": Vector3(0.17, -0.22, -0.48), "r": Vector3(46, 14, -70), "c": 1.0}
const POSE_PUNCH := {"p": Vector3(0.05, -0.13, -0.66), "r": Vector3(8, 3, -60), "c": 1.0}
const POSE_BLOCK := {"p": Vector3(0.09, -0.04, -0.42), "r": Vector3(64, 26, -76), "c": 1.0}
const POSE_HAND := {"p": Vector3(0.13, -0.2, -0.5), "r": Vector3(14, 8, 172), "c": 0.1}
const POSE_JOINT := {"p": Vector3(0.03, -0.1, -0.32), "r": Vector3(66, 14, -58), "c": 0.62}

var mode := Mode.REST
var arms: Array[Node3D] = []           # 0 links, 1 rechts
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
	m.shader = Mats.shader("flat")
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("use_vertex_color", 0.0)
	m.set_shader_parameter("roughness", 0.85)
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


## Eine Hand: Ursprung am Handgelenk, Finger zeigen nach −Z, der Unterarm liegt nach +Z (zur Kamera hin).
func _build_arm(side: int) -> Node3D:
	var sx := -1.0 if side == 0 else 1.0
	var arm := Node3D.new()
	arm.name = "ArmL" if side == 0 else "ArmR"
	# Ärmel (nach hinten dicker) und Manschette
	_cyl(arm, 0.05, 0.064, 0.3, Vector3(0, 0, 0.21), SLEEVE)
	_cyl(arm, 0.056, 0.056, 0.05, Vector3(0, 0, 0.055), CUFF)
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
	return arm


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
	if prop_joint != null and prop_joint.visible and joint_glow != null:
		if _glow_mat == null:
			_glow_mat = StandardMaterial3D.new()
			_glow_mat.albedo_color = Color(1.0, 0.45, 0.12)
			_glow_mat.emission_enabled = true
			_glow_mat.emission = Color(1.0, 0.4, 0.1)
			joint_glow.material_override = _glow_mat
		_glow_mat.emission_energy_multiplier = 2.0 + sin(sway_t * 5.0) * 0.8

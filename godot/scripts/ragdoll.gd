class_name Ragdoll
extends RefCounted
## Ragdoll aus PhysicalBone3D auf dem UAL-Skelett.
## Gelenke wie beim Menschen: Knie und Ellbogen sind Scharniere (nur eine Richtung), Hüfte und Schulter Kegel mit
## begrenztem Schwenken und Drehen, Wirbelsäule und Hals eng. Körper sind Kapseln, Kugeln und Quader in Körpergröße,
## Massen nach Körperanteilen. Nicht benachbarte Teile stoßen sich ab (kein Knoten), Benachbarte nicht.
## "Muskelspannung" kommt aus hoher Drehdämpfung, die in `relax()` über etwa eine halbe Sekunde nachlässt.

const LAYER_BODY := 16
const MASK_BODY := 1 | 16
const FEET := ["DEF-foot.L", "DEF-foot.R"]
const TOES := ["DEF-toe.L", "DEF-toe.R"]
const FOOT_META := [&"bend_l", &"bend_r"]
const TOE_LENGTH := 0.07        # von den Zehen bis zur Schuhspitze
const SOLE := 0.03
const MAX_LIN := 7.0
const MAX_ANG := 14.0
const STIR_MAX := 3.8               # so schnell (m/s) wird das getroffene Körperteil eines Liegenden höchstens
const STIR_SPIN := 14.0             # Drehung je Hebel (1/m²)
const TENSION_TIME := 0.8
const START_OVERLAP_TIME := 0.5     # so lange stoßen sich Teile nicht ab, die beim Start schon ineinander stecken

## bone: Knochen des Körpers · child: Knochen, zu dem der Körper reicht (Länge) · shape: capsule|box|sphere
## r: Radius, size: Quader in Skelettachsen · mass: kg · joint: cone|hinge · swing/twist: Grad (Kegel)
## flex: Richtung, in die sich das Scharnier beugt (Knie nach hinten, Ellbogen nach vorn) · lo/hi: Beugung in Grad
const DEFS := [
	{"bone": "DEF-hips", "child": "DEF-spine.001", "shape": "box", "size": Vector3(0.34, 0.22, 0.22), "mid": Vector3(0, 0.03, 0.0), "mass": 12.0},
	{"bone": "DEF-spine.002", "child": "DEF-neck", "shape": "box", "size": Vector3(0.34, 0.40, 0.22), "mid": Vector3(0, 0.0, 0.0), "mass": 24.0,
		"parent": "DEF-hips", "joint": "cone", "swing": 28.0, "twist": 18.0},
	{"bone": "DEF-head", "child": "", "shape": "sphere", "r": 0.115, "mid": Vector3(0, 0.09, 0.02), "mass": 5.0,
		"parent": "DEF-spine.002", "joint": "cone", "swing": 42.0, "twist": 35.0},
	{"bone": "DEF-upper_arm.L", "child": "DEF-forearm.L", "shape": "capsule", "r": 0.05, "mass": 2.4,
		"parent": "DEF-spine.002", "joint": "cone", "swing": 150.0, "twist": 60.0},
	{"bone": "DEF-forearm.L", "child": "DEF-hand.L", "shape": "capsule", "r": 0.045, "ext": 0.08, "mass": 1.8,
		"parent": "DEF-upper_arm.L", "joint": "hinge", "flex": Vector3(0, 0, 1), "lo": -3.0, "hi": 145.0},
	{"bone": "DEF-upper_arm.R", "child": "DEF-forearm.R", "shape": "capsule", "r": 0.05, "mass": 2.4,
		"parent": "DEF-spine.002", "joint": "cone", "swing": 150.0, "twist": 60.0},
	{"bone": "DEF-forearm.R", "child": "DEF-hand.R", "shape": "capsule", "r": 0.045, "ext": 0.08, "mass": 1.8,
		"parent": "DEF-upper_arm.R", "joint": "hinge", "flex": Vector3(0, 0, 1), "lo": -3.0, "hi": 145.0},
	{"bone": "DEF-thigh.L", "child": "DEF-shin.L", "shape": "capsule", "r": 0.08, "mass": 8.0,
		"parent": "DEF-hips", "joint": "cone", "swing": 75.0, "twist": 22.0},
	{"bone": "DEF-shin.L", "child": "DEF-foot.L", "shape": "capsule", "r": 0.06, "ext": 0.07, "mass": 4.5,
		"parent": "DEF-thigh.L", "joint": "hinge", "flex": Vector3(0, 0, -1), "lo": -3.0, "hi": 140.0},
	{"bone": "DEF-thigh.R", "child": "DEF-shin.R", "shape": "capsule", "r": 0.08, "mass": 8.0,
		"parent": "DEF-hips", "joint": "cone", "swing": 75.0, "twist": 22.0},
	{"bone": "DEF-shin.R", "child": "DEF-foot.R", "shape": "capsule", "r": 0.06, "ext": 0.07, "mass": 4.5,
		"parent": "DEF-thigh.R", "joint": "hinge", "flex": Vector3(0, 0, -1), "lo": -3.0, "hi": 140.0},
]

## Vorzeichen des Scharnierwinkels in Godot (Probe: tools/check_falls.gd prüft, dass Knie und Ellbogen nie überstrecken)
const HINGE_SIGN := -1.0

static var swing_scale := 1.0
static var twist_scale := 1.0
static var hinge_limits := true
static var self_collide := true
static var ang_start := 6.0
static var ang_end := 1.2


static func build(skeleton: Skeleton3D) -> PhysicalBoneSimulator3D:
	var sim := PhysicalBoneSimulator3D.new()
	sim.name = "Ragdoll"
	skeleton.add_child(sim)
	for def in DEFS:
		var bone_idx := skeleton.find_bone(def["bone"])
		if bone_idx < 0:
			continue
		var rest := skeleton.get_bone_global_rest(bone_idx)
		var origin: Vector3 = rest.origin
		var length := 0.2
		var dir_global := Vector3.UP
		if def["child"] != "":
			var target: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone(def["child"])).origin
			length = origin.distance_to(target)
			dir_global = (target - origin).normalized()
		var inv := rest.basis.inverse()
		var pb := PhysicalBone3D.new()
		pb.name = "Physical Bone " + String(def["bone"])
		pb.bone_name = def["bone"]
		pb.mass = def["mass"]
		pb.friction = 0.9
		pb.bounce = 0.0
		pb.linear_damp = 0.15
		pb.angular_damp = 3.0
		pb.collision_layer = LAYER_BODY
		pb.collision_mask = MASK_BODY if self_collide else 1
		pb.set_meta("def", def)
		pb.set_meta("length", length)
		pb.set_meta("axis", dir_global)
		var joint: String = def.get("joint", "")
		if joint == "cone":
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			pb.set("joint_constraints/swing_span", minf(float(def["swing"]) * swing_scale, 175.0))
			pb.set("joint_constraints/twist_span", minf(float(def["twist"]) * twist_scale, 175.0))
			pb.set("joint_constraints/softness", 0.8)
			pb.set("joint_constraints/relaxation", 1.0)
			# Kegelachse (X des Gelenks) entlang des Knochens
			var up_l := inv * dir_global
			var side := up_l.cross(Vector3.RIGHT if absf(up_l.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD).normalized()
			pb.joint_offset = Transform3D(Basis(up_l, side, up_l.cross(side).normalized()), Vector3.ZERO)
		elif joint == "hinge":
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
			var axis_g: Vector3 = dir_global.cross(def["flex"]).normalized()
			pb.set_meta("flex_axis", axis_g)
			var z_l: Vector3 = inv * axis_g
			var x_l := z_l.cross(Vector3.UP if absf(z_l.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT).normalized()
			pb.joint_offset = Transform3D(Basis(x_l, z_l.cross(x_l).normalized(), z_l), Vector3.ZERO)
			pb.set("joint_constraints/angular_limit_enabled", hinge_limits)
		else:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		sim.add_child(pb)
		# Körper: Mittelpunkt des Stücks, Form in Skelettachsen (über die Umkehr der Ruhedrehung in den Knochenraum)
		var mid_g := dir_global * length * 0.5
		var shape: Shape3D
		var shape_basis := Basis.IDENTITY
		match def["shape"]:
			"box":
				var bs := BoxShape3D.new()
				bs.size = def["size"]
				shape = bs
				mid_g += def.get("mid", Vector3.ZERO)
				shape_basis = inv
			"sphere":
				var sp := SphereShape3D.new()
				sp.radius = def["r"]
				shape = sp
				mid_g = def.get("mid", Vector3.ZERO)
			_:
				var cap := CapsuleShape3D.new()
				cap.radius = def["r"]
				cap.height = length + float(def.get("ext", 0.0)) + 2.0 * float(def["r"]) * 0.35
				shape = cap
				# Y der Kapsel entlang des Knochens
				var y := inv * dir_global
				var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
				shape_basis = Basis(x, y, x.cross(y).normalized())
				mid_g += dir_global * float(def.get("ext", 0.0)) * 0.3
		var cs := CollisionShape3D.new()
		cs.shape = shape
		pb.add_child(cs)
		# Körper und Gelenk sitzen am Knochenanfang, die Form ist zur Mitte des Stücks verschoben
		cs.transform = Transform3D(shape_basis, inv * mid_g)
	return sim


## Leistung (20.12.2026): Nachschlagen über eine Tabelle am Simulator (Meta `pb_map`), statt jedes Mal alle Kinder zu
## durchsuchen (beim Sturz einer Figur sonst Tausende Durchläufe). Fehlt ein Name, wird die Tabelle neu gebaut.
static func body(sim: PhysicalBoneSimulator3D, bone: String) -> PhysicalBone3D:
	var m: Dictionary = sim.get_meta(&"pb_map", {})
	var pb: Variant = m.get(bone)
	if pb != null and is_instance_valid(pb) and (pb as Node).get_parent() == sim:
		return pb as PhysicalBone3D
	if m.has(bone) or m.is_empty() or int(sim.get_meta(&"pb_count", -1)) != sim.get_child_count():
		m = {}
		for c in sim.get_children():
			if c is PhysicalBone3D:
				m[String(c.bone_name)] = c
		sim.set_meta(&"pb_map", m)
		sim.set_meta(&"pb_count", sim.get_child_count())
		pb = m.get(bone)
		if pb != null:
			return pb as PhysicalBone3D
	return null


static func bodies(sim: PhysicalBoneSimulator3D) -> Array[PhysicalBone3D]:
	var out: Array[PhysicalBone3D] = []
	for c in sim.get_children():
		if c is PhysicalBone3D:
			out.append(c)
	return out


## Weltlage der Knochen, die einen Körper haben (für die Startgeschwindigkeit aus der Animation).
static func pose_of(sim: PhysicalBoneSimulator3D, skeleton: Skeleton3D) -> Dictionary:
	var out := {}
	for pb in bodies(sim):
		out[pb.bone_name] = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(pb.bone_name))
	return out


## Weltlage eines Knochens aus den Physik-Körpern (der nächste Körper darüber, mit der Ruhe-Verschiebung).
## Das Skelett selbst zieht erst im Bild nach, deshalb zählt bei laufender Simulation dieser Weg.
static func bone_world(sim: PhysicalBoneSimulator3D, skeleton: Skeleton3D, bone: String) -> Transform3D:
	var idx := skeleton.find_bone(bone)
	var j := idx
	while j >= 0:
		var pb := body(sim, skeleton.get_bone_name(j))
		if pb:
			var base := pb.global_transform * pb.body_offset.affine_inverse()
			base.basis = base.basis.orthonormalized()
			# Der Körper sitzt in der Lage des Knochens (Skelettraum gedreht um die Ruhelage): Pose = Körper * Ruhe-Abstand
			var at := base * (skeleton.get_bone_global_rest(j).affine_inverse() * skeleton.get_bone_global_rest(idx))
			for f in 2:
				if sim.has_meta(FOOT_META[f]):
					var foot := skeleton.find_bone(FEET[f])
					if idx == foot or skeleton.get_bone_parent(idx) == foot:      # Fuß und Zehen: am Knöchel gebeugt (`_lay_feet`)
						var fw := base * (skeleton.get_bone_global_rest(j).affine_inverse() * skeleton.get_bone_global_rest(foot))
						var bent := Transform3D(fw.basis * Basis(sim.get_meta(FOOT_META[f]) as Quaternion), fw.origin)
						return bent * (fw.affine_inverse() * at)
			return at
		j = skeleton.get_bone_parent(j)
	return skeleton.global_transform * skeleton.get_bone_global_pose(idx)


## Beugung des Scharniers `pb_bone` in Grad (gestreckt = 0, Beugung positiv): Winkel zwischen der Längsrichtung des
## Oberteils (z. B. Oberschenkel) und der des Unterteils (Schienbein) um die Scharnierachse. Unabhängig von Verdrehungen.
static func flexion(sim: PhysicalBoneSimulator3D, skeleton: Skeleton3D, pb_bone: String, from_skeleton := false) -> float:
	for def in DEFS:
		if def["bone"] != pb_bone or def.get("joint", "") != "hinge":
			continue
		var idx := skeleton.find_bone(pb_bone)
		var parent := skeleton.get_bone_parent(idx)
		var child := skeleton.find_bone(def["child"])
		var xf_p: Transform3D
		var xf_c: Transform3D
		var xf_cc: Transform3D
		if from_skeleton:
			var g := skeleton.global_transform
			xf_p = g * skeleton.get_bone_global_pose(parent)
			xf_c = g * skeleton.get_bone_global_pose(idx)
			xf_cc = g * skeleton.get_bone_global_pose(child)
		else:
			xf_p = bone_world(sim, skeleton, skeleton.get_bone_name(parent))
			xf_c = bone_world(sim, skeleton, pb_bone)
			xf_cc = bone_world(sim, skeleton, def["child"])
		var d_p := (xf_c.origin - xf_p.origin).normalized()
		var d_c := (xf_cc.origin - xf_c.origin).normalized()
		var rest_c := skeleton.get_bone_global_rest(idx)
		var dir_rest := (skeleton.get_bone_global_rest(child).origin - rest_c.origin).normalized()
		var axis_rest: Vector3 = dir_rest.cross(def["flex"]).normalized()
		var axis_w: Vector3 = (xf_c.basis.orthonormalized() * rest_c.basis.inverse() * axis_rest).normalized()
		# Das Gelenk darf nicht in sich selbst gekippt sein: Achse aus der Kind-Lage
		return rad_to_deg(atan2(d_p.cross(d_c).dot(axis_w), d_p.dot(d_c)))
	return 0.0


## Startet die Simulation. `prev` sind die Weltlagen der Knochen vor `dt` Sekunden (aus `pose_of`), daraus kommen
## die Geschwindigkeiten der Körper. `base` kommt auf alle dazu.
static func start(sim: PhysicalBoneSimulator3D, skeleton: Skeleton3D, prev: Dictionary, dt: float, base: Vector3) -> void:
	sim.set_meta(&"mode", "")
	for m in FOOT_META:
		if sim.has_meta(m):
			sim.remove_meta(m)
	for pb in bodies(sim):
		pb.friction = 0.9
		pb.collision_mask = MASK_BODY if self_collide else 1
	var now := pose_of(sim, skeleton)
	# Scharnier: Grenzen um die Beugung der Startpose verschieben (Winkel zählen ab Start)
	for pb in bodies(sim):
		var def: Dictionary = pb.get_meta("def")
		if def.get("joint", "") == "hinge":
			# Die Winkel des Scharniers zählen ab der Ruhelage (gestreckt), nicht ab der Startpose
			var lower := deg_to_rad(float(def["lo"]))
			var upper := deg_to_rad(float(def["hi"]))
			if HINGE_SIGN < 0.0:
				var t := lower
				lower = -upper
				upper = -t
			pb.set("joint_constraints/angular_limit_lower", rad_to_deg(lower))
			pb.set("joint_constraints/angular_limit_upper", rad_to_deg(upper))
	sim.physical_bones_start_simulation()
	_count(sim)
	if sim.has_meta("impact_cap_until"):
		sim.remove_meta("impact_cap_until")       # Rest eines früheren Aufpralls (die Figur wird wiederverwendet) darf nicht mehr gelten
	var hips_v := Vector3.ZERO
	if prev.has("DEF-hips") and dt > 0.0001:
		hips_v = (now["DEF-hips"].origin - prev["DEF-hips"].origin) / dt
		hips_v.y = clampf(hips_v.y, -1.0, 0.4)
	for pb in bodies(sim):
		var lin := base + hips_v * 0.6
		var ang := Vector3.ZERO
		if prev.has(pb.bone_name) and dt > 0.0001:
			var a: Transform3D = prev[pb.bone_name]
			var b: Transform3D = now[pb.bone_name]
			var rel := ((b.origin - a.origin) / dt - hips_v) * 0.4     # Eigenbewegung der Glieder (abgeschwächt)
			rel = rel.limit_length(1.2)
			rel.y = clampf(rel.y, -0.5, 0.3)
			lin += rel
			var dq := (b.basis * a.basis.inverse()).orthonormalized().get_rotation_quaternion()
			if dq.w < 0.0:
				dq = -dq
			var angle := 2.0 * acos(clampf(dq.w, -1.0, 1.0))
			var axis := Vector3(dq.x, dq.y, dq.z)
			if axis.length() > 0.0001 and angle > 0.0001:
				ang = (axis.normalized() * angle / dt * 0.4).limit_length(4.0)
		pb.linear_velocity = lin.limit_length(MAX_LIN)
		pb.angular_velocity = ang.limit_length(MAX_ANG)
		pb.angular_damp = 14.0
		pb.linear_damp = 0.15
	_start_exceptions(sim, now)


## Ein Liegender wird angestoßen (Auftrag 65: Schuss, Stich, Tritt, Wurf): Der Körper zum Knochen `bone` bekommt den Impuls (N·s) am Punkt
## `at`, die Gelenke geben ihn weiter. Ein leichtes Glied wird höchstens `STIR_MAX` m/s schnell (es reißt nichts ab).
static func nudge(sim: PhysicalBoneSimulator3D, skeleton: Skeleton3D, bone: String, impulse: Vector3, at: Vector3) -> void:
	var j := skeleton.find_bone(bone)
	var pb: PhysicalBone3D = null
	while j >= 0 and pb == null:
		pb = body(sim, skeleton.get_bone_name(j))
		j = skeleton.get_bone_parent(j)
	if pb == null or not impulse.is_finite() or not at.is_finite():
		return
	var v := (impulse / minf(pb.mass, 12.0)).limit_length(STIR_MAX if pb.mass > 3.0 else STIR_MAX * 0.6)       # ein Arm zuckt, er schlägt nicht herum
	pb.linear_velocity = (pb.linear_velocity + v).limit_length(MAX_LIN)
	pb.angular_velocity = (pb.angular_velocity + (at - pb.global_position).limit_length(0.3).cross(v) * STIR_SPIN).limit_length(MAX_ANG)
	if String(sim.get_meta(&"mode", "")) == "stir":
		sim.set_meta("age", 0.0)


## Vom Wagen erfasst (Auftrag 65): Der Körper ist ab jetzt schlaff, prallt vom Blech ab (`plate` = dessen Ebene) und rutscht mit der Reibung
## von Stoff auf Asphalt aus. `cap` begrenzt jedes Teil (m/s), damit niemand schneller wird als der Wagen.
static func fling(sim: PhysicalBoneSimulator3D, cap: float, plate: int) -> void:
	sim.set_meta(&"mode", "flung")
	sim.set_meta(&"cap", cap)
	sim.set_meta(&"slow", 0.0)
	sim.set_meta("age", 0.0)
	for pb in bodies(sim):
		pb.friction = PhysicsBalance.FLUNG_FRICTION
		pb.collision_mask |= plate


## Unter den Wagen geraten: Das Blech schiebt ihn nicht mehr.
static func free_of(sim: PhysicalBoneSimulator3D, plate: int) -> void:
	for pb in bodies(sim):
		pb.collision_mask &= ~plate


## Ein Treffer an einer Stelle: bewegt vor allem den Oberkörper, Kopf und Hüfte folgen etwas.
static func push(sim: PhysicalBoneSimulator3D, direction: Vector3, strength: float) -> void:
	var d := direction.normalized()
	for pair in [["DEF-spine.002", 1.0], ["DEF-head", 0.8], ["DEF-hips", 0.45], ["DEF-upper_arm.L", 0.6], ["DEF-upper_arm.R", 0.6]]:
		var pb := body(sim, pair[0])
		if pb:
			pb.linear_velocity = (pb.linear_velocity + d * strength * float(pair[1])).limit_length(MAX_LIN)


## Wer stößt wen ab? Nur, was einen Knoten machen würde: Beine untereinander, Arme an Rumpf, Beinen und Armen,
## Kopf an Armen. Alles andere (und alle Nachbarn) bekommt eine feste Ausnahme, das hält die Simulation ruhig.
static func _kind(pb: PhysicalBone3D) -> String:
	var n: String = pb.bone_name
	if n.begins_with("DEF-thigh") or n.begins_with("DEF-shin"):
		return "leg"
	if n.begins_with("DEF-forearm"):
		return "arm"
	if n.begins_with("DEF-upper_arm"):
		return "uarm"
	if n == "DEF-head":
		return "head"
	return "torso"


static func _wants_collision(a: PhysicalBone3D, b: PhysicalBone3D) -> bool:
	var ka := _kind(a)
	var kb := _kind(b)
	var pair := [ka, kb]
	pair.sort()
	match pair:
		["leg", "leg"], ["arm", "torso"], ["arm", "leg"], ["arm", "arm"], ["arm", "head"], ["head", "uarm"]:
			return true
		["leg", "torso"]:
			return a.bone_name == "DEF-spine.002" or b.bone_name == "DEF-spine.002"
	return false


## Teile, die schon beim Start ineinander stecken, stoßen sich erst nach START_OVERLAP_TIME ab.
static func _start_exceptions(sim: PhysicalBoneSimulator3D, _now: Dictionary) -> void:
	var list := bodies(sim)
	var temp: Array = []
	for i in list.size():
		var a := list[i]
		var ra := _radius(a)
		var sa := _segment(a)
		for j in range(i + 1, list.size()):
			var b := list[j]
			var da: Dictionary = a.get_meta("def")
			var db: Dictionary = b.get_meta("def")
			var adjacent: bool = String(da.get("parent", "")) == b.bone_name or String(db.get("parent", "")) == a.bone_name
			if adjacent or not _wants_collision(a, b):
				a.add_collision_exception_with(b)
				b.add_collision_exception_with(a)
				continue
			var sb := _segment(b)
			if _segment_distance(sa[0], sa[1], sb[0], sb[1]) < ra + _radius(b) + 0.03:
				a.add_collision_exception_with(b)
				b.add_collision_exception_with(a)
				temp.append([a, b])
	sim.set_meta("temp_exceptions", temp)
	sim.set_meta("age", 0.0)


static func _radius(pb: PhysicalBone3D) -> float:
	var def: Dictionary = pb.get_meta("def")
	if def["shape"] == "box":
		return 0.11
	return float(def.get("r", 0.1))


static func _segment(pb: PhysicalBone3D) -> Array:
	var def: Dictionary = pb.get_meta("def")
	var length: float = pb.get_meta("length")
	var axis: Vector3 = pb.get_meta("axis")
	var sk := pb.get_parent().get_parent() as Skeleton3D
	var idx := sk.find_bone(pb.bone_name)
	var xf := sk.global_transform * sk.get_bone_global_pose(idx)
	var delta := xf.basis * sk.get_bone_global_rest(idx).basis.inverse() * axis
	if def["shape"] == "sphere":
		return [xf.origin, xf.origin + delta * 0.15]
	return [xf.origin, xf.origin + delta * length]


static func _segment_distance(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 1e-8 and e <= 1e-8:
		return r.length()
	if a <= 1e-8:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 1e-8:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denom := a * e - b * b
			if denom > 1e-8:
				s = clampf((b * f - c * e) / denom, 0.0, 1.0)
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return (p1 + d1 * s).distance_to(p2 + d2 * t)


## Schlaffe Körper (Auftrag 65). `stir`: ein Liegender wurde angestoßen, kaum Spannung, nach einer halben Sekunde kommt er zur Ruhe.
## `flung`: vom Auto geworfen, die Luft bremst ihn nicht, am Boden bremst die Reibung; erst wenn er langsam ist, kommt er zur Ruhe.
static func _update_loose(sim: PhysicalBoneSimulator3D, delta: float, age: float, mode: String) -> void:
	var calm := age - 0.45
	var cap := MAX_LIN
	var spin := MAX_ANG
	var hold := 0.0                                  # 1 = noch ganz in Fahrt
	if mode == "flung":
		var hips := body(sim, "DEF-hips")
		var slow := float(sim.get_meta(&"slow", 0.0))
		slow = slow + delta if hips.linear_velocity.length() < PhysicsBalance.FLUNG_SLOW else maxf(0.0, slow - delta * 2.0)
		sim.set_meta(&"slow", slow)
		calm = slow - 0.1
		# Solange der Oberkörper noch aufrecht ist (er kam zum Sitzen), bleibt der Körper schlaff und kippt um, statt so zu erstarren
		if body(sim, "DEF-spine.002").global_position.y - hips.global_position.y > 0.12 and age < PhysicsBalance.FLUNG_MAX_TIME - 1.5:
			calm = -1.0
			if slow > 0.1:                                # zur Seite, dorthin, wohin er schon neigt: nach vorn säße er nur zusammengeklappt da
				var across := body(sim, "DEF-thigh.L").global_position - body(sim, "DEF-thigh.R").global_position
				across.y = 0.0
				across = across.normalized()
				if across.dot(body(sim, "DEF-head").global_position - hips.global_position) < 0.0:
					across = -across
				for bn in ["DEF-spine.002", "DEF-head"]:
					body(sim, bn).linear_velocity += across * 5.0 * delta
		cap = float(sim.get_meta(&"cap", MAX_LIN))
		spin = PhysicsBalance.FLUNG_SPIN
		hold = 1.0 - clampf(age / PhysicsBalance.FLUNG_BRACE, 0.0, 1.0)
	var c := clampf(calm / 0.7, 0.0, 1.0)
	for pb in bodies(sim):
		pb.angular_damp = lerpf(lerpf(1.4 if mode == "flung" else 2.2, 9.0, hold), 14.0, c)
		pb.linear_damp = lerpf(0.05, 4.0, c)
		if pb.linear_velocity.length() > cap:
			pb.linear_velocity = pb.linear_velocity.limit_length(cap)
		if pb.angular_velocity.length() > spin:
			pb.angular_velocity = pb.angular_velocity.limit_length(spin)
		if c >= 1.0 and pb.linear_velocity.length() < PhysicsBalance.RAGDOLL_REST_LIN and pb.angular_velocity.length() < 0.5:
			pb.linear_velocity = Vector3.ZERO
			pb.angular_velocity = Vector3.ZERO
	_keep_above_ground(sim, delta)
	_lay_feet(sim, delta)
	_drop_shins(sim, delta, age)
	if age > START_OVERLAP_TIME:
		_end_overlap(sim)


static func _end_overlap(sim: PhysicalBoneSimulator3D) -> void:
	if not sim.has_meta("temp_exceptions"):
		return
	for pair in sim.get_meta("temp_exceptions"):
		var a: PhysicalBone3D = pair[0]
		var b: PhysicalBone3D = pair[1]
		a.remove_collision_exception_with(b)
		b.remove_collision_exception_with(a)
	sim.remove_meta("temp_exceptions")


## Auf dem Bauch bleibt ein gebeugter Unterschenkel sonst senkrecht in der Luft stehen: Er kippt um, vom Gesäß weg.
static func _drop_shins(sim: PhysicalBoneSimulator3D, delta: float, age: float) -> void:
	var up := false
	if age > 0.7:
		var hips := body(sim, "DEF-hips").global_position
		for side in ["L", "R"]:
			var shin := body(sim, "DEF-shin." + side)
			var knee := (shin.global_transform * shin.body_offset.affine_inverse()).origin
			var lift := (shin.global_position.y - knee.y) / maxf(0.05, shin.global_position.distance_to(knee))
			if lift > 0.45 and knee.y < hips.y + 0.2:
				up = true
				var out := knee - hips
				out.y = 0.0
				shin.angular_damp = 2.0
				shin.linear_damp = 0.1
				shin.linear_velocity += (out.normalized() * 9.0 + Vector3(0, -3.0, 0)) * delta
	sim.set_meta(&"shin_up", up)


## Die Füße haben keinen eigenen Körper. Liegt jemand auf dem Bauch, zeigten die Spitzen sonst senkrecht in den Boden: Der Knöchel gibt nach,
## bis der Schuh flach aufliegt.
static func _lay_feet(sim: PhysicalBoneSimulator3D, delta: float) -> void:
	var skeleton := sim.get_parent() as Skeleton3D
	if skeleton == null or not sim.is_inside_tree():
		return
	for f in 2:
		var foot := skeleton.find_bone(FEET[f])
		var toe := skeleton.find_bone(TOES[f])
		if foot < 0 or toe < 0:
			continue
		var had: Quaternion = sim.get_meta(FOOT_META[f], Quaternion.IDENTITY)
		sim.set_meta(FOOT_META[f], Quaternion.IDENTITY)
		var at := bone_world(sim, skeleton, FEET[f])
		var tip := bone_world(sim, skeleton, TOES[f]).origin
		sim.set_meta(FOOT_META[f], had)
		tip += (tip - at.origin).normalized() * TOE_LENGTH
		var goal := Quaternion.IDENTITY
		var hit := sim.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at.origin + Vector3(0, 0.25, 0), at.origin - Vector3(0, 0.4, 0), 1))
		if not hit.is_empty():
			var long := tip - at.origin
			var low: float = (hit["position"] as Vector3).y + SOLE - at.origin.y       # tiefer darf die Spitze nicht, gemessen ab dem Knöchel
			if long.y < low:
				var shin := bone_world(sim, skeleton, "DEF-shin.L" if f == 0 else "DEF-shin.R").origin
				var along := at.origin - shin
				var flat := Vector3(long.x, 0, long.z) / long.length() + Vector3(along.x, 0, along.z).normalized() * 0.35
				if flat.length() > 0.02:
					low = clampf(low, -long.length() * 0.99, long.length() * 0.5)
					var want := flat.normalized() * sqrt(long.length_squared() - low * low) + Vector3(0, low, 0)
					var turn := Quaternion(long.normalized(), want.normalized())
					var b := at.basis.orthonormalized().get_rotation_quaternion()
					goal = b.inverse() * turn * b
		var now := had.slerp(goal, clampf(delta * 14.0, 0.0, 1.0)).normalized()
		sim.set_meta(FOOT_META[f], now)
		skeleton.set_bone_pose_rotation(foot, skeleton.get_bone_rest(foot).basis.get_rotation_quaternion() * now)


## Jede Physik-Runde aufrufen: Spannung lässt nach, Geschwindigkeiten werden begrenzt, Überlappungs-Ausnahmen fallen weg.
static func update(sim: PhysicalBoneSimulator3D, delta: float) -> void:
	var age: float = float(sim.get_meta("age", 0.0)) + delta
	sim.set_meta("age", age)
	var k := clampf(age / TENSION_TIME, 0.0, 1.0)
	var mode := String(sim.get_meta(&"mode", ""))
	if mode != "":
		_update_loose(sim, delta, age, mode)
		return
	for pb in bodies(sim):
		var kind := _kind(pb)
		var strong := kind == "leg" or kind == "torso"     # Beine und Rumpf halten länger gegen
		var ang_damp := lerpf(14.0 if strong else ang_start, ang_end, k * k)
		if age > 1.0:
			ang_damp = lerpf(2.0, 16.0, clampf((age - 1.0) / 0.8, 0.0, 1.0))      # zur Ruhe kommen
		pb.angular_damp = ang_damp
		pb.linear_damp = 0.15 if age < 1.0 else lerpf(0.5, 4.0, clampf((age - 1.0) / 0.8, 0.0, 1.0))
		var cap := MAX_LIN
		if sim.has_meta("impact_cap_until") and age < float(sim.get_meta("impact_cap_until")):
			cap = maxf(MAX_LIN, float(sim.get_meta("impact_cap")))       # nach einem Aufprall von außen darf es kurz schneller sein
		if pb.linear_velocity.length() > cap:
			pb.linear_velocity = pb.linear_velocity.limit_length(cap)
		if pb.angular_velocity.length() > MAX_ANG:
			pb.angular_velocity = pb.angular_velocity.limit_length(MAX_ANG)
		# Zittern am Boden verhindern: ganz langsame Körper stehen still
		if age > 1.0 and pb.linear_velocity.length() < PhysicsBalance.RAGDOLL_REST_LIN and pb.angular_velocity.length() < 0.5:
			pb.linear_velocity = Vector3.ZERO
			pb.angular_velocity = Vector3.ZERO
	_keep_above_ground(sim, delta)
	_lay_feet(sim, delta)
	_drop_shins(sim, delta, age)
	if age > START_OVERLAP_TIME:
		_end_overlap(sim)


## Ruhe: alle Körper langsam.
static func at_rest(sim: PhysicalBoneSimulator3D) -> bool:
	if sim.get_meta(&"shin_up", false):
		return false
	for pb in bodies(sim):
		if pb.linear_velocity.length() > 0.25 or pb.angular_velocity.length() > 1.2:
			return false
	return true


## Nimmt einem ausgerasteten Körper das Tempo, damit er von dort weiterfällt.
static func calm_down(sim: PhysicalBoneSimulator3D) -> void:
	for pb in bodies(sim):
		pb.linear_velocity = pb.linear_velocity.limit_length(2.0)
		pb.angular_velocity = pb.angular_velocity.limit_length(3.0)


static func max_speed(sim: PhysicalBoneSimulator3D) -> float:
	var m := 0.0
	for pb in bodies(sim):
		m = maxf(m, pb.linear_velocity.length())
	return m


static func stop(sim: PhysicalBoneSimulator3D) -> void:
	sim.physical_bones_stop_simulation()
	_uncount(sim)
	for pb in bodies(sim):
		for other in pb.get_collision_exceptions():
			pb.remove_collision_exception_with(other)


## Zählt die Simulation genau einmal ins Budget (`PhysBudget.ragdolls`): doppeltes Starten zählt nicht doppelt, ein Stopp ohne Start nicht
## abwärts, und wird die Figur mitten in der Simulation aus dem Baum genommen (freigegeben), zählt sie nicht für immer weiter.
static func _count(sim: PhysicalBoneSimulator3D) -> void:
	if sim.has_meta("phys_counted"):
		return
	sim.set_meta("phys_counted", true)
	PhysBudget.ragdolls += 1
	var on_exit := _uncount.bind(sim)
	if not sim.tree_exiting.is_connected(on_exit):         # `stop` lässt die Verbindung stehen: zweiter Start würde einen Fehler melden (qa)
		sim.tree_exiting.connect(on_exit, CONNECT_ONE_SHOT)


static func _uncount(sim: PhysicalBoneSimulator3D) -> void:
	if sim == null or not is_instance_valid(sim) or not sim.has_meta("phys_counted"):
		return
	sim.remove_meta("phys_counted")
	PhysBudget.ragdolls = maxi(PhysBudget.ragdolls - 1, 0)


## Ein Aufprall von außen (Auto, Bahn, Explosion): `impulse` ist die **Geschwindigkeitsänderung in m/s** (Richtung = Stoßrichtung,
## etwa 0,8 mal das Tempo des Autos), `point` der Treffpunkt in Weltkoordinaten. Läuft die Figur noch nicht als Ragdoll, wird sie
## dazu gemacht (`start_ragdoll`). Körperteile nahe am Treffpunkt bekommen den vollen Stoß, entferntere weniger plus ein Drehstoß um
## den Hebel; das Ganze ist auf `PhysicsBalance.RAGDOLL_IMPACT_MAX` begrenzt (darüber legt `Pedestrian` die Figur sofort glatt hin).
## Gibt true zurück, wenn der Stoß angekommen ist.
static func apply_impact(ped: Variant, impulse: Vector3, point: Vector3) -> bool:       # `ped` ohne Typ: eine freigegebene Figur lehnen wir ab statt zu scheitern
	if ped == null or not is_instance_valid(ped) or not impulse.is_finite() or not point.is_finite():
		return false
	var sim = ped.get("ragdoll")
	if sim == null or not ped.has_method("start_ragdoll"):
		return false
	var v := impulse.limit_length(PhysicsBalance.RAGDOLL_IMPACT_MAX)
	if ped.has_method("wake_body"):
		ped.call("wake_body")                           # Liegende und Tote (Auftrag 65): nimmt den Stoß an, sonst nichts
	var running := int(ped.get("state")) == 2          # Pedestrian.State.RAGDOLL
	if not running:
		ped.call("start_ragdoll", v * 0.6)
	var age: float = float(sim.get_meta("age", 0.0))
	sim.set_meta("impact_cap", v.length() * 1.15)
	sim.set_meta("impact_cap_until", age + PhysicsBalance.RAGDOLL_IMPACT_CAP_TIME)
	var spread := PhysicsBalance.RAGDOLL_IMPACT_SPREAD
	for pb in bodies(sim):
		var d := pb.global_position.distance_to(point)
		var w := lerpf(0.55, 1.0, 1.0 / (1.0 + (d / spread) * (d / spread)))
		pb.linear_velocity = (pb.linear_velocity + v * w * (0.4 if not running else 1.0)).limit_length(PhysicsBalance.RAGDOLL_IMPACT_MAX)
		var lever := pb.global_position - point
		pb.angular_velocity = (pb.angular_velocity + lever.cross(v) * 0.5 * w).limit_length(MAX_ANG)
	return true


## Alle `GROUND_CHECK` Sekunden: Steckt ein Körper im Boden, bekommt er Auftrieb (kein Schwimmen im Boden).
static func _keep_above_ground(sim: PhysicalBoneSimulator3D, delta: float) -> void:
	var t: float = float(sim.get_meta("ground_t", 0.0)) - delta
	if t > 0.0:
		sim.set_meta("ground_t", t)
		return
	sim.set_meta("ground_t", PhysicsBalance.RAGDOLL_GROUND_CHECK)
	if not sim.is_inside_tree():
		return
	var space := sim.get_world_3d().direct_space_state
	for pb in bodies(sim):
		var p := pb.global_position
		# Strahl nur 0,5 m über dem Körperteil beginnen: Ein Dach, ein Vordach oder eine Treppenunterseite darüber zählt nicht als Boden
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.5, 0), p + Vector3(0, -0.8, 0), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var gy: float = (hit["position"] as Vector3).y
		if p.y < gy - 0.04:
			pb.linear_velocity.y = maxf(pb.linear_velocity.y, PhysicsBalance.RAGDOLL_GROUND_PUSH)

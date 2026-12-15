class_name Ragdoll
extends RefCounted
## Baut aus einem Skelett einen Ragdoll: PhysicalBoneSimulator3D mit PhysicalBone3D je Hauptknochen.
## Die Körper werden aus den Knochenlängen gebildet (Kapseln), die Gelenke sind Kegelgelenke an den Knochenanfängen.

## [Knochen, Kind-Knochen (für die Länge), Radius, Masse, Schwenkwinkel, Drehwinkel]
const BONES := [
	["DEF-hips", "DEF-spine.001", 0.15, 11.0, 30.0, 20.0],
	["DEF-spine.002", "DEF-neck", 0.17, 14.0, 25.0, 20.0],
	["DEF-head", "", 0.11, 5.0, 40.0, 30.0],
	["DEF-upper_arm.L", "DEF-forearm.L", 0.055, 2.2, 75.0, 40.0],
	["DEF-forearm.L", "DEF-hand.L", 0.05, 1.6, 70.0, 10.0],
	["DEF-upper_arm.R", "DEF-forearm.R", 0.055, 2.2, 75.0, 40.0],
	["DEF-forearm.R", "DEF-hand.R", 0.05, 1.6, 70.0, 10.0],
	["DEF-thigh.L", "DEF-shin.L", 0.09, 6.0, 60.0, 15.0],
	["DEF-shin.L", "DEF-foot.L", 0.07, 3.5, 70.0, 5.0],
	["DEF-thigh.R", "DEF-shin.R", 0.09, 6.0, 60.0, 15.0],
	["DEF-shin.R", "DEF-foot.R", 0.07, 3.5, 70.0, 5.0],
]


static func build(skeleton: Skeleton3D) -> PhysicalBoneSimulator3D:
	var sim := PhysicalBoneSimulator3D.new()
	sim.name = "Ragdoll"
	skeleton.add_child(sim)
	for def in BONES:
		var bone_idx := skeleton.find_bone(def[0])
		if bone_idx < 0:
			continue
		var origin: Vector3 = skeleton.get_bone_global_rest(bone_idx).origin
		var target: Vector3
		var length := 0.2
		if def[1] != "":
			var child := skeleton.find_bone(def[1])
			target = skeleton.get_bone_global_rest(child).origin
			length = origin.distance_to(target)
		else:
			target = origin + Vector3(0, 0.22, 0)   # Kopf: nach oben
			length = 0.22
		var dir_global := (target - origin).normalized()
		var pb := PhysicalBone3D.new()
		pb.name = "Physical Bone " + String(def[0])
		pb.bone_name = def[0]
		pb.mass = def[3]
		pb.friction = 1.0
		pb.bounce = 0.0
		pb.linear_damp = 0.25
		pb.angular_damp = 1.2
		pb.collision_layer = 16
		pb.collision_mask = 1
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		pb.set("joint_constraints/swing_span", maxf(def[4], 100.0))   # enger verletzt die Ausgangslage und lässt den Körper explodieren
		pb.set("joint_constraints/twist_span", maxf(def[5], 80.0))
		sim.add_child(pb)
		# Körper: Kapsel, Y-Achse entlang des Knochens; Lage relativ zum Knochen (Knochenraum)
		var bone_rest := skeleton.get_bone_global_rest(bone_idx)
		var dir_local := bone_rest.basis.inverse() * dir_global
		var y := dir_local.normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y).normalized()
		var basis := Basis(x, y, z)
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = def[2]
		cap.height = maxf(length + def[2] * 0.6, def[2] * 2.0 + 0.01)
		cs.shape = cap
		pb.add_child(cs)
		pb.body_offset = Transform3D(basis, y * (length * 0.5))
		pb.joint_offset = Transform3D(Basis(y, -x, z), Vector3.ZERO)   # Kegelachse (X des Gelenks) entlang des Knochens
	return sim

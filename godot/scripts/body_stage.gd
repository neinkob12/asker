class_name BodyStage
extends Node3D
## Zusammensacken im fahrenden Wagen (Auftrag 67). Physik in einem bewegten Wagen aus lauter Kästen wackelt; deshalb fällt der Körper auf einer
## **Bühne**: weit über der Stadt steht für zwei, drei Sekunden der Ausschnitt des Wagens um ihn herum (Boden, Sitze, Wände, unsichtbar), darin
## ein Skelett ohne Bild. Dessen Haltung geht jedes Bild auf die gezeichnete Figur über, die im Wagen bleibt, auch in der Kurve und beim
## Bremsen. Liegt er still, verschwindet die Bühne, und die Haltung steht fest in den Knochen.

const HEIGHT := 1500.0                   # so hoch über der Stadt kommt nichts vorbei
const SPACING := 40.0
const TIME_MAX := 4.0
const TIME_MIN := 0.8

static var _slot := 0
static var live := 0

var person: SeatedPerson
var skeleton: Skeleton3D
var sim: PhysicalBoneSimulator3D
var age := 0.0
var _rest := 0.0


static func play(p: SeatedPerson, dir: Vector3, bone: String, at: Vector3) -> BodyStage:
	var src := p.skeleton
	var pose: Array[Transform3D] = []
	BodyHit.drawn(src, func() -> void:
		for i in src.get_bone_count():
			pose.append(src.get_bone_global_pose(i)))
	var s := BodyStage.new()
	s.name = "Buehne"
	s.person = p
	p.get_tree().root.add_child(s)
	_slot = (_slot + 1) % 16
	live += 1
	s.global_position = Vector3(SPACING * _slot, HEIGHT, 0)
	# Der Wagen steht auf der Bühne gerade: Ursprung = Querschnitt des Wagens an seinem Platz
	var frame: Transform3D = p.host.frame_of(p)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	for b: AABB in p.host.stage_boxes(p):
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = b.size
		cs.shape = box
		cs.position = b.get_center()
		body.add_child(cs)
	s.add_child(body)
	s.skeleton = Skeleton3D.new()
	for i in src.get_bone_count():
		s.skeleton.add_bone(src.get_bone_name(i))
	for i in src.get_bone_count():
		s.skeleton.set_bone_parent(i, src.get_bone_parent(i))
		s.skeleton.set_bone_rest(i, src.get_bone_rest(i))
	s.add_child(s.skeleton)
	s.skeleton.transform = frame.affine_inverse() * src.global_transform
	apply_pose(s.skeleton, pose_local(src, pose))
	s.sim = Ragdoll.build(s.skeleton)
	var turn := frame.basis.inverse()
	Ragdoll.start(s.sim, s.skeleton, {}, 0.0, (turn * dir).normalized() * 0.5)
	Ragdoll.nudge(s.sim, s.skeleton, bone, (turn * dir).normalized() * 9.0, s.to_global(frame.affine_inverse() * at))
	return s


## Haltungen im Skelettraum → je Knochen zum Elternknochen (so stehen sie im Skelett).
static func pose_local(sk: Skeleton3D, pose: Array[Transform3D]) -> Array:
	var out := []
	for i in pose.size():
		var up := sk.get_bone_parent(i)
		var l := pose[i] if up < 0 else pose[up].orthonormalized().affine_inverse() * pose[i]
		out.append(Transform3D(l.basis.orthonormalized(), l.origin))
	return out


static func apply_pose(sk: Skeleton3D, local: Array) -> void:
	for i in mini(local.size(), sk.get_bone_count()):
		sk.set_bone_pose_position(i, (local[i] as Transform3D).origin)
		sk.set_bone_pose_rotation(i, (local[i] as Transform3D).basis.get_rotation_quaternion())


func _physics_process(delta: float) -> void:
	age += delta
	Ragdoll.update(sim, delta)
	_rest = _rest + delta if age > TIME_MIN and Ragdoll.at_rest(sim) else 0.0
	if _rest > 0.25 or age > TIME_MAX or person == null or not is_instance_valid(person) or not person.is_inside_tree():
		finish()


func _process(_delta: float) -> void:
	if person != null and is_instance_valid(person) and person.skeleton != null:
		apply_pose(person.skeleton, _now())


func _now() -> Array:
	var inv := skeleton.global_transform.affine_inverse()
	var pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		pose.append(inv * Ragdoll.bone_world(sim, skeleton, skeleton.get_bone_name(i)))
	return pose_local(skeleton, pose)


func finish() -> void:
	if is_queued_for_deletion():
		return
	if person != null and is_instance_valid(person):
		var pose := _now()
		person.state["pose"] = pose
		if person.skeleton != null:
			apply_pose(person.skeleton, pose)
		person.stage = null
		person.settled.emit()
	Ragdoll.stop(sim)
	queue_free()


func _exit_tree() -> void:
	live -= 1

class_name PoseBlend
extends SkeletonModifier3D
## Posen von Hand setzen: weicher Übergang von einer festgehaltenen Pose (liegender Ragdoll) in die Animation,
## und die Aufsteh-Abfolge aus Schlüsselposen (`seq`, siehe PoseLib).
## `snapshot` sind Knochenposen im Skelettraum, `amount` 1 = ganz die Momentaufnahme, 0 = ganz die Animation/Abfolge.
## `seq_time` >= 0 spielt die Abfolge ab, `hold` hält deren erste Pose (liegen bleiben ohne Physik).

var snapshot: Array[Transform3D] = []
var amount := 0.0
var seq: Array = []
var seq_time := -1.0


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if not seq.is_empty() and seq_time >= 0.0:
		var locals := PoseLib.eval(seq, seq_time)
		for i in locals.size():
			sk.set_bone_pose_position(i, locals[i].origin)
			sk.set_bone_pose_rotation(i, locals[i].basis.get_rotation_quaternion())
	if snapshot.is_empty() or amount <= 0.001:
		return
	for i in sk.get_bone_count():
		var anim := sk.get_bone_global_pose(i)
		sk.set_bone_global_pose(i, anim.interpolate_with(snapshot[i], amount))

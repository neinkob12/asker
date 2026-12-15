class_name PoseBlend
extends SkeletonModifier3D
## Weicher Übergang von einer festgehaltenen Pose (liegender Ragdoll) in die Animation (Aufstehen).
## `snapshot` sind Knochenposen im Skelettraum, `amount` 1 = ganz die Momentaufnahme, 0 = ganz die Animation.

var snapshot: Array[Transform3D] = []
var amount := 0.0


func _process_modification() -> void:
	if snapshot.is_empty() or amount <= 0.001:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	for i in sk.get_bone_count():
		var anim := sk.get_bone_global_pose(i)
		sk.set_bone_global_pose(i, anim.interpolate_with(snapshot[i], amount))

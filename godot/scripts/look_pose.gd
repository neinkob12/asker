class_name LookPose
extends SkeletonModifier3D
## Dreht Hals und Kopf zu einem Ziel (die Figur schaut den Spieler an). Gewicht 0 = aus. Der Körper schaut nach +Z im
## Skelettraum; `yaw` und `pitch` sind der gewünschte Blick relativ zum Körper (Bogenmaß), begrenzt vom Aufrufer.

var weight := 0.0
var yaw := 0.0
var pitch := 0.0
const NECK_SHARE := 0.4
const HEAD_SHARE := 0.6
var _neck := -1
var _head := -1


func _process_modification() -> void:
	if weight <= 0.001:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	if _head < 0:
		_neck = sk.find_bone("DEF-neck")
		_head = sk.find_bone("DEF-head")
	for pair in [[_neck, NECK_SHARE], [_head, HEAD_SHARE]]:
		var i: int = pair[0]
		if i < 0:
			continue
		var share: float = pair[1] * weight
		var g := sk.get_bone_global_pose(i)
		g.basis = Basis(Vector3.UP, yaw * share) * Basis(Vector3.RIGHT, -pitch * share) * g.basis
		sk.set_bone_global_pose(i, g)

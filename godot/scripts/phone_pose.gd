class_name PhonePose
extends SkeletonModifier3D
## Hebt den rechten Arm vor die Brust und neigt den Kopf: „aufs Handy schauen“. `amount` 0 = aus, 1 = ganz.
## Dreht die Knochen im Skelettraum um ihre Gelenke (Nicken um die X-Achse; die Figur schaut nach +Z).

var amount := 0.0
const STEPS := [
	["DEF-upper_arm.R", -48.0],
	["DEF-forearm.R", -78.0],
	["DEF-head", 24.0],
]
var _idx: Dictionary = {}


func _process_modification() -> void:
	if amount <= 0.001:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	for s in STEPS:
		var name: String = s[0]
		if not _idx.has(name):
			_idx[name] = sk.find_bone(name)
		var i: int = _idx[name]
		if i < 0:
			continue
		var g := sk.get_bone_global_pose(i)
		g.basis = Basis(Vector3.RIGHT, deg_to_rad(float(s[1]) * amount)) * g.basis
		sk.set_bone_global_pose(i, g)

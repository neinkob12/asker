class_name PhonePose
extends SkeletonModifier3D
## Hebt den rechten Arm vor die Brust und neigt den Kopf: „aufs Handy schauen“. `amount` 0 = aus, 1 = ganz.
## Dreht die Knochen im Skelettraum um ihre Gelenke (die Figur schaut nach +Z, der Arm hängt nach unten):
## erst nach vorn (um X), dann zur Körpermitte (um Y); Unterarm kommt waagerecht vor den Bauch, der Kopf nickt.

var amount := 0.0
## [Knochen, Grad um X (negativ = nach vorn), Grad um Y (positiv = zur Mitte, für den rechten Arm)]
const STEPS := [
	["DEF-upper_arm.R", -26.0, 26.0],
	["DEF-forearm.R", -46.0, 6.0],
	["DEF-hand.R", -12.0, 0.0],
	["DEF-head", 18.0, 0.0],
]
var _idx: Dictionary = {}


func _process_modification() -> void:
	if amount <= 0.001:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	for s in STEPS:
		var bone_name: String = s[0]
		if not _idx.has(bone_name):
			_idx[bone_name] = sk.find_bone(bone_name)
		var i: int = _idx[bone_name]
		if i < 0:
			continue
		var g := sk.get_bone_global_pose(i)
		g.basis = Basis(Vector3.UP, deg_to_rad(float(s[2]) * amount)) * Basis(Vector3.RIGHT, deg_to_rad(float(s[1]) * amount)) * g.basis
		sk.set_bone_global_pose(i, g)
	if sk.has_meta(&"leute"):                    # Auftrag 68: realistische Leute halten es in der Handfläche
		LeuteHandy.hold(sk, amount)

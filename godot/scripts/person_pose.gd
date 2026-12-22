class_name PersonPose
extends SkeletonModifier3D
## Persönliche Haltung über der Animation (Auftrag 55, Strang figures): Rücken, Kopf und Schultern kippen je nach Person
## (`PersonStyle`), die Schultern rollen im Takt der Schritte, der Brustkorb atmet, bei Schreck zucken Schultern und Kopf hoch,
## beim Gruß nickt der Kopf. Alles sind Gewichte, die `PersonLife` jeden Schritt setzt; hier wird nur gerechnet.
## Gedreht wird im Skelettraum (Körper schaut nach +Z, +Y oben): Nicken um X (positiv = nach vorn), Rollen um Z.

var weight := 1.0
var style := {}                         # aus PersonStyle.of
var walk_amount := 0.0                  # 0 steht .. 1 geht/läuft
var phase := 0.0                        # Takt der Schritte (rad)
var breath := 0.0                       # -1 .. 1, Atemzug
var startle := 0.0                      # 0 .. 1
var nod := 0.0                          # -1 .. 1 (Kopfnicken)
var stand_amount := 1.0                 # Gewicht der Standhaltung (Rücken rund usw.), im Sitzen kleiner
var weight_shift := 0.0                 # -1 .. 1: Gewicht auf einem Bein (Becken kippt zur Seite)
var spent := 0.0                        # 0 .. 1: außer Atem, vorgebeugt
var _ids := {}


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


func _rot(sk: Skeleton3D, bone: String, basis_mul: Basis) -> void:
	var i := _bone(sk, bone)
	if i < 0:
		return
	var g := sk.get_bone_global_pose(i)
	g.basis = basis_mul * g.basis
	sk.set_bone_global_pose(i, g)


func _process_modification() -> void:
	if weight <= 0.001 or style.is_empty():
		return
	var sk := get_skeleton()
	if sk == null:
		return
	var w := weight
	var slouch := float(style["slouch"]) * stand_amount
	var head_p := float(style["head_pitch"]) * stand_amount
	var hunch := float(style["hunch"]) * stand_amount
	# 1 = linker Fuß vorn, -1 = rechter (aus der Pose gelesen, also immer im Takt der Schritte)
	var step := clampf((sk.get_bone_global_pose(_bone(sk, "DEF-foot.L")).origin.z - sk.get_bone_global_pose(_bone(sk, "DEF-foot.R")).origin.z) * 1.8, -1.0, 1.0) if walk_amount > 0.01 else 0.0
	var roll := step * float(style["shoulder_roll"]) * walk_amount
	var hip := step * float(style["hip_sway"]) * walk_amount
	var br := breath * float(style["breath_amount"])
	# Rücken: Hüfte kippt zur Seite (Standbein), darüber wölbt sich der Rücken
	_rot(sk, "DEF-spine.001", Basis(Vector3.BACK, (hip + weight_shift * 0.035) * w) * Basis(Vector3.RIGHT, (slouch * 0.4 + spent * FiguresBalance.SPENT_LEAN) * w))
	_rot(sk, "DEF-spine.002", Basis(Vector3.RIGHT, (slouch * 0.35 - startle * FiguresBalance.STARTLE_AMOUNT * 0.2) * w))
	# Brustkorb: Schulterrollen gegen das Becken, Atmung hebt den Brustkorb
	_rot(sk, "DEF-spine.003", Basis(Vector3.BACK, (-roll - hip * 0.5) * w) * Basis(Vector3.RIGHT, (slouch * 0.25 - br - startle * FiguresBalance.STARTLE_AMOUNT * 0.15) * w))
	# Schultern hochgezogen (Haltung, Schreck, Einatmen)
	var up := (hunch + startle * FiguresBalance.STARTLE_AMOUNT * 0.6 + maxf(br, 0.0) * 0.8) * w
	_rot(sk, "DEF-shoulder.L", Basis(Vector3.BACK, up))
	_rot(sk, "DEF-shoulder.R", Basis(Vector3.BACK, -up))
	# Kopf: vorgeschoben, bei Schreck zurück, Nicken
	var pitch := (head_p - startle * FiguresBalance.STARTLE_AMOUNT * 0.6 + nod * 0.28 - slouch * 0.5 - spent * FiguresBalance.SPENT_LEAN * 0.6) * w
	_rot(sk, "DEF-neck", Basis(Vector3.RIGHT, pitch * 0.4))
	_rot(sk, "DEF-head", Basis(Vector3.RIGHT, pitch * 0.6) * Basis(Vector3.BACK, roll * 0.5 * w))

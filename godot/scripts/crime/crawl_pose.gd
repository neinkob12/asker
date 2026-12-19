class_name CrawlPose
extends RefCounted
## Kriechhaltung (Auftrag 55, Strang „gore“): zwei Posen der Bauchlage, in denen abwechselnd ein Arm nach vorn greift und
## das gegenüberliegende Bein angewinkelt wird. Aus der Schlüsselpose „belly“ einer Figur abgeleitet (`PoseLib.key_poses`);
## `Pedestrian` wechselt sie weich (PoseBlend-Abfolge), während die Figur über den Boden rutscht.

const ARM_REACH_DEG := 125.0             # so weit zieht der vordere Arm nach vorn (hinten bleibt er am Körper)
const ARM_BACK_DEG := -8.0
const KNEE_DEG := 48.0                   # Knie des angewinkelten Beins
const THIGH_DEG := 16.0
const SPINE_TWIST_DEG := 7.0             # Oberkörper dreht leicht mit


## Gibt [Pose A, Pose B] zurück (lokale Posen wie `PoseLib.key_poses`). In A greift der linke Arm, in B der rechte.
static func build(skeleton: Skeleton3D, belly_local: Array[Transform3D]) -> Array:
	return [_pose(skeleton, belly_local, "L"), _pose(skeleton, belly_local, "R")]


static func _pose(skeleton: Skeleton3D, belly_local: Array[Transform3D], reach_side: String) -> Array[Transform3D]:
	var g := PoseLib.to_globals(skeleton, belly_local)
	var other := "R" if reach_side == "L" else "L"
	# Der Arm greift nach vorn (+Z in der Bauchlage, Kopf voran): Drehung um die Querachse, hoch und nach vorn
	PoseLib.rotate_subtree(skeleton, g, "DEF-upper_arm." + reach_side, Vector3.RIGHT, deg_to_rad(ARM_REACH_DEG))
	PoseLib.rotate_subtree(skeleton, g, "DEF-upper_arm." + other, Vector3.RIGHT, deg_to_rad(ARM_BACK_DEG))
	# Das Bein auf der Seite des greifenden Arms zieht nach, das Knie geht nach oben
	PoseLib.rotate_subtree(skeleton, g, "DEF-thigh." + reach_side, Vector3.RIGHT, deg_to_rad(THIGH_DEG))
	PoseLib.rotate_subtree(skeleton, g, "DEF-shin." + reach_side, Vector3.RIGHT, deg_to_rad(KNEE_DEG))
	var twist := SPINE_TWIST_DEG if reach_side == "L" else -SPINE_TWIST_DEG
	PoseLib.rotate_subtree(skeleton, g, "DEF-spine.001", Vector3.UP, deg_to_rad(twist))
	return PoseLib.to_locals(skeleton, g)


## Wie weit die Hand einer Seite vor der Schulter liegt (m, in Blickrichtung des Kopfes = +Z), für Prüfskripte.
static func hand_ahead(skeleton: Skeleton3D, local_pose: Array[Transform3D], side: String) -> float:
	var g := PoseLib.to_globals(skeleton, local_pose)
	var hand := g[skeleton.find_bone("DEF-hand." + side)].origin
	var shoulder := g[skeleton.find_bone("DEF-upper_arm." + side)].origin
	return hand.z - shoulder.z

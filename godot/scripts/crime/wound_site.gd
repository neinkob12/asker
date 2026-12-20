class_name WoundSite
extends RefCounted
## Wo am Körper hat es getroffen? (Auftrag 55, Strang „gore“) Rechnet einen Trefferpunkt in Weltkoordinaten auf den nächsten
## Körperabschnitt des Skeletts um (Kopf, Brust, Bauch, Arm, Bein; links/rechts) und liefert die Stelle auf der Haut, an der
## eine Wunde sitzt, in Koordinaten des Knochens (folgt also jeder Bewegung, auch der Ragdoll). Die Kapsel eines Passanten ist
## dicker als sein Körper, darum wird der Treffer auf den Abschnitt zurückgeholt (Radius je Teil in `GoreBalance.BODY_RADIUS`).
## Reine Rechnung ohne Zufall; fehlt das Skelett, kommt ein leeres Ergebnis.

## Abschnitte: [Teil, Seite, Anfangsknochen, Endknochen ("" = ein Stück nach oben), Radiusname]
const SEGMENTS := [
	["head", "", "DEF-head", "", "head"],
	["chest", "", "DEF-spine.002", "DEF-neck", "chest"],
	["belly", "", "DEF-spine.001", "DEF-spine.002", "belly"],
	["belly", "", "DEF-hips", "DEF-spine.001", "belly"],
	["arm", "L", "DEF-upper_arm.L", "DEF-forearm.L", "arm"],
	["arm", "L", "DEF-forearm.L", "DEF-hand.L", "arm"],
	["arm", "R", "DEF-upper_arm.R", "DEF-forearm.R", "arm"],
	["arm", "R", "DEF-forearm.R", "DEF-hand.R", "arm"],
	["leg", "L", "DEF-thigh.L", "DEF-shin.L", "leg"],
	["leg", "L", "DEF-shin.L", "DEF-foot.L", "leg"],
	["leg", "R", "DEF-thigh.R", "DEF-shin.R", "leg"],
	["leg", "R", "DEF-shin.R", "DEF-foot.R", "leg"],
]
const HEAD_LENGTH := 0.2                 # m: der Kopfknochen hat kein Ende, der Kopf reicht so weit nach oben


## Welche Teile je Trefferzone (Höhe, `Pedestrian.zone_of`) in Frage kommen: die Kapsel eines Passanten ist dicker als sein Körper,
## ein Kopftreffer soll nie als Brust gelten und ein Treffer unterhalb der Hüfte nie als Arm.
const PARTS_BY_ZONE := {"head": ["head"], "torso": ["chest", "belly", "arm"], "legs": ["leg"]}

## `ped` braucht `skeleton`; `hit_world` ist der Treffer, `dir` die Flugrichtung des Geschosses (Welt, darf null sein), `zone`
## die Trefferzone ("head", "torso", "legs", leer = alle Teile). Gibt {part, side, bone, lpos, lnormal} zurück
## (`lpos`, `lnormal` im Raum des Knochens `bone`), oder {} ohne Skelett.
static func find(ped: Node, hit_world: Vector3, dir: Vector3, zone := "") -> Dictionary:
	var sk := ped.get("skeleton") as Skeleton3D
	if sk == null:
		return {}
	var to_sk := sk.global_transform.affine_inverse()
	var p: Vector3 = to_sk * hit_world
	var away: Vector3 = -(to_sk.basis * dir).normalized() if dir.length() > 0.01 else Vector3.BACK
	var best := {}
	var best_d := INF
	var allowed: Array = PARTS_BY_ZONE.get(zone, [])
	for seg in SEGMENTS:
		var s: Array = seg
		if not allowed.is_empty() and not (String(s[0]) in allowed):
			continue
		var i0 := sk.find_bone(String(s[2]))
		if i0 < 0:
			continue
		var pose0 := sk.get_bone_global_pose(i0)
		var a: Vector3 = pose0.origin
		var b: Vector3
		if String(s[3]) == "":
			b = a + pose0.basis.y.normalized() * HEAD_LENGTH
		else:
			var i1 := sk.find_bone(String(s[3]))
			if i1 < 0:
				continue
			b = sk.get_bone_global_pose(i1).origin
		var c := _closest(a, b, p)
		var rad: float = float(GoreBalance.BODY_RADIUS[String(s[4])])
		var d := p.distance_to(c) - rad
		if d < best_d:
			best_d = d
			best = {"seg": s, "c": c, "rad": rad, "pose": pose0}
	if best.is_empty():
		return {}
	var seg_info: Array = best["seg"]
	var c2: Vector3 = best["c"]
	var radial := p - c2
	if radial.length() < 0.015:
		radial = away
	radial = radial.normalized()
	var surface: Vector3 = c2 + radial * float(best["rad"])
	var pose: Transform3D = best["pose"]
	var inv := pose.affine_inverse()
	return {
		"part": String(seg_info[0]), "side": String(seg_info[1]), "bone": String(seg_info[2]),
		"lpos": inv * surface, "lnormal": (inv.basis * radial).normalized(),
	}


static func _closest(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.000001:
		return a
	return a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0)

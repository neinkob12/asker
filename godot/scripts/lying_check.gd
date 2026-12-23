class_name LyingCheck
extends RefCounted
## Misst, wie eine liegende Figur aussieht (Prüfskript und Laufzeit): flach, gestreckt, nichts im Boden, nichts vertauscht.

const MAX_HEIGHT := 0.35        # Hüfte und Kopf liegen höchstens so hoch über dem Boden
const MIN_STRETCH := 1.2        # Kopf bis Füße mindestens so weit auseinander
const MIN_BELOW := -0.04        # tiefer als das im Boden gilt als versunken
const CROSS := 0.30             # so weit dürfen sich Füße / Hände über die Mitte hinaus kreuzen


static var _sim: PhysicalBoneSimulator3D


static func _w(skeleton: Skeleton3D, bone: String) -> Vector3:
	return Ragdoll.bone_world(_sim, skeleton, bone).origin


## Werte der aktuellen Lage; `ground` ist die Bodenhöhe.
static func measure(sim: PhysicalBoneSimulator3D, skeleton: Skeleton3D, ground: float) -> Dictionary:
	_sim = sim
	var hips := _w(skeleton, "DEF-hips")
	var head := _w(skeleton, "DEF-head")
	var fl := _w(skeleton, "DEF-foot.L")
	var fr := _w(skeleton, "DEF-foot.R")
	var hl := _w(skeleton, "DEF-hand.L")
	var hr := _w(skeleton, "DEF-hand.R")
	var al := _w(skeleton, "DEF-upper_arm.L")
	var ar := _w(skeleton, "DEF-upper_arm.R")
	var lat := (al - ar)
	lat.y = 0.0
	var side := lat.normalized() if lat.length() > 0.05 else Vector3.RIGHT
	var lowest := 9.0
	var highest_limb := -9.0
	for b in ["DEF-hips", "DEF-head", "DEF-foot.L", "DEF-foot.R", "DEF-hand.L", "DEF-hand.R", "DEF-shin.L", "DEF-shin.R", "DEF-forearm.L", "DEF-forearm.R", "DEF-spine.002"]:
		lowest = minf(lowest, _w(skeleton, b).y - ground)
	for b in ["DEF-hips", "DEF-head"]:
		highest_limb = maxf(highest_limb, _w(skeleton, b).y - ground)
	var feet_mid := (fl + fr) * 0.5
	return {
		"hips_h": hips.y - ground,
		"head_h": head.y - ground,
		"stretch": head.distance_to(feet_mid),
		"hand_foot": minf(hl.distance_to(fl), minf(hl.distance_to(fr), minf(hr.distance_to(fl), hr.distance_to(fr)))),
		"lowest": lowest,
		"cross_feet": (fr - fl).dot(side),      # Standard: links bei +side, also fr-fl negativ ... positiv = gekreuzt
		"cross_hands": (hr - hl).dot(side),
	}


static func problems(m: Dictionary) -> Array:
	var out: Array = []
	if m["hips_h"] > MAX_HEIGHT:
		out.append("Hüfte zu hoch %.2f" % m["hips_h"])
	if m["head_h"] > MAX_HEIGHT:
		out.append("Kopf zu hoch %.2f" % m["head_h"])
	if m["stretch"] < MIN_STRETCH:
		out.append("nicht gestreckt %.2f" % m["stretch"])
	if m["lowest"] < MIN_BELOW:
		out.append("im Boden %.2f" % m["lowest"])
	if m["cross_feet"] > CROSS:
		out.append("Füße gekreuzt %.2f" % m["cross_feet"])
	if m["cross_hands"] > CROSS:
		out.append("Hände gekreuzt %.2f" % m["cross_hands"])
	return out


static func is_clean(sim: PhysicalBoneSimulator3D, skeleton: Skeleton3D, ground: float) -> bool:
	return problems(measure(sim, skeleton, ground)).is_empty()


## Boden unter einem Punkt (Ebene Welt), INF wenn da keiner ist.
static func _floor(sim: Node3D, p: Vector3) -> float:
	var hit := sim.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.45, 0), p - Vector3(0, 2, 0), 1))
	return INF if hit.is_empty() else (hit["position"] as Vector3).y


## Natürlich liegen geblieben (Auftrag 65): Er lehnt nicht aufrecht und steckt nicht im Boden; gemessen am Boden unter jedem Körperteil,
## gekrümmte Beine und verdrehte Arme sind erlaubt. Maß für Prüfungen auf freiem Platz; ob jemand liegen bleibt, entscheidet `can_stay`.
static func is_natural(sim: PhysicalBoneSimulator3D, skeleton: Skeleton3D) -> bool:
	_sim = sim
	for b in ["DEF-hips", "DEF-head", "DEF-spine.002", "DEF-foot.L", "DEF-foot.R"]:
		var p := _w(skeleton, b)
		var y := _floor(sim, p)
		if y == INF:
			continue
		if p.y - y > 0.55 or p.y - y < -0.12:
			return false
	# Zusammengeklappt (Kopf auf den Knien) liegt niemand natürlich da
	var feet := (_w(skeleton, "DEF-foot.L") + _w(skeleton, "DEF-foot.R")) * 0.5
	return _w(skeleton, "DEF-head").distance_to(feet) > 0.85


## Darf er genau so liegen bleiben? Ja, solange er irgendwo aufliegt und nirgends im Boden steckt. Wer an einer Wand zusammengesackt ist, sitzt
## oder lehnt eben (Rückmeldung des Spielers: Tote wurden nachträglich gerade hingelegt).
static func can_stay(sim: PhysicalBoneSimulator3D, skeleton: Skeleton3D) -> bool:
	_sim = sim
	var nearest := INF
	for b in ["DEF-hips", "DEF-head", "DEF-spine.002", "DEF-foot.L", "DEF-foot.R"]:
		var p := _w(skeleton, b)
		var y := _floor(sim, p)
		if y == INF:
			continue
		if p.y - y < -0.12:
			return false
		nearest = minf(nearest, p.y - y)
	return nearest < 0.45 or nearest == INF

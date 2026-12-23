class_name GunPlace
extends RefCounted
## In was für einem Raum fällt ein Schuss (Auftrag 65)? Neun Strahlen: Decke, dazu acht Richtungen. Gibt "room", "station", "alley" oder "street".

const CEILING := 6.5
const NARROW := 11.0                     # zwei Wände gegenüber, zusammen näher als das: Gasse, Hof, Durchfahrt


static func at(world: World3D, pos: Vector3) -> String:
	if world == null:
		return "street"
	if WorldDepth.is_below(pos):
		return "station"
	var space := world.direct_space_state
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(pos, pos + Vector3(0, CEILING, 0), 1)).is_empty():
		return "room"
	var far: Array[float] = []
	for i in 8:
		var d := Vector3(cos(i * TAU / 8.0), 0.12, sin(i * TAU / 8.0))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos, pos + d * 30.0, 1))
		far.append(pos.distance_to(hit["position"]) if not hit.is_empty() else 30.0)
	for i in 4:
		if far[i] + far[i + 4] < NARROW:
			return "alley"
	return "street"

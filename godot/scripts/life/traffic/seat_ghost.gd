class_name SeatGhost
extends Node3D
## Ein Fahrgast sitzt als echte Figur im Wagen und dreht sich gerade zur Tür hinein oder hinaus (`RideHail`). Der Wagenkörper hielte jede
## Kugel ab; dieser Knoten an der Figur meldet sie bei `BodyHit.cast` als Insassen an (Auftrag 67). Getroffen wird die Figur selbst: `Shot`
## findet sie über `ped_of`. Steht sie auf, gilt wieder nur ihr eigener Körper. Ohne `Pedestrian` im Text (siehe `CarOccupant`).

const SIT := 10                            # `Pedestrian.State.SIT` (`check_car_people` vergleicht)

var veh: TrafficVeh


static func add(ped: Node3D, v: TrafficVeh) -> void:
	for c in ped.get_children():
		if c is SeatGhost:
			(c as SeatGhost).veh = v
			return
	var g := SeatGhost.new()
	g.name = "Platz"
	g.veh = v
	g.add_to_group(BodyHit.SEATED)
	g.set_meta("contact_kind", "person")
	ped.add_child(g)


func host_is(node: Node) -> bool:
	return node != null and veh != null and node == veh.node


func dead() -> bool:
	return bool(get_parent().get("dead"))


func body_ray(from: Vector3, to: Vector3, grow := 0.0) -> Dictionary:
	var ped := get_parent() as Node3D
	if veh == null or ped == null or int(ped.get("state")) != SIT:
		return {}
	return BodyHit.of_ped(ped, from, to, grow)

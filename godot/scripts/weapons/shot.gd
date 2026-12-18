class_name Shot
extends RefCounted
## Schuss als Strahl und Verteilung des Treffers (Auftrag 54). Der Strahl läuft über die Ebenen 1 (Welt), 4 (Fahrzeuge),
## 8 (Passanten), 16 (Ragdoll-Knochen) und 32 (Gegenstände). Treffer gehen an:
##   Passanten und Verkäufer (auch liegende Körper)  `Pedestrian.take_shot`, dazu Blutspritzer und -fleck
##   fahrbare Autos (`Vehicle`)                      `apply_damage`, Funken
##   Autos des Verkehrs, Bahn, parkende Autos        nur Funken
##   leichte Gegenstände (Gruppe physprops)          `PhysProps.kick` plus Stoß, Staub
##   Welt                                            Einschussloch und Staub

const MASK := 1 | 4 | 8 | 16 | 32


## Strahl von `from` in Richtung `dir` über die Länge `length`. Leer, wenn nichts getroffen wird.
static func cast(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, length: float, exclude: Array = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * length, MASK)
	q.collide_with_areas = false
	q.exclude = exclude
	return space.intersect_ray(q)


## Der Passant, zu dem ein getroffener Körper gehört (Körper selbst oder ein Ragdoll-Knochen), sonst null.
static func ped_of(node: Node) -> Pedestrian:
	var n := node
	for i in 8:
		if n == null:
			return null
		if n is Pedestrian:
			return n as Pedestrian
		n = n.get_parent()
	return null


## Verteilt einen Treffer. Gibt {kind, pos, normal, ped, zone, killed, damage} zurück; `kind` ist "none", "ped", "vehicle",
## "prop" oder "world". `gore` darf null sein (dann ohne Blut, Löcher und Funken).
static func apply(hit: Dictionary, dir: Vector3, def: Dictionary, shooter_pos: Vector3, gore: Gore) -> Dictionary:
	var out := {"kind": "none", "pos": Vector3.ZERO, "normal": Vector3.UP, "ped": null, "zone": "", "killed": false, "damage": 0.0}
	if hit.is_empty():
		return out
	var col := hit["collider"] as Node
	var pos: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	out["pos"] = pos
	out["normal"] = normal
	var ped := ped_of(col)
	if ped != null:
		var alive_before := not ped.dead
		var r := ped.take_shot(dir, float(def.get("damage", 10.0)), shooter_pos, pos, def.get("zones", {}))
		out["kind"] = "ped"
		out["ped"] = ped
		out["zone"] = r["zone"]
		out["damage"] = r["damage"]
		out["killed"] = bool(r["killed"]) and alive_before
		if gore != null and float(r["damage"]) > 0.0:
			gore.spurt(pos, dir * 0.6 + normal * 0.4 + Vector3(0, 0.25, 0))
			gore.stain_at(pos + dir.normalized() * 0.7, 0.45 + minf(float(r["damage"]) / 90.0, 0.4))
			if out["killed"]:
				var body := ped
				ped.get_tree().create_timer(1.3).timeout.connect(func() -> void:
					if is_instance_valid(body) and gore.is_inside_tree():
						gore.stain_at(body.global_position, CrimeBalance.BODY_BLOOD_SIZE))
		return out
	# Fahrer auf Rad oder Roller im Verkehr (Auftrag 55, `riders`): der Körper meldet Zone, Schaden und Tod selbst
	if col.has_method("take_shot"):
		var rr: Dictionary = col.call("take_shot", dir, float(def.get("damage", 10.0)), shooter_pos, pos, def.get("zones", {}))
		if bool(rr.get("rider_hit", false)):
			var rider := rr.get("ped") as Node3D
			out["kind"] = "ped"
			out["ped"] = rider
			out["zone"] = rr["zone"]
			out["damage"] = rr["damage"]
			out["killed"] = bool(rr["killed"])
			if gore != null and float(rr["damage"]) > 0.0 and rider != null:
				gore.spurt(pos, dir * 0.6 + normal * 0.4 + Vector3(0, 0.25, 0))
				gore.stain_at(pos + dir.normalized() * 0.7, 0.45 + minf(float(rr["damage"]) / 90.0, 0.4))
				if out["killed"]:
					rider.get_tree().create_timer(1.3).timeout.connect(func() -> void:
						if is_instance_valid(rider) and gore.is_inside_tree():
							gore.stain_at(rider.global_position, CrimeBalance.BODY_BLOOD_SIZE))
			return out
	if col is Vehicle:
		(col as Vehicle).apply_damage(float(def.get("vehicle_damage", 8.0)), (col as Vehicle).to_local(pos))
		out["kind"] = "vehicle"
		if gore != null:
			gore.sparks(pos, normal)
		return out
	if col.is_in_group("traffic_vehicles") or col.is_in_group("trams") or col.has_meta("parked_car"):
		out["kind"] = "vehicle"
		if gore != null:
			gore.sparks(pos, normal)
		return out
	if col is RigidBody3D and col.is_in_group("physprops"):
		var rb := col as RigidBody3D
		PhysProps.kick(rb, pos, dir)
		rb.apply_impulse(dir.normalized() * float(def.get("prop_impulse", 3.0)), pos - rb.global_position)
		out["kind"] = "prop"
		if gore != null:
			gore.dust(pos, normal)
		return out
	out["kind"] = "world"
	if gore != null:
		gore.hole(pos, normal)
		gore.dust(pos, normal)
	return out

class_name CarOccupant
extends Node3D
## Macht einen Platz in einem Auto des Verkehrs treffbar (Auftrag 67). Der Knoten sitzt auf dem Sitz und steht in der Gruppe `seated_people`;
## `BodyHit.cast` und `Shot.apply` sprechen ihn an wie `SeatedPerson` in Bus und Bahn. Wer da sitzt, wo die Kapseln liegen und was mit Toten
## geschieht, steht in `CarPeople`; was der Wagen danach tut, entscheidet der Verkehr (`TrafficSystem.person_struck`).

var car: Node3D                            # `TrafficCarBody`
var people: CarPeople
var seat := 0


static func add(body: Node3D, crew: CarPeople, i: int) -> CarOccupant:
	var o := CarOccupant.new()
	o.name = "Sitz%d" % i
	o.car = body
	o.people = crew
	o.seat = i
	o.position = crew.head_of(i) + Vector3(0.0, -1.2, 0.0)          # `BodyHit.cast` sucht 0,8 m über dem Knoten
	o.add_to_group(BodyHit.SEATED)
	o.set_meta("contact_kind", "person")
	body.add_child(o)
	return o


func person() -> CarPeople.Person:
	return people.in_seat(seat)


func dead() -> bool:
	var p := person()
	return p == null or p.dead


func host_is(node: Node) -> bool:
	return node != null and node == car


func body_ray(from: Vector3, to: Vector3, grow := 0.0) -> Dictionary:
	if not is_visible_in_tree():
		return {}
	car.call("sync_people")
	var p := person()
	if p == null:
		return {}
	var xf := car.global_transform
	var inv := xf.affine_inverse()
	var h := people.ray(p, inv * from, inv * to, grow)
	if h.is_empty():
		return {}
	var part: Array = CarPeople.PARTS[h["cap"]]
	return {"t": h["t"], "position": xf * (h["position"] as Vector3), "normal": (xf.basis * (h["normal"] as Vector3)).normalized(),
			"group": h["cap"], "bone": part[1], "part": part[2], "side": part[3], "zone": part[4]}


## Kugel oder Klinge. Rückgabe wie bei `SeatedPerson.take_shot`.
func take_shot(dir: Vector3, damage: float, shooter: Vector3, at: Vector3, zones := {}) -> Dictionary:
	var p := person()
	if p == null:
		return {}
	var xf := car.global_transform
	var here := xf.affine_inverse() * at
	var cap := people.cap_at(p, here)
	var part: Array = CarPeople.PARTS[cap]
	var zone := String(part[4])
	var site := {"cap": cap, "bone": part[1], "part": part[2], "side": part[3], "zone": zone}
	var out := {"rider_hit": true, "ped": self, "zone": zone, "damage": 0.0, "killed": false, "site": site}
	if p.dead:
		return out
	var dealt := damage * float(zones.get(zone, CrimeBalance.ZONE_MULT[zone]))
	var d := (xf.basis.inverse() * dir).normalized()
	if String(part[2]) == "arm" and CarPeople.capsule(here, d, p.a[3], p.b[3], CarPeople.RADII[3]) < 0.0:
		dealt *= CrimeBalance.ARM_MULT
	out["damage"] = dealt
	out["killed"] = _lose(p, dealt, d, shooter)
	return out


## Schlag oder Stich durch eine offene Scheibe (`TrafficCarBody.take_punch`).
func take_punch(dir: Vector3, damage: float, from: Vector3) -> Dictionary:
	var p := person()
	if p == null or p.dead:
		return {"killed": false, "damage": 0.0}
	return {"killed": _lose(p, damage, (car.global_transform.basis.inverse() * dir).normalized(), from), "damage": damage}


func _lose(p: CarPeople.Person, damage: float, local_dir: Vector3, from: Vector3) -> bool:
	p.health -= damage
	if p.health <= 0.0:
		people.kill(p, local_dir)
	car.call("person_struck", p, local_dir, from)
	return p.dead


## Blut bleibt im Wagen: Wunde am Körper, Nebel, Spritzer innen an der Scheibe hinter ihm. `Gore` prüft die Stufe selbst.
func bleed(gore: Node, at: Vector3, dir: Vector3, normal: Vector3, damage: float, _killed: bool, site: Dictionary) -> void:
	var p := person()
	if p == null or int(gore.level) <= 0:
		return
	gore.spurt_in(at, dir * 0.6 + normal * 0.4 + Vector3(0, 0.25, 0))
	var inv := car.global_transform.affine_inverse()
	people.add_wound(p, int(site.get("cap", 3)), inv * at, 0.034 + minf(damage / 2400.0, 0.03))
	car.call("blood_on_glass", inv * at, (inv.basis * dir).normalized(), 0.10 + minf(damage / 700.0, 0.12))

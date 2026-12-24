class_name Blast
extends RefCounted
## Druckwelle einer Explosion (Auftrag 66, docs/autobrand.md): tödlich direkt am Fahrzeug, weiter weg wirft sie um und verletzt; eine Wand
## dazwischen schützt fast ganz, ein Auto zur Hälfte. Gemessen wird ab der Karosserie. Was Systemen gehört (geparkte Autos, Räder,
## Straßendinge, brennende Kleidung) und den Spieler macht `FireHarm` über das Ereignis `vehicle_exploded`.

const B := preload("res://scripts/carfire/fire_balance.gd")


## Schaden in `s` Metern Abstand zur Karosserie; `cov` = Deckung 0..1, `k` = Größe der Explosion. INF = tot.
static func damage_at(s: float, cov: float, k: float, base: float) -> float:
	if s <= B.BLAST_DEAD * k and cov < 0.6:
		return INF
	var fall := clampf(1.0 - (s - B.BLAST_DEAD * k) / ((B.BLAST_HURT - B.BLAST_DEAD) * k), 0.0, 1.0)
	return base * fall * (1.0 - cov * B.COVER_SHARE)


## Abstand eines Punktes zum Kasten des Dings; Höhe zählt ab 2 m darüber oder darunter.
static func gap(src: Node3D, box: AABB, p: Vector3) -> float:
	var flat := Blaze.box_gap(src.global_transform, box.get_center(), box.size * 0.5, p)
	return Vector2(flat, maxf(absf(p.y - src.global_position.y) - 2.0, 0.0)).length()


static func rids(src: Node3D) -> Array[RID]:
	var out: Array[RID] = []
	if src is CollisionObject3D:
		out.append((src as CollisionObject3D).get_rid())
	return out


static func run(src: Node3D, pos: Vector3, box: AABB, k := 1.0) -> void:
	var tree := src.get_tree()
	var world := src.get_world_3d()
	var skip := rids(src)
	for n in tree.get_nodes_in_group(BodyHit.BODIES) + tree.get_nodes_in_group(BodyHit.SEATED):      # auch in Läden und Fahrzeugen (Auftrag 67)
		var p := n as Node3D
		if p == null or not p.is_inside_tree() or p.is_queued_for_deletion() or p.global_position.distance_to(pos) > B.FEAR_BOOM * k:
			continue
		_person(src, p, pos, gap(src, box, p.global_position), k, world, skip)
	tree.call_group("front_things", "wake_near", pos, B.BLAST_THROW * k + box.size.length() * 0.5)      # was vor den Läden steht, wird erst jetzt Körper
	for group: String in ["physprops", "fallen_bikes", "car_parts"]:
		for n in tree.get_nodes_in_group(group):
			var b := n as RigidBody3D
			if b == null:
				continue
			var s := gap(src, box, b.global_position)
			if s < B.BLAST_THROW * k:
				b.sleeping = false
				b.apply_central_impulse(((b.global_position - pos).normalized() + Vector3(0, 0.5, 0)).normalized() * b.mass * PhysicsBalance.EXPLODE_IMPULSE * k * (1.0 - s / (B.BLAST_THROW * k)))
				if b.has_method("blasted"):
					b.call("blasted", (b.global_position - pos).normalized(), clampf((1.0 - s / (B.BLAST_THROW * k)) * k, 0.0, 1.0))
	for n in tree.get_nodes_in_group("vehicles"):
		var other := n as RigidBody3D
		if other == null or other == src:
			continue
		var s := gap(src, box, other.global_position)
		if s < B.GLASS_REACH * k:
			var near := 1.0 - s / (B.GLASS_REACH * k)
			other.apply_central_impulse(((other.global_position - pos).normalized() + Vector3(0, 0.3, 0)).normalized() * other.mass * 2.4 * near)
			if other is Vehicle and _free_line(world, pos, other, skip):
				break_glass(other as Vehicle, near)


static func _free_line(world: World3D, pos: Vector3, other: CollisionObject3D, skip: Array[RID]) -> bool:
	var both := skip.duplicate()
	both.append(other.get_rid())
	return Blaze.cover(world, pos, other.global_position, both) < 0.6


static func _person(src: Node3D, p: Node3D, pos: Vector3, s: float, k: float, world: World3D, skip: Array[RID]) -> void:
	if p.is_in_group(BodyHit.SEATED):                     # sitzt in einem Fahrzeug, das Blech hält etwas ab
		if s <= B.BLAST_THROW * k and p.has_method("take_punch") and not p.call("dead"):
			var hurt := damage_at(s, 0.0 if p.call("host_is", src) else 0.6, k, B.BLAST_PERSON)
			if hurt > 1.0:
				p.call("take_punch", (p.global_position - pos).normalized(), minf(hurt, 400.0), pos)
		return
	var runs := p.has_method("panic") and p.is_in_group("pedestrians")      # Kunden und Verkäufer führt ihr Laden
	if s > B.BLAST_THROW * k:
		if runs:
			p.call("panic", pos)
		return
	var cov := Blaze.cover(world, pos, p.global_position, skip)
	var dmg := damage_at(s, cov, k, B.BLAST_PERSON)
	var dir := p.global_position - src.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.05 else Vector3.FORWARD
	var guarded: bool = p.has_method("is_protected") and p.call("is_protected")
	if dmg <= 1.0 or guarded:
		if runs:
			p.call("panic", pos)
		return
	if dmg == INF and p.has_method("die"):
		p.call("die", dir)
	elif p.has_method("take_hit"):
		p.call("take_hit", dir, minf(dmg, 200.0), pos)
	if cov < 0.6 and is_instance_valid(p) and p is Pedestrian:
		var ped := p as Pedestrian
		var share := clampf(1.0 - s / (B.BLAST_THROW * k), 0.0, 1.0)
		if not ped.dead and ped.health > 0.0:
			ped.tripped = true                      # umgeworfen: steht auf und rennt weiter
		Ragdoll.apply_impact(ped, (dir + Vector3(0, 0.45, 0)) * (2.5 + (B.THROW_SPEED - 2.5) * share), ped.global_position + Vector3(0, 0.7, 0))
		for pb in Ragdoll.bodies(ped.ragdoll):        # der Rumpf fängt die Welle, die Füße kaum: Der Körper kippt, statt stehend wegzurutschen
			pb.linear_velocity += dir * (pb.global_position.y - ped.global_position.y - 0.9) * (B.TOPPLE * (0.5 + share))


## Scheiben eines Autos daneben: nah alle, weiter weg nur die auf der Seite des Knalls gesprungen.
static func break_glass(v: Vehicle, near: float) -> void:
	var g := v.car_damage.glass
	var panes := (g.layout["panes"] as Array).size()
	for p in panes:
		if g.laminated(p):
			g.hit(p, g.center(p), 0.35 + near * 0.6, false)
			if near > 0.7:
				g.open(p)
		elif near > 0.25 and g.open(p):
			CarFx.crumbs(v, p)
	CarFx.show_glass(v)

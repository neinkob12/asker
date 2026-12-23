class_name BikeWrecker
extends RefCounted
## Setzt einen Schaden (`BikeDamage.plan`) an einem liegenden oder fallenden Zweirad um (Auftrag 66, docs/kontakt.md): verbiegt die Netze,
## löst Laufräder, Sattel, Kette und Kleinteile, reißt den Rahmen in zwei Körper und lässt lose Laufräder davonrollen.

var host: Node3D                         # hier hängen die losen Teile
var bodies: Array = []                   # neue Körper, von `RunOver` abgeholt
var _jobs: Array = []
var _rolling: Array = []                 # {body, t, r}
var _refits: Array = []                  # Körper, die nach dem Verbiegen ihre neue Form bekommen
var _rng := RandomNumberGenerator.new()


func setup(parent: Node3D) -> void:
	host = parent
	_rng.seed = 6601


## Netze aller Zweiräder schon beim Laden vorbereiten.
func warm() -> void:
	var looks: Array = (TwoWheeler as Script).get_script_constant_map().get("LOOKS", [])
	for kind: String in BikeDamage.PARTS:
		for look: String in ([""] + looks if kind == "bike" else [""]):
			var w := TwoWheeler.new()
			if look == "":
				w.setup(kind)
			else:
				w.callv("setup", [kind, Color(0, 0, 0, 0), look])
			BikeDamage.warm(w)
			w.free()


func done() -> void:
	for j: BikeDamage.Job in _jobs:
		j.finish()
	_jobs.clear()
	BikeDamage.settle(true)


func busy() -> bool:
	return not _jobs.is_empty()


func tick(delta: float) -> void:
	for i in range(_jobs.size() - 1, -1, -1):
		var j: BikeDamage.Job = _jobs[i]
		if j.ready():
			j.finish()
			_jobs.remove_at(i)
	if _jobs.is_empty() and not _refits.is_empty():
		for raw: Variant in _refits:
			if is_instance_valid(raw):
				refit(raw)
		_refits.clear()
	if Engine.get_physics_frames() % 30 == 0:
		BikeDamage.settle()
	for i in range(_rolling.size() - 1, -1, -1):
		var e: Dictionary = _rolling[i]
		var raw: Variant = e["body"]
		if not is_instance_valid(raw):
			_rolling.remove_at(i)
			continue
		var b: RigidBody3D = raw
		e["t"] -= delta
		var v := Vector3(b.linear_velocity.x, 0, b.linear_velocity.z)
		if e["t"] <= 0.0 or v.length() < 0.9:
			_rolling.remove_at(i)
			continue
		# aufrecht halten und in Fahrtrichtung drehen, solange es Schwung hat; danach fällt es um
		var axle := b.global_transform.basis.x.normalized()
		var want := Vector3.UP.cross(v.normalized())
		if want.dot(axle) < 0.0:
			want = -want
		var spin := v.length() / float(e["r"]) * signf(want.dot(Vector3.UP.cross(v)))
		b.angular_velocity = axle.cross(want) * 9.0 + axle * spin


# ====================================================================================================== Anwenden

func apply(f: FallenBike, d: Dictionary, vel: Vector3) -> void:
	var two := f.two
	var p: Dictionary = BikeDamage.PARTS[two.kind]
	f.set_meta("damage", d)
	BikeDamage.warm(two)
	var off: Array = d["ab"]
	var side: float = d["side"]
	var r := float(two.spec["wheel_r"])
	var frame: MeshInstance3D = null
	for mi: MeshInstance3D in BikeDamage.parts_of(two):
		if String(mi.name).begins_with("Frame"):
			frame = mi
	# --- Gabel und Lenker
	var fork_ops: Array = []
	if d.has("lenker"):
		var turn := Basis(two._axis, float(d["lenker"]) * (side if d["zone"] != BikeDamage.Zone.REAR else -side))
		fork_ops.append({"do": "twist", "y": p["bar"], "turn": turn})
	if d.has("knick") and two.fork != null:
		var op := {"do": "bend", "pivot": Vector3(0, p["kink"], 0), "run": Vector3.DOWN, "ramp": 0.08,
				"axis": Vector3.RIGHT if d["along"] else Vector3.BACK, "angle": -float(d["knick"]) if d["along"] else float(d["knick"]) * side}
		fork_ops.append(op)
		if two.wheel_f != null:
			two.wheel_f.transform = BikeDamage.bent(two.wheel_f.position, op) * two.wheel_f.transform
	# --- Rahmen
	var frame_ops: Array = []
	var seat_off := off.has("sattel") and float(p["seat"]) > 0.0 and frame != null and not f.has_meta("ohne_sattel")
	if seat_off:
		f.set_meta("ohne_sattel", true)
		frame_ops.append({"do": "keep", "on": 1, "at": p["seat"], "above": false, "z": 0.0})
	var torn: bool = d.has("riss") and frame != null and two.fork != null
	if torn:
		frame_ops.append({"do": "keep", "on": 2, "at": p["cut"], "above": true})
	for e: Array in [["krumm", Vector3.UP, (-side if d["zone"] == BikeDamage.Zone.FRONT else side)], ["falte", Vector3.RIGHT, -1.0]]:
		if not d.has(e[0]):
			continue
		var op := {"do": "bend", "pivot": Vector3(0, 0.45 if e[0] == "falte" else 0.0, p["bow"]), "run": Vector3.BACK, "ramp": 0.15, "axis": e[1], "angle": float(d[e[0]]) * float(e[2])}
		frame_ops.append(op)
		for n: Node3D in [two.wheel_r, two.crank, two.stand]:
			if n != null:
				n.transform = BikeDamage.bent(n.position, op) * n.transform
	if int(d["stage"]) >= 3:
		frame_ops.append({"do": "beule", "amp": 0.012, "phase": _rng.randf() * TAU})
	# --- Netze verbiegen, solange alles noch am Rad hängt
	var seat_mi: MeshInstance3D = null
	var nose_mi: MeshInstance3D = null
	if seat_off:
		seat_mi = MeshInstance3D.new()
		_bend(frame, [{"do": "keep", "on": 1, "at": p["seat"], "above": true, "z": 0.0}], seat_mi)
	if torn:
		nose_mi = MeshInstance3D.new()
		_bend(frame, [{"do": "keep", "on": 2, "at": p["cut"], "above": false}], nose_mi)
	if not frame_ops.is_empty() and frame != null:
		_bend(frame, frame_ops)
	if not fork_ops.is_empty() and two.fork != null:
		_bend(two.fork as MeshInstance3D, fork_ops)
	for e: Array in [["v", two.wheel_f], ["h", two.wheel_r]]:
		if e[1] != null:
			var ops := BikeDamage.wheel_ops(d, e[0], r, _rng)
			if not ops.is_empty():
				_bend(e[1] as MeshInstance3D, ops)
	# --- Teile lösen
	if off.has("vorderrad") and two.wheel_f != null:
		_wheel_off(two.wheel_f, r, vel, d)
		two.wheel_f = null
	if off.has("hinterrad") and two.wheel_r != null:
		_wheel_off(two.wheel_r, r, vel, d)
		two.wheel_r = null
	var here := two.model.global_transform
	if seat_mi != null:
		var at := Vector3(0, float(p["seat"]) + 0.03, 0.2)
		seat_mi.position = -at
		var b := _body("LoserSattel", 0.9, Vector3(0.14, 0.08, 0.26), here * Transform3D(Basis.IDENTITY, at), vel * _rng.randf_range(0.7, 1.15) + _spray(1.4, 2.6))
		b.add_child(seat_mi)
	if off.has("kette") and two.crank != null and not f.has_meta("kette_ab"):
		f.set_meta("kette_ab", true)
		var c := MeshInstance3D.new()
		c.name = "LoseKette"
		c.mesh = BikeDamage.chain()
		c.set_meta("ecken", BikeDamage.corners([{"v": c.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]}]))        # sie trägt mit, sonst hinge sie im Boden
		two.model.add_child(c)
	for what: String in ["klingel", "spiegel"]:
		if off.has(what) and not f.has_meta(what):
			f.set_meta(what, true)
			var mi := MeshInstance3D.new()
			mi.mesh = BikeDamage.small(what)
			var g: Vector3 = two.spec["grip"]
			var b := _body("Lose_" + what, 0.2, Vector3(0.05, 0.03, 0.05), here * Transform3D(Basis.IDENTITY, g + Vector3(0, 0.06, 0)), vel * _rng.randf_range(0.6, 1.3) + _spray(2.0, 3.0))
			b.add_child(mi)
	if torn:
		_tear(f, nose_mi, vel, p)
	if d["wreck"]:
		_refits.append(f)


## Der Körper bekommt die Form seiner verbogenen Teile, je Teil eine gewölbte Hülle. Mit der alten geraden Platte versank das Krumme im Boden.
func refit(b: RigidBody3D) -> void:
	var fresh: Array = []
	var low := INF
	var top := -INF
	var back := b.global_transform.affine_inverse()
	for mi: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
		var pts := BikeDamage.corners_of(mi) if mi.mesh != null else PackedVector3Array()
		if pts.size() < 5:
			continue
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		sh.points = (back * mi.global_transform) * pts
		cs.shape = sh
		fresh.append(cs)
		for q in sh.points:
			low = minf(low, (b.global_transform * q).y)
			top = maxf(top, (b.global_transform * q).y)
	if fresh.is_empty():
		return
	if b is FallenBike and top - low < 0.45:
		(b as FallenBike).tips = false        # nur noch ein Trittbrett: liegt schon, wie es ist
	for ch in b.get_children():
		if ch is CollisionShape3D:
			ch.queue_free()
			(ch as CollisionShape3D).disabled = true
	for cs: CollisionShape3D in fresh:
		b.add_child(cs)
	# Liegt es schon, ragt das frisch Verbogene in den Boden: anheben, sonst drückt die Physik es nach unten durch
	FallenBike.raise(b)
	b.sleeping = false


func _spray(wide: float, up: float) -> Vector3:
	return Vector3(_rng.randf_range(-wide, wide), _rng.randf_range(up * 0.4, up), _rng.randf_range(-wide, wide))


## Verbiegt das Netz von `src`; mit `into` landet das Ergebnis dort und `src` bleibt, wie es ist. Folgt noch ein Treffer, kommt er obendrauf.
func _bend(src: MeshInstance3D, ops: Array, into: MeshInstance3D = null) -> void:
	if not src.has_meta("heil"):
		src.set_meta("heil", src.mesh)
		src.set_meta("lack", BikeDamage.paint_of(src))
		src.set_meta("ops", [])
	var all: Array = (src.get_meta("ops") as Array) + ops
	if into == null:
		src.set_meta("ops", all)
	var j := BikeDamage.job(into if into != null else src, src.get_meta("heil"), all, src.get_meta("lack"))
	j.start()
	_jobs.append(j)


func _body(title: String, mass: float, size: Vector3, xf: Transform3D, vel: Vector3) -> RigidBody3D:
	var b := PhysProps.PropBody.new()
	b.name = title
	b.kind = "light"
	b.height = size.y
	b.mass = mass
	b.collision_layer = PhysProps.LAYER
	b.collision_mask = 1
	b.linear_damp = 0.25
	b.angular_damp = 0.6
	b.continuous_cd = true
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	host.add_child(b)
	b.global_transform = xf.orthonormalized()
	b.linear_velocity = vel.limit_length(16.0)
	b.angular_velocity = Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-9, 9), _rng.randf_range(-9, 9))
	bodies.append(b)
	return b


## Ein Laufrad löst sich. Steht es noch halbwegs und hat Schwung, rollt es davon, bis es umfällt.
func _wheel_off(w: Node3D, r: float, vel: Vector3, d: Dictionary) -> void:
	var xf := w.global_transform
	w.get_parent().remove_child(w)
	var out := Vector3(vel.z, 0, -vel.x).normalized() * _rng.randf_range(-0.3, 0.3) * vel.length()
	var b := _body("LosesRad", 1.8, Vector3(0.06, r * 1.4, r * 1.4), Transform3D(xf.basis, xf.origin + Vector3(0, 0.04, 0)),
			vel * _rng.randf_range(0.75, 1.2) + out + Vector3(0, 0.8 + vel.length() * 0.04, 0))
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = 0.05
	var cs := b.get_child(0) as CollisionShape3D
	cs.shape = cyl
	cs.rotation.z = PI * 0.5
	b.linear_damp = 0.12
	w.transform = Transform3D.IDENTITY
	b.add_child(w)
	# ein geklapptes Rad rollt nicht mehr
	if vel.length() > 2.0 and not d.has("falt_v") and not d.has("falt_h") or _rng.randf() < 0.35:
		_rolling.append({"body": b, "t": _rng.randf_range(0.9, 3.2), "r": r})


## Der Rahmen reißt: vorn Lenker, Gabel und Steuerrohr als eigener Körper, hinten bleibt der Rest.
func _tear(f: FallenBike, nose: MeshInstance3D, vel: Vector3, p: Dictionary) -> void:
	var two := f.two
	var here := two.model.global_transform
	var mid := Vector3(0, 0.55, two.fork.position.z)
	var b := _body("Vorderbau", 5.0, Vector3(0.12, 0.8, 0.45), here * Transform3D(Basis.IDENTITY, mid), vel * _rng.randf_range(0.8, 1.1) + _spray(1.6, 1.8))
	b.add_to_group("physprops")
	b.collision_mask = 1 | PhysProps.LAYER
	b.angular_velocity *= 0.6
	b.add_child(nose)
	nose.position = -mid
	var fork := two.fork
	var at := fork.transform
	fork.get_parent().remove_child(fork)
	b.add_child(fork)
	fork.transform = Transform3D(Basis.IDENTITY, -mid) * at
	two.fork = null
	two.wheel_f = null
	_refits.append(b)
	# der Körper des Rests ist kürzer und hat keinen Lenker mehr
	var shapes := f.get_children().filter(func(n: Node) -> bool: return n is CollisionShape3D)
	var plate := shapes[0] as CollisionShape3D
	var sh := (plate.shape as BoxShape3D).duplicate() as BoxShape3D
	var tail: float = sh.size.z * 0.5
	sh.size.z = tail - float(p["cut"])
	plate.shape = sh
	plate.position.z = (tail + float(p["cut"])) * 0.5
	(shapes[1] as CollisionShape3D).disabled = true

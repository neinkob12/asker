class_name ObstaclePoles
extends Node3D
## Masten am Straßenrand gehen in Stufen kaputt (Auftrag 65, docs/hindernisse.md): Delle und schief (`bump`), Knick am Fuß, das Oberteil hängt
## am Stumpf und fällt (`kink`), Abriss mit fliegendem Oberteil (`tear`). Fuß und Stumpf bleiben immer stehen, die Lampe flackert und stirbt.
## Werte je Art: `ObstaclesBalance.BREAK`. Netze zerlegt `WreckMesh`, für Laterne, Eimer und Briefkasten einmal beim Laden (`_warm`).
##   Ereignis `pole_broken` {kind, pos, speed, stage: "kink" oder "tear"}

const B := preload("res://scripts/obstacles/obstacles_balance.gd")

var game: Node
var fx: WreckFx
var cells := {}                          # Vector2i -> Array[{kind, pos, xf, r, down, ...}]
var broken: Array = []                   # {pole, body, t, undo, stage, ...}
var bent: Array = []                     # {pole, nodes, undo, lamp, t}: verbeult, steht noch und hält noch auf
var stats := {"bent": 0, "kinked": 0, "torn": 0}
var _parts := {}                         # Art -> zerlegte Netze (die Schilder sind alle verschieden und werden einzeln geschnitten)
var _lamp_off: StandardMaterial3D
var _mend_t := 0.0
var _rng := RandomNumberGenerator.new()


func setup(g: Node, effects: WreckFx) -> void:
	game = g
	fx = effects
	_rng.seed = 6501
	_lamp_off = StandardMaterial3D.new()
	_lamp_off.albedo_color = Color(0.10, 0.10, 0.095)
	_lamp_off.roughness = 0.3
	_warm()


## Längliches (Bank, Bügel, Kasten) hat mehrere Fußpunkte (`posts` in `BREAK`), `mid` ist die Mitte seines Kastens.
func add(p: Dictionary) -> void:
	var k := cell(p["pos"])
	var feet: Array = []
	for o: Array in B.BREAK[p["kind"]].get("posts", []):
		feet.append((p["xf"] as Transform3D) * Vector3(o[0], 0.0, o[1]))
	p["feet"] = feet if not feet.is_empty() else [p["pos"]]
	if not cells.has(k):
		cells[k] = []
	(cells[k] as Array).append(p)


static func cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))


func _warm() -> void:
	var root: Node = (game.get("world") as Node).get_node_or_null("Props")
	if root == null:
		return
	for ch in root.get_children():
		var kind := _kind_of(String(ch.name))
		if ch is MultiMeshInstance3D and B.BREAK.has(kind) and not _parts.has(kind):
			_parts[kind] = _cut(kind, (ch as MultiMeshInstance3D).multimesh.mesh)


## Art zu einem Knotennamen der Welt (`lantern_3`, `sign_round_12`): der längste Eintrag in `BREAK`, der passt.
static func _kind_of(node_name: String) -> String:
	var best := ""
	for k: String in B.BREAK:
		if (node_name == k or node_name.begins_with(k + "_")) and k.length() > best.length():
			best = k
	return best


## Zerlegt ein Netz für alle Stufen.
static func _cut(kind: String, mesh: Mesh) -> Dictionary:
	var spec: Dictionary = B.BREAK[kind]
	var s := WreckMesh.soup(mesh)
	if spec.get("whole", false):                   # steht nur auf dem Boden: Es geht als Ganzes mit und lässt keinen Stumpf zurück
		var cut := WreckMesh.split(s, minf(1.0, mesh.get_aabb().size.y * 0.7))
		return {"stump": null, "top": mesh, "mid": Vector3.ZERO, "rim": 0.0, "box": mesh.get_aabb(), "foot": WreckMesh.sliced(cut[0], [0.25, 0.4, 0.55]), "rest": WreckMesh.build(cut[1])}
	var t := WreckMesh.tear(s, spec["cut"], spec["jag"], spec["cables"])
	var foot_h := minf(1.0, mesh.get_aabb().size.y * 0.7)
	var halves := WreckMesh.split(s, foot_h)
	var out := {"stump": WreckMesh.build(t["stump"]), "top": WreckMesh.build(t["top"]), "mid": t["mid"], "rim": t["r"], "box": mesh.get_aabb(),
			"foot": WreckMesh.sliced(halves[0], [0.25, 0.4, 0.55, 0.7]), "rest": WreckMesh.build(halves[1])}
	if kind.begins_with("sign"):
		out["plate"] = _plate(s)
	var j: Array = spec["joint"]
	if not j.is_empty():
		var low := WreckMesh.split(s, j[0])
		var up := WreckMesh.split(low[1], j[1])
		var cuts: Array = []
		for i in range(1, 6):
			cuts.append(lerpf(j[0], j[1], i / 6.0))
		out["base"] = WreckMesh.build(low[0])
		out["joint"] = WreckMesh.sliced(up[0], cuts)
		out["above"] = WreckMesh.build(up[1])
	return out


## Die Tafel eines Schilds: alles, was über die Stange hinausragt. Ohne sie im Stoßkörper kreiselt die abgerissene Stange sekundenlang
## auf der Spitze (docs/hindernisse.md).
static func _plate(s: Array) -> AABB:
	var out := AABB()
	for e: Dictionary in s:
		for v: Vector3 in e["v"]:
			if Vector2(v.x, v.z).length() > 0.12 and v.y > 0.6:
				out = out.expand(v) if out.size != Vector3.ZERO or out.position != Vector3.ZERO else AABB(v, Vector3.ZERO)
	return out


# ====================================================================================================== Vor dem Auto

func before_car(car: RigidBody3D, at: Vector3, dir: Vector3, speed: float, along: float, across: float, delta: float) -> void:
	# Gemessen wird am gezeichneten Umriss (Auftrag 66, docs/kontakt.md): Wer knapp vorbeifährt, lässt den Pfosten stehen
	var reach := along + speed * delta * B.BREAK_FRAMES
	var hull := CarOutline.hull(String(car.get("model_name")), 0.3, 1.4)
	var inv := car.global_transform.affine_inverse()
	var way := inv.basis * (dir * speed * delta * B.BREAK_FRAMES)
	var here := cell(at)
	var now := Time.get_ticks_msec()
	for x in range(here.x - 1, here.x + 2):
		for z in range(here.y - 1, here.y + 2):
			for p: Dictionary in cells.get(Vector2i(x, z), []):
				if p["down"]:
					continue
				if absf((p["pos"] as Vector3).y - at.y) > 1.6 or not _in_way(p, at, dir, reach, across, hull, inv, way):
					continue
				var spec: Dictionary = B.BREAK[p["kind"]]
				if speed >= float(spec["tear"]) and not p.has("hold"):
					break_pole(p, dir * speed, car)
				elif speed >= float(spec["kink"]) and not p.has("hold"):
					kink(p, dir * speed, car)
				elif speed >= float(spec["dent"]) and now - int(p.get("bump_ms", -9999)) > 900:
					p["bump_ms"] = now
					bump(p, dir, speed)


## Liegt einer der Füße im Weg des gezeichneten Umrisses?
static func _in_way(p: Dictionary, at: Vector3, dir: Vector3, reach: float, across: float, hull: PackedVector2Array, inv: Transform3D, way: Vector3) -> bool:
	var r := float(p["r"])
	for foot: Vector3 in p["feet"]:
		var to := foot - at
		var l := to.x * dir.x + to.z * dir.z
		var q := absf(to.x * dir.z - to.z * dir.x)
		if l <= 0.0 or l >= reach + r or q >= across + r - 0.03:
			continue
		if hull.size() >= 3:
			var a := inv * foot
			if ContactShape.post_gap(hull, Vector2(a.x, a.z), Vector2(a.x - way.x, a.z - way.z), r) > -0.01:
				continue
		return true
	return false


## Eine Explosion bei `at`: nah reißt sie ab, was in `BREAK` steht (`mass` bis 130 kg), weiter weg verbiegt sie es nur. Gibt die Zahl zurück.
func blast(at: Vector3, near: float, far: float, limit := 6) -> int:
	var hit: Array = []
	var r := ceili(far / 16.0)
	var here := cell(at)
	for x in range(here.x - r, here.x + r + 1):
		for z in range(here.y - r, here.y + r + 1):
			for p: Dictionary in cells.get(Vector2i(x, z), []):
				var d := (p["pos"] as Vector3).distance_to(at)
				if not p["down"] and d < far:
					hit.append([d, p])
	hit.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for h: Array in hit.slice(0, limit):
		var p: Dictionary = h[1]
		var out := (p["pos"] as Vector3) - at
		out.y = 0.0
		out = out.normalized() if out.length() > 0.05 else Vector3.RIGHT
		if float(h[0]) < near and not p.has("hold") and float(B.BREAK[p["kind"]]["mass"]) <= 130.0:
			break_pole(p, out * lerpf(16.0, 7.0, float(h[0]) / near))
		else:
			bump(p, out, 4.5)
	return mini(hit.size(), limit)


## Ein langsames Auto drückt gegen Schild oder Eimer: Nach einem Moment gibt das Ding nach, statt den Wagen festzuhalten.
func press(car: RigidBody3D, delta: float) -> void:
	var push: float = car.get("engine_force")
	if absf(push) < 50.0 or car.linear_velocity.length() > 2.0:
		return
	var size: Vector3 = car.get("size")
	var inv := car.global_transform.affine_inverse()
	var here := cell(car.global_position)
	for x in range(here.x - 1, here.x + 2):
		for z in range(here.y - 1, here.y + 2):
			for p: Dictionary in cells.get(Vector2i(x, z), []):
				if p["down"] or not B.BREAK[p["kind"]].get("soft", false):
					continue
				var l := inv * (p["pos"] as Vector3)
				var r := float(p["r"]) + 0.15
				if absf(l.x) > size.x * 0.5 + r or absf(l.z) > size.z * 0.5 + r or signf(l.z) != signf(push) or absf(l.y) > 1.6:
					p.erase("press")
					continue
				p["press"] = float(p.get("press", 0.0)) + delta
				if float(p["press"]) > B.PRESS_TIME:
					p.erase("press")
					kink(p, car.global_transform.basis.z * signf(push) * 1.8, car)


## Wohin er fällt: in Fahrtrichtung und vom Wagen weg. Weiches legt sich fast genau nach vorn, der Wagen fährt darüber.
static func _fall_dir(p: Dictionary, vel: Vector3, car: Node3D) -> Vector3:
	var ahead := Vector3(vel.x, 0, vel.z).normalized()
	var across := ahead.cross(Vector3.UP)
	if car != null and across.dot((p["pos"] as Vector3) - car.global_position) < 0.0:
		across = -across
	return (ahead + across * (0.15 if B.BREAK[p["kind"]].get("soft", false) else 0.9)).normalized()


# ====================================================================================================== Stufe 1: Delle

## Der feste Mast wird zu eigenen Teilen, die man verbeulen, neigen oder dunkel schalten kann. Leer, wenn er kein Bild hat.
func _loosen(p: Dictionary) -> Dictionary:
	var e := {}
	for x in bent:
		if x["pole"] == p:
			e = x
	if e.is_empty():
		var undo: Array = []
		var lamp: Variant = _lamp_of(p)
		var mesh := _hide_static(p, undo, false)
		if mesh == null:
			return {}
		var parts := _parts_of(p, mesh)
		var holder := Node3D.new()
		holder.name = "Verbeult_%s" % p["kind"]
		add_child(holder)
		holder.global_transform = p["xf"]
		var foot := MeshInstance3D.new()
		var rest := MeshInstance3D.new()
		rest.mesh = parts["rest"]
		holder.add_child(foot)
		holder.add_child(rest)
		e = {"pole": p, "holder": holder, "foot": foot, "soup": parts["foot"], "undo": undo, "lamp": lamp, "lean": Vector3.ZERO, "t": 0.0, "lit": true, "stage": "bent", "mi": rest}
		if not parts.has("foot_mesh"):
			parts["foot_mesh"] = WreckMesh.build(parts["foot"])
		foot.mesh = parts["foot_mesh"]
		bent.append(e)
	return e


## Die Lampe geht aus und bleibt aus (Auftrag 67, `details`): ausgeschossen (`glass`: Splitter fallen) oder kein Strom. false = war schon aus.
func smash_lamp(p: Dictionary, glass := true) -> bool:
	if p["kind"] != "lantern" or p["down"]:
		return false
	var e := _loosen(p)
	if e.is_empty() or e.has("dead"):
		return false
	e["dead"] = true
	e["stage"] = "dark"
	_lamp_set(e, false)
	var lamp: Dictionary = e["lamp"]
	if lamp["light"] != null:
		lamp["light"]["pos"] = (lamp["light_pos"] as Vector3) + Vector3(0, 5000.0, 0)
	if glass:
		var head: Vector3 = lamp["head"]
		e["bits"] = [fx.glass(head, fx.floor_under(head, head.y))]
		fx.buzz(head, 0.8)
	return true


func bump(p: Dictionary, dir: Vector3, speed: float) -> void:
	var e := _loosen(p)
	if e.is_empty():
		return
	stats["bent"] += 1 if (e["lean"] as Vector3) == Vector3.ZERO else 0
	var xf: Transform3D = p["xf"]
	var local := (xf.basis.inverse() * dir).normalized()
	e["soup"] = WreckMesh.dent(e["soup"], 0.5, 0.32, clampf(speed * 0.014, 0.02, 0.08), local)
	(e["foot"] as MeshInstance3D).mesh = WreckMesh.build(e["soup"])
	var lean: Vector3 = (e["lean"] as Vector3) + dir * B.LEAN_STEP * float(B.BREAK[p["kind"]].get("give", 1.0)) * clampf(speed / 3.0, 0.5, 1.6)
	lean = lean.limit_length(float(B.BREAK[p["kind"]].get("lean", B.LEAN_MAX)))
	e["lean"] = lean
	e["t"] = 0.0
	if lean.length() > 0.001:
		(e["holder"] as Node3D).global_transform = Transform3D(Basis(Vector3.UP.cross(lean).normalized(), lean.length()) * xf.basis, xf.origin)
	fx.play("dent", (p["pos"] as Vector3) + Vector3(0, 0.5, 0), clampf(speed - 6.0, -6.0, 2.0))
	if not e.has("dead"):
		_lamp_set(e, true)


func _unbend(p: Dictionary) -> void:
	for i in range(bent.size() - 1, -1, -1):
		if bent[i]["pole"] == p:
			_lamp_set(bent[i], true, true)
			if bent[i].has("dead"):
				if bent[i]["lamp"]["light"] != null:
					bent[i]["lamp"]["light"]["pos"] = bent[i]["lamp"]["light_pos"]
				for n: Node in bent[i].get("bits", []):
					n.queue_free()
			for f: Callable in bent[i]["undo"]:
				f.call()
			(bent[i]["holder"] as Node).queue_free()
			bent.remove_at(i)


# ====================================================================================================== Stufe 2: Knick

func kink(p: Dictionary, vel: Vector3, car: RigidBody3D = null) -> Node3D:
	_unbend(p)
	var undo: Array = []
	var lamp: Variant = _lamp_of(p)
	var mesh := _hide_static(p, undo)
	if mesh == null:
		return null
	p["down"] = true
	stats["kinked"] += 1
	var spec: Dictionary = B.BREAK[p["kind"]]
	var parts := _parts_of(p, mesh)
	var xf: Transform3D = p["xf"]
	var speed := Vector2(vel.x, vel.z).length()
	var dir := _fall_dir(p, vel, car)
	var local := (xf.basis.inverse() * dir).normalized()
	var hinged := (spec["joint"] as Array).is_empty()
	var stump := _stump(p, parts["stump"] if hinged else parts["base"], float(spec["cut"]))
	var body := StaticBody3D.new()
	body.name = "Mast_%s" % p["kind"]
	body.collision_layer = 0
	body.collision_mask = 0
	_shapes(body, p["kind"], parts, float(spec["cut"]))
	var mi := MeshInstance3D.new()
	mi.name = "Bild"
	mi.mesh = parts["top"] if hinged else parts["above"]
	body.add_child(mi)
	add_child(body)
	body.global_transform = xf
	var e := {"pole": p, "body": body, "t": 0.0, "undo": undo, "stage": "kink", "stump": stump, "lamp": lamp, "lit": true, "mi": mi, "dir": dir, "local": local, "vel": vel,
			"a": 0.04, "w": clampf(0.9 + speed * 0.13, 1.0, 3.4), "car": car.get_instance_id() if car != null else 0, "done": false, "box": parts["box"], "bits": []}
	if hinged:
		e["pivot"] = (parts["mid"] as Vector3) + local * float(parts["rim"])
		e["cut"] = spec["cut"]
	else:
		var j := MeshInstance3D.new()
		j.name = "Knick"
		stump.add_child(j)
		e["joint_mi"] = j
		e["joint"] = parts["joint"]
		e["y0"] = spec["joint"][0]
		e["y1"] = spec["joint"][1]
	e["end"] = _end_angle(e, xf)
	_pose(e)
	broken.append(e)
	_hit_car(p, spec, vel, car, float(spec["keep_kink"]), 0.75)
	fx.play("creak", (p["pos"] as Vector3) + Vector3(0, 0.4, 0), clampf(speed * 0.4 - 6.0, -6.0, 3.0))
	if lamp != null:
		fx.sparks((p["pos"] as Vector3) + Vector3(0, 0.4, 0), Vector3.UP, 1.0)
	_spill(p, spec, vel, parts["box"])
	Events.send("pole_broken", {"kind": p["kind"], "pos": p["pos"], "speed": speed, "stage": "kink"})
	return body


## Lage des Oberteils beim Winkel `a`, im Raum des Mastes.
static func _tilt(e: Dictionary, a: float) -> Transform3D:
	var local: Vector3 = e["local"]
	var turn := Basis(Vector3.UP.cross(local).normalized(), a)
	if e.has("pivot"):
		var piv: Vector3 = e["pivot"]
		return Transform3D(turn, piv - turn * piv)
	var y0: float = e["y0"]
	var y1: float = e["y1"]
	var r := (y1 - y0) / maxf(a, 0.001)
	return Transform3D(turn, local * r * (1.0 - cos(a)) + Vector3(0, y0 + r * sin(a), 0) - turn * Vector3(0, y1, 0))


func _pose(e: Dictionary) -> void:
	(e["body"] as Node3D).global_transform = (e["pole"]["xf"] as Transform3D) * _tilt(e, e["a"])
	if e.has("joint_mi"):
		(e["joint_mi"] as MeshInstance3D).mesh = WreckMesh.build(WreckMesh.bend(e["joint"], e["y0"], e["y1"], e["a"], e["local"]))


## Bis zu welchem Winkel er fällt: Strahlen von Stellung zu Stellung für ein paar Punkte des Oberteils.
func _end_angle(e: Dictionary, xf: Transform3D) -> float:
	var pts: Array = []
	var box: AABB = e["box"]
	if e["pole"]["kind"] == "lantern":
		pts = [Vector3(0, 5.75, 0.5), Vector3(0, 5.2, 0), Vector3(0, 4.84, 1.34), Vector3(0.34, 4.84, 1.0), Vector3(-0.34, 4.84, 1.0), Vector3(0, 4.74, 1.0), Vector3(0, 3.0, 0)]
	else:
		for k in 4:
			var at := box.position + box.size * Vector3(k % 2, 1, k >> 1)
			pts.append(at)
			pts.append(Vector3(at.x, box.size.y * 0.6, at.z))
	var space := get_world_3d().direct_space_state
	var step := deg_to_rad(3.0)
	var a := deg_to_rad(6.0)
	while a < deg_to_rad(150.0):
		var from := xf * _tilt(e, a)
		var to := xf * _tilt(e, a + step)
		for q: Vector3 in pts:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from * q, to * q, 1))
			if not hit.is_empty():
				return maxf(a - deg_to_rad(0.5), 0.1)
		a += step
	return deg_to_rad(92.0)


func _fall(e: Dictionary, delta: float) -> void:
	var box: AABB = e["box"]
	var w: float = float(e["w"]) + 1.5 * 9.81 / maxf(box.size.y, 1.0) * sin(float(e["a"])) * delta
	var a: float = float(e["a"]) + w * delta
	# der Bug schiebt ihn vor sich her: Er steht nie aufrecht im Wagen
	var car := instance_from_id(e["car"]) as Node3D if int(e["car"]) != 0 else null
	if car != null:
		var ahead: Vector3 = (e["vel"] as Vector3).normalized()
		var size: Vector3 = car.get("size")
		var nose := (car.global_position - (e["pole"]["pos"] as Vector3)).dot(ahead) + size.z * 0.5
		if nose > 0.0 and nose < size.z:
			a = maxf(a, minf(atan2(nose, 0.55), float(e["end"])))
	if a >= float(e["end"]):
		a = e["end"]
		var first: bool = not e.has("landed")
		if first:
			e["landed"] = true
			_landed(e, w)
		w = -w * 0.2 if w > 0.5 and first else 0.0
		if w == 0.0:
			e["done"] = true
			(e["body"] as StaticBody3D).collision_layer = PhysProps.LAYER
	e["w"] = w
	e["a"] = a
	_pose(e)


func _landed(e: Dictionary, w: float) -> void:
	var body: Node3D = e["body"]
	var box: AABB = e["box"]
	var tip := body.global_transform * Vector3(0, box.size.y * 0.85, 0)
	fx.play("clang", tip, clampf(w * 2.0 - 6.0, -8.0, 3.0), 12.0)
	fx.sparks(tip, Vector3.UP, 0.8)
	_smash_lamp(e)


# ====================================================================================================== Stufe 3: Abriss

## Der Mast reißt über dem Fuß ab: Ein Körper fliegt davon, der Stumpf bleibt.
func break_pole(p: Dictionary, vel: Vector3, car: RigidBody3D = null) -> RigidBody3D:
	_unbend(p)
	var spec: Dictionary = B.BREAK[p["kind"]]
	var undo: Array = []
	var lamp: Variant = _lamp_of(p)
	var mesh := _hide_static(p, undo)
	if mesh == null:
		return null
	p["down"] = true
	stats["torn"] += 1
	var parts := _parts_of(p, mesh)
	var box: AABB = parts["box"]
	var cut: float = spec["cut"]
	var body := PhysProps.PropBody.new()
	body.name = "Mast_%s" % p["kind"]
	body.kind = "pole"
	body.mass = spec["mass"]
	body.collision_layer = PhysProps.LAYER
	body.collision_mask = 1 | PhysProps.LAYER
	body.contact_monitor = true
	body.max_contacts_reported = 3
	body.continuous_cd = true
	body.linear_damp = 0.25
	body.angular_damp = 0.5
	body.height = box.size.y - cut
	_shapes(body, p["kind"], parts, cut)
	var com := Vector3(0, cut + (box.size.y - cut) * 0.42, 0)
	body.com = com
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = com
	var mi := MeshInstance3D.new()
	mi.name = "Bild"
	mi.mesh = parts["top"]
	body.add_child(mi)
	body.add_to_group("physprops")
	add_child(body)
	var xf: Transform3D = p["xf"]
	body.global_transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.03, 0))
	var ahead := Vector3(vel.x, 0, vel.z).normalized()
	var stump: StaticBody3D = null
	if parts["stump"] != null:
		stump = _stump(p, parts["stump"], cut)
		stump.global_transform = Transform3D(Basis(Vector3.UP.cross(ahead).normalized(), 0.13) * xf.basis, xf.origin)
	# Er wird nach vorn und zur Seite des Wagens geschleudert und kippt dorthin um, nicht auf das Dach
	var push := Vector3(vel.x, 0.0, vel.z) * B.BREAK_PUSH
	var across := ahead.cross(Vector3.UP)
	if car != null and across.dot((p["pos"] as Vector3) - car.global_position) < 0.0:
		across = -across
	body.linear_velocity = push * 0.8 + across * minf(push.length() * 0.25, 3.0) + Vector3(0, 0.5 + push.length() * 0.04, 0)
	body.angular_velocity = Vector3.UP.cross((ahead * 0.5 + across).normalized()) * minf(1.0 + push.length() * 0.12, 2.6)
	body.set_meta("fall", (ahead * 0.5 + across).normalized())
	_hit_car(p, spec, vel, car, float(spec["keep"]), 1.0)
	var foot := (p["pos"] as Vector3) + Vector3(0, cut, 0)
	fx.play(String(spec.get("tone", "snap")), foot, 2.0, 14.0)
	fx.sparks(foot, (ahead + Vector3.UP).normalized(), 1.6)
	_spill(p, spec, vel, box)
	broken.append({"pole": p, "body": body, "t": 0.0, "undo": undo, "stage": "tear", "stump": stump, "lamp": lamp, "lit": true, "mi": mi, "box": box, "bits": []})
	Events.send("pole_broken", {"kind": p["kind"], "pos": p["pos"], "speed": Vector2(vel.x, vel.z).length(), "stage": "tear"})
	return body


## Solange er nach dem Abreißen noch aufrecht ist, zieht ihn sein Gewicht zur Seite.
func _tip(e: Dictionary, delta: float) -> void:
	if e["body"] == null or not is_instance_valid(e["body"]):
		return
	var body: RigidBody3D = e["body"]
	if body.global_transform.basis.y.y < 0.35 and not e.has("landed") and (body.last_impact > 1.5 or body.get_contact_count() > 0):
		e["landed"] = true
		fx.play("clang", body.global_position, 0.0, 12.0)
		_smash_lamp(e)
	if body.global_transform.basis.y.y < 0.75 or float(e["t"]) > 6.0:
		return
	var turn := Vector3.UP.cross(body.get_meta("fall", Vector3.RIGHT))
	if body.angular_velocity.dot(turn) < 3.0:
		body.sleeping = false
		body.angular_velocity += turn * 24.0 * delta


# ====================================================================================================== Gemeinsames

func _hit_car(p: Dictionary, spec: Dictionary, vel: Vector3, car: RigidBody3D, keep: float, share: float) -> void:
	if car == null:
		return
	var before := car.linear_velocity
	car.linear_velocity = Vector3(before.x * keep, before.y, before.z * keep)
	var hurt := Vector2(vel.x, vel.z).length() * float(spec["hurt"]) * share
	if car.has_method("take_hit"):
		_dent_car.call_deferred(car.get_instance_id(), hurt, p["pos"] + Vector3(0, 0.5, 0))


## Delle am Auto. Es zieht danach nur leicht zur Seite: Ein Mast soll einen nicht ins Schleudern bringen.
func _dent_car(id: int, hurt: float, at: Vector3) -> void:
	var car := instance_from_id(id) as RigidBody3D
	if car == null:
		return
	var pull: float = car.get("pull")
	car.call("take_hit", hurt, at, null)
	car.set("pull", lerpf(pull, float(car.get("pull")), 0.3))


## Der Fuß bleibt stehen. Autos sehen ihn nicht (sie bleiben nie daran hängen), zu Fuß stößt man dagegen.
func _stump(p: Dictionary, mesh: Mesh, h: float) -> StaticBody3D:
	var s := StaticBody3D.new()
	s.name = "Stumpf_%s" % p["kind"]
	s.collision_layer = PhysProps.LAYER
	s.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.16 if p["kind"] == "lantern" else 0.07
	cyl.height = h
	cs.shape = cyl
	cs.position = Vector3(0, h * 0.5, 0)
	s.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.name = "Bild"
	mi.mesh = mesh
	s.add_child(mi)
	add_child(s)
	s.global_transform = p["xf"]
	return s


static func _shapes(body: Node3D, kind: String, parts: Dictionary, cut: float) -> void:
	var box: AABB = parts["box"]
	var cs := CollisionShape3D.new()
	var h := box.size.y - cut
	if kind == "lantern":
		var cyl := CapsuleShape3D.new()                    # runder Fuß: abgebrochen bleibt er nicht stehen
		cyl.radius = 0.1
		cyl.height = h - 0.04
		cs.shape = cyl
		cs.position = Vector3(0, cut + h * 0.5, 0)
		var head := CollisionShape3D.new()                 # der Ausleger: so rollt der liegende Mast nicht davon
		var hb := BoxShape3D.new()
		hb.size = Vector3(0.24, 0.2, 0.9)
		head.shape = hb
		head.position = WorldBuilder.LAMP_HEAD + Vector3(0, 0.1, -0.35)
		body.add_child(head)
	elif kind.begins_with("sign"):
		var rod := CapsuleShape3D.new()
		rod.radius = 0.06
		rod.height = h
		cs.shape = rod
		cs.position = Vector3(0, cut + h * 0.5, 0)
		var plate: AABB = parts.get("plate", AABB())
		if maxf(plate.size.x, plate.size.z) > 0.1:
			var tafel := CollisionShape3D.new()
			var pb := BoxShape3D.new()
			pb.size = plate.size.max(Vector3.ONE * 0.04)
			tafel.shape = pb
			tafel.position = plate.get_center()
			body.add_child(tafel)
	else:
		var b := BoxShape3D.new()
		b.size = Vector3(box.size.x * 0.9, h * 0.97, box.size.z * 0.9)
		cs.shape = b
		cs.position = Vector3(box.get_center().x, cut + h * 0.5, box.get_center().z)
	body.add_child(cs)


func _parts_of(p: Dictionary, mesh: Mesh) -> Dictionary:
	if p["kind"] != "sign":
		var key := String(p["kind"]) + ("|platz" if mesh.has_meta("platz") else "")      # am Vorzeige-Platz andere Netze (Auftrag 68)
		if not _parts.has(key):
			_parts[key] = _cut(p["kind"], mesh)
		return _parts[key]
	if not p.has("parts"):
		p["parts"] = _cut("sign", mesh)
	return p["parts"]


func _spill(p: Dictionary, spec: Dictionary, vel: Vector3, box: AABB) -> void:
	if not (spec["spill"] as Array).is_empty():
		fx.scatter(spec["spill"], (p["xf"] as Transform3D) * Vector3(box.get_center().x, box.size.y * 0.8, box.get_center().z), vel * 0.6)


# ---------------------------------------------------------------------------------------------- Die Lampe

## Schein und Licht einer Laterne: {"mm": [[MultiMesh, Nummer, Lage]], "light": Eintrag des Budgets oder null}. null, wenn es keine ist.
func _lamp_of(p: Dictionary) -> Variant:
	if p["kind"] != "lantern":
		return null
	var world: Node = game.get("world")
	var head: Vector3 = (p["xf"] as Transform3D) * WorldBuilder.LAMP_HEAD
	var out := {"mm": [], "light": null, "head": head}
	for ch in world.get_node("Props").get_children():
		if ch is MultiMeshInstance3D and String(ch.name).contains("LampGlow"):
			var mm := (ch as MultiMeshInstance3D).multimesh
			var i := _instance_at(mm, head, 0.1)
			if i >= 0:
				(out["mm"] as Array).append([mm, i, mm.get_instance_transform(i)])
	var budget: Object = world.get("lamp_budget")
	if budget != null:
		for l: Dictionary in budget.get("lamps"):
			var lp: Vector3 = l["pos"]
			if Vector2(lp.x - head.x, lp.z - head.z).length() < 0.1:
				out["light"] = l
				out["light_pos"] = lp
				break
	return out


## Licht an oder aus, am Kopf des (fallenden) Mastes. `reset`: genau wie vorher.
func _lamp_set(e: Dictionary, on: bool, reset := false) -> void:
	if e["lamp"] == null:
		return
	var lamp: Dictionary = e["lamp"]
	e["lit"] = on
	var node: Node3D = null
	for k: String in ["body", "holder"]:
		if e.get(k) != null and is_instance_valid(e[k]):
			node = e[k]
	var home: Vector3 = lamp["head"]
	var head: Vector3 = node.global_transform * WorldBuilder.LAMP_HEAD if node != null and not reset else home
	for m: Array in lamp["mm"]:
		var t: Transform3D = m[2]
		var gone: bool = not on or (absf(t.origin.y - home.y) > 2.0 and head.distance_to(home) > 0.8)          # die Lache am Boden bleibt nicht allein zurück
		(m[0] as MultiMesh).set_instance_transform(m[1], Transform3D(Basis.from_scale(Vector3.ZERO) if gone else t.basis, t.origin + head - home))
	if lamp["light"] != null:
		var light: OmniLight3D = lamp["light"]["light"]
		if is_instance_valid(light):
			light.position = (lamp["light_pos"] as Vector3) + (head - home) - Vector3(0, 0.0 if on else 50.0, 0)
	if e.has("mi") and is_instance_valid(e["mi"]):
		var mi: MeshInstance3D = e["mi"]
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s) != null and mi.mesh.surface_get_material(s).resource_name == "light":
				mi.set_surface_override_material(s, null if on else _lamp_off)


func _flicker(e: Dictionary) -> void:
	var t: float = e["t"]
	if e["stage"] == "bent":
		# verbeult: zuckt gleich danach und später immer wieder einmal
		var phase := fmod(t, 6.0)
		_lamp_set(e, phase > 1.1 or sin(phase * 41.0) + sin(phase * 67.0) > -0.3)
	elif t < B.LAMP_DIES:
		_lamp_set(e, sin(t * 47.0) + sin(t * 83.0) > -0.1 + t * 1.2)
	elif not e.has("dead"):
		e["dead"] = true
		_lamp_set(e, false)
		if e["lamp"]["light"] != null:
			e["lamp"]["light"]["pos"] = (e["lamp"]["light_pos"] as Vector3) + Vector3(0, 5000.0, 0)          # das Budget gibt das Licht einer anderen Laterne


func _smash_lamp(e: Dictionary) -> void:
	if e["lamp"] == null:
		return
	e["t"] = maxf(e["t"], B.LAMP_DIES)
	_flicker(e)
	var head: Vector3 = (e["body"] as Node3D).global_transform * WorldBuilder.LAMP_HEAD
	(e["bits"] as Array).append(fx.glass(head, fx.floor_under(head, head.y)))


# ====================================================================================================== Takt

func tick(delta: float) -> void:
	for e in bent:
		e["t"] += delta
		if e["lamp"] != null and not e.has("dead") and fmod(float(e["t"]), 6.0) < 1.3:
			_flicker(e)
	if broken.is_empty() and bent.is_empty():
		return
	for e in broken:
		e["t"] += delta
		if e["stage"] == "tear":
			_tip(e, delta)
		elif not e["done"]:
			_fall(e, delta)
		if e["lamp"] == null:
			continue
		_flicker(e)
		if float(e["t"]) < B.SPARK_LATE and _rng.randf() < delta * (4.0 if float(e["t"]) < B.SPARK_TIME else 0.22):
			var at: Vector3 = (e["stump"] as Node3D).global_transform * Vector3(0, 0.45, 0)
			if at.distance_to(game.player_pos()) < 60.0:
				fx.buzz(at, 1.0 if float(e["t"]) < B.SPARK_TIME else 0.6)
	_mend_t -= delta
	if _mend_t <= 0.0:
		_mend_t = 2.0
		_mend()


## Liegende Masten als Strecken {a, b, h, id, sound}: `RunOver` lässt Fahrzeuge darüberrumpeln.
func ridges() -> Array:
	var out: Array = []
	for e in broken:
		if e["body"] == null or not is_instance_valid(e["body"]):
			continue
		var n: Node3D = e["body"]
		var box: AABB = e["box"]
		if n.global_transform.basis.y.y > 0.6:
			continue
		out.append({"a": n.global_transform * Vector3(0, float(B.BREAK[e["pole"]["kind"]]["cut"]), 0), "b": n.global_transform * Vector3(0, box.size.y, 0), "h": 0.09, "id": n.get_instance_id(), "sound": "clang"})
	return out


## Weit weg und lange her: Die Stadt hat den Mast repariert.
func _mend() -> void:
	var me: Vector3 = game.player_pos()
	for i in range(broken.size() - 1, -1, -1):
		var e: Dictionary = broken[i]
		var d := me.distance_to(e["pole"]["pos"])
		if is_instance_valid(e["body"]) and (e["body"] as Node3D).global_position.y < -5.0:
			(e["body"] as Node).queue_free()
			e["body"] = null
		if d > B.MEND_DIST and (not e["pole"].has("site") or broken.size() > B.BREAK_MAX * 2) and (float(e["t"]) > B.MEND_AFTER or broken.size() > B.BREAK_MAX):
			mend(i)
	for i in range(bent.size() - 1, -1, -1):
		if me.distance_to(bent[i]["pole"]["pos"]) > B.MEND_DIST and not bent[i]["pole"].has("site") and float(bent[i]["t"]) > B.MEND_AFTER:
			_unbend(bent[i]["pole"])


func mend(i: int) -> void:
	var e: Dictionary = broken[i]
	if e["lamp"] != null:
		_lamp_set(e, true, true)
		if e["lamp"]["light"] != null:
			e["lamp"]["light"]["pos"] = e["lamp"]["light_pos"]
	for f: Callable in e["undo"]:
		f.call()
	for n: Variant in [e["body"], e["stump"]] + (e["bits"] as Array):
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()
	e["pole"]["down"] = false
	broken.remove_at(i)


## Den Mast `p` sofort reparieren (der Bautrupp aus `anprall`), verbeult oder abgerissen.
func repair(p: Dictionary) -> void:
	for i in range(broken.size() - 1, -1, -1):
		if broken[i]["pole"] == p:
			mend(i)
	_unbend(p)


## Der Eintrag des Mastes an `pos`, sonst {}.
func pole_at(pos: Vector3, near := 0.2) -> Dictionary:
	for p: Dictionary in cells.get(cell(pos), []):
		if (p["pos"] as Vector3).distance_to(pos) < near:
			return p
	return {}


func mend_all() -> void:
	for i in range(broken.size() - 1, -1, -1):
		mend(i)
	while not bent.is_empty():
		_unbend(bent[-1]["pole"])


# ====================================================================================================== Aus dem festen Bild lösen

## Blendet den festen Mast aus. In `undo` stehen die Handgriffe, die ihn zurückholen. Gibt sein Netz zurück. `sink`: auch seine feste Form.
func _hide_static(p: Dictionary, undo: Array, sink := true) -> Mesh:
	var world: Node = game.get("world")
	var root: Node = world.get_node_or_null("Props")
	if root == null:
		return null
	if p.has("node"):                              # ein einzeln aufgestellter Mast: MeshInstance3D, darunter seine festen Körper
		var own: MeshInstance3D = p["node"]
		own.visible = false
		var layers := {}
		if sink:
			for b: CollisionObject3D in own.find_children("*", "CollisionObject3D", true, false):
				layers[b] = b.collision_layer
				b.collision_layer = 0
		undo.append(func() -> void:
			if is_instance_valid(own):
				own.visible = true
				for b: CollisionObject3D in layers:
					b.collision_layer = layers[b])
		return own.mesh
	var pos: Vector3 = p["pos"]
	if p["kind"] == "sign":
		var piece := _cut_sign(world.get_node_or_null("Strassenschilder"), p, undo)
		if piece != null and sink:
			_sink_collider(world.get_node_or_null("SquareSolids"), [pos], undo)
		return piece
	var ck := StreamCells.key_of(pos, StreamBalance.CELL)
	var mmi := root.get_node_or_null("%s_%d_%d" % [p["kind"], ck.x, ck.y]) as MultiMeshInstance3D
	if mmi == null:
		return null
	var mm := mmi.multimesh
	var i := _instance_at(mm, pos, 0.05)
	if i >= 0:
		var t := mm.get_instance_transform(i)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), t.origin))
		undo.append(func() -> void: mm.set_instance_transform(i, t))
	if sink:
		_sink_collider(root.get_node_or_null("PropColliders"), [pos, p.get("mid", pos)], undo)
	return mm.mesh


static func _instance_at(mm: MultiMesh, pos: Vector3, near: float) -> int:
	for i in mm.instance_count:
		var o := mm.get_instance_transform(i).origin
		if Vector2(o.x - pos.x, o.z - pos.z).length() < near:
			return i
	return -1


## Die feste Form an einem der Punkte `spots` (Fuß oder Mitte des Kastens) aus dem Weg. Der Streamer schaltet Formen an und aus; versenkt bleibt sie in jedem Fall harmlos.
static func _sink_collider(cols: Node, spots: Array, undo: Array) -> void:
	if cols == null:
		return
	for body in cols.get_children():
		for ch in body.get_children():
			var cs := ch as CollisionShape3D
			if cs == null or cs.shape is ConvexPolygonShape3D or not spots.any(func(q: Vector3) -> bool: return Vector2(cs.global_position.x - q.x, cs.global_position.z - q.z).length() < 0.06):
				continue
			var at := cs.position
			cs.position.y -= 60.0
			undo.append(func() -> void:
				if is_instance_valid(cs):
					cs.position = at)
			return


## Schneidet ein Straßenschild aus dem gemeinsamen Netz seiner Zelle (Ursprung des Stücks = Fuß des Pfostens).
func _cut_sign(signs: Node, p: Dictionary, undo: Array) -> Mesh:
	if signs == null:
		return null
	var pos: Vector3 = p["pos"]
	for ch in signs.get_children():
		var mi := ch as MeshInstance3D
		if mi == null or not (mi.global_transform * mi.mesh.get_aabb()).grow(0.1).has_point(pos + Vector3(0, 1.0, 0)):
			continue
		var out := ArrayMesh.new()
		var rest := ArrayMesh.new()
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = mi.global_transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			var mine := PackedInt32Array()
			var other := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
				if Vector2(c.x - pos.x, c.z - pos.z).length() < B.SIGN_REACH:
					mine.append_array(idx.slice(t, t + 3))
				else:
					other.append_array(idx.slice(t, t + 3))
			if not mine.is_empty():
				var b := a.duplicate()
				b[Mesh.ARRAY_VERTEX] = Transform3D(Basis.IDENTITY, -pos) * v
				b[Mesh.ARRAY_INDEX] = mine
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _compact(b))
				out.surface_set_material(out.get_surface_count() - 1, mi.material_override)
			if not other.is_empty():
				a[Mesh.ARRAY_INDEX] = other
				rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		if out.get_surface_count() == 0:
			continue
		var was := mi.mesh
		mi.mesh = rest
		undo.append(func() -> void:
			if not is_instance_valid(mi):
				return
			if mi.mesh == rest:
				mi.mesh = was
				return
			var back := mi.global_transform.affine_inverse() * Transform3D(Basis.IDENTITY, pos)       # inzwischen fehlt ein zweites Schild der Zelle
			var now := mi.mesh.duplicate() as ArrayMesh
			for s in out.get_surface_count():
				var a := out.surface_get_arrays(s)
				a[Mesh.ARRAY_VERTEX] = back * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
				now.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			mi.mesh = now)
		return out
	return null


## Nur die benutzten Ecken behalten (sonst wäre die Hülle des Stücks so groß wie die ganze Zelle).
static func _compact(a: Array) -> Array:
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]:
		if a[k] == null or a[k].size() != n:
			continue
		var src: Variant = a[k]
		var dst: Variant = src.slice(0, 0)
		for i in idx:
			dst.append(src[i])
		out[k] = dst
	return out

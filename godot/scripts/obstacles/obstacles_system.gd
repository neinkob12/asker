class_name ObstaclesSystem
extends Node
## System „Hindernisse“ (Auftrag 63, docs/hindernisse.md): Nichts am Straßenrand ist Luft.
##   1. Abgestellte Räder, Roller und Mopeds des Kleinlebens lassen sich klauen (`Riding.parked`: `nearest`, `take`).
##   2. Vor dem Auto des Spielers werden Räder, Container, Gitter und Gerümpel zu Körpern: Sie fallen um und fliegen weg.
##   3. Laternen, Abfalleimer und Briefkästen halten ein langsames Auto auf und brechen bei hohem Tempo ab; Poller, Bäume und Bänke nie.
##   4. Leute gehen um alles herum (`WalkBlocks`, gefragt von `Pedestrian`).
## Redet mit den anderen nur über `game.systems`, Gruppen und Ereignisse; fehlt das Kleinleben, gilt der Rest trotzdem.
##   Ereignis `pole_broken` {kind, pos, speed}   ein Mast ist abgebrochen

const B := preload("res://scripts/obstacles/obstacles_balance.gd")

var game: Node
var enabled := false
var chunks: FindsChunks
var loose: Array = []                    # {what: "find" oder "own", bike: FallenBike, cell, m, w: TwoWheeler, home: Transform3D}
var broken: Array = []                   # {pole, body, t, undo: Array}
var poles := {}                          # Vector2i -> Array[{kind, pos, xf, r}]
var stats := {"stolen": 0, "loosened": 0, "put_back": 0, "broken": 0}
var _walk_t := 0.0
var _mend_t := 0.0
var _heavy: Array = []                   # bewegliche Möbel der Welt, die noch Bild sind (Tonnen, Kübel): Einträge von `PhysProps`


func setup(g: Node) -> void:
	game = g
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	WalkBlocks.clear()
	if not B.ENABLED or String(args.get("obstacles", "1")) == "0":
		print("Hindernisse: aus")
		set_physics_process(false)
		return
	enabled = true
	add_to_group("obstacles_handler")
	_add_world()
	var riding: Node = g.get("riding")
	if riding != null:
		riding.set("parked", self)
	var props: Node = g.get("physprops")
	if props != null:
		for e: Dictionary in props.get("entries"):
			if not e["gen"] and not e["dead"]:
				_heavy.append(e)
	Events.on("game_loaded", _on_game_loaded)
	print("Hindernisse: an")


## Ein geladener Spielstand bringt seine Räder mit: Was hier noch halb umgefahren steht, gehört zum alten.
func _on_game_loaded(_d: Dictionary) -> void:
	for e in loose:
		if is_instance_valid(e["bike"]):
			(e["bike"] as Node).queue_free()
	loose.clear()
	for i in range(broken.size() - 1, -1, -1):
		mend(i)


func _exit_tree() -> void:
	WalkBlocks.clear()


## Das Kleinleben lädt nach diesem System: erst holen, wenn es da ist.
func _finds() -> FindsChunks:
	if chunks == null or not is_instance_valid(chunks):
		var systems: Dictionary = game.get("systems") if game.get("systems") != null else {}
		var f: Node = systems.get("finds")
		chunks = f.get("chunks") as FindsChunks if f != null else null
		if chunks != null:
			chunks.cell_ready.connect(_on_cell_ready)
			chunks.cell_freed.connect(_on_cell_freed)
			for c in chunks.cells:
				_on_cell_ready(c)
	return chunks


## Alles Feste der Welt in das Raster der Leute und in die Liste der Masten.
func _add_world() -> void:
	var world: Node = game.get("world")
	if world == null:
		return
	var list: Array = []
	var furn: Node = world.call("_furniture_nodes")
	var boxes := {}
	for p: Dictionary in world.get("placement")["props"]:
		var kind: String = p["model"]
		if kind in ["manhole", "drain", "bikewreck"] or PhysProps.is_physical(kind):
			continue
		if not boxes.has(kind):
			var mi := furn.get_node_or_null(kind) as MeshInstance3D
			boxes[kind] = mi.mesh.get_aabb() if mi != null else AABB(Vector3(-0.2, 0, -0.2), Vector3(0.4, 1, 0.4))
		var base_h: float = p.get("h", WorldBuilder.CURB)
		var pos := WorldBuilder.at(p["x"], p["y"], base_h + (0.012 if kind != "lantern" and base_h > 0.0 else 0.0))
		var xf := Transform3D(Basis(Vector3.UP, float(p["yaw"]) + PI * 0.5), pos)
		if kind == "lantern":
			list.append(PackedFloat32Array([pos.x, pos.z, pos.x, pos.z, 0.13]))
		else:
			list.append(WalkBlocks.from_box(xf, boxes[kind]))
		if B.BREAK.has(kind):
			_add_pole({"kind": kind, "pos": pos, "xf": xf, "r": float(B.BREAK[kind]["r"]), "down": false})
	for e: Array in world.get("placement").get("solids", []):
		var post := WorldBuilder.sign_post(e)
		if post == Vector3.INF:
			continue
		list.append(PackedFloat32Array([post.x, post.z, post.x, post.z, 0.08]))
		_add_pole({"kind": "sign", "pos": post, "xf": Transform3D(Basis.IDENTITY, post), "r": float(B.BREAK["sign"]["r"]), "down": false})
	for t: Dictionary in world.get("placement")["trees"]:
		var at := WorldBuilder.at(t["x"], t["y"], 0.0)
		list.append(PackedFloat32Array([at.x, at.z, at.x, at.z, 0.35]))
	WalkBlocks.put("welt", list)


func _add_pole(p: Dictionary) -> void:
	var k := _pole_cell(p["pos"])
	if not poles.has(k):
		poles[k] = []
	(poles[k] as Array).append(p)


static func _pole_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))


func _on_cell_ready(c: Vector2i) -> void:
	var list: Array = []
	for m: Dictionary in chunks.cells[c]["standing"]:
		if not m["gone"]:
			list.append(WalkBlocks.from_box(m["xf"], FindsModels.parts[m["key"]]["aabb"], FindsChunks.SOLID[m["key"]]))
	WalkBlocks.put(c, list)


func _on_cell_freed(c: Vector2i) -> void:
	WalkBlocks.drop(c)
	# ein wartendes Rad dieser Zelle: sein Bild ist weg, der Körper geht mit
	for i in range(loose.size() - 1, -1, -1):
		var e: Dictionary = loose[i]
		if e["what"] == "find" and e["cell"] == c and is_instance_valid(e["bike"]) and (e["bike"] as FallenBike).parked:
			chunks.moved.erase(e["m"]["id"])
			chunks.ridden.erase(e["m"]["id"])
			(e["bike"] as Node).queue_free()
			loose.remove_at(i)


# ====================================================================================================== Klauen

## Das nächste abgestellte Rad in Reichweite: {"cell", "m", "kind", "d"} oder leer (gefragt von `Riding.reachable`).
func nearest(player: Node3D, reach: float, cone: float) -> Dictionary:
	if not enabled or _finds() == null:
		return {}
	var at := player.global_position
	var fwd := -player.global_transform.basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var out := {}
	var best := reach
	for c in _cells_near(at, reach):
		for m: Dictionary in chunks.cells[c]["standing"]:
			if m["gone"] or not FindsChunks.TWO.has(m["key"]):
				continue
			var to: Vector3 = (m["xf"] as Transform3D).origin - at
			if absf(to.y) > 1.5:
				continue
			to.y = 0.0
			var d := to.length()
			if d > best or (d > 1.1 and fwd.dot(to / d) < cone):
				continue
			best = d
			out = {"cell": c, "m": m, "kind": FindsChunks.TWO[m["key"]][0], "d": d}
	return out


func _cells_near(at: Vector3, r: float) -> Array:
	var a := FindsGround.cell_of(at - Vector3(r, 0, r))
	var b := FindsGround.cell_of(at + Vector3(r, 0, r))
	var out: Array = []
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			if chunks.cells.has(Vector2i(x, z)):
				out.append(Vector2i(x, z))
	return out


## Aus dem Bild wird ein fahrbares Rad an derselben Stelle.
func take(p: Dictionary) -> TwoWheeler:
	var w := _wheeler_from(p["cell"], p["m"])
	if w != null:
		stats["stolen"] += 1
	return w


## Lage im Kleinleben (vorn = +X) als Lage eines `TwoWheeler` (vorn = −Z). Zweites Feld: Seite, auf der es liegt, 0 = steht.
static func _pose(xf: Transform3D) -> Array:
	var f := Vector3(xf.basis.x.x, 0.0, xf.basis.x.z).normalized()
	var up := xf.basis.y.normalized()
	var t := Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), xf.origin)
	if up.y > 0.7:
		return [t, 0.0]
	return [t, 1.0 if t.basis.x.dot(up) < 0.0 else -1.0]


func _wheeler_from(c: Vector2i, m: Dictionary) -> TwoWheeler:
	var riding: Node = game.get("riding")
	if riding == null or m["gone"]:
		return null
	var two: Array = FindsChunks.TWO[m["key"]]
	var pose := _pose(m["xf"])
	var t: Transform3D = pose[0]
	if pose[1] != 0.0:
		t.origin.y = maxf(t.origin.y - 0.09, 0.0)
	chunks.hide_item(c, m)
	chunks.ridden[m["id"]] = true
	_on_cell_ready(c)
	var w: TwoWheeler = riding.call("_make_wheeler", two[0], t, m.get("color", two[1]))
	if pose[1] != 0.0:
		w.lay_down(pose[1])
	return w


# ====================================================================================================== Takt

func _physics_process(delta: float) -> void:
	if not enabled or game == null or not game.game_ready:
		return
	_finds()
	var car := game.current_vehicle as RigidBody3D
	if car != null and is_instance_valid(car):
		_before_car(car, delta)
	_watch_loose(car)
	_walk_t -= delta
	if _walk_t <= 0.0:
		_walk_t = B.WALK_TICK
		_moving_blocks()
	if not broken.is_empty():
		_mend_t -= delta
		for e in broken:
			e["t"] += delta
			_tip(e, delta)
		if _mend_t <= 0.0:
			_mend_t = 2.0
			_mend()


func _before_car(car: RigidBody3D, delta: float) -> void:
	var v := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	var speed := v.length()
	if speed < 0.15:
		return
	var size: Vector3 = car.get("size")
	var dir := v / speed
	var at := car.global_position
	# halbe Ausdehnung des Wagens in Fahrtrichtung und quer dazu (er kann auch rutschen)
	var fx := absf(dir.dot(car.global_transform.basis.x))
	var fz := absf(dir.dot(car.global_transform.basis.z))
	var along := fz * size.z * 0.5 + fx * size.x * 0.5
	var across := fz * size.x * 0.5 + fx * size.z * 0.5
	_loosen(at, dir, along + maxf(B.LOOSE_NEAR, speed * B.LOOSE_LEAD), along + B.LOOSE_NEAR, across + B.LOOSE_SIDE)
	_break_poles(car, at, dir, speed, along, across, delta)


## Räder und Gerümpel, die das Auto gleich trifft, werden Körper.
func _loosen(at: Vector3, dir: Vector3, ahead: float, back: float, side: float) -> void:
	if loose.size() >= B.LOOSE_MAX:
		return
	if chunks != null:
		for c in _cells_near(at, ahead + 1.5):
			for m: Dictionary in chunks.cells[c]["standing"]:
				if m["gone"] or not _in_lane((m["xf"] as Transform3D).origin, at, dir, ahead, back, side + 0.7):
					continue
				if FindsChunks.TWO.has(m["key"]):
					_loosen_find(c, m)
				elif FindsChunks.KNOCK.has(m["key"]):
					_loosen_heavy(c, m)
	var riding: Node = game.get("riding")
	if riding == null:
		return
	for w: TwoWheeler in (riding.get("wheelers") as Array).duplicate():
		if is_instance_valid(w) and not w.mounted and _in_lane(w.global_position, at, dir, ahead, back, side + 0.7):
			_loosen_own(w)


static func _in_lane(p: Vector3, at: Vector3, dir: Vector3, ahead: float, back: float, side: float) -> bool:
	var to := p - at
	if absf(to.y) > 2.0:
		return false
	var l := to.x * dir.x + to.z * dir.z
	return l < ahead + 0.8 and l > -back and absf(to.x * dir.z - to.z * dir.x) < side


func _loosen_find(c: Vector2i, m: Dictionary) -> void:
	var home: Transform3D = m["xf"]
	var w := _wheeler_from(c, m)
	if w == null:
		return
	_stand(w, {"what": "find", "cell": c, "m": m, "home": home})


func _loosen_own(w: TwoWheeler) -> void:
	var h := get_tree().get_first_node_in_group("riders_handler")
	if h != null and h.has_method("forget"):
		h.call("forget", w)                    # sonst räumt es das Rad weg, während es hier im Körper steckt
	if not w.is_physics_processing() or w.skid_velocity.length() > 0.2:
		return
	_stand(w, {"what": "own", "home": w.global_transform, "side": signf(w.model.rotation.z) if w.fallen > 0.0 else 0.0})


func _stand(w: TwoWheeler, e: Dictionary) -> void:
	var riding: Node = game.get("riding")
	var xf := w.global_transform
	if w.fallen > 0.0:
		xf = xf * Transform3D(Basis(Vector3.BACK, w.model.rotation.z), Vector3(0, w.model.position.y, 0))
	(riding.get("wheelers") as Array).erase(w)
	w.get_parent().remove_child(w)
	w.remove_from_group("twowheelers")
	w.remove_from_group("road_obstacles")
	w.collision_layer = 0
	w.collision_mask = 0
	w.set_physics_process(false)
	w.model.rotation = Vector3.ZERO
	w.model.position = Vector3.ZERO
	w.fallen = 0.0
	w.set_meta("home", (e["home"] as Transform3D).origin)
	var b := FallenBike.new()
	(game.get("world") as Node).add_child(b)
	b.stand(w, w.kind, xf)
	b.settled.connect(_on_settled)
	e["bike"] = b
	loose.append(e)
	stats["loosened"] += 1


func _loosen_heavy(c: Vector2i, m: Dictionary) -> void:
	var f: Node = (game.get("systems") as Dictionary).get("finds")
	var bodies: Object = f.get("bodies") if f != null else null
	if bodies == null:
		return
	(bodies.call("spawn", c, m) as Node).set_meta("home", (m["xf"] as Transform3D).origin)
	_on_cell_ready(c)
	stats["loosened"] += 1


## Unberührt und das Auto ist weg: wieder Bild (bzw. wieder ein Rad, auf das man steigt).
func _watch_loose(car: Node3D) -> void:
	for i in range(loose.size() - 1, -1, -1):
		var e: Dictionary = loose[i]
		var raw: Variant = e["bike"]
		if not is_instance_valid(raw):
			loose.remove_at(i)
			continue
		var b: FallenBike = raw
		if not b.parked:
			# ein Rad unter oder am Auto bleibt Körper, bis der Wagen weg ist: Als festes Rad spränge er davon in die Luft
			if car != null and is_instance_valid(car) and b.global_position.distance_to(car.global_position) < 3.5:
				b.age = minf(b.age, RidersBalance.BIKE_MAX_AGE - 1.0)
				b.rest_time = 0.0
			continue
		if car != null and is_instance_valid(car) and b.global_position.distance_to(car.global_position) < B.LOOSE_BACK:
			continue
		loose.remove_at(i)
		stats["put_back"] += 1
		if e["what"] == "find" and chunks != null and chunks.cells.has(e["cell"]):
			chunks.move_item(e["cell"], e["m"]["id"], e["home"])
			chunks.ridden.erase(e["m"]["id"])
			chunks.moved.erase(e["m"]["id"])
			_on_cell_ready(e["cell"])
			b.queue_free()
		else:
			var w := b.two
			b.remove_child(w)
			b.queue_free()
			var pose := _pose(e["home"]) if e["what"] == "find" else [e["home"], e.get("side", 0.0)]
			(game.get("riding") as Node).call("adopt", w, pose[0], pose[1])


## Es liegt: Das System der Fahrer macht daraus ein Rad zum Aufheben und räumt es später weg.
func _on_settled(b: FallenBike) -> void:
	for i in range(loose.size() - 1, -1, -1):
		if loose[i]["bike"] == b:
			loose.remove_at(i)
	var own := b.two.has_meta("own")
	var two := b.two
	var h := get_tree().get_first_node_in_group("riders_handler")
	if h != null and h.has_method("_on_bike_settled"):
		h.call("_on_bike_settled", b)
	else:
		var f := -b.global_transform.basis.z
		var side := b.lying_side()
		var t := Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), Vector3(b.global_position.x, maxf(b.global_position.y - 0.12, 0.0), b.global_position.z))
		b.remove_child(two)
		b.queue_free()
		(game.get("riding") as Node).call("adopt", two, t, side)
	if not own and is_instance_valid(two):
		two.remove_meta("own")                 # umgefahren ist noch nicht gestohlen


# ====================================================================================================== Masten

func _break_poles(car: RigidBody3D, at: Vector3, dir: Vector3, speed: float, along: float, across: float, delta: float) -> void:
	if speed < 5.0:
		return
	var reach := along + speed * delta * B.BREAK_FRAMES
	var here := _pole_cell(at)
	for x in range(here.x - 1, here.x + 2):
		for z in range(here.y - 1, here.y + 2):
			for p: Dictionary in poles.get(Vector2i(x, z), []):
				if p["down"] or speed < float(B.BREAK[p["kind"]]["speed"]):
					continue
				var to: Vector3 = p["pos"] - at
				if absf(to.y) > 1.6:
					continue
				var l := to.x * dir.x + to.z * dir.z
				var q := absf(to.x * dir.z - to.z * dir.x)
				if l > 0.0 and l < reach + float(p["r"]) and q < across + float(p["r"]) - 0.03:
					break_pole(p, dir * speed, car)


## Solange er nach dem Abbrechen noch aufrecht ist, zieht ihn sein Gewicht zur Seite.
func _tip(e: Dictionary, delta: float) -> void:
	if e["body"] == null or not is_instance_valid(e["body"]) or float(e["t"]) > 6.0:
		return
	var body: RigidBody3D = e["body"]
	if body.global_transform.basis.y.y < 0.75:
		return
	var turn := Vector3.UP.cross(body.get_meta("fall", Vector3.RIGHT))
	if body.angular_velocity.dot(turn) < 3.0:
		body.sleeping = false
		body.angular_velocity += turn * 24.0 * delta


## Der Mast bricht am Fuß ab: Bild und Kollision des festen verschwinden, ein Körper kippt weg, das Licht geht aus.
func break_pole(p: Dictionary, vel: Vector3, car: RigidBody3D = null) -> RigidBody3D:
	var spec: Dictionary = B.BREAK[p["kind"]]
	var undo: Array = []
	var mesh := _hide_static(p, undo)
	if mesh == null:
		return null
	p["down"] = true
	stats["broken"] += 1
	var body := PhysProps.PropBody.new()
	body.name = "Mast_%s" % p["kind"]
	body.kind = "pole"
	body.mass = spec["mass"]
	body.collision_layer = PhysProps.LAYER
	body.collision_mask = 1 | 4 | PhysProps.LAYER
	body.contact_monitor = true
	body.max_contacts_reported = 3
	body.continuous_cd = true
	body.linear_damp = 0.25
	body.angular_damp = 0.5
	var box := mesh.get_aabb()
	body.height = box.size.y
	var cs := CollisionShape3D.new()
	if p["kind"] == "lantern":
		var cyl := CapsuleShape3D.new()                    # runder Fuß: abgebrochen bleibt er nicht stehen
		cyl.radius = 0.1
		cyl.height = box.size.y - 0.04
		cs.shape = cyl
		cs.position = Vector3(0, box.size.y * 0.5, 0)
		var head := CollisionShape3D.new()                 # der Ausleger: so rollt der liegende Mast nicht davon
		var hb := BoxShape3D.new()
		hb.size = Vector3(0.24, 0.2, 0.9)
		head.shape = hb
		head.position = WorldBuilder.LAMP_HEAD + Vector3(0, 0.1, -0.35)
		body.add_child(head)
	elif p["kind"] == "sign":
		var rod := CapsuleShape3D.new()
		rod.radius = 0.06
		rod.height = box.size.y
		cs.shape = rod
		cs.position = Vector3(0, box.size.y * 0.5, 0)
	else:
		var b := BoxShape3D.new()
		b.size = box.size * Vector3(0.9, 0.97, 0.9)
		cs.shape = b
		cs.position = box.get_center()
	body.add_child(cs)
	var com := Vector3(0, box.size.y * 0.42, 0)
	body.com = com
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = com
	var mi := MeshInstance3D.new()
	mi.name = "Bild"
	mi.mesh = mesh
	body.add_child(mi)
	body.add_to_group("physprops")
	add_child(body)
	body.global_transform = Transform3D((p["xf"] as Transform3D).basis, (p["xf"] as Transform3D).origin + Vector3(0, 0.03, 0))
	# Er wird nach vorn und zur Seite des Wagens geschleudert und kippt dorthin um, nicht auf das Dach
	var push := Vector3(vel.x, 0.0, vel.z) * B.BREAK_PUSH
	var ahead := push.normalized()
	var across := ahead.cross(Vector3.UP)
	if car != null and across.dot((p["pos"] as Vector3) - car.global_position) < 0.0:
		across = -across
	body.linear_velocity = push * 0.8 + across * minf(push.length() * 0.25, 3.0) + Vector3(0, 0.5 + push.length() * 0.04, 0)
	body.angular_velocity = Vector3.UP.cross((ahead * 0.5 + across).normalized()) * minf(1.0 + push.length() * 0.12, 2.6)
	body.set_meta("fall", (ahead * 0.5 + across).normalized())
	if car != null:
		var before := car.linear_velocity
		car.linear_velocity = Vector3(before.x * float(spec["keep"]), before.y, before.z * float(spec["keep"]))
		var hurt := Vector2(vel.x, vel.z).length() * float(spec["hurt"])
		if car.has_method("_deferred_hit"):
			car.call_deferred("_deferred_hit", hurt, p["pos"] + Vector3(0, 0.5, 0), body.get_instance_id())
	Sfx.play_at("thud", p["pos"], 0.0)
	broken.append({"pole": p, "body": body, "t": 0.0, "undo": undo})
	Events.send("pole_broken", {"kind": p["kind"], "pos": p["pos"], "speed": Vector2(vel.x, vel.z).length()})
	return body


## Blendet den festen Mast aus. In `undo` stehen die Handgriffe, die ihn zurückholen. Gibt sein Netz zurück.
func _hide_static(p: Dictionary, undo: Array) -> Mesh:
	var world: Node = game.get("world")
	var root: Node = world.get_node_or_null("Props")
	if root == null:
		return null
	var pos: Vector3 = p["pos"]
	if p["kind"] == "sign":
		var piece := _cut_sign(world.get_node_or_null("Strassenschilder"), pos, undo)
		if piece != null:
			_sink_collider(world.get_node_or_null("SquareSolids"), pos, undo)
		return piece
	var ck := StreamCells.key_of(pos, StreamBalance.CELL)
	var mmi := root.get_node_or_null("%s_%d_%d" % [p["kind"], ck.x, ck.y]) as MultiMeshInstance3D
	if mmi == null:
		return null
	var mesh := mmi.multimesh.mesh
	_zero_instance(mmi.multimesh, pos, 0.05, undo)
	_sink_collider(root.get_node_or_null("PropColliders"), pos, undo)
	if p["kind"] == "lantern":
		var head: Vector3 = (p["xf"] as Transform3D) * WorldBuilder.LAMP_HEAD
		for ch in root.get_children():
			if ch is MultiMeshInstance3D and String(ch.name).contains("LampGlow"):
				_zero_instance((ch as MultiMeshInstance3D).multimesh, head, 0.1, undo)
		var budget: Object = (game.get("world") as Node).get("lamp_budget")
		if budget != null:
			for l: Dictionary in budget.get("lamps"):
				var lp: Vector3 = l["pos"]
				if Vector2(lp.x - head.x, lp.z - head.z).length() < 0.1:
					l["pos"] = lp + Vector3(0, 5000.0, 0)          # das Budget gibt das Licht einer anderen Laterne
					var light: OmniLight3D = l["light"]
					light.position.y -= 50.0
					undo.append(func() -> void:
						l["pos"] = lp
						if is_instance_valid(light):
							light.position.y += 50.0)
					break
	return mesh


## Die feste Form am Fuß `pos` aus dem Weg. Der Streamer schaltet Formen an und aus; versenkt bleibt sie in jedem Fall harmlos.
static func _sink_collider(cols: Node, pos: Vector3, undo: Array) -> void:
	if cols == null:
		return
	for body in cols.get_children():
		for ch in body.get_children():
			var cs := ch as CollisionShape3D
			if cs == null or cs.shape is ConvexPolygonShape3D or Vector2(cs.global_position.x - pos.x, cs.global_position.z - pos.z).length() > 0.06:
				continue
			var at := cs.position
			cs.position.y -= 60.0
			undo.append(func() -> void:
				if is_instance_valid(cs):
					cs.position = at)
			return


## Schneidet ein Straßenschild aus dem gemeinsamen Netz seiner Zelle (Ursprung des Stücks = Fuß des Pfostens).
func _cut_sign(signs: Node, pos: Vector3, undo: Array) -> Mesh:
	if signs == null:
		return null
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
			if is_instance_valid(mi):
				mi.mesh = was)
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


static func _zero_instance(mm: MultiMesh, pos: Vector3, near: float, undo: Array) -> void:
	for i in mm.instance_count:
		var t := mm.get_instance_transform(i)
		if Vector2(t.origin.x - pos.x, t.origin.z - pos.z).length() < near:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), t.origin))
			undo.append(func() -> void: mm.set_instance_transform(i, t))
			return


## Weit weg und lange her: Die Stadt hat den Mast repariert.
func _mend() -> void:
	var me: Vector3 = game.player_pos()
	for i in range(broken.size() - 1, -1, -1):
		var e: Dictionary = broken[i]
		var d := me.distance_to(e["pole"]["pos"])
		if is_instance_valid(e["body"]) and (e["body"] as Node3D).global_position.y < -5.0:
			(e["body"] as Node).queue_free()
			e["body"] = null
		if d > B.MEND_DIST and (float(e["t"]) > B.MEND_AFTER or broken.size() > B.BREAK_MAX):
			mend(i)


func mend(i: int) -> void:
	var e: Dictionary = broken[i]
	for f: Callable in e["undo"]:
		f.call()
	if e["body"] != null and is_instance_valid(e["body"]):
		(e["body"] as Node).queue_free()
	e["pole"]["down"] = false
	broken.remove_at(i)


# ====================================================================================================== Raster der Leute

## Tonnen, Kübel, Räder und alles, was gerade Körper ist, dort wo es jetzt steht.
func _moving_blocks() -> void:
	var me: Vector3 = game.player_pos()
	var list: Array = []
	var far := B.WALK_RANGE * B.WALK_RANGE
	for e: Dictionary in _heavy:
		if e["body"] != null or e["dead"] or me.distance_squared_to((e["xf"] as Transform3D).origin) > far:
			continue
		list.append(WalkBlocks.from_box(e["xf"], PhysProps._meshes[e["kind"]]["aabb"], Vector3(0.95, 1, 0.95)))
	var props: Node = game.get("physprops")
	if props != null:
		for e: Dictionary in props.get("front_entries"):           # Tische, Stühle und Kisten vor den Lokalen, solange sie Bild sind
			if e["body"] == null and not e.has("gone") and me.distance_squared_to((e["xf"] as Transform3D).origin) < B.WALK_FRONT * B.WALK_FRONT:
				list.append(WalkBlocks.from_box(e["xf"], PhysProps._meshes[e["kind"]]["aabb"], Vector3(0.9, 1, 0.9)))
	for n in get_tree().get_nodes_in_group("physprops"):
		var rb := n as RigidBody3D
		if rb == null or rb.has_meta("carried") or n is FallenBike:
			continue
		var box := _body_box(rb)
		if box.size == Vector3.ZERO:
			continue
		if (rb.global_transform.basis * box.size).abs().y < B.WALK_MIN_HEIGHT:
			continue
		list.append(WalkBlocks.from_box(rb.global_transform, box, Vector3(0.95, 0.95, 0.95)))
	var riding: Node = game.get("riding")
	if riding != null:
		for w: TwoWheeler in riding.get("wheelers"):
			if is_instance_valid(w) and not w.mounted and me.distance_squared_to(w.global_position) < far:
				list.append(_bike_block(w.global_position, w.global_transform.basis.z, float(w.spec.get("half_length", 0.8)), w.fallen > 0.0))
	for n in get_tree().get_nodes_in_group("fallen_bikes"):
		var b := n as FallenBike
		if b != null:
			list.append(_bike_block(b.global_position, b.global_transform.basis.z, 0.8, not b.parked))
	WalkBlocks.set_moving(list)


static func _bike_block(p: Vector3, z: Vector3, half: float, lying: bool) -> PackedFloat32Array:
	var d := Vector3(z.x, 0, z.z).normalized() * (half - 0.15)
	return PackedFloat32Array([p.x - d.x, p.z - d.z, p.x + d.x, p.z + d.z, 0.45 if lying else 0.2])


static func _body_box(rb: RigidBody3D) -> AABB:
	if rb.has_meta("walk_box"):
		return rb.get_meta("walk_box")
	var box := AABB()
	for ch in rb.get_children():
		var mi := ch as MeshInstance3D
		if mi != null and mi.mesh != null:
			box = mi.transform * mi.mesh.get_aabb()
			break
	rb.set_meta("walk_box", box)
	return box


# ====================================================================================================== Prüfungen

## Wo das Ding jetzt ist, das an `home` stand (umgefallen, weggeflogen oder noch dort).
func where_is(home: Vector3) -> Vector3:
	for e in broken:
		if (e["pole"]["pos"] as Vector3).distance_to(home) < 0.3 and is_instance_valid(e["body"]):
			return (e["body"] as Node3D).global_position
	for g: String in ["physprops", "twowheelers"]:
		for n in get_tree().get_nodes_in_group(g):
			var holder: Node = (n as FallenBike).two if n is FallenBike else n
			if holder != null and (holder.get_meta("home", Vector3.INF) as Vector3).distance_to(home) < 0.1:
				return (n as Node3D).global_position
	return Vector3.INF

class_name ObstaclesSystem
extends Node
## System „Hindernisse“ (Auftrag 63, docs/hindernisse.md): Nichts am Straßenrand ist Luft.
##   1. Abgestellte Räder, Roller und Mopeds des Kleinlebens lassen sich klauen (`Riding.parked`: `nearest`, `take`).
##   2. Vor dem Auto des Spielers werden Räder, Container, Gitter und Gerümpel zu Körpern: Sie fallen um und fliegen weg.
##   3. Laternen, Schilder, Abfalleimer und Briefkästen verbiegen, knicken oder reißen je nach Tempo (`ObstaclePoles`), seit Auftrag 69 auch Poller, Bügel, Bänke, Automaten und Kästen.
##      Leichtes geht unter Fahrzeugen kaputt und hält keines auf (`RunOver`, Auftrag 65).
##   4. Leute gehen um alles herum (`WalkBlocks`, gefragt von `Pedestrian`).
## Redet mit den anderen nur über `game.systems`, Gruppen und Ereignisse; fehlt das Kleinleben, gilt der Rest trotzdem.
##   Ereignis `pole_broken` {kind, pos, speed, stage}   ein Mast ist geknickt oder abgerissen

const B := preload("res://scripts/obstacles/obstacles_balance.gd")

var game: Node
var enabled := false
var chunks: FindsChunks
var loose: Array = []                    # {what: "find" oder "own", bike: FallenBike, cell, m, w: TwoWheeler, home: Transform3D}
var fx: WreckFx
var masts: ObstaclePoles
var run_over: RunOver
var fronts: FrontThings                  # Schirme, Ständer und Säcke vor den Läden (Auftrag 66)
var detour: WalkDetour                   # Umwege für Leute, die festhängen (Auftrag 69)
var front_blocks: FrontBlocks            # dieselben Dinge als Hindernis für Leute (Auftrag 69)
var broken: Array:                       # geknickte und abgerissene Masten {pole, body, t, stage, …}
	get:
		return masts.broken if masts != null else []
var stats := {"stolen": 0, "loosened": 0, "put_back": 0}
var _walk_t := 0.0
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
	fx = WreckFx.new()
	fx.name = "Truemmer"
	add_child(fx)
	masts = ObstaclePoles.new()
	masts.name = "Masten"
	add_child(masts)
	masts.setup(g, fx)
	run_over = RunOver.new()
	run_over.name = "Ueberfahren"
	add_child(run_over)
	run_over.setup(g, self)
	fronts = FrontThings.new()
	fronts.name = "VorDenLaeden"
	add_child(fronts)
	fronts.setup(g, self)
	detour = WalkDetour.new()
	WalkDetour.active = detour
	front_blocks = FrontBlocks.new()
	front_blocks.setup(fronts.shops, get_tree(), g.get("world"))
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
	masts.mend_all()
	run_over.clear()
	fronts.clear()
	fx.clear()


func _exit_tree() -> void:
	WalkBlocks.clear()
	WalkDetour.active = null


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
			var pole := {"kind": kind, "pos": pos, "xf": xf, "r": float(B.BREAK[kind]["r"]), "down": false}
			var mid: Vector3 = xf * (boxes[kind] as AABB).get_center()
			pole["mid"] = Vector3(mid.x, pos.y, mid.z)
			if kind == "bollard" and _gate_post(pos):
				pole["hold"] = true                # die Reihe vor dem Tor sperrt den Platz für Autos: Sie verbiegt sich nur
			masts.add(pole)
	for e: Array in world.get("placement").get("solids", []):
		var post := WorldBuilder.sign_post(e)
		if post == Vector3.INF:
			continue
		list.append(PackedFloat32Array([post.x, post.z, post.x, post.z, 0.08]))
		masts.add({"kind": "sign", "pos": post, "xf": Transform3D(Basis.IDENTITY, post), "r": float(B.BREAK["sign"]["r"]), "down": false})
	for t: Dictionary in world.get("placement")["trees"]:
		var at := WorldBuilder.at(t["x"], t["y"], 0.0)
		list.append(PackedFloat32Array([at.x, at.z, at.x, at.z, 0.35]))
	WalkBlocks.put("welt", list)


static func _gate_post(pos: Vector3) -> bool:
	var row: Dictionary = WorldBuilder.GATE_ROW
	return absf(pos.z - float(row["z"])) < 0.1 and pos.x > float(row["from"]) - 0.1 and pos.x < float(row["to"]) + 0.1


func _on_cell_ready(c: Vector2i) -> void:
	var list: Array = []
	for m: Dictionary in chunks.cells[c]["standing"]:
		if not m["gone"]:
			list.append(WalkBlocks.from_box(m["xf"], _walk_box(m["key"])))
	WalkBlocks.put(c, list)


static var _walk_boxes := {}


## Worum Leute herumgehen: der Stoßkasten (`SOLID`) und dazu alles, was am Boden darüber hinausragt. Die Füße einer Absperrung stehen 17 cm weiter
## heraus als ihr Kasten, und genau dort bleibt man hängen.
static func _walk_box(key: String) -> AABB:
	if not _walk_boxes.has(key):
		var part: Dictionary = FindsModels.parts[key]
		var full: AABB = part["aabb"]
		var size: Vector3 = full.size * FindsChunks.SOLID[key]
		var box := AABB(full.get_center() - size * 0.5, size)
		for v: Vector3 in part.get("pos", PackedVector3Array()):
			if v.y - full.position.y < B.FOOT_HEIGHT:
				box = box.expand(v)
		_walk_boxes[key] = box
	return _walk_boxes[key]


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
	var w: TwoWheeler = riding.call("_make_wheeler", two[0], t, m.get("color", two[1]), two[2] if two.size() > 2 else "")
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
		masts.press(car, delta)
	run_over.tick(car if car != null and is_instance_valid(car) else null, delta)
	_watch_loose(car)
	masts.tick(delta)
	detour.tick()
	_walk_t -= delta
	if _walk_t <= 0.0:
		_walk_t = B.WALK_TICK
		_moving_blocks()


func _before_car(car: RigidBody3D, delta: float) -> void:
	var v := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	var speed := v.length()
	if speed < 0.15:
		return
	var size: Vector3 = car.get("size")
	var dir := v / speed
	var at := car.global_position
	# halbe Ausdehnung des Wagens in Fahrtrichtung und quer dazu (er kann auch rutschen)
	var part_x := absf(dir.dot(car.global_transform.basis.x))
	var part_z := absf(dir.dot(car.global_transform.basis.z))
	var along := part_z * size.z * 0.5 + part_x * size.x * 0.5
	var across := part_z * size.x * 0.5 + part_x * size.z * 0.5
	_loosen(at, dir, along + maxf(B.LOOSE_NEAR, speed * B.LOOSE_LEAD), along + B.LOOSE_NEAR, across + B.LOOSE_SIDE)
	masts.before_car(car, at, dir, speed, along, across, delta)


## Räder und Gerümpel, die das Auto gleich trifft, werden Körper.
func _loosen(at: Vector3, dir: Vector3, ahead: float, back: float, side: float) -> void:
	if chunks != null and loose.size() < B.LOOSE_MAX:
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
	if w.mounted or loose.size() >= B.LOOSE_MAX * 2:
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
	if car != null and is_instance_valid(car):
		# Ein Rad unter oder am Auto bleibt Körper, bis der Wagen weg ist: Als festes Rad spränge er davon in die Luft oder hinge fest
		for n in get_tree().get_nodes_in_group("fallen_bikes"):
			var f := n as FallenBike
			if f != null and not f.parked and f.global_position.distance_to(car.global_position) < 3.5:
				f.age = minf(f.age, RidersBalance.BIKE_MAX_AGE - 1.0)
				f.rest_time = 0.0
	for i in range(loose.size() - 1, -1, -1):
		var e: Dictionary = loose[i]
		var raw: Variant = e["bike"]
		if not is_instance_valid(raw):
			loose.remove_at(i)
			continue
		var b: FallenBike = raw
		if not b.parked:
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


func mend(i: int) -> void:
	masts.mend(i)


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
	var tables: Array = []
	if props != null:
		for e: Dictionary in props.get("front_entries"):           # Tische, Stühle und Kisten vor den Lokalen, solange sie Bild sind
			if e["body"] == null and not e.has("gone") and me.distance_squared_to((e["xf"] as Transform3D).origin) < B.WALK_FRONT * B.WALK_FRONT:
				tables.append(WalkBlocks.from_box(e["xf"], PhysProps._meshes[e["kind"]]["aabb"], Vector3(0.9, 1, 0.9)))
	if front_blocks != null:
		front_blocks.collect(get_tree(), me, B.WALK_FRONT, tables, list)
	else:
		list.append_array(tables)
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
	for r: Dictionary in masts.ridges():
		if me.distance_squared_to(r["a"]) < far:
			list.append(PackedFloat32Array([r["a"].x, r["a"].z, r["b"].x, r["b"].z, 0.15]))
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
			return (e["body"] as Node3D).global_transform * (e["box"] as AABB).get_center()
	for g: String in ["physprops", "twowheelers"]:
		for n in get_tree().get_nodes_in_group(g):
			var holder: Node = (n as FallenBike).two if n is FallenBike else n
			if holder != null and (holder.get_meta("home", Vector3.INF) as Vector3).distance_to(home) < 0.1:
				return (n as Node3D).global_position
	return Vector3.INF

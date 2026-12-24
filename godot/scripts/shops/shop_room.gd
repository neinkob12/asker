class_name ShopRoom
extends Node3D
## Ein Laden, dessen Raum wirklich im Haus steht (Auftrag 62, Teil B, docs/laeden.md). Dieser Knoten liegt in der Raummitte, seine Achsen
## sind die Raumkoordinaten (`RoomPlan`). Er lebt immer, der Raum selbst nur in der Nähe des Spielers und solange der Laden offen ist (wer
## wann dran ist, entscheidet `ShopSystem._tick_house`):
##   leer      Stopfen in der Öffnung, die Ladenfront zeigt ihre gemalte Auslage (`inner`)
##   Rohbau    ein Thread baut Möbel und Wände (`Rooms.build`), das Bild läuft weiter
##   Blick     Netze, Licht und Türblätter stehen, man sieht hinein; Leute und Körper fehlen noch, der Stopfen steckt
##   Einzug    je Bild ein Schritt: Körper, Verkäufer, Regale, Kunden (erst, wenn der Spieler nah ist)
##   fertig    Stopfen weg, Tür geht vor jedem auf, der hinein oder hinaus will
## Was im Raum geschieht (Kunden, Diebstahl, Kauf), machen dieselben Klassen wie in den alten Räumen; `ShopSystem` merkt, wann der Spieler
## über die Schwelle tritt.

enum Step { EMPTY, RAW, MESH, DOOR, VIEW, BODY, CLERK_BODY, CLERK, SHELVES, LIFE, READY }

var system: Node
var game: Node
var place: ShopPlace
var plan: Dictionary = {}
var step := Step.EMPTY
var root: Node3D = null                   # der Innenraum
var life: Node3D = null                   # darin alles, was nur in der Nähe da ist: Körper, Verkäufer, Regale, Kunden
var info: Dictionary = {}
var grid: ShopGrid = null
var customers: ShopCustomers = null
var theft: ShopTheft = null
var door_open := 0.0                       # 0 zu bis 1 offen
var visitors: Array = []                   # [{ped, state, t, spot}]: Passanten, die gerade hineingehen
var visits := 0                            # wie viele schon drin waren (Prüfskript)
var build_ms := 0.0                        # der längste Schritt im Hauptthread (Prüfskript)
var _body_stage := 0
var step_ms := {}                          # je Schritt (Prüfskript)
var _task := -1
var _made: Dictionary = {}                 # Ergebnis des Threads: {"root", "info", "solids"}
var _plug: StaticBody3D
var _door_sound: AudioStreamPlayer3D
var _leaves: Array = []                    # Türblätter: [Knoten, Richtung, Schiebetür?]
var _lamps: Array = []
var _hand_light := false
var _t := 0.0
var _visit_in := 5.0
var _rng := RandomNumberGenerator.new()
var _inv := Transform3D.IDENTITY


func setup(sys: Node, g: Node, p: ShopPlace, room_plan: Dictionary) -> void:
	system = sys
	game = g
	place = p
	plan = room_plan
	name = "Raum_%s" % p.shop_id
	transform = RoomPlan.xf(plan)
	_inv = transform.affine_inverse()
	_rng.seed = hash(p.shop_id + "|besuch")
	_door_sound = AudioStreamPlayer3D.new()
	_door_sound.stream = load("res://assets/audio/home/door_0.wav")
	_door_sound.volume_db = -8.0
	_door_sound.bus = "Effects" if AudioServer.get_bus_index("Effects") != -1 else "Master"
	_door_sound.max_distance = 14.0
	_door_sound.position = RoomPlan.door(plan, 0.2) + Vector3(0, 1.2, 0)
	add_child(_door_sound)
	_plug = StaticBody3D.new()
	_plug.name = "Stopfen"
	for part: PackedVector2Array in Geometry2D.decompose_polygon_in_convex(plan["outer2"]):
		var cs := CollisionShape3D.new()
		cs.shape = RoomBatch.shape_of(RoomShell._slab(part, -1.0, float(plan["h"]) + RoomPlan.BODY_TOP))
		_plug.add_child(cs)
	add_child(_plug)
	place.counter_pos = transform * Vector3(0.0, 1.0, 0.0)
	set_process(false)


func is_up() -> bool:
	return step == Step.READY


## Kann man schon hineinschauen (und die gemalte Auslage weicht)?
func is_shown() -> bool:
	return step >= Step.VIEW


func to_room(p: Vector3) -> Vector3:
	return _inv * p


## Punkt auf der Türlinie, `out` Meter weiter draußen als die Innenseite der Vorderwand.
func door_at(out := 0.0) -> Vector3:
	return transform * RoomPlan.door(plan, out)


## Steht dieser Weltpunkt im Raum (ohne Türlaibung)? `slack` verschiebt die Grenze an der Tür nach draußen.
func holds(p: Vector3, slack := 0.0) -> bool:
	var q := to_room(p)
	if q.y <= -1.0 or q.y >= float(plan["h"]) or q.z >= float(plan["d"]) * 0.5 + slack:
		return false
	if q.z > float(plan["d"]) * 0.5 - 0.02:                      # in der Laibung und davor
		return q.x > float(plan["front"][0]) - 0.1 and q.x < float(plan["front"][1]) + 0.1
	return RoomPlan.contains(plan, q.x, q.z, 0.1)


# ------------------------------------------------------------------------------------------------ Aufbau

## Ein Schritt je Bild. Gibt true zurück, solange noch etwas zu tun ist. Ohne `full` ist nach dem Blick hinein Schluss.
func advance(full := true) -> bool:
	if step == Step.READY or (step == Step.VIEW and not full):
		return false
	var t0 := Time.get_ticks_usec()
	var was: String = Step.keys()[step]
	match step:
		Step.EMPTY:
			_task = PoolWait.add(_make, "Laden %s" % place.shop_id)
			step = Step.RAW
		Step.RAW:
			if not WorkerThreadPool.is_task_completed(_task):
				return true
			PoolWait.done(_task)
			_task = -1
			root = _made["root"]
			info = _made["info"]
			info["door_x"] = plan["door_x"]
			step = Step.MESH
		Step.MESH:
			root.name = "Innenraum"
			add_child(root)
			_find_lamps(root)
			_tick_lamps()
			step = Step.DOOR
		Step.DOOR:
			_make_door()
			step = Step.VIEW
		Step.VIEW:
			life = Node3D.new()
			life.name = "Leben"
			root.add_child(life)
			step = Step.BODY
		Step.BODY:
			_mount_bodies()
			_plug.process_mode = Node.PROCESS_MODE_DISABLED      # vor den Leuten: Er drückte sie sonst durch die Rückwand
			grid = ShopGrid.new(float(info["w"]), float(info["d"]), transform)
			grid.outline = plan["poly2"]
			step = Step.CLERK_BODY
			_body_stage = 0
		Step.CLERK_BODY:
			PersonModel.prepare((system.call("clerk_outfit", place) as Dictionary)["look"], _body_stage)      # der Körper in drei Stufen, je Bild eine
			_body_stage += 1
			if _body_stage == 3:
				step = Step.CLERK
		Step.CLERK:
			system.call("make_clerk", place, life, info)
			step = Step.SHELVES
		Step.SHELVES:
			system.call("make_shelves", place, life, info)
			step = Step.LIFE
		Step.LIFE:
			var made: Array = system.call("make_life", place, life, info, grid)
			customers = made[0]
			theft = made[1]
			_visit_in = _rng.randf_range(ShopBalance.VISITOR_EVERY.x, ShopBalance.VISITOR_EVERY.y) * 0.5
			step = Step.READY
			set_process(true)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	build_ms = maxf(build_ms, ms)
	step_ms[was] = maxf(float(step_ms.get(was, 0.0)), ms)
	return step != Step.READY


## Alles sofort (Spielstand im Laden, Startparameter, Prüfskripte).
func build_now() -> void:
	while step != Step.READY:
		if step == Step.RAW:
			PoolWait.done(_task)
			_task = -1
			root = _made["root"]
			info = _made["info"]
			info["door_x"] = plan["door_x"]
			step = Step.MESH
		else:
			advance()


## Auf das Schloss der Raumbauer warten, vom Hauptthread aus, ohne sich festzufahren (wie `PoolWait`).
static func lock_builder() -> void:
	while not RoomKit.lock.try_lock():
		RenderingServer.force_sync()
		OS.delay_usec(200)


## Läuft im Thread: Der Raum entsteht außerhalb der Szene.
func _make() -> void:
	RoomKit.lock.lock()
	RoomKit.plan_thread = OS.get_thread_caller_id()
	RoomKit.plan = plan
	RoomKit.solids = []
	var node := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(place.shop_id) + int(plan.get("salt", 0))      # die Einrichtung, die am besten passt (tools/plan_shops.py)
	var accent := Color(String(place.kind_def["sign"]["bg"]))
	var made := Rooms.build(ShopKinds.interior(place.data, place.kind_def), node, place.title, rng, accent)
	_made = {"root": node, "info": made, "solids": RoomKit.solids}
	RoomKit.solids = []
	RoomKit.plan = {}
	RoomKit.plan_thread = -1
	RoomKit.lock.unlock()


func _mount_bodies() -> void:
	var body := RoomKit.body_of(_made["solids"])
	body.name = "Fest"
	life.add_child(body)


## Zurück zum bloßen Blick hinein: Leute, Regale und Körper gehen, Möbel und Licht bleiben.
func settle_down() -> void:
	if step <= Step.VIEW:
		return
	_end_life()
	if life != null:
		life.queue_free()
	life = null
	step = Step.VIEW


func _end_life() -> void:
	set_process(false)
	_end_yield()
	for v: Dictionary in visitors.duplicate():
		_release(v)
	visitors.clear()
	_inside_peds.clear()
	grid = null
	customers = null
	theft = null
	place.clerk = null
	door_open = 0.0
	for l: Array in _leaves:
		(l[0] as Node3D).position.x = float(l[4])
		(l[0] as Node3D).rotation.y = 0.0
	_plug.process_mode = Node.PROCESS_MODE_INHERIT


func free_room() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return                          # noch im Rohbau: `ShopSystem` fragt im nächsten Bild wieder
		PoolWait.done(_task)
		_task = -1
		root = _made["root"]
	_end_life()
	_made = {}
	if root != null:
		if root.is_inside_tree():
			root.queue_free()
		else:
			root.free()
	root = null
	life = null
	info = {}
	_leaves.clear()
	_lamps.clear()
	step = Step.EMPTY


func _exit_tree() -> void:
	if _task >= 0:
		PoolWait.done(_task)
		_task = -1
		if _made.has("root"):
			(_made["root"] as Node).free()


# ------------------------------------------------------------------------------------------------ Tür

## Ein Blatt mit Scheibe je Meter Breite: schmale Türen schlagen nach innen auf, breite schieben sich zur Seite hinter das Fenster.
func _make_door() -> void:
	var w := float(plan["door_w"])
	var n := 2 if w > 1.4 else 1
	var lw := w / float(n)
	var h := float(plan["head"]) - 0.02
	var col := Color(String(plan["frame"]))
	var z := RoomPlan.wall + 0.12
	for i in n:
		var pivot := Node3D.new()
		pivot.name = "Tuer_%d" % i
		var left := i == 0
		pivot.position = RoomPlan.door(plan, z) + Vector3(-w * 0.5 if left else w * 0.5, 0.0, 0.0)
		root.add_child(pivot)
		var s := 1.0 if left else -1.0
		var mid := s * lw * 0.5
		var b := RoomBatch.new()
		b.box(Vector3(lw, 0.22, 0.05), Vector3(mid, 0.13, 0.0), col, 0.0, false)
		b.box(Vector3(lw, 0.1, 0.05), Vector3(mid, h - 0.05, 0.0), col, 0.0, false)
		for e: float in [0.045, lw - 0.045]:
			b.box(Vector3(0.09, h, 0.05), Vector3(s * e, h * 0.5, 0.0), col, 0.0, false)
		for side: float in [-0.055, 0.055]:
			b.box(Vector3(0.03, 0.5, 0.03), Vector3(s * (lw - 0.13), 1.05, side), Color(0.73, 0.74, 0.75), 0.0, false)
		var mesh := b.commit(pivot)
		if mesh != null:
			mesh.layers = 1 | RoomKit.LAYER          # steht halb im Freien: Sonne und Lampen
		RoomKit.glass(pivot, Vector3(lw - 0.18, h - 0.32, 0.02), Vector3(mid, 0.24 + (h - 0.32) * 0.5, 0.0), false)
		_leaves.append([pivot, s, n == 2, lw, pivot.position.x])


func _tick_door(delta: float) -> void:
	var want := 0.0
	for p in _callers():
		var q := to_room(p)
		var dx := absf(q.x - float(plan["door_x"]))
		var dz := q.z - float(plan["d"]) * 0.5 - RoomPlan.wall
		if dx < float(plan["door_w"]) * 0.5 + 0.7 and absf(dz) < ShopBalance.DOOR_OPEN_AT and q.y > -1.0 and q.y < 2.0:
			want = 1.0
			break
	var before := door_open
	door_open = move_toward(door_open, want, ShopBalance.DOOR_SPEED * delta)
	if before == 0.0 and door_open > 0.0:
		_door_sound.play()
	if before == door_open:
		return
	var k := smoothstep(0.0, 1.0, door_open)
	for l: Array in _leaves:
		var node: Node3D = l[0]
		if l[2]:
			node.position.x = float(l[4]) - float(l[1]) * (float(l[3]) - 0.08) * k
		else:
			node.rotation.y = float(l[1]) * k * deg_to_rad(88.0)


## Wer die Tür aufmacht: der Spieler, Verkäufer und Kunden, Passanten mit diesem Ziel und Beamte.
func _callers() -> Array:
	var out: Array = [game.player.global_position]
	if place.clerk != null and is_instance_valid(place.clerk):
		out.append((place.clerk as Node3D).global_position)
	for rec: Dictionary in (customers.customers if customers != null else []):
		if is_instance_valid(rec["ped"]) and (rec["ped"] as Pedestrian).state == Pedestrian.State.ORDER:
			out.append((rec["ped"] as Node3D).global_position)
	for n: Variant in _near:                       # bis zum nächsten Umsehen kann jemand gelöscht sein
		if not is_instance_valid(n):
			continue
		var p := n as Pedestrian
		if p.role != "civil" or p.state in [Pedestrian.State.ORDER, Pedestrian.State.FLEE]:
			out.append(p.global_position)
	return out


# ------------------------------------------------------------------------------------------------ Vortritt an der Tür

var _soft := {}                             # instance_id -> Pedestrian: steht mit dem Spieler in der Tür, hält ihn nicht auf


## Will der Spieler gerade durch die Tür (oder steht er darin)?
func player_at_door() -> bool:
	return game.player_mode() == "" and _in_doorway(game.player.global_position, ShopBalance.DOOR_YIELD_AT)


func _in_doorway(p: Vector3, out: float) -> bool:
	var q := to_room(p)
	var z := q.z - float(plan["d"]) * 0.5
	return absf(q.x - float(plan["door_x"])) < float(plan["door_w"]) * 0.5 + 0.6 and z > -1.2 and z < out and q.y > -1.0 and q.y < 2.0


## Zwei passen nicht durch eine Ladentür. Wer dem Spieler dort im Weg ist, macht Platz: Wer noch nicht in der Tür steht, wartet
## (`_tick_visitor`), wer davor herumsteht, geht zur Seite, und wer schon darin ist, schiebt ihn nicht gegen die Hauswand.
func _tick_yield() -> void:
	var now := {}
	if player_at_door():
		var list: Array = _near.duplicate()
		for rec: Dictionary in (customers.customers if customers != null else []):
			list.append(rec["ped"])
		for n: Variant in list:
			if not is_instance_valid(n) or not n is Pedestrian:
				continue
			var p := n as Pedestrian
			if p.role != "civil" or p.dead or not _in_doorway(p.global_position, 1.8) \
					or not p.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE, Pedestrian.State.STAND, Pedestrian.State.ORDER, Pedestrian.State.FLEE]:
				continue
			now[p.get_instance_id()] = p
			if not holds(p.global_position, 0.4) and _free(p):
				_step_aside(p)
	for id: int in now:
		if not _soft.has(id):
			(game.player as CollisionObject3D).add_collision_exception_with(now[id])
	var before := _soft
	_soft = now
	_harden(before)


func _end_yield() -> void:
	var before := _soft
	_soft = {}
	_harden(before)


## Wer nicht mehr in der Tür steht, ist wieder fest, außer die Tür nebenan braucht ihn noch weich.
func _harden(before: Dictionary) -> void:
	for id: int in before:
		if _soft.has(id) or not is_instance_valid(before[id]) or game == null or not is_instance_valid(game.player):
			continue
		if not (system.get("rooms") as Dictionary).values().any(func(q: ShopRoom) -> bool: return q._soft.has(id)):
			(game.player as CollisionObject3D).remove_collision_exception_with(before[id])


## Ein Passant, der vor der Tür herumsteht: zwei Schritte neben den Eingang, danach geht er seiner Wege.
func _step_aside(p: Pedestrian) -> void:
	var side := signf(to_room(p.global_position).x - to_room(game.player.global_position).x)
	if side == 0.0:
		side = 1.0
	var at := transform * (RoomPlan.door(plan, 1.6) + Vector3(side * (float(plan["door_w"]) * 0.5 + 1.3), 0.0, 0.0))
	p.set_meta("keep_live", true)
	visitors.append({"ped": p, "state": "aside", "t": 3.0, "own": true})
	p.walk_path(PackedVector3Array([NavPoints.closest(get_world_3d().navigation_map, at)]), 1.6)


# ------------------------------------------------------------------------------------------------ Takt

var _near: Array = []                       # Figuren der Straße im Umkreis (alle 0,25 s neu)
var _inside_peds := {}                      # instance_id -> true: Figuren, die gerade im Raum stehen (Licht)


func _process(delta: float) -> void:
	if step != Step.READY or game == null or game.player == null:
		return
	_tick_door(delta)
	_tick_yield()
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	_near.clear()
	for p in get_tree().get_nodes_in_group("pedestrians"):
		if p is Pedestrian and (p as Pedestrian).global_position.distance_squared_to(global_position) < 400.0:
			_near.append(p)
	_tick_figures()
	_tick_lamps()
	_tick_visitors(0.25)


func _find_lamps(n: Node) -> void:
	for l in n.find_children("*", "OmniLight3D", true, false):
		_lamps.append(l)
	_lamps.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool: return a.omni_range > b.omni_range)
	for i in range(1, _lamps.size()):          # von weitem genügt die mit der größten Reichweite
		var l: OmniLight3D = _lamps[i]
		l.distance_fade_enabled = true
		l.distance_fade_begin = ShopBalance.HOUSE_LAMP_NEAR
		l.distance_fade_length = 5.0


func _tick_lamps() -> void:
	var f: float = system.call("_lamp_factor")
	f *= lerpf(ShopBalance.HOUSE_LIGHT_NIGHT, 1.0, float(system.call("_daylight")))
	var here: bool = system.call("current_shop") == place
	for l: OmniLight3D in _lamps:
		var e := float(l.get_meta("base", l.light_energy)) * f
		if absf(e - l.light_energy) > 0.01:
			l.light_energy = e
	if here != _hand_light:
		_hand_light = here
		for l: OmniLight3D in _lamps:
			l.light_cull_mask = RoomKit.LAYER | (2 if here else 0)       # Ebene 2: die Hände des Spielers


## Figuren im Raum bekommen das Licht des Raums statt der Sonne, draußen ist es umgekehrt.
func _tick_figures() -> void:
	var list: Array = _near.duplicate()
	if place.clerk != null and is_instance_valid(place.clerk):
		list.append(place.clerk)
	for rec: Dictionary in (customers.customers if customers != null else []):
		if is_instance_valid(rec["ped"]):
			list.append(rec["ped"])
	for p: Pedestrian in list:
		var inside := holds(p.global_position, RoomPlan.wall)
		var id := p.get_instance_id()
		if inside != _inside_peds.has(id):
			light_figure(p, inside)
			if inside:
				_inside_peds[id] = true
			else:
				_inside_peds.erase(id)


static func light_figure(p: Node, inside: bool) -> void:
	for v: VisualInstance3D in p.find_children("*", "VisualInstance3D", true, false):
		if inside and v.layers & 1:
			v.layers = (v.layers & ~1) | RoomKit.LAYER
		elif not inside and v.layers & RoomKit.LAYER:
			v.layers = (v.layers & ~RoomKit.LAYER) | 1


# ------------------------------------------------------------------------------------------------ Passanten gehen hinein

func _tick_visitors(delta: float) -> void:
	for v: Dictionary in visitors.duplicate():
		_tick_visitor(v, delta)
	# Wer im Raum steht und nicht (mehr) weiß, wohin (nach einer Flucht, aufgestanden), geht hinaus
	for p: Pedestrian in _near:
		if p.role == "civil" and p.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE] and holds(p.global_position) and _visit_of(p).is_empty():
			var rec := {"ped": p, "state": "out", "t": 20.0, "own": not p.has_meta("keep_live")}
			p.set_meta("keep_live", true)
			visitors.append(rec)
			_send_out(rec)
	_visit_in -= delta
	if _visit_in > 0.0:
		return
	_visit_in = _rng.randf_range(ShopBalance.VISITOR_EVERY.x, ShopBalance.VISITOR_EVERY.y)
	if visitors.size() >= ShopBalance.VISITOR_MAX or not place.is_open() or customers == null or customers.fled_total > 0:
		return
	var best: Pedestrian = null
	var best_d := ShopBalance.VISITOR_RANGE
	for p: Pedestrian in _near:
		var d := p.global_position.distance_to(door_at(1.5))
		if d < best_d and _free(p) and not holds(p.global_position):
			best_d = d
			best = p
	if best != null:
		invite(best)


## Gehört die Figur gerade niemandem (Besitzregel, docs/zusammenspiel.md)?
func _free(p: Pedestrian) -> bool:
	if p.role != "civil" or p.dead or p.detail >= 2 or p.is_protected() or not p.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE]:
		return false
	for m in ["crew", "feel", "interactable", "keep_live"]:
		if p.has_meta(m):
			return false
	for g in ["customers", "clerks", "life_people"]:
		if p.is_in_group(g):
			return false
	return not (String(p.name).begins_with("Fahrgast") or String(p.name).begins_with("Wart"))


func invite(p: Pedestrian) -> void:
	p.set_meta("keep_live", true)
	visitors.append({"ped": p, "state": "come", "t": 25.0, "own": true})
	p.go_to(NavPoints.closest(get_world_3d().navigation_map, door_at(ShopBalance.HOUSE_OUT + 0.4)))


func _visit_of(p: Pedestrian) -> Dictionary:
	for v: Dictionary in visitors:
		if v["ped"] == p:
			return v
	return {}


func _tick_visitor(v: Dictionary, delta: float) -> void:
	var p: Pedestrian = v["ped"] if is_instance_valid(v["ped"]) else null
	if p == null or p.dead or not p.state in [Pedestrian.State.ORDER, Pedestrian.State.STAND, Pedestrian.State.PAUSE, Pedestrian.State.WANDER]:
		_release(v)                              # geschlagen, geflohen, erschreckt: Das regelt die Figur selbst
		return
	v["t"] = float(v["t"]) - delta
	var late := float(v["t"]) <= 0.0
	if v["state"] in ["in", "out"] and p.state == Pedestrian.State.ORDER and not late and player_at_door() and not _in_doorway(p.global_position, 1.0) \
			and holds(p.global_position) == (v["state"] == "out"):
		p.stand_still(false)                     # der Spieler zuerst
		v["then"] = v["state"]
		v["state"] = "wait"
		v["t"] = ShopBalance.DOOR_YIELD_MAX
		return
	match String(v["state"]):
		"wait":
			if late or not player_at_door():
				if v["then"] == "out":
					_send_out(v)
				else:
					v["state"] = "come"
					v["t"] = 8.0
		"aside":
			if late or p.state != Pedestrian.State.ORDER:
				_release(v)
		"come":
			if player_at_door() and not late:
				pass                                 # er geht dem Spieler nicht vor die Füße
			elif ShopCustomers._flat(p.global_position, door_at(ShopBalance.HOUSE_OUT)) < 1.6:
				var spots: Array = customers._free_spots(float(info["w"]), float(info["d"])) if (info.get("spots", []) as Array).is_empty() else info["spots"]
				spots = spots.filter(func(q: Dictionary) -> bool: return customers._spot_ok(q["pos"], float(info["w"]), float(info["d"])))
				if spots.is_empty():
					_release(v)
					return
				var s: Dictionary = spots[_rng.randi() % spots.size()]
				v["state"] = "in"
				v["t"] = 14.0
				v["yaw"] = float(s.get("yaw", PI)) + rotation.y
				var pts := PackedVector3Array([door_at(0.7), door_at(-0.8)])
				var up := transform.origin.y + 0.05
				pts.append_array(grid.path(get_world_3d().direct_space_state, RoomPlan.door(plan, -0.8), s["pos"], up))
				p.walk_path(pts, 1.2)
			elif late:
				_release(v)
		"in":
			if p.state == Pedestrian.State.STAND or late:
				v["state"] = "look"
				v["t"] = _rng.randf_range(ShopBalance.VISITOR_STAY.x, ShopBalance.VISITOR_STAY.y)
				if holds(p.global_position):
					visits += 1
				p.look_yaw = float(v["yaw"])
				p.stand_still(false)
				p.begin_act("look")
				p.act_time = 1.0e9
		"look":
			if late or not place.is_open():
				_send_out(v)
		"out":
			if not holds(p.global_position, 0.6):
				_release(v)
			elif late or p.state != Pedestrian.State.ORDER:
				_send_out(v)


func _send_out(v: Dictionary) -> void:
	var p: Pedestrian = v["ped"]
	v["state"] = "out"
	v["t"] = 12.0
	var pts := grid.path(get_world_3d().direct_space_state, to_room(p.global_position), RoomPlan.door(plan, -0.8), transform.origin.y + 0.05)
	pts.append(door_at(ShopBalance.HOUSE_OUT))
	p.walk_path(pts, 1.25)


func _release(v: Dictionary) -> void:
	visitors.erase(v)
	if not is_instance_valid(v["ped"]):
		return
	var p: Pedestrian = v["ped"]
	if bool(v["own"]):
		p.remove_meta("keep_live")
	if not p.dead and p.state in [Pedestrian.State.ORDER, Pedestrian.State.STAND]:
		p.stand_still(false)
		p.act_time = 0.2                        # gleich geht er seiner Wege

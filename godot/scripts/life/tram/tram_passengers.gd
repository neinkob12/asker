extends Node
## Fahrgäste an der Haltestelle (Auftrag 54, Feinschliff): Wartende stehen auf den Bahnsteigen, bei offenen Türen steigen Leute aus
## und gehen über die Rampen weg, Wartende gehen zur nächsten Tür und steigen ein. Beschreibung: docs/bahn.md, Stellwerte in
## `tram_balance.gd` (`PAX_*`). Das System liest nur die Bahn (`tram.sim`, `tram.rails`) und hängt am Zustand der Türen; die Figuren
## sind ganz normale `Pedestrian` (Navigation, Ausweichen, Treffer, Panik).
##
## Eine Person durchläuft: `wait` (steht, Handy oder Blick zum Gleis) → `board` (geht zur Tür, steigt ein, ist weg) oder, wenn die
## Türen schon schließen, `back` (zurück zum Platz) · `alight` (aus der Tür zum Ausgang) → `stray` (läuft als Passant herum, wird
## entfernt, sobald sie außer Sicht oder weit weg ist) · `walk_in` (Nachschub über die Rampe) · `evade` (weicht dem Spieler aus) ·
## `flee` (Schuss, Bedrohung) · `down` (gefallen, bewusstlos, tot; verschwindet, sobald die Figur woanders neu erscheint).
## Niemand steht näher als `PAX_AXIS_MIN` an der Gleisachse. Startangabe `--passengers=0` schaltet alles ab.

const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
const B = preload("res://scripts/life/tram/tram_balance.gd")

var tram: Node
var game: Node
var enabled := false
var recs: Array = []                    # je Figur ein Dictionary (siehe `_add`)
var places: Array = []                  # Bahnsteige (Auftrag 56): {track, stop}; zuerst der Haupthalt jedes Gleises (Index = Gleis), dann die übrigen
var spots: Array = []                   # je Bahnsteig: Array von {"pos": Vector3, "look": float}
var sides: Array = []                   # je Bahnsteig: Seite des Bahnsteigs (+1, −1; 0 = keiner)
var exits: Array = []                   # je Bahnsteig: zwei Punkte hinter den Bahnsteigenden (Rampen)
var exit_s: Array = []                  # je Bahnsteig: Strecke (s) dieser beiden Punkte
var stats := {"spawned": 0, "alighted": 0, "boarded": 0, "late": 0, "fled": 0, "freed": 0, "unblocked": 0, "teleported": 0}

var _rng := RandomNumberGenerator.new()
var _polys: Array = []                  # Bahnsteigflächen als PackedVector2Array (x, z)
var _target: Array = []
var _reroll := 0.0
var _refill := 0.0
var _handled := {}                      # Zug-Kennung -> Nummer des Halts (Aus- und Einsteigen schon angestoßen)
var _next_seed := 0
var _inited := false
var _tick_count := 0
var _cleanup_t := 0.0


func setup(t: Node) -> void:
	tram = t
	game = t.game
	_rng.seed = B.SEED + 77
	Events.on("weapon_fired", _on_shot)
	Events.on("tram_hit", _on_tram_hit)
	FigureReserve.register(game, "fahrgast", self, 4, 31000)


func _exit_tree() -> void:
	Events.off("weapon_fired", _on_shot)
	Events.off("tram_hit", _on_tram_hit)


# ------------------------------------------------------------------------------------------------ Dienste

## Alle Figuren, die gerade zum Bahnsteig gehören.
func count() -> int:
	_purge()
	return recs.size()


## Wartende (stehen oder sind auf dem Weg zu ihrem Platz) auf einem Gleis (-1 = alle).
func waiting_count(track := -1) -> int:
	_purge()
	var n := 0
	for rec in recs:
		if (track < 0 or int(rec["track"]) == track) and String(rec["mode"]) in ["wait", "back", "evade", "walk_in"]:
			n += 1
	return n


func count_mode(mode: String) -> int:
	_purge()
	var n := 0
	for rec in recs:
		if String(rec["mode"]) == mode:
			n += 1
	return n


## Der Zug hat gewendet: sein nächster Halt zählt wieder.
func forget(train_id: int) -> void:
	_handled.erase(train_id)


# ------------------------------------------------------------------------------------------------ Aufbau

## Wartet, bis Welt, Navigation und Physik bereit sind, und baut dann Bahnsteigflächen, Warteplätze und Ausgänge.
func _try_init() -> void:
	if game == null or game.peds == null or game.peds.region == null or game.world == null:
		return
	if tram.sim == null or tram.rails.is_empty():
		return
	var placement: Dictionary = game.world.placement
	if not placement.has("stops"):
		_inited = true
		return
	for p in placement["stops"]["platforms"]:
		var arr := PackedVector2Array()
		var n: int = p.size() / 2
		for k in n:
			arr.append(Vector2(float(p[k * 2]), -float(p[k * 2 + 1])))     # Kartenkoordinaten: z = −y
		_polys.append(arr)
	var space: PhysicsDirectSpaceState3D = tram.get_world_3d().direct_space_state
	for i in tram.rails.size():
		places.append({"track": i, "stop": tram.rails[i].main_stop})
	for i in tram.rails.size():
		for k in tram.rails[i].stops.size():
			if k != tram.rails[i].main_stop:
				places.append({"track": i, "stop": k})
	for i in places.size():
		var rail = _rail(i)
		var halt: Dictionary = rail.stops[int(places[i]["stop"])]
		var plat := Vector2(float(halt["a"]), float(halt["b"]))
		var mid: float = (plat.x + plat.y) * 0.5
		var pt: Vector3 = rail.pos_at(mid)
		var d: Vector3 = rail.dir_at(mid)
		var nrm := Vector3(-d.z, 0.0, d.x)
		var side := 0
		for sg in [1, -1]:
			if _in_platform(pt + nrm * float(sg) * 3.0, 0.0):
				side = sg
		sides.append(side)
		spots.append([])
		exits.append([])
		exit_s.append([])
		_target.append(0)
		if side == 0:
			continue
		var s: float = plat.x + 1.5
		while s <= plat.y - 1.5:
			var a: Vector3 = rail.pos_at(s)
			var da: Vector3 = rail.dir_at(s)
			var na := Vector3(-da.z, 0.0, da.x) * float(side)
			for lat in B.PAX_WAIT_LAT:
				var q: Vector3 = a + na * float(lat)
				if not _in_platform(q, 0.35):
					continue
				var y := _ground_y(space, q)
				var place := Vector3(q.x, y + 0.02, q.z)
				if _blocked(space, place):
					continue
				spots[i].append({"pos": place, "look": atan2(-na.x, -na.z) + PI, "s": s, "lat": float(lat)})
				break
			s += B.PAX_SPOT_STEP
		for end_s in [plat.x - 7.0, plat.y + 7.0]:
			var e: Vector3 = rail.pos_at(clampf(end_s, 0.0, rail.length))
			var de: Vector3 = rail.dir_at(clampf(end_s, 0.0, rail.length))
			var ne := Vector3(-de.z, 0.0, de.x) * float(side)
			var ep := e + ne * 3.0
			exits[i].append(Vector3(ep.x, _ground_y(space, ep) + 0.02, ep.z))
			exit_s[i].append(clampf(end_s, 0.0, rail.length))
	_roll_targets()
	for i in places.size():
		if not _open(i):
			continue
		for k in int(_target[i]):
			_add_waiting(i, -1.0)
	_inited = true
	enabled = true


func _rail(place: int):
	return tram.rails[int(places[place]["track"])]


## Bahnsteig, an dem ein Zug gerade hält (Index in `places`), sonst −1.
func _place_of(trn) -> int:
	for i in places.size():
		if int(places[i]["track"]) == trn.track and int(places[i]["stop"]) == trn.next_stop:
			return i
	return -1


## Stehen hier gerade Leute? Bahnsteige weit weg vom Spieler bleiben leer (bei nur einem Halt je Gleis immer offen).
func _open(place: int) -> bool:
	if int(sides[place]) == 0:
		return false
	if places.size() <= tram.rails.size():
		return true
	var halt: Dictionary = _rail(place).stops[int(places[place]["stop"])]
	var c: Vector3 = _rail(place).pos_at((float(halt["a"]) + float(halt["b"])) * 0.5)
	return _xz(c, game.player_pos()) < B.PAX_PLACE_RANGE


func _in_platform(p: Vector3, margin: float) -> bool:
	var offs := [Vector2.ZERO]
	if margin > 0.0:
		offs = [Vector2.ZERO, Vector2(margin, 0), Vector2(-margin, 0), Vector2(0, margin), Vector2(0, -margin)]
	for o in offs:
		var inside := false
		for poly in _polys:
			if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z) + (o as Vector2), poly):
				inside = true
				break
		if not inside:
			return false
	return true


func _ground_y(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	# Von 1,5 m über dem Bahnsteig, nicht von 3 m: Wartehäuschen haben ihr Dach auf 2,8 m, und ein Warteplatz auf dem Dach ist nicht
	# zu erreichen (der Fahrgast lief ohne Ende dagegen an; Fund des Zufallslaufs, Auftrag 55 qa)
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.5, 0), p + Vector3(0, -2.0, 0), 1)
	var hit := space.intersect_ray(q)
	return float(hit["position"].y) if not hit.is_empty() else p.y


## Steht etwas Festes (Bank, Wartehäuschen, Mast) auf dem Platz? Gemessen mit der Größe einer Person (Kapsel), nicht mit einer Kugel
## in Brusthöhe: Plätze hart neben einem Mast oder einer Wand des Wartehäuschens gehen sonst durch und sind nicht zu erreichen
## (die Person bleibt eine Handbreit davor stehen; Fund des Zufallslaufs, Auftrag 55).
func _blocked(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var sh := CapsuleShape3D.new()
	sh.radius = B.PAX_SPOT_RADIUS
	sh.height = B.PAX_SPOT_HEIGHT
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, B.PAX_SPOT_HEIGHT * 0.5 + 0.1, 0))
	q.collision_mask = 1
	return not space.intersect_shape(q, 1).is_empty()


func _roll_targets() -> void:
	var h: float = GameState.hour
	for i in _target.size():
		var lo := 0
		var hi := 2
		for row in B.PAX_WAIT_BY_HOUR:
			if h >= float(row[0]) and h < float(row[1]):
				lo = int(row[2])
				hi = int(row[3])
				break
		_target[i] = _rng.randi_range(lo, hi)


# ------------------------------------------------------------------------------------------------ Figuren anlegen

## Fertig aus dem Vorrat (Auftrag 56, `tempo`); wer gerade noch sichtbar im Wagen saß (`seed_value`), wird mit demselben Aussehen gebaut.
func _make(pos: Vector3, yaw: float, seed_value := -1) -> Pedestrian:
	var ped: Pedestrian
	if seed_value >= 0:
		ped = Pedestrian.new()
		add_child(ped)
		ped.setup(seed_value, {}, "civil")
		ped.global_position = pos
	else:
		ped = FigureReserve.civilian(game, "fahrgast", self, 31000 + _next_seed, pos)
	ped.name = "Fahrgast%d" % _next_seed
	ped.set_meta("seed", int(ped.rng.seed))
	_next_seed += 1
	ped.rotation.y = yaw
	ped.look_yaw = yaw
	ped.stand_yaw = yaw
	stats["spawned"] += 1
	return ped


func _add(ped: Pedestrian, track: int, mode: String) -> Dictionary:
	var rec := {"ped": ped, "track": track, "mode": mode, "t": 0.0, "spot": ped.global_position, "goal": ped.global_position,
		"train": -1, "door": 0, "phone": _rng.randf() < B.PAX_PHONE_SHARE, "fled": false,
		"win": 0.0, "last": ped.global_position, "stuck": 0.0, "tries": 0, "lost": 0.0}
	recs.append(rec)
	return rec


## Ein freier Warteplatz auf dem Gleis (nicht zu nah an anderen Wartenden), sonst null.
func _free_spot(track: int) -> Variant:
	var free: Array = []
	for sp in spots[track]:
		var ok := true
		for rec in recs:
			if int(rec["track"]) == track and String(rec["mode"]) in ["wait", "back", "evade", "walk_in", "board"]:
				if (rec["spot"] as Vector3).distance_to(sp["pos"]) < B.PAX_SPOT_GAP:
					ok = false
					break
		if ok:
			free.append(sp)
	if free.is_empty():
		return null
	return free[_rng.randi_range(0, free.size() - 1)]


## Wartender direkt am Platz (`from` < 0) oder über die Rampe (Nachschub).
func _add_waiting(track: int, from: float) -> bool:
	var sp: Variant = _free_spot(track)
	if sp == null or recs.size() >= B.PAX_MAX - B.PAX_ALIGHT_RESERVE:
		return false
	if from < 0.0:
		var ped := _make(sp["pos"], sp["look"])
		var rec := _add(ped, track, "wait")
		_begin_wait(rec)
		return true
	var ei := _rng.randi_range(0, 1)
	var ex: Vector3 = exits[track][ei]
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.is_position_in_frustum(ex + Vector3(0, 1, 0)) and cam.global_position.distance_to(ex) < B.PAX_NO_POP_DIST:
		return false
	var ped2 := _make(ex, 0.0)
	var rec2 := _add(ped2, track, "walk_in")
	rec2["spot"] = sp["pos"]
	rec2["look"] = sp["look"]
	rec2["goal"] = sp["pos"]
	var route := _lane(track, float(exit_s[track][ei]), float(sp["s"]), 2.9)
	route.append(sp["pos"])
	_walk(ped2, route)
	return true


func _begin_wait(rec: Dictionary) -> void:
	var ped: Pedestrian = rec["ped"]
	rec["mode"] = "wait"
	rec["t"] = 0.0
	rec["stuck"] = 0.0
	rec["tries"] = 0
	rec["lost"] = 0.0
	var rail = _rail(int(rec["track"]))
	var pr: Vector3 = rail.project(ped.global_position, 30.0)
	var axis_pt: Vector3 = rail.pos_at(pr.x)
	var yaw := ped.yaw_to(axis_pt)
	ped.look_yaw = yaw
	ped.stand_yaw = yaw
	ped.begin_act("phone" if rec["phone"] else "look")


# ------------------------------------------------------------------------------------------------ Takt

var _late: Array = []        # [Ort, Gleis]: Aussteigende, je Schritt einer (drei in einem Bild waren als Ruck zu sehen, Auftrag 67)


func _physics_process(delta: float) -> void:
	if not _inited:
		_tick_count += 1
		if _tick_count > 20 and _tick_count % 10 == 0:
			_try_init()
		return
	if not enabled or tram.sim == null:
		return
	if not _late.is_empty():
		var e: Array = _late.pop_front()
		_send_off(_make(e[0], 0.0), e[1])
	_reroll += delta
	if _reroll >= B.PAX_REROLL:
		_reroll = 0.0
		_roll_targets()
	_cleanup_t += delta
	if _cleanup_t > 5.0:
		_cleanup_t = 0.0
		var alive := {}
		for trn in tram.sim.trains:
			alive[trn.id] = true
		for id in _handled.keys():
			if not alive.has(id):
				_handled.erase(id)
	_watch_trains()
	_purge()
	for rec in recs.duplicate():
		_tick(rec, delta)
	_refill += delta
	if _refill >= B.PAX_REFILL_EVERY:
		_refill = 0.0
		for i in sides.size():
			if _open(i) and waiting_count(i) < int(_target[i]) and recs.size() < B.PAX_MAX - B.PAX_ALIGHT_RESERVE:
				_add_waiting(i, 1.0)
				break


func _purge() -> void:
	for rec in recs.duplicate():
		var ped = rec["ped"]
		if not is_instance_valid(ped):
			recs.erase(rec)


func _train(id: int) -> Variant:
	for trn in tram.sim.trains:
		if trn.id == id:
			return trn
	return null


## Weg längs des Bahnsteigs von Strecke `s0` nach `s1` in `lat` m Abstand zur Gleisachse (ohne Navigationsnetz: die Bahnsteige
## liegen nicht darin). Punkte alle 3 m.
func _lane(track: int, s0: float, s1: float, lat: float) -> PackedVector3Array:
	var rail = _rail(track)
	var out := PackedVector3Array()
	var n := maxi(1, int(absf(s1 - s0) / 3.0))
	for k in range(1, n + 1):
		var sk: float = clampf(lerpf(s0, s1, float(k) / float(n)), 0.0, rail.length)
		var a: Vector3 = rail.pos_at(sk)
		var d: Vector3 = rail.dir_at(sk)
		out.append(a + Vector3(-d.z, 0.0, d.x) * float(sides[track]) * lat)
	return out


func _walk(ped: Pedestrian, points: PackedVector3Array, speed := 0.0) -> void:
	ped.walk_path(points, speed if speed > 0.0 else B.PAX_WALK_SPEED)


func _door_point(track: int, trn, k: int, lat: float) -> Vector3:
	var rail = _rail(track)
	var s: float = clampf(trn.s - float(B.PAX_DOOR_S[k]), 0.0, rail.length)
	var a: Vector3 = rail.pos_at(s)
	var d: Vector3 = rail.dir_at(s)
	var p: Vector3 = a + Vector3(-d.z, 0.0, d.x) * float(sides[track]) * lat
	var space: PhysicsDirectSpaceState3D = tram.get_world_3d().direct_space_state
	return Vector3(p.x, _ground_y(space, p) + 0.02, p.z)


## Stehen die Türen eines Zuges am Bahnsteig auf, steigen Leute aus und Wartende gehen zur Tür.
func _watch_trains() -> void:
	for trn in tram.sim.trains:
		if trn.state != "dwell" or trn.doors < 0.5 or int(_handled.get(trn.id, -1)) == trn.next_stop:
			continue
		_handled[trn.id] = trn.next_stop
		var place := _place_of(trn)
		if place < 0 or not _open(place):
			continue
		_alight(trn, place)
		_board(trn, place)


## Fahrgäste an Bord des Wagens, zu dem Tür `di` gehört (transit_riders.gd), oder null. Je Wagen gibt es gleich viele Türen.
func _riders_at(trn, di: int) -> Node3D:
	var view = tram.views.get(trn.id)
	if view == null or view.wagons.is_empty():
		return null
	var per: int = view.wagons[0].door_count()
	var w: int = int(di / float(per))
	return view.wagons[w].riders if w < view.wagons.size() else null


func _door_in_wagon(trn, di: int) -> int:
	var view = tram.views.get(trn.id)
	return di % int(view.wagons[0].door_count()) if view != null else 0


func _alight(trn, track: int) -> void:
	var n := _rng.randi_range(int(B.PAX_ALIGHT[0]), int(B.PAX_ALIGHT[1]))
	var doors: Array = range(B.PAX_DOOR_S.size())
	for k in n:
		if recs.size() >= B.PAX_MAX or doors.is_empty():
			break
		var di: int = doors.pop_at(_rng.randi_range(0, doors.size() - 1))
		var pos := _door_point(track, trn, di, B.PAX_DOOR_LAT)
		var busy := false
		for rec in recs:
			var p2 = rec["ped"]
			if is_instance_valid(p2) and (p2 as Node3D).global_position.distance_to(pos) < 0.9:
				busy = true
		if busy:
			continue
		# In der Nähe kommt jemand sichtbar von seinem Platz zur Tür, sonst steht die Person gleich davor
		var riders := _riders_at(trn, di)
		if riders != null and riders.alight(_door_in_wagon(trn, di), sides[track], _stepped_out.bind(track)):
			stats["alighted"] += 1
			continue
		_late.append([pos, track])
		stats["alighted"] += 1


func _stepped_out(seed_value: int, _door: int, pos: Vector3, track: int) -> void:
	if not is_inside_tree() or recs.size() >= B.PAX_MAX:
		return
	_send_off(_make(pos + Vector3(0, 0.03, 0), 0.0, seed_value), track)


## Ausgestiegen: am Bahnsteig entlang zum näheren Ausgang.
func _send_off(ped: Pedestrian, track: int) -> void:
	var pos := ped.global_position
	var ei := 0
	if (exits[track][1] as Vector3).distance_to(pos) < (exits[track][0] as Vector3).distance_to(pos) + _rng.randf_range(-12.0, 12.0):
		ei = 1
	var ex: Vector3 = exits[track][ei]
	var route := _lane(track, _rail(track).project(pos, 30.0).x, float(exit_s[track][ei]), 2.7)
	route.append(ex)
	var rec2 := _add(ped, track, "alight")
	rec2["goal"] = ex
	_walk(ped, route)


func _board(trn, track: int) -> void:
	var pool: Array = []
	for rec in recs:
		if int(rec["track"]) == track and String(rec["mode"]) == "wait":
			pool.append(rec)
	var n := mini(_rng.randi_range(int(B.PAX_BOARD[0]), int(B.PAX_BOARD[1])), pool.size())
	for k in n:
		var rec: Dictionary = pool.pop_at(_rng.randi_range(0, pool.size() - 1))
		var ped: Pedestrian = rec["ped"]
		var best := 0
		var best_d := INF
		for di in B.PAX_DOOR_S.size():
			var dp := _door_point(track, trn, di, B.PAX_DOOR_LAT)
			var dd := Vector2(dp.x - ped.global_position.x, dp.z - ped.global_position.z).length()
			if dd < best_d:
				best_d = dd
				best = di
		rec["goal"] = _door_point(track, trn, best, B.PAX_DOOR_LAT)
		rec["train"] = trn.id
		rec["door"] = best
		rec["mode"] = "board"
		rec["t"] = 0.0
		_walk(ped, PackedVector3Array([rec["goal"]]))


# ------------------------------------------------------------------------------------------------ eine Person

func _xz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _visible(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(p) < 90.0 and cam.is_position_in_frustum(p + Vector3(0, 1.0, 0))


func _remove(rec: Dictionary, free_ped := true) -> void:
	var ped = rec["ped"]
	if free_ped and is_instance_valid(ped):
		(ped as Node).queue_free()
		stats["freed"] += 1
	recs.erase(rec)


func _tick(rec: Dictionary, delta: float) -> void:
	var ped = rec["ped"]
	if not is_instance_valid(ped):
		recs.erase(rec)
		return
	var me: Pedestrian = ped
	rec["t"] = float(rec["t"]) + delta
	var st: int = me.state
	var pos := me.global_position
	var player: Vector3 = game.player_pos()
	# Treffer, Bedrohung, Flucht: raus aus dem Ablauf
	var down: bool = me.dead or me.knocked_out or st in [Pedestrian.State.RAGDOLL, Pedestrian.State.GETUP, Pedestrian.State.KO, Pedestrian.State.STAGGER, Pedestrian.State.DEAD]
	var mode := String(rec["mode"])
	if mode == "down":
		if not down and st in [Pedestrian.State.PAUSE, Pedestrian.State.WANDER, Pedestrian.State.STAND]:
			_remove(rec)        # an anderer Stelle neu erschienen (Pedestrian._fade_and_respawn): hier nicht mehr gebraucht
		return
	if down:
		rec["mode"] = "down"
		return
	if mode != "flee" and st in [Pedestrian.State.FLEE, Pedestrian.State.THREAT, Pedestrian.State.FIGHT, Pedestrian.State.AIM]:
		rec["mode"] = "flee"
		rec["t"] = 0.0
		if not bool(rec["fled"]):
			rec["fled"] = true
			stats["fled"] += 1
		return
	if _watch_progress(rec, me, pos, delta):
		return
	match mode:
		"wait":
			if not _open(int(rec["track"])):
				_remove(rec)                # Bahnsteig weit weg (nur bei mehreren Halten)
				return
			_tick_wait(rec, me, pos, player)
		"back", "walk_in":
			var spot: Vector3 = rec["spot"]
			var arrived := _xz(pos, spot) < 0.7 or (float(rec["t"]) > 2.0 and st != Pedestrian.State.ORDER)
			if arrived:
				if _xz(pos, spot) > 1.5:
					_walk(me, PackedVector3Array([spot]))
					rec["t"] = 0.0
				else:
					_begin_wait(rec)
			elif float(rec["t"]) > 60.0:
				_teleport_to_spot(rec, me)
		"evade":
			if _xz(pos, rec["goal"]) < 0.5 or (float(rec["t"]) > 1.5 and st != Pedestrian.State.ORDER):
				_begin_wait(rec)
		"board":
			_tick_board(rec, me, pos)
		"alight":
			if _xz(pos, rec["goal"]) < 2.0 or (float(rec["t"]) > 3.0 and st != Pedestrian.State.ORDER) or float(rec["t"]) > 60.0:
				rec["mode"] = "stray"
				rec["t"] = 0.0
				me.state = Pedestrian.State.PAUSE
				me.pause_time = _rng.randf_range(1.0, 3.0)
		"stray", "flee":
			var far := pos.distance_to(player) > B.PAX_FREE_DIST
			if float(rec["t"]) > B.PAX_STRAY_MIN and (far or not _visible(pos)):
				_remove(rec)


## Kommt jemand auf dem Weg nicht voran (läuft gegen einen Mast oder die Wand des Wartehäuschens), endet sein Auftrag nach 30 s von
## selbst und wurde bisher sofort neu gegeben: eine Schleife ohne Ende, die Person stand für immer im Zustand ORDER (Fund des
## Zufallslaufs, Auftrag 55). Jetzt misst jede Person ihren Fortschritt: Sekundenfenster mit weniger als `PAX_STUCK_MOVE` Metern zählen,
## nach `PAX_STUCK_TIME` Sekunden gilt sie als festgefahren (`_unblock`), und wer insgesamt länger als `PAX_LOST_MAX` auf dem Weg ist, wird
## ebenso aufgelöst. Gibt true zurück, wenn die Person in diesem Takt umgesetzt wurde.
func _watch_progress(rec: Dictionary, me: Pedestrian, pos: Vector3, delta: float) -> bool:
	var mode := String(rec["mode"])
	if not (mode in ["walk_in", "back", "evade", "alight", "board"]):
		rec["win"] = 0.0
		rec["stuck"] = 0.0
		rec["last"] = pos
		return false
	rec["lost"] = float(rec["lost"]) + delta
	rec["win"] = float(rec["win"]) + delta
	if float(rec["win"]) >= 1.0:
		var moved := _xz(pos, rec["last"])
		rec["win"] = 0.0
		rec["last"] = pos
		if me.state == Pedestrian.State.ORDER and moved < B.PAX_STUCK_MOVE:
			rec["stuck"] = float(rec["stuck"]) + 1.0
		else:
			rec["stuck"] = 0.0
	if float(rec["stuck"]) >= B.PAX_STUCK_TIME or float(rec["lost"]) > B.PAX_LOST_MAX:
		_unblock(rec, me, pos)
		return true
	return false


## Festgefahren: erst einen geraden Weg zum Platz versuchen, dann (oder bei zu langer Irrfahrt) an den Platz setzen. Aussteigende
## gehen einfach als Passanten weiter, Einsteigende geben auf und gehen zurück.
func _unblock(rec: Dictionary, me: Pedestrian, pos: Vector3) -> void:
	stats["unblocked"] += 1
	rec["stuck"] = 0.0
	rec["win"] = 0.0
	rec["last"] = pos
	rec["tries"] = int(rec["tries"]) + 1
	var too_long: bool = float(rec["lost"]) > B.PAX_LOST_MAX
	match String(rec["mode"]):
		"alight":
			rec["mode"] = "stray"
			rec["t"] = 0.0
			me.state = Pedestrian.State.PAUSE
			me.pause_time = _rng.randf_range(1.0, 3.0)
		"board":
			rec["mode"] = "back"
			rec["t"] = 0.0
			_walk(me, PackedVector3Array([rec["spot"]]), 1.4)
		_:
			if int(rec["tries"]) <= 1 and not too_long:
				rec["t"] = 0.0
				_walk(me, PackedVector3Array([rec["spot"]]), 1.4)
			else:
				_teleport_to_spot(rec, me)


## An den (freien) Warteplatz setzen und dort warten lassen.
func _teleport_to_spot(rec: Dictionary, me: Pedestrian) -> void:
	stats["teleported"] += 1
	me.global_position = rec["spot"]
	me.velocity = Vector3.ZERO
	_begin_wait(rec)


func _tick_wait(rec: Dictionary, me: Pedestrian, pos: Vector3, player: Vector3) -> void:
	var track := int(rec["track"])
	# weicht dem Spieler aus (zur Seite, nicht näher ans Gleis)
	if _xz(pos, player) < B.PAX_PLAYER_GAP and absf(pos.y - player.y) < 2.0:
		var away := Vector3(pos.x - player.x, 0.0, pos.z - player.z)
		if away.length() < 0.05:
			away = Vector3(1, 0, 0)
		var tgt := pos + away.normalized() * 1.1
		var rail = _rail(track)
		var pr: Vector3 = rail.project(tgt, 30.0)
		if _in_platform(tgt, 0.3) and absf(pr.y) >= B.PAX_WAIT_LAT[0] - 0.4:
			var space: PhysicsDirectSpaceState3D = tram.get_world_3d().direct_space_state
			var place := Vector3(tgt.x, _ground_y(space, tgt) + 0.02, tgt.z)
			if not _blocked(space, place):
				rec["spot"] = place
				rec["goal"] = place
				rec["mode"] = "evade"
				rec["t"] = 0.0
				_walk(me, PackedVector3Array([place]), 1.5)
				return
	# Hat die Figur ihren Zeitvertreib beendet und will weg, wird sie zurückgeholt
	if me.state != Pedestrian.State.STAND:
		if _xz(pos, rec["spot"]) > 0.9:
			rec["mode"] = "back"
			rec["t"] = 0.0
			_walk(me, PackedVector3Array([rec["spot"]]), 1.4)
		else:
			_begin_wait(rec)


func _tick_board(rec: Dictionary, me: Pedestrian, pos: Vector3) -> void:
	var trn = _train(int(rec["train"]))
	var closing: bool = trn == null or trn.state != "dwell" or trn.dwell_t > trn.dwell - B.DOOR_CLOSE_LEAD + B.PAX_LATE
	if closing:
		stats["late"] += 1
		rec["mode"] = "back"
		rec["t"] = 0.0
		_walk(me, PackedVector3Array([rec["spot"]]), 1.4)
		return
	var dist := _xz(pos, rec["goal"])
	# Die Navigation endet am nächsten Punkt des Netzes, oft ein, zwei Meter vor der Tür: auch das gilt als angekommen.
	var at_nav_end: bool = me.state != Pedestrian.State.ORDER and float(rec["t"]) > 0.5 and dist < B.PAX_BOARD_NAV
	if dist < B.PAX_BOARD_REACH or at_nav_end:
		stats["boarded"] += 1
		var riders := _riders_at(trn, int(rec["door"]))
		if riders != null and trn.doors > 0.8:
			riders.board(int(me.get_meta("seed", 31000)), me.global_position, _door_in_wagon(trn, int(rec["door"])))   # geht drinnen weiter
		_remove(rec)
		return
	if me.state != Pedestrian.State.ORDER and float(rec["t"]) > 0.5:
		_walk(me, PackedVector3Array([rec["goal"]]))       # zwischendurch stehen geblieben oder losgewandert: weiter zur Tür
	if float(rec["t"]) > 20.0:
		rec["mode"] = "back"
		rec["t"] = 0.0
		_walk(me, PackedVector3Array([rec["spot"]]), 1.4)


## Schuss in der Nähe: wer wartet, rennt weg (die Panik der Überfälle erfasst sie meist schon; hier gilt es auch ohne dieses System).
func _on_shot(d: Dictionary) -> void:
	if not enabled:
		return
	var from: Vector3 = d.get("pos", Vector3.ZERO)
	for rec in recs.duplicate():
		var ped = rec["ped"]
		if is_instance_valid(ped) and (ped as Node3D).global_position.distance_to(from) < B.PAX_PANIC_RADIUS:
			(ped as Pedestrian).panic(from)


## Die Bahn hat jemanden erfasst (Auftrag 55): Wartende am Bahnsteig erschrecken und laufen weg (wie nach einem Schuss).
func _on_tram_hit(d: Dictionary) -> void:
	if not enabled:
		return
	var from: Vector3 = d.get("pos", Vector3.ZERO)
	if not d.has("pos") and d.get("target") is Node3D:
		from = (d["target"] as Node3D).global_position
	for rec in recs.duplicate():
		var ped = rec["ped"]
		if is_instance_valid(ped) and ped != d.get("target") and (ped as Node3D).global_position.distance_to(from) < B.PAX_PANIC_RADIUS:
			(ped as Pedestrian).panic(from)
	stats["scared_by_hit"] = int(stats.get("scared_by_hit", 0)) + 1

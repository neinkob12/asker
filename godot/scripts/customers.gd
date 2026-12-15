class_name CustomerManager
extends Node3D
## Kunden: warten an festen Spots (Daten in `SpotsData`), schauen sich um oder aufs Handy; je nach Tageszeit kommen mehr.
## Feste Kundenfiguren (Kennung 0…N) mit Vertrauen im Spielzustand: Stammkunden kommen öfter und zahlen mehr.

signal trade_started(session: TradeSession, ped: Pedestrian)

var spots: Array = []                 # {name, pos: Vector3, ped: Pedestrian|null}
var active: Array[Pedestrian] = []
var visits: Dictionary = {}           # Kennung -> Besuche
var spawn_timer := 4.0
var tick_timer := 0.0
var nav_map: RID
var enabled := true
var player: Node3D


func setup(map: RID, spot_positions: Array) -> void:
	nav_map = map
	spots.clear()
	for s in spot_positions:
		spots.append({"name": s["name"], "pos": s["pos"], "ped": null})


func reset() -> void:
	for p in active:
		if is_instance_valid(p):
			p.queue_free()
	active.clear()
	for s in spots:
		s["ped"] = null
	spawn_timer = 3.0


func max_active() -> int:
	return int(Balance.CUSTOMER_MAX_BY_PHASE[GameState.phase()])


func _free_spots() -> Array:
	var out := []
	for i in spots.size():
		if spots[i]["ped"] == null:
			out.append(i)
	return out


func _pick_identity() -> int:
	var in_use := {}
	for p in active:
		if is_instance_valid(p):
			in_use[int(p.get_meta("cid"))] = true
	var weights := []
	var total := 0.0
	for i in Balance.CUSTOMER_IDENTITIES:
		var w := 0.0
		if not in_use.has(i):
			w = 1.0 + maxf(float(GameState.trust_of(i)), 0.0) * Balance.TRUST_SPAWN_WEIGHT
		weights.append(w)
		total += w
	if total <= 0.0:
		return -1
	var r := GameState.rng.randf() * total
	for i in weights.size():
		r -= weights[i]
		if r <= 0.0 and weights[i] > 0.0:
			return i
	return 0


## Eine neue Kundenfigur. `at_spot`: steht sofort am Spot (Spielstart), sonst läuft sie von weiter weg her.
func spawn_customer(at_spot := false) -> Pedestrian:
	var free := _free_spots()
	if free.is_empty():
		return null
	var cid := _pick_identity()
	if cid < 0:
		return null
	var si: int = free[GameState.rng.randi() % free.size()]
	var spot: Dictionary = spots[si]
	var pos: Vector3 = spot["pos"]
	var start := pos
	if not at_spot:
		start = _far_point(pos, 14.0, 40.0)
	var ped := Pedestrian.new()
	ped.name = "Kunde%d" % cid
	add_child(ped)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("look:%d:%d" % [GameState.world_seed, cid])
	ped.setup(hash("kunde:%d" % cid) & 0x7fffffff, {}, "customer")
	ped.global_position = start
	ped.add_to_group("customers")
	ped.set_meta("cid", cid)
	ped.set_meta("spot", si)
	ped.set_meta("wait", GameState.rng.randf_range(Balance.CUSTOMER_WAIT_MIN, Balance.CUSTOMER_WAIT_MAX))
	ped.provoked.connect(func(_p: Vector3) -> void: _on_provoked(ped))
	ped.retired.connect(func() -> void: _release(ped))
	spot["ped"] = ped
	active.append(ped)
	if at_spot:
		ped.stand_still(rng.randf() < 0.5)
		ped.look_yaw = rng.randf() * TAU
		ped.model.rotation.y = ped.look_yaw
	else:
		ped.go_to(pos, Pedestrian.WALK_SPEED * 1.1)
		ped.arrived.connect(func() -> void: ped.stand_still(rng.randf() < 0.6), CONNECT_ONE_SHOT)
	return ped


func _far_point(around: Vector3, dmin: float, dmax: float) -> Vector3:
	for i in 14:
		var p := NavigationServer3D.map_get_random_point(nav_map, 1, true)
		var d := Vector2(p.x - around.x, p.z - around.z).length()
		if d < dmin or d > dmax:
			continue
		if player != null and Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() < 18.0:
			continue
		return p
	return NavigationServer3D.map_get_closest_point(nav_map, around + Vector3(dmin, 0, 0))


func _on_provoked(ped: Pedestrian) -> void:
	if is_instance_valid(ped) and ped.has_meta("cid"):
		GameState.add_trust(int(ped.get_meta("cid")), -3)


func _release(ped: Pedestrian) -> void:
	var si: int = int(ped.get_meta("spot", -1))
	if si >= 0 and si < spots.size() and spots[si]["ped"] == ped:
		spots[si]["ped"] = null
	active.erase(ped)


## Kunde geht weg und ist danach nicht mehr ansprechbar.
func leave(ped: Pedestrian) -> void:
	if not is_instance_valid(ped) or ped.has_meta("leaving"):
		return
	ped.set_meta("leaving", true)
	ped.remove_from_group("customers")
	var si: int = int(ped.get_meta("spot", -1))
	if si >= 0 and si < spots.size() and spots[si]["ped"] == ped:
		spots[si]["ped"] = null
	ped.watch_player = false
	ped.phone_mode = false
	ped.go_to(_far_point(ped.global_position, 40.0, 90.0), Pedestrian.WALK_SPEED * 1.2)
	ped.arrived.connect(func() -> void:
		active.erase(ped)
		ped.queue_free(), CONNECT_ONE_SHOT)
	ped.set_meta("ttl", 60.0)


func start_trade(ped: Pedestrian) -> TradeSession:
	var cid := int(ped.get_meta("cid"))
	var visit: int = int(visits.get(cid, 0))
	visits[cid] = visit + 1
	var c := TradeSession.make_customer(cid, visit, GameState.street_price())
	var s := TradeSession.new(c, GameState.street_price())
	ped.watch_player = true
	ped.gawk_left = 9999.0
	ped.phone_mode = false
	return s


## Nach dem Handel: Übergabe, dann geht der Kunde; ohne Einigung geht er verärgert, ohne Entscheidung bleibt er.
func finish_trade(session: TradeSession, ped: Pedestrian, hands: Hands = null) -> void:
	if ped == null or not is_instance_valid(ped):
		return
	if session != null and session.sold:
		ped.play_action(&"Interact")
		if hands != null:
			hands.start_handover(1.5, true)
		await get_tree().create_timer(1.7).timeout
		if is_instance_valid(ped):
			leave(ped)
	elif session != null and session.finished:
		leave(ped)
	else:
		ped.watch_player = false
		ped.stand_still(false)


func _physics_process(delta: float) -> void:
	if not enabled or spots.is_empty():
		return
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = float(Balance.CUSTOMER_SPAWN_BY_PHASE[GameState.phase()]) * GameState.rng.randf_range(0.8, 1.2)
		if active.size() < max_active():
			spawn_customer(false)
	tick_timer -= delta
	if tick_timer > 0.0:
		return
	tick_timer = 0.5
	for ped in active.duplicate():
		if not is_instance_valid(ped):
			active.erase(ped)
			continue
		if ped.has_meta("leaving"):
			var ttl: float = float(ped.get_meta("ttl", 60.0)) - 0.5
			ped.set_meta("ttl", ttl)
			if ttl <= 0.0:
				active.erase(ped)
				ped.queue_free()
			continue
		if ped.state == Pedestrian.State.STAND and not ped.watch_player:
			var w: float = float(ped.get_meta("wait")) - 0.5
			ped.set_meta("wait", w)
			if w <= 0.0:
				leave(ped)
		elif ped.state in [Pedestrian.State.FLEE, Pedestrian.State.WANDER, Pedestrian.State.PAUSE]:
			# geflohen oder verscheucht: kein Kunde mehr am Spot
			ped.remove_from_group("customers")
			ped.set_meta("leaving", true)
			ped.set_meta("ttl", 25.0)
			var si: int = int(ped.get_meta("spot", -1))
			if si >= 0 and si < spots.size() and spots[si]["ped"] == ped:
				spots[si]["ped"] = null

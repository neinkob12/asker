class_name CustomerManager
extends Node3D
## Kunden: warten an festen Spots (Daten in `SpotsData`), schauen sich um oder aufs Handy; je nach Tageszeit kommen mehr.
## Feste Kundenfiguren (Kennung 0…N) mit Vertrauen im Spielzustand: Stammkunden kommen öfter und zahlen mehr.


var spots: Array = []                 # {name, pos: Vector3, ped: Pedestrian|null}
var active: Array[Pedestrian] = []
var visits: Dictionary = {}           # Kennung -> Besuche
var spawn_timer := 4.0
var tick_timer := 0.0
var nav_map: RID
var enabled := true
var player: Node3D
var market: DealMarket                # Auftrag 56: Preise und Nachfrage je Ecke (setzt das System `deal`, sonst gilt der Straßenpreis)
var where_fn := Callable()            # liefert den Ort des Spielers (im Laden: die Ladentür)
var order_fn := Callable()            # Kennung einer Bestellung -> {sort, grams, price, punctual, late} oder {} (System `deal`)
const NEAR := 150.0                   # Kunden kommen nur an Ecken in dieser Nähe des Spielers …
const FAR := 230.0                    # … und verschwinden, wenn er weiter weg ist


func setup(map: RID, spot_positions: Array) -> void:
	nav_map = map
	spots.clear()
	for s in spot_positions:
		spots.append({"name": s["name"], "pos": s["pos"], "ped": null, "corner": Corners.at(s["pos"])})


## Weitere Verkaufsstellen (Auftrag 56: die Ecken der größeren Südstadt).
func add_spot(spot_name: String, pos: Vector3, corner: String) -> void:
	spots.append({"name": spot_name, "pos": pos, "ped": null, "corner": corner})


func player_where() -> Vector3:
	if where_fn.is_valid():
		return where_fn.call()
	return player.global_position if player != null else Vector3.ZERO


func reset() -> void:
	for p in active:
		if is_instance_valid(p):
			p.queue_free()
	active.clear()
	for s in spots:
		s["ped"] = null
	spawn_timer = 3.0


## Laufkundschaft (ohne die Verabredeten vom Handy).
func _walk_ins() -> int:
	var n := 0
	for p in active:
		if is_instance_valid(p) and not p.has_meta("order"):
			n += 1
	return n


func max_active() -> int:
	return int(Balance.CUSTOMER_MAX_BY_PHASE[GameState.phase()])


func _free_spots() -> Array:
	var out := []
	var here := player_where()
	for i in spots.size():
		if spots[i]["ped"] == null and _flat(spots[i]["pos"], here) < NEAR:
			out.append(i)
	return out


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _pick_identity(corner := "") -> int:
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
			# Auftrag 56: Typen haben ihre Tageszeit und ihre Ecken
			var type := Clients.type_of(i)
			w *= float((type["phase"] as Dictionary)[GameState.phase()])
			if corner != "" and not (type["corners"] as Array).has(corner):
				w *= 0.35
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
## `near` (Auftrag 56): nicht irgendein Spot, sondern der freie, der diesem Punkt am nächsten liegt.
func spawn_customer(at_spot := false, near := Vector3.INF) -> Pedestrian:
	var free := _free_spots()
	if free.is_empty():
		return null
	var si: int = free[GameState.rng.randi() % free.size()]
	if near != Vector3.INF:
		for i: int in free:
			if _flat(spots[i]["pos"], near) < _flat(spots[si]["pos"], near):
				si = i
	var spot: Dictionary = spots[si]
	var cid := _pick_identity(String(spot["corner"]))
	if cid < 0:
		return null
	var pos: Vector3 = spot["pos"]
	var ped := _make_ped(cid, pos, at_spot)
	ped.set_meta("spot", si)
	spot["ped"] = ped
	return ped


## Der Kunde einer Bestellung (Auftrag 56) wartet an der abgemachten Stelle, bis `leave` kommt.
func spawn_for_order(order_id: int, cid: int, pos: Vector3, at_spot := true) -> Pedestrian:
	for p in active:
		# steht dieselbe Person gerade irgendwo als Laufkundschaft, geht sie zur Verabredung
		if is_instance_valid(p) and int(p.get_meta("cid", -1)) == cid and not p.has_meta("leaving"):
			leave(p)
	var ped := _make_ped(cid, pos, at_spot)
	ped.set_meta("order", order_id)
	ped.set_meta("wait", 99999.0)
	return ped


func _make_ped(cid: int, pos: Vector3, at_spot: bool) -> Pedestrian:
	var start := pos if at_spot else _far_point(pos, 14.0, 40.0, true)
	var ped := Pedestrian.new()
	ped.name = "Kunde%d" % cid
	add_child(ped)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("look:%d:%d" % [GameState.world_seed, cid])
	ped.setup(Clients.look_seed(cid), {}, "customer")       # Auftrag 56: passt zum Namen und zum Porträt
	ped.global_position = start
	ped.add_to_group("customers")
	ped.set_meta("cid", cid)
	ped.set_meta("wait", GameState.rng.randf_range(Balance.CUSTOMER_WAIT_MIN, Balance.CUSTOMER_WAIT_MAX))
	ped.provoked.connect(func(_p: Vector3) -> void: _on_provoked(ped))
	ped.retired.connect(func() -> void: _release(ped))
	active.append(ped)
	if at_spot:
		ped.stand_still(rng.randf() < 0.5)
		ped.look_yaw = rng.randf() * TAU
		ped.model.rotation.y = ped.look_yaw
	else:
		ped.go_to(pos, Pedestrian.WALK_SPEED * 1.1)
		ped.arrived.connect(func() -> void: ped.stand_still(rng.randf() < 0.6), CONNECT_ONE_SHOT)
	return ped


func _far_point(around: Vector3, dmin: float, dmax: float, connected := false) -> Vector3:
	for i in 14:
		var p := NavPoints.random_point_near(nav_map, around, dmin, dmax)      # Auftrag 56
		var d := Vector2(p.x - around.x, p.z - around.z).length()
		if d < dmin or d > dmax:
			continue
		if player != null and Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() < 18.0:
			continue
		if connected:
			# Auftrag 56: Das Navigationsnetz besteht aus Gehweg-Inseln; losgehen darf nur, wer auch ankommt
			var path := NavigationServer3D.map_get_path(nav_map, p, around, true)
			if path.is_empty() or _flat(path[path.size() - 1], around) > 2.5:
				continue
		return p
	if connected:
		return around
	return NavPoints.closest(nav_map, around + Vector3(dmin, 0, 0))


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
	if ped.has_meta("order") and order_fn.is_valid():
		# Verabredung vom Handy: Sorte, Menge und Preis stehen fest
		var o: Dictionary = order_fn.call(int(ped.get_meta("order")))
		if not o.is_empty():
			var known := TradeSession.make_customer(cid, int(ped.get_meta("order")), GameState.street_price(), String(o["sort"]))
			var meeting := TradeSession.new(known, GameState.street_price())
			meeting.begin_handover(o, bool(o["late"]))
			_listen(ped)
			return meeting
	var visit: int = int(visits.get(cid, 0))
	visits[cid] = visit + 1
	var fair := GameState.street_price()
	var wish := Sorts.BASE
	if market != null:
		# Auftrag 56: Preis der Ecke und eine Wunschsorte, die es schon zu kaufen gab
		var corner := Corners.at(ped.global_position)
		fair = market.fair(corner)
		var dice := RandomNumberGenerator.new()
		dice.seed = hash("wunsch:%d:%d:%d" % [GameState.world_seed, cid, visit])
		wish = Clients.wish(cid, dice, Suppliers.known_sorts())
		var c := TradeSession.make_customer(cid, visit, fair, wish)
		var boosts := {}
		for id in Sorts.ALL:
			boosts[id] = market.boost(corner, String(id))
		TradeSession.apply_boost(c, boosts)
		var ses := TradeSession.new(c, fair)
		_listen(ped)
		return ses
	var plain := TradeSession.make_customer(cid, visit, fair, wish)
	var s := TradeSession.new(plain, fair)
	_listen(ped)
	return s


func _listen(ped: Pedestrian) -> void:
	ped.watch_player = true
	ped.gawk_left = 9999.0
	ped.phone_mode = false


## Nach dem Handel: Übergabe, dann geht der Kunde; ohne Einigung geht er verärgert, ohne Entscheidung bleibt er.
func finish_trade(session: TradeSession, ped: Pedestrian, hands: Hands = null) -> void:
	if ped == null or not is_instance_valid(ped):
		return
	if session != null and session.sold:
		ped.play_action(&"Interact")
		if hands != null:
			hands.start_handover(1.5, true, session.sold_sort)
		await get_tree().create_timer(1.7).timeout
		if is_instance_valid(ped):
			leave(ped)
	elif session != null and session.ripped:
		# Abzieher: rennt mit der Ware weg. Wer ihn erwischt, bekommt sie zurück (System `deal`)
		ped.remove_from_group("customers")
		ped.set_meta("leaving", true)
		ped.set_meta("ttl", 40.0)
		ped.set_meta("loot", {"sort": session.sold_sort, "grams": session.sold_grams})
		ped.panic(player_where())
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
		if _walk_ins() < max_active():
			spawn_customer(false)
	tick_timer -= delta
	if tick_timer > 0.0:
		return
	tick_timer = 0.5
	var here := player_where()
	for ped in active.duplicate():
		if not is_instance_valid(ped):
			active.erase(ped)
			continue
		if _flat(ped.global_position, here) > FAR and not ped.watch_player:
			_release(ped)
			ped.queue_free()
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

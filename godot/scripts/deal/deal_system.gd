extends Node
## Handel (Auftrag 56, Kurzname `deal`): verbindet die reinen Regeln (Markt, Bestellungen, Lieferanten, Aufträge) mit der Welt:
## Ecken und Kunden, Lieferanten als Figuren, Ablagen, Verabredungen, Handy, Lager, Streife. Beschreibung: godot/docs/handel.md.
##
## Öffentliche Teile: `market` (DealMarket), `orders` (DealOrders), `jobs` (DealJobs), `phone` (DealPhone) und die Lager-Schnittstelle
##   register_stash(id, name, pos, capacity) · stash_put(id, sorte, gramm) -> int · stash_take(id, sorte, gramm) -> int ·
##   stash_items(id) -> Dictionary · stash_free(id) -> int · open_stash(id)
## Ereignisse hinein: stash_register {id, name, pos, capacity}, stash_open {id}, phone_open {app},
##   phone_charger {} (es gibt jetzt eine Ladestelle: ab da zählt der Akku), phone_charge {on} (hängt am Kabel), smuggle_carry {on, from, to}
## Ereignisse hinaus: order_new/order_done {id, cid, grams, sort, total, punctual}, supplier_met/supplier_hint {supplier}, goods_bought,
##   drop_ready/drop_taken {id}, debt_settled {cid}, stash_changed {id, sort, grams}, phone_opened/phone_closed

const SECTION := "deal"

var game: Node
var market := DealMarket.new()
var orders := DealOrders.new()
var jobs := DealJobs.new()
var phone: DealPhone
var strip: OrderStrip
var stashes: Dictionary = {}             # Kennung -> {name, x, z, capacity, items}
var suppliers: Dictionary = {}           # Kennung -> Pedestrian (außer Hein)
var sup_pos: Dictionary = {}
var drop_nodes: Dictionary = {}          # Lieferung -> Knoten
var drop_pos: Dictionary = {}
var meet_pos: Dictionary = {}            # "ecke:nummer" -> Vector3
var order_peds: Dictionary = {}          # Bestellung -> Pedestrian
var debtor: Pedestrian
var carrying := false
var has_charger := false                 # ohne Ladestelle in der Welt bleibt der Akku voll
var charging := false
var battery := 100.0
var beat := "chlodwig"
var home_route: Array = []
var waypoint := Vector3.ZERO             # selbst gesetztes Ziel aus dem Handy
var tip := ""                            # Hinweis, der gerade gezeigt wird
var _tip_time := 0.0
var _slow := 0.0
var _smell := 0.0
var _beat_check := 4.0
var _job_check := 0.0
var _last_abs := -1.0
var _map: RID


func setup(g: Node) -> void:
	game = g
	process_mode = Node.PROCESS_MODE_PAUSABLE
	orders.market = market
	_map = game.peds.region.get_world_3d().navigation_map
	_reset()
	for s in Corners.STREET_SPOTS:
		game.customers.add_spot(String(s[1]), _ground(Vector3(float(s[2]), 0.0, float(s[3]))), String(s[0]))
	game.customers.market = market
	game.customers.where_fn = where
	game.customers.order_fn = handover_of
	for id in Suppliers.DEFS:
		var d := Suppliers.def(String(id))
		sup_pos[id] = _ground(Vector3(float(d["x"]), 0.0, float(d["z"])))
	for id in Corners.DROPS:
		drop_pos[id] = _ground(Vector3(float(Corners.DROPS[id]["x"]), 0.0, float(Corners.DROPS[id]["z"])))
	for c in Corners.DEFS:
		var meets: Array = Corners.def(String(c))["meets"]
		for i in meets.size():
			meet_pos["%s:%d" % [c, i]] = _ground(Vector3(float(meets[i][1]), 0.0, float(meets[i][2])))
	home_route = game.patrol.route.duplicate()
	if game.hein != null:
		game.hein.set_meta("supplier", "hein")
	_setup_jobs()
	phone = DealPhone.new()
	phone.name = "Handy"
	phone.sys = self
	add_child(phone)
	strip = OrderStrip.new()
	strip.sys = self
	game.hud.slot_feed.add_child(strip)              # über der Karte, unter den Mitteilungen
	orders.notify.connect(_on_notify)
	GameState.sale_made.connect(func(_t: float, g_: int, p: Vector3) -> void: market.on_sale(Corners.at(p), g_))
	game.menus.trade_finished.connect(_on_trade_finished)
	Events.on("stash_register", func(d: Dictionary) -> void: register_stash(String(d["id"]), String(d["name"]), d["pos"], int(d.get("capacity", 500))))
	Events.on("stash_open", func(d: Dictionary) -> void: open_stash(String(d["id"])))
	Events.on("phone_open", func(d: Dictionary) -> void: phone.open(String(d.get("app", "home"))))
	Events.on("phone_charger", func(_d: Dictionary) -> void: has_charger = true)
	Events.on("phone_charge", func(d: Dictionary) -> void:
		has_charger = true
		charging = bool(d.get("on", true)))
	Events.on("smuggle_carry", _on_carry)
	Events.on("mission_finished", _on_mission_finished)
	Events.on("supplier_met", _on_supplier_met)
	Events.on("cheats_collect", _on_cheats)
	Events.on("game_ready", _on_ready_args)
	GameState.register_section(SECTION, _save, _load, _reset)


# --- Orte ---

func where() -> Vector3:
	var gs: Variant = game.systems.get("game")
	return gs.player_pos() if gs != null else game.player_pos()


func _ground(p: Vector3) -> Vector3:
	p = NavPoints.closest(_map, p)
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p + Vector3(0, -3, 0), 1)
	var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		p.y = (hit["position"] as Vector3).y
	return p


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func order_pos(o: Dictionary) -> Vector3:
	var n: int = (Corners.def(String(o["corner"]))["meets"] as Array).size()
	return meet_pos["%s:%d" % [o["corner"], posmod(int(o["meet"]), n)]]


## Was bei der Übergabe einer Bestellung gilt (fragt `CustomerManager.start_trade`).
func handover_of(id: int) -> Dictionary:
	var o := orders.order(id)
	if o.is_empty() or String(o["status"]) != "agreed":
		return {}
	return {"sort": o["sort"], "grams": o["grams"], "price": o["price"], "punctual": DealOrders.is_punctual(o),
		"late": GameState.abs_hour() > lerpf(float(o["from"]), float(o["until"]), DealBalance.ORDER_LATE_SHARE)}


## Ist der Punkt gerade im Bild (dann nichts vor den Augen auftauchen lassen)?
func _seen(p: Vector3, dist := 70.0) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and flat(cam.global_position, p) < dist and cam.is_position_in_frustum(p + Vector3(0, 1, 0))


# --- Takt ---

func _process(delta: float) -> void:
	if game == null or not game.game_ready:
		return
	var now := GameState.abs_hour()
	var passed := clampf(now - _last_abs, 0.0, 24.0) if _last_abs >= 0.0 else 0.0
	_last_abs = now
	if has_charger:
		var per_hour := DealBalance.BATTERY_CHARGE if charging else -DealBalance.BATTERY_PER_HOUR * (DealBalance.BATTERY_OPEN if phone.is_open() else 1.0)
		battery = clampf(battery + per_hour * passed, 0.0, 100.0)
	if passed > 0.0:
		var r := market.tick(passed)
		if not r.is_empty() and GameState.sales_count >= 3:
			orders.say("n:info", market.rumor_text())
	orders.tick(delta)
	_smell += delta
	if _smell >= 0.5:
		_tick_smell(_smell)
		_smell = 0.0
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.6
		_tick_orders()
		_tick_suppliers()
		_tick_drops()
		_tick_debtor()
		if _marks.has("way") and flat(waypoint, where()) < 9.0:
			_unmark("way")
		strip.refresh()
	_beat_check -= delta
	if _beat_check <= 0.0:
		_beat_check = 5.0
		_tick_beat()
	_job_check -= delta
	if _job_check <= 0.0:
		_job_check = 6.0
		jobs.refresh(where(), orders.debts)
	_tick_tips(delta)


## Wer viel Starkes trägt, fällt Beamten in der Nähe auf.
func _tick_smell(dt: float) -> void:
	if GameState.down or game.patrol == null or not game.patrol.enabled:
		return
	var smell := Sorts.smell_of(GameState.stock) + (400.0 if carrying else 0.0)
	if smell <= DealBalance.SMELL_FREE or game.player_mode() == "car":
		return
	var p := where()
	var reach := DealBalance.SMELL_RANGE * (1.6 if carrying else 1.0)
	if game.patrol.nearest_distance(p) > reach or game.patrol.seen_by_any(p) == null:
		return
	var f := clampf((smell - DealBalance.SMELL_FREE) / (DealBalance.SMELL_FULL - DealBalance.SMELL_FREE), 0.15, 1.0)
	GameState.add_attention(DealBalance.SMELL_GAIN * (1.7 if carrying else 1.0) * f * dt)


## Kunden der Bestellungen hinstellen und wegschicken.
func _tick_orders() -> void:
	var now := GameState.abs_hour()
	var here := where()
	for o in orders.agreed():
		var id := int(o["id"])
		var ped: Variant = order_peds.get(id)
		if ped != null and not is_instance_valid(ped):
			order_peds.erase(id)
			ped = null
		if ped == null and now >= float(o["from"]) - DealBalance.ORDER_SPAWN_LEAD and now < float(o["until"]):
			var p := order_pos(o)
			if flat(p, here) < CustomerManager.NEAR:
				# schaut der Spieler gerade hin, kommt er zu Fuß, statt aufzutauchen
				order_peds[id] = game.customers.spawn_for_order(id, int(o["cid"]), p, not _seen(p) and flat(p, here) > 12.0)
			_marker("order:%d" % id, p, "%s, %d g" % [Clients.name_of(int(o["cid"])), int(o["grams"])], "customer")
	for id in order_peds.keys():
		var o := orders.order(int(id))
		if o.is_empty() or String(o["status"]) != "agreed":
			var ped: Variant = order_peds[id]
			order_peds.erase(id)
			if is_instance_valid(ped) and not (ped as Node).has_meta("leaving") and String(o.get("status", "")) != "done":
				game.customers.leave(ped)
	# Marker aufräumen: zeigen nur auf abgemachte Bestellungen
	for id in _marks.keys():
		if String(id).begins_with("order:"):
			var o := orders.order(int(String(id).substr(6)))
			if o.is_empty() or String(o["status"]) != "agreed":
				_unmark(String(id))


var _marks: Dictionary = {}


func _marker(id: String, target: Variant, label: String, kind: String) -> void:
	if _marks.get(id, "") == label:
		return
	_marks[id] = label
	var d := {"id": "deal:" + id, "label": label, "kind": kind}
	if target is Node3D:
		d["node"] = target
	else:
		d["pos"] = target
	Events.send("marker_add", d)


## Eigenes Ziel (Handy, Karte): Marker mit Lichtsäule, verschwindet beim Ankommen; noch einmal antippen nimmt es weg.
func set_waypoint(p: Vector3, label: String) -> void:
	var same := _marks.has("way") and flat(p, waypoint) < 1.0
	_unmark("way")
	if not same:
		waypoint = p
		_marker("way", p, label, "mission")


func _unmark(id: String) -> void:
	if _marks.has(id):
		_marks.erase(id)
		Events.send("marker_remove", {"id": "deal:" + id})


## Lieferanten stehen da, wenn ihre Zeit ist und der Spieler in der Nähe.
func _tick_suppliers() -> void:
	var here := where()
	for id in Suppliers.DEFS:
		if id == "hein":
			continue
		var p: Vector3 = sup_pos[id]
		var there := Suppliers.is_there(String(id))
		var d := flat(p, here)
		var ped: Variant = suppliers.get(id)
		if ped != null and not is_instance_valid(ped):
			suppliers.erase(id)
			ped = null
		if ped == null:
			if there and d < 130.0 and (d > 45.0 or not _seen(p)):
				suppliers[id] = _spawn_supplier(String(id), p)
		elif (not there and not _seen(p, 60.0)) or d > 200.0:
			(ped as Node).queue_free()
			suppliers.erase(id)
		if Suppliers.is_met(String(id)) or int(Suppliers.state(String(id))["hint"]) > 0:
			_marker("sup:%s" % id, p, String(Suppliers.def(String(id))["name"]), "supplier")
		else:
			_unmark("sup:%s" % id)


func _spawn_supplier(id: String, p: Vector3) -> Pedestrian:
	var d := Suppliers.def(id)
	var ped := Pedestrian.new()
	ped.name = "Lieferant_%s" % id
	game.add_child(ped)
	ped.setup(Suppliers.look_seed(id), {"outfit": "civil"}, "dealer")       # Auftrag 56: vorher sahen alle aus wie Hein
	ped.remove_from_group("pedestrians")
	ped.add_to_group("dealer")
	ped.set_meta("supplier", id)
	ped.set_meta("title", String(d["name"]))
	ped.global_position = p
	ped.stand_still(false)
	ped.look_yaw = deg_to_rad(float(d["yaw"]))
	ped.stand_yaw = ped.look_yaw
	ped.model.rotation.y = ped.look_yaw
	return ped


func _on_supplier_met(d: Dictionary) -> void:
	var id := String(d["supplier"])
	GameState.toast.emit("Neuer Kontakt: %s" % Suppliers.def(id)["name"], "info")
	orders.say("s:%s" % id, "%s Du findest mich %s, %s." % [Suppliers.hello(id), Suppliers.def(id)["place"], Suppliers.hours_text(id)], false, true)
	GameState.add_reputation(1.0)


# --- Ablagen ---

class DropBag extends StaticBody3D:
	var on_take: Callable

	func interact_hint(_p: Node) -> String:
		return "E  Tüte nehmen"

	func interact(_p: Node) -> void:
		on_take.call()


func _tick_drops() -> void:
	var here := where()
	var alive := {}
	for d in orders.deliveries.duplicate():
		if String(d["status"]) != "there":
			continue
		var drop := String(d["drop"])
		if drop.begins_with("stash:"):
			_into_stash(d, drop.substr(6))
			continue
		var id := int(d["id"])
		alive[id] = true
		var p: Vector3 = drop_pos.get(drop, drop_pos["drop_metzer"])
		_marker("drop:%d" % id, p, "Ablage", "drop")
		if flat(p, here) < 90.0 and not drop_nodes.has(id):
			drop_nodes[id] = _spawn_bag(id, p)
			Events.send("drop_ready", {"id": id})
	for id in drop_nodes.keys():
		if not alive.has(id) or flat((drop_nodes[id] as Node3D).global_position, here) > 130.0:
			(drop_nodes[id] as Node).queue_free()
			drop_nodes.erase(id)
	for id in _marks.keys():
		if String(id).begins_with("drop:") and not alive.has(int(String(id).substr(5))):
			_unmark(String(id))


func _spawn_bag(id: int, p: Vector3) -> Node3D:
	var b := DropBag.new()
	b.name = "Ablage%d" % id
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 0.6, 0.6)
	cs.shape = box
	cs.position.y = 0.3
	b.add_child(cs)
	b.add_child(_bag_view())
	b.on_take = take_drop.bind(id)
	game.add_child(b)
	b.global_position = p
	return b


## Bild der Sporttasche: seit Auftrag 58 das Netz „tasche“, ausgeschaltet die Rolle mit zwei Riemen.
static func _bag_view() -> Node3D:
	if ItemLook.on:
		return ItemView.create("tasche", null, null, true)
	var b := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.32, 0.5)
	mat.roughness = 0.55
	var body := MeshInstance3D.new()
	var m := CylinderMesh.new()          # Sporttasche: liegende Rolle, zwei Riemen
	m.top_radius = 0.17
	m.bottom_radius = 0.17
	m.height = 0.56
	m.radial_segments = 10
	body.mesh = m
	body.rotation.z = PI / 2.0
	body.position.y = 0.17
	body.material_override = mat
	b.add_child(body)
	var strap_mat := StandardMaterial3D.new()
	strap_mat.albedo_color = Color(0.88, 0.8, 0.56)
	for x in [-0.13, 0.13]:
		var s := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.168
		t.outer_radius = 0.192
		t.rings = 16
		t.ring_segments = 6
		s.mesh = t
		s.rotation.z = PI / 2.0
		s.position = Vector3(x, 0.17, 0)
		s.material_override = strap_mat
		b.add_child(s)
	return b


func take_drop(id: int) -> void:
	var res := orders.collect(id)
	if res.is_empty():
		return
	var parts: Array = []
	for s in (res["goods"] as Dictionary):
		parts.append("%d g %s" % [int(res["goods"][s]), s])
	GameState.toast.emit(", ".join(parts), "gain")
	Sfx.play("cloth")
	var got: Array = (res["goods"] as Dictionary).keys()
	game.player.hands.start_handover(0.8, true, String(got[0]) if not got.is_empty() else "")
	if int(res["short"]) > 0:
		GameState.toast.emit("Da fehlen %d g." % int(res["short"]), "warn")
	if bool(res["watched"]):
		# Die Ablage war bewacht: jemand hat angerufen
		GameState.add_attention(45.0)
		GameState.toast.emit("Jemand hat dich beobachtet. Weg hier!", "warn")
	Events.send("drop_taken", {"id": id})
	_tick_drops()


# --- Lager ---

## Meldet ein Lager an (Wohnung, Keller). Bestand und Ort bleiben im Spielstand; noch einmal anmelden ändert nur Name, Ort, Größe.
func register_stash(id: String, title: String, pos: Vector3, capacity: int) -> void:
	var old: Dictionary = stashes.get(id, {})
	stashes[id] = {"name": title, "x": pos.x, "z": pos.z, "capacity": capacity, "items": old.get("items", {})}


func stash_items(id: String) -> Dictionary:
	return (stashes[id]["items"] as Dictionary).duplicate() if stashes.has(id) else {}


func stash_free(id: String) -> int:
	if not stashes.has(id):
		return 0
	var n := 0
	for s in (stashes[id]["items"] as Dictionary):
		n += int(stashes[id]["items"][s])
	return maxi(int(stashes[id]["capacity"]) - n, 0)


## Legt Ware aus der Tasche ins Lager; gibt zurück, wie viel wirklich hineinpasste.
func stash_put(id: String, sort: String, grams: int) -> int:
	var n := mini(mini(grams, GameState.grams_of(sort)), stash_free(id))
	if n <= 0:
		return 0
	GameState.take_grams(sort, n)
	_stash_add(id, sort, n)
	return n


func stash_take(id: String, sort: String, grams: int) -> int:
	if not stashes.has(id):
		return 0
	var items: Dictionary = stashes[id]["items"]
	var n := mini(grams, int(items.get(sort, 0)))
	if n <= 0:
		return 0
	items[sort] = int(items[sort]) - n
	if int(items[sort]) <= 0:
		items.erase(sort)
	GameState.add_grams(sort, n)
	Events.send("stash_changed", {"id": id, "sort": sort, "grams": -n})
	return n


func _stash_add(id: String, sort: String, n: int) -> void:
	var items: Dictionary = stashes[id]["items"]
	items[sort] = int(items.get(sort, 0)) + n
	Events.send("stash_changed", {"id": id, "sort": sort, "grams": n})


## Lieferung geht direkt ins Lager; was nicht passt, liegt in einer Ablage.
func _into_stash(d: Dictionary, id: String) -> void:
	if not stashes.has(id):
		d["drop"] = "drop_metzer"
		return
	var rest := {}
	for s in (d["goods"] as Dictionary):
		var n := mini(int(d["goods"][s]), stash_free(id))
		if n > 0:
			_stash_add(id, String(s), n)
		if int(d["goods"][s]) > n:
			rest[s] = int(d["goods"][s]) - n
	if rest.is_empty():
		orders.deliveries.erase(d)
		orders.changed.emit()
	else:
		d["goods"] = rest
		d["drop"] = "drop_metzer"
		orders.say("s:%s" % d["supplier"], "Bei dir ist alles voll. Der Rest liegt %s." % DealOrders.drop_name(d))


func open_stash(id: String) -> bool:
	if not stashes.has(id):
		return false
	var panel := StashPanel.new(self, id)
	panel.done.connect(game.menus.close)
	return game.menus.open_custom("stash", panel, 520.0)


# --- Nach dem Handel ---

func _on_trade_finished(session: TradeSession, who: Node3D) -> void:
	if session == null or who == null or not is_instance_valid(who):
		return
	var cid := int(session.customer["id"])
	if session.sold:
		orders.note_sale(cid, session.sold_grams, session.sold_sort, session.sold_total)
	if session.sold and who.has_meta("order"):
		var id := int(who.get_meta("order"))
		var o := orders.order(id)
		if bool(session.order.get("punctual", false)):
			GameState.add_trust(cid, 1)
			GameState.add_reputation(DealBalance.REP_PUNCTUAL)
			GameState.toast.emit("Pünktlich: Trinkgeld dabei", "gain")
		orders.delivered(id)
		order_peds.erase(id)
		Events.send("order_done", {"id": id, "cid": cid, "grams": session.sold_grams, "sort": session.sold_sort, "total": session.sold_total,
			"punctual": bool(session.order.get("punctual", false)), "corner": String(o.get("corner", ""))})
	if session.debt > 0.0:
		orders.add_debt(cid, session.debt)
		GameState.toast.emit("%s angeschrieben" % Glass.euro(session.debt), "warn")
	if session.fake:
		GameState.toast.emit("Das waren falsche Scheine. Echt: nur %s" % Glass.euro(roundf(session.sold_total * DealBalance.FAKE_REAL_SHARE)), "loss")
		GameState.add_trust(cid, -3)
	if session.ripped:
		var ped := who as Pedestrian
		ped.provoked.connect(func(_p: Vector3) -> void: _loot_back(ped))
	if session.sold and not session.fake and session.sold_price <= session.fair_of(session.sold_sort) * Balance.TRUST_FAIR_RATIO:
		orders.maybe_hint(cid)


## Ein Abzieher wurde erwischt: Er lässt die Ware fallen.
func _loot_back(ped: Pedestrian) -> void:
	if not is_instance_valid(ped) or not ped.has_meta("loot"):
		return
	var l: Dictionary = ped.get_meta("loot")
	ped.remove_meta("loot")
	GameState.add_grams(String(l["sort"]), int(l["grams"]))
	GameState.toast.emit("Ware zurück: %d g %s" % [int(l["grams"]), l["sort"]], "gain")


# --- Streife an heißen Ecken ---

func _tick_beat() -> void:
	var p: Patrol = game.patrol
	if p == null or not p.enabled or p.chasing or p.is_hostile() or carrying or p.officers.is_empty() or home_route.is_empty():
		return
	var top := beat
	var hot := DealBalance.HEAT_PATROL
	for c in Corners.DEFS:
		if market.heat_of(String(c)) > hot + (12.0 if String(c) != beat else 0.0):
			hot = market.heat_of(String(c))
			top = String(c)
	if market.heat_of(beat) < 20.0 and top == beat:
		top = "chlodwig"
	if top == beat:
		return
	var pts := beat_points(top)
	if _hidden(pts[0]) and p.move_beat(pts):
		beat = top


## Niemand sieht zu, wenn die Beamten von hier nach dort versetzt werden.
func _hidden(to: Vector3) -> bool:
	if _seen(to, 90.0) or flat(to, where()) < 40.0:
		return false
	for o in game.patrol.officers:
		if is_instance_valid(o) and (_seen(o.global_position, 90.0) or flat(o.global_position, where()) < 25.0):
			return false
	return true


func beat_points(corner: String) -> Array:
	if corner == "chlodwig":
		return home_route
	var out: Array = []
	for s in game.customers.spots:
		if String(s["corner"]) == corner and flat(s["pos"], Corners.pos(corner)) < 130.0:
			out.append(s["pos"])
	out.append(_ground(Corners.pos(corner)))
	return out


# --- Aufträge ---

func _setup_jobs() -> void:
	var gs: Variant = game.systems.get("game")
	if gs == null:
		return
	StepTypes._ensure()
	StepTypes.register("sneak", SneakStep.new())
	for id in Corners.PLACES:
		var p: Dictionary = Corners.PLACES[id]
		gs.add_place(String(id), String(p["name"]), float(p["x"]), float(p["z"]))
	for id in Suppliers.DEFS:
		var s := Suppliers.def(String(id))
		gs.add_place("sup_%s" % id, String(s["name"]), float(s["x"]), float(s["z"]))


## Angebot annehmen. Gibt "" zurück oder den Grund, warum es nicht geht.
func accept_job(id: String) -> String:
	var gs: Variant = game.systems.get("game")
	if gs == null:
		return "Gerade nicht möglich."
	if gs.runner.is_active():
		return "Erst den laufenden Auftrag erledigen."
	var o := jobs.offer(id)
	if o.is_empty():
		return "Das Angebot ist weg."
	var errors: Array = gs.add_mission(DealJobs.mission_def(o))
	if not errors.is_empty():
		push_warning("Auftrag fehlerhaft: %s" % str(errors))
		return "Das Angebot ist weg."
	jobs.offers.erase(o)
	jobs.active = o
	if not gs.start_mission(id):
		jobs.active = {}
		return String(gs.last_error)
	return ""


func abort_job() -> void:
	var gs: Variant = game.systems.get("game")
	if gs != null and not jobs.active.is_empty():
		gs.abort_mission()


func _on_mission_finished(d: Dictionary) -> void:
	var id := String(d["id"])
	if not id.begins_with("deal_job_"):
		return
	if bool(d["success"]):
		jobs.completed += 1
		GameState.add_reputation(DealBalance.REP_JOB)
		var by := String(jobs.active.get("by", ""))
		if by != "" and Suppliers.is_met(by):
			var st := Suppliers.state(by)
			Suppliers._earn_trust(st, 90.0)
	else:
		GameState.add_reputation(DealBalance.REP_JOB_FAILED)
	jobs.active = {}
	_drop_debtor()
	_forget.call_deferred(id)


## Einmalige Aufträge bleiben nicht in der Liste des Gerüsts.
func _forget(id: String) -> void:
	var gs: Variant = game.systems.get("game")
	if gs != null and not (gs.runner.is_active() and gs.runner.active_id == id):
		gs.defs.erase(id)
		gs.done.erase(id)
		gs.failed.erase(id)


func _on_carry(d: Dictionary) -> void:
	carrying = bool(d["on"])
	if not carrying:
		return
	# Streife auf den geraden Weg stellen (nur, wenn es niemand sieht)
	var a: Vector3 = d["from"]
	var b: Vector3 = d["to"]
	var pts: Array = [_ground(a.lerp(b, 0.5)), _ground(a.lerp(b, 0.62)), _ground(a.lerp(b, 0.4))]
	if _hidden(pts[0]) and game.patrol.move_beat(pts):
		beat = "job"


# --- Schulden ---

class DebtTalk extends RefCounted:
	var sys: Node
	var cid := 0

	func interact_hint(_p: Node) -> String:
		return "E  %s ansprechen" % Clients.name_of(cid)

	func interact(_p: Node) -> void:
		sys.open_debt()


func _tick_debtor() -> void:
	if jobs.active.is_empty() or String(jobs.active["kind"]) != "debt":
		return
	if debtor != null and is_instance_valid(debtor):
		return
	var gs: Variant = game.systems.get("game")
	var p: Vector3 = gs.place_pos(String(jobs.active["to"]))
	if flat(p, where()) > 140.0 or _seen(p, 50.0):
		return
	var cid := int(jobs.active["cid"])
	debtor = Pedestrian.new()
	debtor.name = "Schuldner"
	game.add_child(debtor)
	debtor.setup(hash("kunde:%d" % cid) & 0x7fffffff, {}, "customer")
	debtor.global_position = p
	debtor.stand_still(true)
	var h := DebtTalk.new()
	h.sys = self
	h.cid = cid
	debtor.set_meta("interactable", h)
	debtor.provoked.connect(func(_x: Vector3) -> void: _debt_hit())


func _drop_debtor() -> void:
	if debtor != null and is_instance_valid(debtor):
		debtor.remove_meta("interactable")
		var gone := debtor
		if gone.state in [Pedestrian.State.STAND, Pedestrian.State.PAUSE]:
			gone.watch_player = false
			gone.go_to(NavPoints.random_point_near(_map, gone.global_position, 30.0, 70.0), Pedestrian.WALK_SPEED * 1.2)
		get_tree().create_timer(40.0).timeout.connect(func() -> void:
			if is_instance_valid(gone):
				gone.queue_free())
	debtor = null


func open_debt() -> void:
	if jobs.active.is_empty() or String(jobs.active["kind"]) != "debt":
		return
	var cid := int(jobs.active["cid"])
	var sum := float(jobs.active["sum"])
	var v := DealUi.vbox(10)
	v.add_child(Glass.label(Clients.name_of(cid), 26))
	v.add_child(DealUi.text("„Ja, ich weiß. %s. Ich hab das nicht vergessen, ehrlich.“" % Glass.euro(sum), 18, 420, Glass.TEXT, 2))
	for e in [["friendly", "Freundlich: „Wie viel hast du denn da?“"], ["rates", "Raten: die Hälfte jetzt, der Rest später"], ["pressure", "Druck machen: „Alles. Jetzt.“"]]:
		v.add_child(DealUi.click(String(e[1]), settle_debt.bind(String(e[0])), 16, 38))
	v.add_child(DealUi.click("Später", game.menus.close, 16, 34))
	game.menus.open_custom("debt", v, 470.0, "right")


## `how`: friendly (oft alles, manchmal weniger), rates (sicher die Hälfte, dazu Vertrauen), pressure (alles, kostet Ruf und fällt auf).
func settle_debt(how: String) -> void:
	if jobs.active.is_empty():
		return
	var cid := int(jobs.active["cid"])
	var sum := float(jobs.active["sum"])
	var got := sum
	var text := ""
	match how:
		"friendly":
			var mood := 0.55 + 0.05 * GameState.trust_of(cid)
			if jobs.rng.randf() < mood:
				text = "„Hier. Danke, dass du normal bleibst.“"
			else:
				got = roundf(sum * jobs.rng.randf_range(0.5, 0.8))
				text = "„Mehr hab ich wirklich nicht dabei.“"
			GameState.add_trust(cid, 1)
		"rates":
			got = roundf(sum * 0.55)
			GameState.add_trust(cid, 2)
			GameState.add_reputation(1.0)
			text = "„Das ist fair. Den Rest bekommst du.“"
			if bool(jobs.active["own"]):
				orders.add_debt(cid, sum - got)
		"pressure":
			GameState.add_trust(cid, -3)
			GameState.add_reputation(-2.0)
			GameState.add_attention(18.0)
			text = "„Schon gut, schon gut! Hier!“"
	game.menus.close()
	_finish_debt(cid, got, text, how == "rates")


## Zugeschlagen: Er wirft das Geld hin. Geht, kostet aber Ruf und Vertrauen.
func _debt_hit() -> void:
	if jobs.active.is_empty() or String(jobs.active["kind"]) != "debt":
		return
	var cid := int(jobs.active["cid"])
	GameState.add_trust(cid, -4)
	GameState.add_reputation(-3.0)
	_finish_debt(cid, float(jobs.active["sum"]), "", false)


func _finish_debt(cid: int, got: float, text: String, keep: bool) -> void:
	var own := bool(jobs.active["own"])
	GameState.add_dirty(got if own else roundf(got * 0.4))
	if text != "":
		GameState.toast.emit(text, "info")
	if own:
		if keep:
			# der Rest steht als neue Schuld im Buch, die alte ist weg
			var i := 0
			while i < orders.debts.size():
				if int(orders.debts[i]["cid"]) == cid and String(orders.debts[i]["status"]) == "job":
					orders.debts.remove_at(i)
				else:
					i += 1
		else:
			orders.clear_debt(cid)
	Events.send("debt_settled", {"cid": cid, "sum": got})


# --- Hinweise ---

const TIPS := {
	"deal_phone": "Jemand hat dir geschrieben. P öffnet das Handy, du kannst dabei weiterlaufen.",
	"deal_supplier": "Es gibt mehr als Hein: Wo jemand steht, siehst du im Handy unter Lieferanten und auf der Karte (M).",
	"deal_drop": "Deine Ware liegt in einer Ablage. Der Marker auf der Karte zeigt, wo.",
	"deal_corner": "Hier hast du viel verkauft. Der Preis sinkt, und die Streife wird aufmerksam. Wechsle die Ecke.",
}


func _tick_tips(delta: float) -> void:
	if tip != "":
		_tip_time += delta
		if _tip_time > 11.0 or (tip == "deal_phone" and phone.is_open()) or not GameState.tips_enabled:
			GameState.tip_seen(tip)
			tip = ""
			game.hud.hide_tip()
		return
	# erst nach den drei Hinweisen vom Anfang
	if not GameState.tips_enabled or game.tip_step >= 0 or game.menus.is_open() or phone.is_open() or game.busy_scene:
		return
	var want := ""
	if orders.unread() > 0 and not GameState.tips_seen.has("deal_phone"):
		want = "deal_phone"
	elif not drop_nodes.is_empty() or _any_drop():
		want = "deal_drop"
	elif market.heat_of(Corners.at(where())) > 40.0:
		want = "deal_corner"
	if (want == "" or GameState.tips_seen.has(want)) and _any_hint():
		want = "deal_supplier"
	if want == "" or GameState.tips_seen.has(want):
		return
	tip = want
	_tip_time = 0.0
	game.hud.show_tip(TIPS[want], 1, 1)


func _any_drop() -> bool:
	for d in orders.deliveries:
		if String(d["status"]) == "there" and not String(d["drop"]).begins_with("stash:"):
			return true
	return false


func _any_hint() -> bool:
	for id in Suppliers.DEFS:
		if id != "hein" and (int(Suppliers.state(String(id))["hint"]) > 0):
			return true
	return false


func _on_notify(title: String, text: String, thread: String) -> void:
	Sfx.play("click", -7.0)
	strip.ping(title, text, thread)
	if thread.begins_with("c:"):
		var o := orders.order_of(int(thread.substr(2)))
		if not o.is_empty() and String(o["status"]) == "ask" and int(o["n"]) == 0:
			Events.send("order_new", {"id": int(o["id"]), "cid": int(o["cid"]), "grams": int(o["grams"]), "sort": o["sort"], "total": DealOrders.total(o)})


# --- Testmenü ---

func _on_cheats(d: Dictionary) -> void:
	var add_entry: Callable = d["add"]
	var add_place: Callable = d["place"]
	for s in Sorts.ALL:
		if s == Balance.PRODUCT:
			continue
		var id := String(s)
		add_entry.call("Ware", "+50 g %s" % id, func() -> String:
			GameState.add_grams(id, 50)
			return "50 g %s dazu" % id, true)
	add_entry.call("Handel", "Alle Lieferanten kennen", func() -> String:
		for id in Suppliers.DEFS:
			if not Suppliers.is_met(String(id)):
				Suppliers.meet(String(id))
			Suppliers.state(String(id))["trust"] = maxi(Suppliers.trust(String(id)), 6)
		return "Alle Lieferanten im Handy, Vertrauen mindestens 6", true)
	add_entry.call("Handel", "Ruf +20", func() -> String:
		GameState.reputation = clampf(GameState.reputation + 20.0, 0.0, 100.0)
		return "Ruf jetzt %d" % int(GameState.reputation))
	add_entry.call("Handel", "Neue Bestellung", func() -> String:
		var o := orders.new_order(-1)
		if o.is_empty():
			o = orders.new_order(int(randi() % Balance.CUSTOMER_IDENTITIES))
		return "%s hat geschrieben" % Clients.name_of(int(o["cid"])))
	add_entry.call("Handel", "Neue Aufträge", func() -> String:
		jobs.offers.clear()
		jobs.refresh(where(), orders.debts)
		return "%d Angebote im Handy unter Aufträge" % jobs.offers.size())
	add_entry.call("Handel", "Ablagen sofort füllen", func() -> String:
		for x in orders.deliveries:
			x["at"] = GameState.abs_hour()
		return "%d Lieferungen liegen bereit" % orders.deliveries.size())
	for id in sup_pos:
		if id != "hein":
			add_place.call("Zu %s" % Suppliers.def(String(id))["name"], (sup_pos[id] as Vector3) + Vector3(0, 0.2, 2.4))
	for c in Corners.DEFS:
		if c != "chlodwig":
			add_place.call("Ecke %s" % Corners.def(String(c))["name"], _ground(Corners.pos(String(c))) + Vector3(0, 0.2, 0))


# --- Spielstand ---

func _save() -> Dictionary:
	return GameState.plain({"market": market.save(), "orders": orders.save(), "jobs": jobs.save(), "stashes": stashes, "battery": snappedf(battery, 0.01)})


func _load(d: Dictionary) -> void:
	_clear_world()
	market.load_state(d.get("market", {}))
	orders.load_state(d.get("orders", {}))
	jobs.load_state(d.get("jobs", {}))
	battery = float(d.get("battery", 100.0))
	for id in (d.get("stashes", {}) as Dictionary):
		var s: Dictionary = (d["stashes"][id] as Dictionary).duplicate(true)
		var items := {}
		for k in (s.get("items", {}) as Dictionary):
			items[String(k)] = int(s["items"][k])
		s["items"] = items
		stashes[String(id)] = s
	_last_abs = GameState.abs_hour()
	# Ein angefangener Auftrag: Das Gerüst kennt ihn beim Laden noch nicht, hier wird er wieder angemeldet und fortgesetzt
	var gs: Variant = game.systems.get("game")
	if not jobs.active.is_empty():
		if gs != null and not gs.runner.is_active() and (gs.add_mission(DealJobs.mission_def(jobs.active)) as Array).is_empty():
			gs.runner.start(gs.defs[String(jobs.active["id"])], 0, true)
		elif gs == null or gs.runner.active_id != String(jobs.active["id"]):
			jobs.active = {}


func _reset() -> void:
	_clear_world()
	market.reset()
	orders.reset()
	jobs.reset()
	battery = 100.0
	charging = false
	for id in stashes:
		stashes[id]["items"] = {}
	_last_abs = -1.0


func _clear_world() -> void:
	carrying = false
	if phone != null:
		phone.close()
	for id in order_peds.keys():
		if is_instance_valid(order_peds[id]):
			game.customers.active.erase(order_peds[id])
			order_peds[id].queue_free()
	order_peds.clear()
	for id in drop_nodes:
		(drop_nodes[id] as Node).queue_free()
	drop_nodes.clear()
	for id in suppliers:
		if is_instance_valid(suppliers[id]):
			suppliers[id].queue_free()
	suppliers.clear()
	if debtor != null and is_instance_valid(debtor):
		debtor.queue_free()
	debtor = null
	for id in _marks.keys():
		_unmark(String(id))
	if beat != "chlodwig" and not home_route.is_empty() and game.patrol != null:
		game.patrol.route.assign(home_route)
	beat = "chlodwig"


# --- Entwicklungshilfe: `-- --phone[=app]`, `--supplier=<kennung>` (Fenster öffnen) ---

func _on_ready_args(_d: Dictionary) -> void:
	if game.args.has("supplier"):
		await get_tree().create_timer(0.3).timeout
		Suppliers.state(String(game.args["supplier"]))["met"] = true
		game.menus.open_shop(null, String(game.args["supplier"]))
	if game.args.has("phone"):
		for i in 3:
			orders.new_order(i * 5 + 1)
		phone.open(String(game.args["phone"]) if String(game.args["phone"]) != "1" else "home")

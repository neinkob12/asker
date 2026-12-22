extends RefCounted
## Der Bot zu `sim_deal.gd` (Auftrag 56). Eigene Datei, weil die Klassen des Handels Autoloads benutzen, die ein `--script`-Hauptskript
## beim Übersetzen noch nicht kennt. Er kennt die Schmerzgrenzen nicht, verhandelt wie ein mittelguter Mensch und läuft zu Fuß (nach 25
## Minuten mit dem Rad); Wege als Luftlinie × 1,3.

const HOME := Vector3(-6.5, 0, 4)
var GS: Node
var market
var orders
var jobs
var pos := Vector3.ZERO
var busy := 0.0
var goal := {}                  # {kind, pos, …}
var t := 0.0
var stat := {}
var walkins := {}               # Ecke -> Sekunden bis zum nächsten Kunden
var visits := 0
var rng := RandomNumberGenerator.new()
var arg := {}


func run(root: Node, args: Dictionary) -> Dictionary:
	arg = args
	GS = root.get_node("GameState")
	GS.autosave_enabled = false
	GS.save_path = "user://sim_deal.json"
	root.get_node("Sfx").enabled = false
	var minutes := int(arg.get("minutes", "120"))
	var rows := {}
	for sd in int(arg.get("seeds", "4")):
		var out := play(101 + sd * 37, minutes)
		for i in out.size():
			if not rows.has(i):
				rows[i] = []
			rows[i].append(out[i])
	print("\nMittel über %d Samen" % int(arg.get("seeds", "4")))
	print("Minute  Vermögen  Umsatz/10  Laufkunden  Bestellungen  verpasst  Aufträge  Ruf  Lieferanten  Sorten")
	for i in rows:
		var m := {}
		for r in rows[i]:
			for k in r:
				m[k] = float(m.get(k, 0.0)) + float(r[k]) / rows[i].size()
		print("%5d  %8d  %9d  %10.1f  %12.1f  %8.1f  %8.1f  %4d  %11.1f  %6.1f" % [(i + 1) * 10, m["worth"], m["rev"], m["walk"], m["ord"], m["miss"], m["jobs"], m["rep"], m["sup"], m["sorts"]])
	return rows


func play(sd: int, minutes: int) -> Array:
	GS.reset()
	GS.world_seed = sd
	GS.rng.seed = sd
	rng.seed = sd * 13
	market = load("res://scripts/deal/deal_market.gd").new()
	orders = load("res://scripts/deal/deal_orders.gd").new()
	jobs = load("res://scripts/deal/deal_jobs.gd").new()
	market.reset()
	orders.market = market
	orders.reset()
	jobs.reset()
	pos = HOME
	busy = 20.0
	goal = {}
	t = 0.0
	visits = 0
	walkins = {}
	stat = {"walk": 0, "ord": 0, "miss": 0, "jobs": 0, "rev": 0.0}
	var out: Array = []
	var last_sales := 0.0
	for s in minutes * 60:
		step(1.0)
		if (s + 1) % 600 == 0:
			var worth: float = GS.dirty
			for k in GS.stock:
				worth += int(GS.stock[k]) * float(Sorts.get_def(String(k))["buy"])
			for id in GS.suppliers:
				worth -= float(GS.suppliers[id]["debt"])
			var miss := 0
			for o in orders.orders:
				if String(o["status"]) == "missed":
					miss += 1
			out.append({"worth": worth, "rev": GS.sales_total - last_sales, "walk": stat["walk"], "ord": stat["ord"], "miss": miss, "jobs": stat["jobs"],
				"rep": GS.reputation, "sup": Suppliers.met_ids().size(), "sorts": Suppliers.known_sorts().size()})
			last_sales = GS.sales_total
	if not arg.has("quiet"):
		print("Samen %d: Geld %d, Ware %s, Ruf %d, Lieferanten %s, Erlös je Weg: Laufkunden %d, Bestellungen %d, Aufträge %d" % [sd, int(GS.dirty), str(GS.stock), int(GS.reputation), str(Suppliers.met_ids()), int(stat.get("e_walk", 0)), int(stat.get("e_ord", 0)), int(stat.get("e_job", 0))])
	return out


func speed() -> float:
	return 4.6 if t < 1500.0 else 7.0


func dist(p: Vector3) -> float:
	return Vector2(p.x - pos.x, p.z - pos.z).length() * 1.3


func step(dt: float) -> void:
	t += dt
	GS.hour += dt * Balance.HOURS_PER_SECOND
	if GS.hour >= 24.0:
		GS.hour -= 24.0
		GS.day += 1
	market.tick(dt * Balance.HOURS_PER_SECOND)
	orders.tick(dt)
	if int(t) % 5 == 0:
		answer()
		if int(t) % 30 == 0:
			jobs.refresh(pos, orders.debts)
	busy -= dt
	if busy > 0.0:
		return
	if not goal.is_empty():
		arrive()
		goal = {}
		return
	think()


func go(kind: String, p: Vector3, extra := {}, spend := 4.0) -> void:
	goal = {"kind": kind, "pos": p}
	goal.merge(extra)
	busy = dist(p) / speed() + spend


func answer() -> void:
	for o in orders.orders:
		if String(o["status"]) != "ask":
			continue
		var id := int(o["id"])
		if String(arg.get("only", "")) in ["jobs", "corner"]:
			orders.decline(id)
		elif not Suppliers.known_sorts().has(o["sort"]):
			orders.decline(id)
		elif int(o["n"]) == 0 and rng.randf() < 0.6:
			orders.counter(id, roundf(DealOrders.total(o) * 1.1))
		else:
			orders.accept(id)


func meet(o: Dictionary) -> Vector3:
	var m := DealOrders.meet_of(o)
	return Vector3(m[1], 0, m[2])


func think() -> void:
	var now: float = GS.abs_hour()
	var way := String(arg.get("only", ""))
	# 1. Verabredungen, die jetzt drankommen
	for o in orders.agreed():
		var eta := dist(meet(o)) / speed() * Balance.HOURS_PER_SECOND
		if GS.grams_of(String(o["sort"])) >= int(o["grams"]) * 0.7 and now + eta >= float(o["from"]) - 0.1 and now + eta < float(o["until"]):
			go("order", meet(o), {"id": o["id"]}, 8.0)
			return
	# 2. Ware abholen
	for d in orders.deliveries:
		if String(d["status"]) == "there":
			var dp: Dictionary = Corners.DROPS[d["drop"]]
			go("drop", Vector3(dp["x"], 0, dp["z"]), {"id": d["id"]}, 5.0)
			return
	# 3. Neue Lieferanten kennenlernen
	for id in Suppliers.DEFS:
		if not Suppliers.is_met(id) and int(Suppliers.state(id)["hint"]) > 0 and Suppliers.will_talk(id) and Suppliers.is_there(id):
			go("meet", spos(id), {"id": id}, 5.0)
			return
	# 4. Nachschub: für die Bestellungen und für die Ecke
	var need := missing()
	var total_g: int = GS.total_grams()
	if (total_g < 12 or not need.is_empty()) and GS.dirty > 40.0 and best_supplier() != "":
		go("buy", spos(best_supplier()), {"id": best_supplier()}, 14.0)
		return
	# 5. Auftrag, wenn die Ware fehlt oder ab und zu
	if (total_g < 5 or rng.randf() < 0.05 or way == "jobs") and way in ["", "jobs"] and not jobs.offers.is_empty():
		for o in jobs.offers:
			if String(o["kind"]) in ["deliver", "pickup"]:
				var a: Dictionary = Corners.PLACES[o["from"]]
				var b: Dictionary = Corners.PLACES[o["to"]]
				var secs := (dist(Vector3(a["x"], 0, a["z"])) + DealJobs.dist(o["from"], o["to"]) * 1.3) / speed() + 12.0
				goal = {"kind": "job", "pos": Vector3(b["x"], 0, b["z"]), "o": o}
				busy = secs
				return
	# 6. An der Ecke verkaufen; ist sie gesättigt, die beste andere suchen
	var here := Corners.at(pos)
	var best := here if here != "" else "chlodwig"
	var score: float = market.index(best)
	for c in Corners.DEFS:
		var v: float = market.index(c) - dist(Corners.pos(c)) / 5000.0
		if v > score + 0.08:
			score = v
			best = c
	if best != here:
		go("corner", Corners.pos(best))
		return
	if way == "jobs" or (way == "orders" and stat["walk"] >= 4):
		busy = 10.0
	elif total_g > 0:
		var ph: String = GS.phase()
		go("sell", pos, {}, float(Balance.CUSTOMER_SPAWN_BY_PHASE[ph]) * 0.75 + 12.0)
	else:
		busy = 10.0


func spos(id: String) -> Vector3:
	var d := Suppliers.def(id)
	return Vector3(d["x"], 0, d["z"])


func missing() -> Dictionary:
	var need := {}
	for o in orders.agreed():
		var s := String(o["sort"])
		need[s] = int(need.get(s, 0)) + int(o["grams"])
	for s in need.keys():
		need[s] = int(need[s]) - GS.grams_of(s)
		if int(need[s]) <= 0:
			need.erase(s)
	return need


func best_supplier() -> String:
	var need := missing()
	var best := ""
	var top := -1e9
	for id in Suppliers.met_ids():
		if not Suppliers.is_there(id):
			continue
		var v := -dist(spos(id)) / 60.0
		var cheapest := 1e9
		for o in Suppliers.offers(id):
			if int(o["locked"]) == 0 and int(o["left"]) > 0:
				cheapest = minf(cheapest, float(o["price"]))
				if need.has(o["sort"]):
					v += 12.0
				v += (Sorts.factor(o["sort"]) * GS.street_price() - float(o["price"])) * 0.5
		if cheapest * float(Suppliers.def(id)["min"]) > GS.dirty * 0.85:
			continue
		if v > top:
			top = v
			best = id
	return best


func arrive() -> void:
	pos = goal["pos"]
	match String(goal["kind"]):
		"buy":
			buy(String(goal["id"]))
		"meet":
			Suppliers.meet(String(goal["id"]))
			buy(String(goal["id"]))
		"drop":
			orders.collect(int(goal["id"]))
		"order":
			serve_order(int(goal["id"]))
		"sell":
			serve_walkin()
		"job":
			GS.add_dirty(float(goal["o"]["pay"]), false)
			GS.add_reputation(DealBalance.REP_JOB)
			jobs.offers.erase(goal["o"])
			stat["jobs"] += 1
			stat["e_job"] = float(stat.get("e_job", 0)) + float(goal["o"]["pay"])


func buy(id: String) -> void:
	Suppliers.haggle(id, 0.05)
	var budget: float = GS.dirty * 0.85
	var cart := {}
	var need := missing()
	var step_g := int(Suppliers.def(id)["step"])
	var offers := Suppliers.offers(id).filter(func(o: Dictionary) -> bool: return int(o["locked"]) == 0)
	for o in offers:
		if need.has(o["sort"]):
			var g := mini(int(ceilf(float(need[o["sort"]]) / step_g)) * step_g, int(o["left"]))
			g = mini(g, int(budget / float(o["price"]) / step_g) * step_g)
			cart[o["sort"]] = g
			budget -= g * float(o["price"])
	offers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Sorts.factor(a["sort"]) * 11.0 / float(a["price"]) > Sorts.factor(b["sort"]) * 11.0 / float(b["price"]))
	var room: int = 160 - GS.total_grams()         # mehr trägt er nicht mit sich herum
	for o in offers:
		var g := mini(mini(int(budget / float(o["price"]) / step_g) * step_g, int(o["left"]) - int(cart.get(o["sort"], 0))), int(room * 0.6 / step_g) * step_g)
		if g > 0:
			cart[o["sort"]] = int(cart.get(o["sort"], 0)) + g
			budget -= g * float(o["price"])
			room -= g
	var res := Suppliers.buy(id, cart)
	if not res["ok"]:
		busy = 15.0


func serve_order(id: int) -> void:
	var o: Dictionary = orders.order(id)
	if o.is_empty() or String(o["status"]) != "agreed":
		return
	if GS.abs_hour() < float(o["from"]) - DealBalance.ORDER_SPAWN_LEAD:
		busy = 10.0
		return
	var before: float = GS.dirty
	var c := TradeSession.make_customer(int(o["cid"]), 5000 + id, 11.0)
	var s := TradeSession.new(c, 11.0)
	s.begin_handover(o, false)
	var res := s.hand_over(DealBalance.ORDER_TIP if DealOrders.is_punctual(o) else 0.0)
	if String(res["kind"]) == "deal":
		if DealOrders.is_punctual(o):
			GS.add_trust(int(o["cid"]), 1)
			GS.add_reputation(DealBalance.REP_PUNCTUAL)
		orders.delivered(id)
		orders.maybe_hint(int(o["cid"]))
		market.on_sale(String(o["corner"]), s.sold_grams)
		stat["ord"] += 1
		stat["e_ord"] = float(stat.get("e_ord", 0)) + GS.dirty - before


func serve_walkin() -> void:
	visits += 1
	var corner := Corners.at(pos)
	var cid := int(rng.randi() % Balance.CUSTOMER_IDENTITIES)
	for k in 3:
		var alt := int(rng.randi() % Balance.CUSTOMER_IDENTITIES)
		if GS.trust_of(alt) > GS.trust_of(cid):
			cid = alt
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("w%d:%d" % [visits, GS.world_seed])
	var c := TradeSession.make_customer(cid, visits, market.fair(corner), Clients.wish(cid, dice, Suppliers.known_sorts()))
	TradeSession.apply_boost(c, {c["sort"]: market.boost(corner, c["sort"])})
	var s := TradeSession.new(c, market.fair(corner))
	var before: float = GS.dirty
	var res := s.offer(snappedf(s.want() * 1.08, 0.5))
	if String(res["kind"]) == "counter":
		res = s.accept_counter()
	if String(res["kind"]) == "short":
		res = s.short_partial()
	if s.sold:
		stat["walk"] += 1
		stat["e_walk"] = float(stat.get("e_walk", 0)) + GS.dirty - before
		market.on_sale(corner, s.sold_grams)
		orders.maybe_hint(cid)

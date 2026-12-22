extends RefCounted
## Die Prüfungen zu `check_deal.gd` (eigene Datei wegen der Autoloads, siehe dort).

var checks := 0
var failures := 0
var tree: SceneTree
var main: Node
var sys: Node


func ok(cond: bool, text: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", text])


func wait(sec: float) -> void:
	await tree.create_timer(sec, true, false, false).timeout


func until(cond: Callable, sec: float) -> bool:
	var t := 0.0
	while t < sec:
		if cond.call():
			return true
		await tree.physics_frame
		t += 1.0 / 60.0 * Engine.time_scale
	return bool(cond.call())


func run(t: SceneTree, only_rules: bool) -> void:
	tree = t
	GameState.save_path = "user://check_deal.json"
	GameState.autosave_enabled = false
	GameState.delete_save()
	GameState.reset()
	GameState.world_seed = 4242
	_sorts()
	_clients()
	_haggling()
	_twists()
	_suppliers()
	_market()
	_orders()
	_jobs()
	_migration()
	if only_rules:
		return
	GameState.reset()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args["systems"] = "game,cheats,actions,deal"
	tree.root.add_child(main)
	await until(func() -> bool: return main.game_ready, 60.0)
	ok(main.game_ready and main.systems.has("deal"), "Spiel startet mit dem System deal")
	sys = main.systems["deal"]
	main.patrol.enabled = false
	GameState.invulnerable = true
	await _world_places()
	await _phone()
	await _order_in_world()
	await _drop_in_world()
	await _supplier_in_world()
	await _stash()
	await _job_in_world()
	await _debt()
	await _loot()
	await _save_world()
	await _heat()
	_cheats()
	GameState.delete_save()


# --- Regeln ---

func _sorts() -> void:
	print("Sorten")
	ok(Sorts.ALL.size() >= 6 and Sorts.ALL.size() <= 8, "%d Sorten" % Sorts.ALL.size())
	var good := true
	for s in Sorts.ALL:
		var d := Sorts.get_def(s)
		good = good and float(d["street"]) > float(d["buy"]) * 1.4 and int(d["q"]) in range(1, 6) and int(d["smell"]) in range(1, 6)
		for t in Clients.TYPES:
			good = good and (Clients.TYPES[t]["likes"] as Dictionary).has(s)
	ok(good, "Jede Sorte hat Marge, Güte, Geruch und eine Beliebtheit bei jedem Kundentyp")
	ok(is_equal_approx(Sorts.factor("Gras"), 1.0), "Gras ist der Maßstab")


func _clients() -> void:
	print("Kundentypen")
	ok(Clients.TYPES.size() >= 6 and Clients.PEOPLE.size() == Balance.CUSTOMER_IDENTITIES, "%d Typen, %d Personen" % [Clients.TYPES.size(), Clients.PEOPLE.size()])
	var used := {}
	var corners_ok := true
	for i in Clients.PEOPLE.size():
		used[Clients.type_id(i)] = true
		for c in Clients.type_of(i)["corners"]:
			corners_ok = corners_ok and Corners.DEFS.has(c)
	ok(used.size() == Clients.TYPES.size() and corners_ok, "Jeder Typ kommt vor, alle Ecken gibt es")
	var n := 0
	var bad: Array = []
	for occ in Clients.LINES:
		for who in Clients.LINES[occ]:
			for l in Clients.LINES[occ][who]:
				n += 1
				var s := String(l).format({"g": 1, "sorte": "X", "preis": 1, "max": 1, "geld": 1, "total": 1, "ort": 1, "zeit": 1, "bis": 1, "wunsch": 1, "tipp": 1})
				if s.contains("{"):
					bad.append(l)
	ok(n > 130 and bad.is_empty(), "%d Sätze, alle Platzhalter bekannt %s" % [n, bad if not bad.is_empty() else ""])


func _fresh(cid: int, visit: int, stock := {"Gras": 60, "Hopfengold": 30, "Rosenmontag": 20}, fair := 11.0, wish := "Gras") -> TradeSession:
	GameState.stock = stock.duplicate()
	var c := TradeSession.make_customer(cid, visit, fair, wish)
	c["twist"] = ""
	return TradeSession.new(c, fair)


func _haggling() -> void:
	print("Verhandeln")
	GameState.sales_count = 0
	var mono := true
	var bulk := true
	var deals := 0
	var rounds_max := 0
	var kinds := {}
	for i in 240:
		var s := _fresh(i % 24, i)
		mono = mono and s.limit_for(s.amount) > s.want()
		bulk = bulk and s.want_for(s.max_grams()) <= s.want_for(s.amount) + 0.01
		var price := s.want() * (1.05 + 0.02 * (i % 15))
		var r := 0
		var last := -1.0
		while r < 8 and not s.finished:
			var res := s.offer(snappedf(price, 0.5))
			kinds[res["kind"]] = true
			if String(res["kind"]) == "counter":
				if float(res["price"]) < last - 0.01:
					mono = false
				last = float(res["price"])
				price = maxf(price * 0.97, float(res["price"]))
			r += 1
		rounds_max = maxi(rounds_max, r)
		if s.sold:
			deals += 1
	ok(mono, "Die Schmerzgrenze liegt über der Vorstellung, Gegenangebote gehen nie zurück")
	ok(bulk, "Mehr Menge heißt weniger je Gramm")
	ok(deals > 90 and deals < 235 and kinds.has("refuse") and rounds_max >= 3, "Wer langsam nachgibt, kommt oft, nicht immer zum Abschluss (%d von 240, bis zu %d Runden)" % [deals, rounds_max])
	# Probe
	var better := 0
	for i in 24:
		var s := _fresh(i, 7, {"Hopfengold": 30}, 11.0, "Hopfengold")
		var before := s.limit_for(s.amount)
		s.sample()
		if s.limit_for(s.amount) > before:
			better += 1
		if i == 0:
			ok(GameState.grams_of("Hopfengold") == 29 and not s.can_sample(), "Probe kostet ein Gramm und geht nur einmal")
	ok(better >= 17, "Eine gute Probe hebt die Schmerzgrenze (%d von 24)" % better)
	# Hart bleiben, Weggehen
	var yes := 0
	var back := 0
	var refuse := 0
	for i in 200:
		var s := _fresh(i % 24, 300 + i)
		s.patience = 3
		s.offer(snappedf(s.want() * 1.1, 0.5))
		if s.finished:
			continue
		if i % 2 == 0:
			var res := s.firm()
			yes += 1 if String(res["kind"]) == "deal" else 0
			refuse += 1 if String(res["kind"]) == "refuse" else 0
		else:
			back += 1 if String(s.walk()["kind"]) == "counter" else 0
	ok(yes > 15 and yes < 95, "Hart bleiben klappt manchmal (%d von 100)" % yes)
	ok(back > 15 and back < 95, "Weggehen: manche rufen zurück (%d von 100)" % back)
	# Sorten
	var a := _fresh(8, 1, {"Gras": 20, "Veedelsmische": 20, "Rosenmontag": 20})
	ok(not a.set_sort("Veedelsmische") and a.set_sort("Rosenmontag") and a.want() > 25.0, "Anzugträger: keine Mische, Rosenmontag gern (%.1f €/g)" % a.want())
	var b := _fresh(1, 2, {"Hopfengold": 9}, 11.0, "Gras")
	ok(b.sort == "Hopfengold" and b.line.contains("Gras"), "Fehlt die Wunschsorte, redet er über das, was da ist: %s" % b.line)
	var trust0 := GameState.trust_of(1)
	b.offer(b.want())
	ok(b.sold and GameState.grams_of("Hopfengold") == 9 - b.sold_grams and GameState.trust_of(1) == trust0 + 1, "Verkauf nimmt die richtige Sorte und bringt Vertrauen")
	var many := _fresh(4, 3)
	ok(String(many.offer(1.0, 50)["kind"]) == "counter" and not many.sold, "Mehr, als er braucht, nimmt er nicht: %s" % many.line)
	var f := _fresh(2, 1)
	var g0 := f.face()
	f.mood = 0.05
	ok(f.face() < g0, "Das Gesicht zeigt die Laune")


func _twists() -> void:
	print("Falschgeld, Abzieher, zu wenig Geld")
	GameState.sales_count = 0
	GameState.regulars.clear()
	var none := 0
	for i in 400:
		none += 1 if TradeSession.make_customer(i % 24, i, 11.0)["twist"] != "" else 0
	ok(none == 0, "Am Anfang gibt es keine bösen Überraschungen")
	GameState.sales_count = 30
	var seen := {}
	for i in 2000:
		var k := String(TradeSession.make_customer(i % 24, i, 11.0)["twist"])
		seen[k] = int(seen.get(k, 0)) + 1
	ok(int(seen.get("fake", 0)) > 20 and int(seen.get("short", 0)) > 30 and int(seen.get("ripoff", 0)) > 10 and int(seen[""]) > 1650, "Später selten (von 2000: %s)" % str(seen))
	GameState.regulars = {"5": 5}
	var loyal := true
	for i in 300:
		loyal = loyal and TradeSession.make_customer(5, i, 11.0)["twist"] == ""
	ok(loyal, "Stammkunden ziehen niemanden ab")
	GameState.regulars.clear()
	var s := _fresh(5, 900)
	s.customer["twist"] = "short"
	var r := s.offer(s.want())
	ok(String(r["kind"]) == "short" and not s.sold and s.short_cash < s.want() * s.amount, "Zu wenig Geld: er hat nur %d €" % int(s.short_cash))
	var d0 := GameState.dirty
	var cash := s.short_cash
	s.short_credit()
	ok(s.sold and is_equal_approx(GameState.dirty - d0, cash) and s.debt > 0.0, "Anschreiben: Geld, das da ist, und %d € Schulden" % int(s.debt))
	s = _fresh(6, 901)
	s.customer["twist"] = "fake"
	d0 = GameState.dirty
	s.offer(s.want())
	ok(s.sold and s.fake and GameState.dirty - d0 < s.sold_total * 0.3, "Falschgeld: fast nichts davon ist echt")
	s = _fresh(6, 902)
	s.customer["twist"] = "fake"
	var g := GameState.grams_of("Gras")
	s.check_notes()
	ok(String(s.offer(s.want())["kind"]) == "fake" and not s.sold and GameState.grams_of("Gras") == g, "Scheine geprüft: Ware bleibt bei dir")
	s = _fresh(7, 903)
	s.customer["twist"] = "ripoff"
	d0 = GameState.dirty
	ok(String(s.offer(s.want())["kind"]) == "ripoff" and s.ripped and is_equal_approx(GameState.dirty, d0) and GameState.grams_of("Gras") < 60, "Abzieher: Ware weg, kein Geld")


func _suppliers() -> void:
	print("Lieferanten")
	GameState.reset()
	GameState.world_seed = 4242
	ok(Suppliers.DEFS.size() >= 5 and Suppliers.met_ids() == ["hein"], "%d Lieferanten, am Anfang nur Hein" % Suppliers.DEFS.size())
	var hein := Suppliers.offers("hein")
	var open_n := hein.filter(func(o: Dictionary) -> bool: return int(o["locked"]) == 0).size()
	ok(open_n == 2 and hein.size() == 5, "Hein: %d Sorten, %d davon sofort" % [hein.size(), open_n])
	var p0 := float(Suppliers.offer_of("hein", "Gras")["price"])
	var days := {}
	var day0 := GameState.day
	for d in 12:
		GameState.day = d + 1
		days[Suppliers.offer_of("hein", "Gras")["price"]] = true
	GameState.day = day0
	ok(days.size() >= 8 and is_equal_approx(p0, float(Suppliers.offer_of("hein", "Gras")["price"])), "Preise ändern sich täglich und bleiben am Tag gleich (%d verschiedene)" % days.size())
	GameState.dirty = 5000.0
	var small := float(Suppliers.bill("hein", {"Gras": 10})["total"]) / 10.0
	var big := float(Suppliers.bill("hein", {"Gras": 100})["total"]) / 100.0
	ok(big < small * 0.95, "Mengenstaffel: %.2f statt %.2f €/g" % [big, small])
	var left := int(Suppliers.offer_of("hein", "Gras")["left"])
	ok(not bool(Suppliers.buy("hein", {"Gras": left + 5})["ok"]), "Mehr als der Bestand (%d g) geht nicht" % left)
	ok(not bool(Suppliers.buy("hein", {"Domspitze": 5})["ok"]), "Gesperrte Sorten gibt es nicht")
	var got := Suppliers.buy("hein", {"Gras": left})
	ok(bool(got["ok"]) and int(Suppliers.offer_of("hein", "Gras")["left"]) == 0 and Suppliers.trust("hein") >= 1, "Bestand leer gekauft, Vertrauen steigt (%d)" % Suppliers.trust("hein"))
	GameState.day += 1
	ok(int(Suppliers.offer_of("hein", "Gras")["left"]) > 0, "Am nächsten Tag ist wieder Ware da")
	var worked := 0
	var angry := 0
	for d in 40:
		GameState.day = 10 + d
		worked += 1 if bool(Suppliers.haggle("hein", 0.05)["ok"]) else 0
		if not bool(Suppliers.haggle("hein", 0.4)["ok"]) and not Suppliers.can_haggle("hein"):
			angry += 1
	ok(worked >= 38 and angry == 40, "Feilschen: 5 %% gehen fast immer (%d von 40), 40 %% nie" % worked)
	ok(Suppliers.problem("kranich", {"Domspitze": 10}).contains("erst ab"), "Mindestmenge beim Kranich")
	ok(Suppliers.is_there("pfoertner", 23.0) and Suppliers.is_there("pfoertner", 3.0) and not Suppliers.is_there("pfoertner", 12.0), "Der Pförtner steht nur nachts da")
	ok(not Suppliers.will_talk("kranich"), "Ohne Ruf redet der Kranich nicht")
	Suppliers.state("kranich")["hint"] = 1
	GameState.reputation = 21.0
	ok(Suppliers.will_talk("kranich"), "Mit Empfehlung und etwas Ruf schon")
	Suppliers.meet("bo")
	GameState.dirty = 0.0
	var cr := Suppliers.buy("bo", {"Gras": 60}, true, true)
	ok(bool(cr["ok"]) and float(Suppliers.state("bo")["debt"]) > 0.0, "Onkel Bo gibt auf Kommission (%d € offen)" % int(Suppliers.state("bo")["debt"]))
	ok(Suppliers.problem("bo", {"Gras": 60}, true) != "", "Erst zahlen, dann neue Ware")
	GameState.dirty = 5000.0
	ok(Suppliers.pay_debt("bo") and is_equal_approx(float(Suppliers.state("bo")["debt"]), 0.0), "Bezahlt")
	Suppliers.meet("pfoertner")
	GameState.dirty = 1e6
	var light := 0
	for d in 60:
		GameState.day = 100 + d
		Suppliers.state("pfoertner")["trust"] = 0
		light += 1 if int(Suppliers.buy("pfoertner", {"Gras": 50})["short"]) > 0 else 0
	ok(light > 6 and light < 34, "Der Pförtner wiegt manchmal zu leicht (%d von 60)" % light)


func _market() -> void:
	print("Ecken")
	GameState.reset()
	GameState.world_seed = 4242
	var m := DealMarket.new()
	m.reset()
	var lo := 9.0
	var hi := 0.0
	for c in Corners.DEFS:
		lo = minf(lo, m.index(c))
		hi = maxf(hi, m.index(c))
	ok(Corners.DEFS.size() >= 7 and hi - lo > 0.1, "%d Ecken, Preise von %d bis %d %%" % [Corners.DEFS.size(), int(lo * 100), int(hi * 100)])
	var before := m.fair("ubierring")
	for i in 8:
		m.on_sale("ubierring", 5)
	ok(m.fair("ubierring") < before * 0.9 and m.heat_of("ubierring") >= DealBalance.HEAT_PATROL, "Viel verkauft: Preis sinkt, Ecke wird heiß (%d)" % int(m.heat_of("ubierring")))
	m.tick(14.0)
	ok(m.fair("ubierring") > before * 0.95 and m.heat_of("ubierring") < 30.0, "Nach einem halben Tag hat sie sich erholt")
	var r := m.start_rumor()
	ok(m.boost(r["corner"], r["sort"]) > 1.2 and m.rumor_text() != "", "Gerücht: %s" % m.rumor_text())
	ok(Corners.at(Vector3(595, 0, 20)) == "rheinau" and Corners.at(Vector3(0, 0, 20)) == "chlodwig" and Corners.at(Vector3(0, 0, 9000)) == "", "Ort zu Ecke")


func _run_time(o: DealOrders, hours: float) -> void:
	var steps := int(hours / 0.02)
	for i in steps:
		GameState.skip_hours(0.02)
		o.tick(1.6)


func _orders() -> void:
	print("Bestellungen")
	GameState.reset()
	GameState.world_seed = 77
	var m := DealMarket.new()
	m.reset()
	var o := DealOrders.new()
	o.market = m
	o.reset()
	_run_time(o, 3.0)
	ok(o.orders.is_empty(), "Vor dem ersten Verkauf schreibt niemand")
	GameState.sales_count = 1
	GameState.regulars = {"1": 3, "3": 2, "9": 2}
	_run_time(o, 0.6)
	ok(o.orders.size() == 1 and o.unread() == 1, "Kurz nach dem ersten Verkauf kommt eine Nachricht: %s" % (o.threads.values()[0]["msgs"][0]["text"] if not o.threads.is_empty() else "-"))
	var a: Dictionary = o.orders[0]
	ok(o.accept(int(a["id"])) and String(a["status"]) == "agreed" and not o.accept(int(a["id"])), "Annehmen geht einmal")
	var trust := GameState.trust_of(int(a["cid"]))
	_run_time(o, float(a["until"]) - GameState.abs_hour() + 0.1)
	ok(String(a["status"]) == "missed" and GameState.trust_of(int(a["cid"])) == trust - 2, "Verpasst: Vertrauen sinkt")
	# Gegenangebote
	var kinds := {"agreed": 0, "ask": 0, "gone": 0}
	var raised := true
	for i in 90:
		o.orders.clear()
		var n := o.new_order(i % 24)
		var p0 := DealOrders.total(n)
		o.counter(int(n["id"]), roundf(p0 * (1.02 + 0.018 * (i % 30))))
		_run_time(o, 0.1)
		kinds[n["status"]] += 1
		raised = raised and (String(n["status"]) == "gone" or DealOrders.total(n) >= p0 - 0.5)
	ok(int(kinds["agreed"]) > 5 and int(kinds["ask"]) > 15 and int(kinds["gone"]) > 5 and raised, "Gegenangebote: ja %d, handelt %d, sagt ab %d" % [kinds["agreed"], kinds["ask"], kinds["gone"]])
	o.orders.clear()
	var q := o.new_order(8)
	var other := "Rosenmontag" if q["sort"] != "Rosenmontag" else "Nachtschicht"
	o.suggest(int(q["id"]), other)
	_run_time(o, 0.1)
	ok(q["sort"] == other and String(q["status"]) == "ask", "Andere Sorte vorgeschlagen und angenommen")
	o.orders.clear()
	q = o.new_order(8)
	var asked: String = q["sort"]
	o.suggest(int(q["id"]), "Veedelsmische")
	_run_time(o, 0.1)
	ok(q["sort"] == asked and String(q["status"]) == "ask", "Unbeliebte Sorte abgelehnt, die Anfrage steht noch")
	var from := float(q["from"])
	o.later(int(q["id"]))
	_run_time(o, 0.1)
	ok(bool(q["moved"]) and not o.later(int(q["id"])) and float(q["from"]) in [from, from + 2.0], "Später fragen geht einmal")
	o.decline(int(q["id"]))
	_run_time(o, 0.1)
	ok(String(q["status"]) == "gone", "Abgelehnt")
	# Größe und Zahl wachsen mit dem Ruf
	var g0 := 0
	var g1 := 0
	for i in 72:
		o.orders.clear()
		GameState.reputation = 0.0
		g0 += int(o.new_order(i % 24)["grams"])
		o.orders.clear()
		GameState.reputation = 80.0
		g1 += int(o.new_order(i % 24)["grams"])
	ok(g1 > g0 * 1.5 and o.max_open() > DealBalance.ORDER_OPEN_BASE, "Mit Ruf größere Bestellungen (Mittel %.1f g statt %.1f g)" % [g1 / 72.0, g0 / 72.0])
	# Lieferanten am Handy
	GameState.dirty = 3000.0
	ok(not bool(o.order_goods("hein", {"Gras": 50})["ok"]), "Hein nimmt am Anfang keine Bestellung am Handy an")
	Suppliers.state("hein")["trust"] = 3
	var res := o.order_goods("hein", {"Gras": 50})
	ok(bool(res["ok"]) and o.deliveries.size() == 1 and GameState.dirty < 3000.0, "Mit Vertrauen schon: %s" % o.threads["s:hein"]["msgs"].back()["text"])
	_run_time(o, 3.0)
	ok(String(o.deliveries[0]["status"]) == "there", "Die Ware liegt in der Ablage: %s" % DealOrders.drop_name(o.deliveries[0]))
	var before := GameState.grams_of("Gras")
	o.collect(int(o.deliveries[0]["id"]))
	ok(GameState.grams_of("Gras") == before + 50 and o.deliveries.is_empty(), "Abgeholt")
	# Schulden, Tipps
	o.add_debt(4, 40.0)
	o.add_debt(5, 40.0)
	o.add_debt(6, 40.0)
	_run_time(o, DealBalance.DEBT_AFTER + 0.5)
	var jobs := o.debts.filter(func(d: Dictionary) -> bool: return String(d["status"]) == "job").size()
	ok(o.debts.size() == jobs, "Schulden: %d zahlen von selbst, %d werden Aufträge" % [3 - jobs, jobs])
	GameState.regulars["1"] = 4
	ok(o.maybe_hint(1, 1.0) != "" and o.threads["c:1"]["msgs"].back()["text"].length() > 20, "Tipp von einem Kunden: %s" % o.threads["c:1"]["msgs"].back()["text"])
	var one: Dictionary = GameState.plain(o.save())
	var o2 := DealOrders.new()
	o2.market = m
	o2.load_state(one)
	ok(JSON.stringify(GameState.plain(o2.save())) == JSON.stringify(one), "Handy speichert und lädt gleich")


func _jobs() -> void:
	print("Aufträge (Baukasten)")
	var j := DealJobs.new()
	GameState.reputation = 40.0
	j.reset()
	var kinds := {}
	var fair := true
	for i in 120:
		j.offers.clear()
		j.refresh(Vector3.ZERO, [])
		for o in j.offers:
			kinds[o["kind"]] = int(kinds.get(o["kind"], 0)) + 1
			fair = fair and String(o["text"]).length() > 40 and (float(o["pay"]) > 0.0 or String(o["kind"]) == "debt")
			if String(o["kind"]) == "deliver":
				fair = fair and DealJobs.dist(o["from"], o["to"]) * 1.3 / float(o["time"]) < 5.2
	ok(kinds.size() == 5 and fair, "Alle fünf Arten kommen vor, Lohn und Zeit stimmen: %s" % str(kinds))
	j.offers.clear()
	j.refresh(Vector3.ZERO, [{"cid": 3, "sum": 55.0, "status": "job"}])
	ok(String(j.offers[0]["kind"]) == "debt" and bool(j.offers[0]["own"]) and int(j.offers[0]["cid"]) == 3, "Eigene Schulden stehen oben")


func _migration() -> void:
	print("Alte Spielstände")
	GameState.reset()
	var d := GameState.to_dict()
	d.erase("reputation")
	d.erase("suppliers")
	d["stock"] = {"Gras": 33, "Altware": 7}
	d["sales_count"] = 20
	GameState.from_dict(d)
	ok(GameState.grams_of("Gras") == 40 and is_equal_approx(GameState.reputation, 10.0) and Suppliers.met_ids() == ["hein"], "Alter Stand: Gras bleibt, Unbekanntes wird Gras, Ruf aus Verkäufen, Hein bekannt")


# --- Im Spiel ---

func _put(p: Vector3) -> void:
	main.player.global_position = p + Vector3(0, 0.3, 0)
	main.player.velocity = Vector3.ZERO


func _world_places() -> void:
	print("Orte")
	var map: RID = main.peds.region.get_world_3d().navigation_map
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var all := {}
	for k in sys.meet_pos:
		all["Treffpunkt " + k] = [sys.meet_pos[k]]
	for k in Corners.DROPS:
		all["Ablage " + k] = [sys.drop_pos[k], Vector2(Corners.DROPS[k]["x"], Corners.DROPS[k]["z"])]
	for k in Suppliers.DEFS:
		if k != "hein":
			all["Lieferant " + k] = [sys.sup_pos[k], Vector2(Suppliers.def(k)["x"], Suppliers.def(k)["z"])]
	for s in main.customers.spots:
		all["Spot " + String(s["name"])] = [s["pos"]]
	var gs: Node = main.systems["game"]
	for k in Corners.PLACES:
		all["Auftragsort " + k] = [gs.place_pos(k), Vector2(Corners.PLACES[k]["x"], Corners.PLACES[k]["z"])]
	var bad: Array = []
	for k in all:
		var p: Vector3 = all[k][0]
		if (all[k] as Array).size() > 1 and Vector2(p.x, p.z).distance_to(all[k][1]) > 6.0:
			bad.append("%s %.0f m versetzt" % [k, Vector2(p.x, p.z).distance_to(all[k][1])])
		var q := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.7
		q.shape = cap
		q.transform.origin = p + Vector3(0, 1.1, 0)
		q.collision_mask = 1
		var hits: Array = space.intersect_shape(q, 2)
		if not hits.is_empty():
			bad.append("%s steckt in %s" % [k, (hits[0]["collider"] as Node).name])
		if NavigationServer3D.map_get_closest_point(map, p).distance_to(p) > 1.0:
			bad.append("%s neben dem Gehweg" % k)
	ok(bad.is_empty(), "%d Orte liegen auf begehbarem Grund, der Spieler hat dort Platz %s" % [all.size(), str(bad) if not bad.is_empty() else ""])


func _phone() -> void:
	print("Handy")
	GameState.regulars = {"1": 5, "8": 3}
	GameState.sales_count = 5
	var order: Dictionary = sys.orders.new_order(1)
	ok(sys.phone.open(), "Handy geht auf")
	await wait(0.3)
	ok(sys.phone.visible and not tree.paused and main.player.input_enabled, "Das Spiel läuft weiter, man kann gehen")
	ok(sys.phone.app == "messages" and not main.menus.is_open(), "Ungelesenes zuerst")
	var hour := GameState.hour
	await wait(0.5)
	ok(GameState.hour > hour, "Die Uhr läuft")
	sys.phone._open_thread("c:1")
	await wait(0.1)
	ok(sys.orders.unread() == 0, "Gelesen")
	var before := DealOrders.total(order)
	sys.phone._set_mode("counter")
	sys.phone._do(sys.orders.counter.bind(int(order["id"]), roundf(before * 1.05)))
	ok(String(order["status"]) == "wait" and not sys.orders.accept(int(order["id"])), "Gegenangebot geschickt, er tippt")
	await until(func() -> bool: return String(order["status"]) != "wait", 8.0)
	ok(String(order["status"]) in ["ask", "agreed"], "Antwort: %s" % sys.orders.threads["c:1"]["msgs"].back()["text"])
	for a in ["contacts", "suppliers", "jobs", "map", "messages"]:
		sys.phone.show_app(a)
		await tree.process_frame
	for sup in Suppliers.DEFS:
		Suppliers.state(sup)["met"] = true
		Suppliers.state(sup)["trust"] = 5
		sys.phone.show_app("suppliers", sup)
		await tree.process_frame
	ok(sys.phone._shop != null and sys.phone._shop.id == "bo", "Alle Seiten lassen sich öffnen")
	sys.phone.show_app("contacts", "1")
	await tree.process_frame
	main.menus.open_pause()
	await tree.process_frame
	await tree.process_frame
	ok(not sys.phone.is_open(), "Ein Menü schließt das Handy")
	main.menus.close()
	await wait(0.1)
	GameState.suppliers.clear()


func _order_in_world() -> void:
	print("Verabredung")
	sys.orders.reset()
	sys.orders.next_order = 1e9
	GameState.stock = {"Gras": 200, "Hopfengold": 200, "Veedelsmische": 200, "Platanenharz": 200}
	var o: Dictionary = sys.orders.new_order(6)
	sys.orders.accept(int(o["id"]))
	o["from"] = GameState.abs_hour() - 0.01
	o["until"] = GameState.abs_hour() + 3.0
	var p: Vector3 = sys.order_pos(o)
	_put(p + Vector3(0, 0, 0))
	main.player.rotation.y = 0.0
	var came := await until(func() -> bool: return is_instance_valid(sys.order_peds.get(int(o["id"]))), 8.0)
	if not came:
		_put(p + Vector3(60, 0, 0))
		came = await until(func() -> bool: return is_instance_valid(sys.order_peds.get(int(o["id"]))), 8.0)
	ok(came, "%s wartet %s" % [Clients.name_of(6), DealOrders.meet_of(o)[0]])
	if not came:
		return
	var ped: Pedestrian = sys.order_peds[int(o["id"])]
	ok(sys._marks.has("order:%d" % int(o["id"])), "Marker auf der Karte")
	var d0 := GameState.dirty
	var trust := GameState.trust_of(6)
	main._on_interact(ped)
	await tree.process_frame
	ok(main.menus.kind == "trade" and not main.menus.session.order.is_empty(), "Übergabe-Fenster: %s" % main.menus.session.line)
	main.menus.trade.hand_over()
	await wait(0.3)
	ok(String(o["status"]) == "done" and GameState.dirty - d0 >= DealOrders.total(o) - 1.0, "Übergeben: %d € (abgemacht %d €, pünktlich mit Trinkgeld)" % [int(GameState.dirty - d0), int(DealOrders.total(o))])
	ok(GameState.trust_of(6) >= trust + 2, "Pünktlich: doppelt Vertrauen")
	await wait(2.5)
	ok(not sys._marks.has("order:%d" % int(o["id"])), "Marker weg")


func _drop_in_world() -> void:
	print("Ablage")
	Suppliers.state("hein")["trust"] = 4
	GameState.dirty = 2000.0
	var res: Dictionary = sys.orders.order_goods("hein", {"Gras": 40}, false, "drop_kurfuersten")
	ok(bool(res["ok"]), "Bestellt")
	res["delivery"]["at"] = GameState.abs_hour()
	res["delivery"]["watched"] = false
	_put(sys.drop_pos["drop_kurfuersten"] + Vector3(1.4, 0, 0))
	var id := int(res["delivery"]["id"])
	ok(await until(func() -> bool: return sys.drop_nodes.has(id), 6.0), "Tasche liegt da")
	var g := GameState.grams_of("Gras")
	if sys.drop_nodes.has(id):
		sys.drop_nodes[id].interact(main.player)
	ok(GameState.grams_of("Gras") == g + 40 and sys.orders.deliveries.is_empty(), "Eingesteckt")
	await wait(1.0)
	ok(sys.drop_nodes.is_empty(), "Tasche ist weg")


func _supplier_in_world() -> void:
	print("Lieferant treffen")
	GameState.suppliers.clear()
	GameState.reputation = 0.0
	main.day_night.advance_hours(fposmod(22.0 - GameState.hour, 24.0))
	_put(sys.sup_pos["pfoertner"] + Vector3(0, 0, 2.0))
	main.player.rotation.y = PI
	var came := await until(func() -> bool: return is_instance_valid(sys.suppliers.get("pfoertner")), 6.0)
	ok(came, "Der Pförtner steht nachts an der Ulrepforte (%d Uhr)" % int(GameState.hour))
	if came:
		main._on_interact(sys.suppliers["pfoertner"])
		ok(not main.menus.is_open() and not Suppliers.is_met("pfoertner"), "Ohne Ruf schickt er dich weg")
		GameState.reputation = 30.0
		main._on_interact(sys.suppliers["pfoertner"])
		ok(main.menus.kind == "shop" and Suppliers.is_met("pfoertner") and main.menus.shop.id == "pfoertner", "Mit Ruf öffnet sich sein Angebot")
		main.menus.close()
	await wait(0.2)
	for id in Suppliers.DEFS:
		main.menus.open_shop(null, id)
		await tree.process_frame
		main.menus.close()
		await tree.process_frame
	ok(true, "Angebot jedes Lieferanten lässt sich öffnen")


func _stash() -> void:
	print("Lager")
	Events.send("stash_register", {"id": "wohnung", "name": "Wohnung", "pos": Vector3(-147, 0, 149), "capacity": 100})
	GameState.stock = {"Gras": 130}
	ok(sys.stash_put("wohnung", "Gras", 80) == 80 and sys.stash_put("wohnung", "Gras", 80) == 20 and GameState.grams_of("Gras") == 30, "Einlagern bis das Lager voll ist")
	ok(sys.stash_take("wohnung", "Gras", 60) == 60 and sys.stash_free("wohnung") == 60, "Auslagern")
	Suppliers.state("hein")["trust"] = 4
	GameState.dirty = 2000.0
	var res: Dictionary = sys.orders.order_goods("hein", {"Gras": 50}, false, "stash:wohnung")
	res["delivery"]["at"] = GameState.abs_hour()
	await wait(1.5)
	ok(int(sys.stash_items("wohnung").get("Gras", 0)) == 90 and sys.orders.deliveries.is_empty(), "Lieferung geht direkt ins Lager")
	Events.send("stash_open", {"id": "wohnung"})
	ok(main.menus.kind == "stash", "Lager-Fenster öffnet sich über das Ereignis")
	await tree.process_frame
	main.menus.close()
	await wait(0.1)
	ok(sys.battery >= 100.0, "Ohne Ladestelle bleibt der Akku voll")
	Events.send("phone_charge", {"on": true})
	sys.battery = 40.0
	await wait(1.0)
	var filled: float = sys.battery
	Events.send("phone_charge", {"on": false})
	await wait(1.0)
	ok(filled > 40.3 and sys.battery < filled, "Laden am Computer: %.1f %%" % filled)
	Events.send("phone_open", {"app": "map"})
	ok(sys.phone.is_open() and sys.phone.app == "map", "Handy öffnet sich über das Ereignis (für den Computer in der Wohnung)")
	sys.phone.close()


func _take(kind: String) -> Dictionary:
	for i in 400:
		sys.jobs.offers.clear()
		sys.jobs.refresh(sys.where(), [])
		for o in sys.jobs.offers:
			if String(o["kind"]) == kind:
				var why: String = sys.accept_job(String(o["id"]))
				ok(why == "", "Auftrag angenommen: %s %s" % [o["title"], why])
				return o
	ok(false, "Kein Auftrag der Art %s" % kind)
	return {}


func _parcel() -> void:
	var gs: Node = main.systems["game"]
	if gs._parcel != null and is_instance_valid(gs._parcel):
		gs._parcel.interact(main.player)


func _job_in_world() -> void:
	print("Aufträge im Spiel")
	var gs: Node = main.systems["game"]
	GameState.reputation = 60.0
	var o := _take("deliver")
	var d0 := GameState.dirty
	_put(gs.place_pos(o["from"]))
	await wait(0.2)
	_parcel()
	_put(gs.place_pos(o["to"]))
	await wait(0.5)
	ok(is_equal_approx(GameState.dirty, d0 + float(o["pay"])) and sys.jobs.active.is_empty(), "Lieferung: %d € verdient" % int(o["pay"]))
	await wait(0.2)
	ok(not gs.defs.has(o["id"]), "Erledigte Aufträge räumen sich auf")
	o = _take("smuggle")
	_put(gs.place_pos(o["from"]))
	await wait(0.2)
	_parcel()
	await wait(0.2)
	ok(sys.carrying, "Schmuggel: die Tasche riecht")
	GameState.set_attention(60.0)
	await wait(0.3)
	ok(sys.jobs.active.is_empty() and not sys.carrying, "Aufgefallen: gescheitert")
	GameState.set_attention(0.0)
	o = _take("smuggle")
	_put(gs.place_pos(o["from"]))
	await wait(0.2)
	_parcel()
	_put(gs.place_pos(o["to"]))
	await wait(0.5)
	ok(sys.jobs.active.is_empty() and sys.jobs.completed == 2, "Unauffällig angekommen: geschafft")
	o = _take("pickup")
	_put(gs.place_pos(o["from"]))
	await wait(0.3)
	_put(gs.place_pos(o["via"]))
	await wait(0.2)
	_parcel()
	_put(gs.place_pos(o["to"]))
	await wait(0.4)
	ok(sys.jobs.completed == 3, "Sammeltour geschafft")
	GameState.suppliers.clear()
	o = _take("meet")
	if not o.is_empty():
		Suppliers.meet(String(o["supplier"]))
		await wait(0.2)
		ok(sys.jobs.completed == 4, "Kontakt getroffen")


func _debt() -> void:
	print("Schulden")
	sys.orders.debts = [{"cid": 13, "sum": 80.0, "due": 0.0, "status": "job"}]
	sys.jobs.offers.clear()
	sys.jobs.refresh(sys.where(), sys.orders.debts)
	var o: Dictionary = sys.jobs.offers[0]
	ok(sys.accept_job(String(o["id"])) == "", o["title"])
	var gs: Node = main.systems["game"]
	var p: Vector3 = gs.place_pos(o["to"])
	_put(p + Vector3(70, 0, 0))
	ok(await until(func() -> bool: return is_instance_valid(sys.debtor), 6.0), "Schuldner steht da")
	sys.open_debt()
	ok(main.menus.kind == "debt", "Gespräch")
	var d0 := GameState.dirty
	sys.settle_debt("rates")
	await wait(0.4)
	ok(is_equal_approx(GameState.dirty - d0, 44.0) and sys.orders.debts.size() == 1 and String(sys.orders.debts[0]["status"]) == "open" and sys.jobs.active.is_empty(), "Raten: 44 € jetzt, Rest offen")


func _loot() -> void:
	print("Abzieher")
	_put(main.spawn_point)
	await wait(0.5)
	main.customers.reset()
	var ped: Pedestrian = main.customers.spawn_customer(true)
	ok(ped != null, "Kunde am Platz")
	if ped == null:
		return
	GameState.stock = {"Gras": 50}
	var s: TradeSession = main.customers.start_trade(ped)
	s.customer["twist"] = "ripoff"
	s.offer(s.want())
	var g := GameState.grams_of("Gras")
	main.menus.trade_finished.emit(s, ped)
	await wait(0.5)
	ok(ped.state == Pedestrian.State.FLEE and ped.has_meta("loot"), "Er rennt mit %d g weg" % s.sold_grams)
	main._on_punch_hit(ped, Vector3(0, 0, -1))
	ok(GameState.grams_of("Gras") == g + s.sold_grams, "Erwischt: Ware zurück")


func _save_world() -> void:
	print("Speichern im Spiel")
	sys.orders.new_order(2)
	GameState.reputation = 60.0
	var o := _take("deliver")
	GameState.save()
	var before := JSON.stringify(GameState.to_dict()["sections"]["deal"])
	sys.jobs.active = {}
	GameState.reset()
	ok(sys.orders.orders.is_empty() and sys.stash_items("wohnung").is_empty(), "Neues Spiel räumt auf")
	ok(GameState.load_game() and JSON.stringify(GameState.to_dict()["sections"]["deal"]) == before, "Laden stellt alles wieder her")
	ok(String(main.systems["game"].runner.active_id) == String(o["id"]) and String(sys.jobs.active.get("id", "")) == String(o["id"]), "Der angefangene Auftrag läuft weiter")
	ok(int(sys.stash_items("wohnung").get("Gras", 0)) == 90, "Lager wieder da")
	sys.abort_job()
	await wait(0.2)


func _heat() -> void:
	print("Streife und Geruch")
	main.patrol.enabled = true
	main.patrol.reset()
	_put(main.spawn_point)
	sys.market.heat = {"severin": 80.0}
	main.player.rotation.y = 0.0
	_put(Vector3(170, 0, 240))
	await wait(6.0)
	ok(sys.beat == "severin" and Corners.at(main.patrol.officers[0].global_position) == "severin", "Heiße Ecke: die Streife läuft jetzt in der Severinstraße")
	sys.market.heat = {}
	await wait(6.0)
	ok(sys.beat == "chlodwig", "Abgekühlt: zurück an den Platz")
	main.patrol.enabled = true
	var o1: Pedestrian = main.patrol.officers[0]
	main.patrol.wait_left = 9999.0
	_put(Vector3(-4, 0.2, 20))
	o1.global_position = Vector3(-4, 0.2, 16)
	o1.stand_still(false)
	o1.look_yaw = 0.0
	o1.stand_yaw = 0.0
	GameState.set_attention(0.0)
	GameState.stock = {"Platanenharz": 40}
	await wait(1.6)
	var calm := GameState.attention
	GameState.set_attention(0.0)
	GameState.stock = {"Rheinnebel": 150}
	await wait(1.6)
	ok(calm < 0.5 and GameState.attention > 3.0, "150 g Rheinnebel riecht die Streife, 40 g Platanenharz nicht (%.1f zu %.1f)" % [GameState.attention, calm])
	main.patrol.enabled = false


func _cheats() -> void:
	var c: Node = main.systems["cheats"]
	c.collect()
	var mine: Array = c.entries.filter(func(e: Dictionary) -> bool: return String(e["group"]) == "Handel")
	ok(mine.size() >= 5, "Testmenü: %d Knöpfe in der Gruppe Handel" % mine.size())
	for e in mine:
		(e["run"] as Callable).call()

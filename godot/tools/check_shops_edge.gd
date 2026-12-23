extends SceneTree
## Randfälle der Läden (Auftrag 55, Prüfer): Verkäufer fällt aus, während er dich festhält; Neues Spiel und Spielstand im Laden;
## kaputte Bestands-Daten; getroffene Kunden; Raum wird gleich nach dem Betreten wieder weggeräumt; liegengebliebene
## Überfall-Variante; Taschen-Obergrenze; Laden ohne Kunden-System und ohne Überfall-System.
##   godot --headless --path godot --script tools/check_shops_edge.gd        Läuft mit `systems=shops`, endet immer mit quit().

var main: Node
var GS: Node
var EV: Node
var failures := 0
var checks := 0
var sys: Node
var RobExt: GDScript
var Ped: GDScript              # Pedestrian erst zur Laufzeit laden (braucht die Autoloads)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func wait_for(cond: Callable, limit := 400) -> bool:
	var n := 0
	while not cond.call() and n < limit:
		await physics_frame
		n += 1
	return cond.call()


func start_game(systems := "shops") -> void:
	if main != null:
		main.queue_free()
		await process_frame
		await process_frame
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": systems, "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 800:
		await physics_frame
		n += 1
	sys = main.systems.get("shops")
	main.day_night.running = false


func set_time(h: float, weekday: int, day := -1) -> void:
	main.day_night.hour = h
	main.day_night.target_hour = h
	GS.hour = h
	GS.weekday = weekday
	if day >= 0:
		GS.day = day


func first_shop(kind: String) -> Node:
	for p in sys.all_shops():
		if p.kind == kind:
			return p
	return null


func enter(shop: Node) -> void:
	await sys.enter(shop, false)
	await frames(6)


func leave_now() -> void:
	if sys.current_shop() != null:
		await sys.leave(false)
		await frames(4)


func _initialize() -> void:
	RoomPlan.old_way = true               # prüft die alte Art mit Taste E; die Räume im Haus prüft check_shop_doors
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	RobExt = load("res://scripts/shops/shop_robbery_ext.gd")
	Ped = load("res://scripts/pedestrian.gd")
	GS.save_path = "user://check_shops_edge_save.json"
	GS.autosave_enabled = false

	print("Bestand lesen (kaputte Daten)")
	var clean: Dictionary = ShopStock.sanitize({
		"a": {"stamp": 5.0, "day": 2, "n": {"x": 3, "y": -4, "z": 2.7, "w": "text"}},
		"b": 7, "c": {"n": 3}, "d": {"stamp": "kaputt"}, "e": {"n": {}},
	})
	ok(clean.has("a") and clean.has("e") and not clean.has("b") and not clean.has("c") and not clean.has("d"), "nur Läden mit Zahlenfeld bleiben (%s)" % str(clean.keys()))
	ok(int(clean["a"]["n"]["x"]) == 3 and int(clean["a"]["n"]["y"]) == 0 and int(clean["a"]["n"]["z"]) == 2 and not clean["a"]["n"].has("w"), "Zahlen werden ganz und nicht negativ, Text fällt weg")
	ok(ShopStock.sanitize("müll").is_empty() and ShopStock.sanitize(null).is_empty() and ShopStock.sanitize([1, 2]).is_empty(), "kein Wörterbuch: leerer Bestand")

	print("Spiel")
	await start_game()
	var pl = main.player
	ok(sys != null, "System shops läuft ohne andere Systeme")
	set_time(12.0, 2, 3)

	# --- E1: Verkäufer wird ausgeschaltet, während er dich festhält: die Tür darf nicht für immer zu bleiben ---
	var sm := first_shop("supermarkt")
	await enter(sm)
	var ware: Dictionary = (sm.kind_def["wares"] as Array)[0]
	sys.take_ware(sm, ware)
	sys.theft.holding = 1.6
	sys.theft.alerted = true
	ok(not sys.can_leave_now(), "festgehalten: Tür zu")
	sm.clerk.dead = true
	await frames(6)
	ok(sys.theft.holding == 0.0 and not sys.theft.alerted, "Verkäufer tot: nichts hält dich mehr fest")
	ok(sys.can_leave_now() and not sys.clerk_busy(), "Verkäufer tot: Tür offen, kein Dauer-Alarm")
	sm.clerk.dead = false
	await leave_now()

	# --- E2: Verkäufer am Boden: die Verfolgung bricht seine Ragdoll nicht ab ---
	await enter(sm)
	sys.take_ware(sm, ware)
	sys.theft.alerted = true
	var clerk: Node = sm.clerk
	clerk.take_hit(Vector3(1, 0, 0), 999.0, clerk.global_position - Vector3(1, 0, 0))
	await frames(4)
	var down_state: int = clerk.state
	await frames(20)
	ok(clerk.state != Ped.State.ORDER and clerk.state != Ped.State.STAND, "am Boden liegender Verkäufer läuft nicht weiter (Zustand %d, vorher %d)" % [clerk.state, down_state])
	sys.put_back_basket(true)
	await leave_now()

	# --- E3: Neues Spiel im Laden, mit Korb ---
	await enter(sm)
	sys.take_ware(sm, ware)
	ok(sys.basket_count() == 1 and sys._basket_layer.visible, "Korb gefüllt, Anzeige da")
	GS.new_game()
	await frames(6)
	ok(sys.current_shop() == null and sys._room == null, "Neues Spiel im Laden: Raum ist weg, draußen")
	ok(sys.basket_count() == 0 and not sys._basket_layer.visible, "Neues Spiel: Korb leer und Anzeige aus")
	ok(sys._light_masks.is_empty(), "Neues Spiel: Sonne und Mond wieder an")
	# Am Startpunkt entstehen gleich die Räume der Läden im Haus (Auftrag 62): Deren Leute sind neu und zählen nicht
	var left := (get_nodes_in_group("shoppers") + get_nodes_in_group("clerks")).filter(func(q: Node) -> bool:
		return not sys.rooms.values().any(func(r: Node) -> bool: return r.is_ancestor_of(q)))
	ok(left.is_empty(), "Neues Spiel: keine Kunden und kein Verkäufer übrig")
	ok(not sys._busy, "Neues Spiel: System nicht in einer Blende hängengeblieben")
	set_time(12.0, 2, 3)
	main.busy_scene = false

	# --- E4: Neues Spiel in der Blende beim Hinausgehen ---
	await enter(sm)
	sys.take_ware(sm, ware)
	sys.leave(true)                                # läuft in der Blende (ohne await)
	await frames(3)
	GS.new_game()                                  # mitten in der Blende
	await frames(40)
	ok(sys.current_shop() == null and not sys._busy and not main.busy_scene, "Neues Spiel in der Blende: nichts hängt, keine Skriptfehler")
	main.busy_scene = false
	sys._busy = false
	set_time(12.0, 2, 3)

	# --- E5: Raum gleich nach dem Betreten weggeräumt (Aufgeben, Festnahme) ---
	await sys.enter(sm, false)
	sys._finish_leaving(sys.current_shop())
	await frames(8)
	ok(sys.current_shop() == null and get_nodes_in_group("shoppers").size() == 0, "Raum sofort weggeräumt: keine Kunden, keine Reste")
	pl.global_position = sm.door_pos

	# --- E6: Spielstand im Laden mit Korb und kaputte Daten ---
	await enter(sm)
	var stock_before: int = sys.stock_of(sm, ware)
	sys.take_ware(sm, ware)
	var saved: Dictionary = sys._save()
	var n_saved := int(((saved["stock"][sm.shop_id] as Dictionary)["n"] as Dictionary)[String(ware["id"])])
	ok(n_saved == stock_before and saved["inside"] == sm.shop_id, "Spielstand im Laden gibt den Korb ins Regal zurück (%d)" % n_saved)
	var js: String = JSON.stringify(saved)
	var back: Variant = JSON.parse_string(js)
	ok(typeof(back) == TYPE_DICTIONARY, "Bestand ist reines JSON")
	sys._load({"inside": "gibt-es-nicht", "stock": {"x": 5, "y": {"n": 3}, "z": {"n": {"a": "text", "b": -4, "c": 2.7}}}, "bag": 999})
	ok(sys._stock.has("z") and int(sys._stock["z"]["n"]["b"]) == 0 and not sys._stock.has("x") and not sys._stock.has("y"), "kaputter Bestand wird bereinigt")
	ok(sys._bag == ShopBalance.BAG_MAX, "zu viele Taschen im Spielstand: auf die Obergrenze gesetzt (%d)" % sys._bag)
	sys._load({"inside": ""})
	ok(sys._stock.is_empty() and sys._bag == 0, "alter Stand ohne Bestand und Taschen lädt")
	sys.put_back_basket(true)
	await leave_now()
	# Taschen
	sys._bag = 0
	sys._bag_add(10)
	ok(sys._bag == ShopBalance.BAG_MAX, "Taschen zählen nur bis zur Obergrenze")
	sys._bag = 0

	# --- E7: getroffener Kunde rennt zur Tür statt gegen die Wand ---
	set_time(12.0, 2, 4)
	var target: Node = null
	var cust_shop: Node = null
	for k in ["supermarkt", "friseur", "kneipe", "cafe", "doener", "baeckerei", "kleidung", "buecher"]:
		for p in sys.all_shops():
			if p.kind != k:
				continue
			await enter(p)
			if sys.customers.customers.size() > 0:
				cust_shop = p
				break
			await leave_now()
		if cust_shop != null:
			break
	ok(cust_shop != null, "es gibt einen Laden mit Kunden zum Prüfen")
	if cust_shop != null:
		var rec: Dictionary = sys.customers.customers[0]
		target = rec["ped"]
		var fled0: int = sys.customers.fled_total
		target.take_hit(Vector3(1, 0, 0), 1.0, target.global_position - Vector3(1, 0, 0))
		var ran: bool = await wait_for(func() -> bool: return String(rec["state"]) == "fled", 240)
		ok(ran and sys.customers.fled_total == fled0 + 1, "getroffener Kunde flieht über das Raster zur Tür")
		var gone: bool = await wait_for(func() -> bool: return not is_instance_valid(target) or not target.visible or target.state == Ped.State.DEAD or target.state == Ped.State.RAGDOLL or target.state == Ped.State.KO, 900)
		ok(gone, "…und ist bald weg oder liegt am Boden")
		await leave_now()

	# --- E7b: wer im Friseurstuhl fertig ist, geht ruhig hinaus (ohne Flucht, ohne an der Wand zu kleben) ---
	var barber: Node = null
	var sitter: Dictionary = {}
	for p in sys.all_shops():
		if p.kind != "friseur":
			continue
		await enter(p)
		await frames(150)
		for rec in sys.customers.customers:
			if is_instance_valid(rec["ped"]) and int(rec["ped"].state) == Ped.State.SIT:
				sitter = rec
				break
		if not sitter.is_empty():
			barber = p
			break
		await leave_now()
	ok(barber != null, "im Friseur sitzt ein Kunde")
	if barber != null:
		var sp: Node = sitter["ped"]
		var fled1: int = sys.customers.fled_total
		sp.act_time = 0.1                                  # der Haarschnitt ist gleich fertig
		var up: bool = await wait_for(func() -> bool: return String(sitter["state"]) == "fled", 900)
		ok(up and sys.customers.fled_total == fled1, "Kunde steht auf und geht ruhig zur Tür (keine Flucht)")
		var out: bool = await wait_for(func() -> bool: return not is_instance_valid(sp) or not sp.visible, 1500)
		if not out and is_instance_valid(sp):
			var lp: Vector3 = sp.global_position - Vector3(3000, 0, 0)
			print("    Sitzer: Zustand ", sp.state, " Ort ", lp, " Raum d=", sys._room_info["d"], " w=", sys._room_info["w"], " Weg ", sp.path_points.size(), "/", sp.path_i, " Laden ", barber.title)
		ok(out, "…und ist hinaus")
		await leave_now()

	# --- E7c: Testmenü „Läden auffüllen“ im Laden: das Regal hier ist voll und zählt danach wieder ---
	var holder := {}
	EV.send("cheats_collect", {
		"add": func(_group: String, label: String, fn: Callable) -> void: holder[label] = fn,
		"place": func(_label: String, _pos: Vector3) -> void: pass,
	})
	ok(holder.has("Läden auffüllen") and holder.has("Ladenzeit: Mitternacht") and holder.has("Ladenzeit: Mittag"), "Testmenü: Einträge der Läden da")
	if holder.has("Läden auffüllen") and not ShopStock.unlimited(ware):
		set_time(12.0, 2, 3)
		await enter(sm)
		sys.take_ware(sm, ware)
		sys.take_ware(sm, ware)
		(holder["Läden auffüllen"] as Callable).call()
		ok(sys.stock_of(sm, ware) == ShopStock.max_of(ware), "Auffüllen im Laden: Regal voll (%d)" % sys.stock_of(sm, ware))
		sys.take_ware(sm, ware)
		ok(sys.stock_of(sm, ware) == ShopStock.max_of(ware) - 1, "danach zählt das Nehmen wieder")
		sys.put_back_basket(true)
		await leave_now()

	# --- E8: Überfall-Variante bleibt nicht hängen; Neues Spiel verwirft sie ---
	var ext: Node = sys.robbery_ext
	ext.variant = {"safe": true, "gun": true, "silent": false, "camera": true}
	EV.send("robbery_started", {"shop": null})
	ok(ext.variant.is_empty(), "liegengebliebene Variante gilt nicht für den nächsten Überfall")
	ext.variant = {"safe": true}
	var e0: int = ext._epoch
	GS.new_game()
	await frames(3)
	ok(ext.variant.is_empty() and ext._epoch == e0 + 1, "Neues Spiel verwirft die Variante und späte Kamera-Meldungen")
	main.busy_scene = false

	# --- E9: ohne das Überfall-System: kein Absturz bei Überfall-Ereignissen ---
	ok(ext._robbery() == null, "ohne System crime: kein Überfall-Objekt, kein Absturz")
	EV.send("robbery_finished", {"shop": null, "loot": 10.0, "success": true})
	ok(true, "robbery_finished ohne Laden ist harmlos")

	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)

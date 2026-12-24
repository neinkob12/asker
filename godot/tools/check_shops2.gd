extends SceneTree
## Prüft die Läden, zweiter Teil (Auftrag 55): mindestens 55 betretbare Läden, Kunden im Raum (0 bis 3, Gruppe shoppers),
## Regale und Korb (nehmen, bezahlen, Bestand, Nachfüllen), Ladendiebstahl (bemerkt und unbemerkt, Verkäufer packt zu),
## Reaktion der Kunden auf Schüsse, Feiertag und Ladenschluss (Rollgitter, Eingangslicht, Hinauskomplimentieren), Bank
## (Geldautomat, nicht überfallbar) und die Überfall-Varianten (fest gewürfelt).
##   godot --headless --path godot --script tools/check_shops2.gd        Läuft nur mit `systems=shops`, endet immer mit quit().

var main: Node
var GS: Node
var EV: Node
var failures := 0
var checks := 0
var sys: Node
var RobExt: GDScript            # Klassen mit Autoload-Zugriff erst zur Laufzeit laden (beim Übersetzen des Prüfskripts gibt es sie noch nicht)
var Cust: GDScript
var shelf_script: GDScript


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


## Die Verkäufer-Theke hat einen Weg: stelle den Spieler an einen Punkt im Raum (lokal) und schaue zu `look_at` (lokal).
func stand_in_room(local: Vector3, look_at: Vector3) -> void:
	var pl = main.player
	var o := Vector3(3000, 0, 0)
	pl.global_position = o + Vector3(local.x, 0.1, local.z)
	pl.velocity = Vector3.ZERO
	var d := look_at - local
	pl.rotation.y = atan2(-d.x, -d.z)
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0


## Stellt den Spieler vor die Theke und lässt ihn den Verkäufer ansehen (frei laut Wegprobe der Räume).
func face_clerk(shop: Node) -> void:
	var pl = main.player
	pl.global_position = shop.counter_pos * Vector3(1, 0, 1) + Vector3(0, 0.1, 1.05).rotated(Vector3.UP, float(sys._room_info.get("counter_yaw", 0.0)))
	pl.velocity = Vector3.ZERO
	var to_clerk: Vector3 = shop.clerk.global_position - pl.global_position
	pl.rotation.y = atan2(-to_clerk.x, -to_clerk.z)
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	await frames(10)


func spot_for(ware_name: String) -> Node:
	for c in sys._room.get_children():
		if c.get_script() == shelf_script and String(c.ware.get("name", "")) == ware_name:
			return c
	return null


func _initialize() -> void:
	RoomPlan.old_way = true               # prüft die alte Art mit Taste E; die Räume im Haus prüft check_shop_doors
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	RobExt = load("res://scripts/shops/shop_robbery_ext.gd")
	Cust = load("res://scripts/shops/shop_customers.gd")
	shelf_script = load("res://scripts/shops/shelf_spot.gd")
	GS.save_path = "user://check_shops2_save.json"
	GS.autosave_enabled = false

	print("Daten")
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://data/shops.json"))
	var kinds_doc = JSON.parse_string(FileAccess.get_file_as_string("res://data/shop_kinds.json"))
	var enter_n := 0
	var kinds := {}
	for s in doc["shops"]:
		if bool(s.get("enterable", false)):
			enter_n += 1
			kinds[String(s["kind"])] = true
	ok(enter_n >= 55, "mindestens 55 betretbare Läden (%d)" % enter_n)
	ok(kinds.size() >= 20, "mindestens 20 Arten betretbar (%d)" % kinds.size())
	var wares_ok := true
	for k in kinds_doc["kinds"]:
		for w in k.get("wares", []):
			if not (w.has("id") and w.has("name") and w.has("price") and w.has("heal") and w.has("kind") and w.has("stock")):
				wares_ok = false
	ok(wares_ok, "jede Ware hat Kennung, Name, Preis, Heilung, Art und Bestand")
	var variants_a: Dictionary = RobExt.roll("laden-1", "spaeti", 5, 20.0)
	ok(variants_a == RobExt.roll("laden-1", "spaeti", 5, 20.0), "Überfall-Varianten sind fest gewürfelt")
	var distinct := {}
	for i in 40:
		distinct[str(RobExt.roll("laden-%d" % i, "spaeti", 3, 21.0))] = true
	ok(distinct.size() >= 4, "Überfall-Varianten wechseln von Laden zu Laden (%d Mischungen)" % distinct.size())
	ok(RobExt.roll("x", "bank", 1, 1.0)["safe"] == false, "Tresor nur in Arten mit Tresor")
	ok(Cust.customer_count("a", "kneipe", 3, 13.0) == Cust.customer_count("a", "kneipe", 3, 13.0), "Kundenzahl ist fest gewürfelt")
	var maxn := 0
	var minn := 9
	for i in 60:
		var n: int = Cust.customer_count("l%d" % i, "supermarkt", i, float(i % 24))
		maxn = maxi(maxn, n)
		minn = mini(minn, n)
	ok(minn >= 0 and maxn <= 3 and maxn >= 2, "Kundenzahl liegt zwischen 0 und 3 (%d bis %d)" % [minn, maxn])
	ok(Cust.hour_factor("supermarkt", 3.0) < Cust.hour_factor("supermarkt", 12.0), "nachts weniger Kunden als mittags")
	ok(ShopStock.max_of({"stock": 4}) == 4 and ShopStock.unlimited({"stock": 99}), "Bestand: Höchstzahl und unbegrenzt")

	print("Spiel")
	await start_game()
	var pl = main.player
	ok(sys != null and sys.all_shops().size() == enter_n, "System shops läuft mit %d Läden" % sys.all_shops().size())
	ok(sys.is_holiday(ShopBalance.HOLIDAY_OFFSET) and not sys.is_holiday(ShopBalance.HOLIDAY_OFFSET + 1), "Feiertag nach Regel")

	# --- Kunden ---
	set_time(12.0, 2, 3)
	var cust_total := 0
	var cust_ok := true
	var kinds_with := {}
	for k in ["supermarkt", "cafe", "friseur", "spaeti", "kneipe", "apotheke", "doener"]:
		var sh := first_shop(k)
		if sh == null:
			continue
		await enter(sh)
		var list: Array = sys.customers.customers
		cust_total += list.size()
		if list.size() > 0:
			kinds_with[k] = true
		if list.size() > 3:
			cust_ok = false
			print("    zu viele Kunden in ", k)
		for rec in list:
			var ped: Node = rec["ped"]
			if not (ped.is_in_group("shoppers") and not ped.is_in_group("pedestrians") and ped.get_parent() == sys._room):
				cust_ok = false
				print("    falsche Gruppe/Eltern in ", k)
			var lp: Vector3 = ped.global_position - Vector3(3000, 0, 0)
			var d: float = float(sys._room_info["d"])
			if Vector2(lp.x, lp.z).distance_to(Vector2(0.0, d / 2.0 - 1.4)) < 0.9:
				cust_ok = false
				print("    Kunde am Erscheinungspunkt in ", k, " ", lp)
		await leave_now()
	ok(cust_ok, "Kunden: höchstens drei, Gruppe shoppers, nicht pedestrians, nicht am Erscheinungspunkt")
	ok(cust_total >= 3 and kinds_with.size() >= 2, "mittags stehen Kunden in den Läden (%d in %d Arten)" % [cust_total, kinds_with.size()])
	# Nachts im Späti und mit dem Laden aus der Gruppe nach dem Verlassen
	ok(get_nodes_in_group("shoppers").size() == 0, "nach dem Verlassen sind alle Kunden weg")

	# Friseur: Kunden sitzen auf den Stühlen (Zustand SIT = 10 in Pedestrian.State)
	var seated := 0
	var barbers := 0
	for p in sys.all_shops():
		if p.kind != "friseur":
			continue
		barbers += 1
		await enter(p)
		await frames(150)
		for rec in sys.customers.customers:
			if is_instance_valid(rec["ped"]) and int(rec["ped"].state) == 10:
				seated += 1
		await leave_now()
	ok(barbers >= 2 and seated >= 1, "im Friseur sitzen Kunden auf den Stühlen (%d in %d Läden)" % [seated, barbers])

	# --- Regale, Korb, Bestand ---
	var ap := first_shop("apotheke")
	ok(ap != null, "es gibt eine Apotheke")
	await enter(ap)
	var spots := 0
	for c in sys._room.get_children():
		if c.get_script() == shelf_script:
			spots += 1
	ok(spots >= 2, "Apotheke hat Warenfächer (%d)" % spots)
	var plaster := spot_for("Pflaster")
	ok(plaster != null, "Fach mit Pflaster")
	var ware: Dictionary = plaster.ware
	var stock0: int = sys.stock_of(ap, ware)
	ok(stock0 >= 1 and stock0 <= ShopStock.max_of(ware), "Pflaster ist im Bestand (%d)" % stock0)
	ok(plaster.interact_hint(pl).begins_with("E  Pflaster nehmen"), "Hinweis am Regal: %s" % plaster.interact_hint(pl))
	# Blick auf das Fach: Strahl trifft den ShelfSpot
	var sp_pos: Vector3 = plaster.global_position
	var front: Vector3 = Vector3(sin(plaster.rotation.y), 0.0, cos(plaster.rotation.y))
	pl.global_position = Vector3(sp_pos.x, 0.1, sp_pos.z) + front * 1.0
	pl.velocity = Vector3.ZERO
	var dd: Vector3 = sp_pos - pl.global_position
	pl.rotation.y = atan2(-dd.x, -dd.z)
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	await frames(10)
	ok(pl.focus.begins_with("E  ") and pl.focus.contains("nehmen"), "Spieler sieht das Fach (%s)" % pl.focus)
	EV.clear_history()
	GS.health = 50.0
	GS.dirty = 100.0
	GS.clean = 0.0
	ok(sys.take_ware(ap, ware), "Pflaster in den Korb")
	ok(sys.basket_count() == 1 and sys.stock_of(ap, ware) == stock0 - 1, "Korb 1, Bestand sinkt um eins")
	ok(absf(GS.dirty - 100.0) < 0.001, "genommen heißt noch nicht bezahlt")
	var cl: Node = ap.clerk
	var talk: Variant = cl.get_meta("interactable")
	ok(String(talk.interact_hint(pl)).begins_with("E  Bezahlen"), "Verkäufer: %s" % talk.interact_hint(pl))
	GS.dirty = 0.0
	GS.clean = 100.0
	var sum: float = sys.basket_total()
	ok(sys.checkout(ap), "Bezahlen mit sauberem Geld")
	ok(absf(GS.clean - (100.0 - sum)) < 0.01 and sys.basket_count() == 0, "Preis vom sauberen Geld abgezogen, Korb leer")
	ok(EV.count("bandage_used") == 1 and EV.count("shop_bought") == 1, "Ereignisse bandage_used und shop_bought")
	# Zu wenig Geld
	GS.dirty = 0.0
	GS.clean = 0.0
	sys.take_ware(ap, ware)
	ok(not sys.checkout(ap) and sys.basket_count() == 1, "ohne Geld kein Bezahlen, Ware bleibt im Korb")
	sys.put_back_basket(true)
	ok(sys.basket_count() == 0 and sys.stock_of(ap, ware) == stock0 - 1, "zurückgelegt: Bestand wie vorher")
	# Ausverkauft
	var guard := 0
	while sys.stock_of(ap, ware) > 0 and guard < 30:
		sys.take_ware(ap, ware)
		if sys.basket_count() >= sys.basket_max():
			sys._basket.clear()
		guard += 1
	var sold_out: bool = sys.stock_of(ap, ware) == 0
	ok(sold_out and not sys.take_ware(ap, ware), "ausverkauft: nichts mehr zu nehmen")
	ok(plaster.interact_hint(pl).contains("ausverkauft"), "Hinweis sagt ausverkauft")
	sys._basket.clear()
	await leave_now()
	# Nachfüllen über Spielstunden
	GS.day += 0
	set_time(float(GS.hour), GS.weekday)
	var st: Dictionary = sys._stock[ap.shop_id]
	st["stamp"] = float(GS.day) * 24.0 + float(GS.hour) - ShopBalance.STOCK_RESTOCK_HOURS * 2.1
	await enter(ap)
	ok(sys.stock_of(ap, ware) >= 2, "nach %d Spielstunden ist das Regal wieder gefüllt (%d)" % [int(ShopBalance.STOCK_RESTOCK_HOURS * 2.1), sys.stock_of(ap, ware)])
	# Bank: Automat, kein Einkauf, nicht überfallbar
	await leave_now()
	var bank := first_shop("bank")
	ok(bank != null, "es gibt eine Bank")
	if bank != null:
		await enter(bank)
		var atm := false
		for c in sys._room.get_children():
			if c.get_script() == shelf_script and c.action.is_valid():
				atm = true
		ok(atm, "Geldautomat in der Bank ansprechbar")
		sys.open_buy(bank)
		await frames(3)
		ok(not main.menus.is_open(), "Bank: nichts zu kaufen, kein Fenster")
		ok("bank" in CrimeBalance.NOT_ROBBABLE, "Bank ist nicht überfallbar")
		await leave_now()

	# --- Ladendiebstahl ---
	var sk := first_shop("getraenke")
	await enter(sk)
	var swares: Array = sk.kind_def["wares"]
	var w0: Dictionary = swares[0]
	var drink := w0
	var dp := Vector3(0.0, 0.0, float(sys._room_info["d"]) / 2.0 - 1.4)
	# unbemerkt: Verkäufer schaut weg
	sys.customers._clerk_turned_for = 20.0
	sys.take_ware(sk, drink)
	stand_in_room(Vector3(0.0, 0.0, float(sys._room_info["d"]) / 2.0 - 1.0), Vector3(0, 0, float(sys._room_info["d"]) / 2.0))
	await frames(10)
	ok(not sys.customers.clerk_sees(pl.global_position), "Verkäufer schaut weg: sieht den Spieler nicht")
	ok(not sys.theft.alerted, "unbemerkt: kein Alarm im Raum")
	EV.clear_history()
	var stock_theft: int = sys.stock_of(sk, drink)
	await sys.leave(false)
	await frames(4)
	var crime_quiet := false
	var seen_flag := true
	for h in EV.history:
		if h[0] == &"crime" and String(h[1]["kind"]) == "theft":
			crime_quiet = float(h[1]["severity"]) <= ShopBalance.THEFT_SEVERITY_QUIET + 0.1
		if h[0] == &"shop_theft":
			seen_flag = bool(h[1]["seen"])
	ok(crime_quiet and not seen_flag, "Unbemerkt: Ereignis crime theft mit kleiner Stärke, shop_theft seen=false")
	ok(sys.basket_count() == 0 and sys.stock_of(sk, drink) == stock_theft, "Ware ist weg (nicht zurück im Regal)")
	# bemerkt: Verkäufer sieht her, packt zu
	await enter(sk)
	sys.take_ware(sk, drink)
	sys.customers._clerk_turned_for = 0.0
	sys.customers._clerk_turn_in = 999.0
	stand_in_room(Vector3(0.0, 0.0, float(sys._room_info["d"]) / 2.0 - 1.0), Vector3(0, 0, float(sys._room_info["d"]) / 2.0))
	GS.health = 80.0
	EV.clear_history()
	var cl2: Node = sk.clerk
	var seen_clerk: bool = await wait_for(func() -> bool:
		sys.customers._clerk_turned_for = 0.0
		return sys.theft.alerted or sys.theft.grabs > 0, 200)
	ok(seen_clerk, "Verkäufer sieht den Dieb nahe der Tür und wird aufmerksam")
	var before := [GS.health]             # Stand kurz vor dem Zupacken (bis dahin heilt der Spieler von selbst)
	var grabbed: bool = await wait_for(func() -> bool:
		pl.global_position = Vector3(3000.0, 0.1, float(sys._room_info["d"]) / 2.0 - 1.0)
		pl.velocity = Vector3.ZERO
		if sys.theft.grabs == 0:
			before[0] = GS.health
		return sys.theft.grabs > 0, 500)
	ok(grabbed, "er läuft hin und packt zu")
	ok(sys.basket_count() == 0 and sys.stock_of(sk, drink) >= stock_theft + 0, "Ware zurück im Regal (Korb leer)")
	ok(GS.health < float(before[0]) - 1.0 or sys.theft._bat_t >= 0.0, "Schubser kostet Gesundheit")
	ok(not sys.can_leave_now() or sys.theft.holding <= 0.0, "beim Festhalten ist die Tür kurz zu")
	await frames(120)
	# bemerkt und mit Ware hinaus: Alarm
	sys.take_ware(sk, drink)
	sys.theft.alerted = true
	EV.clear_history()
	await sys.leave(false)
	await frames(4)
	var seen_hit := false
	var alarm := false
	for h in EV.history:
		if h[0] == &"shop_theft" and bool(h[1]["seen"]):
			seen_hit = true
		if h[0] == &"alarm":
			alarm = true
	ok(seen_hit, "bemerkter Diebstahl wird als gesehen gemeldet")
	ok(alarm == (float(drink["price"]) >= ShopBalance.THEFT_ALARM_VALUE), "Alarm nur bei hohem Warenwert (Preis %.2f)" % float(drink["price"]))

	# --- Kunden reagieren auf Schüsse ---
	set_time(12.0, 2, 3)
	var crowd_shop: Node = null
	for k in ["supermarkt", "cafe", "friseur", "doener", "kneipe", "baeckerei"]:
		var s2 := first_shop(k)
		await enter(s2)
		if sys.customers.customers.size() > 0:
			crowd_shop = s2
			break
		await leave_now()
	ok(crowd_shop != null and sys.customers.customers.size() > 0, "ein Laden mit Kunden gefunden")
	if crowd_shop != null:
		EV.clear_history()
		var pep: Node = sys.customers.customers[0]["ped"]
		EV.send("weapon_fired", {"pos": pl.global_position, "dir": Vector3.FORWARD, "weapon": "pistol", "by": "player", "loudness": 1.0})
		await frames(20)
		ok(EV.count("shop_panic") >= 1, "Schuss: Kunden erschrecken (Ereignis shop_panic)")
		var gone: bool = await wait_for(func() -> bool: return sys.customers.fled_total >= 1, 700)
		ok(gone, "Kunden rennen zur Tür und sind weg")
		await leave_now()

	# --- Ladenschluss, Feiertag, Rollgitter, Eingangslicht ---
	set_time(3.0, 2, 3)
	var sm := first_shop("supermarkt")
	ok(not sm.is_open(), "Supermarkt ist um 3 Uhr zu")
	pl.global_position = sm.door_pos
	pl.velocity = Vector3.ZERO
	sys.front.update_all()
	await frames(2)
	sys.front.finish()
	var gate: MeshInstance3D = sys.front.part_of(sm.shop_id, "gate")
	ok(gate != null and gate.visible, "Rollgitter vor dem geschlossenen Laden")
	ok(sm.closed_label != null and sm.closed_label.text.begins_with("Geschlossen"), "Schild: %s" % (sm.closed_label.text.replace("\n", " ") if sm.closed_label != null else ""))
	var out_dir: Vector3 = sm.global_transform.basis.z
	var front_face := gate.global_position + out_dir * (gate.mesh as ArrayMesh).get_aabb().end.z
	ok(out_dir.dot(gate.global_transform.basis.z) > 0.99 and absf((front_face - sm.global_position).dot(out_dir)) < 0.2, "Rollgitter sitzt an der Tür und zeigt nach draußen")
	ok((gate.mesh as ArrayMesh).get_aabb().position.y < 0.3, "Rollgitter beginnt am Boden")
	set_time(12.0, 2, 3)
	sys.front.update_all()
	ok(not gate.visible, "Rollgitter weg, sobald offen")
	set_time(19.5, 2, 3)
	sys.front.update_all()
	ok(sm.front_light != null and sm.front_light.visible, "Eingangslicht am Abend")
	set_time(12.0, 2, 3)
	sys.front.update_all()
	ok(sm.front_light == null or not sm.front_light.visible, "kein Eingangslicht am Tag")
	var hol := ShopBalance.HOLIDAY_OFFSET + ShopBalance.HOLIDAY_PERIOD
	set_time(12.0, 2, hol)
	ok(not sm.is_open(), "Feiertag: Supermarkt zu")
	ok(String(sys.closed_text_of(sm)).contains("Feiertag"), "Hinweis nennt den Feiertag")
	var pub := first_shop("kneipe")
	set_time(20.0, 2, hol)
	ok(pub.is_open(), "Kneipe hat am Feiertag abends auf")
	# Hinauskomplimentieren
	set_time(12.0, 2, 3)
	await enter(sm)
	sys.take_ware(sm, sm.kind_def["wares"][0])
	set_time(3.0, 2, 3)
	var warned: bool = await wait_for(func() -> bool: return sys._closing_t > 0.0, 200)
	ok(warned, "Ladenschluss: der Verkäufer mahnt")
	sys._closing_t = 0.05
	var kicked: bool = await wait_for(func() -> bool: return sys.current_shop() == null, 300)
	ok(kicked, "nach der Frist steht der Spieler draußen")
	ok(sys.basket_count() == 0, "Ware aus dem Korb zurück, kein Diebstahl")

	# --- Überfall-Varianten mit dem System crime ---
	print("Überfall-Varianten")
	await start_game("shops,crime")
	pl = main.player
	var crime: Node = main.systems.get("crime")
	ok(crime != null and sys.robbery_ext != null, "crime und shops laufen zusammen")
	if crime != null:
		var ext = sys.robbery_ext
		set_time(12.0, 2, 10)
		var armory = crime.armory
		armory.give("pistol")
		var gs: Node = first_shop("getraenke")
		await enter(gs)
		for c in sys._room.get_children():
			if c.has_method("threaten") and c != gs.clerk:
				c.queue_free()
		await face_clerk(gs)
		armory.draw()
		var started: bool = await wait_for(func() -> bool: return crime.robbery.active, 600)
		ok(started, "Überfall im betretbaren Laden beginnt (Verkäufer mit Waffe bedroht)")
		ext.variant = {"safe": true, "gun": false, "silent": true, "camera": false}
		var t0: float = crime.robbery.t
		EV.clear_history()
		await frames(60)
		var dt: float = crime.robbery.t - t0
		ok(dt > 0.4 and dt < 0.8, "Tresor mit Zeitschloss: der Überfall läuft langsamer (%.2f s je Sekunde)" % dt)
		await frames(60)
		var silent := false
		for h in EV.history:
			if h[0] == &"alarm" and bool(h[1].get("silent", false)):
				silent = true
		ok(silent, "stiller Alarm kommt früh")
		var dirty0: float = GS.dirty
		var done: bool = await wait_for(func() -> bool: return not crime.robbery.active, 2600)
		ok(done and ext.bonus_paid > 0.0, "Tresor offen: Zusatzbeute (%.0f €)" % ext.bonus_paid)
		ok(GS.dirty - dirty0 > ext.bonus_paid - 0.5, "Beute und Zusatz als Schwarzgeld")
		armory.holster()
		await leave_now()
		# Verkäufer mit Waffe
		var gs2: Node = null
		for p in sys.all_shops():
			if p.kind == "getraenke" and p != gs:
				gs2 = p
				break
		if gs2 != null:
			await enter(gs2)
			for c in sys._room.get_children():
				if c.has_method("threaten") and c != gs2.clerk:
					c.queue_free()
			await face_clerk(gs2)
			GS.health = 100.0
			armory.draw()
			var started2: bool = await wait_for(func() -> bool: return crime.robbery.active, 600)
			ok(started2, "zweiter Überfall beginnt")
			ext.variant = {"safe": false, "gun": true, "silent": false, "camera": false}
			pl.rotation.y += PI * 0.8                 # wegschauen
			await frames(50)
			ok(ext.shots >= 1 and GS.health < 100.0, "Verkäufer schießt, wenn du wegschaust (%d Schuss, Gesundheit %.0f)" % [ext.shots, GS.health])
			armory.holster()
			await leave_now()

	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)

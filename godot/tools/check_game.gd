extends SceneTree
## Prüfskript Spielablauf (ohne Fenster): godot --headless --path godot --script tools/check_game.gd
## Neues Spiel, Hein, Kunden, Handel, Streife, Festnahme, Kampf, Sterben, Speichern. Jede Prüfung druckt OK oder FEHLER;
## am Ende steht die Zahl der Fehler (Exit-Code 1, wenn welche).

var main: Node
var Ped
var TS
var ShopC
var Sfx: Node           # Autoload Sfx
var GS: Node            # Autoload GameState (im Skript-Modus nicht als Name sichtbar)
var failures = 0
var checks = 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


## Warte `sec` Sekunden Spielzeit (Physikbilder; Engine.time_scale macht es schneller).
func wait(sec: float) -> void:
	var frames = int(sec * 60.0 / Engine.time_scale)
	for i in frames:
		await physics_frame


func press(action: String) -> void:
	var ev = InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	# Eingaben werden erst im nächsten Hauptschleifen-Durchlauf zugestellt (bei vielen Figuren dauert der länger als ein Physikbild)
	await process_frame
	await process_frame
	await physics_frame
	var up = InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func face(target: Vector3, dist: float, from_dir := Vector3(0, 0, 1)) -> void:
	# Spieler in `dist` Metern Abstand vor das Ziel stellen und hinsehen
	var pl = main.player
	pl.global_position = target + from_dir * dist + Vector3(0, 0.15, 0)
	pl.velocity = Vector3.ZERO
	var d = target - pl.global_position
	pl.rotation.y = atan2(-d.x, -d.z)
	pl.pitch = atan2(1.2 - 1.68, dist) * 0.9
	pl.head.rotation.x = pl.pitch


func _initialize() -> void:
	GS = root.get_node("GameState")
	Sfx = root.get_node("Sfx")
	Ped = load("res://scripts/pedestrian.gd")
	TS = load("res://scripts/trade_session.gd")
	ShopC = load("res://scripts/shop.gd")
	GS.save_path = "user://check_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	# Ohne fahrenden Verkehr: Die Fahrproben (Rad, E-Roller, Auto) suchen sich eine freie Strecke und brauchen sie die ganze
	# Zeit für sich. Den Verkehr selbst prüfen check_traffic und check_together.
	main.args["traffic"] = "0"
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 600:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	Engine.time_scale = 4.0
	await _run()
	Engine.time_scale = 1.0
	GS.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _run() -> void:
	var pl = main.player
	# 1. Neues Spiel
	print("Start")
	ok(is_equal_approx(GS.dirty, 350.0) and is_equal_approx(GS.clean, 120.0), "Start: 350 € schwarz, 120 € sauber (Auftrag 56)")
	ok(GS.grams_of("Gras") == 20 and GS.joints == 2, "Start: 20 g Gras, 2 Joints")
	ok(is_equal_approx(GS.health, 100.0) and is_equal_approx(GS.attention, 0.0), "Start: Gesundheit 100, Aufmerksamkeit 0")
	ok(GS.street_price(23.0) > GS.street_price(12.0), "Nachts ist der Straßenpreis höher als mittags")
	ok(GS.phase(12.0) == "day" and GS.phase(19.0) == "evening" and GS.phase(2.0) == "night", "Tageszeitphasen")
	ok(int(Balance.CUSTOMER_MAX_BY_PHASE["night"]) > int(Balance.CUSTOMER_MAX_BY_PHASE["day"]), "Nachts mehr Kunden als tagsüber")
	ok(float(Balance.CUSTOMER_SPAWN_BY_PHASE["night"]) < float(Balance.CUSTOMER_SPAWN_BY_PHASE["day"]), "Nachts kommen Kunden schneller")
	main.patrol.wait_left = 99999.0

	# Klang (nur Struktur, hören kann das Skript nichts)
	print("Klang")
	var missing: Array = []
	for key in ["punch", "hit", "whoosh", "block", "land", "cloth", "cash", "buy", "alert", "click", "deny", "step_pavement", "step_asphalt", "step_grass"]:
		if Sfx._streams.get(key, []).size() < 1:
			missing.append(key)
	ok(missing.is_empty(), "Alle Klänge geladen (fehlt: %s)" % str(missing))
	ok(Sfx._streams["punch"].size() >= 4 and Sfx._streams["step_pavement"].size() >= 4, "Mindestens vier Varianten für Schlag und Schritt")
	ok(AudioServer.get_bus_index("Effects") >= 0 and AudioServer.get_bus_index("Ambience") >= 0, "Busse Effects und Ambience")
	var surfaces := {}
	for ix in range(-12, 13):
		for iz in range(-12, 13):
			var sname: String = Sfx.surface_at(pl.global_position + Vector3(ix * 6, 0, iz * 6))
			surfaces[sname] = int(surfaces.get(sname, 0)) + 1
	ok(surfaces.size() >= 3 and Sfx._ground_ready, "Untergrund wird aus den Bodenkacheln gelesen (%s)" % str(surfaces.keys()))
	Sfx.step(pl.global_position, false)
	Sfx.npc_step(pl.global_position + Vector3(2, 0, 0), 1.3)
	Sfx.play("whoosh")
	await wait(0.1)

	# 2. Hein
	print("Hein und Nachkaufen")
	var requests = [0]
	pl.request_enter.connect(func(_c: Node) -> void: requests[0] += 1)
	face(main.hein.global_position + Vector3(0, 0, 0), 1.8, Vector3(0, 0, 1))
	await wait(0.3)
	ok(pl.focus_target == main.hein, "Fadenkreuz zeigt auf Hein (Hinweis: %s)" % pl.focus)
	await press("interact")
	await wait(0.1)
	ok(main.menus.kind == "shop", "E öffnet das Menü von Hein")
	ok(paused, "Spiel ist angehalten, solange das Menü offen ist")
	ok(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Maus ist frei im Menü")
	ok(requests[0] == 0, "E steigt dabei nicht ins Auto")
	var cost: float = ShopC.price(20)
	main.menus.shop.set_grams("Gras", 20)
	main.menus.shop.buy()
	ok(is_equal_approx(GS.dirty, 350.0 - cost) and GS.grams_of("Gras") == 40, "20 g gekauft: Schwarzgeld sinkt, Ware steigt (%s, %d g)" % [Glass.euro(GS.dirty), GS.grams_of("Gras")])
	var dirty_before = GS.dirty
	GS.dirty = 50.0
	main.menus.shop.set_grams("Gras", 40)
	main.menus.shop.buy()
	ok(GS.grams_of("Gras") == 40 and is_equal_approx(GS.dirty, 50.0), "Ohne Geld kein Kauf")
	GS.dirty = dirty_before
	ok(ShopC.price(10) / 10.0 < GS.street_price(), "Heins Preis liegt unter dem Straßenpreis")
	await press("pause")
	await wait(0.1)
	ok(main.menus.kind == "" and not paused, "Esc schließt das Menü, Spiel läuft wieder")
	ok((Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless") and pl.input_enabled, "Maus wieder gefangen, Spieler steuerbar")

	# 3. Kunde ansprechen, Handel
	print("Kunden und Handel")
	var cust = main.customers.active[0]
	ok(cust.is_in_group("customers") and cust.state == Ped.State.STAND, "Kunde wartet am Spot (%s)" % main.customers.spots[int(cust.get_meta("spot"))]["name"])
	face(cust.global_position, 1.9, Vector3(0, 0, 1))
	cust.watch_player = false
	await wait(0.3)
	ok(pl.focus_target == cust and pl.focus.contains("Ansprechen"), "Hinweis „E Ansprechen“ am Kunden")
	await press("interact")
	await wait(0.1)
	ok(main.menus.kind == "trade" and main.menus.session != null, "E öffnet den Handel")
	ok(requests[0] == 0, "Ansprechen steigt nicht ins Auto")
	var session = main.menus.session
	ok(session.amount >= 1 and session.amount <= 5 and session.want() > 0.0, "Kunde nennt Menge (%d g) und Preis (%d €/g)" % [session.amount, int(session.want())])
	var d0 = GS.dirty
	var g0 = GS.grams_of("Gras")
	var price = session.want()
	main.menus.trade.price_slider.value = price
	main.menus.trade.offer()
	await wait(0.2)
	ok(session.sold, "Fairer Preis wird angenommen")
	ok(is_equal_approx(GS.dirty, d0 + session.sold_price * session.sold_grams), "Schwarzgeld steigt um %s" % Glass.euro(session.sold_price * session.sold_grams))
	ok(GS.grams_of("Gras") == g0 - session.sold_grams, "Ware sinkt um %d g" % session.sold_grams)
	ok(main.menus.kind == "" and not paused, "Handel schließt sich nach dem Abschluss")
	ok(GS.sales_count == 1, "Verkauf wird gezählt")
	var tr = GS.trust_of(int(cust.get_meta("cid")))
	ok(tr >= 1, "Fairer Handel erhöht das Vertrauen des Stammkunden (jetzt %d)" % tr)
	await wait(4.0)
	ok(not cust.is_in_group("customers"), "Kunde geht nach dem Handel weg")
	# neuer Kunde kommt nach einer Weile
	main.customers.spawn_timer = 0.1
	var count_before: int = main.customers.active.size()
	await wait(1.0)
	ok(main.customers.active.size() >= count_before, "Ein neuer Kunde kommt nach")

	# 4. Handelslogik: teuer, Gegenangebot, ohne Ware, Stammkunde
	print("Handelslogik")
	var fair = GS.street_price(19.0)
	var c1 = TS.make_customer(5, 0, fair)
	var s1 = TS.new(c1, fair)
	var d1 = GS.dirty
	var r1 = s1.offer(float(c1["want"]) * 2.0)
	ok(r1["kind"] == "refuse" and is_equal_approx(GS.dirty, d1), "Viel zu teuer: Kunde lehnt ab, kein Geld bewegt")
	var c2 = TS.make_customer(6, 0, fair)
	c2["patience"] = 2
	var s2 = TS.new(c2, fair)
	var r2 = s2.offer(ceilf(float(c2["want"]) * 1.12))
	ok(r2["kind"] == "counter", "Etwas zu teuer: Kunde handelt herunter (%s)" % r2["line"])
	var d2 = GS.dirty
	var r2b = s2.accept_counter()
	ok(r2b["kind"] == "deal" and GS.dirty > d2, "Gegenangebot angenommen: Geschäft")
	var c3 = TS.make_customer(7, 0, fair)
	c3["patience"] = 0
	var s3 = TS.new(c3, fair)
	var r3 = s3.offer(ceilf(float(c3["want"]) * 1.1))
	ok(r3["kind"] == "refuse", "Ohne Geduld kein Handeln: Kunde geht")
	var c4 = TS.make_customer(8, 0, fair)
	var s4 = TS.new(c4, fair)
	var cheap = s4.offer(1.0 if false else float(c4["want"]) * 0.8)
	ok(cheap["kind"] == "deal", "Zu billig: Kunde nimmt sofort")
	var stock_save = GS.stock.duplicate()
	GS.stock = {"Gras": 0}
	var c5 = TS.make_customer(9, 0, fair)
	var s5 = TS.new(c5, fair)
	ok(s5.line.contains("Hast du nichts"), "Ohne Ware sagt der Kunde „Hast du nichts?“")
	ok(s5.offer(10.0)["kind"] == "nostock", "Ohne Ware kein Geschäft")
	GS.stock = {"Gras": 2}
	var c6 = TS.make_customer(10, 0, fair)
	c6["amount"] = 5
	var s6 = TS.new(c6, fair)
	ok(s6.amount == 2, "Nur 2 g da: Kunde nimmt, was da ist")
	GS.stock = stock_save
	var cA = TS.make_customer(3, 0, fair)
	GS.regulars["3"] = 8
	var cB = TS.make_customer(3, 0, fair)
	ok(float(cB["want"]) > float(cA["want"]), "Stammkunde zahlt mehr (%d statt %d €/g)" % [int(cB["want"]), int(cA["want"])])
	var there = main.customers.active.duplicate()
	main.customers.active.clear()                 # wer schon am Platz steht, kommt nicht noch einmal
	var hits = 0
	for i in 2000:
		if main.customers._pick_identity() == 3:
			hits += 1
	main.customers.active.assign(there)
	ok(hits > 2000.0 / Balance.CUSTOMER_IDENTITIES * 1.8, "Stammkunden kommen öfter (%d von 2000 statt ca. %d)" % [hits, 2000 / Balance.CUSTOMER_IDENTITIES])
	GS.regulars.clear()
	var ca = TS.make_customer(11, 4, fair)
	var cb = TS.make_customer(11, 4, fair)
	ok(ca["want"] == cb["want"] and ca["amount"] == cb["amount"], "Kunden sind fest aus dem Seed (gleiche Zahlen)")

	# 5. Streife
	print("Streife und Festnahme")
	var o1 = main.patrol.officers[0]
	var o2 = main.patrol.officers[1]
	var spot = Vector3(-4, 0.2, 20)
	o1.global_position = spot + Vector3(0, 0, -8)
	o1.stand_still(false)
	o1.look_yaw = 0.0
	o1.stand_yaw = 0.0
	o1.model.rotation.y = 0.0
	o2.global_position = spot + Vector3(40, 0, 0)
	o2.stand_still(false)
	pl.global_position = spot
	await wait(0.3)
	ok(main.patrol.sees(o1, spot + Vector3(0, 1.4, 0)), "Streife sieht den Spieler vor sich")
	o1.look_yaw = PI
	o1.stand_yaw = PI
	ok(not main.patrol.sees(o1, spot + Vector3(0, 1.4, 0)), "Streife sieht den Spieler nicht im Rücken")
	o1.look_yaw = 0.0
	o1.stand_yaw = 0.0
	pl.global_position = spot + Vector3(0, 0, 40)
	ok(not main.patrol.sees(o1, pl.global_position + Vector3(0, 1.4, 0)), "Zu weit weg: nicht gesehen")
	pl.global_position = spot
	GS.set_attention(0.0)
	o1.look_yaw = PI
	o1.stand_yaw = PI
	GS.announce_sale(10.0, 1, spot)
	ok(is_equal_approx(GS.attention, 0.0), "Verkauf außer Sicht: Aufmerksamkeit bleibt")
	o1.look_yaw = 0.0
	o1.stand_yaw = 0.0
	GS.announce_sale(10.0, 1, spot)
	ok(GS.attention >= Balance.SALE_SEEN_ATTENTION, "Verkauf im Sichtkegel: Aufmerksamkeit steigt (%d)" % int(GS.attention))
	ok(main.patrol.chasing, "Über der Schwelle: Streife nimmt die Verfolgung auf")
	var hud_att: float = main.hud.attention_bar.value
	ok(is_equal_approx(hud_att, GS.attention), "Anzeige „Aufmerksamkeit“ zeigt den Wert")
	# Verfolgung wird abgeschüttelt
	GS.set_attention(85.0)
	pl.global_position = Vector3(150, 0.3, 150)
	await wait(14.0)
	ok(not main.patrol.chasing and GS.attention < Balance.ATTENTION_ALERT, "Außer Sicht sinkt die Aufmerksamkeit, die Streife gibt auf (%d)" % int(GS.attention))
	# Festnahme
	pl.global_position = spot
	o1.global_position = spot + Vector3(0, 0, -6)
	o1.stand_still(false)
	o1.look_yaw = 0.0
	o1.stand_yaw = 0.0
	GS.set_attention(100.0)
	main.patrol.start_chase()
	GS.stock = {"Gras": 30}
	GS.dirty = 2000.0
	pl.velocity = Vector3.ZERO
	var arrest_seen = [false]
	GS.arrested.connect(func(_g, _m) -> void: arrest_seen[0] = true)
	var guard = 0
	while not arrest_seen[0] and guard < 600:
		await physics_frame
		guard += 1
	await physics_frame
	await physics_frame
	ok(arrest_seen[0], "Festnahme: die Streife holt den Spieler ein")
	ok(main.busy_scene, "Schwarzblende läuft")
	ok(GS.grams_of("Gras") == 0, "Festnahme: Ware am Körper weg")
	ok(is_equal_approx(GS.dirty, 1500.0), "Festnahme: 25 %% Schwarzgeld weg (%s)" % Glass.euro(GS.dirty))
	ok(is_equal_approx(GS.attention, 0.0), "Festnahme: Aufmerksamkeit auf 0")
	await wait(Balance.ARREST_FADE + 3.0)
	ok(not main.busy_scene and pl.global_position.distance_to(main.respawn_point) < 3.0, "Danach wieder am Büdchen")
	GS.stock = {"Gras": 20}

	# 6. Kampf (Streife aus, sonst sieht sie die Schlägerei und nimmt uns fest)
	print("Kampf")
	main.patrol.enabled = false
	GS.set_attention(0.0)
	var victim = main.peds.peds[0]
	victim.set_meta("keep_live", true)          # sonst kann der Pool die Figur während der Prüfung freigeben (Signal 11)
	victim.global_position = Vector3(-4, 0.2, 30)
	victim.temper = "fight"
	victim.state = Ped.State.PAUSE
	victim.health = Balance.PED_HEALTH
	pl.global_position = Vector3(-4, 0.2, 31.5)
	pl.rotation.y = 0.0
	GS.health = 100.0
	main._on_punch_hit(victim, Vector3(0, 0.2, -1))
	ok(victim.health < Balance.PED_HEALTH and victim.state == Ped.State.FIGHT, "Schlag macht Schaden, der Passant schlägt zurück")
	await wait(9.0)
	ok(GS.health < 100.0, "Zurückschlagender trifft den Spieler (Gesundheit %d)" % int(GS.health))
	victim.state = Ped.State.PAUSE
	var fled = main.peds.peds[1]
	fled.set_meta("keep_live", true)          # sonst kann der Pool die Figur während der Prüfung freigeben (Signal 11)
	fled.global_position = Vector3(-4, 0.2, 33)
	fled.temper = "flee"
	fled.state = Ped.State.PAUSE
	fled.health = Balance.PED_HEALTH
	main._on_punch_hit(fled, Vector3(0, 0.2, 1))
	ok(fled.state == Ped.State.FLEE, "Ein anderer Passant flieht")
	var gawk = main.peds.peds[2]
	gawk.set_meta("keep_live", true)          # sonst kann der Pool die Figur während der Prüfung freigeben (Signal 11)
	gawk.global_position = Vector3(-4, 0.2, 29)
	gawk.temper = "gawk"
	gawk.state = Ped.State.PAUSE
	gawk.health = Balance.PED_HEALTH
	main._on_punch_hit(gawk, Vector3(0, 0.2, 1))
	ok(gawk.state == Ped.State.STAND and gawk.watch_player, "Ein dritter gafft nur")
	for i in 3:
		main._on_punch_hit(victim, Vector3(0, 0.2, -1))
	ok(victim.beaten or victim.state == Ped.State.FIGHT, "Wer sich wehrt, hält vier Schläge aus und gibt dann auf oder macht weiter")
	for i in 2:
		main._on_punch_hit(victim, Vector3(0, 0.2, -1))
	await wait(0.5)
	ok(victim.state == Ped.State.RAGDOLL or victim.state == Ped.State.KO or victim.state == Ped.State.STAGGER, "Mehrere Schläge werfen um")
	GS.health = 100.0
	GS.down = false
	GS.since_hit = 0.0
	pl.blocking = true
	pl.rotation.y = 0.0
	var h0 = GS.health
	pl.take_damage(10.0, pl.global_position + Vector3(0, 0, -2))
	var blocked = h0 - GS.health
	pl.blocking = false
	h0 = GS.health
	pl.take_damage(10.0, pl.global_position + Vector3(0, 0, -2))
	var open_hit = h0 - GS.health
	ok(blocked < open_hit * 0.5, "Deckung fängt Schaden ab (%.1f statt %.1f)" % [blocked, open_hit])

	# 7. Sterben
	print("Sterben")
	main.busy_scene = false
	GS.heal(100.0)
	GS.dirty = 1000.0
	GS.joints = 2
	GS.hurt(500.0)
	ok(GS.down, "Gesundheit 0: am Boden")
	await wait(2.5)
	ok(pl.down_t > 0.9, "Kamera ist zu Boden gesackt")
	ok(main.hud.down_panel.visible, "Auswahl wird angezeigt (busy %s, down_t %.2f, Menü '%s')" % [main.busy_scene, pl.down_t, main.menus.kind])
	await press("revive_joint")
	await wait(0.2)
	ok(not GS.down and is_equal_approx(GS.health, 35.0), "J: Joint rauchen, steht mit 35 %% auf (%d)" % int(GS.health))
	ok(GS.joints == 1, "Ein Joint weniger")
	await wait(3.5)
	ok(GS.dizzy_left > 0.0, "Kurz benommen")
	GS.joints = 0
	GS.hurt(500.0)
	await wait(2.5)
	await press("revive_joint")
	await wait(0.2)
	ok(GS.down, "Ohne Joint geht J nicht")
	var hour0 = GS.hour
	await press("give_up")
	await wait(0.3)
	ok(not GS.down and is_equal_approx(GS.health, 100.0), "Enter: aufgeben, volle Gesundheit")
	ok(is_equal_approx(GS.dirty, 700.0), "30 %% weniger Schwarzgeld (%s)" % Glass.euro(GS.dirty))
	await wait(5.0)
	var diff = fposmod(GS.hour - hour0, 24.0)
	ok(absf(diff - 6.0) < 0.5, "6 Stunden später (%.1f h)" % diff)
	ok(pl.global_position.distance_to(main.respawn_point) < 3.0, "Aufgewacht am Büdchen")
	GS.dirty = 120.0
	GS.hurt(500.0)
	var loss = GS.give_up()
	ok(is_equal_approx(loss, 100.0), "Mindestens 100 € Verlust (%s)" % Glass.euro(loss))
	GS.dirty = 60.0
	GS.hurt(500.0)
	loss = GS.give_up()
	ok(is_equal_approx(loss, 60.0) and GS.dirty >= 0.0, "Nie mehr als vorhanden")
	await wait(6.0)
	GS.heal(100.0)
	GS.down = true
	GS.down_time = Balance.DOWN_TIMEOUT - 0.2
	GS.dirty = 1000.0
	await wait(1.0)
	ok(not GS.down and is_equal_approx(GS.dirty, 700.0), "Nach 20 s ohne Wahl wird automatisch aufgegeben")
	await wait(6.0)

	# 8. Speichern, Laden
	print("Speichern und Laden")
	GS.dirty = 777.0
	GS.clean = 55.0
	GS.stock = {"Gras": 9}
	GS.joints = 1
	GS.regulars = {"3": 4}
	GS.hour = 3.5
	GS.day = 2
	GS.weekday = 6
	GS.tips_seen = ["tip_hein"]
	GS.position = Vector3(1, 2, 3)
	GS.has_position = true
	var rng_probe = GS.rng.randf()
	ok(GS.save(), "Speichern schreibt die Datei")
	var snapshot = GS.to_dict()
	GS.reset()
	ok(not is_equal_approx(GS.dirty, 777.0), "Zwischendurch zurückgesetzt")
	ok(GS.load_game(), "Laden liest die Datei")
	ok(is_equal_approx(GS.dirty, 777.0) and is_equal_approx(GS.clean, 55.0) and GS.grams_of("Gras") == 9, "Geld und Ware wie gespeichert")
	ok(GS.joints == 1 and GS.trust_of(3) == 4 and GS.weekday == 6 and GS.day == 2, "Joints, Stammkunden, Tag wie gespeichert")
	ok(is_equal_approx(GS.hour, 3.5) and GS.position.is_equal_approx(Vector3(1, 2, 3)), "Uhr und Ort wie gespeichert")
	ok(GS.tips_seen == ["tip_hein"], "Gesehene Hinweise bleiben")
	var after = GS.to_dict()
	var same = true
	for k in snapshot:
		if k == "yaw":
			same = same and absf(float(snapshot[k]) - float(after[k])) < 0.0001
		elif JSON.stringify(snapshot[k]) != JSON.stringify(after[k]):
			same = false
			print("    Unterschied bei ", k, ": ", snapshot[k], " / ", after[k])
	ok(same, "Der ganze Zustand ist nach dem Laden gleich")
	var next_a = GS.rng.randf()
	GS.load_game()
	var next_b = GS.rng.randf()
	ok(is_equal_approx(next_a, next_b), "Zufall geht nach dem Laden gleich weiter (Seed im Spielstand)")

	# 9. Menüs
	print("Menüs")
	await press("pause")
	await wait(0.1)
	ok(main.menus.kind == "pause" and paused, "Esc öffnet das Pausenmenü und hält an")
	main.menus.open_keys()
	ok(main.menus.kind == "keys", "Tasten-Seite")
	await press("pause")
	await wait(0.1)
	ok(main.menus.kind == "pause", "Esc auf der Tasten-Seite geht zurück ins Pausenmenü")
	main.menus.open_confirm_new()
	ok(main.menus.kind == "confirm", "Neues Spiel fragt zurück")
	await press("pause")
	await wait(0.1)
	ok(main.menus.kind == "" and not paused and GS.dirty == 777.0, "Esc bricht ab, nichts gelöscht, Spiel läuft")
	await press("new_game")
	await wait(0.1)
	ok(main.menus.kind == "confirm", "F9 öffnet die Rückfrage")
	main.menus.close()
	await wait(0.1)
	ok(not paused and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"), "Menü zu: Spiel läuft, Maus gefangen")
	main.menus.open_confirm_new()
	main._on_new_game()
	main.menus.close()
	await wait(0.5)
	ok(is_equal_approx(GS.dirty, 350.0) and GS.grams_of("Gras") == 20 and GS.joints == 2, "Neues Spiel setzt alles zurück")
	ok(main.customers.active.size() >= 1, "Neues Spiel: Kunden stehen wieder bereit")

	# 10. Rand und Festhängen, Arme, Fahrrad und E-Roller (tools/check_extra.gd)
	var extra = load("res://tools/check_extra.gd")
	ok(extra != null and extra.can_instantiate(), "Zusatzprüfungen lassen sich laden")
	if extra != null and extra.can_instantiate():
		await extra.new().run(self)

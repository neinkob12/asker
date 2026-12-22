extends SceneTree
## Prüft das Gerüst (Auftrag 54, Teil `game`): Missionen, Arten von Zielen, Kontakte, Marker, Zähler, Karte, Spielstand.
## godot --headless --path godot --script tools/check_missions.gd      (immer mit `timeout`; endet immer mit quit())
## Läuft mit `--systems=game`, also ohne die anderen vier Systeme.

var main: Node
var sys: Node
var GS: Node
var EV: Node
var failures := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func secs(s: float) -> void:
	await create_timer(s).timeout


func frames(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	await process_frame
	await physics_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame
	await process_frame


func events(name: String, field := "", value: Variant = null) -> int:
	var n := 0
	for h in EV.history:
		if h[0] == StringName(name) and (field == "" or h[1].get(field) == value):
			n += 1
	return n


## Spieler an eine Stelle setzen; `pitch` > 0 schaut nach unten.
func put_player(pos: Vector3, yaw := 0.0, pitch := 0.0) -> void:
	var pl = main.player
	pl.global_position = pos + Vector3(0, 0.2, 0)
	pl.rotation.y = yaw
	pl.pitch = -pitch
	pl.head.rotation.x = pl.pitch
	pl.velocity = Vector3.ZERO


## Stellt den Spieler 2 m vor eine Figur, dorthin, wo nichts dazwischen steht (Auftrag 56: neben Kalle steht jetzt ein Baum mit Bank).
func face(figure: Node3D) -> void:
	for i in 12:
		var a := TAU * i / 12.0
		put_player(figure.global_position + Vector3(sin(a), 0, cos(a)) * 2.0, a)
		await frames(8)
		if main.player.focus != "":
			return


func find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node as Button
	for c in node.get_children():
		var b := find_button(c, text)
		if b != null:
			return b
	return null


func start_main(extra := {}) -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	var a := {"systems": "game", "nocustomers": "1", "nopatrol": "1", "new": "1"}
	a.merge(extra, true)
	main.args = a
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	sys = main.systems.get("game", null)


## Eine kleine Test-Mission anmelden, starten und warten, bis `until` wahr wird (oder die Zeit abläuft).
func test_mission(id: String, steps: Array, extra := {}) -> bool:
	var d := {"id": id, "title": "Test " + id, "steps": steps, "reward": {}}
	d.merge(extra, true)
	var errs: Array = sys.add_mission(d)
	if not errs.is_empty():
		print("    Fehler beim Anmelden: ", errs)
		return false
	return sys.start_mission(id)


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_missions_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	await start_main()
	ok(main.game_ready, "Spiel ist bereit")
	ok(sys != null, "System game ist geladen")
	if sys == null:
		print("\n%d Prüfungen, %d Fehler" % [checks, failures])
		quit(1)
		return
	var pl = main.player

	print("Umrechnung Welt -> Karte")
	# Auftrag 56: die Karte ist mit der Südstadt gewachsen, die Ecken kommen aus `MapMath.AREA`
	var area := MapMath.AREA
	ok(MapMath.world_to_image(area.position.x, area.position.y).is_equal_approx(Vector2.ZERO), "Nordwestecke -> Bildpunkt (0, 0)")
	ok(MapMath.world_to_image(area.end.x, area.end.y).is_equal_approx(MapMath.IMAGE_SIZE), "Südostecke -> %s" % MapMath.IMAGE_SIZE)
	ok(MapMath.world_to_image(area.position.x, area.end.y).is_equal_approx(Vector2(0, MapMath.IMAGE_SIZE.y)), "Südwestecke -> (0, unten)")
	ok(MapMath.image_to_world(MapMath.world_to_image(-11.0, 22.8)).is_equal_approx(Vector2(-11.0, 22.8)), "Rückrechnung stimmt")
	var c := Vector2(100, 100)
	var v := MapMath.to_view(Vector3(10, 0, 0), Vector3(10, 0, 10), 0.0, 2.0, c)
	ok(v.is_equal_approx(Vector2(100, 80)), "Minikarte: 10 m nach Norden bei Blick nach Norden liegt senkrecht darüber %s" % v)
	v = MapMath.to_view(Vector3(20, 0, 10), Vector3(10, 0, 10), 0.0, 2.0, c)
	ok(v.is_equal_approx(Vector2(120, 100)), "Minikarte: 10 m nach Osten liegt rechts %s" % v)
	v = MapMath.to_view(Vector3(-10, 0, 0), Vector3.ZERO, PI * 0.5, 1.0, Vector2.ZERO)
	ok(v.is_equal_approx(Vector2(0, -10)), "Blick nach Westen: der Punkt im Westen liegt oben %s" % v)
	v = MapMath.to_view(Vector3(0, 0, -10), Vector3.ZERO, PI * 0.5, 1.0, Vector2.ZERO)
	ok(v.is_equal_approx(Vector2(10, 0)), "Blick nach Westen: der Punkt im Norden liegt rechts %s" % v)
	var size := Vector2(1600, 900)
	ok(MapMath.edge_point(size, 40.0, Vector2(0, -1)).is_equal_approx(Vector2(800, 40)), "Bildrand: Ziel voraus -> oben Mitte")
	ok(MapMath.edge_point(size, 40.0, Vector2(1, 0)).is_equal_approx(Vector2(1560, 450)), "Bildrand: Ziel rechts -> rechts Mitte")
	ok(MapMath.edge_point(size, 40.0, Vector2(0, 1)).is_equal_approx(Vector2(800, 860)), "Bildrand: Ziel hinten -> unten Mitte")
	ok(MapMath.edge_point(size, 40.0, Vector2(1, 1)).is_equal_approx(Vector2(1210, 860)), "Bildrand: Ziel schräg hinten rechts -> Ecke unten")
	var sd := MapMath.screen_dir(Vector3.ZERO, 0.0, Vector3(0, 0, 50))
	ok(sd.is_equal_approx(Vector2(0, 50)), "Pfeil: Ziel im Süden bei Blick nach Norden zeigt nach unten %s" % sd)
	ok(MapMath.distance_text(42.4) == "42 m" and MapMath.distance_text(1500.0) == "1,5 km", "Entfernungstext")
	ok(ResourceLoader.exists("res://assets/ui/kiez_map.png"), "Kartenbild ist da")

	print("Anzeige")
	for m in ["toast", "set_hint", "fade_to", "show_tip", "hide_tip", "set_clock", "refresh", "show_down", "set_gray", "set_speed",
			"damage_flash", "set_help_text"]:
		ok(main.hud.has_method(m), "Hud.%s bleibt" % m)
	ok(sys.objective.get_parent() == main.hud.slot_bottom_center, "Ziel-Zeile sitzt unten in der Mitte")
	ok(sys.minimap.get_parent() == main.hud.slot_minimap, "Minikarte sitzt unten links")
	ok(not sys.objective.visible, "ohne Mission ist die Ziel-Anzeige leer")
	ok(InputMap.has_action("map") and InputMap.has_action("missions"), "Tasten M und L sind angemeldet")
	ok(root.get_node("Controls").help_lines.has("M   Karte"), "Tastenhilfe kennt M")

	print("Kontakte und Angebot")
	var kalle: Node3D = sys.contacts.figure("kalle")
	ok(kalle != null and not kalle.is_in_group("pedestrians") and not kalle.is_in_group("dealer"), "Kalle steht da, ist weder Passant noch Hein")
	ok(sys.contacts.relation("kalle") == 0, "Beziehung beginnt bei 0")
	sys.add_relation("kalle", 150)
	ok(sys.relation("kalle") == 100, "Beziehung ist auf 100 begrenzt")
	sys.add_relation("kalle", -300)
	ok(sys.relation("kalle") == -100, "... und auf -100")
	sys.add_relation("kalle", 100)
	ok(sys.relation("kalle") == 0, "add_relation rechnet")
	var offers: Array = sys.offers()
	ok(offers.size() == 1 and offers[0]["id"] == "demo_paket", "Kalle bietet die Probe-Mission an")
	var kind := ""
	for m in sys.markers.all():
		if m["id"] == "contact:kalle":
			kind = m["kind"]
	ok(kind == "mission", "Kalle ist auf der Karte als Auftrag markiert")
	ok(sys.markers.has_marker("shop:kiosk"), "das Büdchen steht als Laden auf der Karte")
	for id in MissionDefs.PLACES:
		var pos: Vector3 = sys.place_pos(id)
		var raw := Vector3(float(MissionDefs.PLACES[id]["x"]), pos.y, float(MissionDefs.PLACES[id]["z"]))
		ok(pos.distance_to(raw) < 6.0, "Ort '%s' liegt auf einem Gehweg (%.1f m von der Wunschstelle)" % [id, pos.distance_to(raw)])

	print("Ansprechen (E) und Annehmen")
	await face(kalle)
	ok(pl.focus == "E  Mit Kalle Brandt reden", "E-Hinweis an Kalle (%s)" % pl.focus)
	await press("interact")
	await frames(3)
	ok(main.menus.kind == "offer" and paused, "E öffnet das Angebot und hält das Spiel an")
	var accept := find_button(main.menus.root, "Annehmen")
	ok(accept != null and find_button(main.menus.root, "Später") != null, "Angebot hat Annehmen und Später")
	EV.clear_history()
	accept.pressed.emit()
	await frames(4)
	ok(not main.menus.is_open() and not paused, "nach Annehmen läuft das Spiel weiter")
	ok(sys.active_mission().get("id", "") == "demo_paket", "die Mission läuft")
	ok(events("mission_started", "id", "demo_paket") == 1, "Ereignis mission_started")
	ok(events("mission_step", "step", 0) == 1, "Ereignis mission_step (Schritt 0)")
	ok(sys.objective.visible and sys.objective.goal_label.text.contains("Paket"), "oben links steht das Ziel (%s)" % sys.objective.goal_label.text)
	ok(sys.offers().is_empty(), "während der Mission gibt es keine Angebote")
	ok(not sys.start_mission("demo_paket") and sys.last_error != "", "zweite Mission gleichzeitig wird abgelehnt")

	print("Probe-Mission von Anfang bis Ende")
	var target_marker := {}
	for m in sys.markers.all():
		if m["id"] == "mission:target":
			target_marker = m
	var pickup: Vector3 = sys.place_pos("hinterhof")
	var drop: Vector3 = sys.place_pos("ecke")
	ok(not target_marker.is_empty() and target_marker["kind"] == "mission" and (target_marker["pos"] as Vector3).distance_to(pickup) < 0.5,
			"Marker steht am Abholort")
	ok(main.get_node_or_null("Marker_mission_target") != null, "Ring am Boden steht in der Welt")
	var parcel = sys._parcel
	ok(parcel != null and is_instance_valid(parcel), "Das Paket liegt am Abholort")
	put_player(pickup + Vector3(0, 0, 1.3), 0.0, 0.65)
	await frames(8)
	ok(pl.focus == "E  Paket aufnehmen", "Das Paket ist ansprechbar (%s)" % pl.focus)
	await press("interact")
	await frames(4)
	ok(sys.active_mission()["text"].contains("Nordostecke") and sys.active_mission()["counter"] != "", "Paket aufgenommen: neues Ziel und Restzeit (%s)" % sys.active_mission()["counter"])
	ok(sys._parcel == null, "das Paket ist weg")
	var tm := {}
	for m in sys.markers.all():
		if m["id"] == "mission:target":
			tm = m
	ok(not tm.is_empty() and (tm["pos"] as Vector3).distance_to(drop) < 0.5, "Marker springt zum Ablieferort")
	put_player(drop)
	await secs(0.6)
	ok(sys.active_mission().get("step", -1) == 1, "Ankunft: weiter zu den Verkäufen")
	ok(events("mission_step", "step", 1) == 1, "mission_step Schritt 1")
	var sales_before: int = sys.stat("sales")
	EV.send("sale_made", {"total": 40.0, "grams": 3, "pos": Vector3.ZERO})
	await frames(2)
	ok(sys.active_mission().get("step", -1) == 1 and sys.active_mission()["counter"] == "1 von 2", "ein Verkauf: Zähler 1 von 2")
	EV.send("sale_made", {"total": 60.0, "grams": 5, "pos": Vector3.ZERO})
	await frames(2)
	ok(sys.active_mission().get("step", -1) == 2, "zwei Verkäufe: zurück zum Auftraggeber")
	ok(sys.stat("sales") == sales_before + 2, "Zähler sales zählt mit")
	ok(sys.stat("sale_grams") >= 8, "Zähler sale_grams")
	var dirty_before: float = GS.dirty
	await face(kalle)
	await press("interact")
	await frames(3)
	ok(main.menus.kind == "talk", "Kalle spricht (Gespräch offen)")
	var okay := find_button(main.menus.root, "Okay")
	ok(okay != null, "Gespräch hat einen Okay-Knopf")
	okay.pressed.emit()
	await frames(6)
	ok(sys.active_mission().is_empty(), "Mission ist zu Ende")
	ok(events("mission_finished", "success", true) == 1, "Ereignis mission_finished (Erfolg)")
	ok(events("mission_step") == 3, "mission_step kam für jeden der drei Schritte (%d)" % events("mission_step"))
	ok(is_equal_approx(GS.dirty - dirty_before, 150.0), "Lohn: +150 € Schwarzgeld (%.0f)" % (GS.dirty - dirty_before))
	ok(sys.relation("kalle") == 10, "Beziehung zu Kalle steigt auf 10")
	ok(sys.is_done("demo_paket") and sys.offers().is_empty(), "erledigt und nicht mehr angeboten")
	ok(sys.banner.visible, "Einblendung zeigt das Ergebnis")
	ok(sys.markers.has_marker("mission:target") == false, "Missions-Marker ist weg")
	ok(main.get_node_or_null("Marker_mission_target") == null or main.get_node("Marker_mission_target").is_queued_for_deletion(), "Ring ist weg")

	print("Scheitern: Festnahme, Zeit, Zusammenbruch")
	main.menus.close()
	await frames(2)
	GS.new_game()                                   # alles zurück (auch ein erledigtes Angebot)
	await frames(4)
	ok(not sys.is_done("demo_paket") and sys.relation("kalle") == 0 and sys.stat("sales") == 0, "Neues Spiel setzt Erledigtes, Beziehung und Zähler zurück")
	ok(sys.offers().size() == 1, "... und das Angebot ist wieder da")
	EV.clear_history()
	ok(sys.start_mission("demo_paket"), "Start per Befehl")
	await frames(2)
	GS.arrest()
	await frames(4)
	ok(sys.active_mission().is_empty() and events("mission_finished", "success", false) == 1, "Festnahme lässt die Mission scheitern")
	ok(events("mission_finished", "reason", "arrested") == 1, "Grund: arrested")
	ok(sys.relation("kalle") == -5, "Beziehung sinkt (Strafe)")
	var guard := 0
	while main.busy_scene and guard < 600:
		await create_timer(0.1).timeout
		guard += 1
	ok(not main.busy_scene, "Festnahme-Szene ist vorbei")
	ok(sys.offers().size() == 1, "nach dem Scheitern lässt sich die Mission neu holen")
	ok(sys.start_mission("demo_paket"), "Neustart nach dem Scheitern")
	put_player(sys.place_pos("hinterhof") + Vector3(0, 0, 1.3), 0.0, 0.65)
	await frames(8)
	await press("interact")
	await frames(3)
	ok(int(sys.runner.st.get("phase", 0)) == 1, "Paket aufgenommen (zweiter Versuch)")
	sys.runner.st["t"] = GameBalance.DEMO_DELIVER_SECONDS - 0.2
	EV.clear_history()
	await secs(0.6)
	ok(sys.active_mission().is_empty() and events("mission_finished", "reason", "time") == 1, "Zeit abgelaufen: Mission gescheitert")
	ok(sys.offers().size() == 1 and sys.failed.get("demo_paket", 0) == 2, "danach wieder annehmbar, zwei Fehlschläge gezählt")
	ok(sys.start_mission("demo_paket"), "dritter Versuch")
	await frames(2)
	GS.hurt(999.0)
	await frames(3)
	ok(sys.active_mission().is_empty() and events("mission_finished", "reason", "died") == 1, "Zusammenbruch lässt die Mission scheitern")
	GS.revive_with_joint()
	await frames(3)

	print("Speichern und Laden mitten in der Mission")
	GS.new_game()
	await frames(3)
	ok(sys.start_mission("demo_paket"), "Mission starten")
	put_player(sys.place_pos("hinterhof") + Vector3(0, 0, 1.3), 0.0, 0.65)
	await frames(8)
	await press("interact")
	await frames(3)
	put_player(sys.place_pos("ecke"))
	await secs(0.5)
	EV.send("sale_made", {"total": 10.0, "grams": 1, "pos": Vector3.ZERO})
	await frames(2)
	ok(sys.active_mission()["step"] == 1 and sys.active_mission()["counter"] == "1 von 2", "Stand vor dem Speichern: Schritt 1, ein Verkauf")
	var sales_saved: int = sys.stat("sales")
	ok(GS.save(), "Speichern gelingt")
	GS.reset()                                      # wie ein Neustart: alles leer
	await frames(2)
	ok(sys.active_mission().is_empty() and sys.stat("sales") == 0, "nach dem Zurücksetzen ist nichts mehr da")
	ok(GS.load_game(), "Laden gelingt")
	await frames(3)
	ok(sys.active_mission().get("id", "") == "demo_paket" and sys.active_mission()["step"] == 1, "Laden: gleiche Mission, gleicher Schritt (%s)" % str(sys.active_mission().get("step", -1)))
	ok(sys.stat("sales") == sales_saved, "Zähler kommen mit")
	ok(sys.active_mission()["counter"] == "0 von 2" and sys.markers.has_marker("contact:kalle"), "der Schritt beginnt von vorn, Marker sind wieder da")
	ok(sys.objective.visible, "Ziel-Anzeige zeigt die geladene Mission")
	GS.delete_save()

	print("Neues Spiel löscht alles")
	sys.add_relation("tilda", 40)
	GS.new_game()
	await frames(3)
	ok(sys.active_mission().is_empty() and not sys.objective.visible, "laufende Mission ist weg")
	ok(sys.relation("tilda") == 0 and sys.stat("sales") == 0 and not sys.is_done("demo_paket"), "Beziehungen, Zähler und Erledigtes sind weg")
	ok(not sys.markers.has_marker("mission:target"), "kein Missions-Marker mehr")
	GS.delete_save()

	print("Jede Art von Ziel")
	ok(StepTypes.names() == ["deliver", "enter_vehicle", "escape", "event", "goto", "hold", "sell", "talk", "wait"], "Register kennt alle Arten: %s" % str(StepTypes.names()))
	# goto (zu Fuß), Ort über pos
	var spot: Vector3 = sys.place_pos("ecke")
	put_player(spot + Vector3(-6, 0, 24))
	ok(test_mission("t_goto", [{"type": "goto", "pos": [spot.x, spot.z], "radius": 3.0, "mode": "foot", "text": "Geh hin"}]), "goto: gestartet")
	await secs(0.3)
	ok(sys.active_mission().get("id", "") == "t_goto", "goto: weit weg, noch nicht erledigt")
	var tgt := {}
	for m in sys.markers.all():
		if m["id"] == "mission:target":
			tgt = m
	ok(not tgt.is_empty(), "goto: Marker am Ziel")
	put_player(sys.snap(spot))
	await secs(0.4)
	ok(sys.is_done("t_goto"), "goto: am Ort erledigt")
	# goto nur im Fahrzeug
	ok(test_mission("t_goto_car", [{"type": "goto", "pos": [spot.x, spot.z], "radius": 6.0, "mode": "vehicle"}]), "goto (nur Fahrzeug): gestartet")
	await secs(0.4)
	ok(not sys.is_done("t_goto_car"), "goto (nur Fahrzeug): zu Fuß zählt nicht")
	var veh = main.spawn_vehicle("klein", Color(0.3, 0.3, 0.8), Transform3D(Basis(), spot + Vector3(0, 0, 3)))
	main.enter_vehicle(veh)
	await secs(0.5)
	ok(sys.is_done("t_goto_car") and main.player_mode() == "car", "goto (nur Fahrzeug): im Auto erledigt")
	main.exit_vehicle()
	await frames(3)
	veh.queue_free()
	# hold: zählt nur im Bereich
	put_player(spot + Vector3(-6, 0, 24))
	ok(test_mission("t_hold", [{"type": "hold", "pos": [spot.x, spot.z], "radius": 3.0, "seconds": 0.8}]), "hold: gestartet")
	await secs(0.5)
	ok(not sys.is_done("t_hold") and float(sys.runner.st.get("t", 0.0)) == 0.0, "hold: außerhalb läuft die Zeit nicht")
	put_player(sys.snap(spot))
	await secs(1.2)
	ok(sys.is_done("t_hold"), "hold: nach der Zeit im Bereich erledigt")
	# wait
	ok(test_mission("t_wait", [{"type": "wait", "seconds": 0.5}]), "wait: gestartet")
	await secs(0.2)
	ok(not sys.is_done("t_wait"), "wait: noch nicht")
	await secs(0.7)
	ok(sys.is_done("t_wait"), "wait: nach der Zeit erledigt")
	# talk (Ereignis eines anderen Kontakts zählt nicht)
	ok(test_mission("t_talk", [{"type": "talk", "target": "tilda"}]), "talk: gestartet")
	EV.send("contact_talked", {"contact": "kalle"})
	await frames(2)
	ok(not sys.is_done("t_talk"), "talk: falscher Kontakt zählt nicht")
	var tilda: Node3D = sys.contacts.figure("tilda")
	await face(tilda)
	await press("interact")
	await frames(3)
	ok(main.menus.kind == "talk", "talk: Tilda spricht")
	find_button(main.menus.root, "Okay").pressed.emit()
	await frames(5)
	ok(sys.is_done("t_talk"), "talk: nach dem Gespräch erledigt")
	# event mit Filter und Anzahl
	ok(test_mission("t_event", [{"type": "event", "event": "robbery_finished", "count": 2,
			"where": {"success": true, "loot": {">=": 50}}}]), "event: gestartet")
	EV.send("robbery_finished", {"shop": null, "loot": 500, "success": false})
	EV.send("robbery_finished", {"shop": null, "loot": 10, "success": true})
	await frames(2)
	ok(not sys.is_done("t_event") and sys.active_mission()["counter"] == "0 von 2", "event: Filter lässt Falsches durch? nein")
	EV.send("robbery_finished", {"shop": main, "loot": 80, "success": true})
	await frames(2)
	ok(sys.active_mission()["counter"] == "1 von 2", "event: ein Treffer zählt")
	EV.send("robbery_finished", {"shop": main, "loot": 200, "success": true})
	await frames(2)
	ok(sys.is_done("t_event"), "event: zweiter Treffer erledigt")
	ok(sys.stat("robberies") == 3 and sys.stat("robberies_failed") == 1, "Zähler robberies (3 geglückte) und robberies_failed (1)")
	# sell: Menge
	ok(test_mission("t_sell", [{"type": "sell", "grams": 10}]), "sell (Gramm): gestartet")
	EV.send("sale_made", {"total": 10.0, "grams": 4, "pos": Vector3.ZERO})
	await frames(2)
	ok(sys.active_mission()["counter"] == "4 von 10 g", "sell: Menge zählt (%s)" % sys.active_mission()["counter"])
	EV.send("sale_made", {"total": 10.0, "grams": 6, "pos": Vector3.ZERO})
	await frames(2)
	ok(sys.is_done("t_sell"), "sell: Menge erreicht")
	# enter_vehicle nur geklaute
	var stolen_before: int = sys.stat("cars_stolen")
	var entered_before: int = sys.stat("vehicles_entered")
	ok(test_mission("t_car", [{"type": "enter_vehicle", "source": "stolen"}]), "enter_vehicle: gestartet")
	EV.send("vehicle_entered", {"vehicle": null, "source": "own", "first_time": false, "info": {}})
	await frames(2)
	ok(not sys.is_done("t_car"), "enter_vehicle: eigenes Auto zählt nicht")
	EV.send("vehicle_entered", {"vehicle": null, "source": "parked", "first_time": true, "info": {}})
	await frames(2)
	ok(sys.is_done("t_car"), "enter_vehicle: geklautes Auto erledigt")
	ok(sys.stat("vehicles_entered") == entered_before + 2 and sys.stat("cars_stolen") == stolen_before + 1, "Zähler vehicles_entered und cars_stolen")
	# escape
	GS.set_attention(60.0)
	ok(test_mission("t_escape", [{"type": "escape", "below": 20.0, "seconds": 0.6}]), "escape: gestartet")
	await secs(0.9)
	ok(not sys.is_done("t_escape"), "escape: bei hoher Aufmerksamkeit läuft nichts")
	GS.set_attention(5.0)
	await secs(0.3)
	GS.set_attention(60.0)
	await secs(0.2)
	ok(not sys.is_done("t_escape") and float(sys.runner.st.get("t", 1.0)) == 0.0, "escape: Rückfall setzt die Zeit zurück")
	GS.set_attention(0.0)
	await secs(1.0)
	ok(sys.is_done("t_escape"), "escape: lange genug unauffällig, erledigt")
	# Zeitgrenze eines Schritts
	ok(test_mission("t_limit", [{"type": "hold", "pos": [spot.x + 50.0, spot.z], "seconds": 5.0, "time": 0.4}]), "Zeitgrenze am Schritt: gestartet")
	await secs(0.9)
	ok(sys.active_mission().is_empty() and not sys.is_done("t_limit") and sys.failed.get("t_limit", 0) == 1, "Zeitgrenze am Schritt lässt die Mission scheitern")
	# Voraussetzungen
	sys.add_mission({"id": "t_req", "title": "Gesperrt", "giver": "kalle", "steps": [{"type": "wait", "seconds": 0.1}],
			"requires": {"missions": ["t_goto"], "relation": {"kalle": 50}}})
	ok(not sys.start_mission("t_req"), "requires: Beziehung zu klein, Start abgelehnt")
	sys.add_relation("kalle", 50)
	ok(sys.start_mission("t_req"), "requires: Voraussetzungen erfüllt")
	sys.abort_mission()
	await frames(2)
	ok(sys.active_mission().is_empty(), "abort_mission beendet die Mission")

	print("Fehlerhafte Missionen")
	var errs: Array = sys.add_mission({"id": "t_bad", "title": "Kaputt", "steps": [{"type": "fliegen", "text": "?"}]})
	ok(not errs.is_empty() and String(errs[0]).contains("unbekannte Art 'fliegen'"), "unbekannte Art wird beim Anmelden gemeldet: %s" % str(errs))
	sys.defs["t_bad"] = {"id": "t_bad", "title": "Kaputt", "steps": [{"type": "fliegen"}]}
	ok(not sys.start_mission("t_bad") and sys.last_error.contains("fliegen") and sys.active_mission().is_empty(), "Start mit unbekannter Art: abgelehnt, klare Meldung, kein Absturz")
	errs = sys.add_mission({"id": "t_bad2", "title": "Kaputt", "steps": [{"type": "wait"}]})
	ok(not errs.is_empty() and String(errs[0]).contains("'seconds' fehlt"), "fehlendes Pflichtfeld wird gemeldet: %s" % str(errs))
	errs = sys.add_mission({"id": "t_bad3", "title": "Kaputt", "giver": "niemand", "steps": [{"type": "goto", "at": "nirgends"}]})
	ok(errs.size() == 2, "unbekannter Kontakt und Ort werden gemeldet: %s" % str(errs))
	ok(not sys.start_mission("gibt_es_nicht"), "unbekannte Mission wird abgelehnt")

	print("Marker")
	EV.send("marker_add", {"id": "t1", "pos": Vector3(5, 0, 5), "label": "Probe", "kind": "shop"})
	var found := {}
	for m in sys.markers.all():
		if m["id"] == "t1":
			found = m
	ok(not found.is_empty() and found["kind"] == "shop" and found["label"] == "Probe" and (found["pos"] as Vector3) == Vector3(5, 0, 5), "marker_add mit pos")
	EV.send("marker_remove", {"id": "t1"})
	ok(not sys.markers.has_marker("t1"), "marker_remove")
	EV.send("marker_add", {"id": "t2", "pos": Vector3.ZERO, "kind": "unsinn"})
	var kind2 := ""
	for m in sys.markers.all():
		if m["id"] == "t2":
			kind2 = m["kind"]
	ok(kind2 == "info", "unbekannte Art wird zu info")
	EV.send("marker_add", {"id": "t3", "label": "ohne Ort"})
	ok(not sys.markers.has_marker("t3"), "Marker ohne Ort wird ignoriert")
	var holder := Node3D.new()
	main.add_child(holder)
	holder.global_position = Vector3(1, 0, 2)
	EV.send("marker_add", {"id": "t4", "node": holder, "label": "folgt", "kind": "police"})
	holder.global_position = Vector3(7, 0, 9)
	var p4 := Vector3.ZERO
	for m in sys.markers.all():
		if m["id"] == "t4":
			p4 = m["pos"]
	ok(p4 == Vector3(7, 0, 9), "marker_add mit node: folgt dem Knoten")
	holder.queue_free()
	await frames(3)
	ok(not sys.markers.has_marker("t4"), "Marker verschwindet mit seinem Knoten")
	EV.send("marker_add", {"id": "t5", "pos": Vector3(3, 0, 3), "kind": "mission", "label": "Säule"})
	ok(main.get_node_or_null("Marker_t5") != null, "Missions-Marker bekommt einen Ring am Boden")
	EV.send("marker_remove", {"id": "t5"})
	EV.send("marker_remove", {"id": "t2"})

	print("Zähler")
	var s0: int = sys.stat("sales")
	EV.send("sale_made", {"total": 25.0, "grams": 2, "pos": Vector3.ZERO})
	ok(sys.stat("sales") == s0 + 1, "sale_made wird gezählt")
	var v0: int = sys.stat("vehicles_entered")
	EV.send("vehicle_entered", {"vehicle": null, "source": "traffic", "first_time": true, "info": {}})
	ok(sys.stat("vehicles_entered") == v0 + 1 and sys.stat("cars_stolen") == stolen_before + 2, "vehicle_entered wird gezählt, geklaute extra")
	ok(sys.stat("gibt_es_nicht") == 0, "unbekannter Zähler ist 0")

	print("Karte (M) und Missionen (L)")
	put_player(spot)
	await frames(3)
	await press("map")
	ok(main.menus.kind == "map" and paused, "M öffnet die Karte und hält das Spiel an")
	ok(find_control_of_class(main.menus.root, "BigMap") != null, "die große Karte ist im Fenster")
	await press("map")
	await frames(2)
	ok(not main.menus.is_open() and not paused, "M schließt sie wieder, das Spiel läuft")
	await press("missions")
	ok(main.menus.kind == "missions" and paused, "L öffnet die Übersicht und hält das Spiel an")
	await press("missions")
	await frames(2)
	ok(not main.menus.is_open() and not paused, "L schließt sie wieder")
	await press("map")
	await press("pause")
	await frames(2)
	ok(not main.menus.is_open() and not paused, "Esc schließt die Karte")
	await press("map")
	await press("missions")
	ok(main.menus.kind == "map", "L im offenen Kartenfenster ändert nichts")
	main.menus.close()
	await frames(3)

	print("Probe-Mission abschaltbar")
	main.queue_free()
	await frames(5)
	main = null
	await start_main({"nodemo": "1"})
	sys = main.systems.get("game", null)
	ok(sys != null and not sys.demo_enabled, "--nodemo schaltet die Vorführung ab")
	ok(sys.contacts.figure("kalle") == null and sys.offers().is_empty() and not sys.defs.has("demo_paket"), "ohne Vorführung: keine Figuren, keine Mission")

	GS.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func find_control_of_class(node: Node, cls: String) -> Node:
	if node.get_script() != null and String((node.get_script() as Script).get_global_name()) == cls:
		return node
	for c in node.get_children():
		var r := find_control_of_class(c, cls)
		if r != null:
			return r
	return null

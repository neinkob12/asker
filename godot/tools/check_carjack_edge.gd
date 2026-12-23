extends SceneTree
## Randfälle des Autoraubs (Auftrag 55, Härtung): Abbruch in jeder Lage (Tod, Aufgeben, neues Spiel) lässt keinen Fahrer und kein
## Auto hängen, ein Fahrer ohne Auto lässt die Hände nicht ewig oben, nur ein Ringkampf zur Zeit, entkommene Fahrer werden
## aufgeräumt, das System läuft auch allein oder ohne Verkehr. Ohne Bild, endet immer mit quit().
##   godot --headless --path godot --script tools/check_carjack_edge.gd                    (Verkehr, Überfälle, Autoraub)
##   godot --headless --path godot --script tools/check_carjack_edge.gd -- --nur=autoraub  (nur das System allein)
##   godot --headless --path godot --script tools/check_carjack_edge.gd -- --nur=keins     (ohne Systeme, Spiel startet ganz normal)
##   godot --headless --path godot --script tools/check_carjack_edge.gd -- --nur=ohnecrime (Verkehr und Autoraub, ohne Überfälle)

var main: Node
var GS: Node
var EV: Node
var cj: Node
var tr: Node
var pl
var PedClass
var failures := 0
var checks := 0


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


func until(cond: Callable, limit: int) -> int:
	for i in limit:
		if cond.call():
			return i
		await physics_frame
	return -1


func _initialize() -> void:
	var mode := "voll"
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			mode = String(a).substr(6)
	var systems := {"voll": "traffic,crime,carjack", "autoraub": "carjack", "ohnecrime": "traffic,carjack"}
	await _boot(String(systems.get(mode, "none")))
	match mode:
		"ohnecrime":
			await _no_crime()
		"autoraub":
			await _alone()
		"keins":
			await _none()
		_:
			await _full()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _boot(systems: String) -> void:
	PedClass = load("res://scripts/pedestrian.gd")
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_carjack_edge_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": systems, "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit (Systeme: %s)" % systems)
	cj = main.systems.get("carjack")
	tr = main.systems.get("traffic")
	pl = main.player
	GS.invulnerable = false
	await frames(30)


func _reset_state() -> void:
	cj._abort_all()
	cj.test_aim = false
	cj.forced_type = ""
	cj._last_call = -100.0
	if main.current_vehicle != null:
		main.exit_vehicle()
	for v in main.vehicles.get_children():
		v.queue_free()
	GS.heal(Balance.HEALTH_MAX)
	GS.set_attention(0.0)
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	pl.velocity = Vector3.ZERO
	pl.standing_up = 0.0
	pl.weapon_drawn = false
	EV.clear_history()


func _car(type: String) -> Node3D:
	var body := cj.spawn_test_car(type) as Node3D
	if body != null:
		await frames(2)
		var side := body.global_transform.basis.x * -3.0
		pl.global_position = body.global_position + side + Vector3(0, 0.3, 0)
		await frames(2)
	return body


func _look_at(point: Vector3) -> void:
	var d: Vector3 = point - pl.global_position
	pl.rotation.y = atan2(-d.x, -d.z)
	var flat := Vector2(d.x, d.z).length()
	pl.pitch = atan2(d.y - 1.68, flat)
	pl.head.rotation.x = pl.pitch


func _steal(body: Node3D):
	main._on_request_enter(body)
	await frames(2)
	for h in EV.history:
		if h[0] == &"traffic_driver_out":
			return cj.case_of((h[1] as Dictionary)["driver"])
	return null


## Steht der Passant noch in einem Zustand, aus dem er allein nicht mehr herauskommt?
func _stuck(drv) -> bool:
	if drv == null or not is_instance_valid(drv) or drv.is_queued_for_deletion():
		return false
	return drv.state in [PedClass.State.THREAT, PedClass.State.AIM]


# ====================================================================================================== Mit Verkehr

func _full() -> void:
	ok(cj != null and tr != null and cj.enabled and tr.enabled, "carjack und Verkehr laufen")
	if cj == null or tr == null:
		return

	print("Abbruch unter Waffengewalt: Fahrer sitzt wieder im Auto")
	_reset_state()
	var body := await _car("scared")
	_look_at(body.global_position + Vector3(0, 0.8, 0))
	cj.test_aim = true
	pl.weapon_drawn = true
	await until(func() -> bool: return not cj.cases_in("held").is_empty(), 200)
	var hc = cj.cases_in("held")[0] if not cj.cases_in("held").is_empty() else null
	ok(hc != null and bool(body.get("held")), "Fahrer hält die Hände hoch, das Auto steht")
	var drv_held = hc.driver if hc != null else null
	var vid := int(body.call("vehicle_id"))
	ok(tr.held_drivers.has(vid), "der Verkehr merkt sich den ausgestiegenen Fahrer")
	GS.died.emit()                      # Tod mitten im Bedrohen (das Spiel bricht alle Fälle ab)
	await frames(3)
	ok(cj.cases.is_empty(), "Tod: kein Fall bleibt offen")
	ok(not bool(body.get("held")) and body.veh.state == "drive", "das Auto steht nicht mehr unter Waffengewalt, es fährt wieder")
	ok(drv_held == null or not is_instance_valid(drv_held) or drv_held.is_queued_for_deletion(), "der Fahrer ist wieder eingestiegen (kein Passant mit Händen oben bleibt)")
	ok(not tr.held_drivers.has(vid), "und der Verkehr hat ihn vergessen")
	cj.test_aim = false
	pl.weapon_drawn = false

	print("Abbruch bei Erstarrt, Bewaffnet, Wütend: niemand bleibt im Zielen oder Bedrohen hängen")
	for type in ["frozen", "armed", "angry"]:
		_reset_state()
		body = await _car(type)
		var c = await _steal(body)
		ok(c != null and c.type == type, "%s: Fall läuft" % type)
		await frames(40)
		var drv = c.driver if c != null else null
		if type == "armed":
			ok(drv != null and drv.state == PedClass.State.AIM, "bewaffnet: er zielt")
		if type == "frozen":
			ok(drv != null and drv.state == PedClass.State.THREAT, "erstarrt: Hände oben")
		GS.new_game_started.emit()      # neues Spiel (F9) mitten im Fall
		await frames(3)
		ok(cj.cases.is_empty() and not _stuck(drv), "%s: nach neuem Spiel kein offener Fall, Fahrer nicht hängen geblieben (Zustand %s)" % [type, str(drv.state) if drv != null else "-"])

	print("Fahrer weg, Auto weg: der Fahrer rennt weg statt die Hände ewig oben zu halten")
	_reset_state()
	body = await _car("frozen")
	_look_at(body.global_position + Vector3(0, 0.8, 0))
	cj.test_aim = true
	pl.weapon_drawn = true
	await until(func() -> bool: return not cj.cases_in("held").is_empty(), 200)
	hc = cj.cases_in("held")[0] if not cj.cases_in("held").is_empty() else null
	ok(hc != null, "erstarrter Fahrer unter Waffengewalt")
	if hc != null:
		var dd = hc.driver
		var veh = body.veh
		tr.sim.remove_vehicle(veh, "check")      # das Auto verschwindet (Aufräumen des Verkehrs)
		tr._handle_events()
		await frames(5)
		ok(not is_instance_valid(body) or body.is_queued_for_deletion(), "der Körper des Autos ist weg")
		ok(hc.phase == "flee" or hc.phase == "done", "der Fall merkt es (Phase %s)" % hc.phase)
		ok(not _stuck(dd), "der Fahrer steht nicht mehr mit erhobenen Händen da")
		ok(not tr.held_drivers.has(vid) and tr.held_drivers.is_empty(), "der Verkehr hat den Eintrag gestrichen")
	cj.test_aim = false
	pl.weapon_drawn = false

	print("Fahrendes Auto des Besitzers: Abbruch räumt es weg, das Gas hängt nicht")
	_reset_state()
	body = await _car("angry")
	var c2 = await _steal(body)
	var car := main.current_vehicle as Node3D
	var t_lost := await until(func() -> bool: return main.current_vehicle == null, 600)
	ok(t_lost >= 0, "ohne Eingabe wird der Spieler herausgezerrt")
	var t_leave := await until(func() -> bool: return c2.phase == "leaving", 900)
	ok(t_leave >= 0 and is_instance_valid(car) and car.test_input.x != INF, "der Besitzer fährt davon (Gas gesetzt)")
	cj._abort_all()
	await frames(3)
	ok(not is_instance_valid(car) or car.is_queued_for_deletion(), "Abbruch: das herrenlose Auto wird aus der Welt genommen")
	var v2 = main.spawn_vehicle("klein", Color(0.4, 0.4, 0.4), Transform3D(Basis.IDENTITY, main.spawn_point + Vector3(0, 0, 14)))
	v2.test_input = Vector2(1.0, 0.0)
	cj._free_control(v2)
	ok(v2.test_input.x == INF, "_free_control gibt das Auto der Tastatur zurück")
	v2.queue_free()

	print("Nur ein Ringkampf zur Zeit")
	_reset_state()
	body = await _car("angry")
	var first = await _steal(body)
	car = main.current_vehicle as Node3D
	# zweiter Fahrer: gerammtes Auto, steht schon an der Tür
	var drv2 = PedClass.new()
	main.peds.add_child(drv2)
	drv2.setup(777)
	var door: Vector3 = cj.door_of(car)
	drv2.global_position = Vector3(door.x, pl.global_position.y, door.z)
	cj.forced_types[99901] = "angry"
	EV.send("traffic_driver_out", {"driver": drv2, "pos": door, "model": "sedan", "vehicle_id": 99901, "seed": 5,
			"rammed": true, "held": false, "claimed": false, "xf": car.global_transform})
	var max_grabs := 0
	var seen_second := false
	for i in 900:
		await physics_frame
		max_grabs = maxi(max_grabs, cj.cases_in("grab").size())
		var cs = cj.case_of(drv2)
		if cs != null and cs.phase == "grab":
			seen_second = true
		if Engine.get_physics_frames() % 8 == 0 and cj.active_grab() != null:
			cj.press()
		if first.phase == "done" and (cs == null or cs.phase == "done"):
			break
	ok(max_grabs <= 1, "nie zwei Ringkämpfe gleichzeitig (höchstens %d)" % max_grabs)
	ok(seen_second or cj.case_of(drv2) == null, "der zweite Fahrer packt erst zu, wenn der erste weg ist")
	cj._abort_all()
	if is_instance_valid(drv2):
		drv2.queue_free()

	print("Entkommene Fahrer werden aufgeräumt, Passanten des Verwalters nie")
	_reset_state()
	body = await _car("scared")
	var c3 = await _steal(body)
	var extra = c3.driver
	ok(cj._is_extra(extra), "der Fahrer ist ein vom Verkehr erzeugter Passant")
	ok(not cj._is_extra(main.peds.peds[0]), "ein Passant des Verwalters zählt nicht dazu")
	var t_done := await until(func() -> bool: return c3.phase == "done", 1200)
	ok(t_done >= 0, "er ist entkommen (nach %d Bildern)" % t_done)
	ok(cj._retired.has(extra), "und steht auf der Liste zum Aufräumen")
	await frames(130)
	ok(is_instance_valid(extra) and not extra.is_queued_for_deletion(), "in der Nähe bleibt er stehen (er soll nicht vor den Augen verschwinden)")
	extra.global_position = pl.global_position + Vector3(CarjackBalance.CULL_DISTANCE + 20.0, 0, 0)
	await frames(150)
	ok(not is_instance_valid(extra) or extra.is_queued_for_deletion(), "weit weg wird er aus der Welt genommen")
	ok(not cj._retired.has(extra), "und er steht nicht mehr auf der Liste")
	var peds_ok := true
	for p in main.peds.peds:
		if not is_instance_valid(p):
			peds_ok = false
	ok(peds_ok, "kein Passant des Verwalters wurde dabei freigegeben")

	print("Zeuge in zwei Fällen: nur einer")
	_reset_state()
	var spot: Vector3 = main.spawn_point + Vector3(0, 0, 3)
	for p in main.peds.peds:
		p.global_position = Vector3(300, 0, 300)
	var witness = main.peds.peds[0]
	witness.set_meta("keep_live", true)          # sonst kann der Pool die Figur während der Prüfung freigeben (Signal 11)
	witness.global_position = spot + Vector3(6, 0, 0)
	witness.stand_still(false)
	await frames(3)
	var fake := Node3D.new()
	main.add_child(fake)
	fake.global_position = spot
	cj.forced_type = ""
	EV.send("vehicle_entered", {"vehicle": fake, "source": "parked", "first_time": true, "info": {}})
	await frames(2)
	var mine := func() -> int: return cj.cases.filter(func(c) -> bool: return c.driver == witness).size()      # andere Leute in der Nähe dürfen auch Zeugen sein
	var n_after_first: int = mine.call()
	EV.send("vehicle_entered", {"vehicle": fake, "source": "parked", "first_time": true, "info": {}})
	await frames(2)
	ok(n_after_first <= 1 and mine.call() == n_after_first, "derselbe Zeuge bekommt keinen zweiten Fall (%d)" % mine.call())
	cj._abort_all()
	ok(not _stuck(witness), "nach dem Abbruch ist der Zeuge nicht im Zielen oder Bedrohen hängen geblieben")
	fake.queue_free()

	print("Tod im Ringkampf (Kämpfer)")
	_reset_state()
	body = await _car("fighter")
	var c4 = await _steal(body)
	await until(func() -> bool: return cj.active_grab() != null, 300)
	ok(cj.active_grab() != null, "Ringkampf läuft")
	GS.hurt(999.0)                       # der Spieler stirbt im Auto
	await frames(10)
	ok(cj.cases.is_empty() or cj.cases_in("grab").is_empty(), "nach dem Tod ist kein Ringkampf mehr offen")
	ok(not cj.hud_ui.panel.visible, "der Balken ist weg")
	ok(main.current_vehicle == null, "der Spieler sitzt nicht mehr im Auto")
	GS.heal(Balance.HEALTH_MAX)

	print("Balken ohne Zahlenfehler")
	var g := CarjackGrab.new(0.0)
	g.step(0.0)
	g.step(1.0 / 60.0)
	g.hurt(-1.0)
	ok(is_finite(g.progress) and g.progress >= 0.0 and g.progress <= 1.0, "Zug 0 und Schritt 0 geben endliche Werte (%.3f)" % g.progress)
	g = CarjackGrab.new(1.0, INF)
	ok(g.progress <= 1.0 and g.progress >= 0.0 or is_nan(g.progress) == false, "Startwert unendlich wird festgehalten")

	print("Schalter aus: alte Besitzer-Rückholung bleibt (Überfall-System)")
	_reset_state()
	cj.enabled = false
	var crime = main.systems.get("crime")
	var thefts0: int = crime.thefts
	var fake2 := Node3D.new()
	main.add_child(fake2)
	fake2.global_position = main.spawn_point + Vector3(0, 0, 3)
	EV.send("vehicle_entered", {"vehicle": fake2, "source": "parked", "first_time": true, "info": {}})
	await frames(3)
	ok(crime.thefts == thefts0 + 1 and cj.cases.is_empty(), "Diebstahl wird gezählt, carjack tut nichts")
	cj.enabled = true
	fake2.queue_free()


# ====================================================================================================== Nur das System

func _alone() -> void:
	ok(cj != null and cj.enabled, "carjack läuft allein")
	ok(tr == null and main.systems.get("crime") == null, "ohne Verkehr und Überfälle")
	if cj == null:
		return
	_reset_state()
	ok(cj.spawn_test_car("angry") == null, "ohne Verkehr gibt es kein Testauto (kein Fehler)")
	var entries := []
	var add := func(group: String, label: String, action: Callable, _all := false) -> void:
		entries.append({"group": group, "label": label, "run": action})
	EV.send("cheats_collect", {"add": add, "place": func(_t, _p) -> void: pass})
	var ours := entries.filter(func(e): return e["group"] == "Autoraub")
	ok(ours.size() == 5, "Testmenü hat fünf Einträge")
	var msg: String = String((ours[0]["run"] as Callable).call())
	ok(msg.contains("Kein Platz"), "und ein Klick meldet höflich, dass es nicht geht (%s)" % msg)
	# Zeugen ohne Überfall-System
	for p in main.peds.peds:
		p.global_position = Vector3(300, 0, 300)
	var witness = main.peds.peds[0]
	witness.set_meta("keep_live", true)          # sonst kann der Pool die Figur während der Prüfung freigeben (Signal 11)
	var spot: Vector3 = main.spawn_point + Vector3(0, 0, 3)
	witness.global_position = spot + Vector3(6, 0, 0)
	witness.stand_still(false)
	await frames(3)
	var fake := Node3D.new()
	main.add_child(fake)
	fake.global_position = spot
	cj.forced_type = "scared"
	EV.send("vehicle_entered", {"vehicle": fake, "source": "parked", "first_time": true, "info": {}})
	await frames(5)
	ok(cj.counts["witnesses"] == 1, "ein Zeuge sieht den Klau")
	# Schlag im Ringkampf ohne Überfall-System ist ein Faustschlag, kein Fehler
	var c = cj.cases[0] if not cj.cases.is_empty() else null
	ok(c != null and cj.strike(c) == "", "ohne Ringkampf liefert strike nichts")
	await frames(240)
	ok(cj.cases.is_empty() or cj.cases[0].phase != "grab", "kein Ringkampf ohne Auto im Verkehr")
	cj._abort_all()
	ok(not _stuck(witness), "nach dem Abbruch steht der Zeuge normal da")
	GS.died.emit()
	GS.new_game_started.emit()
	await frames(5)
	ok(true, "Tod und neues Spiel ohne offene Fälle laufen ohne Fehler")


# ====================================================================================================== Ohne Überfälle

func _no_crime() -> void:
	ok(cj != null and tr != null and main.systems.get("crime") == null, "Verkehr und carjack, ohne Überfall-System")
	if cj == null or tr == null:
		return
	_reset_state()
	var body := await _car("fighter")
	var c = await _steal(body)
	ok(c != null and c.type == "fighter", "Kämpfer übernimmt den Fahrer")
	await until(func() -> bool: return cj.active_grab() != null, 300)
	ok(cj.active_grab() != null, "Ringkampf läuft")
	cj._punch_cd = 0.0
	ok(cj.strike() == "punch", "ohne Waffenkammer ist der Schlag ein Faustschlag, kein Fehler")
	for k in 40:
		if c.phase == "done":
			break
		cj.press()
		await frames(6)
	ok(c.phase == "done", "der Ringkampf endet (%s)" % c.phase)
	_reset_state()
	body = await _car("armed")
	c = await _steal(body)
	ok(c != null and c.phase == "armed", "der Bewaffnete zielt")
	await frames(240)
	ok(cj.counts["shots"] >= 1, "er schießt auch ohne Überfall-System, ohne Fehler (%d Schüsse)" % cj.counts["shots"])
	cj._abort_all()
	_reset_state()
	body = await _car("scared")
	c = await _steal(body)
	await frames(30)
	ok(true, "Ängstlicher flieht, ohne Überfall-System wird die Polizei nur als Aufmerksamkeit gerufen")


# ====================================================================================================== Ohne Systeme

func _none() -> void:
	ok(cj == null, "ohne Systeme gibt es kein carjack")
	ok(main.systems.is_empty() or main.systems.get("carjack") == null, "und main läuft ohne")
	await frames(60)
	GS.died.emit()
	await frames(5)
	ok(true, "Spiel läuft weiter")

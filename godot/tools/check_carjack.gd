extends SceneTree
## Prüft den Autoraub (Auftrag 55): Fahrer-Typen, Ringkampf (gewinnen, verlieren, schlagen, schießen), Bedrohen vor dem Klau,
## Zeugen am geparkten Auto, Ergebnis-Ereignisse und Testmenü. Ohne Bild, endet immer mit quit().
##   godot --headless --path godot --script tools/check_carjack.gd
## Teil 1 ist reine Rechnung (Typen, Balken), Teil 2 startet das Spiel mit `--systems=traffic,crime,carjack`.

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


## Wartet bis `cond` stimmt, höchstens `limit` Bilder. Gibt die gewarteten Bilder zurück (−1: nie).
func until(cond: Callable, limit: int) -> int:
	for i in limit:
		if cond.call():
			return i
		await physics_frame
	return -1


func _initialize() -> void:
	_pure()
	await _scene()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ====================================================================================================== Teil 1: Rechnung

func _pure() -> void:
	print("Fahrer-Typen")
	var counts := {}
	var n := 6000
	for i in n:
		var t := CarjackTypes.of_seed(i * 7919 + 13)
		counts[t] = int(counts.get(t, 0)) + 1
	var spread_ok := true
	for e in CarjackBalance.TYPE_SHARES:
		var share := float(counts.get(e[0], 0)) / n
		print("    %-8s %.3f (Soll %.2f)" % [e[0], share, float(e[1])])
		if absf(share - float(e[1])) > 0.03:
			spread_ok = false
	ok(spread_ok, "Anteile der fünf Typen liegen bei den Stellwerten (±3 %)")
	ok(counts.size() == 5, "alle fünf Typen kommen vor")
	ok(CarjackTypes.of_seed(4242) == CarjackTypes.of_seed(4242), "derselbe Samen gibt immer denselben Typ")
	ok(CarjackTypes.pick(0.0) == "scared" and CarjackTypes.pick(0.999) == "frozen", "pick: erster und letzter Anteil")
	ok(CarjackTypes.attacks("angry") and CarjackTypes.attacks("fighter") and not CarjackTypes.attacks("scared") and not CarjackTypes.attacks("armed"), "wütend und Kämpfer greifen an, die anderen nicht")

	print("Ringkampf (Rechnung)")
	var dt := 1.0 / 60.0
	var g := CarjackGrab.new()
	var t := 0.0
	while not g.is_over() and t < 20.0:
		g.step(dt)
		t += dt
	ok(g.result == "lost" and t < 4.0, "ohne Eingabe verliert der Spieler schnell (%.1f s)" % t)
	g = CarjackGrab.new()
	t = 0.0
	var next_press := 0.0
	while not g.is_over() and t < 20.0:
		if t >= next_press:
			g.press()
			next_press += 1.0 / 6.0
		g.step(dt)
		t += dt
	ok(g.result == "won" and t < 6.0, "mit sechs Tastendrücken je Sekunde gewinnt er (%.1f s, %d Drücke)" % [t, g.presses])
	g = CarjackGrab.new()
	t = 0.0
	next_press = 0.0
	while not g.is_over() and t < 20.0:
		if t >= next_press:
			g.press()
			next_press += 1.0 / 2.0
		g.step(dt)
		t += dt
	ok(g.result == "lost", "mit nur zwei Drücken je Sekunde reicht es nicht (%.1f s)" % t)
	var ga := CarjackGrab.new(1.0)
	var gf := CarjackGrab.new(float(CarjackBalance.GRAB_PULL_BY_TYPE["fighter"]))
	var ta := 0.0
	var tf := 0.0
	while not ga.is_over():
		ga.step(dt)
		ta += dt
	while not gf.is_over():
		gf.step(dt)
		tf += dt
	ok(tf < ta, "der Kämpfer zieht stärker als der Wütende (%.2f s gegen %.2f s)" % [tf, ta])
	g = CarjackGrab.new()
	g.punch()
	g.punch()
	g.punch()
	ok(g.result == "won" and g.punches == 3, "drei Faustschläge gewinnen den Ringkampf")
	g = CarjackGrab.new()
	g.shoot()
	g.shoot()
	ok(g.result == "won" and g.shots == 2, "zwei Schüsse gewinnen ihn auch")
	g = CarjackGrab.new()
	g.hurt(0.5)
	ok(g.result == "lost", "ein harter Treffer des Kämpfers kann ihn kippen")
	g = CarjackGrab.new()
	g.press()
	g.step(dt)
	var p1 := g.progress
	g.result = "won"
	g.press()
	g.step(dt)
	ok(is_equal_approx(g.progress, p1), "nach dem Ende ändert sich nichts mehr")


# ====================================================================================================== Teil 2: Spiel

## Alle Passanten weit weg, auch Mitfahrer der Autos von vorhin (Auftrag 67): Sie wären echte Zeugen.
func _clear_street(but: Node = null) -> void:
	for p in get_nodes_in_group("pedestrians"):
		if p.role == "civil" and p != but:
			p.global_position = Vector3(300, 0, 300)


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


## Ein stehendes Auto mit dem Typ vor dem Spieler (Testmenü-Weg), der Spieler direkt daneben auf dem Gehweg.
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


## Das Auto stehlen, wie es die Taste E tut. Gibt den Fall zurück (oder null).
func _steal(body: Node3D):
	main._on_request_enter(body)
	await frames(2)
	for h in EV.history:
		if h[0] == &"traffic_driver_out":
			return cj.case_of((h[1] as Dictionary)["driver"])
	return null


func _last_result() -> String:
	var r := ""
	for h in EV.history:
		if h[0] == &"carjack_resolved":
			r = String((h[1] as Dictionary)["result"])
	return r


func _scene() -> void:
	PedClass = load("res://scripts/pedestrian.gd")
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_carjack_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,crime,carjack", "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	cj = main.systems.get("carjack")
	tr = main.systems.get("traffic")
	pl = main.player
	ok(cj != null and cj.enabled, "System carjack ist geladen und an")
	ok(tr != null and tr.enabled, "Verkehr läuft")
	if cj == null or tr == null:
		return
	GS.invulnerable = false
	await frames(30)

	print("Wütender Fahrer: Ringkampf verloren")
	_reset_state()
	var body := await _car("angry")
	ok(body != null and body.has_method("hijack"), "Testauto steht im Verkehr")
	if body == null:
		return
	var vid := int(body.call("vehicle_id"))
	ok(cj.type_for(int(body.call("driver_seed")), vid) == "angry", "das Testauto hat einen wütenden Fahrer")
	var c = await _steal(body)
	ok(c != null and c.type == "angry", "E auf das Auto: der Verkehr übergibt den Fahrer (claimed), Typ wütend")
	var claimed := false
	for h in EV.history:
		if h[0] == &"traffic_driver_out" and bool((h[1] as Dictionary).get("claimed", false)):
			claimed = true
	ok(claimed, "Ereignis traffic_driver_out trägt claimed")
	ok(main.current_vehicle != null and main.player_mode() == "car", "der Spieler sitzt im gestohlenen Auto")
	ok(c != null and c.driver != null and c.driver.is_inside_tree(), "der Fahrer steht als Passant in der Welt")
	var hp0: float = GS.health
	var t_grab := await until(func() -> bool: return cj.active_grab() != null, 240)
	ok(t_grab >= 0, "der Wütende erreicht die Fahrertür und packt zu (nach %d Bildern)" % t_grab)
	ok(EV.count("carjack_grab") == 1, "Ereignis carjack_grab")
	var g0: CarjackGrab = cj.last_grab
	await frames(20)
	ok(g0 != null and g0.progress < CarjackBalance.GRAB_START, "ohne Eingabe sinkt der Balken (%.2f)" % (g0.progress if g0 != null else -1.0))
	ok(cj.hud_ui.panel.visible, "Balken ist am HUD zu sehen")
	var t_lost := await until(func() -> bool: return main.current_vehicle == null, 400)
	ok(t_lost >= 0, "ohne Eingabe wird der Spieler aus dem Auto gezerrt (nach %d Bildern)" % t_lost)
	ok(_last_result() == "pulled_out", "Ereignis carjack_resolved: pulled_out")
	ok(GS.health < hp0 - 5.0, "der Spieler nimmt Schaden (%.0f → %.0f)" % [hp0, GS.health])
	ok(pl.standing_up > 0.0 or pl.standing_up == 0.0 and pl.active, "der Spieler steht wieder draußen (Taumeln %.2f s)" % pl.standing_up)
	ok(main.player_mode() == "", "draußen, nicht mehr im Auto")
	var veh_after: Node3D = c.vehicle
	ok(veh_after != null and is_instance_valid(veh_after) and veh_after.is_in_group("vehicles"), "das Auto steht noch da (gehört dem Fahrer)")
	await frames(30)
	ok(c.phase == "reclaim" and c.driver.state == PedClass.State.ORDER or c.phase == "reclaim", "er steht erst am Auto und holt es sich (Phase %s)" % c.phase)
	var t_off := await until(func() -> bool: return c.phase == "leaving" or c.phase == "done", 600)
	ok(t_off >= 0 and (not is_instance_valid(c.driver) or c.driver.is_queued_for_deletion() or not c.driver.visible), "der Fahrer steigt ein (nach %d Bildern)" % t_off)
	var t_gone := await until(func() -> bool: return c.phase == "done", 600)
	ok(t_gone >= 0, "und fährt davon, das Auto ist danach aus der Welt")

	print("Wütender Fahrer: Ringkampf gewonnen")
	_reset_state()
	body = await _car("angry")
	c = await _steal(body)
	await until(func() -> bool: return cj.active_grab() != null, 240)
	ok(cj.active_grab() != null, "Ringkampf läuft")
	var hammered := [0]
	var t_win := await until(func() -> bool:
		if Engine.get_physics_frames() % 10 == 0:
			cj.press()
			hammered[0] += 1
		return c.phase == "done", 600)
	ok(t_win >= 0 and _last_result() == "escaped", "mit Hämmern gewinnt der Spieler: escaped (%d Drücke, %d Bilder)" % [hammered[0], t_win])
	ok(main.current_vehicle != null, "er sitzt noch im Auto")
	ok(c.driver != null and is_instance_valid(c.driver) and c.driver.state == PedClass.State.FLEE, "der Fahrer ist abgewehrt und rennt weg")
	await frames(10)
	ok(cj.counts["pulled_out"] == 1 and cj.counts["escaped"] == 1, "Zähler: einmal herausgezerrt, einmal entkommen")

	print("Kämpfer: schlägt zu, Faustschläge des Spielers")
	_reset_state()
	body = await _car("fighter")
	c = await _steal(body)
	await until(func() -> bool: return cj.active_grab() != null, 240)
	var hp1: float = GS.health
	for k in 14:
		cj.press()
		await frames(8)
	ok(GS.health < hp1, "der Kämpfer trifft durch das Fenster (%.0f → %.0f)" % [hp1, GS.health])
	ok(c.grab != null and c.grab.pull > 1.0, "und zieht stärker als ein Wütender (%.2f)" % (c.grab.pull if c.grab != null else 0.0))
	if c.grab != null and c.phase == "grab":
		var hp_drv: float = c.driver.health
		c.grab.progress = 0.2                 # sonst gewinnt der Spieler schon vorher (der Balken ist fast voll)
		for k in 3:
			cj._punch_cd = 0.0
			var how: String = cj.strike()
			if c.phase == "done":
				break
			await frames(14)
		var hp_now: float = c.driver.health if is_instance_valid(c.driver) else 0.0
		ok(hp_now < hp_drv or c.phase == "done", "Faustschläge treffen den Fahrer (%.0f → %.0f)" % [hp_drv, hp_now])
		var t_down := await until(func() -> bool: return c.phase == "done", 200)
		ok(t_down >= 0 and _last_result() == "driver_down", "drei Schläge werfen ihn um: driver_down")
	ok(main.current_vehicle != null, "der Spieler sitzt noch im Auto")

	print("Schuss auf den Fahrer im Ringkampf")
	_reset_state()
	var crime: Node = main.systems.get("crime")
	ok(crime != null and crime.armory != null, "Überfall-System liefert die Waffen")
	crime.armory.give("pistol")
	body = await _car("angry")
	c = await _steal(body)
	await until(func() -> bool: return cj.active_grab() != null, 240)
	var mag0: int = int(crime.armory.ammo["pistol"]["mag"])
	cj._punch_cd = 0.0
	var how2: String = cj.strike()
	ok(how2 == "shot", "mit geladener Waffe ist der Schlag ein Schuss")
	ok(int(crime.armory.ammo["pistol"]["mag"]) == mag0 - 1, "eine Patrone weniger im Magazin (%d → %d)" % [mag0, int(crime.armory.ammo["pistol"]["mag"])])
	ok(EV.count("carjack_shot") >= 1 and EV.count("weapon_fired") >= 1, "Ereignisse carjack_shot und weapon_fired")
	for k in 3:
		if c.phase == "done":
			break
		cj._punch_cd = 0.0
		cj.strike()
		await frames(8)
	var t_end := await until(func() -> bool: return c.phase == "done", 200)
	ok(t_end >= 0 and (_last_result() == "driver_down" or _last_result() == "escaped"), "der Ringkampf ist zu Ende (%s)" % _last_result())
	crime.armory.reset()

	print("Ängstlicher Fahrer: flieht und ruft die Polizei")
	_reset_state()
	body = await _car("scared")
	c = await _steal(body)
	ok(c != null and c.type == "scared" and c.phase == "flee", "ängstlich: rennt weg")
	ok(c.driver.state == PedClass.State.FLEE, "Fahrer ist im Zustand Flucht")
	var att0: float = GS.attention
	var calls0: int = cj.counts["police_calls"]
	await until(func() -> bool: return cj.counts["police_calls"] > calls0, 400)
	ok(cj.counts["police_calls"] == calls0 + 1 and EV.count("carjack_police_called") == 1, "er ruft die Polizei")
	ok(GS.attention > att0, "die Aufmerksamkeit steigt (%.0f → %.0f)" % [att0, GS.attention])
	await until(func() -> bool: return c.phase == "done", 1100)
	ok(_last_result() == "escaped", "Ausgang escaped, nie ein Ringkampf (Zähler %d)" % int(cj.counts["pulled_out"]))

	print("Erstarrter Fahrer: Hände hoch, wartet")
	_reset_state()
	body = await _car("frozen")
	c = await _steal(body)
	await frames(30)
	ok(c != null and c.phase == "frozen" and c.driver.state == PedClass.State.THREAT, "erstarrt: Hände hoch (Zustand Bedrohung)")
	ok(cj.active_grab() == null, "er zerrt nicht")
	await until(func() -> bool: return c.phase == "done", 1300)
	ok(_last_result() == "escaped", "er wacht auf, rennt weg und ist entkommen")

	print("Bewaffneter Fahrer: zielt und schießt")
	_reset_state()
	body = await _car("armed")
	c = await _steal(body)
	ok(c != null and c.phase == "armed", "bewaffnet: zieht die Waffe")
	ok(c.driver.gun_prop != null, "die Pistole ist gebaut")
	var shots0: int = cj.counts["shots"]
	var hp2: float = GS.health
	var t_shot := await until(func() -> bool: return cj.counts["shots"] >= shots0 + 3, 700)
	ok(t_shot >= 0 and EV.count("carjack_shot") >= 3, "er schießt (nach %d Bildern, %d Schüsse)" % [t_shot, int(cj.counts["shots"]) - shots0])
	ok(EV.count("weapon_fired") == 0, "ohne weapon_fired, damit die Missionen keine Spielerschüsse zählen")
	ok(cj.active_grab() == null, "und zerrt nicht")
	main.exit_vehicle()
	pl.global_position = pl.global_position + Vector3(0, 0, 60.0)
	await until(func() -> bool: return c.phase == "done", 900)
	ok(c.phase == "done" and _last_result() == "escaped", "weit weg gibt er auf")

	print("Bedrohen vor dem Klau")
	_reset_state()
	body = await _car("frozen")
	var vid2 := int(body.call("vehicle_id"))
	_look_at(body.global_position + Vector3(0, 0.8, 0))
	cj.test_aim = true
	pl.weapon_drawn = true
	var t_hold := await until(func() -> bool: return cj.counts["held_up"] >= 1, 200)
	ok(t_hold >= 0, "kurzer Blick auf das Auto: es hält an (nach %d Bildern)" % t_hold)
	var held_case = cj.cases_in("held")[0] if not cj.cases_in("held").is_empty() else null
	ok(held_case != null and bool(body.get("held")), "Fall unter Waffengewalt, das Auto ist angehalten")
	ok(held_case != null and held_case.driver.state == PedClass.State.THREAT, "der Fahrer steht mit erhobenen Händen draußen")
	ok(tr.held_drivers.has(vid2), "der Verkehr merkt sich den ausgestiegenen Fahrer")
	ok(EV.count("carjack_held") == 1, "Ereignis carjack_held")
	await frames(30)
	pl.focus_target = body
	cj._update_hud()
	ok(cj.hud_ui.hint.visible and cj.hud_ui.hint.text.contains("E"), "Hinweis am Fadenkreuz: E Auto nehmen, ohne Gegenwehr")
	pl.focus_target = null
	var po0: int = cj.counts["pulled_out"]
	var stolen_case = await _steal(body)
	ok(stolen_case == held_case, "dieselbe Person steigt beim Klau nicht neu aus (kein zweiter Fahrer)")
	ok(not tr.held_drivers.has(vid2), "und ist aus der Liste des Verkehrs")
	await frames(60)
	ok(cj.active_grab() == null and cj.counts["pulled_out"] == po0, "keine Gegenwehr: kein Ringkampf (%d herausgezerrt)" % (int(cj.counts["pulled_out"]) - po0))
	ok(held_case.phase == "flee" or held_case.phase == "done", "er rennt weg (%s)" % held_case.phase)
	cj.test_aim = false

	print("Bedrohen: Waffe weg, Wütender greift an")
	_reset_state()
	body = await _car("angry")
	_look_at(body.global_position + Vector3(0, 0.8, 0))
	cj.test_aim = true
	pl.weapon_drawn = true
	await until(func() -> bool: return not cj.cases_in("held").is_empty(), 200)
	var hc = cj.cases_in("held")[0] if not cj.cases_in("held").is_empty() else null
	ok(hc != null, "wütender Fahrer hält die Hände hoch, solange gezielt wird")
	await frames(120)
	ok(hc != null and hc.phase == "held", "und bleibt dabei, solange die Waffe auf ihn zeigt")
	cj.test_aim = false
	pl.weapon_drawn = false
	var t_snap := await until(func() -> bool: return hc.phase == "approach", 400)
	ok(t_snap >= 0, "Waffe weg: er greift an (nach %d Bildern)" % t_snap)
	cj._abort_all()

	print("Bedrohen: Ängstlicher steigt wieder ein")
	_reset_state()
	body = await _car("scared")
	_look_at(body.global_position + Vector3(0, 0.8, 0))
	cj.test_aim = true
	pl.weapon_drawn = true
	await until(func() -> bool: return not cj.cases_in("held").is_empty(), 200)
	hc = cj.cases_in("held")[0] if not cj.cases_in("held").is_empty() else null
	ok(hc != null, "ängstlicher Fahrer wird angehalten")
	cj.test_aim = false
	pl.weapon_drawn = false
	var t_in := await until(func() -> bool: return hc != null and hc.phase == "done", 900)
	ok(t_in >= 0 and not bool(body.get("held")), "Waffe weg: er steigt wieder ein und das Auto fährt weiter (nach %d Bildern)" % t_in)

	print("Bewaffneter lässt sich nicht bedrohen")
	_reset_state()
	body = await _car("armed")
	_look_at(body.global_position + Vector3(0, 0.8, 0))
	cj.test_aim = true
	pl.weapon_drawn = true
	var hu0: int = cj.counts["held_up"]
	await until(func() -> bool: return cj.counts["held_up"] > hu0, 200)
	var ac = cj.cases_in("armed")[0] if not cj.cases_in("armed").is_empty() else null
	ok(ac != null and ac.driver.gun_prop != null, "er steigt aus und zielt zurück")
	cj.test_aim = false
	pl.weapon_drawn = false
	cj._abort_all()

	print("Zeugen am geparkten Auto")
	_reset_state()
	var spot: Vector3 = main.spawn_point + Vector3(0, 0, 3)
	_clear_street()
	var fake := Node3D.new()
	main.add_child(fake)
	fake.global_position = spot
	var att2: float = GS.attention
	var w0: int = cj.counts["witnesses"]
	EV.send("vehicle_entered", {"vehicle": fake, "source": "parked", "first_time": true, "info": {}})
	await frames(5)
	ok(cj.counts["witnesses"] == w0 and cj.cases.is_empty(), "ohne Zeugen (nachts oder leer): nichts passiert")
	ok(is_equal_approx(GS.attention, att2), "und kein Alarm (Aufmerksamkeit bleibt %.0f)" % GS.attention)
	var witness = main.peds.peds[0]
	witness.set_meta("keep_live", true)          # sonst kann der Pool die Figur während der Prüfung freigeben (Signal 11)
	witness.global_position = spot + Vector3(8, 0, 0)
	witness.stand_still(false)
	await frames(3)
	cj.forced_type = "scared"
	EV.send("vehicle_entered", {"vehicle": fake, "source": "parked", "first_time": true, "info": {}})
	await frames(5)
	ok(cj.counts["witnesses"] == w0 + 1 and cj.cases.size() == 1, "ein Zeuge in 8 m Entfernung sieht es")
	var wc = cj.cases[0] if not cj.cases.is_empty() else null
	ok(wc != null and wc.parked and wc.driver == witness, "der Fall gehört dem Zeugen")
	cj._abort_all()
	# zu weit weg
	witness.global_position = spot + Vector3(40, 0, 0)
	await frames(3)
	w0 = cj.counts["witnesses"]
	_clear_street(witness)
	EV.send("vehicle_entered", {"vehicle": fake, "source": "parked", "first_time": true, "info": {}})
	await frames(5)
	ok(cj.counts["witnesses"] == w0, "ein Passant in 40 m sieht nichts")
	# hinter einer Wand? Der Würfel entscheidet den Typ, hier nur: Typen der Zeugen kommen aus dem festen Samen
	var kinds := {}
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = CarjackBalance.WITNESS_SEED
	for k in 40:
		kinds[CarjackTypes.pick(rng2.randf())] = true
	ok(kinds.size() >= 4, "die Würfe der Zeugen (fester Samen) ergeben verschiedene Typen")
	fake.queue_free()

	print("Wütender Zeuge am geparkten Auto zerrt")
	_reset_state()
	_clear_street()
	var pv = main.spawn_vehicle("klein", Color(0.2, 0.3, 0.6), Transform3D(Basis(Vector3.UP, 0.0), main.spawn_point + Vector3(0, 0, -2)))
	witness = main.peds.peds[1]
	witness.set_meta("keep_live", true)          # sonst kann der Pool die Figur während der Prüfung freigeben (Signal 11)
	witness.global_position = pv.global_position + Vector3(7, 0.2, 0)
	witness.stand_still(false)
	await frames(3)
	ok(witness.collision_mask == 1, "wer von einer Bank geholt wird, steht wieder auf dem Boden (nicht darin)")
	cj.forced_type = ""
	# Würfel des Zeugen festlegen: Ein eigener Fall mit Typ wütend, wie ihn `_parked_theft` anlegen würde
	main.enter_vehicle(pv)
	var wcase = load("res://scripts/carjack/carjack_case.gd").new()
	wcase.driver = witness
	wcase.type = "angry"
	wcase.parked = true
	wcase.stolen = true
	wcase.vehicle = pv
	cj.cases.append(wcase)
	cj._begin(wcase)
	var t_wg := await until(func() -> bool: return cj.active_grab() != null, 500)
	ok(t_wg >= 0, "der wütende Zeuge rennt hin und zerrt (nach %d Bildern)" % t_wg)
	cj._abort_all()

	print("Aufgeben und Wegfahren")
	_reset_state()
	body = await _car("angry")
	c = await _steal(body)
	var car2 := main.current_vehicle as Node3D
	ok(c.phase == "approach" and c.react > 0.0, "erst starrt der Wütende dem Dieb nach (%.1f s), dann rennt er los" % c.react)
	# Spieler weit weg beamen: der Fahrer sieht ihn nicht mehr
	car2.global_position += Vector3(0, 0, -60.0)
	var t_give := await until(func() -> bool: return c.phase == "done" or c.phase == "grab", 600)
	ok(c.phase == "done" and _last_result() == "escaped", "ab 20 m Abstand gibt der Fahrer auf (nach %d Bildern)" % t_give)
	ok(cj.active_grab() == null, "es gab keinen Ringkampf")

	print("Rammen")
	_reset_state()
	body = await _car("scared")
	var vid3 := int(body.call("vehicle_id"))
	tr._driver_out(body.veh, true, body.global_transform)
	await frames(2)
	ok(cj.case_of(tr.held_drivers.get(vid3)) == null and cj.cases.size() >= 1, "ein gerammter Fahrer wird vom System geführt (Typ wählt der Samen)")
	cj._abort_all()

	print("Testmenü")
	_reset_state()
	var entries := []
	var add := func(group: String, label: String, action: Callable, _all := false) -> void:
		entries.append({"group": group, "label": label, "run": action})
	EV.send("cheats_collect", {"add": add, "place": func(_t, _p) -> void: pass})
	var ours := entries.filter(func(e): return e["group"] == "Autoraub")
	ok(ours.size() == 5, "fünf Einträge in der Gruppe „Autoraub“ (%d)" % ours.size())
	var has_angry := false
	for e in ours:
		if String(e["label"]) == "Auto mit wütendem Fahrer erzeugen":
			has_angry = true
	ok(has_angry, "„Auto mit wütendem Fahrer erzeugen“ ist dabei")
	var msg: String = String((ours[0]["run"] as Callable).call())
	ok(msg.contains("Fahrer") and not cj.forced_types.is_empty(), "ein Klick stellt ein Auto hin (%s)" % msg)

	print("Schalter")
	_reset_state()
	cj.enabled = false
	body = await _car("angry")
	var hist: int = EV.history.size()
	c = await _steal(body)
	ok(c == null and cj.cases.is_empty(), "ausgeschaltet: der Verkehr behandelt den Fahrer wie früher")
	var driver_event := false
	for h in EV.history:
		if h[0] == &"traffic_driver_out" and not bool((h[1] as Dictionary).get("claimed", false)):
			driver_event = true
	ok(driver_event, "traffic_driver_out kommt unbeansprucht an")
	cj.enabled = true

	print("Dauerlauf: zwölf Autodiebstähle nacheinander, in jeder Lage abgebrochen")
	var kinds_run := ["angry", "scared", "fighter", "frozen", "armed", "angry"]
	var broke := false
	var done_n := 0
	for i in 12:
		_reset_state()
		var tb := await _car(String(kinds_run[i % kinds_run.size()]))
		if tb == null:
			broke = true
			break
		var cc = await _steal(tb)
		if cc == null:
			broke = true
			break
		for k in 20:
			if k % 2 == 0:
				cj.press()
			await frames(6)
		if i % 3 == 0:
			cj._abort_all()
		else:
			if main.current_vehicle != null:
				main.exit_vehicle()
		done_n += 1
	ok(not broke and done_n == 12, "zwölf Durchläufe ohne Abbruch (%d)" % done_n)
	cj._abort_all()
	await frames(5)
	ok(cj.cases.is_empty(), "nach dem Abbrechen ist keine Spur im System")
	var pend := get_nodes_in_group("pedestrians").size()
	ok(pend < 150, "die Zahl der Passanten wächst nicht ins Unermessliche (%d)" % pend)

	print("Leistung")
	_reset_state()
	var t0 := Time.get_ticks_usec()
	for i in 600:
		cj._physics_process(1.0 / 60.0)
	var per := float(Time.get_ticks_usec() - t0) / 600.0
	ok(per < 150.0, "Leerlauf (kein Fall): %.1f µs je Bild, unter 150 µs" % per)

	main.queue_free()
	await process_frame

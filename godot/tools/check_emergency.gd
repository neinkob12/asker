extends SceneTree
## Prüft die Einsatzwagen aus Sicht des Spielers (Auftrag 56, Strang „verfolgung“): Sirenen in einem Takt und höchstens drei zugleich,
## Streifen-, Rettungs- und Löschwagen klauen (Aufbau, Schrift, Blaulicht und Sirene bleiben und lassen sich schalten, die Besatzung in
## Uniform steigt aus, Beamte schießen statt zu fliehen, die Fahndung steigt), leere Wagen, Bedrohen, Mannschaftswagen mit Linie,
## wieder einsteigen und hinterherfahren, stehen gelassene Autos als Hindernis, Sterne unter der Uhr bei mehreren Auflösungen.
##   godot --headless --path godot --script tools/check_emergency.gd      (Teile: -- --only=siren,steal,team,detour,resume,hud)

var failures := 0
var checks := 0
var main: Node
var tr: Node
var w: Node
var gs: Node
var ctl: Node
var WB
var TB
var only := ""


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func part(n: String) -> bool:
	return only == "" or n in only.split(",")


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func lapse(n: int, extra := 10) -> void:
	for i in n:
		for k in extra:
			tr.sim.step(1.0 / 25.0)
		tr.call("_handle_events")
		tr.call("_sync_bodies")
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	gs = root.get_node("GameState")
	ctl = root.get_node("Controls")
	WB = load("res://scripts/wanted/wanted_balance.gd")
	TB = load("res://scripts/life/traffic/traffic_balance.gd")
	gs.save_path = "user://check_emergency_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--only="):
			only = String(a).substr(7)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,crime,wanted,carjack,cheats,obstacles", "nocustomers": "1", "hour": "12", "new": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	tr = main.systems.get("traffic")
	w = main.systems.get("wanted")
	await frames(30)
	if part("siren"):
		await _sirens()
	if part("steal"):
		await _steal()
	if part("team"):
		await _team()
	if part("detour"):
		await _detour()
	if part("resume"):
		await _resume()
	if part("hud"):
		await _hud()
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func calm() -> void:
	if main.current_vehicle != null:
		main.exit_vehicle()
	w._reset()
	main.patrol.reset()
	main.patrol.dismiss_reinforcements()
	for o in main.patrol.get_children():
		if o.is_in_group("officers") and not main.patrol.officers.has(o) and o.visible:
			main.patrol.reserve.give(o)
	for v in tr.emergency_vehicles():
		tr.sim.remove_vehicle(v, "test")
	tr.call("_handle_events")
	gs.set_attention(0.0)
	gs.health = 100.0
	gs.down = false
	await frames(5)


## Ein Einsatzwagen auf der Straße, möglichst nah am Spieler.
func em_car(kind: String, near := Vector3.INF) -> Object:
	var at: Vector3 = main.player_pos() if near == Vector3.INF else near
	for r in [12.0, 25.0, 40.0, 60.0]:
		for k in 8:
			var a := TAU * k / 8.0
			var v = tr.sim.spawn_at(kind, Vector2(at.x + cos(a) * r, at.z + sin(a) * r), Vector2.ZERO, 0.0)
			if v != null:
				tr.call("_sync_bodies")
				tr.call("_ensure_body", v)
				return v
	return null


# ====================================================================================================== Sirenen

func _sirens() -> void:
	print("== Sirenen")
	await calm()
	var cars: Array = []
	for i in 6:
		var v = em_car("police", main.player_pos() + Vector3(i * 9.0 - 25.0, 0.0, i * 5.0))
		if v != null:
			cars.append(v)
	ok(cars.size() >= 5, "%d Streifenwagen mit Blaulicht auf der Straße" % cars.size())
	var s = tr.sirens
	var most := 0
	var spread := 0.0
	var levels: Array = []
	for i in 150:
		for v in cars:
			v.speed = 6.0
		await process_frame
		most = maxi(most, s.audible().size())
		if s._running:
			var p0: float = s.voices[0]["player"].get_playback_position()
			for q in s.voices:
				var d := absf(float(q["player"].get_playback_position()) - p0)
				spread = maxf(spread, minf(d, load("res://scripts/life/traffic/traffic_emergency.gd").SIREN_SECONDS - d))
	ok(most >= 2 and most <= 3, "%d Wagen, aber nie mehr als drei Sirenen zugleich (%d)" % [cars.size(), most])
	ok(spread < 0.03, "alle Stimmen laufen im selben Takt (größter Versatz %.0f ms)" % (spread * 1000.0))
	for q in s.voices:
		if float(q["gain"]) > 0.5:
			levels.append(snappedf(q["player"].volume_db, 0.1))
	levels.sort()
	ok(levels.size() >= 2 and float(levels[-1]) - float(levels[0]) >= 6.0, "die nächste ist die lauteste, die anderen leiser (%s dB)" % [levels])
	# nur die nächsten
	var cam := root.get_viewport().get_camera_3d().global_position
	var dist := {}
	for v in cars:
		dist[v.id] = Vector2(cam.x, cam.z).distance_to(v.pos)
	var heard: Array = s.audible()
	var worst := 0.0
	var best_silent := INF
	for id in dist:
		if id in heard:
			worst = maxf(worst, dist[id])
		else:
			best_silent = minf(best_silent, dist[id])
	ok(worst <= best_silent + s.HOLD_BONUS + 1.0, "zu hören sind die nächsten (weitester %.0f m, nächster stummer %.0f m)" % [worst, best_silent])
	# Am Einsatzort: nur noch Blaulicht
	for v in cars:
		tr.sim.arrive(v)
	for i in 420:
		await process_frame
		if s.audible().is_empty() and i > 30:
			break
	var lit := 0
	for v in cars:
		if v.siren and v.node != null and v.node._emergency.light_active():
			lit += 1
	ok(s.audible().is_empty() and lit >= 5, "am Einsatzort verstummen sie, das Blaulicht läuft weiter (%d Wagen blinken)" % lit)
	var phases := {}
	for v in cars:
		if v.node != null:
			phases[snappedf(v.node._emergency._t, 0.01)] = true
	print("   Blitz-Versatz: %d verschiedene Phasen" % phases.size())
	# Steht einer im Verkehr: kurze Töne statt Dauerton
	await calm()
	var one = em_car("police")
	var on := 0
	var total := 0
	for i in 700:
		one.speed = 0.0
		one.wait = 0.0
		await process_frame
		if i > 180:
			total += 1
			if s.audible().has(one.id):
				on += 1
	print("   im Stand klingt sie %.0f %% der Zeit" % (100.0 * on / maxf(total, 1.0)))
	ok(on < total * 0.75, "im Stand nur kurze Töne statt Dauerton")
	await calm()


# ====================================================================================================== Klauen

func _steal() -> void:
	for kind in ["police", "ambulance", "fire"]:
		print("== Klauen: ", kind)
		await calm()
		var v = em_car(kind)
		ok(v != null, "%s steht auf der Straße" % kind)
		if v == null:
			continue
		var crew: int = v.crew
		var model: String = v.model
		var body: Node3D = v.node
		main.player.global_position = body.global_transform * Vector3(-(v.hw + 1.2), 0.3, 0.0)
		await frames(3)
		var before := {}
		for p in get_nodes_in_group("pedestrians"):
			before[p] = true
		main._on_request_enter(body)
		await frames(2)
		var car: Node3D = main.current_vehicle
		ok(car != null and car.model_name == model, "der Spieler sitzt im selben Modell (%s)" % model)
		ok(car.paint_color.is_equal_approx(TB.EM_PAINT[kind]), "derselbe Lack")
		var u: Dictionary = tr.stolen.unit_of(car)
		ok(not u.is_empty() and is_instance_valid(u["em"]) and u["em"]._lamps_a.size() >= 1 and u["em"].is_visible_in_tree(), "Lichtbalken sitzt auf dem geklauten Wagen")
		var text := ""
		for c in u["em"].get_children():
			if c is Label3D:
				text = c.text
		ok(text == {"police": "POLIZEI", "ambulance": "RETTUNG", "fire": "FEUERWEHR"}[kind], "Aufschrift bleibt (%s)" % text)
		# Besatzung
		var fresh: Array = []
		for p in get_nodes_in_group("pedestrians"):
			if not before.has(p) and p.visible and p.global_position.distance_to(car.global_position) < 9.0:
				fresh.append(p)
		var uniform := 0
		var civil := 0
		for p in fresh:
			if (kind == "police" and p.role == "officer") or (kind != "police" and p.has_meta("crew")):
				uniform += 1
			else:
				civil += 1
		ok(uniform >= mini(crew, 2) and civil == 0, "%d in Dienstkleidung steigen aus, kein Zivilist (%d)" % [uniform, civil])
		if kind == "police":
			ok(w.level >= 3, "die Fahndung steigt auf Stufe %d" % w.level)
			ok(main.patrol.chasing and main.patrol.is_hostile(), "die Streife jagt und ist bewaffnet")
			ok(main.patrol._reinforce_at >= 0.0 or main.patrol.reinforcements.size() > uniform, "sie rufen Verstärkung")
			var shots0: int = main.patrol.shots_fired
			var scared := 0
			var aimed := 0
			for i in 300:
				await physics_frame
				gs.health = 100.0
				for p in fresh:
					if is_instance_valid(p):
						if p.state in [p.State.FLEE, p.State.THREAT]:
							scared += 1
						if p.state == p.State.AIM:
							aimed += 1
			ok(scared == 0 and aimed > 30, "kein Beamter flieht oder hebt die Hände (%d), sie zielen (%d Bilder)" % [scared, aimed])
			ok(main.patrol.shots_fired > shots0, "sie schießen (%d Schüsse in 5 s)" % (main.patrol.shots_fired - shots0))
		else:
			ok(w.heat > 30.0, "der Fahndungswert steigt (%.0f)" % w.heat)
			var fights := 0
			for p in fresh:
				if p.state == p.State.FIGHT:
					fights += 1
			print("   %d gehen auf den Dieb los" % fights)
		# Blaulicht und Sirene
		var veh = u["veh"]
		veh.siren = false
		veh.horn = false
		gs.health = 1.0e6                    # Auftrag 56: die Besatzung schießt weiter; niedergeschossen gäbe es keinen Fahrer mehr zu prüfen
		await frames(3)
		ok(tr.sim.player_siren.is_empty() and "aus" in tr.stolen.hud_text(), "Blaulicht aus, die Anzeige sagt es (%s)" % tr.stolen.hud_text())
		_press("blue_light")
		await frames(12)
		ok(veh.siren and not veh.horn and u["em"].light_active() and not tr.sim.player_siren.is_empty(), "L: Blaulicht an, der Verkehr macht Platz")
		_press("siren_horn")
		# Im Stand heult sie nur in kurzen Stößen, und deren Takt läuft in echter Zeit (Klang), nicht in Bildern: ohne Bild rechnet das
		# Spiel schneller, vier Spielsekunden lagen manchmal ganz in der Pause
		var till := Time.get_ticks_msec() + 15000
		await frames(6)
		while Time.get_ticks_msec() < till and not (veh.horn and tr.sirens.audible().has(veh.id)):
			await frames(6)
		ok(veh.horn and tr.sirens.audible().has(veh.id), "K: Sirene an und zu hören")
		_press("blue_light")
		await frames(12)
		ok(not veh.siren and not veh.horn, "L: beides aus (am Steuer %s, am Boden %s)" % [main.current_vehicle, gs.down])
		main.exit_vehicle()
		await frames(5)
		ok(is_instance_valid(u["em"]) and not tr.stolen.unit_of(car).is_empty() and tr.stolen.hud_text() == "", "nach dem Aussteigen bleibt es ein Einsatzwagen, die Anzeige ist weg")
		main._on_request_enter(car)
		await frames(3)
		ok(main.current_vehicle == car and tr.stolen.units.filter(func(x): return x["vehicle"] == car).size() == 1, "wieder einsteigen: derselbe Wagen, ein Aufbau")
		gs.health = 100.0
		main.exit_vehicle()
		car.queue_free()
		await frames(3)
	print("== Leerer Streifenwagen")
	await calm()
	var e = em_car("police")
	e.crew = 0
	tr.sim.arrive(e)
	var had: int = main.patrol.reinforcements.size()
	main.player.global_position = e.node.global_transform * Vector3(-(e.hw + 1.2), 0.3, 0.0)
	main._on_request_enter(e.node)
	await frames(3)
	ok(main.patrol.reinforcements.size() == had and not tr.stolen.current().is_empty(), "leer: niemand steigt aus, es bleibt ein Streifenwagen")
	var left: Node3D = main.current_vehicle
	main.exit_vehicle()
	await frames(20)
	var found := false
	for o in tr.sim.obstacles:
		if (o["pos"] as Vector2).distance_to(Vector2(left.global_position.x, left.global_position.z)) < 3.0 and float(o["hl"]) > 1.0:
			found = true
	if not found:
		print("   Auto bei ", left.global_position, " Spieler ", main.player_pos(), " Hindernisse ", tr.sim.obstacles.filter(func(x): return x["hl"] > 1.0))
	ok(found, "das stehen gelassene Auto ist für den Verkehr ein Hindernis")
	left.queue_free()
	print("== Bedrohen und Rammen")
	await calm()
	var t = em_car("police")
	main.player.global_position = t.node.global_transform * Vector3(-6.0, 0.3, 0.0)
	await frames(3)
	var held_case = main.systems["carjack"].hold_up(t.node)
	await frames(20)
	ok(held_case == null and main.patrol.reinforcements.size() >= 2 and main.patrol.is_hostile(), "eine Waffe auf den Streifenwagen: Beamte springen heraus und wehren sich (%d)" % main.patrol.reinforcements.size())
	ok(t.crew == 0 and tr.sim.vehicles.has(t), "der Wagen steht leer da")
	await calm()


func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	var r := InputEventAction.new()
	r.action = action
	r.pressed = false
	Input.parse_input_event(r)


# ====================================================================================================== Mannschaftswagen

func _drive_in(u: Dictionary, limit := 2500) -> void:
	var g := 0
	while String(u["state"]) == "going" and g < limit:
		await lapse(1, 10)
		g += 1
		gs.health = 100.0
		if w.level > 0 and w.heat < float(WB.STAR_AT[w.level - 1]) + 5.0:
			w.set_heat(w.heat + 8.0)              # der Zeitraffer gilt nur für den Verkehr, die Fahndung soll dabei nicht einschlafen
	var v = u["veh"]
	print("   Fahrt: %d Bilder, Zustand %s, noch im Verkehr %s, angekommen %s, Ziel in %.0f m, steht %.0f s, Halt %.0f" % [g, u["state"], tr.sim.vehicles.has(v), v.arrived, Vector2(u["target"].x, u["target"].z).distance_to(v.pos), v.still, v.target_rs - v.rs])


func _team() -> void:
	print("== Mannschaftswagen")
	await calm()
	var CM = load("res://scripts/car_models.gd")
	ok(CM.NAMES.has("mannschaftswagen") and CM.SPECS.has("mannschaftswagen"), "in CarModels eingetragen")
	var box: AABB = CM.merged("mannschaftswagen").get_aabb()
	var lim: AABB = CM.merged("limousine").get_aabb()
	ok(box.size.y > lim.size.y * 1.5 and box.size.z > lim.size.z * 1.2, "höher und länger als der Streifenwagen (%.2f x %.2f gegen %.2f x %.2f m)" % [box.size.z, box.size.y, lim.size.z, lim.size.y])
	ok(int(WB.TEAMS_BY_LEVEL[3]) == 0 and int(WB.TEAMS_BY_LEVEL[4]) >= 1, "kommt erst ab Stufe 4 (%s)" % [WB.TEAMS_BY_LEVEL])
	w.set_level(4)
	main.patrol.enabled = true
	var u: Dictionary = {}
	for i in 12:
		u = w.dispatch_patrol_car(main.player_pos() + Vector3(18.0, 0.0, 8.0))
		if not u.is_empty():
			break
		await lapse(5, 20)
	ok(not u.is_empty() and bool(u["team"]) and u["veh"].model == "mannschaftswagen", "Stufe 4: der erste Wagen ist ein Mannschaftswagen")
	if u.is_empty():
		return
	var v = u["veh"]
	await _drive_in(u)
	ok(String(u["state"]) == "arrived", "er kommt an (%.0f m vom Spieler)" % Vector2(main.player_pos().x, main.player_pos().z).distance_to(v.pos))
	var opened := false
	var times: Array = []
	var last := 0
	for i in 560:
		await physics_frame
		gs.health = 100.0
		if w.level < 4:
			w.set_level(4)
		opened = opened or (v.door_open and v.node != null and v.node._emergency._door_t > 0.5)
		if u["officers"].size() > last:
			last = u["officers"].size()
			times.append(i)
	ok(opened, "die Schiebetür geht auf")
	ok(last >= 4 and last <= 6, "%d Leute steigen aus" % last)
	var stag := true
	for i in range(1, times.size()):
		if times[i] - times[i - 1] < 15:
			stag = false
	ok(stag, "einer nach dem anderen (Bilder %s)" % [times])
	var kit := 0
	var shields := 0
	var gaps: Array = []
	for o in u["officers"]:
		if o.has_meta("team") and o.skeleton.find_children("*", "BoneAttachment3D", true, false).size() >= 3:
			kit += 1
		if o.has_meta("shield"):
			shields += 1
		if o.has_meta("line"):
			gaps.append(snappedf(Vector2(o.global_position.x - o.get_meta("line").x, o.global_position.z - o.get_meta("line").z).length(), 0.1))
	ok(kit == last and shields >= 2, "alle mit Helm und Weste, %d mit Schild" % shields)
	print("   Wagen %s Richtung %s, Ziel der Linie %s, Spieler %s" % [v.pos, v.dir, u.get("line_to"), main.player_pos()])
	for o in u["officers"]:
		if o.has_meta("line"):
			print("     Beamter %s, Platz %s, Zustand %s, Tempo %.1f, im Bild %s" % [o.global_position, o.get_meta("line"), o.state, Vector2(o.velocity.x, o.velocity.z).length(), o.is_physics_processing()])
	var held := 0
	for g in gaps:
		if g < 1.5:
			held += 1
	ok(held >= last - 1, "sie stehen in einer Linie (Abstand zum Platz %s m)" % [gaps])
	ok(main.patrol.all_cops().size() <= WB.TEAM_LIMIT, "nie mehr als %d Beamte (%d)" % [WB.TEAM_LIMIT, main.patrol.all_cops().size()])
	# klauen
	main.player.global_position = v.node.global_transform * Vector3(-(v.hw + 1.2), 0.3, 0.0)
	main._on_request_enter(v.node)
	await frames(5)
	ok(main.current_vehicle != null and main.current_vehicle.model_name == "mannschaftswagen" and not tr.stolen.current().is_empty(), "auch der Mannschaftswagen lässt sich klauen und fahren")
	var car: Node3D = main.current_vehicle
	var from := car.global_position
	car.test_input = Vector2(1.0, 0.0)
	await frames(150)
	print("   fährt %.1f m in 2,5 s, Höhe %.2f" % [from.distance_to(car.global_position), car.global_position.y])
	if from.distance_to(car.global_position) < 4.0 and car._had_hit_contact:
		# Er steht manchmal mit der Ecke vor einem Pfosten: dann rückwärts, wie man es auch täte. (An der Bordsteinkante darf er nicht
		# hängen, das misst `check_physics_plus`.)
		from = car.global_position
		car.test_input = Vector2(-1.0, 0.0)
		await frames(210)
		print("   vorn steht etwas, rückwärts %.1f m in 3,5 s" % from.distance_to(car.global_position))
		if from.distance_to(car.global_position) < 4.0:
			# zwischen zwei Fahrradbügeln: zur Fahrbahn hin herauslenken
			from = car.global_position
			car.test_input = Vector2(0.6, 1.0)
			await frames(210)
			print("   nach links heraus %.1f m in 3,5 s" % from.distance_to(car.global_position))
	ok(from.distance_to(car.global_position) > 4.0, "er fährt")
	main.exit_vehicle()
	car.queue_free()
	await calm()


# ====================================================================================================== wieder einsteigen

## Steht ein Einsatzwagen im Stau, sucht er einen anderen Weg. Der muss am selben Einsatzort enden (früher am Kartenrand) und darf kein Kilometer
## Umweg sein.
func _detour() -> void:
	print("== Anderer Weg im Stau")
	await calm()
	var changed := 0
	var off := 0.0
	var longest := 0.0
	for at in [Vector2(0, 31), Vector2(60, 150), Vector2(-150, 60), Vector2(66, 84), Vector2(-45, 95), Vector2(150, 30), Vector2(-60, -20)]:
		for k in 4:
			var v = tr.sim.spawn_emergency("police", at)
			if v == null:
				await lapse(10, 20)
				continue
			await lapse(4 + k * 5, 10)
			if tr.sim.vehicles.has(v) and not v.arrived and v.turn_t < 0.0 and v.target_rs > v.rs + 60.0:
				var old: Vector2 = tr.sim.pursuit.target_pos(v)
				var rest: float = v.target_rs - v.rs
				var way: Array = v.route.duplicate()
				tr.sim.pursuit._other_way(v)
				if v.turn_t < 0.0 and v.route != way:
					changed += 1
					off = maxf(off, tr.sim.pursuit.target_pos(v).distance_to(old) if v.target_rs >= 0.0 else INF)
					longest = maxf(longest, v.target_rs - v.rs - rest)
			if tr.sim.vehicles.has(v):
				tr.sim.remove_vehicle(v, "test")
	ok(changed >= 3, "neue Wege gefunden (%d)" % changed)
	ok(off < 1.0, "der neue Weg führt zum selben Einsatzort (%.1f m daneben)" % off)
	ok(longest < TB.EM_DETOUR + 1.0, "und nicht weit herum (höchstens %.0f m länger)" % longest)


func _resume() -> void:
	print("== Wieder einsteigen und hinterher")
	await calm()
	w.set_level(2)
	var home: Vector3 = main.player_pos()
	var u: Dictionary = {}
	for i in 12:
		u = w.dispatch_patrol_car(home + Vector3(20.0, 0.0, 8.0))
		if not u.is_empty():
			break
		await lapse(5, 20)
	ok(not u.is_empty(), "ein Streifenwagen fährt los")
	if u.is_empty():
		return
	var v = u["veh"]
	await _drive_in(u)
	main.player.global_position += Vector3(-60.0, 0.5, 0.0)      # sonst nehmen sie ihn gleich fest
	for i in 200:
		await physics_frame
	var out: int = u["officers"].size()
	ok(out == WB.OFFICERS_PER_CAR and v.crew == 0, "alle %d sind ausgestiegen, der Wagen ist leer" % out)
	# der Gesuchte ist weit weg
	var far: Vector2 = v.pos
	var goal := far + Vector2(0.0, 150.0)
	for i in tr.net.probes_in(far, 120.0, 170.0):
		if not tr.net.is_arc[tr.net.probe_lane[i]]:
			goal = tr.net.pos_at(tr.net.probe_lane[i], tr.net.probe_s[i])
			break
	main.patrol.set("chasing", false)
	gs.set_attention(0.0)
	main.player.global_position = Vector3(goal.x, 0.6, goal.y)
	w.last_known = Vector3(goal.x, 0.0, goal.y)
	main.patrol.arrest_pending = true            # keine Festnahme: Ein zweiter Wagen ist auch unterwegs, danach führen alle heim
	var states := {}
	var g := 0
	while g < 1500 and int(w.stats.get("resumed", 0)) == 0:
		await physics_frame
		gs.health = 100.0
		if w.heat < WB.STAR_AT[1] + 6.0:
			w.set_heat(WB.STAR_AT[1] + 10.0)
		w.last_known = Vector3(goal.x, 0.0, goal.y)
		states[String(u["state"])] = true
		g += 1
	ok(int(w.stats.get("resumed", 0)) == 1 and v.crew >= 1, "sie steigen ein und fahren hinterher (%d wieder drin, nach %.0f s, Zustände %s)" % [v.crew, g / 60.0, states.keys()])
	ok(g < 900, "niemand hält das Einsteigen auf (%.0f s)" % (g / 60.0))
	await _drive_in(u, 1500)
	# Steckt er im Stau, steigen sie dort aus und laufen den Rest, höchstens `EM_FOOT_LAST` weit
	var near: float = TB.EM_FOOT_LAST if v.on_foot else 70.0
	ok(String(u["state"]) == "arrived" and v.pos.distance_to(goal) < near, "der Wagen kommt am neuen Ort an (%.0f m davor%s)" % [v.pos.distance_to(goal), ", zu Fuß weiter" if v.on_foot else ""])
	# leer stehen gelassen
	for o in (u["officers"] as Array).duplicate():
		if is_instance_valid(o):
			main.patrol.reserve.give(o)
	u["exits"] = []
	v.crew = 0
	w._release_unit(u)
	ok(String(u["state"]) == "empty" and tr.sim.vehicles.has(v), "ohne Beamte fährt er nicht von allein los, er bleibt stehen")
	main.patrol.arrest_pending = false
	await calm()


# ====================================================================================================== Anzeige

func _hud() -> void:
	print("== Sterne oben rechts")                     # Auftrag 56 (hud): Uhr unten links, Hinweise oben links, Geld rückt unter die Sterne
	await calm()
	w.set_level(3)
	main.hud.show_tip("Halte Umschalt zum Rennen. Die Karte unten links zeigt, wohin es geht.", 1, 5)
	main.hud.refresh()
	main.hud.show_all = true
	for sz in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440), Vector2i(1280, 960)]:
		root.size = sz
		for i in 40:
			await process_frame
		var stars: Rect2 = w.hud.panel_rect()
		var view: Vector2 = main.hud.get_viewport().get_visible_rect().size
		var hit := ""
		var areas: Dictionary = main.hud.areas()
		for k in areas:
			if (areas[k] as Rect2).intersects(stars):
				hit += " %s %s" % [k, areas[k]]
		ok(hit == "" and stars.end.x <= view.x and stars.position.x > view.x * 0.5 and stars.position.y >= 0.0,
				"%d x %d: Sterne frei (%s von %s)%s" % [sz.x, sz.y, stars, view, hit])
	main.hud.show_all = false
	main.hud.hide_tip()
	await calm()

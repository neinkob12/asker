extends SceneTree
## Prüft Polizei und Fahrgast (Auftrag 63): Sitzt der Spieler im Bus oder in der Bahn, blockiert die Streife das Fahrzeug nicht mehr.
## Weiß sie, wo er ist, hält der Wagen, zwei Beamte steigen ein und holen ihn heraus (oder er flieht durch eine andere Tür); weiß sie es
## nicht, macht sie den Weg frei und sucht draußen.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_police_bus.gd [-- --nur=unwissend,imweg,sperre,bus,flucht,bahn,bahnflucht,allein --stufe=3]

var failures := 0
var checks := 0
var main: Node
var tr: Node
var w: Node
var ride: Node
var gs: Node
var player: Node
var arrests := 0
var level := 2


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func _arg(n: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + n + "="):
			return a.get_slice("=", 1)
	return fallback


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	gs = root.get_node("GameState")
	gs.save_path = "user://check_police_bus.json"
	gs.autosave_enabled = false
	gs.delete_save()
	level = int(_arg("stufe", "3"))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,tram,transit,crime,wanted", "nocustomers": "1", "hour": "13", "new": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	tr = main.systems.get("traffic")
	w = main.systems.get("wanted")
	ride = main.systems.get("transit")
	player = main.player
	gs.arrested.connect(func(_g, _m) -> void: arrests += 1)
	ok(main.game_ready and ride != null and w != null, "Spiel bereit")
	main.day_night.running = false
	var tram = main.systems.get("tram")
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	await frames(30)
	var only := _arg("nur")
	for p in ["unwissend", "imweg", "sperre", "bus", "flucht", "bahn", "bahnflucht", "allein"]:
		if only == "" or p in only.split(","):
			print("== " + p)
			await call("_" + p)
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	gs.delete_save()
	quit(1 if failures > 0 else 0)


func fresh() -> void:
	for i in 900:                              # eine laufende Festnahme erst zu Ende spielen
		if not main.busy_scene:
			break
		await physics_frame
	if ride.vehicle != null:
		ride.leave(false)
	w._reset()
	main.patrol.reset()
	main.patrol.dismiss_reinforcements()
	for v in tr.sim.vehicles.duplicate():
		tr.sim.remove_vehicle(v, "test")
	tr.call("_handle_events")
	gs.set_attention(0.0)
	gs.health = 100.0
	arrests = 0
	await frames(5)


## Bus kurz hinter seiner ersten Haltestelle, der Spieler steht im Gang.
func bus_ride(bi := 0) -> Object:
	var sim = tr.sim
	sim.enabled_density = 0.0
	sim.viewer = Vector2(1.0e5, 1.0e5)
	var bus = null
	for n in 900:
		sim.viewer = Vector2(1.0e5, 1.0e5)
		sim._spawn_bus(bi, 0.0)
		for v in sim.vehicles:
			if v.kind == "bus":
				bus = v
		if bus != null:
			break
		await physics_frame                        # Einfahrt gerade belegt
	if bus == null:
		return null
	bus.rs = float(bus.stops[0]) - bus.hl + 4.0
	bus.next_stop = 1
	sim.lane_veh[bus.lane].erase(bus)
	sim._locate(bus)
	sim.lane_veh[bus.lane].append(bus)
	sim._pose(bus)
	bus.prev_pos = bus.pos
	bus.prev_dir = bus.dir
	player.global_position = Vector3(bus.pos.x, 0.5, bus.pos.y)
	for i in 60:
		await physics_frame
		if bus.node != null and bus.node.transit != null:
			break
	await frames(3)
	aboard(bus.node.transit, 6.9)
	await frames(2)
	return bus


func aboard(v: Node, z: float) -> void:
	var lp := Vector3(0.0, float(v.lay["floor"]), z)
	player.global_position = v.to_world(lp, v.phys)
	ride._enter(v, lp)


## Sucht auf Straße und Gehweg: `n` Beamte auf der Fahrbahn vor dem Bus.
func cops_ahead(bus: Object, n: int, ahead := 22.0) -> void:
	main.patrol.enabled = true
	for k in n:
		var p = tr.sim.net.pos_at(bus.lane, minf(bus.s + ahead + k * 2.0, tr.sim.net.length[bus.lane]))
		main.patrol.add_officer_at(Vector3(p.x, 0.1, p.y) + Vector3(0.8 * (k - 1), 0, 0))


## Fährt `sec` Sekunden und hält die Lage fest: längster Stillstand auf der Strecke, Zustände des Einsatzes, Festnahmen.
func drive(bus: Object, sec: float, hot: bool, until := Callable()) -> Dictionary:
	var rs = w.ride_stop
	var r := {"still": 0.0, "idle": 0.0, "t": 0.0, "phases": [], "in_way": 0.0, "wall": 0}
	var still := 0.0
	var last := ""
	for i in int(sec * 60.0):
		await physics_frame
		gs.health = 100.0
		if hot and arrests == 0:
			if gs.attention < 100.0:
				gs.set_attention(100.0)
			main.patrol.hostile_left = 10.0
		if w.level < level and arrests == 0:
			w.set_level(level)
		r["t"] = i / 60.0
		var stands: bool = ride.vehicle != null and ride.vehicle.speed < 0.1 and (bus.state != "dwell" or (bus.get("extra_stop") == true and rs.phase in ["", "off"]))
		still = still + 1.0 / 60.0 if stands else 0.0
		r["still"] = maxf(r["still"], still)
		if rs.phase != last:
			last = rs.phase
			r["phases"].append("%.1f %s" % [i / 60.0, last if last != "" else "-"])
		if until.is_valid() and until.call():
			break
	print("    %.0f s, längster Stillstand ohne Handlung %.1f s, Ablauf %s, Festnahmen %d, %s" % [r["t"], r["still"], r["phases"], arrests, rs.stats])
	return r


## Sie wissen nicht, dass er im Bus sitzt: Der Bus fährt, sie suchen draußen.
func _unwissend() -> void:
	for bi in 2:
		await fresh()
		var bus = await bus_ride(bi)
		ok(bus != null, "Bus der Linie %s fährt mit dem Spieler" % (bus.line_id if bus != null else "?"))
		w.set_level(level)
		w.last_known = main.player_pos()
		cops_ahead(bus, 3)
		var from: Vector2 = bus.pos
		var caught: int = w.ride_stop.stats["caught"]
		var r := await drive(bus, 60.0, bi == 1)
		ok(float(r["still"]) < 20.0, "nie länger als 20 s Stillstand (%.1f s)" % r["still"])
		ok(arrests == w.ride_stop.stats["caught"] - caught, "keine Festnahme durch die Wagenwand (%d, davon %d aus dem Bus geholt)" % [arrests, w.ride_stop.stats["caught"] - caught])
		ok(bus.pos.distance_to(from) > 60.0 or w.ride_stop.stats["peeked"] > 0, "der Bus kommt weg (%.0f m) oder ein Beamter hat ihn erkannt" % bus.pos.distance_to(from))


## Ein Einsatzwagen steht direkt vor dem Bus: Als Streife fährt er weg, an einer Sperre schauen die Beamten in den Bus.
func _imweg() -> void:
	for role in ["patrol", "block"]:
		await fresh()
		var bus = await bus_ride()
		w.set_level(level)
		w.last_known = main.player_pos() + Vector3(90.0, 0.0, 0.0)
		main.patrol.enabled = true
		var p: Vector2 = tr.sim.net.pos_at(bus.lane, minf(bus.s + 24.0, tr.sim.net.length[bus.lane] - 1.0))
		var v = tr.sim.spawn_at("police", p, Vector2.ZERO, 0.0)
		ok(v != null, "Einsatzwagen (%s) steht vor dem Bus" % role)
		if v == null:
			continue
		tr.sim.arrive(v)
		if role == "block":
			tr.emergency_block(v)
		var u := {"role": role, "team": false, "veh": v, "state": "arrived", "arr_t": w._clock, "t0": w._clock, "target": w.last_known, "officers": [], "low_since": -1.0}
		w.units.append(u)
		w._unload_officers(u, v)
		var from: Vector2 = bus.pos
		var r := await drive(bus, 60.0, false, func() -> bool: return arrests > 0 or bus.pos.distance_to(from) > 60.0)
		ok(float(r["still"]) < 20.0, "nie länger als 20 s Stillstand (%.1f s)" % r["still"])
		ok(arrests > 0 or bus.pos.distance_to(from) > 60.0, "es geht weiter: %s" % ("Festnahme" if arrests > 0 else "der Bus fährt vorbei"))


## Eine Straßensperre steht auf der Strecke des Busses.
func _sperre() -> void:
	await fresh()
	var bus = await bus_ride()
	w.set_level(level)
	w.last_known = main.player_pos()
	main.patrol.enabled = true
	var u: Dictionary = {}
	for i in 12:
		var p = tr.sim.net.pos_at(bus.route[mini(bus.ri + 1, bus.route.size() - 1)], 8.0)
		u = w.dispatch_patrol_car(Vector3(p.x, 0.0, p.y))
		if not u.is_empty():
			break
		await frames(20)
	ok(not u.is_empty(), "Streifenwagen fährt auf die Strecke")
	if _arg("sperre") != "":
		u["role"] = "block"
	var r := await drive(bus, 90.0, false, func() -> bool: return arrests > 0)
	ok(float(r["still"]) < 20.0, "nie länger als 20 s Stillstand (%.1f s), Wagen %s" % [r["still"], w.units.map(func(x) -> String: return "%s %s %.0f m" % [x["role"], x["state"], x["veh"].pos.distance_to(bus.pos)])])


## Sie wissen es: anhalten, einsteigen, herausholen.
func _bus() -> void:
	for sit in [false, true]:
		await fresh()
		var before: Dictionary = w.ride_stop.stats.duplicate()
		var bus = await bus_ride()
		w.set_level(level)
		cops_ahead(bus, 4, 30.0)
		if sit:
			ride.sit_down(6)
		w.ride_stop._learn("Prüfung")
		var r := await drive(bus, 80.0, true, func() -> bool: return arrests > 0)
		var s: Dictionary = w.ride_stop.stats
		ok(s["stops"] > before["stops"], "der Bus hält für die Polizei")
		ok(s["boarded"] - before["boarded"] >= 1, "%d Beamte steigen ein" % (s["boarded"] - before["boarded"]))
		ok(arrests == 1 and s["caught"] > before["caught"], "sie führen ihn hinaus%s, eine Festnahme (%d)" % [" (er saß)" if sit else "", arrests])
		ok(float(r["still"]) < 20.0, "Stillstand ohne Handlung %.1f s" % r["still"])
		ok(ride.vehicle == null, "er steht draußen")
		ok(await _until(func() -> bool: return bus.state == "drive" and bus.speed > 0.5, 30.0), "der Bus fährt danach weiter")
		await fresh()
		_cops_whole()
		ok(arrests == 0 and not main.busy_scene and player.input_enabled, "der Spieler ist wieder frei beweglich")


func _cops_whole() -> void:
	var bad := 0
	for o in main.patrol.all_cops():
		if o.visible and (not o.is_physics_processing() or not o.is_in_group("pedestrians") or o.has_meta("keep_live")):
			bad += 1
	ok(bad == 0, "alle Beamten sind wieder normale Figuren (%d nicht)" % bad)


## Er flieht durch die hintere Tür, sobald sie vorn einsteigen.
func _flucht() -> void:
	await fresh()
	var bus = await bus_ride()
	w.set_level(level)
	cops_ahead(bus, 2, 30.0)
	w.ride_stop._learn("Prüfung")
	await drive(bus, 60.0, true, func() -> bool: return w.ride_stop._cops.any(func(c) -> bool: return c["mode"] == "in"))
	ok(w.ride_stop.phase == "board", "Beamte sind im Bus")
	await _run_out(bus)
	ok(await _until(func() -> bool: return bus.state == "drive" and bus.speed > 0.5, 25.0), "der Bus fährt ohne ihn weiter")


func _run_out(veh: Object) -> void:
	var v = ride.vehicle
	var rs = w.ride_stop
	var k: int = v.lay["doors"].size() - 1
	if rs._door == k:
		k = 0
	var z: float = v.lay["doors"][k]
	ride._glide = [Vector3(0, 0, z), Vector3(float(v.door_side) * (float(v.lay["hw"]) + 0.95), 0, z)]
	var out := await _until(func() -> bool: return ride.vehicle == null, 12.0)
	ok(out and rs.stats["fled"] > 0 and arrests == 0, "er entkommt durch die andere Tür (Eingang %d, Ausgang %d)" % [rs._door, k])
	ok(await _until(func() -> bool: return rs.phase == "", 15.0), "die Beamten steigen wieder aus")
	_cops_whole()


func _until(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		gs.health = 100.0
		await physics_frame
	return false


func tram_ride() -> Object:
	var tram = main.systems.get("tram")
	tram.clear_trains()
	await physics_frame
	var trn = tram.sim.spawn_at_stop(0, 0.2)
	await frames(3)
	var v = tram.views[trn.id].wagons[0]
	aboard(v, 14.5)
	await frames(2)
	return trn


func _tram_case(flee: bool) -> void:
	await fresh()
	var trn = await tram_ride()
	w.set_level(level)
	main.patrol.enabled = true
	var at: Vector3 = ride.save_point()
	for k in 4:
		main.patrol.add_officer_at(at + Vector3(6.0 + k * 1.5, 0, 9.0))
	w.ride_stop._learn("Prüfung")
	if flee:
		await drive(trn, 60.0, true, func() -> bool: return w.ride_stop._cops.any(func(c) -> bool: return c["mode"] == "in"))
		ok(w.ride_stop.phase == "board", "Beamte sind in der Bahn")
		await _run_out(trn)
	else:
		await drive(trn, 70.0, true, func() -> bool: return arrests > 0)
		ok(arrests == 1, "sie holen ihn aus der Bahn (%d)" % arrests)
	ok(await _until(func() -> bool: return trn.state == "run", 45.0), "die Bahn fährt danach weiter")
	await fresh()
	_cops_whole()


func _bahn() -> void:
	await _tram_case(false)


func _bahnflucht() -> void:
	await _tram_case(true)


## Sie wissen es, aber niemand kommt: Der Bus steht nicht ewig.
func _allein() -> void:
	await fresh()
	var bus = await bus_ride()
	w.set_level(1)
	level = 1
	cops_ahead(bus, 1, 24.0)
	w.ride_stop._learn("Prüfung")
	await _until(func() -> bool: return w.ride_stop.phase == "board", 40.0)
	for o in main.patrol.all_cops():
		if not main.patrol.officers.has(o):
			main.patrol.reinforcements.erase(o)
			main.patrol.reserve.give(o)
	var t0: int = Engine.get_physics_frames()
	var on := await _until(func() -> bool: return bus.state == "drive" and bus.speed > 0.5, 40.0)
	ok(on, "ohne Beamte fährt der Bus nach %.0f s weiter" % ((Engine.get_physics_frames() - t0) / 60.0))

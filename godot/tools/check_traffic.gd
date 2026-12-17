extends SceneTree
## Prüft den Straßenverkehr (Auftrag 54): Netz, zehn Minuten Verkehr im Zeitraffer ohne Überlappung und ohne Stau, Busse,
## Bremsen vor dem Spieler, Diebstahl. Ohne Bild, endet immer mit quit().
##   godot --headless --path godot --script tools/check_traffic.gd
## Teil 1 läuft ohne Szene (reine Rechnung), Teil 2 startet das Spiel mit `--systems=traffic`.

const B := preload("res://scripts/life/traffic/traffic_balance.gd")

var failures := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func _initialize() -> void:
	var net := TrafficNet.new()
	print("Netz")
	ok(net.load_net(), "data/lanes.json lässt sich laden")
	ok(net.count > 50, "Netz hat Spuren (%d)" % net.count)
	ok(net.sources.size() >= 5 and net.sinks.size() >= 5, "Ränder: %d Einfahrten, %d Ausfahrten" % [net.sources.size(), net.sinks.size()])
	var connected := true
	for s in net.sources:
		var reach_sinks := 0
		for k in net.sinks:
			if not net.route(s, k).is_empty():
				reach_sinks += 1
		if reach_sinks == 0:
			connected = false
	ok(connected, "von jeder Einfahrt führt ein Weg zu einer Ausfahrt")
	var chained := true
	for b in net.buses:
		var lanes: Array = b["lanes"]
		for i in range(lanes.size() - 1):
			if not net.next[int(lanes[i])].has(int(lanes[i + 1])):
				chained = false
	ok(chained and net.buses.size() >= 4, "%d Buslinien, die Spuren hängen aneinander" % net.buses.size())
	ok(net.tracks.size() >= 2, "Gleise bekannt (%d), Gleiszonen auf %d Spuren" % [net.tracks.size(), _zone_lanes(net)])

	var parked := _load_parked()
	print("Zehn Minuten Tagesverkehr (8:30 Uhr), Bahn fährt alle 45 s durch")
	var res := _run_day(net, parked, 8.5, 7, 600.0)
	ok(int(res["overlaps"]) == 0, "keine Überlappung zwischen Fahrzeugen (%d Stichproben)" % int(res["samples"]))
	ok(float(res["max_stuck"]) < 60.0, "niemand steht länger als 60 s fest (längstes %.1f s, %d herausgenommen)" % [float(res["max_stuck"]), int(res["removed_stuck"])])
	ok(float(res["max_rail"]) <= 3.0, "niemand länger als 3 s im Gleis (längstes %.1f s)" % float(res["max_rail"]))
	ok(int(res["crossed"]) >= 40, "mindestens 40 Fahrzeuge quer über die Karte (%d)" % int(res["crossed"]))
	ok(int(res["parked_hits"]) == 0, "kein fahrendes Fahrzeug berührt ein parkendes Auto (%d)" % int(res["parked_hits"]))
	ok(int(res["forced"]) == 0, "keine Notfreigaben der Kreuzung")
	var served: Dictionary = res["stops_served"]
	var all_served := true
	for b in net.buses:
		for i in (b["stops"] as Array).size():
			if not served.has("%s:%d" % [b["id"], i]):
				all_served = false
	ok(all_served, "jede Buslinie hat ihre Haltestelle bedient: %s" % str(served))
	var cars_mean: float = res["cars_mean"]
	var bikes_mean: float = res["bikes_mean"]
	ok(cars_mean >= 16.0 and cars_mean <= 32.0, "tagsüber im Mittel %.1f Autos (18 bis 28 erwartet)" % cars_mean)
	ok(bikes_mean >= 5.0 and bikes_mean <= 12.0, "im Mittel %.1f Räder und Roller (6 bis 10 erwartet)" % bikes_mean)
	print("  Kosten: %.0f µs je Simulationsschritt (Mittel), %d Fahrzeuge am Ende" % [float(res["us_per_step"]), int(res["vehicles"])])
	var per_frame := float(res["us_per_step"]) * (1.0 / B.STEP) / 60.0
	ok(per_frame < 1500.0, "Rechenzeit je Bild (bei 60 Bildern, 25 Schritte je Sekunde) %.0f µs, unter 1,5 ms" % per_frame)

	print("Nacht (2:00 Uhr)")
	var night := _run_day(net, parked, 2.0, 3, 240.0)
	ok(int(night["overlaps"]) == 0 and float(night["max_stuck"]) < 60.0, "Nacht ohne Überlappung und Stau")
	ok(float(night["cars_mean"]) >= 3.0 and float(night["cars_mean"]) <= 12.0, "nachts im Mittel %.1f Autos (6 bis 10 erwartet)" % float(night["cars_mean"]))

	print("Bremsen vor dem Spieler")
	_check_brake(net)

	print("Spiel mit Verkehr")
	await _check_scene()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _zone_lanes(net: TrafficNet) -> int:
	var n := 0
	for i in net.count:
		if not (net.zones[i] as Array).is_empty():
			n += 1
	return n


func _load_parked() -> Array:
	var f := FileAccess.open("res://data/placement.json", FileAccess.READ)
	var out: Array = []
	if f == null:
		return out
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY or not (d as Dictionary).has("cars"):
		return out
	for c in d["cars"]:
		var dims: Array = B.DIMS.get(String(c["model"]), B.DIMS["klein"])
		var yaw := float(c["yaw"])
		out.append({"pos": Vector2(float(c["x"]), -float(c["y"])), "dir": Vector2(cos(yaw), -sin(yaw)),
			"hl": float(dims[0]), "hw": float(dims[1])})
	return out


## Läuft `seconds` Sekunden Verkehr und sammelt, was geprüft wird.
func _run_day(net: TrafficNet, parked: Array, hour: float, seed_value: int, seconds: float) -> Dictionary:
	var sim := TrafficSim.new()
	sim.setup(net, seed_value)
	sim.hour = hour
	sim.viewer = Vector2(1.0e5, 1.0e5)
	# Gespielte Bahn: alle 45 s acht Sekunden belegt
	sim.tram_probe = func(_p: Vector3, _r: float, _h: float) -> bool: return fmod(sim.time, 45.0) < 8.0
	sim.fill_initial()
	var steps := int(seconds / B.STEP)
	var overlaps := 0
	var samples := 0
	var parked_hits := 0
	var cars_sum := 0.0
	var bikes_sum := 0.0
	var cnt := 0
	var t_sim := 0
	for i in steps:
		var t0 := Time.get_ticks_usec()
		sim.step(B.STEP)
		t_sim += Time.get_ticks_usec() - t0
		sim.events.clear()
		if i % 5 == 0:
			samples += 1
			overlaps += sim.overlaps(0.05)
		if i % 10 == 0:
			for v: TrafficVeh in sim.vehicles:
				for p in parked:
					if v.pos.distance_squared_to(p["pos"]) > 64.0:
						continue
					if TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw, p["pos"], p["dir"], p["hl"], p["hw"]) < -0.02:
						parked_hits += 1
		if i % 25 == 0 and i > 25 * 60:
			cars_sum += sim.count_kind(["car"])
			bikes_sum += sim.count_kind(["bike", "scooter"])
			cnt += 1
	var st: Dictionary = sim.stats
	return {
		"overlaps": overlaps, "samples": samples, "parked_hits": parked_hits, "max_stuck": float(st["max_stuck"]),
		"removed_stuck": int(st["removed_stuck"]), "max_rail": float(st["max_rail_still"]), "crossed": int(st["crossed"]),
		"forced": int(st.get("forced", 0)), "stops_served": st["stops_served"],
		"cars_mean": cars_sum / maxf(cnt, 1.0), "bikes_mean": bikes_sum / maxf(cnt, 1.0),
		"us_per_step": float(t_sim) / steps, "vehicles": sim.vehicles.size(),
	}


func _check_brake(net: TrafficNet) -> void:
	var lane := -1
	for i in net.road_lanes():
		if net.length[i] > 90.0 and net.next[i].size() > 0 and net.speed[i] >= 10.0:
			lane = i
			break
	if lane < 0:
		ok(false, "lange Straße für die Bremsprobe gefunden")
		return
	var sim := TrafficSim.new()
	sim.setup(net, 5)
	sim.hour = 3.0
	sim.enabled_density = 0.0
	sim.viewer = Vector2(1.0e5, 1.0e5)
	var v: TrafficVeh = null
	for k in 20:
		v = sim._try_place(lane, 6.0, "car")
		if v != null:
			break
	ok(v != null, "Testauto steht auf Spur %d" % lane)
	if v == null:
		return
	var at := 60.0
	var op := net.pos_at(lane, at)
	var od := net.dir_at(lane, at)
	var dummy := {"pos": op, "dir": od, "hl": 0.4, "hw": 0.4, "kind": "player"}
	var min_gap := INF
	for i in int(25.0 / B.STEP):
		sim.obstacles = [dummy]
		sim.step(B.STEP)
		sim.events.clear()
		if sim.vehicles.has(v):
			min_gap = minf(min_gap, TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw, op, od, 0.4, 0.4))
	ok(sim.vehicles.has(v) and v.speed < 0.05, "das Auto steht vor dem Hindernis (Tempo %.2f)" % v.speed)
	ok(min_gap > 0.3, "und hält Abstand (kleinster Abstand %.2f m)" % min_gap)
	var gap_end := TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw, op, od, 0.4, 0.4)
	ok(gap_end < 9.0, "nicht schon weit davor (Abstand im Stand %.1f m)" % gap_end)
	# Hindernis weg: es fährt wieder an
	sim.obstacles = []
	var s0 := v.rs
	for i in int(8.0 / B.STEP):
		sim.step(B.STEP)
		sim.events.clear()
	ok(v.rs > s0 + 5.0, "ohne Hindernis fährt es wieder los (%.1f m weiter)" % (v.rs - s0))


func _check_scene() -> void:
	var gs := root.get_node("GameState")
	var ev := root.get_node("Events")
	gs.save_path = "user://check_traffic_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic", "nocustomers": "1", "nopatrol": "1", "hour": "8.5"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	var tr = main.systems.get("traffic")
	ok(tr != null and tr.enabled, "Verkehrssystem ist geladen")
	if tr == null or not tr.enabled:
		return
	for i in 120:
		await physics_frame
	ok(main.world.get_node_or_null("Bus") == null, "der abgestellte Bus ist weg")
	ok(tr.bodies.size() > 15, "Fahrzeugkörper in der Welt (%d)" % tr.bodies.size())
	var layer_ok := true
	var group_ok := true
	for id in tr.bodies:
		var b: Node = tr.bodies[id]
		if b.collision_layer != 4:
			layer_ok = false
		if not b.is_in_group("traffic_vehicles") or b.get("speed") == null:
			group_ok = false
	ok(layer_ok and group_ok, "Körper auf Ebene 4, in der Gruppe traffic_vehicles, mit speed")
	# Auto zum Stehlen suchen und dem Spieler nahe bringen
	var target: Node = null
	for id in tr.bodies:
		var b: Node = tr.bodies[id]
		if b is TrafficCarBody:
			target = b
			break
	ok(target != null and target.has_method("hijack"), "ein Auto mit hijack() ist da")
	if target == null:
		return
	ok(not _any_has_hijack(tr, "bus") and not _any_has_hijack(tr, "bike"), "Busse und Räder lassen sich nicht stehlen")
	var veh: TrafficVeh = target.veh
	ev.clear_history()
	var before: int = tr.sim.vehicles.size()
	var info: Dictionary = target.hijack()
	var keys := true
	for k in ["model", "paint", "transform", "velocity"]:
		if not info.has(k):
			keys = false
	ok(keys, "hijack() liefert model, paint, transform und velocity")
	await physics_frame
	await physics_frame
	ok(not is_instance_valid(target) or target.is_queued_for_deletion(), "das Auto ist danach weg")
	ok(not tr.sim.vehicles.has(veh) and tr.sim.vehicles.size() <= before, "und nicht mehr in der Simulation")
	ok(ev.count("traffic_driver_out") == 1, "Ereignis traffic_driver_out kam")
	var driver_ok := false
	for h in ev.history:
		if h[0] == &"traffic_driver_out":
			var d: Dictionary = h[1]
			driver_ok = is_instance_valid(d["driver"]) and (d["driver"] as Node).is_inside_tree() and d.has("pos") and d.has("model")
	ok(driver_ok, "der Fahrer steht als Passant in der Welt")
	for i in 120:
		await physics_frame
	# Das Spielerauto rammt ein anderes Auto: es bleibt mit Warnblinker stehen, der Fahrer steigt aus
	var victim: TrafficVeh = null
	for v: TrafficVeh in tr.sim.vehicles:
		if v.kind == "car" and v.state == "drive" and v.speed < 6.0 and v.pos.length() < 150.0:
			victim = v
			break
	ok(victim != null, "ein Auto zum Rammen gefunden")
	if victim != null:
		ev.clear_history()
		var dir3 := Vector3(victim.dir.x, 0.0, victim.dir.y)
		var start := Vector3(victim.pos.x, 0.35, victim.pos.y) - dir3 * 9.0
		var yaw := atan2(-dir3.x, -dir3.z)
		var pv = main.spawn_vehicle("suv", Color(0.2, 0.2, 0.7), Transform3D(Basis(Vector3.UP, yaw), start))
		main.enter_vehicle(pv)
		for i in 90:
			pv.linear_velocity = dir3 * 13.0
			await physics_frame
			if tr.stats["rammed"] > 0:
				break
		ok(int(tr.stats["rammed"]) >= 1, "Rammen wird erkannt (rammed %d)" % int(tr.stats["rammed"]))
		ok(victim.state == "wreck" and victim.hazard, "das gerammte Auto bleibt mit Warnblinker liegen")
		ok(ev.count("traffic_driver_out") >= 1, "sein Fahrer steigt aus")
		main.exit_vehicle()
		await physics_frame
	print("  Kosten im Spiel: %.0f µs je Physikbild (Mittel, ohne Bild)" % tr.frame_cost_us())
	ok(tr.frame_cost_us() < 1500.0, "unter 1,5 ms je Bild")
	main.queue_free()
	await process_frame


func _any_has_hijack(tr: Node, kind: String) -> bool:
	for id in tr.bodies:
		var b: TrafficBody = tr.bodies[id]
		if b.veh.kind == kind and b.has_method("hijack"):
			return true
	return false

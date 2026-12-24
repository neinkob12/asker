extends SceneTree
## Prüft das Einsteigen und Mitfahren in Bahn und Bus (Auftrag 56): Der Spieler läuft mit den echten Tasten durch die offene Tür,
## geht während der Fahrt im Wagen herum, setzt sich, steigt am nächsten Halt aus; dazu E-Einstieg, Kartenrand, Speichern, Tod,
## Neues Spiel, verschwindendes Fahrzeug, Bahnen mit mehreren Halten. Gemessen wird je Bild der Abstand des Spielers zu seinem Platz im
## gezeichneten Wagen (Rutschen, Zittern, Durchfallen).
##   godot --headless --path godot --script tools/check_transit_ride.gd [-- --nur=bahn|bus|rand|faelle|halte]

var failures := 0
var checks := 0
var main: Node
var ride
var player
var worst_gap := 0.0                   # größter Abstand Spieler ↔ Platz im Wagen (m)
var worst_step := 0.0                  # dasselbe je Physikschritt (für Prüfungen, in denen der Spieler geht)
var _last_tick := 0
var worst_jump := 0.0                  # größte Änderung der Lage im Wagen von Bild zu Bild, abzüglich erlaubter Schritt
var watch := false
var frames := 0
var _last_lp := Vector3.INF
var _last_part := -1
var min_y := INF
var max_y := -INF


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func _arg(n: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + n + "="):
			return a.get_slice("=", 1)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs := root.get_node("GameState")
	gs.save_path = "user://check_ride_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,tram,transit,impact,crime", "nocustomers": "1", "nopatrol": "1", "hour": "13.0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	player = main.player
	ride = main.systems.get("transit")
	ok(main.game_ready and ride != null, "Spiel bereit, System `transit` geladen")
	if ride == null:
		quit(1)
		return
	var meter := Meter.new()
	meter.call_back = _measure
	meter.process_priority = 1000
	root.add_child(meter)
	main.day_night.running = false
	var only := _arg("nur")
	if only in ["", "halte"]:
		_part_stops()
	if only in ["", "bahn"]:
		await _part_tram()
	if only in ["", "rand"]:
		await _part_edge()
	if only in ["", "bus"]:
		await _part_bus()
	if only in ["", "bord"]:
		await _part_kerb()
	if only in ["", "faelle"]:
		await _part_cases()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	gs.delete_save()
	quit(1 if failures > 0 else 0)


## Misst nach allen anderen Knoten, also genau das, was gezeichnet wird.
class Meter extends Node:
	var call_back: Callable

	func _process(_delta: float) -> void:
		call_back.call()


## Jedes gezeichnete Bild, unabhängig von der Rechnung des Systems: Lage des Spielers im Koordinatensystem des gezeichneten Kastens
## (Knoten der Karosserie), in dem er steht. `worst_jump`: wie weit er sich darin von Bild zu Bild bewegt; `worst_gap`: Abweichung der
## Höhe vom Boden dieses Kastens.
func _measure() -> void:
	if not watch or ride.vehicle == null or ride._turning:
		_last_lp = Vector3.INF
		return
	var v = ride.vehicle
	var i: int = v.part_of(ride.lp.z)
	var node: Node3D = v._nodes[i]["root"]
	var q: Vector3 = node.global_transform.affine_inverse() * player.global_position
	if ride.seat < 0 and absf(ride.lp.x) < 0.6:
		worst_gap = maxf(worst_gap, absf(q.y - float(v.lay["floor"])))
	min_y = minf(min_y, q.y)
	max_y = maxf(max_y, q.y)
	if _last_lp != Vector3.INF and i == _last_part:
		worst_jump = maxf(worst_jump, q.distance_to(_last_lp))
		# Weg je Physikschritt: Bei wenigen Bildern je Sekunde liegen bis zu drei Schritte zwischen zwei Bildern, ein gehender Spieler
		# ist dann je Bild 0,19 m weiter, ohne dass etwas springt (Fehlalarm auf der großen Karte)
		worst_step = maxf(worst_step, q.distance_to(_last_lp) / maxf(1.0, float(Engine.get_physics_frames() - _last_tick)))
	_last_lp = q
	_last_tick = Engine.get_physics_frames()
	_last_part = i
	frames += 1


func _reset_measure() -> void:
	worst_step = 0.0
	worst_gap = 0.0
	worst_jump = 0.0
	min_y = INF
	max_y = -INF
	frames = 0
	_last_lp = Vector3.INF


func wait(sec: float) -> void:
	for i in int(sec * 60.0):
		await physics_frame


func until(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await physics_frame
	return cond.call()


func face(p: Vector3) -> void:
	var d: Vector3 = p - player.global_position
	player.rotation.y = atan2(-d.x, -d.z)


func press(a: String, on := true) -> void:
	if on:
		Input.action_press(a)
	else:
		Input.action_release(a)


func tap_interact() -> void:
	var e := InputEventAction.new()
	e.action = "interact"
	e.pressed = true
	Input.parse_input_event(e)
	await physics_frame
	await physics_frame
	var e2 := InputEventAction.new()
	e2.action = "interact"
	e2.pressed = false
	Input.parse_input_event(e2)
	await physics_frame


## Läuft mit gedrückter Vorwärts-Taste auf Zielpunkte im Gang zu (Blick dorthin), höchstens `sec` Sekunden je Punkt.
func walk_lane(points: Array, sec := 6.0) -> bool:
	for p in points:
		var t := 0.0
		press("move_forward")
		while t < sec:
			if ride.vehicle == null:
				break
			var lp: Vector3 = ride.lp
			if Vector2(lp.x - p.x, lp.z - p.z).length() < 0.12:
				break
			face(ride.vehicle.to_world(p, ride.vehicle.phys))
			await physics_frame
			t += 1.0 / 60.0
		press("move_forward", false)
		if ride.vehicle != null and t >= sec:
			print("    kam nicht an: ", ride.lp, " Ziel ", p)
			return false
	return true


## Läuft draußen von `from` geradeaus durch Tür `k` von `v`.
func walk_in(v, k: int) -> bool:
	var d: float = v.lay["doors"][k]
	var side := float(v.door_side)
	var start: Vector3 = v.to_world(Vector3(side * (float(v.lay["hw"]) + 1.5), 0.0, d), v.phys)
	var q := PhysicsRayQueryParameters3D.create(start + Vector3(0, 1.5, 0), start + Vector3(0, -1.5, 0), 1)
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
	player.global_position = (hit["position"] if not hit.is_empty() else start) + Vector3(0, 0.03, 0)
	player.velocity = Vector3.ZERO
	await wait(0.2)
	face(v.to_world(Vector3(0, 0, d), v.phys))
	press("move_forward")
	var got := await until(func(): return ride.vehicle != null, 9.0)      # ein Fahrgast kann im Weg stehen, die Tür bleibt so lange auf
	await until(func(): return ride.vehicle == null or absf(ride.lp.x) < 0.3, 3.0)
	press("move_forward", false)
	if not got:
		var c: KinematicCollision3D = player.get_last_slide_collision()
		print("    nicht drin: Gang ", v.to_lane(player.global_position, v.phys), " Türen ", v.door, " Modus „", main.player_mode(), "“ Szene ", main.busy_scene,
			" darf ", player.can_act(), " aktiv ", player.active, " Berührung ", c.get_collider() if c != null else null)
	return got


# ------------------------------------------------------------------------------------------------ Bahn

func _tram():
	return main.systems.get("tram")


func _part_tram() -> void:
	print("Bahn: hinein, mitfahren, gehen, sitzen")
	var tram = _tram()
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	await physics_frame
	var trn = tram.sim.spawn_at_stop(0, 0.2)
	await physics_frame
	await physics_frame
	var view = tram.views[trn.id]
	var v = view.wagons[0]
	# geschlossene Tür: man kommt nicht hinein
	var closed_in := await _try_closed(v, 1)
	ok(not closed_in, "geschlossene Tür lässt niemanden hinein")
	await until(func(): return trn.doors > 0.95, 8.0)
	ok(trn.doors > 0.95, "Türen offen")
	watch = true
	_reset_measure()
	var before: Vector3 = player.global_position
	var got := await walk_in(v, 1)
	ok(got and ride.vehicle == v and main.player_mode() == "ride", "der Spieler geht zu Fuß durch die Tür (Modus %s)" % main.player_mode())
	if not got:
		return
	ok(before != Vector3.ZERO and absf(player.global_position.y - (v.to_world(Vector3(0, float(v.lay["floor"]), ride.lp.z), v.phys) as Vector3).y) < 0.05, "er steht auf dem Wagenboden (%.2f m)" % ride.lp.y)
	ok(player.collision_mask == 0 and not main.safety.enabled, "Kollision und Sicherheitsnetz ruhen an Bord")
	await wait(0.4)
	_reset_measure()
	var ticks := Engine.get_physics_frames()
	await until(func(): return trn.state == "run", 40.0)
	ok(trn.state == "run", "der Zug fährt mit dem Spieler ab")
	var s0: float = trn.s
	var p0: Vector3 = player.global_position
	await wait(3.0)
	ok(player.global_position.distance_to(p0) > 2.0 and Vector2(player.velocity.x, player.velocity.z).length() < 0.05,
		"er fährt mit (%.1f m) und steht dabei im Wagen still" % player.global_position.distance_to(p0))
	ok(worst_gap < 0.001 and worst_jump < 0.002, "Anfahren: Abweichung vom Boden höchstens %.4f m, Ruckeln je Bild %.4f m (%d Bilder auf %d Physikschritte)" % [worst_gap, worst_jump, frames, Engine.get_physics_frames() - ticks])
	# durch den ganzen Wagen gehen, über beide Gelenke, während er fährt
	_reset_measure()
	var there := await walk_lane([Vector3(0, 0, 9.62), Vector3(0, 0, 14.5), Vector3(0, 0, 19.38), Vector3(0, 0, 25.0)], 6.0)
	ok(there and trn.v > 2.0, "läuft im fahrenden Zug (%.1f m/s) durch beide Gelenke nach hinten (d = %.1f)" % [trn.v, ride.lp.z if ride.vehicle != null else -1.0])
	ok(worst_gap < 0.001 and worst_step < 0.12, "dabei Abweichung vom Boden höchstens %.4f m, größter Schritt %.3f m je Physikschritt (%.3f m je Bild)" % [worst_gap, worst_step, worst_jump])
	ok(min_y > float(v.lay["floor"]) - 0.05 and max_y < float(v.lay["floor"]) + 0.06, "nie durch den Boden (Höhe %.3f bis %.3f m)" % [min_y, max_y])
	# gegen Wand und Sitze laufen
	player.rotation.y = v.yaw_at(ride.lp.z, v.phys) - PI * 0.5
	press("move_forward")
	await wait(1.2)
	press("move_forward", false)
	ok(ride.vehicle == v and absf(ride.lp.x) < float(v.lay["inner"]), "Wand und Sitze halten (x = %.2f)" % (ride.lp.x if ride.vehicle != null else 9.9))
	# Tür während der Fahrt: zu
	await walk_lane([Vector3(0, 0, 23.65)], 4.0)
	player.rotation.y = v.yaw_at(ride.lp.z, v.phys) - PI * 0.5
	press("move_forward")
	await wait(1.0)
	press("move_forward", false)
	ok(ride.vehicle == v, "während der Fahrt kommt man nicht durch die Tür")
	# hinsetzen
	await walk_lane([Vector3(0, 0, 25.4)], 4.0)
	var seat := -1
	for i in v.lay["seats"].size():
		if absf(float(v.lay["seats"][i][1]) - 25.3) < 0.9 and not v.riders.taken(i):
			seat = i
			break
	if seat >= 0:
		var s: Array = v.lay["seats"][seat]
		player.pitch = -0.6
		player.head.rotation.x = -0.6
		face(v.to_world(Vector3(float(s[0]), 0, float(s[1])), v.phys))
		await wait(0.1)
		face(v.to_world(Vector3(float(s[0]), 0, float(s[1])), v.phys))
		await physics_frame
		ok(player.focus.contains("Hinsetzen"), "Hinweis am Sitz: „%s“" % player.focus)
		await tap_interact()
		await wait(1.2)
		ok(ride.seat >= 0 and player.sit_drop > 0.4, "sitzt (Platz %d, Augen %.2f m tiefer)" % [ride.seat, player.sit_drop])
		_reset_measure()
		await wait(2.0)
		ok(worst_gap < 0.001 and worst_jump < 0.002, "im Sitzen ruhig: %.4f m, je Bild %.4f m" % [worst_gap, worst_jump])
		await tap_interact()
		await wait(1.0)
		ok(ride.seat < 0 and absf(ride.lp.x) < 0.1, "steht wieder im Gang (x = %.2f)" % ride.lp.x)
	else:
		ok(false, "freier Sitz bei d = 25 gefunden")
	player.pitch = 0.0
	# Speichern an Bord: Punkt an der Haltestelle, nicht im Gleis
	var sp: Vector3 = ride.save_point()
	var pr: Vector3 = tram.rails[trn.track].project(sp, 30.0)
	ok(sp != Vector3.INF and absf(pr.y) > 2.0 and absf(pr.y) < 4.0 and sp.y > 0.1, "Speicherpunkt am Bahnsteig (%.1f m neben dem Gleis, Höhe %.2f)" % [pr.y, sp.y])
	print("    gefahren: %.0f m" % (trn.s - s0))


func _try_closed(v, k: int) -> bool:
	var d: float = v.lay["doors"][k]
	player.global_position = v.to_world(Vector3(float(v.lay["hw"]) + 1.0, 0.32, d), v.phys)
	player.velocity = Vector3.ZERO
	face(v.to_world(Vector3(0, 0, d), v.phys))
	press("move_forward")
	await wait(0.7)
	press("move_forward", false)
	return ride.vehicle != null


# ------------------------------------------------------------------------------------------------ Kartenrand und Ausstieg

func _part_edge() -> void:
	print("Kartenrand: die Bahn wendet, Ausstieg am nächsten Halt")
	var tram = _tram()
	tram.sim.spawn_enabled = false
	if ride.vehicle == null:
		tram.clear_trains()
		await physics_frame
		var t2 = tram.sim.spawn_at_stop(0, 3.6)
		await physics_frame
		await physics_frame
		watch = true
		ok(await walk_in(tram.views[t2.id].wagons[0], 1), "eingestiegen")
	var trn = ride.vehicle.vehicle
	var v = ride.vehicle
	var hour0: float = main.day_night.hour
	var far_out := -INF
	var turned := false
	var start_track: int = trn.track
	for i in 60 * 200:
		await physics_frame
		if ride.vehicle == null:
			break
		var tr = tram.rails[trn.track]
		var pr: Vector3 = tr.project(player.global_position, 40.0)
		far_out = maxf(far_out, pr.x - (tr.length - tr.ext))
		if trn.track != start_track:
			turned = true
			break
	ok(turned and ride.vehicle == v, "der Zug kommt auf dem Gegengleis zurück, der Spieler sitzt noch drin")
	ok(far_out < 0.0, "der Spieler war nie jenseits des Kartenrands (Reserve %.1f m)" % -far_out)
	ok(main.day_night.hour > hour0 + 0.15, "Zeit ist vergangen (%.0f Spielminuten)" % ((main.day_night.hour - hour0) * 60.0))
	await wait(3.5)
	ok(not main.busy_scene and main.hud.fade_rect.color.a < 0.05, "Abblende ist wieder offen")
	var pr2: Vector3 = tram.rails[trn.track].project(player.global_position, 10.0)
	ok(absf(pr2.y) < 1.4, "Spieler liegt auf der Achse des neuen Gleises (%.2f m)" % pr2.y)
	_reset_measure()
	ok(await until(func(): return trn.state == "dwell" and trn.doors > 0.9, 200.0), "nächster Halt, Türen offen")
	ok(worst_gap < 0.001 and worst_jump < 0.002, "Bremsen und Kurven: Höhe ± %.4f m, je Bild %.4f m (%d Bilder)" % [worst_gap, worst_jump, frames])
	# zu Fuß hinaus
	var side := float(v.door_side)
	var k := 0
	for i in v.lay["doors"].size():
		if absf(float(v.lay["doors"][i]) - ride.lp.z) < absf(float(v.lay["doors"][k]) - ride.lp.z):
			k = i
	var d: float = v.lay["doors"][k]
	await walk_lane([Vector3(0, 0, d)], 5.0)
	face(v.to_world(Vector3(side * 5.0, 0, d), v.phys))
	press("move_forward")
	var out := await until(func(): return ride.vehicle == null, 4.0)
	await wait(0.1)
	press("move_forward", false)
	await wait(0.3)
	var pr3: Vector3 = tram.rails[trn.track].project(player.global_position, 10.0)
	ok(out and main.player_mode() == "", "zu Fuß ausgestiegen (Modus „%s“)" % main.player_mode())
	ok(absf(pr3.y) > 1.8 and player.is_on_floor() and player.global_position.y > 0.2, "steht auf dem Bahnsteig (%.2f m neben der Achse, Höhe %.2f)" % [pr3.y, player.global_position.y])
	ok(player.collision_mask != 0 and player.collision_layer == 2 and main.safety.enabled, "Kollision und Sicherheitsnetz sind wieder an")
	# E-Einstieg
	if trn.state == "dwell" and trn.dwell - trn.dwell_t > 7.0:
		player.global_position = v.to_world(Vector3(side * (float(v.lay["hw"]) + 1.1), 0.32, d + 0.9), v.phys)
		await wait(0.2)
		face(v.to_world(Vector3(0, 0, d + 0.9), v.phys))
		await wait(0.1)
		ok(player.focus.contains("Einsteigen"), "Hinweis vor der Tür: „%s“" % player.focus)
		await tap_interact()
		await until(func(): return ride.vehicle == v and absf(ride.lp.x) < 0.6, 4.0)
		ok(ride.vehicle == v and absf(ride.lp.x) < 0.6, "E: geht von selbst hinein (x = %.2f, Türen %.1f)" % [ride.lp.x, v.door])
	else:
		print("    (E-Einstieg hier nicht mehr geprüft: Türen schließen gleich)")
	tram.clear_trains()
	await wait(0.3)
	ok(ride.vehicle == null and main.player_mode() == "", "verschwindet der Zug, steht der Spieler wieder draußen")
	ok(player.global_position.y > -0.5 and player.global_position.y < 1.0, "auf dem Boden (Höhe %.2f)" % player.global_position.y)


# ------------------------------------------------------------------------------------------------ Bus

func _spawn_bus(bi: int, before: float):
	var tr = main.systems.get("traffic")
	var sim = tr.sim
	for v in sim.vehicles.duplicate():
		sim.remove_vehicle(v, "check")
	sim.enabled_density = 0.0
	sim.viewer = Vector2(1.0e5, 1.0e5)
	if not sim._spawn_bus(bi, 0.0):
		return null
	var bus = null
	for v in sim.vehicles:
		if v.kind == "bus":
			bus = v
	bus.rs = float(bus.stops[0]) - bus.hl - before
	sim._locate(bus)
	sim._pose(bus)
	bus.prev_pos = bus.pos
	bus.prev_dir = bus.dir
	return bus


func _part_bus() -> void:
	print("Bus: an den Bordstein, hinein, mitfahren, wenden, hinaus")
	var tram = _tram()
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	var tr = main.systems.get("traffic")
	var sim = tr.sim
	var site: Dictionary = tr.bus_pax.sites[0]
	player.global_position = Vector3(site["pos"].x, 0.3, site["pos"].y) + Vector3(TrafficNet.right_of(site["dir"]).x, 0, TrafficNet.right_of(site["dir"]).y) * 6.0
	for v in sim.vehicles.duplicate():
		sim.remove_vehicle(v, "check")
	sim.enabled_density = 0.0
	await wait(1.0)
	for s in tr.bus_pax.sites:
		print("    Haltestelle bei %s: Versatz zum Bordstein %.2f m" % [str(s["pos"]), float(s["pull"])])
	for b in sim.net.buses:
		for k in b.get("kerbs", []):
			print("    Linie %s: Versatz %.2f m, Anfahrt %.0f m, Ausfahrt %.0f m" % [b["id"], float(k["pull"]), float(k["in"]), float(k["out"])])
	var bus = _spawn_bus(0, 30.0)
	ok(bus != null, "Bus der Linie %s kommt" % (bus.line_id if bus != null else "?"))
	if bus == null:
		return
	ok(await until(func(): return bus.state == "dwell", 40.0), "hält an der Haltestelle")
	var body = bus.node
	ok(body != null and body.transit != null, "Körper mit begehbarem Bus")
	var v = body.transit
	ok(await until(func(): return v.door > 0.95, 10.0), "Türen gehen auf")
	# Spalt zum Bordstein
	var gap: float = _kerb_gap(v)
	ok(gap < 0.75, "Tür liegt am Gehweg: Bordstein %.2f m neben der Wagenwand" % gap)
	bus.dwell_total += 16.0 - bus.dwell          # beide Werte (siehe unten beim Aussteigen)
	bus.dwell = 16.0
	watch = true
	_reset_measure()
	var got := await walk_in(v, 1)
	ok(got and ride.vehicle == v and main.player_mode() == "ride", "zu Fuß durch die mittlere Tür")
	if not got:
		return
	ok(await until(func(): return bus.state == "drive" and bus.speed > 1.0, 60.0), "Bus fährt ab")
	_reset_measure()
	await wait(2.0)
	var fwd := await walk_lane([Vector3(0, 0, 4.3), Vector3(0, 0, 2.9)], 5.0)
	var back := await walk_lane([Vector3(0, 0, 5.9), Vector3(0, 0, 8.6), Vector3(0, 0, 10.2)], 5.0)
	ok(fwd and back, "geht im fahrenden Bus von vorn nach hinten durch den Gang (d = %.1f)" % (ride.lp.z if ride.vehicle != null else -1.0))
	ok(worst_gap < 0.001 and worst_step < 0.12 and min_y > 0.28, "Höhe ± %.4f m, größter Schritt %.3f m je Physikschritt, Höhe ab %.2f m" % [worst_gap, worst_step, min_y])
	_reset_measure()
	var line0: String = bus.line_id
	var turns0: int = ride.stats["turns"]
	var turned := await until(func(): return ride.stats["turns"] > turns0 or ride.vehicle == null, 150.0)
	ok(turned and ride.vehicle == v, "am Ende der Linie wendet der Bus mit dem Spieler (Linie %s → %s)" % [line0, bus.line_id])
	await wait(3.0)
	_reset_measure()
	var stop_ok := await until(func(): return bus.state == "dwell" and v.door > 0.9, 150.0)
	ok(stop_ok, "er hält an der nächsten Haltestelle")
	ok(worst_gap < 0.001 and worst_jump < 0.002, "Kurven und Bremsen: Höhe ± %.4f m, je Bild %.4f m (%d Bilder)" % [worst_gap, worst_jump, frames])
	# Standzeit verlängern: beide Werte, sonst hält `door_target` den Bus für gerade angekommen und schließt die Türen wieder
	var more := maxf(0.0, 14.0 - bus.dwell)
	bus.dwell += more
	bus.dwell_total += more
	await walk_lane([Vector3(0, 0, 9.98)], 4.0)
	face(v.to_world(Vector3(6.0, 0, 9.98), v.phys))
	press("move_forward")
	var out := await until(func(): return ride.vehicle == null, 4.0)
	await wait(0.4)
	press("move_forward", false)
	ok(out and main.player_mode() == "" and player.global_position.y < 0.6, "steigt hinten aus (Höhe %.2f, draußen %s, Modus „%s“, Gang %s)" % [player.global_position.y, out, main.player_mode(), str(v.to_lane(player.global_position, v.phys))])
	ok(await until(func(): return bus.state == "drive", 60.0), "Bus fährt ohne den Spieler weiter")


## Jede Linie an ihrer Haltestelle: Wie weit liegt der Gehweg neben jeder Tür?
func _part_kerb() -> void:
	print("Bordstein: Abstand der Türen zum Gehweg je Linie")
	var tr = main.systems.get("traffic")
	_tram().sim.spawn_enabled = false
	_tram().clear_trains()
	for bi in tr.sim.net.buses.size():
		var bus = _spawn_bus(bi, 30.0)
		if bus == null:
			ok(false, "Linie %d kommt" % bi)
			continue
		player.global_position = Vector3(bus.pos.x, 0.3, bus.pos.y) + Vector3(TrafficNet.right_of(bus.dir).x, 0, TrafficNet.right_of(bus.dir).y) * 9.0
		var held := await until(func(): return bus.state == "dwell", 60.0)
		await wait(0.5)
		if not held or bus.node == null:
			ok(false, "Linie %s hält (Zustand %s)" % [bus.line_id, bus.state])
			continue
		var gaps := []
		for d in bus.node.transit.lay["doors"]:
			gaps.append(snappedf(_kerb_gap(bus.node.transit, float(d)), 0.01))
		ok(float(gaps.max()) < 1.0, "Linie %s bei %s: Türen vorn bis hinten %s m neben dem Gehweg" % [bus.line_id, str(bus.pos.round()), str(gaps)])


func _kerb_gap(v, d := 5.9) -> float:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var x := 0.03
	while x < 3.0:
		var w: Vector3 = v.to_world(Vector3(float(v.lay["hw"]) + x, 1.0, d), v.phys)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(w, w + Vector3(0, -2, 0), 1))
		if not hit.is_empty() and float(hit["position"].y) > 0.09:
			return x
		x += 0.03
	return 3.0


# ------------------------------------------------------------------------------------------------ Sonderfälle

func _board_tram() -> bool:
	var tram = _tram()
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	await physics_frame
	var trn = tram.sim.spawn_at_stop(0, 3.6)
	await physics_frame
	await physics_frame
	var got := await walk_in(tram.views[trn.id].wagons[1], 2)
	if not got:                                    # Aussteigende stehen im Weg: andere Tür
		got = await walk_in(tram.views[trn.id].wagons[1], 1)
	return got and ride.vehicle != null


func _part_cases() -> void:
	print("Sonderfälle an Bord")
	var gs := root.get_node("GameState")
	ok(await _board_tram(), "eingestiegen (zweiter Wagen)")
	# Speichern und Laden
	await wait(0.7)
	var tram = _tram()
	var pr: Vector3 = tram.rails[0].project(gs.position, 20.0)
	ok(absf(pr.y) > 1.8, "der Spielstand merkt sich die Haltestelle, nicht den Wagen (%.2f m neben dem Gleis)" % pr.y)
	# Waffe und Schüsse
	var armory = main.systems.get("crime").armory if main.systems.get("crime") != null else null
	if armory != null:
		armory.give("pistol")
		armory.draw("pistol")
		await wait(0.4)
		ok(armory.drawn(), "an Bord kann man die Waffe ziehen (Auftrag 67)")
		root.get_node("Events").send("weapon_fired", {"pos": player.global_position, "dir": Vector3.FORWARD, "by_player": false})
		await wait(0.5)
		ok(ride.vehicle != null and main.player_mode() == "ride", "ein Schuss am Bahnsteig stört die Fahrt nicht")
	# Tod an Bord, Aufgeben → Büdchen
	player.take_damage(9999.0, player.global_position + Vector3(1, 0, 0))
	await wait(1.5)
	ok(gs.down and ride.vehicle != null, "am Boden im Wagen, die Fahrt geht weiter")
	gs.give_up()
	await wait(2.0)
	ok(await until(func(): return ride.vehicle == null, 6.0), "Aufgeben: nicht mehr an Bord")
	ok(player.global_position.distance_to(main.respawn_point) < 2.0, "steht am Büdchen")
	await until(func(): return not main.busy_scene, 10.0)
	ok(player.collision_mask != 0 and player.sit_drop == 0.0, "Zustand des Spielers sauber")
	# Festnahme
	await wait(1.0)
	ok(await _board_tram(), "wieder eingestiegen")
	main._on_arrested(5, 100.0)
	await wait(2.0)
	ok(ride.vehicle == null and player.global_position.distance_to(main.respawn_point) < 2.0, "Festnahme: draußen")
	await until(func(): return not main.busy_scene, 12.0)
	# Neues Spiel
	ok(await _board_tram(), "wieder eingestiegen")
	gs.new_game()
	await wait(0.5)
	ok(ride.vehicle == null and player.global_position.distance_to(main.spawn_point) < 2.0, "Neues Spiel: am Startpunkt")
	# Treffer unter der Fahrt: Spieler an Bord wird vom eigenen Zug nie überfahren
	ok(await _board_tram(), "wieder eingestiegen")
	var hp: float = gs.health
	await until(func(): return ride.vehicle == null or ride.vehicle.speed > 6.0, 50.0)
	ok(ride.vehicle != null and gs.health >= hp - 0.01, "der eigene Zug verletzt den Mitfahrer nicht (Gesundheit %.0f)" % gs.health)
	tram.clear_trains()
	await wait(0.5)
	ok(ride.vehicle == null, "Ende")


# ------------------------------------------------------------------------------------------------ mehrere Halte je Gleis (nur Rechnung)

func _part_stops() -> void:
	print("Mehrere Halte je Gleis (künstliches Gleis, 900 m, drei Halte)")
	var Track = load("res://scripts/life/tram/tram_track.gd")
	var Sim = load("res://scripts/life/tram/tram_sim.gd")
	var t = Track.new()
	var lim := []
	for i in 451:
		lim.append(12.0)
	t._init_from({"id": 0, "length": 900.0, "ext": 75.0, "stop_s": 460.0, "platform": [400.0, 461.0], "points": [[0, 0, 0], [0, 0, -900]], "s": [0, 900], "vlim": lim,
		"stops": [{"s": 200.0, "platform": [140.0, 201.0]}, {"s": 460.0, "platform": [400.0, 461.0]}, {"s": 720.0, "platform": [660.0, 721.0], "side": -1}]}, 0.045, 0.8)
	var sim = Sim.new()
	sim.setup([t], 58.5)
	ok(t.main_stop == 1 and t.stops.size() == 3, "Haupthalt erkannt")
	ok(sim.nominal_stops[0][0] > 0.0 and sim.nominal_stops[0][1] > sim.nominal_stops[0][0] + 20.0 and sim.nominal_stops[0][2] > sim.nominal_stops[0][1] + 20.0,
		"Fahrzeiten je Halt: %.0f, %.0f, %.0f s" % sim.nominal_stops[0])
	var trn = sim._spawn(0, 55.0, 8.0)
	sim.spawn_enabled = false
	var eta: float = sim.predict_eta(trn, 0.05, 400.0, 2)
	var halts := []
	var arrive2 := -1.0
	for i in int(300.0 / 0.05):
		sim.step(0.05)
		for e in sim.take_events():
			if e[0] == "arrived":
				halts.append(trn.next_stop)
				if trn.next_stop == 2:
					arrive2 = sim.time
	ok(halts == [0, 1, 2], "der Zug hält überall (%s)" % str(halts))
	ok(absf(arrive2 - eta) < 1.0, "Voraussage für den dritten Halt stimmt (%.1f gegen %.1f s)" % [eta, arrive2])

extends SceneTree
## Prüft Busse (Auftrag 56): Bremsweg mit begrenzter Verzögerung, Türen öffnen und schließen, Fahrgäste steigen aus und ein,
## niemand hängt länger als 60 s. Ohne Bild, endet immer mit quit().
##   godot --headless --path godot --script tools/check_buses.gd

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
	ok(net.load_net(), "Netz lädt")
	print("Bremsweg")
	_brake(net, "bus", B.BRAKE_BUS)
	_brake(net, "car", B.BRAKE)
	print("Plötzliches Hindernis (zu nah zum Halten)")
	_sudden(net)
	print("Türen und Fahrgäste")
	await _scene()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Ein Fahrzeug fährt mit Reisetempo, ein Hindernis steht plötzlich `gap` Meter vor der Front: gemessen werden Bremsweg,
## größte Verzögerung und ob es davor zum Stehen kommt.
func _brake(net: TrafficNet, kind: String, hard: float) -> void:
	var lane := -1
	for i in net.road_lanes():
		if net.length[i] > 150.0 and net.next[i].size() > 0 and net.speed[i] >= 10.0:
			lane = i
			break
	if lane < 0:
		ok(false, "lange Straße gefunden")
		return
	var sim := TrafficSim.new()
	sim.setup(net, 5)
	sim.hour = 3.0
	sim.enabled_density = 0.0
	sim.viewer = Vector2(1.0e5, 1.0e5)
	var v: TrafficVeh = null
	for k in 20:
		v = sim._try_place(lane, 8.0, kind)
		if v != null:
			break
	ok(v != null, "%s steht auf Spur %d" % [kind, lane])
	if v == null:
		return
	for i in int(30.0 / B.STEP):
		sim.step(B.STEP)
		sim.events.clear()
		if v.speed >= 9.5 and v.s > 30.0 and v.s < 110.0 and sim._curve_limit(v) > 90.0:
			break
	var v0 := v.speed
	ok(v0 >= 9.0, "%s fährt mit Tempo (%.1f m/s)" % [kind, v0])
	var gap := 52.0
	var at := v.s + v.hl + gap + 0.4
	var op := net.pos_at(lane, at)
	var od := net.dir_at(lane, at)
	var dummy := {"pos": op, "dir": od, "hl": 0.4, "hw": 0.4, "kind": "player"}
	var rs0 := v.rs
	var prev := v.speed
	var max_dec := 0.0
	var first_dec := -1.0
	for i in int(30.0 / B.STEP):
		sim.obstacles = [dummy]
		sim.step(B.STEP)
		sim.events.clear()
		if v.block_kind == "player":
			max_dec = maxf(max_dec, (prev - v.speed) / B.STEP)
		if first_dec < 0.0 and prev - v.speed > 0.05:
			first_dec = v.rs - rs0
		prev = v.speed
	var travelled := v.rs - rs0
	var gap_end := TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw, op, od, 0.4, 0.4)
	print("  %s: %.1f m/s, Bremsweg %.1f m (Bremsbeginn nach %.1f m), größte Verzögerung %.2f m/s², Rest %.1f m" % [kind, v0, travelled, first_dec, max_dec, gap_end])
	ok(v.speed < 0.05 and gap_end > 0.3, "%s steht vor dem Hindernis (Abstand %.1f m)" % [kind, gap_end])
	ok(travelled >= v0 * v0 / (2.0 * hard) - 0.5, "Weg nicht kürzer als bei Vollbremsung (%.1f m)" % (v0 * v0 / (2.0 * hard)))
	ok(max_dec <= hard + 0.05, "Verzögerung höchstens %.1f m/s² (gemessen %.2f)" % [hard, max_dec])
	if kind == "bus":
		ok(travelled >= 12.0 and travelled <= 60.0 and first_dec >= 0.0, "Bus braucht 12 bis 60 m (%.1f m), nicht 4" % travelled)
		ok(max_dec <= 2.3, "Bus bremst bequem (höchstens 2,3 m/s², gemessen %.2f)" % max_dec)


## Ein Hindernis taucht nur 14 m vor einem fahrenden Bus auf: er kann nicht mehr halten (Bremsweg und Reaktionszeit), der
## Zusammenstoß mit Tempo ist möglich; Rammen bleibt also wirksam (`impact` bekommt ein Tempo über null).
func _sudden(net: TrafficNet) -> void:
	var lane := -1
	for i in net.road_lanes():
		if net.length[i] > 150.0 and net.next[i].size() > 0 and net.speed[i] >= 10.0:
			lane = i
			break
	var sim := TrafficSim.new()
	sim.setup(net, 5)
	sim.hour = 3.0
	sim.enabled_density = 0.0
	sim.viewer = Vector2(1.0e5, 1.0e5)
	var v: TrafficVeh = null
	for k in 20:
		v = sim._try_place(lane, 8.0, "bus")
		if v != null:
			break
	for i in int(30.0 / B.STEP):
		sim.step(B.STEP)
		sim.events.clear()
		if v.speed >= 9.5 and v.s > 30.0 and v.s < 110.0 and sim._curve_limit(v) > 90.0:
			break
	var at := v.s + v.hl + 14.0
	var op := net.pos_at(lane, at)
	var od := net.dir_at(lane, at)
	var dummy := {"pos": op, "dir": od, "hl": 0.4, "hw": 0.4, "kind": "player"}
	var hit_speed := -1.0
	for i in int(6.0 / B.STEP):
		sim.obstacles = [dummy]
		sim.step(B.STEP)
		sim.events.clear()
		if TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw, op, od, 0.4, 0.4) < 0.0:
			hit_speed = v.speed
			break
	ok(hit_speed > 3.0, "bei 14 m Abstand reicht der Bremsweg nicht: Aufprall mit %.1f m/s" % hit_speed)


func _scene() -> void:
	var gs := root.get_node("GameState")
	gs.save_path = "user://check_buses_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic", "nocustomers": "1", "nopatrol": "1", "hour": "9.0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	var tr = main.systems.get("traffic")
	ok(tr != null and tr.enabled and tr.bus_pax != null, "Verkehr mit Fahrgast-System")
	if tr == null or tr.bus_pax == null:
		return
	var sim: TrafficSim = tr.sim
	# vorhandene Busse wegnehmen, einen eigenen kurz vor die Haltestelle setzen
	for v in sim.vehicles.duplicate():
		if v.kind == "bus":
			sim.remove_vehicle(v, "check")
	tr.bus_pax.force_near = true
	tr.bus_pax.force_site_near = true
	tr.bus_pax.force_wait = 2
	tr.bus_pax.force_out = 2
	var bus: TrafficVeh = null
	for bi in sim.net.buses.size():
		if sim._spawn_bus(bi, 0.0):
			for v in sim.vehicles:
				if v.kind == "bus":
					bus = v
			break
	ok(bus != null and not bus.stops.is_empty(), "Bus steht auf seiner Linie")
	if bus == null:
		return
	bus.pax_aboard = 5
	bus.rs = float(bus.stops[0]) - bus.hl - 20.0
	sim._locate(bus)
	sim._pose(bus)
	bus.prev_pos = bus.pos
	bus.prev_dir = bus.dir
	sim.viewer = bus.pos
	var max_open := 0.0
	var opened_while_moving := false
	var door_closed_at_end := false
	var saw_wait := 0
	var t := 0
	var left_dwell := false
	var max_age := 0.0
	var peak_figs := 0
	var idle_seen := 0
	ok(tr.bus_pax.sites.size() >= 3, "Haltestellen für Dauerwartende gefunden (%d)" % tr.bus_pax.sites.size())
	while t < 60 * 50 and not left_dwell:
		await physics_frame
		t += 1
		sim.viewer = bus.pos
		var body = tr.bodies.get(bus.id)
		if body != null:
			var o: float = body.door_open()
			max_open = maxf(max_open, o)
			if o > 0.3 and bus.speed > 0.5:
				opened_while_moving = true
		saw_wait = maxi(saw_wait, tr.bus_pax.count())
		if t <= 3:
			idle_seen = maxi(idle_seen, tr.bus_pax.count())      # noch vor dem Bus (er ist 20 m weg)
		for rec in tr.bus_pax.recs:
			max_age = maxf(max_age, float(rec["life"]))
		if bus.state == "dwell":
			bus.dwell = bus.dwell   # nichts
		if t > 60 and bus.state == "drive" and bus.next_stop > 0:
			left_dwell = true
	await create_timer_frames(90)
	var b2 = tr.bodies.get(bus.id)
	door_closed_at_end = b2 == null or b2.door_open() < 0.05
	var st: Dictionary = tr.bus_pax.stats
	print("  Statistik: ", st, ", an Bord ", bus.pax_aboard, ", Frames ", t)
	ok(max_open > 0.9, "Türen gehen ganz auf (%.2f)" % max_open)
	ok(not opened_while_moving, "Türen nie offen bei fahrendem Bus")
	ok(door_closed_at_end, "Türen schließen wieder")
	ok(int(st["waited"]) >= 2, "Wartende standen an der Haltestelle (%d)" % int(st["waited"]))
	ok(int(st["alighted"]) >= 1, "Fahrgäste stiegen aus (%d)" % int(st["alighted"]))
	ok(int(st["boarded"]) >= 1, "Fahrgäste stiegen ein (%d)" % int(st["boarded"]))
	ok(max_age < 60.0, "keine Figur hing länger als 60 s (%.1f s)" % max_age)
	ok(left_dwell, "Bus fuhr weiter")
	ok(idle_seen >= 1, "Wartende standen schon vor dem Bus da (%d)" % idle_seen)


func create_timer_frames(n: int) -> void:
	for i in n:
		await physics_frame

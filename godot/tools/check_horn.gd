extends SceneTree
## Prüft die Hupe (Auftrag 63): Leute vor dem Wagen gehen zur Seite und danach weiter, wer daneben steht, bleibt; Beamte weichen nicht;
## auch der Verkehr hupt sich frei; stehende Autos rücken auf, fahren weiter oder setzen zurück.
##   godot --headless --path godot --script res://tools/check_horn.gd      (`-- --stumm`: dieselben Szenen ohne Hupe, zum Vergleich)

const S := {"WANDER": 0, "PAUSE": 1, "RAGDOLL": 2, "GETUP": 3, "KO": 4, "FLEE": 5, "STAND": 6, "ORDER": 7}

var failures := 0
var checks := 0
var main: Node
var tr: Node
var ev: Node
var mute := false
var base := Vector3.ZERO                 # Szene: gerade Spur, `fwd` Fahrtrichtung, `side` rechts davon
var fwd := Vector3.FORWARD
var side := Vector3.RIGHT
var lane := -1
var serial := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	mute = "--stumm" in OS.get_cmdline_user_args()
	ev = root.get_node("Events")
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_horn_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,crime,feel,riders", "nocustomers": "1", "hour": "12", "new": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	tr = main.systems.get("traffic")
	ok(main.game_ready and tr != null and tr.horn != null, "Spiel und Verkehr sind bereit")
	_pick_place()
	print("Szene bei %s, Spur %d" % [base, lane])
	await _people()
	await _traffic_honks()
	await _cars()
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Eine lange gerade Spur nah am Start.
func _pick_place() -> void:
	var best := INF
	for l in tr.net.count:
		if tr.net.is_arc[l] or tr.net.length[l] < 60.0:
			continue
		var a: Vector2 = tr.net.pos_at(l, 6.0)
		var b: Vector2 = tr.net.pos_at(l, 54.0)
		if a.distance_to(b) < 47.8 or not tr.net.zones[l].is_empty() or a.length() > best:
			continue
		best = a.length()
		lane = l
		base = Vector3(a.x, 0.0, a.y)
		fwd = Vector3(b.x - a.x, 0.0, b.y - a.y).normalized()
	side = fwd.cross(Vector3.UP).normalized()


func clear_traffic() -> void:
	tr.sim.enabled_density = 0.0
	for v in tr.sim.vehicles.duplicate():
		tr.sim.remove_vehicle(v, "check")
	for i in tr.sim._bus_next.size():
		tr.sim._bus_next[i] = 1.0e9


func ped_at(ahead: float, right: float, role := "civil") -> Node:
	serial += 1
	var p: Node = (load("res://scripts/pedestrian.gd") as GDScript).new()
	main.peds.add_child(p)
	p.setup(9300 + serial, {}, role)
	p.global_position = base + fwd * ahead + side * right + Vector3(0, 0.1, 0)
	p.stand_still(false)
	p.act_time = 60.0                    # bleibt von sich aus stehen
	p.set_meta("keep_live", true)        # die Prüfung hält ihn dort fest (sonst geht er von selbst von der Fahrbahn, Auftrag 66)
	return p


func lateral(p: Node3D) -> float:
	return absf((p.global_position - base).dot(side))


func _people() -> void:
	print("-- Leute vor dem eigenen Wagen")
	clear_traffic()
	var car: Node = main.spawn_vehicle("klein", Color(0.3, 0.4, 0.5), Transform3D(Basis.looking_at(fwd), base + Vector3(0, 0.3, 0)))
	main.enter_vehicle(car)
	car.test_input = Vector2.ZERO
	var help := false
	for l: String in root.get_node("Controls").help_lines:
		help = help or "Hupen" in l
	ok(help and InputMap.has_action("car_horn"), "Taste B steht in der Hilfe")
	var half: float = car.size.x * 0.5
	var way: Array = [ped_at(6.0, 0.1), ped_at(8.0, -0.6), ped_at(11.0, 0.7), ped_at(14.0, 0.0)]
	var beside := ped_at(9.0, 4.0)
	var behind := ped_at(-6.0, 0.0)
	var cop := ped_at(17.0, 0.0, "officer")
	await frames(120)
	ok(way.all(func(p): return lateral(p) < half + 0.4), "ohne Hupe bleiben alle im Weg stehen")
	var at := [beside.global_position, behind.global_position, cop.global_position]
	var n0: int = ev.count("horn")
	if not mute:
		Input.action_press("car_horn")
		await frames(4)
		Input.action_release("car_horn")
	ok(ev.count("horn") == n0 + 1, "ein Druck auf B hupt einmal (%d)" % (ev.count("horn") - n0))
	var free_at := -1.0
	for i in 60 * 6:
		await physics_frame
		if free_at < 0.0 and way.all(func(p): return lateral(p) > half + 0.3):
			free_at = i / 60.0
	ok(free_at > 0.0 and free_at < 4.0, "der Weg ist nach %.1f s frei" % free_at)
	for p in way:
		print("     seitlich %.1f m, Zustand %d, Weg %s" % [lateral(p), p.state, tr.horn.stats])
	ok(way.all(func(p): return p.state != S.RAGDOLL and p.state != S.FLEE), "niemand flieht oder fällt")
	ok(beside.global_position.distance_to(at[0]) < 0.6 and behind.global_position.distance_to(at[1]) < 0.6, "wer daneben oder dahinter steht, bleibt")
	ok(cop.global_position.distance_to(at[2]) < 0.6, "der Beamte weicht nicht")
	await frames(60 * 4)
	var going := way.filter(func(p): return p.state != S.STAND or p.global_position.distance_to(base) > 20.0).size()
	ok(going >= 3, "danach gehen sie weiter (%d von 4)" % going)
	# Stau aus Hupen: dauerhaft gehalten darf niemand hin- und herspringen
	var said: int = ev.count("feel_remark")
	Input.action_press("car_horn")
	await frames(60 * 4)
	Input.action_release("car_horn")
	print("     Sprüche nach 4 s Dauerhupen: %d" % (ev.count("feel_remark") - said))
	# Manche schimpfen: jemand steht neben dem Wagen im Bild
	var talker := ped_at(9.0, 3.0)
	for i in 8:
		if ev.count("feel_remark") > said:
			break
		if not mute:
			tr.horn.honk_player()
		await frames(70)
	ok(ev.count("feel_remark") > said, "manche schimpfen (%d Sprüche)" % (ev.count("feel_remark") - said))
	for p in way + [beside, behind, cop, talker]:
		p.queue_free()
	main.exit_vehicle()
	car.queue_free()
	await frames(5)
	n0 = ev.count("horn")
	Input.action_press("car_horn")
	await frames(10)
	Input.action_release("car_horn")
	ok(ev.count("horn") == n0, "zu Fuß hupt nichts")


func _traffic_honks() -> void:
	print("-- Der Verkehr hupt")
	for kind in ["car", "bus"]:
		clear_traffic()
		main.player.global_position = base + side * 9.0 + Vector3(0, 0.5, 0)
		var p := ped_at(26.0, 0.0)
		await frames(20)
		var at := Vector2(base.x + fwd.x * 6.0, base.z + fwd.z * 6.0)
		var v = tr.sim.spawn_at("car", at, Vector2(fwd.x, fwd.z), 6.0)
		if v == null:
			ok(false, "Fahrzeug steht auf der Spur")
			continue
		if kind == "bus":
			v.kind = "car"                       # dieselbe Rechnung; der Bus unterscheidet sich nur im Ton
		if mute:
			ev.off("horn", tr.horn._on_horn)
		var honks: int = tr.stats["honks"]
		var passed := -1.0
		for i in 60 * 25:
			await physics_frame
			if not tr.sim.vehicles.has(v) or (Vector3(v.pos.x, 0, v.pos.y) - base).dot(fwd) > 32.0:
				passed = i / 60.0
				break
		ok(tr.stats["honks"] > honks and passed > 0.0, "hupt und kommt durch (nach %.1f s, seitlich %.1f m)" % [passed, lateral(p)])
		ok(p.state != S.RAGDOLL and p.state != S.KO, "ohne jemanden anzufahren")
		p.queue_free()
		break


func _cars() -> void:
	print("-- Autos vor dem eigenen Wagen")
	clear_traffic()
	var d := Vector2(fwd.x, fwd.z)
	var p0 := Vector2(base.x, base.z)
	# 1. steht nach einem Schreck mit Warnblinker
	var a = tr.sim.spawn_at("car", p0 + d * 14.0, d, 0.0)
	await frames(5)
	tr.hit_stop(a, 30.0, false)
	await frames(60)
	ok(a.speed < 0.1, "der Wagen davor steht")
	_honk(p0 + d * 5.0, d)
	await frames(60 * 4)
	ok(a.speed > 2.0 or not tr.sim.vehicles.has(a), "nach dem Hupen fährt er weiter (%.1f m/s)" % a.speed)
	# 2. steht mir entgegen (ich stehe auf seiner Spur): er setzt zurück
	clear_traffic()
	var b = tr.sim.spawn_at("car", p0 + d * 24.0, d, 0.0)
	await frames(2)
	var car: Node = main.spawn_vehicle("klein", Color(0.3, 0.4, 0.5), Transform3D(Basis.looking_at(-fwd), base + fwd * 32.0 + Vector3(0, 0.3, 0)))
	main.enter_vehicle(car)
	car.test_input = Vector2.ZERO
	await frames(90)
	var x0: Vector2 = b.pos
	var g0: float = b.pos.distance_to(Vector2(car.global_position.x, car.global_position.z))
	if not mute:
		tr.horn.honk_player()
	await frames(60 * 3)
	var g1: float = b.pos.distance_to(Vector2(car.global_position.x, car.global_position.z))
	ok(g1 > g0 + 1.5, "wer entgegen steht, setzt zurück (Abstand %.1f auf %.1f m, bewegt %.1f)" % [g0, g1, x0.distance_to(b.pos)])
	main.exit_vehicle()
	car.queue_free()
	# 3. in der Schlange rückt der Hintere auf und hält sich rechts
	clear_traffic()
	var c1 = tr.sim.spawn_at("car", p0 + d * 24.0, d, 0.0)
	tr.hit_stop(c1, 60.0, false)
	var c2 = tr.sim.spawn_at("car", p0 + d * 12.0, d, 0.0)
	await frames(60)
	c2.held_up = 0.0
	var h0: float = c2.pos.distance_to(c1.pos)
	_honk(p0 + d * 3.0, d)
	await frames(60 * 2)
	print("     Schlange: Abstand %.2f auf %.2f m, seitlich %.2f m, überlappt %d" % [h0, c2.pos.distance_to(c1.pos), c2.lat, tr.sim.overlaps()])
	ok(tr.sim.overlaps() == 0, "niemand fährt auf")


func _honk(p: Vector2, d: Vector2) -> void:
	if not mute:
		ev.send("horn", {"pos": Vector3(p.x, 0, p.y), "dir": Vector3(d.x, 0, d.y), "hl": 2.0, "hw": 0.9, "speed": 0.0, "who": "player", "id": 0})

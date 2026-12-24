extends SceneTree
## Prüft den Bus als Tatort und als Beute (Auftrag 67): Schüsse durch die Scheibe auf Fahrgast und Fahrer, Alarm (halten, Türen auf, alle
## hinaus, Weiterfahrt), herrenloser Bus (Räumung), Übernahme von draußen und von innen, Fahren, Türen, Aussteigen, Spielstand, Feuer.
##   godot --headless --fixed-fps 60 --path godot --script tools/check_bus_drive.gd [-- --nur=fahrgast|fahrer|raeumen|aussen|innen|fahren|folgen]

var failures := 0
var checks := 0
var main: Node
var ride
var player
var traffic
var sim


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
	gs.save_path = "user://check_bus_drive_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,transit,impact,crime,carjack,carfire", "nocustomers": "1", "nopatrol": "1", "hour": "13.0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	player = main.player
	ride = main.systems.get("transit")
	traffic = main.systems.get("traffic")
	sim = traffic.sim
	ok(main.game_ready and ride != null, "Spiel bereit")
	main.day_night.running = false
	sim.enabled_density = 0.0
	var only := _arg("nur").split(",", false)
	for part: String in ["fahrgast", "fahrer", "raeumen", "aussen", "innen", "fahren", "folgen"]:
		if (only.is_empty() or part in only) and has_method("_part_" + part):
			print("— ", part)
			await call("_part_" + part)
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	gs.delete_save()
	quit(1 if failures > 0 else 0)


# ------------------------------------------------------------------------------------------------ Hilfen

func wait(sec: float) -> void:
	for i in int(sec * 60.0):
		await physics_frame


func until(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await physics_frame
	return cond.call()


## Ein einzelner Bus der ersten Linie auf freier Strecke, `before` Meter vor dem ersten Halt; der Spieler steht `side` m rechts daneben.
func bus_on_road(before := 60.0, side := 5.0, moving := false):
	player.global_position = Vector3(0, 0.3, 0) if ride.vehicle == null else player.global_position
	for v in sim.vehicles.duplicate():
		sim.remove_vehicle(v, "check")
	await physics_frame
	if not await line_bus():
		return null
	var bus = null
	for v in sim.vehicles:
		if v.kind == "bus":
			bus = v
	bus.rs = float(bus.stops[0]) - bus.hl - before
	bus.pax_aboard = 14
	sim._locate_light(bus)
	sim._pose(bus)
	bus.prev_pos = bus.pos
	bus.prev_dir = bus.dir
	bus.speed = 8.0 if moving else 0.0
	stand_beside(bus, side)
	await until(func(): return bus.node != null and is_instance_valid(bus.node), 5.0)
	stand_beside(bus, side)
	await until(func(): return bus.node.transit.riders != null and bus.node.transit.riders.figures() >= bus.node.transit.riders.count(), 4.0)
	return bus


## Ein Bus der ersten Linie am Anfang seiner Strecke. Steht dort noch jemand, einen Augenblick später.
func line_bus() -> bool:
	var got := await until(func():
		sim.viewer = Vector2(1.0e5, 1.0e5)
		return sim._spawn_bus(0, 0.0), 8.0)
	if not got:
		ok(false, "ein Bus kommt auf die Strecke")
	return got


func stand_beside(bus, side: float) -> void:
	var r: Vector2 = TrafficNet.right_of(bus.dir)
	var p: Vector2 = bus.pos + r * side
	player.global_position = Vector3(p.x, 0.25, p.y)
	player.velocity = Vector3.ZERO


## Schuss von rechts durch die Scheibe auf die Figur `fig`.
func shoot(fig: Node3D, damage: float) -> Dictionary:
	var sp = fig.get_node("Treffbar")
	var chest: Vector3 = sp.chest()
	var from: Vector3 = chest + (player.global_position + Vector3(0, 1.5, 0) - chest).normalized() * 3.0
	return sp.take_shot((chest - from).normalized(), damage, from, chest)


## Ein echter Schuss (Strahl durch das Blech auf Figuren, wie aus der Waffe) von rechts auf `fig`, gleich neben dem Wagen `bus`: Schräg von
## weiter weg steht je nach Augenblick ein Baum oder Mast am Straßenrand in der Schusslinie.
func real_shot(fig: Node3D, bus = null) -> Dictionary:
	var to: Vector3 = fig.get_node("Treffbar").chest()
	var from := Vector3(player.global_position.x, to.y, player.global_position.z)
	if bus != null:
		var r: Vector2 = TrafficNet.right_of(bus.dir)
		var off: float = 2.6 - (Vector2(to.x, to.z) - bus.pos).dot(r)      # Wand bei rund 1,3 m
		from = to + Vector3(r.x, 0.0, r.y) * off
	if _bus() != null:                                   # am Steuer: von rechts draußen
		from = to + _bus().global_transform.basis.x * 5.0
	return load("res://scripts/weapons/shot.gd").cast(main.get_world_3d().direct_space_state, from, (to - from).normalized(), 30.0, [player.get_rid()])


func fled_count() -> int:
	var n := 0
	for r in traffic.bus_pax.recs:
		if r["mode"] == "fled" or r.has("fled"):
			n += 1
	return n


# ------------------------------------------------------------------------------------------------ Teil 1: der Bus im Verkehr

func _part_fahrgast() -> void:
	var bus = await bus_on_road(110.0, 4.5, true)
	ok(bus != null, "Bus fährt auf der Strecke")
	var t = bus.node.transit
	var n0: int = t.riders.count()
	ok(n0 >= 6 and t.riders.figures() == n0, "%d Fahrgäste sitzen darin" % n0)
	var before: int = traffic.bus_pax.stats["fled"]
	var r0: Dictionary = t.riders.recs[0]
	var v0: float = bus.speed
	var line: Dictionary = real_shot(r0["fig"], bus)
	ok(not line.is_empty() and line.has("entry") and line["collider"].get("host") == t, "eine Kugel kommt durch das Blech und trifft jemanden darin")
	var hit: Dictionary = shoot(r0["fig"], 500.0)
	ok(bool(hit.get("killed", false)), "Schuss tötet einen Fahrgast")
	ok(bus.alarm and bus.hazard, "Notbremse: Alarm und Warnblinker")
	var t0 := Engine.get_physics_frames()
	ok(await until(func(): return bus.speed < 0.05, 6.0), "Bus steht nach %.1f s aus %.1f m/s" % [(Engine.get_physics_frames() - t0) / 60.0, v0])
	stand_beside(bus, 9.0)
	ok(await until(func(): return t.door > 0.95, 4.0), "Türen offen, auch auf der Strecke")
	ok(await until(func(): return t.riders.living() == 0, 14.0), "alle Lebenden sind draußen (noch drin: %d), tot an Bord %d" % [t.riders.living(), t.riders.dead_count()])
	var out: int = int(traffic.bus_pax.stats["fled"]) - before
	ok(out == n0 - 1, "%d von %d stehen als Passanten draußen" % [out, n0 - 1])
	var run := 0
	for r in traffic.bus_pax.recs:
		if r["mode"] == "fled" and is_instance_valid(r["ped"]) and r["ped"].state == load("res://scripts/pedestrian.gd").State.FLEE:
			run += 1
	ok(run >= maxi(2, out / 3), "%d davon rennen" % run)
	ok(await until(func(): return not bus.alarm, 32.0), "nach der Angst ist der Alarm vorbei")
	ok(await until(func(): return bus.speed > 2.0, 14.0), "der Fahrer fährt weiter (%.1f m/s, Türen %.2f, Warnblinker %s)" % [bus.speed, t.door, bus.hazard])
	ok(t.door < 0.01 and t.riders.dead_count() == 1, "Türen zu, der Tote bleibt an Bord")


func _part_fahrer() -> void:
	var bus = await bus_on_road(110.0, 5.0, true)
	var t = bus.node.transit
	ok(t.has_driver() and t._driver != null, "Fahrer sitzt am Steuer")
	shoot(t._driver, 20.0)
	ok(t.has_driver(), "verletzt, aber am Leben")
	ok(await until(func(): return bus.speed < 0.05, 6.0), "er hält an")
	stand_beside(bus, 9.0)
	ok(await until(func(): return bool(t.driver_state.get("gone", false)), 5.0), "er verlässt den Platz")
	ok(await until(func(): return t.riders.living() == 0, 12.0), "alle hinaus")
	ok(bus.state == "wreck" and bus.no_driver and t.door > 0.95, "Bus steht herrenlos mit offenen Türen (%s)" % bus.state)
	bus = await bus_on_road(110.0, 5.0, true)
	t = bus.node.transit
	var p0: Vector2 = bus.pos
	shoot(t._driver, 500.0)
	ok(not t.has_driver() and bus.no_driver, "Fahrer tot")
	ok(await until(func(): return bus.state == "wreck", 10.0), "der Bus rollt aus (%.1f m)" % p0.distance_to(bus.pos))
	stand_beside(bus, 9.0)
	ok(await until(func(): return t.door > 0.95, 4.0) and bus.hazard, "Türen offen, Warnblinker an")


func _part_raeumen() -> void:
	var bus = await bus_on_road(110.0, 5.0)
	shoot(bus.node.transit._driver, 500.0)
	await until(func(): return bus.state == "wreck", 6.0)
	bus.wreck_age = 74.0
	bus.ride_lock = true
	sim.viewer = Vector2(1.0e4, 1.0e4)
	player.global_position = Vector3(bus.pos.x + 160.0, 0.3, bus.pos.y)
	await wait(2.5)
	ok(sim.vehicles.has(bus), "nicht geräumt, solange der Spieler an Bord ist")
	bus.ride_lock = false
	ok(await until(func(): return not sim.vehicles.has(bus), 8.0), "ohne Spieler geräumt")


# ------------------------------------------------------------------------------------------------ Teil 2: der Bus des Spielers

func _bus():
	return main.current_vehicle


func press_e() -> void:
	for on in [true, false]:
		var e := InputEventAction.new()
		e.action = "interact"
		e.pressed = on
		Input.parse_input_event(e)
		await physics_frame
		await physics_frame


## Stellt den Spieler vor die vordere Tür, Blick hinein.
func at_front_door(t, out := 1.0) -> void:
	var p: Vector3 = t.to_world(Vector3(float(t.lay["hw"]) + out, 0.0, float(t.lay["doors"][0])), t.phys)
	player.global_position = Vector3(p.x, 0.25, p.z)
	player.velocity = Vector3.ZERO
	var d: Vector3 = t.to_world(Vector3(0, 0, float(t.lay["doors"][0])), t.phys) - player.global_position
	player.rotation.y = atan2(-d.x, -d.z)


func _part_aussen() -> void:
	main.systems["carjack"].forced_type = "scared"         # ein Wütender zöge den Spieler mitten in der Prüfung wieder heraus
	# herrenlos: E an der Tür
	var bus = await bus_on_road(110.0, 5.0)
	var t = bus.node.transit
	shoot(t._driver, 500.0)
	shoot(t.riders.recs[2]["fig"], 500.0)
	await until(func(): return bus.state == "wreck" and t.door > 0.9, 8.0)
	at_front_door(t)
	await wait(0.5)
	ok(player.focus_target == bus.node and bus.node.interact_hint(player) == "E  Bus übernehmen", "Hinweis an der Tür: „%s“ (Ziel %s)" % [bus.node.interact_hint(player), player.focus_target])
	var crimes := []
	var hear := func(d: Dictionary) -> void: crimes.append(String(d.get("kind", "")))
	root.get_node("Events").on("crime", hear)
	await press_e()
	await wait(0.3)
	var b = _bus()
	ok(b != null and b.model_name == "bus_solo" and not sim.vehicles.has(bus), "Spieler sitzt am Steuer, aus dem Verkehr ist der Bus weg")
	if b == null:
		return
	ok(b.cabin == t and is_instance_valid(t), "derselbe Wagen, derselbe Innenraum")
	ok(t.riders.dead_count() == 1 and bool(t.driver_state["dead"]), "die Toten sind noch an Bord")
	var line: Dictionary = real_shot(t.riders.recs.filter(func(r): return r["mode"] == "dead")[0]["fig"])
	ok(line.has("entry") and line["entry"]["collider"] == b and line["collider"].get("host") == t, "auch im fahrbaren Bus trifft die Kugel durch das Blech")
	ok("car_theft" in crimes, "als Autodiebstahl gemeldet (%s)" % [crimes])
	root.get_node("Events").off("crime", hear)
	ok(await until(func(): return t.riders.living() == 0, 14.0), "die letzten Fahrgäste sind hinaus")
	main.exit_vehicle()
	await wait(0.3)
	b.queue_free()
	# mit Fahrer: er wird herausgezogen
	bus = await bus_on_road(110.0, 5.0)
	t = bus.node.transit
	bus.halt = 4.5
	bus.halt_hold = 30.0
	await until(func(): return bus.speed < 0.05, 4.0)
	bus.speed = 0.0
	at_front_door(t)
	main.systems.get("crime").armory.give("pistol")
	await wait(0.2)
	var hint: String = bus.node.interact_hint(player)
	print("    Hinweis mit Fahrer: „%s“, Türen %.2f" % [hint, t.door])
	var body = bus.node
	if hint != "E  Fahrer herausziehen":
		main.systems.get("crime").armory.draw("")
		await wait(0.2)
		hint = body.interact_hint(player)
	ok(hint == "E  Fahrer herausziehen", "mit lebendem Fahrer: „%s“" % hint)
	var before := get_nodes_in_group("pedestrians")
	body.interact(player)
	await wait(0.2)
	b = _bus()
	ok(b != null and bool(t.driver_state.get("gone", false)) and get_nodes_in_group("pedestrians").any(func(p): return not p in before and p.global_position.distance_to(player.global_position) < 8.0), "Bus genommen, der Fahrer steht draußen")
	await wait(1.0)
	if b != null:
		main.exit_vehicle()
		await wait(0.2)
		b.queue_free()


func _part_innen() -> void:
	main.systems["carjack"].forced_type = "scared"
	var bus = await bus_on_road(110.0, 5.0)
	var t = bus.node.transit
	ride._enter(t, Vector3(0.0, float(t.lay["floor"]), 3.2))
	await wait(0.3)
	ok(ride.vehicle == t, "Spieler ist an Bord")
	ride.lp = Vector3(0.05, ride.lp.y, 1.4)
	await wait(0.1)
	ok(ride.hint(player) == "E  Fahrer hinauswerfen", "vorn: „%s“" % ride.hint(player))
	ride.use(player)
	ok(await until(func(): return bool(t.driver_state.get("gone", false)), 10.0), "der Fahrer verlässt den Bus")
	ride.lp = Vector3(0.05, ride.lp.y, 1.4)
	await wait(0.1)
	ok(ride.hint(player) == "E  Bus übernehmen", "dann: „%s“" % ride.hint(player))
	ride.use(player)
	await wait(0.3)
	var b = _bus()
	ok(b != null and ride.vehicle == null and player.ride == null, "vom Gang ans Steuer")
	if b == null:
		return
	# zu Fuß in den eigenen Bus und wieder ans Steuer
	await until(func(): return t.riders.living() == 0, 14.0)
	main.exit_vehicle()
	await wait(0.3)
	var q: Vector3 = b.to_local(player.global_position)
	ok(q.x > 1.4 and absf(q.z + 6.0 - 1.36) < 0.6 and player.active, "ausgestiegen neben der vorderen Tür (%.2f, %.2f, %.2f)" % [q.x, q.y, q.z])
	b.doors_open = true
	await until(func(): return t.door > 0.95, 3.0)
	at_front_door(t, 1.3)
	Input.action_press("move_forward")
	var got := await until(func(): return ride.vehicle == t, 4.0)
	Input.action_release("move_forward")
	if not got:
		var c: KinematicCollision3D = player.get_last_slide_collision()
		print("    nicht drin: Gang ", t.to_lane(player.global_position, t.phys), " Türen ", t.door, " Tempo ", t.speed, " Seite ", t.door_side, " Modus „", main.player_mode(), "“ ", main.busy_scene, " ",
			player.can_act(), " Berührung ", c.get_collider() if c != null else null)
	ok(got, "zu Fuß durch die offene Tür in den eigenen Bus")
	if got:
		ride.lp = Vector3(0.05, ride.lp.y, 1.4)
		await wait(0.2)
		ok(ride.hint(player) == "E  Ans Steuer", "vorn: „%s“" % ride.hint(player))
		ride.use(player)
		await wait(0.3)
		ok(_bus() == b, "wieder am Steuer")
	if _bus() != null:
		main.exit_vehicle()
	await wait(0.2)
	b.queue_free()


func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


var own_rs := 0.0
var own_start := Transform3D.IDENTITY


## Ein fahrender Linienbus auf derselben Strecke bei `rs`.
func follower(rs: float):
	if not await line_bus():
		return null
	var v = sim.vehicles.back()
	v.rs = rs
	sim._locate_light(v)
	sim._pose(v)
	v.snap_pose()
	v.speed = 7.0
	return v


## Ein leerer Bus auf der Straße, der Spieler am Steuer.
func own_bus(before := 110.0):
	var bus = await bus_on_road(before, 5.0)
	var t = bus.node.transit
	for r in t.riders.recs.duplicate():
		t.riders._free_figure(r)
		t.riders.recs.erase(r)
	t.leave_driver()
	bus.no_driver = true
	own_rs = bus.rs
	own_start = bus.node.global_transform
	var b = traffic.take_bus(bus.node)
	await wait(1.0)
	return b


func _part_fahren() -> void:
	var b = await own_bus()
	ok(b != null and b.contacts == 4 and absf(b.global_position.y) < 0.12, "steht auf vier Rädern (y %.3f)" % b.global_position.y)
	ok(b._shown.get_surface_count() == 2 and b.car_damage.glass.pane_count() > 5, "%d Scheiben" % b.car_damage.glass.pane_count())
	b.test_input = Vector2(0, 0)
	b.test_brake = 1.0
	await until(func(): return absf(b.forward_speed()) < 0.05, 6.0)
	b.test_brake = 0.0
	b.toggle_doors()
	ok(await until(func(): return b.cabin.door > 0.95, 3.0), "Türen auf mit O")
	b.toggle_doors()
	await until(func(): return b.cabin.door < 0.02, 3.0)
	b.toggle_doors()
	b.test_input = Vector2(1, 0)
	var t0 := Engine.get_physics_frames()
	var tilt := 0.0
	await until(func(): return b.forward_speed() > 8.33, 20.0)
	print("    ", b.global_position, " v ", b.forward_speed(), " Gang ", b.gear, " Räder ", b.contacts, " berührt ", b.get_colliding_bodies())
	var t30 := (Engine.get_physics_frames() - t0) / 60.0
	ok(t30 > 3.0 and t30 < 14.0, "0 auf 30 km/h in %.1f s" % t30)
	ok(not b.doors_open and b.cabin.door < 0.05, "beim Anfahren schließen die Türen")
	b.toggle_doors()
	ok(not b.doors_open, "in Fahrt gehen sie nicht auf")
	b.test_input = Vector2(0.4, 1)
	var y0: float = b.rotation.y
	for i in 90:
		await physics_frame
		tilt = maxf(tilt, absf(rad_to_deg(b.roll_angle)))
	var turned: float = rad_to_deg(angle_difference(y0, b.rotation.y))
	ok(turned > 12.0, "lenkt nach links (%.0f° in 1,5 s)" % turned)
	ok(tilt < 8.0, "kippt nicht (höchstens %.1f°)" % tilt)
	b.test_input = Vector2(0, 0)
	b.test_brake = 1.0
	var v0: float = b.forward_speed()
	var p0: Vector3 = b.global_position
	await until(func(): return absf(b.forward_speed()) < 0.2, 8.0)
	ok(p0.distance_to(b.global_position) < 25.0, "bremst aus %.1f m/s in %.1f m" % [v0, p0.distance_to(b.global_position)])
	b.test_brake = 0.0
	var off := 0.0
	for w in b.wheel_views:
		off = maxf(off, absf(b.to_global(w.position).y - 0.48))
	ok(off < 0.25 and b.wheel_views[0].visible, "Räder stehen auf der Straße (Abweichung %.2f m)" % off)
	ok(b.cabin.draw[0].origin.distance_to(b.global_position) < 0.15, "der Wagen sitzt auf dem Fahrgestell")
	b.test_input = Vector2(-1, 0)
	await wait(2.5)
	ok(b.forward_speed() < -0.8, "fährt rückwärts (%.1f m/s)" % b.forward_speed())
	b.test_input = Vector2(0, 0)
	await wait(2.0)
	# Gegen ein stehendes Auto: schieben ja, hindurch nein
	b.test_input = Vector2(0, 0)
	b.linear_velocity = Vector3.ZERO
	b.global_transform = own_start
	await wait(0.5)
	var ahead: Vector3 = b.global_position - b.global_transform.basis.z * 16.0
	var car = main.spawn_vehicle("limousine", Color(0.5, 0.5, 0.55), Transform3D(b.global_transform.basis, ahead + Vector3(0, 0.1, 0)))
	await wait(0.6)
	b.test_input = Vector2(1, 0)
	var deep := 9.0
	for i in 260:
		await physics_frame
		var g: float = TrafficSim.obb_gap(flat(b.global_position), flat(-b.global_transform.basis.z).normalized(), b.size.z * 0.5, b.size.x * 0.5,
			flat(car.global_position), flat(-car.global_transform.basis.z).normalized(), car.size.z * 0.5, car.size.x * 0.5)
		deep = minf(deep, g)
	ok(deep < 0.1 and deep > -0.35, "schiebt ein Auto vor sich her, dringt nicht ein (%.2f m)" % deep)
	b.test_input = Vector2(0, 0)
	b.test_brake = 1.0
	await wait(2.0)
	car.queue_free()
	# Der Verkehr hält hinter ihm: ein Linienbus kommt von hinten
	b.linear_velocity = Vector3.ZERO
	b.global_transform = own_start
	await wait(0.5)
	var from_behind = await follower(own_rs - 45.0)
	var gap := 99.0
	for i in 900:
		await physics_frame
		gap = minf(gap, TrafficSim.obb_gap(from_behind.pos, from_behind.dir, from_behind.hl, from_behind.hw,
			flat(b.global_position), flat(-b.global_transform.basis.z).normalized(), b.size.z * 0.5, b.size.x * 0.5))
	ok(gap > 0.3 and gap < 12.0, "ein Linienbus von hinten hält Abstand (kleinster %.1f m, Tempo %.1f)" % [gap, from_behind.speed])
	sim.remove_vehicle(from_behind, "check")
	# Der Verkehr kennt ihn hält hinter dem Spielerbus
	ok(sim.obstacles.any(func(o): return absf(float(o["hl"]) - 6.0) < 0.2), "der Verkehr kennt ihn mit seinen 12 m")
	main.exit_vehicle()
	await wait(0.2)
	b.queue_free()


func _part_folgen() -> void:
	var b = await own_bus()
	# Glas
	var pane := -1
	for p in b.car_damage.glass.pane_count():
		var n: Vector3 = b.car_damage.glass.layout["panes"][p]["normal"]
		if n.x > 0.8 and not b.car_damage.glass.laminated(p):
			pane = p
			break
	var c: Vector3 = b.global_transform * b.car_damage.glass.center(pane)
	var dir: Vector3 = -b.global_transform.basis.x
	ok(b.glass_hit(c, dir), "Schuss durch die Scheibe")
	ok(b.car_damage.glass.damaged() and b._shown != null, "Scheibe gesprungen")
	for i in 5:
		b.glass_hit(c + Vector3(0, 0.03 * i, 0), dir)
	ok(b.car_damage.glass.level() == 2, "nach mehreren Treffern fällt sie heraus")
	# Beule
	b.take_hit(12.0, b.global_transform * Vector3(0.4, 1.0, -6.0), null)
	await process_frame
	await physics_frame
	ok(b.damage > 5.0 and b.lost_parts.is_empty() and b.cabin.mesh_of(0).mesh == b.body_mi.mesh, "Beule vorn, Schaden %.0f, nichts fällt ab" % b.damage)
	# Spielstand
	var e: Dictionary = load("res://scripts/saves/vehicle_state.gd").capture(b, main)
	e = JSON.parse_string(JSON.stringify(e))
	var pos: Vector3 = b.global_position
	main.exit_vehicle()
	await wait(0.2)
	b.queue_free()
	await wait(0.2)
	var b2 = load("res://scripts/saves/vehicle_state.gd").restore(e, main)
	await wait(1.0)
	ok(b2 != null and b2.global_position.distance_to(pos) < 0.8 and b2.cabin != null and b2.damage == e["damage"], "Spielstand: steht wieder da (%.2f m), mit Schaden" % b2.global_position.distance_to(pos))
	ok(b2.car_damage.glass.level() == 2 and not b2.cabin.has_driver(), "Scheiben wie vorher, niemand am Steuer")
	main._on_request_enter(b2)
	await wait(0.3)
	ok(main.current_vehicle == b2, "Wiedereinsteigen")
	# Feuer
	var fire = main.systems.get("carfire")
	fire.hurt_engine(b2, 9999.0, "player")
	var burnt := await until(func(): return main.current_vehicle == null and get_nodes_in_group("burn_wrecks").size() > 0, 12.0)
	ok(burnt and player.active, "Heckmotor zerstört: der Bus brennt als `BurningBus`, der Spieler steht draußen")
	ok(not is_instance_valid(b2) or b2.is_queued_for_deletion(), "das fahrbare Auto ist weg")

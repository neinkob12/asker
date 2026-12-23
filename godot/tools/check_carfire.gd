extends SceneTree
## Prüfung des Autobrands (Auftrag 56, System `carfire`; Beschreibung docs/autobrand.md):
##   godot --headless --path godot --fixed-fps 60 --script tools/check_carfire.gd
## Echte Welt mit Verkehr und Fahndung. Geschossen wird über `Shot.apply_world` wie im Spiel. Gemessen: Schüsse je Waffe bis zum Brand,
## Reihenfolge der Stufen, Zeiten, Fahrer und Fahrgäste, Schaden der Druckwelle, Kettenreaktion mit Obergrenze, Lichter, Wrack.

var failures := 0
var checks := 0
var main: Node
var fire: Node
var ev: Node
var gs: Node
var DefsC
var ShotC
var B


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	gs.delete_save()
	DefsC = load("res://scripts/weapons/weapon_defs.gd")
	ShotC = load("res://scripts/weapons/shot.gd")
	B = load("res://scripts/carfire/carfire_balance.gd")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,crime,wanted,carfire", "nocustomers": "1", "new": "1"}
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 6000:
		await process_frame
		guard += 1
	fire = main.systems["carfire"]
	gs.health = 100.0
	await _wait(0.5)
	await _test_counts()
	await _test_parked()
	await _test_own()
	await _test_traffic()
	await _test_bus()
	await _test_chain()
	await _test_crash()
	_test_cheats()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	gs.delete_save()
	quit(1 if failures > 0 else 0)


func _wait(sec: float) -> void:
	for i in int(sec * 60.0):
		await physics_frame


func _far_player(pos: Vector3) -> void:
	main.player.set_physics_process(false)
	main.player.global_position = pos


## Ein Schuss auf das Auto: `front` zielt auf die Haube, sonst auf die Tür.
func _shoot(node: Node3D, weapon: String, front: bool) -> void:
	var def: Dictionary = DefsC.get_def(weapon)
	for i in int(def.get("pellets", 1)):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			return
		var hit := {"collider": node, "position": node.to_global(Vector3(0.9, 0.7, -1.7 if front else 0.3)), "normal": node.global_transform.basis.x}
		ShotC.apply_world(hit, -node.global_transform.basis.x, def, null)


func _car(model: String, pos: Vector3):
	return main.spawn_vehicle(model, Color(0.6, 0.1, 0.1), Transform3D(Basis.IDENTITY, pos))


func _spot(i: int) -> Vector3:
	return Vector3(3000 + 40.0 * i, 0.0, 0.0)


func _test_counts() -> void:
	print("Schüsse bis zum Brand (Limousine, Tür / Motor)")
	var fb := StaticBody3D.new()
	fb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4000, 2, 400)
	cs.shape = bs
	fb.add_child(cs)
	fb.position = Vector3(4000, -1, 0)
	root.add_child(fb)
	await physics_frame
	var need := {"pistol": [15, 60], "revolver": [8, 35], "smg": [25, 90], "shotgun": [5, 20]}
	for weapon in need:
		var n: Array = []
		for front in [false, true]:
			var v = _car("limousine", _spot(0))
			await physics_frame
			var shots := 0
			while not v.burning and shots < 300:
				_shoot(v, weapon, front)
				shots += 1
			n.append(shots)
			v.queue_free()
			await physics_frame
		ok(n[0] <= need[weapon][1] and n[1] >= need[weapon][0] and n[1] < n[0], "%-8s %d Schüsse in die Tür, %d in den Motor" % [weapon, n[0], n[1]])
	fire.clear()


func _test_parked() -> void:
	print("Geparktes Auto: Stufen und Zeiten")
	var body = null
	for b in main.world.parked:
		if not is_instance_valid(b):
			continue
		body = b
		break
	var pos: Vector3 = body.global_position
	_far_player(pos + Vector3(0, 0, 30))
	ev.clear_history()
	var stages: Array = []
	var shots := 0
	while fire.fires.is_empty() and shots < 300:
		_shoot(body, "pistol", false)
		shots += 1
		var rec: Dictionary = fire.cars.get(body.get_instance_id(), {}) if is_instance_valid(body) else {}
		if not rec.is_empty() and not stages.has(rec["stage"]):
			stages.append(rec["stage"])
	ok(stages == [0, 1, 2] and fire.fires.size() == 1, "Rauch, dunkler Rauch, Feuer in dieser Reihenfolge (%s, %d Schüsse)" % [stages, shots])
	var v = fire.fires[0]["node"]
	ok(v.burning and v.global_position.distance_to(pos) < 0.3, "aus dem geparkten wird ein echtes, brennendes Auto an derselben Stelle (%.2f m)" % v.global_position.distance_to(pos))
	var t := 0.0
	var warn_at := -1.0
	while not v.has_exploded and t < 20.0:
		await physics_frame
		t += 1.0 / 60.0
		if warn_at < 0.0 and ev.count("vehicle_fire_warning") > 0:
			warn_at = t
	ok(absf(t - 8.0) < 0.5 and absf(t - warn_at - 3.0) < 0.3, "Explosion %.1f s nach dem Brand, Vorwarnung %.1f s vorher" % [t, t - warn_at])
	var top := 0.0
	for i in 60:
		await physics_frame
		top = maxf(top, v.global_position.y - pos.y)
	ok(top > 0.15 and top < 4.0, "das Wrack hebt ab (%.2f m)" % top)
	ok(v.wrecked and v.has_exploded and v.power_factor() < 0.6, "danach ist es ein Wrack")
	ok(ev.count("crime") >= 1 and ev.history.any(func(h): return h[0] == "crime" and h[1]["kind"] == "explosion"), "die Explosion wird als Verbrechen gemeldet")
	main._on_request_enter(v)
	ok(main.current_vehicle == null, "ins Wrack kann niemand einsteigen")
	ok(not v.obstacle_info().is_empty(), "der Verkehr sieht das Wrack als Hindernis")
	# Verschwinden
	_far_player(pos + Vector3(0, 0, 120))
	fire._clock += B.WRECK_LIFE + 1.0
	await _wait(0.6)
	ok(not is_instance_valid(v), "das Wrack verschwindet, wenn niemand mehr da ist")


func _test_own() -> void:
	print("Spieler am Steuer")
	fire.clear()
	gs.health = 100.0
	# rechtzeitig raus und weit weg
	var w = _car("coupe", _spot(5))
	main.enter_vehicle(w)
	w.test_input = Vector2(0, 0)
	w.ignite(true)
	await _wait(2.0)
	main.exit_vehicle()
	_far_player(_spot(5) + Vector3(0, 0, 20))
	gs.health = 100.0
	await _wait(7.0)
	ok(w.has_exploded and gs.health > 99.0, "20 m weg passiert dem Spieler nichts (Gesundheit %.0f)" % gs.health)
	# Schaden nach Abstand
	var dmg: Array = []
	for d in [2.5, 5.0, 8.0]:
		var c = _car("klein", _spot(7))
		await physics_frame
		_far_player(_spot(7) + Vector3(d, 0.2, 0))
		gs.down = false                    # 2,5 m sind seit Auftrag 66 tödlich
		gs.health = 100.0
		c._explode()
		dmg.append(100.0 - gs.health)
		c.queue_free()
		await _wait(0.2)
	ok(dmg[0] > dmg[1] and dmg[1] > 0.0 and dmg[2] < 1.0, "Druckwelle zu Fuß: 2,5 m %.0f, 5 m %.0f, 8 m %.0f Schaden" % dmg)
	gs.down = false
	gs.health = 100.0
	var v = _car("coupe", _spot(3))
	main.enter_vehicle(v)
	v.test_input = Vector2(0, 0)
	v.ignite(true)
	await _wait(0.5)
	ok(fire._alert.visible and String(fire._alert.text).contains("BRENNT"), "Warnung im Bild: „%s“" % fire._alert.text)
	await _wait(8.0)
	ok(v.has_exploded and gs.health <= 5.0, "wer sitzen bleibt, überlebt nicht (Gesundheit %.0f)" % gs.health)
	gs.down = false
	gs.health = 100.0
	if main.current_vehicle != null:
		main.exit_vehicle()
	await _wait(0.5)
	gs.health = 100.0
	fire.clear()


func _test_traffic() -> void:
	print("Auto im Verkehr")
	_far_player(main.spawn_point)
	var traffic: Node = main.systems["traffic"]
	var body = traffic.spawn_standing_car(main.spawn_point)
	ok(body != null, "ein Auto des Verkehrs steht bereit")
	if body == null:
		return
	traffic.sim.vehicles[traffic.sim.vehicles.find(body.veh)].state = "drive"
	var shots := 0
	while fire.fires.is_empty() and shots < 200:
		_shoot(body, "smg", false)
		shots += 1
	await _wait(0.3)
	var fled := 0
	for p in get_nodes_in_group("pedestrians"):
		if String(p.name).begins_with("Fahrer"):
			fled += 1
	ok(fire.stats["evacuated"] >= 1 and fled >= 1, "der Fahrer steigt vorher aus und rennt weg (%d Schüsse)" % shots)
	ok(fire.fires.size() == 1 and fire.fires[0]["node"].burning, "das Auto hat den Verkehr verlassen und brennt")
	var driver: Node3D = null
	for p in get_nodes_in_group("pedestrians"):
		if String(p.name).begins_with("Fahrer"):
			driver = p
	var from: Vector3 = fire.fires[0]["node"].global_position
	await _wait(6.5)
	if driver != null and is_instance_valid(driver):
		ok(driver.global_position.distance_to(from) > 8.0, "der Fahrer ist vor dem Knall weg (%.1f m)" % driver.global_position.distance_to(from))
	await _wait(2.0)
	ok(fire.fires.any(func(f): return f["node"].has_exploded), "es explodiert")
	fire.clear()


func _test_bus() -> void:
	print("Bus")
	var traffic: Node = main.systems["traffic"]
	var bus = null
	for b in get_nodes_in_group("traffic_vehicles"):
		if b.veh.kind == "bus":
			bus = b
	if bus == null:
		for v in traffic.sim.vehicles:
			if v.kind == "bus":
				traffic._ensure_body(v)
				bus = v.node
				break
	ok(bus != null, "ein Bus ist unterwegs")
	if bus == null:
		return
	_far_player(bus.global_position + Vector3(25, 0, 0))
	var before: int = fire.stats["evacuated"]
	var shots := 0
	while fire.fires.is_empty() and shots < 900:
		_shoot(bus, "pistol", false)
		shots += 1
	ok(shots > 100, "der Bus hält viel mehr aus (%d Pistolenschüsse)" % shots)
	ok(fire.stats["evacuated"] - before >= 3, "Fahrgäste rennen aus den Türen (%d)" % (fire.stats["evacuated"] - before))
	if fire.fires.is_empty():
		return
	var w = fire.fires[0]["node"]
	await _wait(12.0)
	ok(w.has_exploded and w.is_in_group("burn_wrecks"), "der Bus explodiert und bleibt als Wrack stehen")
	fire.clear()


func _test_chain() -> void:
	print("Kettenreaktion")
	_far_player(_spot(20) + Vector3(0, 0, 60))
	var row: Array = []
	for i in 9:
		row.append(_car("klein", _spot(20) + Vector3(i * 2.4, 0, 0)))
	await _wait(0.5)
	fire.fires.append({"node": row[0], "by": "player", "blast": -1.0})
	row[0].ignite(true)
	var most := 0
	var lights := 0
	for i in 60 * 40:
		await physics_frame
		most = maxi(most, fire.burning_count())
		var n := 0
		for v in row:
			if is_instance_valid(v) and v._fire_light != null and v._fire_light.visible:
				n += 1
		lights = maxi(lights, n)
	var gone := 0
	for v in row:
		if not is_instance_valid(v) or v.has_exploded:
			gone += 1
	ok(gone >= 3, "die Explosion steckt die Nachbarn an (%d von 9 explodiert)" % gone)
	ok(most <= B.BURNING_MAX, "höchstens %d brennen gleichzeitig (%d)" % [B.BURNING_MAX, most])
	ok(lights <= 2, "höchstens zwei Brände mit echtem Licht (%d)" % lights)
	for v in row:
		if is_instance_valid(v):
			v.queue_free()
	fire.clear()
	await physics_frame


func _test_crash() -> void:
	print("Unfälle")
	var v = _car("limousine", _spot(30))
	await physics_frame
	v.take_hit(18.0, v.to_global(Vector3(0, 0.5, -2.2)))
	var h: float = fire.health_of(v)
	ok(h < 0.9 and h > 0.5, "ein schwerer Unfall schadet dem Motor (noch %.0f %%)" % (h * 100.0))
	v.repair()
	v.queue_free()


func _test_cheats() -> void:
	var names: Array = []
	ev.send("cheats_collect", {"add": func(g: String, n: String, _c: Callable, _k := false) -> void: names.append([g, n]),
			"place": func(_n: String, _p) -> void: pass})
	ok(names.filter(func(e): return e[0] == "Autobrand").size() >= 5, "Einträge im Testmenü")

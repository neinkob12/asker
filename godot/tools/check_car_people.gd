extends SceneTree
## Prüft die Leute in Autos (Auftrag 67, docs/verkehr.md „Leute im Auto“): Fahrer durch Seiten-, Front- und Heckscheibe und durch die Tür
## treffbar, Loch im Glas, der Wagen rollt aus und wird geräumt, Tote herausziehen und einsteigen, Verletzte fliehen, geparkte Autos leer.
##   godot --headless --path godot --script tools/check_car_people.gd [-- --nur=treffer|rollen|raub|flucht|polizei|gast|messer]

var failures := 0
var checks := 0
var main: Node
var traffic
var player
var space: PhysicsDirectSpaceState3D
var gore
var def: Dictionary
var shot_c                              # Skripte, die Autoloads nennen, erst zur Laufzeit laden
var ped_c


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
	shot_c = load("res://scripts/weapons/shot.gd")
	ped_c = load("res://scripts/pedestrian.gd")
	var gs := root.get_node("GameState")
	gs.save_path = "user://check_car_people.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,impact,crime,carjack,wanted", "nocustomers": "1", "nopatrol": "0", "hour": "13.0", "new": "1", "menu": "0", "home": "0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	player = main.player
	traffic = main.systems.get("traffic")
	ok(main.game_ready and traffic != null, "Spiel bereit, Verkehr geladen")
	if traffic == null:
		quit(1)
		return
	main.day_night.running = false
	space = player.get_world_3d().direct_space_state
	gore = main.systems["crime"].gore
	def = load("res://scripts/weapons/weapon_defs.gd").get_def("pistol")
	var only := _arg("nur")
	for part: Array in [["treffer", _part_hits], ["rollen", _part_roll], ["raub", _part_take], ["flucht", _part_flee], ["polizei", _part_police],
			["gast", _part_guest], ["messer", _part_knife]]:
		if only in ["", part[0]]:
			print("--- ", part[0])
			await (part[1] as Callable).call()
	print("Ergebnis: %d Prüfungen, %d Fehler" % [checks, failures])
	main.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)


func _wait(n: int) -> void:
	for i in n:
		await physics_frame


func _car(want := "") -> TrafficCarBody:
	for i in 14:
		var b: TrafficCarBody = traffic.spawn_standing_car(player.global_position + Vector3(6.0 * i, 0, 0))
		if b == null:
			continue
		if want == "" and b.veh.hail == "" and b.veh.model != "taxi" or want == "taxi" and b.veh.model == "taxi" or want == "hail" and b.veh.hail != "":
			await _wait(2)
			b.sync_people()
			return b
		traffic.sim.remove_vehicle(b.veh, "check")
	return null


## Ein Auto mit fester Karosserie, unabhängig vom Würfel des Verkehrs.
func _dressed(model: String, hail := "") -> TrafficCarBody:
	var b := await _car()
	if b == null:
		return null
	var v: TrafficVeh = b.veh
	v.model = model
	v.hail = hail
	v.people = null
	v.glass = null
	var dims: Array = TrafficBalance.DIMS[model]
	v.hl = float(dims[0])
	v.hw = float(dims[1])
	traffic._drop_body(v)
	traffic._ensure_body(v)
	await _wait(2)
	(v.node as TrafficCarBody).sync_people()
	return v.node


func _clear(b: TrafficCarBody) -> void:
	if b != null and is_instance_valid(b) and b.veh != null:
		traffic.sim.remove_vehicle(b.veh, "check")
	for p in get_nodes_in_group("pedestrians"):                      # wer geflohen ist, steht der nächsten Prüfung nicht im Weg
		if String(p.name).begins_with("Insasse") or String(p.name).begins_with("Fahrer"):
			p.queue_free()
	await _wait(2)


## Schuss auf den Kopf (oder `aim`) des Platzes `seat` aus der Richtung `from` (Wagenraum).
func _shoot(b: TrafficCarBody, from: Vector3, seat := 0, aim := Vector3.ZERO, scale := 1.0) -> Dictionary:
	var to: Vector3 = b.veh.people.head_of(seat) + aim
	var a := b.global_transform * from
	var dir := (b.global_transform * to - a).normalized()
	var skip: Array = []
	for p in get_nodes_in_group("pedestrians"):
		skip.append((p as CollisionObject3D).get_rid())
	for i in 12:                                                     # Bäume, andere Autos, Möbel zwischen Schütze und Wagen zählen hier nicht
		var h: Dictionary = shot_c.cast(space, a, dir, 30.0, skip)
		var col: Node = h.get("collider")
		if h.is_empty() or col == b or h.has("entry") and h["entry"]["collider"] == b or not col is CollisionObject3D:
			break
		skip.append((col as CollisionObject3D).get_rid())
	var hit: Dictionary = shot_c.cast(space, a, dir, 30.0, skip)
	var r: Dictionary = shot_c.apply(hit, dir, def, a, gore, scale)
	r["hit"] = hit
	return r


func _part_hits() -> void:
	var models = load("res://scripts/car_models.gd")
	var stale := PackedStringArray()
	for n: String in models.NAMES:
		if (models.parts(n)["body"] as ArrayMesh).shadow_mesh != null:
			stale.append(n)
	ok(stale.is_empty(), "kein altes Schattennetz an den Karosserien (sonst fehlen im Bild die Scheiben) %s" % ", ".join(stale))
	for model: String in ["limousine", "klein", "suv", "coupe", "minivan", "van", "taxi", "kombi"]:
		var hail := "rueber" if model == "kombi" else ""
		for side: String in ["links", "rechts", "vorn", "hinten", "tuer"]:
			if side == "hinten" and model == "van":
				continue
			var b := await _dressed(model, hail)
			if b == null:
				ok(false, "kein Platz für %s" % model)
				continue
			var h: Vector3 = b.veh.people.head_of(0)
			var from: Vector3 = {"links": Vector3(-5, h.y + 0.25, h.z - 0.3), "rechts": Vector3(5, h.y + 0.25, h.z - 0.2), "vorn": Vector3(h.x, h.y + 0.3, -7),
					"hinten": Vector3(h.x + 0.35, h.y - 0.35, 7), "tuer": Vector3(-5, h.y - 0.45, h.z)}[side]
			for p in b.veh.people.list.duplicate():
				if p.seat != 0:
					b.veh.people.list.erase(p)
			var r := _shoot(b, from, 0, Vector3(0, -0.45, 0.02) if side == "tuer" else Vector3.ZERO, 3.0)
			var glass: CarGlass = b.veh.glass
			var holes := glass.hits.size()
			var good: bool = String(r["kind"]) == "ped" and r["ped"] is CarOccupant and (holes == 0 and float(r["damage"]) > 30.0 if side == "tuer" else holes >= 1 and bool(r["killed"]))
			if side == "tuer":
				good = good and String(r["zone"]) != "head"
			ok(good, "%s %s: Fahrer %s (%s, %.0f Schaden), %d Loch im Glas" % [model, side, "tot" if r["killed"] else "lebt", r["zone"], r["damage"], holes])
			await _clear(b)
	# Fehlschuss, leeres Auto
	var c := await _dressed("limousine")
	var hc: Vector3 = c.veh.people.head_of(0)
	var miss := _shoot(c, Vector3(-5, hc.y + 0.15, 0.9), 2, Vector3(0.0, 0.0, -0.3))
	ok(String(miss["kind"]) == "vehicle" and not c.veh.people.driver().dead and c.veh.people.driver().health == CarPeople.HEALTH, "Fehlschuss durch die hintere Scheibe trifft niemanden (%s)" % miss["kind"])
	ok(c.veh.glass.hits.size() == 1, "auch der Fehlschuss macht ein Loch (%d)" % c.veh.glass.hits.size())
	c.veh.vacant = true
	c.sync_people()
	var none := _shoot(c, Vector3(-5, hc.y + 0.25, hc.z))
	ok(String(none["kind"]) == "vehicle" and c.veh.people.list.is_empty(), "verlassenes Auto: niemand drin")
	await _clear(c)
	var parked := 0
	var seated := 0
	for o in get_nodes_in_group(BodyHit.SEATED):
		var up: Node = o
		while up != null:
			if up.has_meta("parked_car") or up is RigidBody3D:
				seated += 1
			up = up.get_parent()
	for p in root.find_children("*", "StaticBody3D", true, false):
		parked += 1 if p.has_meta("parked_car") else 0
	ok(parked > 0 and seated == 0, "%d geparkte Autos, darin %d Leute" % [parked, seated])


## Ein fahrendes Auto, möglichst schnell und nah.
func _moving() -> TrafficCarBody:
	for i in 1500:
		await physics_frame
		for v: TrafficVeh in traffic.sim.vehicles:
			if v.kind == "car" and v.state == "drive" and v.speed > 7.0 and v.lead_gap > 40.0 and v.node != null and is_instance_valid(v.node) and not traffic.net.is_arc[v.lane]:
				return v.node as TrafficCarBody
	return null


func _kill(b: TrafficCarBody, dir := Vector3(1, 0, 0)) -> void:
	b.sync_people()
	var p := b.veh.people.driver()
	p.health = 0.0
	b.veh.people.kill(p, dir)
	b.person_struck(p, dir, b.global_transform * Vector3(-5, 1, 0))


func _part_roll() -> void:
	var b := await _moving()
	ok(b != null, "ein fahrendes Auto gefunden")
	if b == null:
		return
	var v: TrafficVeh = b.veh
	var v0 := v.speed
	var at := v.pos
	var lat0 := v.lat
	_kill(b, Vector3(-1, 0, 0))
	var t := 0
	while v.state != "wreck" and t < 1500:
		await physics_frame
		t += 1
	var secs := t / float(Engine.physics_ticks_per_second)
	ok(v.state == "wreck" and secs > 1.0 and secs < 16.0, "Wagen rollt aus %.1f m/s aus: %.1f s, %.1f m" % [v0, secs, v.pos.distance_to(at)])
	ok(absf(v.lat - lat0) > 0.05 or v0 < 8.0, "kommt von der Spur ab: %.2f m" % (v.lat - lat0))
	ok(v.people.driver().dead and not traffic.driver_alive(v), "der Tote bleibt sitzen, niemand fährt weiter")
	ok(main.systems["carjack"].hold_up(b) == null and v.state == "wreck", "Zielen auf den Toten weckt den Wagen nicht")
	v.wreck_age = TrafficBalance.WRECK_REMOVE + 1.0
	var home: Vector3 = player.global_position
	player.global_position = home + Vector3(0, 0, 400)
	var gone := false
	for i in 240:
		await physics_frame
		if not traffic.sim.vehicles.has(v):
			gone = true
			break
	ok(gone, "nach %d s und außer Sicht geräumt" % int(TrafficBalance.WRECK_REMOVE))
	player.global_position = home
	await _wait(30)
	ok(traffic.sim.overlaps(0.1) == 0, "keine Überlappungen im Verkehr")


func _part_take() -> void:
	var b := await _dressed("limousine")
	var h: Vector3 = b.veh.people.head_of(0)
	var before: int = main.systems["carjack"].cases.size()
	_shoot(b, Vector3(-5, h.y + 0.25, h.z - 0.3), 0, Vector3.ZERO, 3.0)
	for p in b.veh.people.list.duplicate():
		if p.seat != 0:
			b.veh.people.list.erase(p)
	var spats := b.veh.glass.spats.size()
	await _wait(60)
	var body_before: int = traffic.bodies_out.size()
	var seed_was: int = b.veh.people.driver().seed_value
	main._on_request_enter(b)
	await _wait(30)
	ok(main.current_vehicle != null and String(main.current_vehicle.model_name) == "limousine", "eingestiegen")
	ok(traffic.bodies_out.size() == body_before + 1, "ein Toter liegt draußen")
	var ped = instance_from_id(traffic.bodies_out[-1]) if traffic.bodies_out.size() > 0 else null
	ok(ped != null and ped.dead and int(ped.state) in [ped_c.State.RAGDOLL, ped_c.State.DEAD], "er ist tot und liegt")
	ok(ped != null and str(ped.look["colors"]["skin"]) == str(PersonLook.roll(seed_was, "civil")["colors"]["skin"]), "es ist derselbe Mensch wie hinter der Scheibe")
	ok(main.systems["carjack"].cases.size() == before, "kein Autoraub-Ablauf mit dem Toten")
	var g: CarGlass = main.current_vehicle.car_damage.glass
	ok(g.hits.size() == 1 and g.spats.size() == spats, "Einschuss und Blut bleiben in der Scheibe (%d, %d)" % [g.hits.size(), g.spats.size()])
	await _wait(120)
	if ped != null and is_instance_valid(ped):
		var hip: Vector3 = ped._hips_world()
		ok(hip.y - main.current_vehicle.global_position.y < 0.6 and hip.distance_to(main.current_vehicle.global_position) < 4.5, "die Leiche liegt neben dem Wagen (%.2f m hoch, %.1f m weit)" % [hip.y - main.current_vehicle.global_position.y, hip.distance_to(main.current_vehicle.global_position)])
	var car = main.current_vehicle
	main.exit_vehicle()
	await _wait(5)
	car.queue_free()
	await _wait(5)


func _part_flee() -> void:
	var b := await _moving()
	ok(b != null, "ein fahrendes Auto gefunden")
	if b == null:
		return
	b.sync_people()
	var v: TrafficVeh = b.veh
	var people := v.people.list.size()
	var h := v.people.head_of(0)
	var r := _shoot(b, Vector3(-5, h.y - 0.2, h.z), 0, Vector3(0.0, -0.42, 0.02))
	ok(r["ped"] is CarOccupant and not bool(r["killed"]) and float(r["damage"]) > 0.0, "Schuss durch die Tür verletzt den Fahrer (%.0f)" % r["damage"])
	var t := 0
	while not v.vacant and t < 600:
		await physics_frame
		t += 1
	ok(v.vacant and v.speed < 0.3, "er bremst und steigt aus: %.1f s" % (t / float(Engine.physics_ticks_per_second)))
	var out: Array = get_nodes_in_group("pedestrians").filter(func(p: Node) -> bool: return String(p.name).begins_with("Insasse%d_" % v.id))
	ok(out.size() == people, "alle Lebenden sind draußen (%d von %d)" % [out.size(), people])
	if out.is_empty():
		return
	var ped = out[0]
	var at: Vector3 = ped.global_position
	ok(ped.health < Balance.PED_HEALTH, "er ist verletzt (%.0f)" % ped.health)
	await _wait(240)
	if is_instance_valid(ped):
		ok(ped.global_position.distance_to(at) > 4.0 or ped.dead or ped.crawling or ped.wounded, "er flieht: %.1f m in 4 s" % ped.global_position.distance_to(at))
	b.sync_people()
	ok(v.people.list.is_empty() and v.state == "wreck", "der Wagen ist leer und bleibt stehen")
	await _clear(b)


func _part_police() -> void:
	var v: TrafficVeh = traffic.emergency_dispatch("police", player.global_position)
	ok(v != null, "Streifenwagen unterwegs")
	if v == null:
		return
	var b: TrafficCarBody = v.node
	await _wait(5)
	b.sync_people()
	ok(v.people.list.size() == mini(v.crew, 4) and v.people.driver().role == "officer", "%d Beamte sitzen drin" % v.people.list.size())
	var crew := v.crew
	var h := v.people.head_of(0)
	var r := _shoot(b, Vector3(-5, h.y + 0.25, h.z - 0.3), 0, Vector3.ZERO, 3.0)
	ok(bool(r["killed"]) and v.crew == crew - 1, "Fahrer erschossen, Besatzung %d statt %d" % [v.crew, crew])
	var t := 0
	while v.crew > 0 and t < 1500:
		await physics_frame
		t += 1
	b.sync_people()
	ok(v.crew == 0 and v.people.living().is_empty(), "der Rest steigt nach %.1f s aus" % (t / float(Engine.physics_ticks_per_second)))
	ok(v.people.driver() != null and v.people.driver().dead, "der Tote bleibt am Steuer")
	await _clear(b)


func _part_guest() -> void:
	var b := await _dressed("kombi", "flitz")
	var v: TrafficVeh = b.veh
	traffic.hail._aboard[v.id] = 1
	b.sync_people()
	ok(v.people.in_seat(3) != null and v.people.in_seat(3).guest, "Fahrgast sitzt hinten rechts")
	var h := v.people.head_of(3)
	var r := _shoot(b, Vector3(5, h.y + 0.25, h.z), 3, Vector3.ZERO, 3.0)
	ok(bool(r["killed"]) and v.people.in_seat(3).dead and not v.people.driver().dead, "Fahrgast durch die hintere Scheibe erschossen, Fahrer lebt")
	await _wait(80)
	ok(v.vacant and v.people.living().is_empty() and v.people.in_seat(3) != null, "der Fahrer ist geflohen, der Tote bleibt sitzen")
	ok(SeatGhost.SIT == ped_c.State.SIT, "Zustandsnummer in `SeatGhost` stimmt")
	await _clear(b)


func _part_knife() -> void:
	var b := await _dressed("limousine")
	var h: Vector3 = b.veh.people.head_of(0)
	var arm = main.systems["crime"].armory
	# Schlag gegen die heile, dann durch die offene Scheibe
	player.set_active(true)
	var eye := b.global_transform * Vector3(-1.45, h.y + 0.12, h.z - 0.05)
	player.camera.global_position = eye
	player.camera.look_at(b.global_transform * h)
	var p := b.veh.people.driver()
	b.take_punch((b.global_transform * h - eye).normalized(), 12.0, eye)
	ok(p.health == CarPeople.HEALTH, "Faust gegen heiles Glas: nichts")
	var pane := b.veh.glass.ray(Vector3(-1.45, h.y + 0.12, h.z - 0.05), (h - Vector3(-1.45, h.y + 0.12, h.z - 0.05)).normalized(), 1)
	b.veh.glass.open(pane["pane"])
	player.camera.global_position = eye
	player.camera.look_at(b.global_transform * h)
	b.take_punch((b.global_transform * h - eye).normalized(), 12.0, eye)
	ok(p.health < CarPeople.HEALTH, "Faust durch die offene Scheibe trifft (%.0f)" % p.health)
	await _clear(b)
	b = await _dressed("limousine")
	h = b.veh.people.head_of(0)
	var k = load("res://scripts/weapons/thrown_knife.gd").make(arm)
	main.add_child(k)
	var from := b.global_transform * Vector3(-3.0, h.y + 0.12, h.z - 0.1)
	var to := b.global_transform * h
	k.launch(from, (to - from).normalized() * KnifeBalance.SPEED + Vector3(0, 0.7, 0), from.distance_to(to) / KnifeBalance.SPEED, 0.0)
	await _wait(40)
	ok(b.veh.people.driver() == null or b.veh.people.driver().health < CarPeople.HEALTH, "geworfenes Messer geht durch die Scheibe (%s)" % k.result)
	ok(b.veh.glass.hits.size() >= 1, "und hinterlässt ein Loch")
	k.queue_free()
	await _clear(b)

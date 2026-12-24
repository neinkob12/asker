extends SceneTree
## Prüfung von Feuer und Explosionen (Auftrag 66, docs/autobrand.md), ohne die Stadt:
##   godot --headless --path godot --fixed-fps 60 --script tools/check_fire.gd [-- --nur=hitze|deckung|zerfall|brand|personen|loeschen|bus|regeln]
## Schaden nach Abstand, Wand als Deckung, das Auto brennt sichtbar ab und zerfällt in mehreren Knallen, jedes Modell explodiert, Leute fangen
## Feuer, rennen und wälzen sich, Löschen hält die Zündschnur an, jedes Automodell lässt sich zerlegen.

const Lab = preload("res://tools/koerper_lab.gd")
const F = preload("res://scripts/carfire/fire_balance.gd")
const W = preload("res://scripts/carfire/wreck_balance.gd")
var lab
var harm
var ev: Node
var gs: Node
var checks := 0
var failures := 0
var only := ""
var fps := 60


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).trim_prefix("--nur=")
	fps = Engine.physics_ticks_per_second
	_run.call_deferred()


func _run() -> void:
	await process_frame
	ev = root.get_node("Events")
	gs = root.get_node("GameState")
	lab = Lab.new()
	await lab.setup(self)
	harm = load("res://scripts/carfire/fire_harm.gd").new()
	lab.game.add_child(harm)
	harm.setup(lab.game)
	for t: Array in [["regeln", _rules], ["hitze", _heat], ["deckung", _cover], ["brand", _burns], ["zerfall", _falls_apart], ["personen", _people], ["loeschen", _douse], ["bus", _bus]]:
		if only == "" or only == t[0]:
			print("— ", t[0])
			await (t[1] as Callable).call()
			await _clean()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _wait(sec: float) -> void:
	for i in int(sec * fps):
		await physics_frame


func _clean() -> void:
	harm.clear()
	for g: String in ["vehicles", "pedestrians", "car_parts"]:
		for n in get_nodes_in_group(g):
			n.queue_free()
	gs.down = false
	gs.health = 100.0
	lab.game.player.global_position = Vector3(60, 0, 0)
	await _wait(0.1)


## Person hinstellen. Immer vor dem Auto: `lab.ped` baut sie im Ursprung auf, ein Auto dort würde weggeschleudert.
func _ped(at: Vector3):
	var p = lab.ped(at)
	await _wait(0.1)
	return p


func _car(at: Vector3, model := "limousine"):
	var v = lab.VehicleC.new()
	v.setup(model, Color(0.14, 0.26, 0.5))
	v.position = at + Vector3(0, 0.02, 0)
	root.add_child(v)
	return v


func _wall(at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	lab._box(wall, Vector3(0.3, 2.4, 3.0), Vector3.ZERO)
	wall.position = at + Vector3(0, 1.2, 0)
	root.add_child(wall)
	return wall


## Nichts Brennbares ohne Regel: jedes Modell hat Teile für jeden Knall, jede Regel passt zusammen.
func _rules() -> void:
	var known := ["", "hood", "trunk", "roof", "door_l", "door_r", "door_rl", "door_rr", "bumper_f", "bumper_r", "engine", "seat"]
	var flung := {}
	var last := -1.0
	for b: Dictionary in W.BLASTS:
		ok(float(b["after"]) > last, "Knall nach %.2f s folgt auf den vorigen" % b["after"])
		last = b["after"]
		for k: String in b["parts"]:
			flung[k] = true
	ok(W.BLASTS.size() >= 3, "es knallt mehrfach (%d)" % W.BLASTS.size())
	for model: String in CarModels.SPECS:
		if String(CarModels.SPECS[model].get("kind", "car")) != "car":        # der Bus brennt anders (`BurningBus`)
			continue
		var v = _car(Vector3(0, 0, 40), model)
		await physics_frame
		var w = load("res://scripts/carfire/car_wreck.gd").new(v)
		w._finish()
		var have: Array = w._out.keys()
		var stray := have.filter(func(k: String) -> bool: return k != "shell" and (not flung.has(k) or not known.has(k)))
		ok(have.has("shell") and have.has("hood") and have.has("roof") and have.has("door_l") and have.has("door_r") and have.size() >= 9 and stray.is_empty(),
				"%-10s zerfällt in %d Teile%s" % [model, have.size() - 1, "" if stray.is_empty() else ", ohne Regel: %s" % [stray]])
		v.queue_free()
		await physics_frame


func _heat() -> void:
	var v = _car(Vector3.ZERO)
	await _wait(0.4)
	v.ignite(true)
	await _wait(5.8)
	var hurt: Array = []
	for d: float in [0.0, 0.9, 1.6, 3.5]:
		gs.down = false
		gs.health = 100.0
		harm.player_burn = 0.0
		harm._touch = 0.0
		lab.game.player.global_position = v.to_global(Vector3(v.size.x * 0.5 + d, 0, -1.0)) if d > 0.0 else v.to_global(Vector3(0.2, 0.1, -1.2))
		await _wait(0.5)
		hurt.append((100.0 - gs.health) * 2.0)
	ok(hurt[0] > 15.0, "in den Flammen: %.0f Schaden je Sekunde" % hurt[0])
	ok(hurt[0] > hurt[1] and hurt[1] > hurt[2] and hurt[1] > 0.5, "nimmt mit dem Abstand ab (0,9 m %.1f, 1,6 m %.1f)" % [hurt[1], hurt[2]])
	ok(hurt[3] < 0.01, "3,5 m daneben passiert nichts (%.2f)" % hurt[3])
	ok(not v.enterable(), "ins brennende Auto kann niemand einsteigen")


func _cover() -> void:
	var dmg: Array = []
	for walled: bool in [false, true]:
		var p = await _ped(Vector3(4.6, 0, 0.8))
		var v = _car(Vector3.ZERO)
		var wall: Node = _wall(Vector3(3.6, 0, 0)) if walled else null
		await _wait(0.4)
		gs.down = false
		gs.health = 100.0
		lab.game.player.global_position = Vector3(4.6, 0, -0.5)
		var was: float = p.health
		v._explode()
		dmg.append([100.0 - gs.health, was - p.health, p.dead])
		if wall != null:
			wall.queue_free()
		await _clean()
	ok(dmg[0][0] > 40.0 and dmg[0][1] > 30.0, "ohne Deckung 3,7 m vom Blech: Spieler %.0f, Passant %.0f Schaden" % [dmg[0][0], dmg[0][1]])
	ok(dmg[1][0] < dmg[0][0] * 0.3 and dmg[1][1] < dmg[0][1] * 0.3, "hinter einer Wand: Spieler %.0f, Passant %.0f" % [dmg[1][0], dmg[1][1]])
	var q = await _ped(Vector3(2.4, 0, 0))
	var c = _car(Vector3.ZERO)
	await _wait(0.3)
	lab.game.player.global_position = Vector3(-2.6, 0, 0)
	c._explode()
	await _wait(0.2)
	ok(gs.health <= 0.0 or gs.down, "direkt daneben überlebt der Spieler nicht")
	ok(q.dead, "direkt daneben überlebt niemand")


## Am brennenden Auto passiert etwas, lange vor dem Knall, und zwar von vorn nach hinten.
func _burns() -> void:
	var v = _car(Vector3.ZERO)
	var crashed = _car(Vector3(30, 0, 0), "kombi")
	await _wait(0.4)
	v.ignite(true)
	crashed.ignite(false)                      # so zündet ein Unfall: früher blieb es dann manchmal beim Rauch
	var reach: Array = []
	var tires: Array = []
	var panes := -1.0
	var t := 0.0
	while not v.has_exploded and t < 12.0:
		await physics_frame
		t += 1.0 / fps
		if int(t * fps) % fps == 0:
			reach.append(v.burn.reach if not v.has_exploded else reach[-1])
		for i in 4:
			if v.wheel_flat[i] and not v.has_exploded and not tires.has(i):
				tires.append(i)
		if panes < 0.0 and v.car_damage.glass.damaged():
			panes = t
	ok(absf(t - PhysicsBalance.EXPLODE_DELAY) < 0.5, "explodiert nach %.1f s, immer" % t)
	var grows := true
	for i in range(1, reach.size()):
		grows = grows and reach[i] >= reach[i - 1]
	ok(grows and reach[1] > 0.5 and reach[1] < v.size.z * 0.5 and reach[-1] > v.size.z * 0.8, "der Lack verbrennt nach und nach (%s m)" % [reach.map(func(r: float) -> float: return snappedf(r, 0.1))])
	await _wait(0.3)
	ok(crashed.has_exploded, "auch nach einem Unfall")
	ok(panes > 1.0 and panes < 7.0, "die erste Scheibe platzt nach %.1f s" % panes)
	ok(tires.size() >= 2 and v.wheel_specs[tires[0]]["steer"], "%d Reifen platzen vor dem Knall, vorn zuerst" % tires.size())


func _falls_apart() -> void:
	var v = _car(Vector3.ZERO)
	await _wait(0.4)
	var waves := [0]
	var on_wave := func(_d: Dictionary) -> void: waves[0] += 1
	ev.on("vehicle_blast", on_wave)
	v._explode()
	await _wait(0.1)
	var first := get_node_count_in_group("car_parts")
	await _wait(5.0)
	ev.off("vehicle_blast", on_wave)
	var all := get_nodes_in_group("car_parts")
	ok(first >= 5 and all.size() > first + 4, "zerfällt in Schritten: erst %d, dann %d Teile" % [first, all.size()])
	ok(waves[0] >= 1, "weitere Druckwellen nach dem ersten Knall (%d)" % waves[0])
	ok(v.car_damage.shell != null and v.body_mi.mesh == v.car_damage.shell, "übrig bleibt das Gerippe")
	ok(v.wheel_views.filter(func(w: Node3D) -> bool: return not w.visible).size() >= 2, "Räder sind abgerissen")
	var far := 0.0
	var low := 0.0
	for b: Node3D in all:
		far = maxf(far, Vector2(b.global_position.x, b.global_position.z).length())
		low = minf(low, b.global_position.y)
	ok(far > 3.0 and far < 30.0 and low > -0.3, "Teile fliegen bis %.0f m weit und liegen auf dem Boden (tiefste Mitte %.2f m)" % [far, low])
	var stray: Array = v.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool:
		return m.is_visible_in_tree() and m.mesh != null and m != v.body_mi and not v.wheel_views.any(func(w: Node3D) -> bool: return w == m or w.is_ancestor_of(m)) \
				and not (v.fire != null and v.fire.is_ancestor_of(m)))
	ok(stray.is_empty(), "am Gerippe hängt nichts in der Luft %s" % [stray])
	ok(v.fire.find_children("*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.material_override == null), "das Feuer selbst verkohlt nicht")
	v.car_damage.dent(Vector3.ZERO, Vector3.DOWN, 40.0)
	ok(v.car_damage.mesh == v.car_damage.shell, "eine Beule holt die Karosserie nicht zurück")
	ok(not v.enterable(), "ins Wrack kann niemand einsteigen")
	v.repair()
	await _wait(0.1)
	ok(v.car_damage.shell == null and v.body_mi.get_child_count() == 0 and v.wheel_views.all(func(w: Node3D) -> bool: return w.visible), "Reparieren setzt es wieder zusammen")


func _people() -> void:
	var p = lab.ped(Vector3(0, 0, 0))
	await _wait(0.4)
	ok(harm.set_alight(p, Vector3(0, 0, 3)), "die Kleidung fängt Feuer")
	var seen := {}
	var from: Vector3 = p.global_position
	var ran := 0.0
	for i in 12 * fps:
		await physics_frame
		if harm.burning.is_empty():
			break
		seen[harm.burning[0].phase] = true
		ran = maxf(ran, from.distance_to(p.global_position))
	ok(seen.has("run") and seen.has("roll"), "rennt los (%.1f m) und wälzt sich dann (%s)" % [ran, seen.keys()])
	ok(ran > 3.0, "rennt wirklich")
	ok(harm.burning.is_empty(), "danach ist das Feuer aus")
	await _clean()
	var near = await _ped(Vector3(3.0, 0, 0))
	var q = await _ped(Vector3(5.2, 0, 40))
	var cop = await _ped(Vector3(-3.5, 0, 0))
	cop.role = "officer"                       # gehorcht sonst nur der Streife
	var v = _car(Vector3.ZERO)
	await _wait(0.4)
	v.ignite(true)
	await _wait(5.0)
	var stood: float = cop.global_position.length()
	await _wait(2.6)
	ok(cop.global_position.length() > stood + 3.0 and cop.global_position.length() > F.BLAST_HURT, "Beamte treten vor dem Knall zurück (%.1f m → %.1f m)" % [stood, cop.global_position.length()])
	ok(near.global_position.distance_to(v.global_position) > 5.0, "wer daneben stand, hält Abstand (%.1f m)" % near.global_position.distance_to(v.global_position))
	q.global_position = Vector3(5.2, 0, 0)
	var h: float = q.health
	v._explode()
	await _wait(0.3)
	ok(q.health < h and q.state == 2, "die Druckwelle wirft um und verletzt (%.0f → %.0f)" % [h, q.health])


func _douse() -> void:
	var v = _car(Vector3.ZERO)
	await _wait(0.4)
	v.ignite(true)
	await _wait(4.0)
	var out := [0]
	var on_out := func(_d: Dictionary) -> void: out[0] += 1
	ev.on("fire_out", on_out)
	var fire = v.fire
	for i in 8 * fps:
		ev.send("fire_douse", {"pos": v.to_global(Vector3(0, 1, -1.2)), "radius": 1.5, "amount": 24.0 / fps, "kind": "water"})
		await physics_frame
		if out[0] > 0:
			break
	ok(out[0] == 1 and (not is_instance_valid(fire) or fire.state == "out"), "gelöscht")
	await _wait(6.0)
	ev.off("fire_out", on_out)
	ok(not v.has_exploded and not v.burning, "danach explodiert nichts mehr")
	ok(v.body_mi.material_overlay != null, "der verbrannte Lack bleibt verbrannt")
	var w = _car(Vector3(20, 0, 0))
	await _wait(0.4)
	w.ignite(true)
	await _wait(3.0)
	while w.fire.power > 0.0:
		w.fire.douse(1.0)
	await _wait(F.RELIGHT_AFTER + 1.0)
	ok(is_instance_valid(w.fire) and w.fire.state == "burning", "zu früh aufgehört: die Glut entzündet sich wieder")


func _bus() -> void:
	for kinds: Array in W.BUS_BLASTS:
		ok(not kinds.is_empty(), "Bus: zu diesem Knall lösen sich %s" % ", ".join(kinds))
	var bus = load("res://scripts/carfire/burning_bus.gd").new()
	bus.setup({"hl": 6.0, "hw": 1.28, "model": "bus_solo", "paint": Color(0.75, 0.74, 0.7)})
	root.add_child(bus)
	bus.ignite()
	var t := 0.0
	while not bus.has_exploded and t < 16.0:
		await physics_frame
		t += 1.0 / fps
	ok(absf(t - PhysicsBalance.EXPLODE_DELAY * 1.4) < 0.5, "der Bus explodiert nach %.1f s" % t)
	await _wait(5.0)
	var want := 0
	for kinds: Array in W.BUS_BLASTS:
		want += kinds.size()
	var n := get_node_count_in_group("car_parts")
	ok(n >= want - 1, "%d Bleche sind abgerissen (Regeln: %d)" % [n, want])
	bus.queue_free()

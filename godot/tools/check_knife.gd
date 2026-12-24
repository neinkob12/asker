extends SceneTree
## Messer: Stechen, leise von hinten, Werfen, Stecken, Abprallen, Aufheben, Spielstand (Auftrag 66, docs/waffen.md „Messer“).
##   godot --headless --path godot --fixed-fps 60 --script tools/check_knife.gd [-- --nur=stich,wunden,leise,wurf,hand]
## Auch mit `--fixed-fps 30` und `45`: Gemessen wird am Bild (Knoten nach allen Schichten), nicht an den Schlüsselwerten.
## Ohne Stadt: der echte Spieler mit der echten `Armory` auf einer Platte, die Klassen kommen zur Laufzeit.

class NoMenus extends Node:
	func is_open() -> bool:
		return false

class Stage extends Node3D:
	var args := {}
	var player
	var peds: Node3D
	var hud: Node = null
	var menus: Node = NoMenus.new()
	var systems := {}
	var current_vehicle: Node3D = null
	var busy_scene := false
	var game_ready := true
	func player_mode() -> String:
		return ""
	func player_pos() -> Vector3:
		return player.global_position

var stage: Stage
var pl
var arm
var kn
var gore
var ev
var ok := 0
var bad := 0
var only := ""
var P: GDScript


func check(cond: bool, text: String) -> void:
	if cond:
		ok += 1
		print("  ok      ", text)
	else:
		bad += 1
		print("  FEHLER  ", text)


func want(part: String) -> bool:
	return only == "" or part in only.split(",")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).trim_prefix("--nur=")
	for a in ["weapon_toggle", "reload"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	await process_frame
	var gs := root.get_node("GameState")
	gs.save_path = "user://check_knife.json"
	gs.autosave_enabled = false
	ev = root.get_node("Events")
	P = load("res://scripts/pedestrian.gd")
	stage = Stage.new()
	root.add_child(stage)
	stage.add_child(stage.menus)
	stage.peds = Node3D.new()
	stage.add_child(stage.peds)
	_block(Vector3(80, 1, 80), Vector3(0, -0.5, 0))
	pl = load("res://scripts/player.gd").new()
	stage.player = pl
	stage.add_child(pl)
	pl.hands.variation = false
	stage.add_child(load("res://scripts/weapons/gun_fx.gd").new())
	gore = load("res://scripts/crime/gore.gd").new()
	stage.add_child(gore)
	arm = load("res://scripts/weapons/armory.gd").new()
	stage.add_child(arm)
	arm.setup(stage, pl, pl.hands)
	arm.gore = gore
	kn = arm.knife
	if want("stich"):
		await _stabs()
	if want("wunden"):
		await _wounds()
	if want("leise"):
		await _quiet()
	if want("wurf"):
		await _throws()
	if want("hand"):
		await _hand()
	print("\nMesser: %d ok, %d Fehler" % [ok, bad])
	quit(1 if bad > 0 else 0)


# ------------------------------------------------------------------------------------------------------ Helfer

func _fresh() -> void:
	for p in stage.peds.get_children():
		p.queue_free()
	arm.reset()
	ev.history.clear()
	pl.global_position = Vector3(0, 0.02, 0)
	pl.velocity = Vector3.ZERO
	pl.rotation.y = 0.0
	pl.pitch = 0.0
	arm.give("knife")
	arm.draw("knife")
	await _wait(0.7)
	arm.cooldown = 0.0


func _wait(sec: float) -> void:
	var t := 0.0
	while t < sec:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second


func _ped(at: Vector3, yaw: float, seed_value := 9103):
	var p = P.new()
	p.position = at                       # vor dem Einhängen, sonst steht sie einen Augenblick im Spieler und schiebt ihn weg
	stage.peds.add_child(p)
	p.setup(seed_value, {}, "civil")
	p.global_position = at
	p.stand_still(false)
	p.look_yaw = yaw
	p.stand_yaw = yaw
	p.model.rotation.y = yaw
	return p


func _look(at: Vector3) -> void:
	var d: Vector3 = at - pl.camera.global_position
	pl.rotation.y = atan2(-d.x, -d.z)
	pl.pitch = atan2(d.y, Vector2(d.x, d.z).length())


func _tip() -> Vector3:
	return (pl.hands.weapon_node.find_child("Muzzle", true, false) as Node3D).global_position


func _crimes(kind: String) -> int:
	return ev.history.filter(func(e: Array) -> bool: return String(e[0]) == "crime" and String(e[1].get("kind", "")) == kind).size()


func _block(size: Vector3, pos: Vector3, called := "Block") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = called
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	body.position = pos
	stage.add_child(body)
	return body


## Führt einen Stich aus und misst jedes Bild: tiefste Lage der Spitze hinter der Haut, Abstand der Spitze zur Stelle, Handgelenk.
func _stab(sec := 0.7) -> Dictionary:
	var before: int = arm.swings_total
	arm.try_melee()
	var out := {"began": bool(kn.stabbing), "deep": 0.0, "side": 9.0, "wrist": 0.0, "after": 0.0}
	var t := 0.0
	var dir: Vector3 = -pl.camera.global_basis.z
	while t < sec:
		await process_frame
		t += root.get_process_delta_time()
		if out["began"] and arm.swings_total > before and pl.hands.stab.inside():
			var d: Vector3 = _tip() - kn.spot_world()
			dir = (pl.hands.weapon_node as Node3D).global_basis.y.normalized()       # entlang der Klinge, sie steht schräg zum Blick
			var deep := d.dot(dir)
			if deep > float(out["deep"]):
				out["deep"] = deep
				out["side"] = (d - dir * deep).length()
		if float(pl.hands.wrist_over[1]) > float(out["wrist"]):
			out["wrist"] = float(pl.hands.wrist_over[1])
			out["at"] = pl.hands.stab.t
	out["hits"] = int(arm.swings_total) - before
	return out


# ------------------------------------------------------------------------------------------------------ Teile

func _stabs() -> void:
	print("Stich")
	for part in [["Brust", 1.28, "torso"], ["Bauch", 1.05, "torso"], ["Bein", 0.62, "legs"], ["Kopf", 1.6, "head"]]:
		for dist in [0.85, 1.45]:
			await _fresh()
			var p = _ped(Vector3(0, 0.02, -float(dist)), 0.0)
			p.health = 900.0
			await _wait(0.4)
			_look(p.global_position + Vector3(0.08 if part[0] == "Bein" else 0.0, float(part[1]), 0.08))
			await _wait(0.05)
			await _wait(0.1)
			var aim: Vector3 = pl.camera.global_position
			var fwd: Vector3 = -pl.camera.global_basis.z
			var r := await _stab()
			var l: Dictionary = kn.last
			var name := "%s aus %.2f m" % [part[0], dist]
			check(r["began"] and int(r["hits"]) == 1 and l.get("ped") == p, name + ": sticht und trifft einmal")
			if not l.is_empty() and l.get("ped") == p:
				var at: Vector3 = l["pos"]
				check(String(l["zone"]) == String(part[2]), "%s: Zone %s" % [name, l["zone"]])
				var beside := (at - aim).cross(fwd).length()
				check(beside < 0.16, "%s: Wunde %.0f mm neben dem Blick" % [name, beside * 1000.0])
				check(float(r["deep"]) > 0.03 and float(r["deep"]) < 0.19, "%s: Klinge %.0f mm tief" % [name, float(r["deep"]) * 1000.0])
				check(float(r["side"]) < 0.06, "%s: Klinge %.0f mm neben dem Einstich" % [name, float(r["side"]) * 1000.0])
			check(float(r["wrist"]) < 14.0, "%s: Handgelenk höchstens %.0f° über der Grenze (bei %.2f s)" % [name, r["wrist"], r.get("at", 0.0)])
	# mehrmals hintereinander
	await _fresh()
	var q = _ped(Vector3(0, 0.02, -1.0), 0.0)
	q.health = 900.0
	await _wait(0.3)
	var n0: int = kn.stabs
	var h0: float = q.health
	var t := 0.0
	while t < 2.0:
		_look(q.global_position + Vector3(0, 1.2, 0.05))
		arm.try_melee()
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	check(kn.stabs - n0 >= 3, "%d Stiche in 2 s (Schaden %.0f)" % [kn.stabs - n0, h0 - q.health])
	check(_crimes("assault") >= 3, "jeder Stich ist eine Tat (%d)" % _crimes("assault"))
	check(arm.bleeding_count() == 1, "das Opfer blutet nach")
	# zu weit weg: Schnitt in die Luft, kein Stich
	await _fresh()
	var far = _ped(Vector3(0, 0.02, -3.2), 0.0)
	await _wait(0.2)
	_look(far.global_position + Vector3(0, 1.2, 0))
	await _wait(0.05)
	var r2 := await _stab()
	check(not r2["began"] and far.health >= 55.0, "aus 3,2 m kein Stich und kein Schaden")
	# rechtzeitig weg: ins Leere
	await _fresh()
	var gone = _ped(Vector3(0, 0.02, -1.0), 0.0)
	await _wait(0.2)
	_look(gone.global_position + Vector3(0, 1.2, 0))
	await _wait(0.05)
	arm.try_melee()
	await _wait(0.05)
	gone.global_position.z -= 3.0
	await _wait(0.6)
	check(gone.health >= 55.0 and String(kn.last["kind"]) == "none", "weicht das Opfer aus, geht der Stich ins Leere")
	# Opfer verschwindet mitten im Stich
	await _fresh()
	var freed = _ped(Vector3(0, 0.02, -1.0), 0.0)
	await _wait(0.2)
	_look(freed.global_position + Vector3(0, 1.2, 0))
	await _wait(0.05)
	arm.try_melee()
	await _wait(0.05)
	freed.free()
	await _wait(0.6)
	check(not kn.stabbing and arm.cooldown <= 0.0, "Opfer mitten im Stich gelöscht: kein Hänger")
	# Waffenwechsel mitten im Stich
	await _fresh()
	var w = _ped(Vector3(0, 0.02, -1.0), 0.0)
	await _wait(0.2)
	_look(w.global_position + Vector3(0, 1.2, 0))
	await _wait(0.05)
	arm.try_melee()
	await _wait(0.05)
	arm.holster()
	await _wait(0.5)
	check(not kn.stabbing and not pl.hands.stab.active() and w.health >= 55.0, "Wegstecken bricht den Stich ab")
	# Blut aus
	await _fresh()
	gore.level = 0
	var b = _ped(Vector3(0, 0.02, -1.0), 0.0)
	await _wait(0.2)
	_look(b.global_position + Vector3(0, 1.2, 0))
	await _wait(0.05)
	var kids := _red()
	await _stab()
	check(b.health < 55.0 and _red() == kids, "Blut aus: Treffer zählt, nichts Rotes (%d neue Flecken)" % (_red() - kids))
	gore.level = 2


## Stichwunden: Schnitt an der Stelle, Fleck wächst, es tropft weiter, bis jemand hilft; Grenzen, „aus“, neue Person (docs/blut.md)
func _wounds() -> void:
	print("Stichwunden")
	await _fresh()
	gore.level = 2
	var w = gore.body
	var p = _ped(Vector3(0, 0.02, -1.0), 0.0, 9111)
	p.health = 900.0
	await _wait(0.2)
	_look(p.global_position + Vector3(0, 1.25, 0))
	await _wait(0.05)
	await _stab()
	var mine: Array = w.of(p)
	check(mine.size() == 1, "ein Stich, eine Stichwunde (%d)" % mine.size())
	if mine.is_empty():
		return
	var hook: Node3D = mine[0].hook
	check(hook.global_position.distance_to(kn.spot_world()) < 0.05, "sie sitzt %.0f mm neben dem Einstich" % (hook.global_position.distance_to(kn.spot_world()) * 1000.0))
	check(hook.global_basis.z.normalized().y < -0.7, "das Blut läuft nach unten (%.2f)" % hook.global_basis.z.normalized().y)
	var early: float = mine[0].soak.size.z
	p.health = 900.0
	for k in 3:
		var d0: int = w.drops
		gore.advance(60.0)
		check(w.drops - d0 >= 30, "Minute %d: es tropft weiter (%d Tropfen)" % [k + 1, w.drops - d0])
	check(mine[0].soak.size.z > early * 2.0 and mine[0].soak.size.z <= w.SOAK_TO + 0.001, "der Fleck ist von %.0f auf %.0f cm gewachsen" % [early * 100.0, mine[0].soak.size.z * 100.0])
	check(gore.count_of("drop") <= int(GoreBalance.POOL_MAX["drop"]), "die Tropfen bleiben in ihrem Ring (%d)" % gore.count_of("drop"))
	p.treat()
	var d1: int = w.drops
	gore.advance(20.0)
	check(w.drops == d1 and w.of(p).size() == 1, "verbunden: Es kommt nichts nach, der Fleck bleibt")
	# Schuss: weiter ein Loch, kein Schnitt
	var q = _ped(Vector3(1.5, 0.02, -2.0), 0.0, 9112)
	await _wait(0.1)
	q.health = 900.0
	q.take_shot(Vector3(0, 0, -1), 10.0, Vector3.ZERO, q.global_position + Vector3(0, 1.2, 0.1))
	check(w.of(q).size() == 1 and not w.of(q)[0].blade, "ein Schuss macht ein Loch, keinen Schnitt")
	var d2: int = w.drops
	var h2: float = w.of(q)[0].soak.size.z
	gore.advance(60.0)
	check(w.drops - d2 >= 30 and w.of(q)[0].soak.size.z > h2 * 2.0, "auch der Einschuss blutet weiter (%d Tropfen in der Minute)" % (w.drops - d2))
	# Schrot: viele Löcher dicht beieinander, ein gemeinsamer Fleck
	var v = _ped(Vector3(3.0, 0.02, -2.0), 0.0, 9111)
	await _wait(0.1)
	v.health = 900.0
	for k in 5:
		v.take_shot(Vector3(0, 0, -1), 5.0, Vector3.ZERO, v.global_position + Vector3(0.02 * (k - 2), 1.22 + 0.015 * (k % 3), 0.1))
	var stains: int = w.of(v).filter(func(s) -> bool: return s.soak != null).size()
	check(w.of(v).size() == 5 and stains < 5, "Schrot: 5 Löcher, %d gemeinsame Flecken" % stains)
	# Obergrenzen
	for k in 12:
		p.blade_hit = true
		p.take_shot(Vector3(0, 0, -1), 1.0, Vector3.ZERO, p.global_position + Vector3(0, 0.9 + 0.05 * k, 0.1))
	check(w.of(p).size() == w.PER_PED, "höchstens %d Wunden je Person (%d)" % [w.PER_PED, w.of(p).size()])
	for k in 8:
		var m = _ped(Vector3(-6.0 + k, 0.02, -6.0), 0.0, 9200 + k)
		m.health = 900.0
		await _wait(0.05)
		for j in 5:
			m.blade_hit = true
			m.take_shot(Vector3(0, 0, -1), 1.0, Vector3.ZERO, m.global_position + Vector3(0, 0.9 + 0.1 * j, 0.1))
	check(w.list.size() == w.MAX, "höchstens %d Wunden zugleich (%d)" % [w.MAX, w.list.size()])
	var times: Array = []
	for i in 200:
		var t0 := Time.get_ticks_usec()
		w.step(0.1)
		times.append(Time.get_ticks_usec() - t0)
	times.sort()
	check(times[100] < 600, "ein Takt mit %d Wunden kostet %d µs (Median)" % [w.MAX, times[100]])
	# ein Toter blutet langsam weiter, eine freigegebene Figur nimmt ihre Wunden mit
	var dead = instance_from_id(w.list.back().ped)
	dead.die(Vector3(0, 0, -1))
	var a0: float = w.list.back().age
	gore.advance(2.0)
	check(w.list.back().age > a0, "auch ein Toter blutet noch nach")
	dead.free()
	gore.advance(0.3)
	check(w.list.size() < w.MAX, "die Figur ist weg, ihre Wunden auch (%d)" % w.list.size())
	p._clear_wounds()
	check(w.of(p).is_empty() and not p.bleeds_on, "neue Person ohne alte Wunden")
	gore.level = 0
	check(w.list.is_empty(), "Blut aus: alle Wunden sind weg")
	p.blade_hit = true
	p.take_shot(Vector3(0, 0, -1), 1.0, Vector3.ZERO, p.global_position + Vector3(0, 1.2, 0.1))
	check(w.list.is_empty(), "Blut aus: Es kommt keine dazu")
	gore.level = 2


func _red() -> int:
	return gore._pending.size() + get_nodes_in_group("blood").size()


func _quiet() -> void:
	print("Leise von hinten")
	await _fresh()
	var p = _ped(Vector3(0, 0.02, -1.1), PI)
	var blind = _ped(Vector3(3.0, 0.02, -1.0), PI * 0.5, 9110)       # schaut weg
	var sees = _ped(Vector3(-3.5, 0.02, -1.1), PI * 0.5, 9120)       # schaut her
	await _wait(0.4)
	_look(p.global_position + Vector3(0, 1.25, 0))
	await _wait(0.05)
	await _stab()
	check(bool(kn.last.get("quiet", false)) and p.dead, "ein Stich in den Rücken eines Ahnungslosen genügt")
	check(not blind.state in [P.State.FLEE, P.State.THREAT], "wer wegschaut, merkt nichts (Zustand %d)" % blind.state)
	check(sees.state == P.State.FLEE or sees.panicking() if sees.has_method("panicking") else sees.state != P.State.STAND, "wer es sieht, erschrickt (Zustand %d)" % sees.state)
	check(_crimes("assault") == 1 and _crimes("kill") == 1, "Tat und Tötung gehen an die Fahndung")
	await _fresh()
	var f = _ped(Vector3(0, 0.02, -1.1), 0.0)
	await _wait(0.3)
	_look(f.global_position + Vector3(0, 1.25, 0))
	await _wait(0.05)
	await _stab()
	check(not bool(kn.last.get("quiet", true)) and not f.dead, "von vorn ist es kein leiser Stich")


## Zielen, werfen, warten bis es ruht oder steckt.
func _throw(at: Vector3, sec := 1.2) -> Object:
	_look(at)
	kn.test_aim = true
	await _wait(0.6)
	arm.cooldown = 0.0
	var began: bool = kn.throw_now()
	check(began, "Wurf beginnt")
	kn.test_aim = false
	await _wait(0.14 + sec)
	return kn.last_thrown


func _throws() -> void:
	print("Wurf")
	await _fresh()
	check(not kn.throw_now(), "ohne Zielen kein Wurf")
	for dist in [3.0, 8.0, 14.0]:
		await _fresh()
		var p = _ped(Vector3(0, 0.02, -float(dist)), 0.0)
		await _wait(0.3)
		var k = await _throw(p.global_position + Vector3(0, 1.25, 0), 1.0)
		var res: Dictionary = k.result
		check(res.get("ped") == p and bool(res.get("stuck", false)), "auf %.0f m: trifft und steckt (%s)" % [dist, res.get("zone", "-")])
		check(p.health < 55.0 and _crimes("assault") >= 1, "auf %.0f m: Schaden %.0f und Tat gemeldet" % [dist, 55.0 - p.health])
		check(not arm.has_weapon("knife") and arm.current != "knife", "auf %.0f m: Messer ist aus der Hand" % dist)
		if dist == 3.0:
			# es folgt dem Körper
			var a: Vector3 = k.global_position - p.global_position
			p.global_position += Vector3(1.0, 0, 0)
			await _wait(0.1)
			check((k.global_position - p.global_position).distance_to(a) < 0.6, "das Messer geht mit dem Körper mit")
			var spot := {"weapon": k.weapon}
			check(spot["weapon"] == "knife" and k.is_in_group("found_weapons"), "steckend lässt es sich nehmen (Gruppe found_weapons)")
			k.pull_out()
			k.queue_free()
			await _wait(0.05)
			check(p.skeleton.find_child("Messer", false, false) == null, "herausgezogen bleibt nichts am Körper hängen")
		if dist == 8.0:
			p.queue_free()
			await _wait(4.6)
			check(is_instance_valid(k) and k.mode == 3 and k.global_position.y < 0.3, "verschwindet der Körper, fällt es zu Boden und bleibt")
	for s in [["Baumstamm", "wood", true], ["Mauer", "stone", false]]:
		await _fresh()
		var wall := _block(Vector3(2, 4, 0.5), Vector3(0, 2, -5.0), "Trees" if s[1] == "wood" else "Mauer")
		if s[1] == "wood":
			wall.name = "Staemme"
		await _wait(0.1)
		var k = await _throw(Vector3(0, 1.4, -4.75), 0.6)
		check(String(k.surface) == String(s[1]) and bool(k.result.get("stuck", false)) == bool(s[2]), "%s: %s, steckt=%s" % [s[0], k.surface, k.result.get("stuck")])
		await _wait(4.2)
		if s[2]:
			check(k.global_position.y > 1.0, "%s: bleibt stecken" % s[0])
		else:
			check(k.mode == 3 and k.global_position.y < 0.2 and k.global_position.z > -4.8, "%s: abgeprallt, liegt davor" % s[0])
		var saved: Dictionary = arm.save()
		check((saved["knives"] as Array).size() == 1, "%s: steht im Spielstand" % s[0])
		k.queue_free()
		await _wait(0.05)
		arm.load_data(JSON.parse_string(JSON.stringify(saved)))
		await _wait(0.1)
		var back := get_nodes_in_group("thrown_knives")
		check(back.size() == 1 and back[0].is_in_group("found_weapons"), "%s: nach dem Laden wieder da" % s[0])
		wall.free()
	# Reifen
	await _fresh()
	var v = load("res://scripts/vehicle.gd").new()
	v.setup("klein", Color.RED)
	stage.add_child(v)
	v.place(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, -4)), Vector3.ZERO)
	await _wait(0.8)
	var k = await _throw(v.wheel_views[0].global_position, 0.6)
	check(String(k.surface) == "tyre" and bool(k.result["stuck"]), "Reifen: steckt")
	check(v.wheel_flat.has(true) if v.wheel_flat is Array else v.wheel_flat.count(1) > 0, "Reifen: ist platt")
	v.queue_free()
	await _wait(0.2)
	# rechte Maustaste zielt mit dem Messer, deckt aber mit anderen Nahkampfwaffen
	await _fresh()
	check(pl.throw_drawn, "mit dem Messer zielt die rechte Maustaste")
	arm.give("bat")
	arm.draw("bat")
	await _wait(0.2)
	check(not pl.throw_drawn, "mit dem Schläger deckt sie wie bisher")


func _hand() -> void:
	print("Hand")
	await _fresh()
	var p = _ped(Vector3(0, 0.02, -1.1), 0.0)
	p.health = 900.0
	await _wait(0.4)
	_look(p.global_position + Vector3(0, 1.2, 0))
	await _wait(0.05)
	arm.try_melee()
	var last := pl.hands.to_local(_tip()) as Vector3
	var jump := 0.0
	var t := 0.0
	while t < 0.9:
		await process_frame
		var dt := root.get_process_delta_time()
		t += dt
		var now := pl.hands.to_local(_tip()) as Vector3
		jump = maxf(jump, now.distance_to(last) / maxf(dt, 0.001))
		last = now
	check(jump < 14.0, "die Spitze springt nie (höchstens %.1f m/s)" % jump)
	var rest: Vector3 = pl.hands.to_local(_tip())
	await _wait(0.5)
	check(rest.distance_to(pl.hands.to_local(_tip())) < 0.05, "danach ist die Hand wieder in Ruhe")

extends "res://tools/measure_bikes.gd"
## Zweiräder (Auftrag 66, zweiter Teil): Tempo mit und ohne Steigung, Akku des E-Rollers, Sturz gegen Wand, Auto, Mast und Bordstein,
## Leute umfahren mit jeder Art und jedem Versatz, liegende Maschinen aufheben. Läuft bei 30, 45 und 60 Bildern je Sekunde:
##   godot --headless --path godot --fixed-fps 60 --script tools/check_bikes.gd [-- --teil=tempo|akku|sturz|leute|heben]

const KINDS := ["bike", "scooter", "moped", "motorbike"]
const WANT := {"bike": Vector2(24.5, 25.5), "scooter": Vector2(20.5, 21.5), "moped": Vector2(43.0, 47.0), "motorbike": Vector2(105.0, 125.0)}

var checks := 0
var failures := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func _initialize() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--teil="):
			part = a.trim_prefix("--teil=")
	await process_frame
	seed(5)
	lab = load("res://tools/hit_lab.gd").new()
	await lab.full(self, false)
	var parts := {"tempo": 9, "akku": 9, "sturz": 40, "leute": 25, "heben": 50}
	for step: Array in [["tempo", _check_speed], ["akku", _check_battery], ["sturz", _check_crash], ["leute", _check_people], ["heben", _check_lift]]:
		if part in ["", step[0]]:
			print("\n", step[0])
			var before := checks
			await (step[1] as Callable).call()
			ok(checks - before >= int(parts[step[0]]), "der Teil ist ganz durchgelaufen (%d)" % (checks - before))
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check_speed() -> void:
	for slope: float in [0.0, 0.05]:
		for kind: String in KINDS:
			var hill: StaticBody3D = null
			var z0 := 0.0
			if slope > 0.0:
				var ang := atan(slope)
				hill = _box(Vector3(20, 2, 800), Vector3(0, 400.0 * slope - 1.0 / cos(ang), -400), ang)
				z0 = -4.0
			var w = await _fresh(kind, Vector3(0, absf(z0) * slope, z0))
			w.charge = 1.0
			Input.action_press("move_forward")
			await _ticks(960 if kind == "motorbike" else 660)
			var v: float = w.speed * 3.6
			ok(v >= WANT[kind].x and v <= WANT[kind].y, "%s, %d %% Steigung, nur W: %.1f km/h" % [kind, slope * 100.0, v])
			Input.action_release("move_forward")
			if hill != null:
				hill.queue_free()
	var b = await _fresh("bike")
	b.gear = 2
	Input.action_press("move_forward")
	await _ticks(400)
	ok(b.gear == 2 and b.speed * 3.6 < 21.0, "wer selbst schaltet, behält seinen Gang (Gang %d, %.1f km/h)" % [b.gear, b.speed * 3.6])
	Input.action_release("move_forward")


func _check_battery() -> void:
	var w = await _fresh("scooter")
	var first: float = w.battery()
	ok(first >= 0.2 and first <= 0.95, "ein Roller aus der Stadt hat eine Ladung (%.0f %%)" % (first * 100.0))
	w.charge = 0.9
	Input.action_press("move_forward")
	await _ticks(400)
	var a: float = w.charge
	var z: float = w.global_position.z
	await _ticks(300)
	var way := absf(w.global_position.z - z)
	ok(absf((a - w.charge) * 2600.0 - way) < 1.0, "der Akku sinkt mit dem Weg (%.1f m)" % way)
	w.charge = 0.02
	await _ticks(60)
	var weak: float = w.speed * 3.6
	ok(weak < 20.0 and weak > 4.0, "fast leer: Er wird langsamer (%.1f km/h)" % weak)
	w.charge = 0.0001
	w.speed = 12.0 / 3.6
	await _ticks(12)
	ok(w.charge == 0.0 and w.speed * 3.6 > 7.0, "leer: Er rollt aus und bremst nicht hart (%.1f km/h)" % (w.speed * 3.6))
	Input.action_release("move_forward")
	await _ticks(900)
	ok(w.speed < 0.05, "…und bleibt stehen")
	Input.action_press("move_forward")
	await _ticks(300)
	ok(w.speed * 3.6 > 2.0 and w.speed * 3.6 < 4.6, "leer schiebt ihn nur noch der Fuß (%.1f km/h)" % (w.speed * 3.6))
	ok(lab.riding.speed_text().begins_with("Akku 0"), "Anzeige: %s" % lab.riding.speed_text())
	Input.action_release("move_forward")
	for kind: String in ["bike", "moped", "motorbike"]:
		var o = await _fresh(kind)
		ok(not o.has_battery() and not lab.riding.speed_text().begins_with("Akku"), "%s hat keinen Akku" % kind)


func _check_crash() -> void:
	for what: String in ["wand", "auto", "mast", "stufe"]:
		for kind: String in KINDS:
			var w = await _fresh(kind, Vector3(0, 0, 9.0))
			var extra: Array = []
			match what:
				"wand": extra.append(_box(Vector3(12, 4, 0.5), Vector3(0, 2, -0.25)))
				"mast": extra.append(_box(Vector3(0.16, 5, 0.16), Vector3(0, 2.5, -0.08)))
				"stufe": extra.append(_box(Vector3(12, 0.45, 8.0), Vector3(0, 0.225, -4.0)))
				"auto":
					var car = lab.traffic_vehicle("car", "klein", Vector3(0, 0, -0.95), 0.0)
					car.dir = Vector2(1, 0)
					car.snap_pose()
					car.state = "dwell"
					car.node.apply_pose(1.0)
			w.speed = TOP[kind] / 3.6
			Input.action_press("move_forward")
			var you = lab.impact.you
			var started := -1
			var far := -99.0
			var through := false
			var left_up := -1.0
			var over := -1
			for i in 1300:
				await physics_frame
				if you.active():
					if started < 0:
						started = i
						Input.action_release("move_forward")
					var h: Vector3 = you.hips()
					far = maxf(far, -h.z)
					through = through or not (is_finite(h.x) and h.y > -0.2)
					if i == started + 150:
						for n in root.find_children("*", "RigidBody3D", true, false):
							if n.get_script() != null and n.get_script().resource_path.ends_with("fallen_bike.gd"):
								left_up = n.global_basis.y.y
						if left_up < 0.0 and is_instance_valid(w):
							left_up = 0.0 if w.fallen > 0.0 else 1.0
				elif started >= 0:
					over = i - started
					break
				elif i > 240:
					break
			Input.action_release("move_forward")
			var name := "%s mit %d km/h gegen %s" % [kind, TOP[kind], what]
			ok(started >= 0 and lab.riding.mounted == null, name + ": Der Fahrer fliegt aus dem Sattel")
			ok(left_up >= 0.0 and left_up < 0.6, "%s: Die Maschine liegt (%.2f)" % [name, left_up])
			ok(not through and (over > 0 or lab.gs.down), "%s: Er fällt nicht durch die Welt und kommt wieder hoch (%.1f s)" % [name, over / 60.0])
			if what == "wand":
				ok(far < 0.35, "%s: Er bleibt vor der Wand (%.2f m)" % [name, far])
			elif what == "stufe" and kind in ["moped", "motorbike"]:
				ok(far > 3.0, "%s: Er purzelt weiter (%.1f m)" % [name, far])
			for e in extra:
				e.queue_free()


func _check_people() -> void:
	for kind: String in KINDS:
		for off: float in [0.0, 0.35, 0.55]:
			if kind == "scooter" and off > 0.5:
				continue                                             # sein Lenker ist schmaler, da geht er vorbei
			for kmh: float in [14.0, 20.0, 45.0]:
				if kmh > TOP[kind] + 1.0:
					continue
				var w = await _fresh(kind, Vector3(0, 0, 6.0))
				var ped = lab.ped(Vector3(off, 0, 0), PI * 0.5)
				await _ticks(3)
				w.speed = kmh / 3.6
				Input.action_press("move_forward")
				var from: Vector3 = ped.global_position
				var fell := false
				for i in 150:
					await physics_frame
					fell = fell or ped.state in [lab.PedC.State.RAGDOLL, lab.PedC.State.KO, lab.PedC.State.DEAD]
				Input.action_release("move_forward")
				var moved := Vector2(ped.global_position.x - from.x, ped.global_position.z - from.z).length()
				ok(fell or ped.health < 99.9 or moved > 0.4, "%s, Versatz %.2f m, %d km/h: Die Person wird erwischt (Gesundheit %.0f, %.1f m)" % [kind, off, kmh, ped.health, moved])
				if kind in ["moped", "motorbike"] and off == 0.0 and kmh > 40.0:
					ok(fell, "%s mit %d km/h wirft sie um" % [kind, kmh])


func _lying(kind: String, side: float, x: float):
	Input.action_release("move_back")
	await lab.clear()
	lab.gs.down = false
	lab.gs.health = 100.0
	if not lab.player.active:
		lab.player.set_active(true)
	var w = lab.riding._make_wheeler(kind, Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	w.set_meta("own", true)
	w.lay_down(side)
	lab.player.global_position = Vector3(x, 0.05, 0.2)
	lab.player.rotation.y = atan2(x, 0.2)
	await _ticks(20)
	return w


func _check_lift() -> void:
	var times := {}
	for kind: String in KINDS:
		for side: float in [1.0, -1.0]:
			for x: float in [1.7, -1.7]:
				var w = await _lying(kind, side, x)
				var hint: String = lab.riding.reachable().get("hint", "")
				lab.riding.use(lab.riding.reachable())
				var n := 0
				var seen := 0.0
				var hands_far := 0.0
				var jump := 0.0
				var was: Vector3 = lab.player.global_position
				while lab.riding.mounted == null and n < 400:
					await physics_frame
					n += 1
					if lab.riding.lift.active():
						seen = maxf(seen, 1.0 - absf(w.model.rotation.z) / 1.35)
						jump = maxf(jump, lab.player.global_position.distance_to(was))
						was = lab.player.global_position
						for i in 2:
							hands_far = maxf(hands_far, (lab.riding.lift._grip_pose(i)["at"] as Vector3).distance_to(was + Vector3(0, 1.35 - lab.player.sit_drop, 0))) if lab.riding.lift.t > 0.3 else hands_far
				times[kind] = n if x * -side > 0.0 else int(times.get(kind, n))
				ok(hint.ends_with("aufheben") and lab.riding.mounted == w and w.fallen == 0.0 and seen > 0.95, "%s, liegt %+d, von %+.1f m: „%s“, richtet sich auf, dann sitzt er (%.1f s)" % [kind, side, x, hint, n / 60.0])
				ok(jump < 0.16 and hands_far < 0.95, "…ohne Sprung (%.2f m je Schritt), Griffe in Reichweite der Arme (%.2f m)" % [jump, hands_far])
				ok(lab.player.lifting == null and lab.player.sit_drop == 0.0, "…und danach ist der Spieler wieder frei")
	ok(absi(times["scooter"] - times["bike"]) < 20 and maxi(times["scooter"], times["bike"]) < times["moped"] and times["moped"] < times["motorbike"], "schwerer dauert länger: %s" % str(times))
	# Abbruch mit S und durch einen Treffer
	for why: String in ["S", "Treffer"]:
		var w = await _lying("motorbike", 1.0, -1.7)
		lab.riding.use(lab.riding.reachable())
		await _ticks(110)
		if why == "S":
			Input.action_press("move_back")
		else:
			lab.gs.health = 80.0
		await _ticks(3)
		Input.action_release("move_back")
		await _ticks(40)
		ok(lab.riding.mounted == null and not lab.riding.lift.active() and lab.player.lifting == null and w.fallen > 0.0 and absf(w.model.rotation.z) > 1.2, "Abbruch durch %s: Die Maschine fällt zurück" % why)
	# nach einem Sturz: Die Maschine rutscht noch als Körper, wird gegriffen und genauso aufgehoben
	var w3 = await _fresh("moped", Vector3.ZERO)
	lab.riding.eject()
	lab.riders.drop_bike(w3, w3.model.global_transform, Vector3.ZERO, Vector3.ZERO).set("tips", true)
	if not lab.player.active:
		lab.player.set_active(true)
	for i in 200:
		await physics_frame
		var at: Vector3 = w3.model.global_position if w3.model.is_inside_tree() else Vector3.ZERO
		lab.player.global_position = Vector3(at.x + 1.4, 0.05, at.z)
		lab.player.rotation.y = PI * 0.5
		if i > 50 and not lab.riding.reachable().is_empty():
			break
	var got: Dictionary = lab.riding.reachable()
	ok(String(got.get("hint", "")).ends_with("aufheben"), "nach einem Sturz bietet sie sich zum Aufheben an (%s)" % got.get("hint", "nichts"))
	lab.riding.use(got)
	await _ticks(6)
	ok(lab.riding.lift.active(), "…und wird gehoben, nicht sofort bestiegen")
	await _ticks(300)
	ok(lab.riding.mounted == w3, "…dann sitzt er")
	# dicht an der Wand: kein Platz zum Hintreten, er hebt von da, wo er steht
	var w2 = await _lying("moped", 1.0, 1.4)
	var wall := _box(Vector3(0.3, 3, 8), Vector3(-1.05, 1.5, 0))
	await _ticks(3)
	lab.riding.use(lab.riding.reachable())
	await _ticks(230)
	ok(lab.player.global_position.x > -0.9 and lab.riding.mounted == w2, "an der Wand hebt er sie von der freien Seite auf (%s, %s, t %.2f)" % [str(lab.riding.lift.stats), lab.player.global_position, lab.riding.lift.t])
	wall.queue_free()

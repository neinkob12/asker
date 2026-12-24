extends SceneTree
## Prüfskript Fahrphysik und Unfallfolgen (Auftrag 55, ohne Bild): godot --headless --path godot --script tools/check_physics_plus.gd
## Baut eine leere Testfläche (kein Welt-Aufbau, läuft in unter einer Minute) und misst am Auto: 0–100 km/h, Bremsweg aus
## 50 km/h, Kreisfahrt (kein Umkippen), Handbremse-Drift (Gierwinkel), Stoß gegen die Wand (Geschwindigkeitssprung → Schadensstufe,
## Glas, Teile, Reifen), Brand und Explosion, Pool der Teile, Schlaf der Gegenstände, Ragdoll-Aufprall und Sturzschaden.
## Jede Prüfung druckt OK oder FEHLER mit Zahl; am Ende steht die Zahl der Fehler (Ausgang 1 bei Fehlern).
## Die Klassen mit Autoload-Bezug (Vehicle, CarFx, PhysProps, Ragdoll …) werden zur Laufzeit geladen (sonst scheitert das Übersetzen).

var failures := 0
var checks := 0
var VehicleC
var CarFxC
var PropsC
var RagdollC
var PedC
var FallC
var BudgetC
var _floor_y := 0.0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func wait(sec: float) -> void:
	for i in int(sec * 60.0):
		await physics_frame


func _initialize() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	VehicleC = load("res://scripts/vehicle.gd")
	CarFxC = load("res://scripts/car_fx.gd")
	PropsC = load("res://scripts/phys_props.gd")
	RagdollC = load("res://scripts/ragdoll.gd")
	PedC = load("res://scripts/pedestrian.gd")
	FallC = load("res://scripts/fall_damage.gd")
	BudgetC = load("res://scripts/phys_budget.gd")
	await process_frame
	_make_floor()
	await process_frame
	var only := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).substr(6)
	if only == "curb":
		await _test_curb()
		await _test_along_curb()
		await _test_lock()
		print("\n%d Prüfungen, %d Fehler" % [checks, failures])
		gs.delete_save()
		quit(1 if failures > 0 else 0)
		return
	if only == "edges":
		await _test_edges()
		print("\n%d Prüfungen, %d Fehler" % [checks, failures])
		gs.delete_save()
		quit(1 if failures > 0 else 0)
		return
	await _test_driving()
	await _test_curb()
	await _test_along_curb()
	await _test_lock()
	await _test_drift()
	await _test_crash()
	await _test_pool()
	await _test_fire()
	await _test_car_fall()
	await _test_props()
	await _test_ragdoll()
	_test_fall()
	await _test_edges()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	gs.delete_save()
	quit(1 if failures > 0 else 0)


func _make_floor() -> void:
	var fb := StaticBody3D.new()
	fb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3000, 2, 3000)
	cs.shape = bs
	fb.add_child(cs)
	fb.position = Vector3(0, -1, 0)
	root.add_child(fb)


func _wall(z: float) -> StaticBody3D:
	var wb := StaticBody3D.new()
	wb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(30, 6, 1)
	cs.shape = bs
	wb.add_child(cs)
	wb.position = Vector3(0, 3, z)
	root.add_child(wb)
	return wb


## Ein Auto auf der Testfläche (Blick nach −Z), schon eingestiegen (gefahren).
func _car(model: String, pos: Vector3, yaw := 0.0, driven := true):
	var v = VehicleC.new()
	root.add_child(v)
	v.setup(model, Color(0.2, 0.3, 0.6))
	v.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, 0.3, 0))
	v.set_driver(driven)
	v.test_input = Vector2(0, 0)
	return v


func _remove(v) -> void:
	v.queue_free()
	await physics_frame


# --- Fahren ---

func _test_driving() -> void:
	print("Fahren (Van, 2200 kg)")
	var v = _car("van", Vector3(0, 0, 0))
	await wait(1.5)
	# 0 bis 100 km/h
	v.test_input = Vector2(1, 0)
	var t := 0.0
	var t50 := -1.0
	var t100 := -1.0
	var gears := {}
	var rpm_max := 0.0
	while t < 25.0 and t100 < 0.0:
		await physics_frame
		t += 1.0 / 60.0
		var kmh: float = v.forward_speed() * 3.6
		gears[v.gear] = true
		rpm_max = maxf(rpm_max, v.engine_rpm)
		if kmh >= 50.0 and t50 < 0.0:
			t50 = t
		if kmh >= 100.0:
			t100 = t
	print("    0-50 km/h: %.2f s, 0-100 km/h: %.2f s, Gänge %s, höchste Drehzahl %.2f" % [t50, t100, gears.keys(), rpm_max])
	ok(t100 > 6.0 and t100 < 16.0, "Beschleunigung 0–100 km/h in 6 bis 16 s (%.2f s)" % t100)
	ok(gears.size() >= 4, "Das Getriebe schaltet durch (%d Gänge benutzt)" % gears.size())
	ok(rpm_max > 0.85 and rpm_max <= 1.001, "Drehzahl erreicht den Bereich oben, aber nie darüber (%.2f)" % rpm_max)
	# Höchsttempo nach Rollen: Luft- und Rollwiderstand bremsen (kein Gas)
	await wait(4.0)
	var top: float = v.forward_speed() * 3.6
	v.test_input = Vector2(0, 0)
	var v0: float = v.forward_speed()
	await wait(4.0)
	var coast: float = v.forward_speed()
	print("    Höchsttempo %.1f km/h; Ausrollen 4 s: %.1f -> %.1f m/s" % [top, v0, coast])
	ok(top > 95.0 and top < 150.0, "Höchsttempo im Bereich (%.1f km/h)" % top)
	ok(coast < v0 - 0.8 and coast > v0 * 0.55, "Ausrollen bremst durch Roll- und Luftwiderstand, nicht abrupt (%.1f -> %.1f m/s)" % [v0, coast])
	await _remove(v)
	# Bremsweg aus 50 km/h mit ABS (Van)
	v = _car("van", Vector3(0, 0, 0))
	await wait(1.0)
	v.linear_velocity = -v.global_transform.basis.z * (50.0 / 3.6)
	await wait(0.4)
	v.test_input = Vector2(0, 0)
	v.test_brake = 1.0
	var start: Vector3 = v.global_position
	var yaw0: float = v.rotation.y
	var tb := 0.0
	var abs_seen := false
	while tb < 8.0 and v.forward_speed() > 0.3:
		await physics_frame
		tb += 1.0 / 60.0
		abs_seen = abs_seen or v.abs_active
	var dist: float = v.global_position.distance_to(start)
	var drift_yaw: float = absf(rad_to_deg(angle_difference(yaw0, v.rotation.y)))
	print("    Bremsen aus 50 km/h: %.1f m in %.2f s, Kursabweichung %.1f Grad, ABS griff ein: %s, größter Radschlupf %.2f" % [dist, tb, drift_yaw, abs_seen, v.max_slip_ratio])
	ok(dist > 7.0 and dist < 26.0, "Bremsweg aus 50 km/h im Bereich 7 bis 26 m (%.1f m)" % dist)
	ok(drift_yaw < 8.0, "Das Auto bleibt beim Bremsen in der Spur (%.1f Grad)" % drift_yaw)
	v.test_brake = 0.0
	await _remove(v)
	# Kleinwagen ohne ABS: blockierende Räder
	v = _car("klein", Vector3(0, 0, 0))
	await wait(1.0)
	v.linear_velocity = -v.global_transform.basis.z * (50.0 / 3.6)
	await wait(0.4)
	v.test_brake = 1.0
	var locked_seen := false
	var tb2 := 0.0
	var start2: Vector3 = v.global_position
	while tb2 < 8.0 and v.forward_speed() > 0.3:
		await physics_frame
		tb2 += 1.0 / 60.0
		locked_seen = locked_seen or v.skidding
	var dist2: float = v.global_position.distance_to(start2)
	print("    Kleinwagen ohne ABS aus 50 km/h: %.1f m, Rad blockiert: %s, größter Radschlupf %.2f" % [dist2, locked_seen, v.max_slip_ratio])
	ok(not v.has_abs, "Der Kleinwagen hat kein ABS")
	ok(dist2 > 6.0 and dist2 < 30.0, "Bremsweg ohne ABS im Bereich (%.1f m)" % dist2)
	await _remove(v)
	# Kreisfahrt bei 50 km/h: kein Umkippen
	v = _car("limousine", Vector3(0, 0, 0))
	await wait(1.0)
	v.linear_velocity = -v.global_transform.basis.z * (50.0 / 3.6)
	var min_up := 1.0
	var max_roll := 0.0
	var tt := 0.0
	var spd_end := 0.0
	while tt < 8.0:
		var gas := 1.0 if v.forward_speed() < 13.9 else 0.0
		v.test_input = Vector2(gas, 0.5)
		await physics_frame
		tt += 1.0 / 60.0
		min_up = minf(min_up, v.global_transform.basis.y.y)
		max_roll = maxf(max_roll, absf(v.roll_angle))
		spd_end = v.forward_speed()
	print("    Kreisfahrt 8 s: kleinste Aufrichtung up.y=%.3f, größter Wankwinkel %.1f Grad, Tempo %.1f m/s, Gierrate %.2f" % [min_up, rad_to_deg(max_roll), spd_end, v.yaw_rate])
	ok(min_up > 0.93, "Kreisfahrt bei 50 km/h: kein Umkippen (up.y %.3f)" % min_up)
	ok(rad_to_deg(max_roll) < 12.0, "Wanken bleibt klein (%.1f Grad)" % rad_to_deg(max_roll))
	ok(absf(v.yaw_rate) > 0.15, "Das Auto fährt wirklich Kreis (Gierrate %.2f rad/s)" % v.yaw_rate)
	# Lenkung nach Tempo
	var lim_slow: float = v._steer_limit(5.0)
	var lim_fast: float = v._steer_limit(30.0)
	ok(lim_slow > lim_fast * 2.0 and lim_fast >= PhysicsBalance.STEER_MIN, "Lenkwinkel sinkt mit dem Tempo (%.2f bei 5 m/s, %.2f bei 30 m/s)" % [lim_slow, lim_fast])
	await _remove(v)


func _test_drift() -> void:
	print("Handbremse und Drift")
	var res := {}
	for hand in [false, true]:
		var v = _car("limousine", Vector3(0, 0, 0))
		await wait(1.0)
		v.linear_velocity = -v.global_transform.basis.z * (60.0 / 3.6)
		v.test_input = Vector2(0.3, 0)
		await wait(0.3)
		v.test_input = Vector2(0.3, 0.8)
		v.test_hand = hand
		var peak := 0.0
		var yaw0: float = v.rotation.y
		var yaw_turn := 0.0
		for i in 90:
			await physics_frame
			peak = maxf(peak, absf(rad_to_deg(v.slip_angle)))
			yaw_turn = absf(rad_to_deg(angle_difference(yaw0, v.rotation.y)))
		res[hand] = {"slip": peak, "yaw": yaw_turn, "up": v.global_transform.basis.y.y}
		print("    Handbremse=%s: größter Schwimmwinkel %.1f Grad, Kursänderung %.1f Grad, up.y %.2f" % [hand, peak, yaw_turn, v.global_transform.basis.y.y])
		await _remove(v)
	ok(res[true]["slip"] > 15.0, "Mit Handbremse bricht das Heck aus (Schwimmwinkel %.1f Grad > 15)" % res[true]["slip"])
	ok(res[false]["slip"] < res[true]["slip"] * 0.7, "Ohne Handbremse bleibt es griffig (%.1f Grad gegen %.1f)" % [res[false]["slip"], res[true]["slip"]])
	ok(res[true]["yaw"] > res[false]["yaw"] + 8.0, "Der Drift dreht das Auto stärker ein (%.1f gegen %.1f Grad)" % [res[true]["yaw"], res[false]["yaw"]])
	ok(res[true]["up"] > 0.8, "Der Drift wirft das Auto nicht um (up.y %.2f)" % res[true]["up"])


## Voller Lenkeinschlag aus dem Stand: Das Auto muss anfahren und einen Kreis ziehen (kein Festkrallen der Vorderräder).
func _test_lock() -> void:
	print("Anfahren mit vollem Lenkeinschlag")
	for model in ["van", "klein"]:
		for side in [1.0, -1.0]:
			var v = _car(model, Vector3(0, 0, 0))
			await wait(1.0)
			var p0: Vector3 = v.global_position
			v.test_input = Vector2(1.0, side)
			await wait(3.0)
			var d: float = (v.global_position - p0).length()
			var spd: float = v.linear_velocity.length()
			print("    %s Lenkung %+.0f: nach 3 s %.1f m weit, %.1f m/s, Gang %d" % [model, side, d, spd, v.gear])
			ok(d > 5.0 and spd > 3.0, "%s fährt mit vollem Einschlag an (%.1f m, %.1f m/s)" % [model, d, spd])
			await _remove(v)


## Bordstein: Ein Auto muss aus dem Stand vor einer 15-cm-Kante (Nase 30 cm davor) und mit Anlauf hinauffahren können
## (die Stadt ist voll davon, und die Fahrprobe steht sonst an Bodenkanten fest).
func _test_curb() -> void:
	print("Bordstein (15 cm)")
	for model in ["van", "limousine", "klein"]:
		for run_up in [false, true]:
			var v = _car(model, Vector3(0, 0, 0))
			await wait(1.0)
			var edge: float = -(v.size.z * 0.5 + (0.3 if not run_up else 12.0))
			var step := StaticBody3D.new()
			step.collision_layer = 1
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(30, 0.15, 40)
			cs.shape = bs
			step.add_child(cs)
			step.position = Vector3(0, 0.075, edge - 20.0)
			root.add_child(step)
			var t := 0.0
			while t < 10.0 and v.global_position.z > edge - 2.5:
				v.test_input = Vector2(1.0 if v.forward_speed() < 5.0 else 0.0, 0.0)
				await physics_frame
				t += 1.0 / 60.0
			var z: float = v.global_position.z
			var y: float = v.global_position.y
			print("    %s %s: nach %.1f s bei z=%.1f (Kante bei %.1f), y=%.2f" % [model, "mit Anlauf" if run_up else "aus dem Stand", t, z, edge, y])
			ok(z < edge - 2.5 and y > 0.1, "%s fährt %s auf die 15-cm-Kante (nach %.1f s)" % [model, "mit Anlauf" if run_up else "aus dem Stand", t])
			step.queue_free()
			await _remove(v)


## Ein Rad genau auf der Kante, das Auto parallel dazu: Der Strahl des Rades trifft die senkrechte Seite des Steins, auch lange am
## Stück (so stand der geklaute Mannschaftswagen). Gesucht wird die Stelle in Schritten von 4 mm, losfahren muss das Auto überall.
func _test_along_curb() -> void:
	print("Schräg an der Bordsteinkante entlang")
	for model in ["mannschaftswagen", "limousine", "klein"]:
		var worst := INF
		var worst_at := ""
		var face := 0
		for deg: float in [0.0, 0.5, 1.0, 1.5, 2.5]:
			for off: float in [-0.012, -0.004, 0.0, 0.004, 0.012, 0.03]:
				var v = _car(model, Vector3(0, 0, 0))
				await wait(0.2)
				# Hinterrad rechts genau an der Kante, das Vorderrad schon oben
				var rear: Vector3 = v.wheels[0].global_position
				for w in v.wheels:
					if w.global_position.x > 0.0 and w.global_position.z > 0.0:
						rear = w.global_position
				var step := StaticBody3D.new()
				step.collision_layer = 1
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(20, 0.14, 160)
				cs.shape = bs
				step.add_child(cs)
				step.rotation.y = deg_to_rad(deg)
				var out := step.basis.x
				step.position = Vector3(rear.x, 0.07, rear.z) + out * (10.0 + off)
				root.add_child(step)
				await physics_frame
				v.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.0, 0)))
				var from: Vector3 = v.global_position
				v.test_input = Vector2(1.0, 0.0)
				for i in 150:
					await physics_frame
					for w in v.wheels:
						if w.is_in_contact() and w.get_contact_normal().y < 0.5:
							face += 1
				var way: float = from.distance_to(v.global_position)
				if way < worst:
					worst = way
					worst_at = "%.1f Grad, %.0f mm" % [deg, off * 1000.0]
				step.queue_free()
				await _remove(v)
		print("    %s: mindestens %.1f m in 2,5 s (bei %s), %d Bilder an der Seite des Steins" % [model, worst, worst_at, face])
		ok(worst > 6.0, "%s kommt überall von der Kante weg (%.1f m)" % [model, worst])


# --- Unfall ---

func _test_crash() -> void:
	print("Unfall: 50 km/h gegen die Wand")
	var wall := _wall(-60.0)
	var v = _car("van", Vector3(0, 0, 0))
	await wait(1.0)
	var parts_before: int = CarFxC.part_count()
	var gs: Node = root.get_node("GameState")
	gs.health = 100.0
	v.linear_velocity = -v.global_transform.basis.z * (50.0 / 3.6)
	v.test_input = Vector2(0, 0)
	var crashed := [0.0, 0]
	v.crashed.connect(func(imp: float, _c: Object) -> void: crashed[0] = imp; crashed[1] += 1)
	var t := 0.0
	while t < 9.0 and crashed[1] == 0:
		await physics_frame
		t += 1.0 / 60.0
	await wait(0.6)
	var sev: int = v.last_severity
	print("    Aufprall %.1f m/s, Stufe %d, Schaden %.1f (vorn %.1f), Glas %d, Teile %s, Reifen platt %s, Signale %d" % [
		v.last_impact, sev, v.damage, v.damage_front, v.glass_level, v.lost_parts.keys(), v.wheel_flat, crashed[1]])
	ok(crashed[1] == 1, "Das Signal crashed kommt genau einmal (%d)" % crashed[1])
	ok(v.last_impact > 9.0 and v.last_impact < 17.0, "Der Geschwindigkeitssprung passt zu 50 km/h (%.1f m/s)" % v.last_impact)
	ok(sev >= 3, "Schadensstufe ab SCHWER (%d)" % sev)
	ok(gs.health < 100.0 and gs.health > 0.0, "Der Fahrer nimmt Schaden, überlebt aber 50 km/h (Gesundheit %.1f)" % gs.health)
	var tunnel: Node = CarFxC._tunnel_layer
	ok(tunnel != null and is_instance_valid(tunnel), "Nach dem harten Aufprall gibt es den Tunnelblick")
	ok(v._tunnel_t > 0.0, "Der Tunnelblick läuft nach 0,6 s noch (Rest %.2f s)" % v._tunnel_t)
	ok(v.damage > 30.0 and v.damage < 80.0, "Schaden zwischen 30 und 80 (%.1f)" % v.damage)
	ok(v.glass_level >= 1, "Scheiben sind gesprungen oder heraus (Stufe %d)" % v.glass_level)
	ok(v.lost_parts.has("bumper_f"), "Die vordere Stoßstange ist abgefallen")
	ok(CarFxC.part_count() > parts_before, "Das abgefallene Teil liegt als Körper in der Welt")
	var shown: float = v.car_damage.max_shown_displacement()
	ok(shown > 0.15, "Die Karosserie ist verformt (%.2f m)" % shown)
	# nach dem Unfall: Totalschaden bei sehr hohem Aufprall
	v.repair()
	ok(v.damage == 0.0 and v.glass_level == 0 and v.lost_parts.is_empty(), "Reparieren macht alles wieder heil (Schaden %.1f)" % v.damage)
	wall.queue_free()
	await _remove(v)
	# Reifenplatzer: zieht das Auto zur Seite?
	print("Platter Vorderreifen")
	var drift := {}
	for flat in [false, true]:
		var c = _car("limousine", Vector3(0, 0, 0))
		await wait(1.0)
		if flat:
			CarFxC.burst_tire(c, 0)
		c.linear_velocity = -c.global_transform.basis.z * (40.0 / 3.6)
		c.test_input = Vector2(0.25, 0)
		await wait(3.0)
		drift[flat] = absf(c.global_position.x)
		print("    platt=%s: Seitenabweichung nach 3 s %.2f m, Haftung Rad 0 %.2f" % [flat, drift[flat], c._wheel_ground[0]])
		if flat:
			ok(c._wheel_ground[0] < 0.6, "Ein platter Reifen hält schlecht (Haftungsanteil %.2f)" % c._wheel_ground[0])
		await _remove(c)
	ok(drift[true] > drift[false] + 0.25, "Der platte Vorderreifen zieht das Auto zur Seite (%.2f m gegen %.2f m)" % [drift[true], drift[false]])


func _test_pool() -> void:
	print("Abgefallene Teile: Pool begrenzt")
	var v = _car("kombi", Vector3(0, 0, 0), 0.0, false)
	await wait(0.5)
	for i in PhysicsBalance.PARTS_MAX + 10:
		v.lost_parts.erase("bumper_f")
		CarFxC.drop_part(v, "bumper_f", 12.0)
	var n: int = CarFxC.part_count()
	print("    Teile nach %d Abwürfen: %d (Grenze %d), Budget %s" % [PhysicsBalance.PARTS_MAX + 10, n, PhysicsBalance.PARTS_MAX, BudgetC.text()])
	ok(n <= PhysicsBalance.PARTS_MAX, "Höchstens %d Teile gleichzeitig (%d)" % [PhysicsBalance.PARTS_MAX, n])
	ok(BudgetC.total() >= n and BudgetC.total() <= PhysicsBalance.PHYS_BUDGET, "Das Budget zählt die Teile mit (%d von %d)" % [BudgetC.total(), PhysicsBalance.PHYS_BUDGET])
	# Verfall: nach PART_LIFE Sekunden weg (wir kürzen die Zeit künstlich über expire_part)
	for p in CarFxC.parts.duplicate():
		CarFxC.expire_part(p)
	await wait(1.5)
	ok(CarFxC.part_count() == 0, "Teile verschwinden nach ihrer Lebenszeit (%d übrig)" % CarFxC.part_count())
	await _remove(v)


func _test_fire() -> void:
	print("Totalschaden, Brand, Explosion")
	var v = _car("suv", Vector3(0, 0, 0))
	await wait(1.0)
	# Ziele in der Nähe: Passanten-Attrappe, Kiste, Spieler-Attrappe
	var props = PropsC.new()
	root.add_child(props)
	var crate = props.make_body("crate", Transform3D(Basis.IDENTITY, Vector3(3.5, 0.0, 0.0)))
	await wait(0.6)
	var dummy := _Dummy.new()
	dummy.position = Vector3(-4.0, 0, 2.0)
	root.add_child(dummy)
	dummy.add_to_group("pedestrians")
	dummy.add_to_group("bodies")                    # danach sucht die Druckwelle (`BodyHit.BODIES`, Auftrag 67)
	var crate_x0: float = crate.global_position.x
	var exploded := [false]
	v.exploded.connect(func(_v) -> void: exploded[0] = true)
	v.apply_damage(100.0, Vector3(0, 0.6, -2.0))
	ok(v.wrecked, "Bei 100 Schaden ist das Auto ein Wrack")
	ok(v.power_factor() <= Balance.CAR_POWER_MIN + 0.001, "Das Wrack hat nur Restleistung (%.2f)" % v.power_factor())
	v.test_input = Vector2(1, 0)
	await wait(1.0)
	ok(absf(v.forward_speed()) < 0.5, "Das Wrack fährt nicht mehr (Tempo %.2f)" % v.forward_speed())
	ok(not v.burning, "Es brennt erst mit Verzögerung")
	await wait(PhysicsBalance.FIRE_DELAY)
	ok(v.burning, "Nach %.1f s brennt das Wrack" % PhysicsBalance.FIRE_DELAY)
	await wait(PhysicsBalance.EXPLODE_DELAY + 1.0)
	print("    Explosion: %s (explodiert=%s), Kiste bewegt %.2f m, Attrappe getroffen %d, erschreckt %d" % [exploded[0], v.has_exploded, absf(crate.global_position.x - crate_x0), dummy.hits, dummy.panics])
	ok(v.has_exploded, "Nach %.0f s Brand ist die Explosion vorbei" % PhysicsBalance.EXPLODE_DELAY)
	ok(exploded[0], "Jedes brennende Wrack explodiert wirklich")
	if exploded[0]:
		ok(absf(crate.global_position.x - crate_x0) > 0.5 or crate.global_position.y > 0.2, "Die Druckwelle bewegt leichte Körper (%.2f m)" % absf(crate.global_position.x - crate_x0))
		ok(dummy.hits + dummy.panics > 0, "Umstehende werden getroffen oder erschrecken")
	ok(v.wrecked and v.is_inside_tree(), "Das Wrack bleibt stehen")
	crate.queue_free()
	props.queue_free()
	dummy.queue_free()
	await _remove(v)


func _test_car_fall() -> void:
	print("Auto unter dem Boden")
	var v = _car("suv", Vector3(12.0, 0, -30.0))
	await wait(1.5)
	var home: Vector3 = v.global_position
	v.global_position = home + Vector3(6.0, -2.5, -4.0)
	v.linear_velocity = Vector3(3.0, -4.0, 0.0)
	await wait(2.0)
	ok(v.global_position.distance_to(home) < 0.4 and v.linear_velocity.length() < 0.5, "Durch den Boden gefallen: es steht wieder dort, wo es zuletzt stand (%.2f m daneben)" % v.global_position.distance_to(home))
	await _remove(v)


## Attrappe für Passanten: zählt Treffer und Schreck.
class _Dummy:
	extends Node3D
	var hits := 0
	var panics := 0

	func take_hit(_dir: Vector3, _dmg: float, _pos: Vector3) -> void:
		hits += 1

	func panic(_from: Vector3) -> void:
		panics += 1


# --- Gegenstände ---

func _test_props() -> void:
	print("Gegenstände: Schlaf, Obergrenze, Tempo")
	var props = PropsC.new()
	root.add_child(props)
	var before: int = props.active_count
	var crate = props.make_body("crate", Transform3D(Basis.IDENTITY, Vector3(40, 0.0, 0.0)))
	var bin = props.make_body("planter", Transform3D(Basis.IDENTITY, Vector3(42, 0.0, 0.0))) if false else null
	var bottle = props.make_body("bottle", Transform3D(Basis.IDENTITY, Vector3(41, 0.0, 1.0)), 1)
	await wait(0.3)
	crate.apply_central_impulse(Vector3(1, 0.3, 0) * 14.0 * 3.0)
	bottle.apply_central_impulse(Vector3(0.0, 0.1, 1.0) * 0.4 * 2.0)
	var slept_t := -1.0
	var t := 0.0
	var crate_moved0: float = crate.global_position.x
	while t < 12.0 and slept_t < 0.0:
		await physics_frame
		t += 1.0 / 60.0
		if crate.sleeping and bottle.sleeping:
			slept_t = t
	print("    Kiste verschoben %.2f m, beide schlafen nach %.2f s (Grenze %.1f s Ruhe)" % [absf(crate.global_position.x - crate_moved0), slept_t, PhysicsBalance.PROP_REST_TIME])
	ok(slept_t > 0.0 and slept_t < 11.0, "Gegenstände schlafen nach einem Stoß von selbst ein (nach %.2f s)" % slept_t)
	# Tempogrenze: riesiger Stoß
	var rocket = props.make_body("crate", Transform3D(Basis.IDENTITY, Vector3(60, 1.0, 0.0)))
	await physics_frame
	rocket.linear_velocity = Vector3(500, 0, 0)
	await wait(0.2)
	ok(rocket.linear_velocity.length() <= PhysicsBalance.PROP_MAX_SPEED + 1.0, "Die Geschwindigkeit eines Gegenstands bleibt begrenzt (%.1f m/s)" % rocket.linear_velocity.length())
	ok(props.active_count >= before, "active_count zählt mit")
	# Auto schiebt eine Kiste weg
	var v = _car("van", Vector3(0, 0, 100))
	await wait(1.0)
	# Drei Kisten übereinander (die unterste passt unter das Chassis, die oberen trifft die Stoßstange)
	var stack: Array = []
	for k in 3:
		stack.append(props.make_body("crate", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.31 * k, 85.0))))
	await wait(0.5)
	v.linear_velocity = -v.global_transform.basis.z * 8.0
	v.test_input = Vector2(0.4, 0)
	await wait(3.0)
	var far := 0.0
	for b in stack:
		far = maxf(far, b.global_position.distance_to(Vector3(0, b.global_position.y, 85.0)))
	print("    Auto z=%.1f, am weitesten verschobene Kiste %.1f m" % [v.global_position.z, far])
	ok(far > 2.0, "Ein schweres Auto schiebt Gegenstände weg (%.1f m)" % far)
	var big = stack[0]
	print("    Budget: %s" % BudgetC.text())
	await _remove(v)
	for b in [crate, bottle, rocket] + stack:
		b.queue_free()
	props.queue_free()
	await physics_frame


# --- Körper ---

func _test_ragdoll() -> void:
	print("Ragdoll: Aufprall von außen")
	var nav := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-200, 0, -200), Vector3(200, 0, -200), Vector3(200, 0, 200), Vector3(-200, 0, 200)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	nav.navigation_mesh = nm
	root.add_child(nav)
	var pl := Node3D.new()
	pl.add_to_group("player")
	pl.position = Vector3(0, 0, 400)
	root.add_child(pl)
	await wait(0.2)
	var p = PedC.new()
	root.add_child(p)
	p.setup(701, {}, "civil")
	p.global_position = Vector3(200, 0.02, 200)
	await wait(0.5)
	var hips0: Vector3 = p.global_position
	var ok_call: bool = RagdollC.apply_impact(p, Vector3(10, 2, 0), hips0 + Vector3(0, 0.9, 0))
	await wait(0.4)
	var hips1: Vector3 = RagdollC.bone_world(p.ragdoll, p.skeleton, "DEF-hips").origin if int(p.state) == 2 else p.global_position
	var speed_peak: float = RagdollC.max_speed(p.ragdoll)
	print("    Aufprall angenommen: %s, Zustand %d, Hüfte bewegt %.2f m, größte Körperteil-Geschwindigkeit %.1f m/s" % [ok_call, int(p.state), hips1.distance_to(hips0), speed_peak])
	ok(ok_call, "apply_impact nimmt den Stoß an und startet die Ragdoll")
	ok(hips1.distance_to(hips0) > 0.8, "Die Figur wird fortgeschleudert (%.2f m in 0,4 s)" % hips1.distance_to(hips0))
	# Obergrenze: ein absurd großer Stoß wird gedeckelt
	var p2 = PedC.new()
	root.add_child(p2)
	p2.setup(702, {}, "civil")
	p2.global_position = Vector3(205, 0.02, 205)
	await wait(0.3)
	RagdollC.apply_impact(p2, Vector3(80, 0, 0), p2.global_position + Vector3(0, 0.9, 0))
	await physics_frame
	var sp2: float = RagdollC.max_speed(p2.ragdoll)
	ok(sp2 <= PhysicsBalance.RAGDOLL_IMPACT_MAX * 1.2 + 0.5, "Die Geschwindigkeit nach einem riesigen Stoß bleibt gedeckelt (%.1f m/s)" % sp2)
	# Liegen: kein Zittern, nichts im Boden (gemessen, solange die Figur als Ragdoll läuft)
	var lowest := 9.0
	var calm := 0.0
	var frames := 0
	for i in 240:
		await physics_frame
		if int(p.state) == 2:
			frames += 1
			calm = RagdollC.max_speed(p.ragdoll)
			if i > 40:
				for pb in RagdollC.bodies(p.ragdoll):
					lowest = minf(lowest, pb.global_position.y)
	print("    Ragdoll lief %d Bilder, zuletzt %.3f m/s, tiefster Körper y=%.3f, Endzustand %d" % [frames, calm, lowest, int(p.state)])
	ok(calm < 0.6 or int(p.state) != 2, "Die Ragdoll kommt zur Ruhe (%.3f m/s)" % calm)
	ok(lowest > -0.08, "Kein Körperteil steckt im Boden (tiefster y %.3f)" % lowest)
	p.queue_free()
	p2.queue_free()
	nav.queue_free()
	pl.queue_free()


func _test_fall() -> void:
	print("Sturzschaden")
	var g := 22.0
	var d2: float = FallC.damage_for_height(FallC.height_of(sqrt(2.0 * g * 2.0), g))
	var d6: float = FallC.damage_for_height(FallC.height_of(sqrt(2.0 * g * 6.0), g))
	var d20: float = FallC.damage_for_height(FallC.height_of(sqrt(2.0 * g * 20.0), g))
	print("    Schaden: 2 m %.1f, 6 m %.1f, 20 m %.1f" % [d2, d6, d20])
	ok(d2 == 0.0, "Aus 2 m (Treppe, Sprung) passiert nichts (%.1f)" % d2)
	ok(d6 > 20.0 and d6 < 60.0, "Aus 6 m (Dach) tut es weh (%.1f)" % d6)
	ok(d20 >= 100.0, "Aus 20 m ist es tödlich (%.1f)" % d20)


# --- Randfälle (Prüfung des Strangs): freigegebene Gegenüber, NaN, Zähler, Aufräumen ---

func _test_edges() -> void:
	print("Randfälle: freigegebenes Gegenüber, NaN, Budget-Zähler, Wrack und Aufräumen")
	var gs: Node = root.get_node("GameState")
	gs.health = 100.0
	gs.down = false
	var v = _car("kombi", Vector3(0, 0, 0), 0.0, false)
	await wait(0.6)
	# 1. Das Gegenüber ist beim verzögerten Aufruf schon freigegeben: der Schaden darf nicht verloren gehen
	var other := Node3D.new()
	root.add_child(other)
	var oid := other.get_instance_id()
	v.call_deferred("_deferred_hit", 14.0, v.global_position + Vector3(0, 0.5, -2.0), oid)
	other.free()
	await physics_frame
	await physics_frame
	ok(v.damage > 0.0, "Ein freigegebenes Gegenüber lässt den verzögerten Schaden nicht verfallen (Schaden %.1f)" % v.damage)
	# 2. NaN und INF vergiften weder Auto noch Spieler
	var dmg0: float = v.damage
	v.take_hit(NAN, v.global_position)
	v.take_hit(INF, v.global_position)
	v.take_hit(12.0, Vector3(NAN, 0, 0))
	v.apply_damage(NAN, Vector3.ZERO)
	ok(is_finite(v.damage) and v.damage == dmg0, "NaN/INF als Aufprall oder Schaden werden ignoriert (Schaden %.1f)" % v.damage)
	gs.health = 100.0
	var player := Node3D.new()
	player.set_meta("x", 1)
	var fd0: float = FallC.landed(player, NAN)
	var fd1: float = FallC.landed(player, -INF)
	ok(fd0 == 0.0 and gs.health == 100.0, "Sturzschaden mit NaN tut nichts (Gesundheit %.1f)" % gs.health)
	ok(fd1 == 0.0 or fd1 <= 100.0, "Sturzschaden mit unendlicher Geschwindigkeit bleibt höchstens 100 (%.1f)" % fd1)
	gs.health = 100.0
	gs.down = false
	player.free()
	# 3. Wrack, Brand, Reparatur: alles wieder normal (kein hängender Zustand)
	v.apply_damage(100.0, Vector3(0, 0.6, -2.0))
	await wait(PhysicsBalance.FIRE_DELAY + 0.5)
	ok(v.wrecked and v.burning, "Totalschaden brennt")
	v.repair()
	ok(not v.wrecked and not v.burning and not v.has_exploded and v.glass_level == 0, "Reparieren nimmt Wrack, Brand und Explosion zurück")
	ok(v._flames == null and v._fire_light == null, "Die Flammen sind aufgeräumt")
	await wait(0.3)
	ok(v.power_factor() > 0.99, "Das reparierte Auto hat wieder volle Leistung (%.2f)" % v.power_factor())
	# 4. Tunnelblick: gehört das Bild dem freigegebenen Auto, legt das nächste es neu an
	var v2 = _car("klein", Vector3(10, 0, 0), 0.0, false)
	CarFxC.tunnel_vision(v2, 0.4)
	var layer1: Node = CarFxC._tunnel_layer
	ok(layer1 != null and is_instance_valid(layer1), "Tunnelblick wird angelegt")
	v2.free()
	await physics_frame
	ok(not is_instance_valid(layer1), "Mit dem Auto ist auch der Tunnelblick weg")
	CarFxC.tunnel_vision(v, 0.3)
	ok(CarFxC._tunnel_layer != null and is_instance_valid(CarFxC._tunnel_layer) and CarFxC._tunnel_layer != layer1, "Ein neuer Tunnelblick entsteht am nächsten Auto")
	# 5. Teile: Verfall eines schon freigegebenen Teils und eines ohne Baum
	var part: RigidBody3D = CarFxC.drop_part(v, "door_l", 14.0)
	part.free()
	CarFxC.expire_part(part)
	CarFxC.expire_part(null)
	ok(CarFxC.part_count() == 0 or CarFxC.part_count() <= PhysicsBalance.PARTS_MAX, "expire_part mit freigegebenem Teil bricht nicht ab (%d)" % CarFxC.part_count())
	v.repair()
	# 6. parked_car_hit: freigegebener oder fremder Körper
	var props = PropsC.new()
	root.add_child(props)
	var junk := Node3D.new()
	root.add_child(junk)
	props._on_parked_hit({"body": junk, "impact": 8.0, "dir": Vector3(0, 0, -1), "pos": Vector3.ZERO})
	var gone := Node3D.new()
	root.add_child(gone)
	gone.free()
	props._on_parked_hit({"body": gone, "impact": 8.0})
	props._on_parked_hit({})
	ok(props._jolts.is_empty(), "Ruckeln ignoriert Körper ohne Parkauto-Angabe, freigegebene und leere Meldungen")
	junk.queue_free()
	props.queue_free()
	# 7. Budget-Zähler der Ragdolls: doppelt starten zählt einmal, Freigeben mitten in der Simulation zählt ab
	var nav := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-200, 0, -200), Vector3(200, 0, -200), Vector3(200, 0, 200), Vector3(-200, 0, 200)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	nav.navigation_mesh = nm
	root.add_child(nav)
	var pl := Node3D.new()
	pl.add_to_group("player")
	pl.position = Vector3(0, 0, 400)
	root.add_child(pl)
	await wait(0.2)
	var r0: int = BudgetC.ragdolls
	var p = PedC.new()
	root.add_child(p)
	p.setup(711, {}, "civil")
	p.global_position = Vector3(300, 0.02, 300)
	await wait(0.4)
	ok(not RagdollC.apply_impact(p, Vector3(NAN, 0, 0), p.global_position), "apply_impact lehnt NaN ab")
	ok(not RagdollC.apply_impact(null, Vector3(1, 0, 0), Vector3.ZERO), "apply_impact lehnt null ab")
	var dead_node := Node3D.new()
	dead_node.free()
	ok(not RagdollC.apply_impact(dead_node, Vector3(1, 0, 0), Vector3.ZERO), "apply_impact lehnt eine freigegebene Figur ab")
	ok(RagdollC.apply_impact(p, Vector3(6, 1, 0), p.global_position + Vector3(0, 0.9, 0)), "apply_impact startet die Ragdoll")
	ok(BudgetC.ragdolls == r0 + 1, "Eine laufende Ragdoll zählt einmal im Budget (%d statt %d)" % [BudgetC.ragdolls, r0 + 1])
	RagdollC._count(p.ragdoll)
	RagdollC._count(p.ragdoll)
	ok(BudgetC.ragdolls == r0 + 1, "Mehrfaches Zählen derselben Ragdoll ändert nichts (%d)" % BudgetC.ragdolls)
	p.free()
	await physics_frame
	ok(BudgetC.ragdolls == r0, "Wird die Figur mitten in der Simulation freigegeben, zählt sie nicht weiter (%d, vorher %d)" % [BudgetC.ragdolls, r0])
	ok(BudgetC.total() >= 0, "Budget bleibt nicht negativ (%d)" % BudgetC.total())
	# 7b. Versetzen mitten im Fall (Neues Spiel, Cheat, Zurücksetzen) ist kein Sturz
	var PlayerC = load("res://scripts/player.gd")
	var pw = PlayerC.new()
	root.add_child(pw)
	pw.global_position = Vector3(0, 0.05, 0)
	await wait(0.6)
	gs.health = 100.0
	gs.down = false
	pw.global_position = Vector3(0, 40.0, 0)
	await wait(0.8)
	ok(pw.velocity.y < -8.0, "Der Spieler fällt (%.1f m/s)" % pw.velocity.y)
	pw.global_position = Vector3(0, 0.05, 0)       # versetzt auf den Boden, mit noch laufendem Fallwert
	pw.velocity = Vector3.ZERO
	await wait(0.6)
	ok(gs.health >= 99.9, "Versetzen aus dem Fall macht keinen Sturzschaden (Gesundheit %.1f)" % gs.health)
	pw.global_position = Vector3(0, 7.0, 0)
	await wait(1.0)
	ok(gs.health < 99.0, "Ein echter Sturz aus 7 m tut weh (Gesundheit %.1f)" % gs.health)
	gs.health = 100.0
	pw.queue_free()
	# 8. Über dem Budget aktiviert PhysProps nichts mehr
	BudgetC.props = PhysicsBalance.PHYS_BUDGET + 5
	ok(BudgetC.over_budget(), "Über dem Budget meldet over_budget() wahr")
	BudgetC.props = 0
	ok(not BudgetC.over_budget(), "Und danach wieder falsch")
	nav.queue_free()
	pl.queue_free()
	await _remove(v)

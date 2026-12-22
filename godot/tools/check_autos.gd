extends SceneTree
## Prüfskript Autos (Auftrag 56): godot --headless --path godot --fixed-fps 60 --script tools/check_autos.gd
## Misst, ob ein Auto beim Einsteigen, Aussteigen, Wiedereinsteigen und beim ersten Gasgeben ruhig bleibt: Ausschlag der Karosserie
## (so wie sie gezeichnet wird: Physik mal Bild-Nicken) gegen die Lage im Augenblick der Übernahme.
##   1. Testfläche: jedes Modell geparkt, auf einer Schräge, halb auf dem Bordstein, aus dem Verkehr mit 8 und 13 m/s.
##   2. Echte Welt: geparkte Autos aus `placement.json` über den echten Weg (`main._on_request_enter`).
##   3. Fahren je Modell: Beschleunigung, Ansprechen der Lenkung, Handbremse kurz und lang (Drift bleibt fangbar).
##   4. Modelle: Knoten, Maße, Räder, Dreiecke, Dach für den Lichtbalken.
## `-- --alt` nimmt den alten Weg (0,25 m über dem Boden absetzen) als Vergleich, `-- --nur=ruhe|fahren|bordstein|welt|modelle` nur einen Teil.

const MM_PARKED := 4.0            # größter Ausschlag (mm) in den ersten 2 s, geparkt
const DEG_PARKED := 0.25          # ... und Winkel (Grad)
const MM_MOVING := 8.0
const DEG_MOVING := 0.35

var failures := 0
var checks := 0
var old_way := false
var only := ""
var VehicleC
var ModelsC
var main: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a) == "--alt":
			old_way = true
		elif String(a).begins_with("--nur="):
			only = String(a).substr(6)
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_autos.json"
	gs.autosave_enabled = false
	gs.delete_save()
	VehicleC = load("res://scripts/vehicle.gd")
	ModelsC = load("res://scripts/car_models.gd")
	await process_frame
	if only == "" or only == "modelle":
		_test_models()
	if only == "" or only == "ruhe":
		await _test_rest()
	if only == "" or only == "fahren":
		await _test_drive()
	if only == "" or only == "bordstein":
		await _test_curb()
	if only == "" or only == "welt":
		await _test_world()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	gs.delete_save()
	quit(1 if failures > 0 else 0)


func _box(size: Vector3, xf: Transform3D) -> void:
	var fb := StaticBody3D.new()
	fb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	fb.add_child(cs)
	fb.transform = xf
	root.add_child(fb)


## Auto auf dem neuen Weg (`Vehicle.place`) oder wie früher (0,25 m über dem Boden, Tempo danach).
func _take(model: String, xf: Transform3D, vel: Vector3):
	var v = VehicleC.new()
	root.add_child(v)
	v.setup(model, Color(0.2, 0.3, 0.6))
	if old_way or not v.has_method("place"):
		v.global_transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.25, 0))
		v.linear_velocity = vel
	else:
		v.place(xf, vel)
	v.test_input = Vector2(0, 0)
	v.set_driver(true)
	return v


func _shown(v) -> Transform3D:
	return v.global_transform * v.body_mi.transform


## Größter Ausschlag gegen `from` über `sec` Sekunden: [mm senkrecht, Grad Neigung]. Fahrt entlang und Gieren zählen nicht.
func _swing(v, from: Transform3D, sec: float) -> Array:
	var mm := 0.0
	var deg := 0.0
	for i in int(sec * 60.0):
		await physics_frame
		var t := _shown(v)
		mm = maxf(mm, absf(t.origin.y - from.origin.y) * 1000.0)
		deg = maxf(deg, rad_to_deg(t.basis.y.angle_to(from.basis.y)))
	return [mm, deg]


func _test_rest() -> void:
	print("Ruhelage je Modell (Ausschlag in den ersten 2 s)%s" % (" – ALTER WEG" if old_way else ""))
	_box(Vector3(600, 2, 600), Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)))
	_box(Vector3(40, 0.28, 400), Transform3D(Basis.IDENTITY, Vector3(-60, 0.0, 0)))              # Bordstein: Kante bei x = −40, 14 cm hoch
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(5.0))
	_box(Vector3(200, 2, 60), Transform3D(tilt, Vector3(150, 3.0, 0) - tilt.y))
	for i in 3:
		await physics_frame
	var row := 0
	for model in ModelsC.NAMES:
		row += 1
		var z := -140.0 + row * 25.0
		for case in ["flach", "Bordstein", "Schräge", "Verkehr 8", "Verkehr 13"]:
			var xf := Transform3D(Basis.IDENTITY, Vector3(-20 + 8 * (row % 3), 0, z))
			var vel := Vector3.ZERO
			match case:
				"Bordstein":
					xf.origin = Vector3(-40, 0, z)            # linke Räder auf dem Gehweg
				"Schräge":
					xf = Transform3D(Basis.IDENTITY, Vector3(80 + 12 * row, 3.0, 0))
				"Verkehr 8":
					xf.origin = Vector3(row * 4.0, 0, 200)
					vel = Vector3(0, 0, -8)
				"Verkehr 13":
					xf.origin = Vector3(row * 4.0, 0, 200)
					vel = Vector3(0, 0, -13)
			var v = _take(model, xf, vel)
			var start: Transform3D = _shown(v)
			var s: Array = await _swing(v, start, 2.0)
			var moving := vel != Vector3.ZERO
			var lim_mm := MM_MOVING if moving else MM_PARKED
			var lim_deg := DEG_MOVING if moving else DEG_PARKED
			if case == "Schräge":
				# das Auto rollt ohne Bremse nicht los; gemessen wird nur die Neigung und dass es stehen bleibt
				ok(s[1] <= lim_deg and s[0] <= 12.0, "%-10s %-10s %6.1f mm %5.2f°" % [model, case, s[0], s[1]])
			else:
				ok(s[0] <= lim_mm and s[1] <= lim_deg, "%-10s %-10s %6.1f mm %5.2f°  (Lage y %.3f)" % [model, case, s[0], s[1], v.global_position.y])
			if case == "flach":
				# Aussteigen und Wiedereinsteigen, dann erstes Gas: kein Sprung
				start = _shown(v)
				v.set_driver(false)
				var a: Array = await _swing(v, start, 0.7)
				v.set_driver(true)
				var b: Array = await _swing(v, start, 0.7)
				ok(maxf(a[0], b[0]) <= 1.5 and maxf(a[1], b[1]) <= 0.1, "%-10s aus/ein     %6.1f mm %5.2f°" % [model, maxf(a[0], b[0]), maxf(a[1], b[1])])
				v.test_input = Vector2(1, 0)
				var prev := _shown(v)
				var jump := 0.0
				var pitch := 0.0
				for i in 60:
					await physics_frame
					var t := _shown(v)
					jump = maxf(jump, rad_to_deg(t.basis.y.angle_to(prev.basis.y)))
					pitch = maxf(pitch, rad_to_deg(t.basis.y.angle_to(start.basis.y)))
					prev = t
				ok(jump < 0.35 and pitch < 4.0, "%-10s erstes Gas  %5.2f° je Bild, hebt sich %4.2f°" % [model, jump, pitch])
			v.queue_free()
			await physics_frame


func _test_world() -> void:
	for n in root.get_children():                       # Prüfplatz abbauen, seine Böden und Bordsteine liegen sonst in der Stadt
		if n is StaticBody3D or n.is_in_group("vehicles"):
			n.free()
	await physics_frame
	print("Echte Welt: geparkte Autos über E%s" % (" – ALTER WEG" if old_way else ""))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	for i in 5:
		await physics_frame
	await _curbs_in_world(main.get_world_3d().direct_space_state)
	var bodies: Array = main.world.parked.duplicate()
	var worst := [0.0, 0.0]
	var bad := 0
	var n := 0
	var on_curb := 0
	for i in range(0, bodies.size(), maxi(1, int(bodies.size() / 40.0))):
		var b = bodies[i]
		var from: Transform3D = b.global_transform
		main.player.global_position = from.origin + Vector3(0, 1, 0)
		main._on_request_enter(b)
		var v = main.current_vehicle
		v.test_input = Vector2(0, 0)
		var lead := _shown(v)
		var jump_mm := absf(lead.origin.y - from.origin.y) * 1000.0
		var s: Array = await _swing(v, lead, 1.5)
		n += 1
		var hi := 0.0
		for w in v.wheels:
			hi = maxf(hi, w.get_contact_point().y if w.is_in_contact() else 0.0)
		if hi > 0.05:
			on_curb += 1
		if s[0] > MM_PARKED or s[1] > DEG_PARKED or jump_mm > 5.0:
			bad += 1
			print("    ", v.model_name, " ", from.origin, " Sprung %.0f mm, danach %.1f mm %.2f°, höchstes Rad %.2f" % [jump_mm, s[0], s[1], hi])
		worst = [maxf(worst[0], s[0]), maxf(worst[1], s[1])]
		main.exit_vehicle()
		v.queue_free()
		await physics_frame
	ok(bad == 0, "%d geparkte Autos übernommen: größter Ausschlag %.1f mm, %.2f°, %d mit Rad auf dem Bordstein, %d auffällig" % [n, worst[0], worst[1], on_curb, bad])


## Auf den Bürgersteig fahren (Kante 14 cm): Räder und Federn arbeiten, die Karosserie stößt nicht an. Winkel 90° = frontal.
## Ruck = größte Änderung des senkrechten Tempos je Zehntelsekunde (in g), Nick = größte Neigung, dazu Tempoverlust gegen eine Fahrt
## ohne Kante, Unfallmeldungen und Schaden.
func _test_curb() -> void:
	print("Bordstein 14 cm, aus dem Rollen")
	_box(Vector3(900, 2, 900), Transform3D(Basis.IDENTITY, Vector3(3000, -1, 0)))
	_box(Vector3(900, 0.28, 400), Transform3D(Basis.IDENTITY, Vector3(3000, 0.0, -200)))       # Kante bei z = 0
	await physics_frame
	for model in ModelsC.NAMES:
		var worst := {"loss": 0.0, "jerk": 0.0, "nick": 0.0, "dmg": 0.0, "crash": 0}
		var row := ""
		for kmh: float in [10.0, 30.0, 50.0, 80.0]:
			for deg: float in [90.0, 45.0, 15.0]:
				var r: Dictionary = await _curb_run(model, kmh, deg)
				row += "\n      %3.0f km/h %2.0f°: Verlust %4.1f km/h, Ruck %4.2f g, Neigung %4.1f°, Schaden %.1f, Meldungen %d%s" % [
					kmh, deg, r["loss"], r["jerk"], r["nick"], r["dmg"], r["crash"], "" if r["up"] else ", NICHT OBEN"]
				if kmh > 10.0:
					worst["loss"] = maxf(worst["loss"], r["loss"] / kmh)
				worst["jerk"] = maxf(worst["jerk"], r["jerk"])
				worst["nick"] = maxf(worst["nick"], r["nick"])
				worst["dmg"] = maxf(worst["dmg"], r["dmg"])
				worst["crash"] += r["crash"]
		print("    ", model, row)
		ok(worst["loss"] < 0.04 and worst["jerk"] < 0.8 and worst["nick"] < 7.0 and worst["dmg"] == 0.0 and worst["crash"] == 0,
			"%-10s Verlust höchstens %.0f %%, Ruck %.2f g, Neigung %.1f°, Schaden %.1f, Meldungen %d" % [model, worst["loss"] * 100.0, worst["jerk"], worst["nick"], worst["dmg"], worst["crash"]])


func _curb_run(model: String, kmh: float, deg: float) -> Dictionary:
	var a := deg_to_rad(90.0 - deg)
	var basis := Basis(Vector3.UP, a)
	var dir := -basis.z
	var v0 := kmh / 3.6
	var dist := 4.0 / maxf(sin(deg_to_rad(deg)), 0.2) + v0 * 0.3
	var v = _take(model, Transform3D(basis, Vector3(3000, 0, 0) - dir * dist), dir * v0)
	var crashes := [0]
	v.crashed.connect(func(_i: float, _c: Object) -> void: crashes[0] += 1)
	var gas := 0.06 if kmh > 10.0 else 0.12
	v.test_input = Vector2(gas, 0)
	var vy: Array[float] = []
	var out := {"loss": 0.0, "jerk": 0.0, "nick": 0.0, "dmg": 0.0, "crash": 0, "up": false}
	var before := 0.0
	var low := INF
	var frames := int((dist + 7.0 / maxf(sin(deg_to_rad(deg)), 0.2)) / v0 * 60.0) + 30
	var hit_at := -1
	for i in frames:
		await physics_frame
		vy.append(v.linear_velocity.y)
		if i >= 6 and (v.global_position + dir * v.size.z * 0.5).z < 1.0:          # erst kurz vor der Kante, das Absetzen zählt woanders
			out["jerk"] = maxf(out["jerk"], absf(vy[i] - vy[i - 6]) / 0.1 / 9.8)
		var up: Vector3 = v.global_transform.basis.y
		out["nick"] = maxf(out["nick"], rad_to_deg(up.angle_to(Vector3.UP)))
		var sp: float = Vector2(v.linear_velocity.x, v.linear_velocity.z).length() * 3.6
		var nose: Vector3 = v.global_position + dir * v.size.z * 0.5
		if nose.z > 0.2:
			before = sp
		else:
			if hit_at < 0:
				hit_at = i
			if i < hit_at + 45:
				low = minf(low, sp)
	out["loss"] = maxf(before - low, 0.0)
	out["dmg"] = v.damage
	out["crash"] = crashes[0]
	out["up"] = v.global_position.y > 0.1
	v.queue_free()
	await process_frame
	return out


## Fahrgefühl in Zahlen: Jedes Modell fährt anders, spricht schnell an und lässt sich aus dem Drift wieder fangen.
func _test_drive() -> void:
	print("Fahren je Modell")
	_box(Vector3(3000, 2, 3000), Transform3D(Basis.IDENTITY, Vector3(0, -21, 0)))
	var sprint := {}
	for model in ModelsC.NAMES:
		var v = _take(model, Transform3D(Basis.IDENTITY, Vector3(0, -20, 0)), Vector3.ZERO)
		v.test_input = Vector2(1, 0)
		var t50 := 0.0
		var t100 := 0.0
		for i in 1800:
			await physics_frame
			var kmh: float = v.forward_speed() * 3.6
			if t50 == 0.0 and kmh >= 50.0:
				t50 = i / 60.0
			if kmh >= 100.0:
				t100 = i / 60.0
				break
		sprint[model] = t100
		# Lenkung: bei 50 km/h voll einschlagen, Zeit bis 80 % der Gierrate
		v.place(Transform3D(Basis.IDENTITY, Vector3(0, -20, 0)), Vector3(0, 0, -50.0 / 3.6))
		v.test_input = Vector2(0.25, 0)
		for i in 20:
			await physics_frame
		v.test_input = Vector2(0.25, 1)
		var rates: Array[float] = []
		var grip_slip := 0.0
		for i in 90:
			await physics_frame
			rates.append(v.angular_velocity.y)
			grip_slip = maxf(grip_slip, absf(rad_to_deg(v.slip_angle)))
		var top_rate: float = rates.max()
		var resp := 0
		while rates[resp] < top_rate * 0.8:
			resp += 1
		var lat: float = rates[-1] * v.linear_velocity.length() / 9.8
		# Handbremse: kurz ziehen (0,5 s) und loslassen, danach lang (1,5 s) bei vollem Einschlag
		var tap: Array = await _drift(v, 0.5)
		var hold: Array = await _drift(v, 1.5)
		var good: bool = resp < 27 and grip_slip < 12.0
		if model != "firetruck":
			good = good and tap[0] > 8.0 and tap[0] < 50.0 and tap[1] < 2.0 and hold[0] > 15.0 and hold[0] < 75.0 and hold[1] < 2.5
		ok(good, "%-10s 0–50 %.1f s, 0–100 %.1f s, Lenkung %.2f s, %.2f g, Drift kurz %.0f° (gefangen nach %.1f s, Richtung %.0f°), lang %.0f° (%.1f s, %.0f°)" % [
			model, t50, t100, resp / 60.0, lat, tap[0], tap[1], tap[2], hold[0], hold[1], hold[2]])
		v.queue_free()
		await process_frame
	ok(sprint["coupe"] < sprint["limousine"] and sprint["kompakt"] < sprint["klein"] and sprint["limousine"] < sprint["van"], "Coupé, Kompaktsportler, Limousine und Van beschleunigen verschieden")


## Handbremsdrift aus 60 km/h: [größter Schwimmwinkel, Sekunden bis unter 5° nach dem Lösen, Kursänderung].
func _drift(v, sec: float) -> Array:
	v.place(Transform3D(Basis.IDENTITY, Vector3(0, -20, 0)), Vector3(0, 0, -60.0 / 3.6))
	v.test_input = Vector2(0.3, 0)
	for i in 30:
		await physics_frame
	v.test_input = Vector2(0.3, 1)
	v.test_hand = true
	var peak := 0.0
	var turned := 0.0
	var last: float = v.rotation.y
	var caught := 9.0
	for i in int(sec * 60.0) + 240:
		if i == int(sec * 60.0):
			v.test_hand = false
			v.test_input = Vector2(0.3, 0)
		await physics_frame
		var s := absf(rad_to_deg(v.slip_angle))
		peak = maxf(peak, s)
		turned += rad_to_deg(angle_difference(last, v.rotation.y))
		last = v.rotation.y
		if i > sec * 60.0:
			if s > 5.0:
				caught = 9.0
			elif caught > 8.0:
				caught = i / 60.0 - sec
	return [peak, caught, turned]


## Echte Bordsteine: sucht neben den geparkten Autos Stellen, an denen der Boden um eine Bordsteinhöhe steigt und dahinter 5 m frei
## sind, und fährt mit 40 km/h hinauf.
func _curbs_in_world(space: PhysicsDirectSpaceState3D) -> void:
	var tried := 0
	var bad := 0
	var most := 0.0
	var spots: Array = []
	for c in main.world.parked:
		spots.append((c as Node3D).global_position)
	main.world.stream.set_streaming(false)              # alle Häuser sind fest, auch die weit weg: sonst sähe die Prüfung unten sie nicht
	for i in 20:
		await physics_frame
	for p0: Vector3 in spots:
		if tried >= 24:
			break
		for k in 24:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 24.0)
			var start := p0 + dir * 5.5
			var edge := -1.0
			var free := true
			var h0 := _ground_at(space, start)
			for s in 40:
				var h := _ground_at(space, start + dir * (s * 0.4))
				if edge < 0.0:
					if h - h0 > 0.09 and h - h0 < 0.2 and s * 0.4 > 3.0:
						edge = s * 0.4
					elif absf(h - h0) > 0.05:
						free = false
						break
				elif absf(h - h0) > 0.22 or s * 0.4 > edge + 5.0:
					free = s * 0.4 > edge + 5.0
					break
			if not free or edge < 0.0:
				continue
			var q := PhysicsShapeQueryParameters3D.new()
			var b := BoxShape3D.new()
			b.size = Vector3(2.4, 1.0, edge + 9.0)
			q.shape = b
			q.collision_mask = 1 | 4 | 16
			q.transform = Transform3D(Basis.looking_at(dir), start + dir * (edge + 2.5) * 0.5 + Vector3(0, h0 + 0.85, 0))
			if not space.intersect_shape(q, 1).is_empty():
				continue
			tried += 1
			var v = VehicleC.new()
			root.add_child(v)
			v.setup(["klein", "limousine", "coupe", "van"][tried % 4], Color.GRAY)
			v.place(Transform3D(Basis.looking_at(dir), Vector3(start.x, h0, start.z)), dir * 40.0 / 3.6)
			v.test_input = Vector2(0.1, 0)
			v.set_driver(true)
			var hits: Array[String] = []
			v.crashed.connect(func(imp: float, c: Object) -> void: hits.append("%s %.1f m/s" % [(c as Node).get_path() if c is Node else "?", imp]))
			var low := INF
			for i in int((edge + 2.5) / (40.0 / 3.6) * 60.0):
				await physics_frame
				low = minf(low, v.linear_velocity.length() * 3.6)
			if (v.global_position - start).dot(dir) + v.size.z * 0.5 < edge:
				tried -= 1                          # stieß vor der Kante an ein geparktes Auto: keine Aussage über den Bordstein
			elif v.damage > 0.0 or low < 35.0:
				bad += 1
				print("    ", v.model_name, " bei ", start.snapped(Vector3.ONE * 0.1), " langsamstes ", snappedf(low, 0.1), " km/h, Schaden ", snappedf(v.damage, 0.1), " Kante nach ", edge, " Richtung ", dir, " steht ", v.global_position, " ", hits)
			else:
				most = maxf(most, 40.0 - low)
			v.queue_free()
			await process_frame
			break
	ok(tried >= 5 and bad == 0, "echte Bordsteine: %d Auffahrten mit 40 km/h, größter Tempoverlust %.1f km/h, %d auffällig" % [tried, most, bad])


func _ground_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 1.5, p.z), Vector3(p.x, p.y - 2.0, p.z), 1))
	return (hit["position"] as Vector3).y if not hit.is_empty() else -99.0


func _test_models() -> void:
	print("Modelle")
	for model in ModelsC.NAMES:
		var p: Dictionary = ModelsC.parts(model)
		var near: ArrayMesh = ModelsC.merged(model)
		var far: ArrayMesh = ModelsC.far(model)
		var a: AABB = p["aabb"]
		var tn := _tris(near)
		var tf := _tris(far)
		ok(p["wheels"].size() == 4 and tn < 12000 and tf < 1300 and absf(a.position.y) < 0.45, "%-10s %s ab y %.2f, nah %d, fern %d Dreiecke, %d Flächen, Räder r %.2f" % [
			model, a.size, a.position.y, tn, tf, near.get_surface_count(), float(p["wheels"][0]["radius"])])


func _tris(m: ArrayMesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		n += int(m.surface_get_array_index_len(s) / 3.0)
	return n

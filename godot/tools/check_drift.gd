extends SceneTree
## `--spiel=1`: im ganzen Spiel mit den echten Tasten (aufsteigen, W und Leertaste, absteigen; Klettern bleibt aus).
## Handbremse der Zweiräder (Auftrag 65): Messreihe Tempo × Lenkung auf einer leeren Fläche. Driftwinkel, Bremsweg, Zeit bis zum
## Fangen, dieselbe Reihe bei 30, 60 und 144 Physikschritten je Sekunde; Burnout, Sturz nur bei Übertreibung, Bordstein, Fahrrad, E-Roller.
##   godot --headless --path godot --script tools/check_drift.gd [-- --tabelle=1]

var checks := 0
var failures := 0
var floor_y := 0.0
var fell := false
var TW: Script


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func _initialize() -> void:
	if "--spiel=1" in OS.get_cmdline_user_args():
		await _in_game()
		print("\n%d Prüfungen, %d Fehler" % [checks, failures])
		quit(1 if failures > 0 else 0)
		return
	await process_frame
	TW = load("res://scripts/two_wheeler.gd")
	_box(Vector3(0, -0.5, 0), Vector3(900, 1, 900))
	_box(Vector3(300, 0.07, 0), Vector3(200, 0.14, 900))              # Bordstein bei x = 200
	var table := {}
	for hz: int in [30, 60, 144]:
		Engine.physics_ticks_per_second = hz
		Engine.max_physics_steps_per_frame = 8
		await physics_frame
		print("== %d Schritte je Sekunde ==" % hz)
		for kind: String in ["motorbike", "moped", "bike"]:
			for kmh: float in ([25.0, 45.0, 80.0, 110.0] if kind == "motorbike" else [20.0, 40.0] if kind == "moped" else [20.0]):
				for steer: float in [0.0, 0.5, 1.0]:
					for gas: float in ([0.0, 1.0] if steer > 0.0 else [0.0]):
						table["%s %d %.1f %d %d" % [kind, int(kmh), steer, int(gas), hz]] = await _slide(kind, kmh, steer, gas, hz)
	print("== Bildraten im Vergleich ==")
	var worst := 0.0
	var worst_way := 0.0
	for k: String in table:
		if k.ends_with(" 60"):
			for other in ["30", "144"]:
				var a: Dictionary = table[k]
				var b: Dictionary = table[k.trim_suffix("60") + other]
				worst = maxf(worst, absf(a["max"] - b["max"]))
				worst_way = maxf(worst_way, absf(a["way"] - b["way"]) / maxf(a["way"], 4.0))
	ok(worst < 3.0, "größter Unterschied im Driftwinkel %.1f Grad" % worst)
	ok(worst_way < 0.08, "größter Unterschied im Weg %.1f %%" % (worst_way * 100.0))
	Engine.physics_ticks_per_second = 60
	await _special()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _box(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = at
	root.add_child(b)


func _bike(kind: String, kmh: float, at := Vector3.ZERO, yaw := 0.0):
	var w = TW.new()
	w.setup(kind)
	root.add_child(w)
	w.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 0.02, 0))
	w.set_mounted(true)
	fell = false
	w.crashed.connect(func(_i: float, _c: Object) -> void: fell = true)
	w.speed = kmh / 3.6
	for i in 6:
		await physics_frame
		w.step(1.0 / Engine.physics_ticks_per_second)
	w.speed = kmh / 3.6
	return w


## 1,1 s Handbremse, dann loslassen und (mit gehaltenem Gas) geradeaus.
func _slide(kind: String, kmh: float, steer: float, gas: float, hz: int) -> Dictionary:
	var w = await _bike(kind, kmh)
	var from: Vector3 = w.global_position
	var top := 0.0
	var jerk := 0.0
	var air := 0.0                       # höchste Lage über der Straße (m)
	var was := 0.0
	var dt := 1.0 / hz
	w.input_steer = steer
	w.input_throttle = gas
	w.input_hand = true
	for i in int(1.1 * hz):
		await physics_frame
		w.step(dt)
		top = maxf(top, absf(w.drift.angle))
		air = maxf(air, w.global_position.y)
		if fell:
			break
	var v_after: float = w.speed
	var way: float = w.global_position.distance_to(from)
	w.input_hand = false
	w.input_steer = 0.0
	var caught := -1.0
	was = w.drift.angle
	var swing := 0.0
	for i in int(2.5 * hz):
		if fell:
			break
		await physics_frame
		w.step(dt)
		jerk = maxf(jerk, absf(w.drift.angle - was) * hz)
		if was != 0.0 and signf(w.drift.angle) != signf(steer):
			swing = maxf(swing, absf(w.drift.angle))
		was = w.drift.angle
		if caught < 0.0 and absf(w.drift.angle) < 0.05:
			caught = float(i + 1) / hz
	var name := "%s %3d km/h, Lenker %.1f, Gas %d" % [kind, int(kmh), steer, int(gas)]
	ok(not fell and air < 0.05 and caught >= 0.0 and caught < 1.3 and swing < 0.04 and jerk < 4.5 and v_after > 0.0 - 0.01,
		"%s: Winkel %.0f°, nach 1,1 s %.0f km/h, Weg %.1f m, gefangen nach %.2f s, schnellste Rückdrehung %.0f °/s, Nachpendeln %.1f°" % [
		name, rad_to_deg(top), v_after * 3.6, way, caught, rad_to_deg(jerk), rad_to_deg(swing)])
	w.free()
	return {"max": rad_to_deg(top), "way": way}


func _run(w, sec: float, each := Callable()) -> void:
	for i in int(sec * 60):
		await physics_frame
		if fell:
			return
		w.step(1.0 / 60.0)
		if each.is_valid():
			each.call()


func _special() -> void:
	print("== Einzelfälle ==")
	# Gegenlenken: von links nach rechts und zurück, mit Gas
	var w = await _bike("motorbike", 70.0)
	w.input_hand = true
	w.input_throttle = 1.0
	w.input_steer = 1.0
	await _run(w, 0.7)
	var left: float = w.drift.angle
	w.input_steer = -1.0
	await _run(w, 0.9)
	var right: float = w.drift.angle
	ok(not fell and left > 0.5 and right < -0.5, "Gegenlenken schwenkt das Heck um: %.0f° → %.0f°" % [rad_to_deg(left), rad_to_deg(right)])
	ok(w.speed > 8.0, "mit Gas bleibt der Drift am Leben (%.0f km/h nach 1,6 s)" % (w.speed * 3.6))
	w.free()
	# Übertreiben: voller Lenker und Vollgas ohne Ende
	w = await _bike("motorbike", 110.0)
	w.input_hand = true
	w.input_throttle = 1.0
	w.input_steer = 1.0
	var clock := {"t": 0.0}
	await _run(w, 6.0, func() -> void: clock["t"] += 1.0 / 60.0)
	ok(fell and clock["t"] > 2.0, "Sturz erst bei Übertreibung (nach %.1f s vollem Einschlag mit Vollgas)" % clock["t"])
	w.free()
	# derselbe Drift, nach 1,8 s aufgemacht: kein Sturz
	w = await _bike("motorbike", 110.0)
	w.input_hand = true
	w.input_throttle = 1.0
	w.input_steer = 1.0
	await _run(w, 1.8)
	w.input_steer = 0.0
	await _run(w, 1.0)
	ok(not fell and absf(w.drift.angle) < 0.2, "Lenker auf: Heck kommt zurück, kein Sturz")
	w.free()
	# Burnout
	for kind: String in ["motorbike", "moped"]:
		w = await _bike(kind, 0.0)
		w.speed = 0.0
		var from: Vector3 = w.global_position
		w.input_hand = true
		w.input_throttle = 1.0
		await _run(w, 1.5)
		ok(w.drift.burning and w.drift.spin > 40.0 and w.global_position.distance_to(from) < 0.15, "%s: Burnout, Rad dreht durch, bleibt am Ort (%.2f m)" % [kind, w.global_position.distance_to(from)])
		var yaw: float = w.rotation.y
		w.input_steer = 1.0
		await _run(w, 1.0)
		ok(absf(angle_difference(yaw, w.rotation.y)) > 0.5, "%s: mit Lenker dreht es sich im Kreis (%.0f° in 1 s)" % [kind, rad_to_deg(absf(angle_difference(yaw, w.rotation.y)))])
		w.input_steer = 0.0
		w.input_hand = false
		await _run(w, 1.0)
		ok(w.speed > 2.0 and not w.drift.burning, "%s: Leertaste los, es zieht davon (%.0f km/h nach 1 s)" % [kind, w.speed * 3.6])
		w.free()
	# E-Roller bremst nur
	w = await _bike("scooter", 20.0)
	w.input_hand = true
	w.input_steer = 1.0
	var side := {"a": 0.0}
	await _run(w, 1.2, func() -> void: side["a"] = maxf(side["a"], absf(w.drift.angle)))
	ok(side["a"] < 0.01 and w.speed < 0.1, "E-Roller bremst nur (Winkel %.1f°, Tempo %.1f)" % [rad_to_deg(side["a"]), w.speed])
	w.free()
	# Bordstein quer im Drift, hoch und herunter
	for dir: float in [-PI * 0.5, PI * 0.5]:
		w = await _bike("motorbike", 60.0, Vector3(188 if dir < 0.0 else 212, 0.0 if dir < 0.0 else 0.15, 0), dir)
		w.input_hand = true
		w.input_throttle = 1.0
		w.input_steer = 1.0
		var top := {"y": -9.0, "v": 99.0}
		await _run(w, 1.4, func() -> void:
			top["y"] = maxf(top["y"], w.global_position.y)
			top["v"] = minf(top["v"], w.speed))
		var over: bool = w.global_position.x > 200.5 if dir < 0.0 else w.global_position.x < 199.5
		ok(not fell and over and top["y"] < 0.36 and top["v"] > 3.0, "Bordstein %s im Drift: drüber, höchstens %.2f m hoch, nie unter %.0f km/h" % ["hinauf" if dir < 0.0 else "hinunter", top["y"], top["v"] * 3.6])
		w.free()
	# Wand: Im Drift seitlich dagegen: Sturz oder Halt, nie hängen
	_box(Vector3(-30, 1, 0), Vector3(1, 2, 200))
	await physics_frame
	w = await _bike("motorbike", 60.0, Vector3(-18, 0, 0), PI * 0.35)
	w.input_hand = true
	w.input_steer = 1.0
	await _run(w, 2.0)
	ok(fell or w.speed < 1.0, "Wand im Drift: %s" % ("Sturz" if fell else "steht"))
	w.free()
	# Spur
	var fx = load("res://scripts/skid_fx.gd").new()
	root.add_child(fx)
	w = await _bike("bike", 25.0)
	w.input_hand = true
	var mark := {"m": 0.0}
	await _run(w, 2.0, func() -> void:
		fx.follow(w, 1.0 / 60.0, false)
		mark["m"] = fx.length)
	ok(mark["m"] > 1.5 and mark["m"] < 8.0, "Fahrrad: kurze Bremsspur (%.1f m)" % mark["m"])
	w.free()
	w = await _bike("motorbike", 90.0)
	w.input_hand = true
	w.input_steer = 0.8
	w.input_throttle = 1.0
	await _run(w, 2.2, func() -> void: fx.follow(w, 1.0 / 60.0, false))
	ok(fx.length - mark["m"] > 20.0 and fx._smoke.emitting, "Motorrad: lange Spur (%.0f m) und Rauch" % (fx.length - mark["m"]))
	ok(fx.chunks.size() <= 30, "Spur bleibt begrenzt (%d Stücke)" % fx.chunks.size())
	w.input_hand = false
	w.input_steer = 0.0
	await _run(w, 1.5, func() -> void: fx.follow(w, 1.0 / 60.0, false))
	ok(not fx._smoke.emitting, "nach dem Fangen kein Rauch mehr")
	w.free()


## Mit den echten Tasten im ganzen Spiel: Die Leertaste gehört auf dem Motorrad der Handbremse, nicht dem Klettern oder Springen.
func _in_game() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_drift.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "riders,climb,obstacles", "nocustomers": "1", "nopatrol": "1", "hour": "13"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	var r: Node = main.riding
	var w: Node3D = null
	for x: Node3D in r.wheelers:
		if x.kind == "motorbike":
			w = x
	ok(w != null, "Motorrad am Start")
	if w == null:
		return
	r.mount(w)
	for i in 10:
		await physics_frame
	Input.action_press("jump")
	Input.action_press("move_forward")
	for i in 45:
		await physics_frame
	ok(r.mounted == w and w.drift.burning and r.skid._smoke.emitting, "Leertaste und W im Stand: Burnout mit Rauch")
	ok(not main.systems["climb"].active(), "Klettern bleibt aus")
	Input.action_release("jump")
	Input.action_release("move_forward")
	for i in 20:
		await physics_frame
	Input.action_press("jump")
	for i in 20:
		await physics_frame
	r.dismount()
	await physics_frame
	ok(w.drift.angle == 0.0 and w.drift.hold == 0.0 and not w.input_hand, "nach dem Absteigen ist die Handbremse los")
	Input.action_release("jump")
	for i in 30:
		await physics_frame
	ok(not r.skid._smoke.emitting and not r.skid._player.playing, "danach weder Rauch noch Ton")
	gs.delete_save()

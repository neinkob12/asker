extends SceneTree
## Aufs Hinterrad (Auftrag 66): Die Rechnung (`BikeWheelie`) bei 30, 45, 60 und 144 Bildern, die Maschine auf dem Boden (`TwoWheeler`) und das
## Ganze mit echten Tasten im Prüfstand (`Riding`, Sturz, Anzeige, Bestleistung). Aufruf: godot --headless --path godot --fixed-fps 60 --script tools/check_wheelie.gd

const KINDS := ["bike", "scooter", "moped", "motorbike"]
const V := {"bike": 4.5, "scooter": 4.0, "moped": 7.0, "motorbike": 12.0}
const TOP := {"bike": 6.9, "scooter": 5.55, "moped": 12.5, "motorbike": 32.0}

var checks := 0
var failures := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func _initialize() -> void:
	await process_frame
	seed(7)
	_model()
	await _machine()
	await _game()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Ein aufmerksamer Spieler: Gas zum Halten kurz vor dem Gleichgewicht, A und D gegen die Schräglage, mit `lag` Sekunden Verzug.
func _bot(w: BikeWheelie, sharp := 1.0) -> Array:
	var goal := float(w.spec["balance"]) - 0.1
	var ahead := w.angle + w.rate * 0.35
	var gas := 1.0 if ahead < goal else 0.0
	var brake := 1.0 if ahead > goal + 0.22 else 0.0
	var side := w.tip + w.tip_rate * 0.4
	return [gas - brake, 0.0 if absf(side) < 0.05 else -signf(side) * sharp, ahead < goal + 0.12]


func _run(kind: String, hz: int, mode: String, seconds := 12.0) -> Dictionary:
	var w := BikeWheelie.new(kind)
	var t := 0.0
	var top := 0.0
	var cmd := [1.0, 0.0, true]
	var queue: Array = []
	while t < seconds and w.failed == "":
		match mode:
			"gut":
				queue.append(_bot(w))
				cmd = queue.pop_front() if queue.size() > int(0.15 * hz) else cmd           # 0,15 s Reaktionszeit
			"gierig":
				cmd = [1.0, _bot(w)[1], true]
			"freihand":
				cmd = [_bot(w)[0], 0.0, _bot(w)[2]]
			"loslassen":
				cmd = [1.0, _bot(w)[1], true] if t < 0.7 else [0.0, 0.0, false]
			"nur_strg":
				cmd = [0.0, 0.0, true]
		w.step(1.0 / hz, cmd[2], cmd[1], cmd[0], V[kind], TOP[kind], true)
		t += 1.0 / hz
		top = maxf(top, w.angle)
		if mode == "loslassen" and t > 0.8 and not w.up():
			break
	return {"t": t, "top": rad_to_deg(top), "fail": w.failed, "wheelie": w.time}


func _model() -> void:
	print("Rechnung")
	for kind: String in KINDS:
		var line := "%-10s" % kind
		var greedy := []
		for hz: int in [30, 45, 60, 144]:
			var good := 0
			var free := 0.0
			for i in 12:
				if _run(kind, hz, "gut")["fail"] == "":
					good += 1
				free += float(_run(kind, hz, "freihand", 30.0)["t"]) / 12.0
			var g := _run(kind, hz, "gierig")
			var l := _run(kind, hz, "loslassen")
			var s := _run(kind, hz, "nur_strg", 3.0)
			greedy.append(g["t"])
			line += " | %d Hz: gut %d/12, Vollgas %.2f s %s, freihändig %.1f s, loslassen %.0f° in %.2f s, nur Strg %.0f°" % [hz, good, g["t"], g["fail"], free, l["top"], l["t"], s["top"]]
			ok(good >= 9, "%s %d Hz: wer aufpasst, hält sich 12 s (%d von 12)" % [kind, hz, good])
			ok(g["fail"] == "loop" and g["t"] > 0.7 and g["t"] < 3.5, "%s %d Hz: stur Vollgas überschlägt nach %.2f s" % [kind, hz, g["t"]])
			ok(free > 1.2 and free < 9.0, "%s %d Hz: ohne A und D rutscht es weg (%.1f s)" % [kind, hz, free])
			ok(l["fail"] == "" and l["top"] > 4.0 and l["t"] < 2.6, "%s %d Hz: loslassen setzt ab (%.2f s)" % [kind, hz, l["t"]])
			if kind == "bike" or kind == "motorbike":
				ok(s["top"] < 8.0, "%s %d Hz: ohne Gas steigt es nicht (%.0f°)" % [kind, hz, s["top"]])
		print(line)
		ok(greedy.max() - greedy.min() < 0.08, "%s: bei jeder Bildrate gleich schnell oben (%.3f s Unterschied)" % [kind, greedy.max() - greedy.min()])
	var n := BikeWheelie.new("motorbike")
	var high := 0.0
	var v := 20.0
	var held := 0
	for i in 200:
		if n.failed != "":
			break
		held = i
		n.step(1.0 / 60.0, true, 0.0, -1.0, v, 32.0, true)
		v = maxf(v - 8.5 / 60.0, 0.0)
		high = maxf(high, -n.angle)
	ok(high > 0.12 and held > 45, "Strg und S heben das Hinterrad (%.0f° nach %.2f s, %s)" % [rad_to_deg(high), held / 60.0, n.failed])


func _machine() -> void:
	print("Maschine auf dem Boden")
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(900, 1, 900)
	floor_body.add_child(cs)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var all := []
	for kind: String in KINDS:
		var w := TwoWheeler.new()
		w.setup(kind)
		root.add_child(w)
		w.global_position = Vector3(all.size() * 40.0, 0.02, 0)
		w.set_rider(PersonLook.roll(3, "civil"))
		w.set_mounted(true)
		w.speed = V[kind]
		all.append({"w": w, "rear": 0.0, "front": 0.0, "hand": 0.0, "fell": false, "turn": 0.0})
		w.crashed.connect(func(_i: float, _c: Object) -> void: all[KINDS.find(kind)]["fell"] = true)
	for i in 20:
		await physics_frame
		for e: Dictionary in all:
			e["w"].step(1.0 / 60.0)
	for i in 360:
		await physics_frame
		for e: Dictionary in all:
			var w: TwoWheeler = e["w"]
			if e["fell"]:
				continue
			var cmd := _bot(w.wheelie)
			w.input_wheelie = cmd[2]
			w.input_throttle = cmd[0]
			w.input_steer = cmd[1]
			w.step(1.0 / 60.0)
			var r := float(w.spec["wheel_r"])
			var hub := w.wheel_r.global_position
			e["rear"] = maxf(e["rear"], absf(hub.y - r * cos(w.wheelie.tip) - w.global_position.y))
			e["front"] = maxf(e["front"], w.wheel_f.global_position.y - r)
	await process_frame
	for e: Dictionary in all:
		var w: TwoWheeler = e["w"]
		ok(not e["fell"], "%s: 6 s gefahren, ohne zu stürzen" % w.kind)
		ok(e["rear"] < 0.045, "%s: das Hinterrad bleibt am Boden (%.3f m)" % [w.kind, e["rear"]])
		ok(e["front"] > 0.35, "%s: das Vorderrad ist oben (%.2f m)" % [w.kind, e["front"]])
		var sk := w.rider.find_child("Skeleton3D", true, false) as Skeleton3D
		var far := [0.0]
		BodyHit.drawn(sk, func() -> void:
			var hand := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("DEF-hand.L"))).origin
			far[0] = minf(hand.distance_to(w.grip_l.global_position), hand.distance_to(w.grip_r.global_position)))
		ok(far[0] < 0.22, "%s: die Hand bleibt am Lenker (%.2f m)" % [w.kind, far[0]])
	# Handbremse holt es herunter, danach steht das Modell wieder gerade
	for e: Dictionary in all:
		e["w"].input_wheelie = false
		e["w"].input_hand = true
		e["w"].input_throttle = 0.0
		e["w"].input_steer = 0.0
	for i in 150:
		await physics_frame
		for e: Dictionary in all:
			e["w"].step(1.0 / 60.0)
	for e: Dictionary in all:
		var w: TwoWheeler = e["w"]
		ok(not w.wheelie.up() and absf(w.model.rotation.x) < 0.01 and w.model.position.length() < 0.02, "%s: Handbremse setzt ab, das Modell steht gerade" % w.kind)
	# Hüpfer: Fahrrad über einen Bordstein von 25 cm
	var b: TwoWheeler = all[0]["w"]
	b.input_hand = false
	for i in 60:
		await physics_frame
		b.step(1.0 / 60.0)
	b.speed = 5.0
	var high := 0.0
	var y0 := b.global_position.y
	for i in 60:
		await physics_frame
		b.input_wheelie = i < 6
		b.input_throttle = 1.0
		b.step(1.0 / 60.0)
		high = maxf(high, b.global_position.y - y0)
	ok(high > 0.2 and high < 0.5, "Tipp auf Strg: das Fahrrad hüpft %.2f m" % high)
	for e: Dictionary in all:
		e["w"].queue_free()
	floor_body.queue_free()
	await process_frame


func _key(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _game() -> void:
	print("Mit echten Tasten im Prüfstand")
	var lab = load("res://tools/hit_lab.gd").new()
	await lab.full(self, false)
	var controls: Node = root.get_node("Controls")
	ok(InputMap.has_action("wheelie"), "Strg ist angemeldet")
	var clash := []
	for a in InputMap.get_actions():
		for ev in InputMap.action_get_events(a):
			if ev is InputEventKey and ev.physical_keycode == KEY_CTRL and not String(a).begins_with("ui_") and String(a) != "wheelie":
				clash.append(a)
	ok(clash.is_empty(), "keine andere Aktion auf Strg %s" % str(clash))
	ok(controls != null and str(controls.help_lines).contains("Hinterrad"), "steht in der Tastenhilfe")
	# Ein guter Wheelie
	var w = lab.seat_player("motorbike", Vector3.ZERO, 0.0)
	w.speed = 12.0
	for i in 300:
		await physics_frame
		var cmd := _bot(w.wheelie)
		_key("wheelie", cmd[2])
		_key("move_forward", cmd[0] > 0.0)
		_key("move_back", cmd[0] < 0.0)
		_key("move_left", cmd[1] > 0.0)
		_key("move_right", cmd[1] < 0.0)
	var show: Object = lab.riding.show_wheelie
	ok(lab.riding.mounted == w and w.wheelie.time > 2.0, "5 s im Spiel gefahren (%.1f s oben)" % w.wheelie.time)
	for a in ["wheelie", "move_forward", "move_back", "move_left", "move_right"]:
		_key(a, false)
	for i in 120:
		await physics_frame
	ok(float(show.best["motorbike"][0]) > 2.0, "Bestleistung gemerkt %s" % str(show.best["motorbike"]))
	var kept: Dictionary = JSON.parse_string(JSON.stringify(show._save()))
	show._reset()
	ok(float(show.best["motorbike"][0]) == 0.0, "Neues Spiel setzt sie zurück")
	show._load(kept)
	ok(float(show.best["motorbike"][0]) > 2.0, "und der Spielstand bringt sie wieder")
	show._load({"best": {"motorbike": "kaputt"}})
	ok(float(show.best["motorbike"][0]) == 0.0, "ein kaputter Eintrag schadet nicht")
	# Überschlag: Vollgas bis zum Sturz, für jede Art
	for kind: String in KINDS:
		lab.gs.health = 100.0
		await lab.clear()
		w = lab.seat_player(kind, Vector3(0, 0, 0), 0.0)
		w.speed = V[kind]
		_key("wheelie", true)
		_key("move_forward", true)
		var fell := false
		for i in 420:
			_key("move_left", w.wheelie.tip < -0.05)
			_key("move_right", w.wheelie.tip > 0.05)
			await physics_frame
			if lab.impact.you.active():
				fell = true
				break
		for a in ["wheelie", "move_forward", "move_left", "move_right"]:
			_key(a, false)
		ok(fell and lab.riding.mounted == null, "%s: Überschlag wirft ihn wirklich ab" % kind)
		var hp: float = lab.gs.health
		ok(hp < 97.0 and hp > 40.0, "%s: das tut etwas weh (Gesundheit %.0f)" % [kind, hp])
		var t := 0
		while lab.impact.you.active() and t < 700:
			await physics_frame
			t += 1
		ok(t < 700 and lab.player.active and is_equal_approx(lab.gs.health, hp), "%s: steht nach %.1f s wieder, kein zweiter Schaden" % [kind, t / 60.0])

extends SceneTree
## Misst die Fahrweise des Verkehrs (Auftrag 63, Thema 9), reine Rechnung ohne Bild: Rutschen die Hinterräder zur Seite, dreht sich ein
## Wagen auf der Stelle, springt er in der Spur, wie schnell fährt er durch Kurven, wie viel kommt durch.
##   godot --headless --path godot --script tools/check_driving.gd -- --seed=7 --s=300 [--lanes=/pfad/lanes.json] [--messen] [--top=8]
## `--messen`: nur Zahlen, keine Urteile (zum Vergleichen mit einem alten Stand). Mehrere Samen am besten nebeneinander laufen lassen.

const B := preload("res://scripts/life/traffic/traffic_balance.gd")

var args := {}
var failures := 0


func ok(cond: bool, what: String) -> void:
	if args.has("messen"):
		print("         ", what)
		return
	print("  OK     " if cond else "  FEHLER ", what)
	if not cond:
		failures += 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var net := TrafficNet.new()
	if not net.load_net(String(args.get("lanes", TrafficNet.PATH))):
		print("  FEHLER Netz fehlt")
		quit(1)
		return
	_measure(net, int(args.get("seed", 7)), float(args.get("s", 300)), float(args.get("hour", 8.5)))
	quit(1 if failures > 0 else 0)


static func q(list: Array, f: float) -> float:
	if list.is_empty():
		return 0.0
	list.sort()
	return float(list[clampi(int(f * list.size()), 0, list.size() - 1)])


func _measure(net: TrafficNet, seed_value: int, seconds: float, hour: float) -> void:
	var sim := TrafficSim.new()
	sim.setup(net, seed_value)
	sim.hour = hour
	sim.tram_probe = func(_p: Vector3, _r: float, _h: float) -> bool: return fmod(sim.time, 45.0) < 8.0
	sim.fill_initial()
	var last := {}                      # Kennung -> {pos, dir, yaw_rate, speed}
	var slip: Array = []                # Schräglauf der Hinterachse in Grad
	var worst: Array = []               # [mm, Text]
	var yaw_acc: Array = []
	var pivot := 0                      # Bilder, in denen sich ein stehender Wagen dreht
	var jumps := 0                      # Mitte rückt in einem Schritt mehr als 4 cm quer, ohne dass die Fahrt es erklärt
	var lat_acc: Array = []
	var yaw_two: Array = []             # dasselbe für Räder, Roller und Motorräder
	var lat_two: Array = []
	var turn_speed: Array = []          # freie Fahrt in Bögen mit mehr als 50 Grad
	var turn_min := {}                  # Fahrzeug + Bogen -> kleinstes Tempo
	var turn_time: Array = []
	var enter := {}
	var overlaps := 0
	var rows := 0
	var hot := {}                       # wo die Querbeschleunigung zu groß war
	for i in int(seconds / B.STEP):
		sim.step(B.STEP)
		sim.events.clear()
		if i % 5 == 0:
			overlaps += sim.overlaps(0.05)
		for v: TrafficVeh in sim.vehicles:
			if v.turn_t >= 0.0:
				last.erase(v.id)                 # wendet: eigene Schleife
				continue
			var was: Dictionary = last.get(v.id, {})
			var yaw_rate := 0.0
			if not was.is_empty() and v.turn_t < 0.0:
				rows += 1
				var turn: float = (was["dir"] as Vector2).angle_to(v.dir)
				yaw_rate = turn / B.STEP
				var arm := v.hl * 0.58
				var r0: Vector2 = was["pos"] - (was["dir"] as Vector2) * arm
				var r1 := v.pos - v.dir * arm
				var mid := (v.dir + (was["dir"] as Vector2)).normalized()
				var move := r1 - r0
				var side := absf(move.cross(mid))
				var ahead := (v.pos - (was["pos"] as Vector2)).length()
				if ahead > 0.02 and v.kind != "bus":
					slip.append(rad_to_deg(atan2(side, absf(move.dot(mid)) + 0.001)))
					(yaw_acc if v.kind not in B.TWO_WHEELERS else yaw_two).append(absf(yaw_rate - float(was["yaw"])) / B.STEP)
					var pull := absf(yaw_rate) * ahead / B.STEP
					(lat_acc if v.kind not in B.TWO_WHEELERS else lat_two).append(pull)
					if pull > 3.5:
						hot["%s %s %d" % [v.kind, "Bogen" if net.is_arc[v.lane] else "Straße", v.lane]] = int(hot.get("%s %s %d" % [v.kind, "Bogen" if net.is_arc[v.lane] else "Straße", v.lane], 0)) + 1
				if absf(turn) > 0.004 and ahead < 0.005:
					pivot += 1
				var quer := absf((v.pos - (was["pos"] as Vector2)).cross(mid)) - absf(sin(turn)) * arm - ahead * 0.03
				if quer > 0.04:
					jumps += 1
				if side * 1000.0 > 40.0:
					worst.append([side * 1000.0, "%s %d %s Spur %d s=%.1f lat=%.2f v=%.1f pass=%s hold=%s yield=%s by=%d (%.0f, %.0f)" % [v.kind, v.id,
						"Bogen" if net.is_arc[v.lane] else "Straße", v.lane, v.s, v.lat, v.speed, v.passing, v.side_hold, v.em_yield, v.blocked_by, v.pos.x, v.pos.y]])
			last[v.id] = {"pos": v.pos, "dir": v.dir, "yaw": yaw_rate}
			if v.kind == "car" and net.is_arc[v.lane]:
				var bend := absf(rad_to_deg(net.dir_at(v.lane, 0.0).angle_to(net.dir_at(v.lane, net.length[v.lane]))))
				if bend > 50.0:
					var key := "%d:%d" % [v.id, v.lane]
					if v.block_kind == "":
						turn_speed.append(v.speed)
					if not enter.has(key):
						enter[key] = {"n": 0, "free": true, "min": 99.0}
					enter[key]["n"] += 1
					enter[key]["min"] = minf(enter[key]["min"], v.speed)
					if v.block_kind != "":
						enter[key]["free"] = false
	for k in enter:
		if enter[k]["free"]:
			turn_time.append(float(enter[k]["n"]) * B.STEP)
			turn_min[k] = enter[k]["min"]
	print("Fahrweise: Samen %d, %.0f s, %d Fahrzeugschritte" % [seed_value, seconds, rows])
	ok(q(slip, 0.5) < 0.5 and q(slip, 0.99) < 2.0, "Hinterachse rollt statt zu rutschen: Schräglauf Mittel %.2f°, 95 %% %.2f°, 99 %% %.2f°, größter %.1f°" % [q(slip, 0.5), q(slip, 0.95), q(slip, 0.99), q(slip, 1.0)])
	ok(jumps == 0, "kein Sprung zur Seite (%d)" % jumps)
	ok(pivot == 0, "niemand dreht sich im Stand (%d)" % pivot)
	for k in 2:
		var ya: Array = [yaw_acc, yaw_two][k]
		var la: Array = [lat_acc, lat_two][k]
		var who: String = ["Autos", "Zweiräder"][k]
		ok(q(ya, 0.999) < [6.0, 14.0][k], "%s, Gierruck: 95 %% %.2f, 99,9 %% %.2f, größter %.1f rad/s²" % [who, q(ya, 0.95), q(ya, 0.999), q(ya, 1.0)])
		ok(q(la, 0.999) < [3.6, 5.0][k], "%s, Querbeschleunigung: 95 %% %.2f, 99,9 %% %.2f, größte %.2f m/s²" % [who, q(la, 0.95), q(la, 0.999), q(la, 1.0)])
	ok(q(turn_speed, 0.5) * 3.6 > 14.0, "Tempo beim Abbiegen (frei): Mitte %.1f, langsamste 10 %% %.1f km/h; Dauer des Bogens %.1f s (%d Fahrten)" % [q(turn_speed, 0.5) * 3.6, q(turn_speed, 0.1) * 3.6, q(turn_time, 0.5), turn_time.size()])
	ok(overlaps == 0, "keine Überlappung (%d)" % overlaps)
	var st := sim.stats
	ok(float(st["max_stuck"]) < 60.0, "längster Stillstand %.1f s, herausgenommen %d" % [float(st["max_stuck"]), int(st["removed_stuck"])])
	print("         Durchsatz: %d quer über die Karte, %d weg; Notfreigaben %d, Vorbeifahrten %d" % [int(st["crossed"]), int(st["left"]), int(st.get("forced", 0)), int(st.get("passed", 0))])
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var where := hot.keys()
	where.sort_custom(func(a: String, b: String) -> bool: return hot[a] > hot[b])
	for k in mini(where.size(), int(args.get("top", 0))):
		print("         über 3,5 m/s² quer: %d Schritte, %s" % [hot[where[k]], where[k]])
	for k in mini(worst.size(), int(args.get("top", 0))):
		print("         %.0f mm quer: %s" % worst[k])
	print("%d Fehler" % failures)

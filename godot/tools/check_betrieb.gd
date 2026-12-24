extends SceneTree
## Prüfung des Stadtbetriebs (Auftrag 69, docs/betrieb.md). Läuft ohne Bild mit fester Schrittweite, Teile lassen sich einzeln und nebeneinander starten:
##   godot --headless --path godot --fixed-fps 60 --script tools/check_betrieb.gd -- [--nur=muell,paket,laden,kehren,bau,amt,schlepp,autos,bahn,licht,himmel,klang,woche]

const SPOT := Vector3(30.0, 0.2, 60.0)

var fails := 0
var checks := 0
var main: Node
var gs: Node
var ev: Node
var sys: Node
var opts := {}
var sent := {}


func ok(v: bool, what: String) -> void:
	checks += 1
	if not v:
		fails += 1
	print(("  ok   " if v else "  FEHLT ") + what)


func secs(n: float) -> void:
	var goal := Engine.get_physics_frames() + int(n * 60.0)
	while Engine.get_physics_frames() < goal:
		await physics_frame


func until(f: Callable, most: float) -> bool:
	var goal := Engine.get_physics_frames() + int(most * 60.0)
	while Engine.get_physics_frames() < goal:
		if f.call():
			return true
		await physics_frame
	return bool(f.call())


## Wartet in echter Zeit (Hilfsfäden, Kleinleben), denn ohne Bild läuft die Spielzeit schneller.
func real(f: Callable, most: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < most * 1000.0:
		if f.call():
			return true
		await process_frame
	return bool(f.call())


func start(systems: String, hour: String, more := {}) -> void:
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	gs.save_path = "user://check_betrieb_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": systems, "new": "1", "hour": hour, "nocustomers": "1"}
	main.args.merge(more, true)
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	sys = main.systems["betrieb"]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var only: PackedStringArray = String(opts.get("nur", "muell,paket,laden,kehren,bau,amt,schlepp,autos,bahn,licht,himmel,klang,woche")).split(",")
	await start("traffic,finds,obstacles,feel,tram,betrieb", "8")
	for n in only:
		if has_method("_" + n):
			print("== ", n)
			await call("_" + n)
	print("%d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 or checks == 0 else 0)


# ------------------------------------------------------------------------------------------------------ Müllabfuhr

func _muell() -> void:
	var service: Node = sys.parts["service"]
	service.auto = false
	var finds: Node = main.systems["finds"]
	await real(func() -> bool: return finds.ready_to_run, 60.0)
	main.player.global_position = Vector3(float(opts.get("x", SPOT.x)), 0.3, float(opts.get("z", SPOT.z)))
	finds.show_collection_day()
	await real(func() -> bool: return finds.chunks.pending.is_empty() and finds.chunks.cells.size() > 20, 40.0)
	await real(func() -> bool: return sys.staff.has_ready("muell", 2), 30.0)
	var sent_ok := false
	for i in 12:
		sent_ok = service.send("garbage", true)
		if sent_ok:
			break
		await secs(2.0)
	ok(sent_ok, "der Müllwagen fährt los")
	if not sent_ok:
		return
	var r: RefCounted = service.rounds[0]
	ok(await until(func() -> bool: return r.phase == "work", 90.0), "er hält bei den Tonnen (%.0f s, Phase %s)" % [r.time, r.phase])
	ok(r.v.hazard, "mit Warnblinker")
	print("     Tonnen und Säcke an diesem Halt: %d" % r.picks.size())
	ok(r.picks.size() > 0, "es gibt etwas zu tun")
	var slip := 0.0
	var slip_at := ""
	var hung := 0.0
	var t0: float = r.time
	var log_t := 0.0
	while r.phase == "work" and r.time - t0 < 160.0 and r.aborted == "":
		await physics_frame
		for a in r.hauls:
			if float(r.hauls[a]["k"]) >= 1.0:
				for s: String in ["L", "R"]:
					if opts.has("lang") and a.pose.settled(s) and a.pose.error_of(s) > 0.05:
						print("    ab %.3f %s %s t %.2f v %.2f Füße %s Tonne %s yaw %.2f" % [a.pose.error_of(s), a.role, s, a.t, a.ped.speed_now, a.ped.global_position, r.hauls[a]["node"].global_position, a.ped.look_yaw])
					if a.pose.settled(s) and a.pose.error_of(s) > slip:
						slip = a.pose.error_of(s)
						slip_at = "%s %s %s, Tempo %.1f, Neigung %.2f" % [a.role, s, a.step(), a.ped.speed_now, r.hauls[a]["tilt"]]
		if r.lift_state == "up":
			hung += 1.0 / 60.0
		if opts.has("lang") and r.time > log_t:
			log_t = r.time + 2.0
			for a in r.crew:
				print("  %.0f %s %s %s Hub %s" % [r.time, a.role, a.step(), a.ped.global_position.snapped(Vector3.ONE * 0.1), r.lift_state])
	print("     Dauer des Halts %.0f s, Zustand %s, Abbruch '%s', Hand am Griff bis %.3f m, Schüttung lief %.0f s" % [r.time - t0, r.phase, r.aborted, slip, hung])
	ok(r.aborted == "", "ohne Abbruch")
	ok(service.stats["bins"] + service.stats["sacks"] > 0, "geleert: %d Tonnen, %d Säcke" % [service.stats["bins"], service.stats["sacks"]])
	ok(service.stats["bins"] == 0 or hung > 4.0, "die Schüttung hat gehoben")
	print("     größter Abstand bei: ", slip_at)
	ok(slip < 0.12, "die Hände bleiben am Griff")
	ok(r.mounted.size() == 2, "beide stehen wieder auf dem Trittbrett")
	if opts.has("weiter"):
		await until(func() -> bool: return r.stops >= 2 or service.rounds.is_empty() or r.phase == "leave", 45.0)
		ok(r.stops >= 2 or r.phase == "leave" or service.rounds.is_empty(), "danach geht es weiter (Halte %d, Phase %s)" % [r.stops, r.phase])
	print("     Kosten %.0f µs im Mittel, Spitze %.0f µs" % [sys.cost["service"], sys.peak["service"]])
	service.clear()
	await secs(0.5)
	ok(service.rounds.is_empty() and service.emptied.is_empty(), "Neues Spiel räumt alles ab")


## Schickt eine Fahrt und wartet, bis der Wagen an seinem ersten Halt arbeitet. null = kam nicht zustande.
func _send(kind: String, staff: String) -> RefCounted:
	var service: Node = sys.parts["service"]
	service.clear()
	service.auto = false
	main.player.global_position = Vector3(float(opts.get("x", SPOT.x)), 0.3, float(opts.get("z", SPOT.z)))
	await secs(1.0)
	if staff != "":
		await real(func() -> bool: return sys.staff.has_ready(staff, 1), 30.0)
	for i in 15:
		if service.send(kind, true):
			break
		await secs(2.0)
	ok(service.rounds.size() == 1, "die Fahrt beginnt")
	if service.rounds.is_empty():
		return null
	return service.rounds[0]


func _watch(r: RefCounted, most: float, done: Callable) -> void:
	var log_t := 0.0
	var goal := Engine.get_physics_frames() + int(most * 60.0)
	while Engine.get_physics_frames() < goal and not done.call() and r.aborted == "":
		await physics_frame
		if opts.has("lang") and r.time > log_t:
			log_t = r.time + 2.0
			for a in r.crew:
				print("  %.0f %s %s %s" % [r.time, r.phase, a.step(), a.ped.global_position.snapped(Vector3.ONE * 0.1)])


func _paket() -> void:
	var service: Node = sys.parts["service"]
	var r: RefCounted = await _send("parcel", "post")
	if r == null:
		return
	ok(await until(func() -> bool: return r.phase == "work", 90.0), "der Bote hält (%.0f s, Phase %s)" % [r.time, r.phase])
	ok(r.state == "out", "er steigt aus")
	var before: int = service.stats["parcels"]
	await _watch(r, 120.0, func() -> bool: return r.phase != "work")
	print("     Halt %.0f s, Abbruch '%s', Zustand %s, liegen geblieben %d" % [r.phase_t, r.aborted, r.state, service.left_things.size()])
	ok(r.aborted == "" and service.stats["parcels"] == before + 1, "das Paket ist an der Tür")
	ok(r.crew.is_empty() and not r.v.vacant, "er sitzt wieder am Steuer")
	await secs(3.0)
	ok(r.v.speed > 0.5 or r.v.still < 3.0, "und fährt weiter (%.1f m/s)" % r.v.speed)
	print("     Kosten %.0f µs im Mittel, Spitze %.0f µs" % [sys.cost["service"], sys.peak["service"]])
	service.clear()


func _laden() -> void:
	var service: Node = sys.parts["service"]
	var r: RefCounted = await _send("cargo", "liefer")
	if r == null:
		return
	ok(await until(func() -> bool: return r.phase == "work", 90.0), "der Laster hält vor einem Laden (%.0f s, Phase %s)" % [r.time, r.phase])
	ok(r.state == "out", "der Fahrer steigt aus")
	var high := [0.0, 9.0]
	var seen := [0.0]
	await _watch(r, 150.0, func() -> bool:
		if r.things["fold"] >= 1.0 and not r.crew.is_empty() and r.rides.has(r.crew[0]):
			high[0] = maxf(high[0], r.crew[0].ped.global_position.y - r.car_xf.origin.y)
			high[1] = minf(high[1], r.crew[0].ped.global_position.y - r.car_xf.origin.y)
		seen[0] = maxf(seen[0], r.things["gate"])
		return r.phase != "work")
	print("     Halt %.0f s, Abbruch '%s', Zustand %s, Fahrer auf der Bühne %.2f bis %.2f m" % [r.phase_t, r.aborted, r.state, high[1], high[0]])
	ok(r.aborted == "" and r.state == "in", "die Lieferung ist fertig")
	ok(seen[0] >= 1.0 and high[0] > 0.95 and high[1] < 0.2, "Tor auf, Bühne hinauf und hinunter")
	ok(service.left_things.size() == 1, "der Rollcontainer steht vor dem Laden")
	ok(r.things["gate"] == 0.0 and r.things["fold"] == 0.0, "der Laster ist wieder zu")
	print("     Kosten %.0f µs im Mittel, Spitze %.0f µs" % [sys.cost["service"], sys.peak["service"]])
	service.clear()
	ok(service.left_things.is_empty(), "Neues Spiel räumt den Container weg")


func _kehren() -> void:
	var service: Node = sys.parts["service"]
	var r: RefCounted = await _send("sweeper", "")
	if r == null:
		return
	var best := 0.0
	var slow := 0.0
	var wait := 0.0
	for i in 60 * 60:
		await physics_frame
		best = maxf(best, r.v.speed)
		if r.sweeping:
			slow += 1.0 / 60.0
		wait = maxf(wait, r.behind())
		if not service.rounds.has(r):
			break
	print("     gekehrt %.0f s, Tempo bis %.1f m/s, Hintermann wartete höchstens %.1f s, weggeräumt %d" % [slow, best, wait, service.stats.get("swept", 0)])
	ok(slow > 10.0, "sie kehrt")
	ok(r._born[0] > 0.0, "und hinterlässt einen nassen Streifen")
	ok(wait < 20.0, "niemand hängt lange dahinter fest")
	print("     Kosten %.0f µs im Mittel, Spitze %.0f µs" % [sys.cost["service"], sys.peak["service"]])
	service.clear()


# ------------------------------------------------------------------------------------------------------ Baustelle

func _bau() -> void:
	var w: Node = sys.parts["works"]
	sys.parts["service"].auto = false
	await until(func() -> bool: return not w.sites.is_empty(), 5.0)
	var cars: int = main.world.parked.size()
	ok(w.sites.size() == 3, "drei Baustellen auf der Karte: %s" % [w.sites.map(func(s: RefCounted) -> Vector3: return s.root.global_position.snapped(Vector3.ONE))])
	if w.sites.is_empty():
		return
	var s: RefCounted = w.sites[0]
	main.player.global_position = s.at(Vector3(9.0, 0.6, 0.0))
	await secs(0.5)
	if not s.up:
		s.build()
	await real(func() -> bool: return sys.staff.has_ready("bau", 2), 40.0)
	w.force_hour = 9.0
	ok(await until(func() -> bool: return s.working, 5.0), "um neun wird gearbeitet")
	await secs(4.0)
	if not s.working:
		return
	var tip: Node3D = s.dig["BG_Loeffel"]
	var lo := INF
	var hi := -INF
	var hands := 0.0
	var busy := 0
	var still: Vector3 = s.driver.global_position
	for i in 60 * 16:
		await physics_frame
		if not s.working:
			break
		lo = minf(lo, (tip.global_transform * Vector3(0, -0.318, -0.488)).y - s.root.global_position.y)
		hi = maxf(hi, tip.global_position.y - s.root.global_position.y)
		still = s.driver.global_position
		for side: String in ["L", "R"]:
			if s.crew[0].pose.settled(side) and s.crew[0].step().get("hands", {}).has(side):
				hands = maxf(hands, s.crew[0].pose.error_of(side))
				busy += 1
	print("     Löffel von %.2f bis %.2f m, Hände an der Schaufel bis %.3f m (%d Messungen), Fahrer %s" % [lo, hi, hands, busy, s.root.global_transform.affine_inverse() * still])
	ok(s.working, "niemand läuft weg")
	ok(lo < 0.1 and lo > -0.6 and hi > 1.2, "der Löffel geht in die Grube und hebt aus")
	ok(busy > 200 and hands < 0.09, "die Hände bleiben an der Schaufel")
	w.force_hour = 22.0
	await secs(1.0)
	ok(not s.working, "abends ist Feierabend")
	main.day_night.advance_hours(0.0)
	main.day_night.hour = 23.0
	main.day_night.target_hour = 23.0
	await secs(0.5)
	var lit := 0
	for i in 90:
		await physics_frame
		lit = maxi(lit, s.lamps.filter(func(l: Dictionary) -> bool: return l["glow"].visible).size())
	ok(lit > 0 and lit < s.lamps.size(), "die Baulampen blinken versetzt (%d von %d zugleich)" % [lit, s.lamps.size()])
	print("     Kosten %.0f µs im Mittel, Spitze %.0f µs" % [sys.cost["works"], sys.peak["works"]])
	w.clear()
	await secs(0.2)
	ok(main.world.parked.size() == cars, "abgeräumt, alle Autos stehen wieder da (%d von %d)" % [main.world.parked.size(), cars])


# ------------------------------------------------------------------------------------------------------ Ordnungsamt und Abschleppwagen

func _amt() -> void:
	var o: Node = sys.parts["wardens"]
	sys.parts["service"].auto = false
	o.auto = false
	main.player.global_position = Vector3(float(opts.get("x", 134.0)), 0.6, float(opts.get("z", 150.0)))
	await secs(1.0)
	await real(func() -> bool: return sys.staff.has_ready("amt", 1), 40.0)
	ok(o.begin(true), "die Kraft vom Ordnungsamt ist unterwegs")
	if o.beat == null:
		return
	var b: RefCounted = o.beat
	var worst := 0.0
	var at := ""
	var log_t := 0.0
	for i in 60 * 70:
		await physics_frame
		if o.beat == null or o.stats["tickets"] >= 2:
			break
		var a: RefCounted = b.crew[0]
		for side: String in ["L", "R"]:
			if a.pose.settled(side) and a.step().get("hands", {}).has(side) and a.pose.error_of(side) > worst:
				worst = a.pose.error_of(side)
				at = "%s %s" % [side, a.step()]
		if opts.has("lang") and b.t > log_t:
			log_t = b.t + 2.0
			print("  %.0f Auto %d %s %s" % [b.t, b.i, a.step(), a.ped.global_position.snapped(Vector3.ONE * 0.1)])
	print("     %d Knöllchen, Hände bis %.3f m (%s)" % [o.stats["tickets"], worst, at])
	ok(o.stats["tickets"] > 0, "sie schreibt auf")
	ok(worst < 0.12, "Hände am Block und an der Scheibe")
	if not o.tickets.is_empty():
		var n: Node = o.tickets[0]["node"]
		ok(String(n.interact_hint(null)) != "", "man kann es abreißen: " + n.interact_hint(null))
		n.interact(null)
		await secs(0.1)
		ok(o.stats["torn"] == 1 and not is_instance_valid(n), "abgerissen")
	print("     Kosten %.0f µs im Mittel, Spitze %.0f µs" % [sys.cost["wardens"], sys.peak["wardens"]])
	o.clear()


func _schlepp() -> void:
	var service: Node = sys.parts["service"]
	sys.parts["wardens"].auto = false
	opts["x"] = opts.get("x", "134")
	opts["z"] = opts.get("z", "150")
	var r: RefCounted = await _send("tow", "schlepp")
	if r == null:
		return
	ok(await until(func() -> bool: return r.phase == "work", 60.0), "er hält neben dem Auto (%.0f s)" % r.time)
	ok(r.state == "out", "der Fahrer steigt aus")
	var most := 0.0
	var off := 0.0
	var log_t := 0.0
	var jump := 0.0
	var where := ""
	var last := Vector3.INF
	for i in 60 * 80:
		await physics_frame
		if r.phase != "work" or r.aborted != "":
			break
		var tip: Vector3 = (r.crane["AB_Schub"] as Node3D).global_transform * Vector3(0, -0.2, -0.02)
		if (r.crane["saeule"] as Node3D).get_parent() == r.v.node:      # nicht in dem Bild, in dem der Körper des Wagens wechselt
			var gap := tip.distance_to((r.v.node as Node3D).global_transform * r.hook)
			if gap > off:
				off = gap
				where = "%.1f s, Haken %s, Kran bei %.2f, Säule %s" % [r.time, r.hook, r.things["crane"], (r.crane["saeule"] as Node3D).position]
		if r.car != null:
			most = maxf(most, r.car.position.y)
			if last != Vector3.INF:
				jump = maxf(jump, last.distance_to(r.car.position))
			last = r.car.position
		if opts.has("lang") and r.time > log_t:
			log_t = r.time + 2.0
			print("  %.0f %s Haken %s, Auto %s" % [r.time, r.crew[0].step(), r.hook.snapped(Vector3.ONE * 0.01), r.car.position.snapped(Vector3.ONE * 0.01) if r.car != null else "-"])
	print("     Halt %.0f s, Abbruch '%s', Haken weicht bis %.3f m ab, Auto hing bis %.2f m hoch, größter Sprung %.3f m; am weitesten daneben: %s" % [r.time, r.aborted, off, most, jump, where])
	ok(r.aborted == "" and r.car != null, "das Auto steht auf der Pritsche")
	ok(off < 0.06, "der Kran reicht überall hin")
	if r.car != null:
		ok(absf(r.car.position.y - 1.0) < 0.12 and absf(r.car.position.x) < 0.2, "gerade abgesetzt: %s" % r.car.position)
		ok(jump < 0.12, "nichts springt")
		ok(service.towed.size() == 1, "sein Platz ist leer")
	print("     Kosten %.0f µs im Mittel, Spitze %.0f µs" % [sys.cost["service"], sys.peak["service"]])
	service.clear()
	ok(service.towed.is_empty(), "Neues Spiel stellt es zurück")


# ------------------------------------------------------------------------------------------------------ Ausparken, Einparken, zweite Reihe


func _autos() -> void:
	opts["x"] = opts.get("x", "134")
	opts["z"] = opts.get("z", "150")
	sys.parts["wardens"].auto = false
	var service: Node = sys.parts["service"]
	service.auto = false
	main.player.global_position = Vector3(float(opts["x"]), 0.6, float(opts["z"]))
	await secs(1.0)
	var kinds: Array = String(opts.get("art", "away,home,errand")).split(",")
	for kind: String in kinds:
		var out: Array = []
		for go in int(opts.get("mal", "1")):
			await real(func() -> bool: return sys.staff.has_ready("privat", 1), 30.0)
			var sent := false
			for i in 8:
				sent = service.send(kind, true)
				if sent:
					break
				await secs(1.0)
			ok(sent, "%s: losgeschickt" % kind)
			if not sent:
				continue
			await _watch_car(kind, service.rounds[-1], out)
		for l: String in out:
			print("     ", l)
	print("     Kosten %.0f µs im Mittel, Spitze %.0f µs" % [sys.cost["service"], sys.peak["service"]])
	service.clear()
	ok(service.towed.is_empty(), "alle Autos stehen wieder")


func _watch_car(kind: String, r: RefCounted, out: Array) -> void:
	var sim: TrafficSim = main.systems["traffic"].sim
	var worst := INF
	var jump := 0.0
	var turn := 0.0
	var log_t := 0.0
	var home: Vector3 = Vector3.INF
	var was := Vector2.INF
	var was_dir := Vector2.ZERO
	var signal_ := false
	var states: Array = []
	for i in 60 * 110:
		await physics_frame
		if r.closed or r.phase == "leave" or r.aborted != "" or not service_has(r):
			break
		if states.is_empty() or states[-1] != r.state:
			states.append(r.state)
		var v: TrafficVeh = r.v
		if not v.track.is_empty():
			signal_ = signal_ or v.turn_signal != 0
			for b: Variant in main.world.parked:
				if is_instance_valid(b) and (b as Node3D).global_position.distance_to(r.car_xf.origin) < 9.0:
					var o: Array = load("res://scripts/betrieb/round_away.gd").seat_of(b)
					worst = minf(worst, TrafficSim.obb_gap(v.show_to, v.show_dir_to, v.hl, v.hw, o[0], o[1], o[2], o[3]))
			if was != Vector2.INF:
				jump = maxf(jump, was.distance_to(v.show_to))
				turn = maxf(turn, absf(was_dir.angle_to(v.show_dir_to)))
			was = v.show_to
			was_dir = v.show_dir_to
		if opts.has("lang") and r.time > log_t:
			log_t = r.time + 2.0
			print("  %.0f %s/%s %s u=%.1f lat=%.2f v=%.1f %s" % [r.time, r.phase, r.state, v.state, v.track_u, v.lat, v.speed, r.crew[0].step() if not r.crew.is_empty() else ""])
	out.append("%s %.0f s, %s, Abbruch '%s', engste Stelle %.2f m, größter Schritt %.3f m, größte Drehung %.3f" % [kind, r.time, "→".join(states), r.aborted, worst, jump, turn])
	ok(r.aborted == "" and (r.closed if kind == "home" else r.phase == "leave"), "%s: zu Ende gespielt" % kind)
	if kind != "errand":
		ok(worst > 0.0 and worst < INF, "%s: berührt keinen Nachbarn (%.2f m)" % [kind, worst])
		ok(jump < 0.12 and turn < 0.03, "%s: rollt, statt zu springen" % kind)
		ok(signal_, "%s: blinkt" % kind)


func service_has(r: RefCounted) -> bool:
	return sys.parts["service"].rounds.has(r)

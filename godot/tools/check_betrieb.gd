extends SceneTree
## Prüfung des Stadtbetriebs (Auftrag 69, docs/betrieb.md). Läuft ohne Bild mit fester Schrittweite, Teile lassen sich einzeln und nebeneinander starten:
##   godot --headless --path godot --fixed-fps 60 --script tools/check_betrieb.gd -- [--nur=muell,paket,laden,kehren,bau,amt,schlepp,autos,bahn,licht,himmel,klang,woche,spitzen,kosten]
## `kosten` misst Mittel und Spitzen und gehört allein auf den Rechner.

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
	gs.invulnerable = true                         # er steht minutenlang auf der Straße: überfahren hieße sechs Stunden später am Büdchen


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var only: PackedStringArray = String(opts.get("nur", "muell,paket,laden,kehren,bau,amt,schlepp,autos,bahn,licht,himmel,klang,woche")).split(",")
	var extra := ",life" if Array(only).any(func(n: String) -> bool: return n in ["bahn", "licht", "himmel", "klang", "woche", "spitzen", "kosten"]) else ""
	await start("traffic,finds,obstacles,feel,tram,betrieb" + extra, "8")
	for n in only:
		if has_method("_" + n):
			print("== ", n)
			if main.systems.has("life"):                   # jeder Teil fängt trocken an, egal was davor lief
				main.systems["life"].set_weather("clear")
				main.systems["life"].model.wet = 0.0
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
						slip_at = "%s %s %s, Tempo %.1f, Neigung %.2f, Mann %.2f m, Tonne %.2f m hoch, k %.2f, t %.1f s" % [a.role, s, a.step(), a.ped.speed_now, r.hauls[a]["tilt"], a.ped.global_position.y, (r.hauls[a]["node"] as Node3D).global_position.y, r.hauls[a]["k"], a.time if "time" in a else 0.0]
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
	var grip := [0.0, 0, 0]
	await _watch(r, 120.0, func() -> bool:
		for a in r.hauls:
			if float(r.hauls[a]["k"]) >= 1.0:
				for s: String in ["L", "R"]:
					grip[1] += 1
					if a.pose.settled(s):
						grip[2] += 1
						if a.pose.error_of(s) > grip[0]:
							grip[0] = a.pose.error_of(s)
							if opts.has("lang"):
								print("    %.3f %s %s" % [grip[0], s, a.step()])
		return r.phase != "work")
	ok(grip[1] > 60 and grip[2] > grip[1] * 0.7 and grip[0] < 0.06, "er trägt das Paket in beiden Händen (%d von %d Bildern, bis %.3f m daneben)" % [grip[2], grip[1], grip[0]])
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
	for i in 60 * 120:                                     # folgt ihr jemand, fährt sie zu statt zu kehren: dann dauert es länger
		if i > 60 * 60 and slow > 12.0:
			break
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
	var up: int = w.sites.reduce(func(n: int, q: RefCounted) -> int: return n + (3 if q.up else 0), 0)      # wer hier ankommt, hat vielleicht schon eine aufgebaut
	var cars: int = main.world.parked.size() + up
	ok(w.sites.size() == 3, "drei Baustellen auf der Karte: %s" % [w.sites.map(func(q: RefCounted) -> Vector3: return q.root.global_position.snapped(Vector3.ONE))])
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
	print("     vorher läuft: %s, Autos ringsum %d" % [o.beat != null, preload("res://scripts/betrieb/parked_rows.gd").near(main.world, Vector2(main.player.global_position.x, main.player.global_position.z), 78.0).size()])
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
	ok(await until(func() -> bool: return r.phase == "work", 120.0), "er hält neben dem Auto (%.0f s)" % r.time)
	if r.phase != "work":
		print("     Phase %s, Zustand %s, Tempo %.1f, steht %.0f s, Ziel %s, Wagen %s, Grund %s, vor ihm %s" % [r.phase, r.v.state, r.v.speed, r.v.still, r.target.get("at", "-"), r.v.pos, r.v.block_kind, r.v.lead.kind if r.v.lead != null else "-"])
	ok(r.state == "out", "der Fahrer steigt aus")
	# In der Ferne verschwindet der Körper: Die beweglichen Teile müssen das überleben und an den nächsten Körper kommen
	var rig: Node3D = r.rigs["saeule"]
	service.traffic._drop_body(r.v)
	await secs(1.0)
	ok(is_instance_valid(rig) and rig.is_inside_tree() and service.rounds.has(r), "der Kran übersteht, dass der Wagen kurz verschwindet")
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
			var off := false
			for i in 8:
				off = service.send(kind, true)
				if off:
					break
				await secs(1.0)
			ok(off, "%s: losgeschickt" % kind)
			if not off:
				continue
			await _watch_car(kind, service.rounds[-1], out)
		for l: String in out:
			print("     ", l)
	print("     Kosten %.0f µs im Mittel, Spitze %.0f µs" % [sys.cost["service"], sys.peak["service"]])
	service.clear()
	ok(service.towed.is_empty(), "alle Autos stehen wieder")


func _watch_car(kind: String, r: RefCounted, out: Array) -> void:
	var worst := INF
	var jump := 0.0
	var turn := 0.0
	var log_t := 0.0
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
			if not r.crew.is_empty() and is_instance_valid(r.crew[0].ped):
				var w: RefCounted = r.crew[0]
				if w._shoved > 2.5:
					var q := PhysicsShapeQueryParameters3D.new()
					var ball := SphereShape3D.new()
					ball.radius = 2.6
					q.shape = ball
					q.transform.origin = w.ped.global_position + Vector3.UP
					for hit: Dictionary in main.get_world_3d().direct_space_state.intersect_shape(q, 24) if main is Node3D else w.ped.get_world_3d().direct_space_state.intersect_shape(q, 24):
						var h: Node3D = hit["collider"]
						print("        daneben: %s %s layer %d" % [h.get_path(), h.global_position.snapped(Vector3.ONE * 0.1), h.collision_layer])
				print("      %s nach %s, Weg %s, geschoben %.1f, Umweg %s, Wagen %s" % [w.ped.global_position.snapped(Vector3.ONE * 0.01), w.goal.get("at"), w._way.slice(w._way_i, w._way_i + 3), w._shoved, w.ped.get_meta("detour", []), r.car_xf.origin.snapped(Vector3.ONE * 0.1)])
	out.append("%s %.0f s, %s, Abbruch '%s', engste Stelle %.2f m, größter Schritt %.3f m, größte Drehung %.3f" % [kind, r.time, "→".join(states), r.aborted, worst, jump, turn])
	ok(r.aborted == "" and (r.closed or r.state == "no" if kind == "home" else r.phase == "leave" or not service_has(r)), "%s: zu Ende gespielt" % kind)
	if kind != "errand":
		ok(worst > 0.0, "%s: berührt keinen Nachbarn (%.2f m)" % [kind, worst])
		ok(jump < 0.12 and turn < 0.03, "%s: rollt, statt zu springen" % kind)
		ok(signal_, "%s: blinkt" % kind)


func service_has(r: RefCounted) -> bool:
	return sys.parts["service"].rounds.has(r)


# ------------------------------------------------------------------------------------------------------ Bahn, Licht, Himmel, Klang, Woche

func _cost(key: String) -> void:
	print("     Kosten %.0f µs im Mittel, Spitze %.0f µs" % [sys.cost[key], sys.peak[key]])


func _hour(h: float) -> void:
	gs.hour = h
	main.day_night.advance_hours(0.0)
	main.day_night.hour = h
	main.day_night.target_hour = h
	main.day_night.apply()


func _bahn() -> void:
	var t: Node = sys.parts["tram"]
	var tram: Node = main.systems["tram"]
	ok(await until(func() -> bool: return tram.sim.trains.any(func(q: Variant) -> bool: return q.v > 4.0), 40.0), "eine Bahn fährt")
	var trn: Variant = null
	for q: Variant in tram.sim.trains:
		if q.v > 4.0:
			trn = q
	if trn == null:
		return
	var rail: Variant = tram.rails[trn.track]
	var ahead: float = minf(trn.s + 70.0, rail.length - 5.0)
	var side: Vector3 = (rail.dir_at(ahead) as Vector3).cross(Vector3.UP)
	main.player.global_position = rail.pos_at(ahead) + side * 4.0 + Vector3(0, 0.6, 0)
	var top := 0.0
	var early := 0.0
	for i in 60 * 70:
		await physics_frame
		main.player.global_position = rail.pos_at(ahead) + side * 4.0 + Vector3(0, 0.6, 0)
		if trn.s < ahead - 25.0:
			early = maxf(early, t.stats["hum"])
		top = maxf(top, t.stats["hum"])
		if trn.s > ahead + 20.0:
			break
	ok(early > 0.05 and top > early, "die Schiene summt schon vor dem Zug (%.2f, beim Zug %.2f)" % [early, top])
	var n: int = t.stats["sparks"]
	t.spark(trn)
	ok(t.stats["sparks"] == n + 1, "es funkt")
	var f: Dictionary = t._fx.filter(func(q: Dictionary) -> bool: return q["node"].visible)[0]
	var at: Vector3 = f["node"].global_position
	print("     Funke %.2f m hoch, %.1f m hinter der Zugspitze" % [at.y, at.distance_to(rail.pos_at(trn.s))])
	ok(at.y > 5.0 and at.y < 6.0, "am Fahrdraht")
	await secs(2.0)
	ok(not f["node"].visible or f["t"] < 1.3, "und ist wieder aus")      # bei Nässe kann es inzwischen neu funken
	_cost("tram")


func _licht() -> void:
	var l: Node = sys.parts["lamps"]
	main.player.global_position = Vector3(20, 0.6, 20)
	_hour(14.0)
	await secs(1.5)
	var budget: Node = main.day_night.lamp_budget
	var seen: Array = []
	var level := 0.0
	for i in 60:
		level = float(i) / 60.0 * 0.62
		var on := 0
		for q: Dictionary in budget.lamps:
			on += 1 if l.gate(q["pos"], level, 1.0) >= 1.0 else 0
		seen.append(on)
	var steps := 0
	for i in range(1, seen.size()):
		steps += 1 if seen[i] > seen[i - 1] else 0
	ok(seen[0] == 0 and seen[-1] == budget.lamps.size() and steps > 12, "die Laternen gehen nacheinander an (%d Stufen bis alle %d brennen)" % [steps, budget.lamps.size()])
	var bad: Array = budget.lamps.filter(func(q: Dictionary) -> bool: return l.is_broken(q["pos"]))
	ok(bad.size() > 0 and bad.size() < budget.lamps.size() / 15.0, "%d von %d sind kaputt" % [bad.size(), budget.lamps.size()])
	_hour(23.0)
	if not bad.is_empty():
		main.player.global_position = (bad[0]["pos"] as Vector3) * Vector3(1, 0, 1) + Vector3(2, 0.6, 2)
	await secs(3.0)
	var lo := INF
	var hi := 0.0
	for i in 60 * 14:
		await physics_frame
		if not bad.is_empty():
			var e: float = bad[0]["light"].light_energy
			lo = minf(lo, e)
			hi = maxf(hi, e)
	ok(hi > 0.5 and lo < hi * 0.3, "die kaputte flackert (%.2f bis %.2f)" % [lo, hi])
	print("     Spieler %s, Gesundheit %.0f, sitzt %s" % [main.player.global_position, gs.health, main.systems["feel"].get("touch").get("sitting") if main.systems["feel"].get("touch") != null else "?"])
	print("     %.2f Uhr (Ziel %.2f, läuft %s), Nacht %.2f, unten %.2f, Nässe %.2f, Stufe %.2f, Laternen %d" % [main.day_night.hour, main.day_night.target_hour, main.day_night.running, main.day_night.night, main.day_night.under, float(main.day_night.weather.get("wet", 0.0)), Mats.lamp_level(main.day_night.night), l._near.size()])
	ok(l._moths.visible, "Motten kreisen")
	_cost("lamps")


func _himmel() -> void:
	var sky: Node = sys.parts["sky"]
	main.player.global_position = Vector3(20, 0.6, 20)
	_hour(19.0)
	await secs(0.5)
	for k: String in ["plane", "geese", "starlings", "heli", "balloon"]:
		sky.clear()
		var th: Dictionary = sky.send(k)
		var last := Vector3.INF
		var jump := 0.0
		var high := INF
		for i in 240:
			await process_frame
			if not is_instance_valid(th["node"]):
				break
			var at: Vector3 = th["node"].global_position
			if last != Vector3.INF:
				jump = maxf(jump, at.distance_to(last))
			last = at
			high = minf(high, at.y)
		ok(high > 35.0 and jump < 2.0 and jump > 0.001, "%s fliegt ruhig (%.0f m hoch, %.2f m je Bild)" % [k, high, jump])
	for th: Dictionary in sky.things:
		th["t"] = 1000.0
	await secs(0.2)
	ok(sky.things.is_empty(), "alles fliegt weg und räumt sich ab")
	_cost("sky")


func _klang() -> void:
	var s: Node = sys.parts["sound"]
	var c: Node = sys.parts["cellars"]
	_hour(21.0)
	main.player.global_position = Vector3(134, 0.6, 150)
	await secs(9.0)
	print("     Kellerfenster: %d geprüft, %d zu sehen, %d mit Licht" % [c.spots.size(), c.stats["shown"], c.stats["lit"]])
	ok(c.stats["shown"] > 0, "Kellerfenster stehen an den Häusern")
	var got := 0
	for k: String in ["sirene", "hupe", "schiff", "klavier", "frau", "mann", "geschirr"]:
		s.clear()
		var played: bool = s.play_far(k)
		got += 1 if played else 0
		if not played:
			print("     nicht gespielt: ", k)
	ok(got == 7, "ferne Klänge: %d von 7" % got)
	if not s._pubs.is_empty():
		var q: Vector3 = s._pubs[0]
		main.player.global_position = q + Vector3(6, -0.8, 6)
		await secs(1.0)
		ok(s.stats["pub"] > 0.3, "Bass vor der Kneipe (%.2f)" % s.stats["pub"])
	# Durchfahrt zum Hof der eigenen Wohnung
	main.player.global_position = Vector3(134, 0.6, 150)
	await secs(1.5)
	var free: float = s.stats["hall"]
	var room := StaticBody3D.new()
	for b: Array in [[Vector3(6, 0.3, 14), Vector3(0, 3.6, 0)], [Vector3(0.3, 4, 14), Vector3(-1.8, 1.8, 0)], [Vector3(0.3, 4, 14), Vector3(1.8, 1.8, 0)]]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = b[0]
		cs.shape = box
		cs.position = b[1]
		room.add_child(cs)
	root.add_child(room)
	room.global_position = main.player.global_position - Vector3(0, 0.6, 0)
	await secs(1.5)
	ok(free < 0.1 and s.stats["hall"] > 0.5, "in der Durchfahrt hallt es (%.2f, im Freien %.2f)" % [s.stats["hall"], free])
	room.queue_free()
	_cost("sound")
	_cost("cellars")


func _woche() -> void:
	var r: Node = sys.parts["rhythm"]
	var sim: TrafficSim = main.systems["traffic"].sim
	var sun: Vector2 = r.level(6, 9.0)
	var fri: Vector2 = r.level(4, 18.0)
	ok(sun.x < 0.6 and sun.y < 0.5 and fri.x > 1.05 and fri.y >= 1.0, "Sonntag früh leer %s, Freitagabend voll %s" % [sun, fri])
	var worst := 0.0
	for d in 7:
		for i in 240:
			var a: Vector2 = r.level(d, i * 0.1)
			var b: Vector2 = r.level(d, i * 0.1 + 0.1) if i < 239 else r.level(d + 1, 0.0)
			worst = maxf(worst, (a - b).length())
	ok(worst < 0.13, "ohne Sprünge über die ganze Woche (%.3f je sechs Minuten)" % worst)
	gs.weekday = 6
	_hour(9.0)
	await secs(1.0)
	ok(sim.day_factor < 0.7 and main.peds.crowd < 0.5, "kommt im Verkehr und bei den Leuten an (%.2f, %.2f)" % [sim.day_factor, main.peds.crowd])
	r.peal()
	await secs(3.0)
	ok(r._bell.playing, "es läutet")
	main.player.global_position = Vector3(20, 0.6, 20)
	gs.weekday = 5
	r.forced = "spieltag"
	_hour(14.5)
	await secs(14.0)
	print("     Schals %d, Fähnchen %d, Leute nah %d" % [r.stats["scarves"], r.stats["flags"], main.peds.peds.size()])
	ok(r.stats["scarves"] > 0, "Leute tragen Schals")
	var goals: int = r.stats["goals"]                   # auch das Spiel selbst trifft
	r.goal(0)
	ok(r.stats["goals"] == goals + 1, "Tor")
	r.forced = ""
	gs.weekday = 1
	await secs(1.5)
	ok(r._scarves.is_empty() and r._flags.is_empty(), "nach dem Fest ist alles weg")
	_cost("rhythm")
	_cost("cars")


## Im echten Ablauf wird das Losschicken auf Bilder verteilt: Wie lange dauert das längste davon je Fahrt?
func _spitzen() -> void:
	var service: Node = sys.parts["service"]
	service.auto = false
	main.player.global_position = Vector3(float(opts.get("x", "134")), 0.6, float(opts.get("z", "150")))
	await secs(4.0)
	var all_worst := 0.0
	for kind: String in ["garbage", "parcel", "cargo", "sweeper", "home", "away", "errand"]:
		var need: Array = preload("res://scripts/betrieb/betrieb_balance.gd").ROUNDS[kind]["staff"]
		for s: String in need:
			await real(func() -> bool: return sys.staff.has_ready(s, need.count(s)), 40.0)
		var txt := ""
		var worst := 0.0
		for i in 3:
			service.clear()
			service._pending = {"kind": kind, "step": 0}
			for k in 12:
				sys.peak["service"] = 0.0
				await process_frame
				worst = maxf(worst, sys.peak["service"])
				if sys.peak["service"] > 1000.0:
					txt += " Bild %d %.1f ms" % [k, sys.peak["service"] / 1000.0]
		print("     %s: höchstens %.1f ms %s" % [kind, worst / 1000.0, txt])
		all_worst = maxf(all_worst, worst)
	service.clear()
	ok(all_worst < 16000.0, "keine Fahrt hält ein Bild auf (%.1f ms)" % [all_worst / 1000.0])


# ------------------------------------------------------------------------------------------------------ Kosten im Alltag und jede Fahrt vom ersten Bild an

## Mittel je Teil an drei Orten mit laufender Uhr, danach jede Fahrt kalt losgeschickt und bis zum Ende begleitet. Meldet jedes Bild über 1 ms mit dem Anlass.
func _kosten() -> void:
	var service: Node = sys.parts["service"]
	var sum := {}
	var loud: Array = []
	var steps := [0]
	for at: Vector3 in [Vector3(134, 0.6, 150), Vector3(20, 0.6, 20), Vector3(30, 0.6, 60)]:
		main.player.global_position = at
		await secs(1.0)
		var goal := Engine.get_process_frames() + 60 * int(opts.get("sek", "25"))
		while Engine.get_process_frames() < goal:
			var what := "Schritt %s, Vorrat %s, %s" % [service._pending.get("step", "-"), sys.staff._job, service.rounds.map(func(r: RefCounted) -> String: return "%s:%s %.0f %s" % [r.kind, r.phase, r.phase_t, r.crew.map(func(a: RefCounted) -> Variant: return a.step().get("at", a.step().get("what", a.step().get("do", "-"))))])]
			await process_frame
			steps[0] += 1
			for k: String in sys.last:
				sum[k] = float(sum.get(k, 0.0)) + float(sys.last[k])
				if float(sys.last[k]) > 1000.0:
					loud.append([float(sys.last[k]) / 1000.0, k, what])
	var total := 0.0
	var txt := ""
	for k: String in sum:
		total += sum[k] / steps[0]
		txt += " %s %.0f" % [k, sum[k] / steps[0]]
	print("     Mittel je Bild:%s, zusammen %.0f µs" % [txt, total])
	service.auto = false
	service.clear()
	main.player.global_position = Vector3(134, 0.6, 150)
	await secs(2.0)
	if opts.has("kurz"):
		opts["arten"] = "garbage"
	var worst := 0.0
	for kind: String in String(opts.get("arten", "parcel,cargo,sweeper,garbage,tow,home,away,errand")).split(","):
		var need: Array = preload("res://scripts/betrieb/betrieb_balance.gd").ROUNDS[kind]["staff"]
		for s: String in need:
			await real(func() -> bool: return sys.staff.has_ready(s, need.count(s)), 40.0)
		var high := 0.0
		var second := 0.0                                  # ein einzelnes Bild stört der Rechner selbst, erst das zweite zählt
		var acc := 0.0
		var n := 0
		var lines := ""
		for i in 5:
			service._pending = {"kind": kind, "step": 0}
			while not service._pending.is_empty():
				await process_frame
				if float(sys.last["service"]) > 1000.0:
					lines += "\n        %.1f ms beim Losschicken, Schritt %s" % [sys.last["service"] / 1000.0, service._pending.get("step", "?")]
				second = maxf(second, minf(high, sys.last["service"]))
				high = maxf(high, sys.last["service"])
			if not service.rounds.is_empty():
				break
			await secs(1.0)
		var goal := Engine.get_process_frames() + 60 * 75
		while not service.rounds.is_empty() and Engine.get_process_frames() < goal:
			var r: RefCounted = service.rounds[0]
			var what := "%s %s" % [r.phase, r.crew.map(func(a: RefCounted) -> Dictionary: return a.step())]
			await process_frame
			var us := float(sys.last["service"])
			acc += us
			n += 1
			second = maxf(second, minf(high, us))
			high = maxf(high, us)
			if us > 1000.0 and lines.count("\n") < 12:
				lines += "\n        %.1f ms: %s" % [us / 1000.0, what.left(110)]
		print("     %s: %d Bilder, Mittel %.0f µs, höchstens %.1f ms%s" % [kind, n, acc / maxf(n, 1.0), high / 1000.0, lines])
		worst = maxf(worst, second)
		service.clear()
		await secs(0.5)
	loud.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for e: Array in loud.slice(0, 24):
		print("     Alltag: %.1f ms %s (%s)" % e)
	print("     Bilder über 1 ms im Alltag: %d von %d" % [loud.size(), steps[0]])
	ok(total < 400.0, "im Mittel unter 0,4 ms (%.0f µs)" % total)
	ok(worst < 6000.0, "keine Fahrt braucht ein Bild lang mehr als 6 ms (%.1f ms, ohne den einen größten Ausreißer)" % [worst / 1000.0])

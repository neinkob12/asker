extends SceneTree
## Prüft die fahrende Stadtbahn (Auftrag 54, Teil Bahn), ohne Bild:  godot --headless --path godot --script tools/check_tram.gd
## 1. Gleisdaten und Welt  2. 15 Minuten Betrieb im Zeitraffer (Halt, Abstand, Korridor, Ruck, Tafel)  3. Hindernisse im Gleis
## (Auto, Spieler, Passant, Sprung vor den Zug)  4. Dienste `blocked_in` und `tracks`  5. `--tram=0`.
## 6. Fahrgäste am Bahnsteig: Wartende tagsüber, Aus- und Einsteigen, Abstand zum Gleis, Obergrenze, zu spät, Flucht nach Schüssen,
## Gefallene, freigegebene Figuren, `--passengers=0`.
## Jede Prüfung druckt OK oder FEHLER; am Ende steht die Zahl der Fehler (Exit-Code 1, wenn welche). Endet immer mit quit().

const B = preload("res://scripts/life/tram/tram_balance.gd")
const Track = preload("res://scripts/life/tram/tram_track.gd")

var main: Node
var sys
var GS: Node
var EV: Node
var failures := 0
var checks := 0
var placement: Dictionary


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func new_main(args: Dictionary) -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = args
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	for i in 3:
		await physics_frame


## Ruhe auf der Straße: Passanten abstellen und weit weg setzen, damit sie nicht ins Gleis laufen.
func park_peds() -> void:
	for p in main.peds.peds:
		(p as Node).set_physics_process(false)       # nicht DISABLED: sonst wäre der Körper nicht mehr in der Physik
		(p as Node).set_process(false)
		(p as Node3D).global_position = Vector3(900, 0, 900)


var _lap_ms := 0
var _lap_frames := 0
var total_ms := 0


## Laufzeit je Teil (Auftrag 55, fixes): Der Lauf braucht rund 20 000 Physikbilder; unter Last (mehrere Spiele gleichzeitig) reichte die
## Zeitgrenze von 200 s nicht, und es kam keine Zusammenfassung. Die Zahlen zeigen, welcher Teil wie viel kostet.
func lap(part: String) -> void:
	var ms := Time.get_ticks_msec() - _lap_ms
	var fr := Engine.get_physics_frames() - _lap_frames
	total_ms += ms
	print("  (Zeit: %s, %d Bilder in %.1f s, %.0f Bilder/s)" % [part, fr, float(ms) / 1000.0, float(fr) / maxf(float(ms) / 1000.0, 0.001)])
	_lap_ms = Time.get_ticks_msec()
	_lap_frames = Engine.get_physics_frames()


func _initialize() -> void:
	_lap_ms = Time.get_ticks_msec()
	_lap_frames = Engine.get_physics_frames()
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_tram_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	var f := FileAccess.open("res://data/placement.json", FileAccess.READ)
	placement = JSON.parse_string(f.get_as_text())
	await new_main({"systems": "tram", "nocustomers": "1", "nopatrol": "1"})
	sys = main.systems.get("tram")
	await part_data()
	lap("Daten")
	if sys != null and sys.enabled:
		await part_run()
		lap("Fahrt")
		await part_density()
		lap("Dichte")
		await part_obstacles()
		lap("Hindernisse")
		await part_services()
		lap("Halte")
	main.queue_free()
	await frames(3)
	await new_main({"systems": "tram", "nocustomers": "1", "nopatrol": "1"})
	sys = main.systems.get("tram")
	if sys != null and sys.enabled:
		park_peds()
		await part_passengers()
		lap("Fahrgäste")
	main.queue_free()
	await frames(3)
	await part_off()
	lap("Aus")
	print("\n%d Prüfungen, %d Fehler (Gesamtzeit %.0f s)" % [checks, failures, float(total_ms) / 1000.0])
	quit(1 if failures > 0 else 0)


# ------------------------------------------------------------------------------------------------ 1. Daten und Welt

func part_data() -> void:
	print("Gleisdaten und Welt")
	ok(sys != null and sys.enabled, "System tram ist geladen und läuft")
	if sys == null or not sys.enabled:
		return
	var rails: Array = sys.rails
	ok(rails.size() == 2, "zwei Gleise geladen (%d)" % rails.size())
	var wires: Array = placement["stops"]["wires"]
	for i in rails.size():
		var t = rails[i]
		var a: Vector3 = t.pos_at(t.ext)
		var b: Vector3 = t.pos_at(t.length - t.ext)
		ok(absf(WorldArea.rim_distance(a)) < 0.6 and absf(WorldArea.rim_distance(b)) < 0.6 and a.distance_to(b) > 600.0,
				"Gleis %d läuft von Kartenrand zu Kartenrand (x %.1f nach %.1f)" % [i, a.x, b.x])
		ok(t.length > 2.0 * t.ext + 400.0, "Gleis %d: Länge %.0f m mit Auslauf %.0f m an beiden Enden" % [i, t.length, t.ext])
		# Fahrdraht liegt auf derselben Linie: größter Abstand der Drahtpunkte zur Gleislinie
		var w: Array = wires[i]
		var worst := 0.0
		for k in range(0, w.size() / 3):
			var p := Vector3(w[k * 3], 0.0, w[k * 3 + 2])
			var pr: Vector3 = t.project(p, 10.0)
			worst = maxf(worst, absf(pr.y))
		ok(worst < 0.1, "Gleis %d: Fahrdraht höchstens %.1f cm neben der Linie" % [i, worst * 100.0])
		ok(t.stop_s > t.ext + 100.0 and t.stop_s < t.length - t.ext - 100.0, "Gleis %d: Haltepunkt s=%.1f liegt im Kartenbereich" % [i, t.stop_s])
		ok(t.vlim.size() > 100 and t.limit_at(t.stop_s) > 5.0, "Gleis %d: Tempo-Grenzen vorhanden (am Halt %.1f m/s)" % [i, t.limit_at(t.stop_s)])
	# Welt: stehende Bahn weg, Haltestelle da
	ok(main.world.get_node_or_null("Stadtbahn") == null, "der stehende Zug der Welt ist weg")
	var stop: Node = main.world.get_node_or_null("Haltestelle")
	ok(stop != null and stop.get_child_count() >= 6, "die Haltestelle ist noch da (%d Teile)" % (stop.get_child_count() if stop else 0))
	ok(stop != null and stop.get_node_or_null("Fahrdraht") != null, "Fahrdraht steht noch")
	ok(main.world.get_node_or_null("Bus") != null, "der abgestellte Bus steht noch (nicht mein Teil)")
	var halts: int = sys.rails[0].stops.size() + sys.rails[1].stops.size()
	ok(halts >= 8, "vier Halte je Gleis (%d Bahnsteige)" % halts)
	var at_stop := {}
	for bd in sys.boards:
		at_stop["%d:%d" % [int(bd["track"]), int(bd["stop"])]] = (bd["faces"] as Array).size()
	ok(sys.boards.size() == halts and at_stop.size() == halts and at_stop.values().min() == 2,
			"je Bahnsteig eine Tafel mit zwei Seiten, jede bei ihrem Halt (%d Tafeln an %d Bahnsteigen)" % [sys.boards.size(), at_stop.size()])
	var got_trains: Array = get_nodes_in_group("trams")
	ok(got_trains.size() >= 1, "Züge in der Gruppe trams (%d)" % got_trains.size())
	ok(got_trains.size() > 0 and "speed" in got_trains[0], "jeder Zug hat speed")
	if got_trains.size() > 0:
		var z: Node = got_trains[0]
		var bodies := z.find_children("*", "AnimatableBody3D", false, false)
		ok(bodies.size() == 6, "ein Zug hat sechs Wagenteile mit Körper (%d)" % bodies.size())
		ok(bodies.size() > 0 and (bodies[0] as AnimatableBody3D).collision_layer == 4, "Körper liegen auf Ebene 4")
		var box := ((bodies[0] as Node).get_child(0) as CollisionShape3D).shape as BoxShape3D
		ok(box != null, "Kastenform je Wagenteil")


# ------------------------------------------------------------------------------------------------ 2. Betrieb im Zeitraffer

func part_run() -> void:
	print("15 Minuten Betrieb (Zeitraffer, ohne Hindernisabfragen)")
	sys.scan_enabled = false
	sys.set_physics_process(false)             # die Schritte kommen von hier
	var sim = sys.sim
	var arrivals := {0: [], 1: []}             # Gleis -> Liste [Zeit, Fehler zur Haltestelle]
	var departs := {0: 0, 1: 0}
	var last_depart := {0: -99.0, 1: -99.0}
	var stop_err := {0: 0.0, 1: 0.0}           # Gleis -> größter Fehler an allen Halten
	var cb_a := func(d: Dictionary) -> void:
		var t = sys.rails[int(d["track"])]
		var pr: Vector3 = t.project(d["pos"], 6.0)
		var near := 0                          # welcher Halt des Gleises?
		for k in t.stops.size():
			if absf(pr.x - float(t.stops[k]["s"])) < absf(pr.x - float(t.stops[near]["s"])):
				near = k
		stop_err[int(d["track"])] = maxf(stop_err[int(d["track"])], absf(pr.x - float(t.stops[near]["s"])))
		if near == t.main_stop:
			arrivals[int(d["track"])].append([sim.time, pr.x - t.stop_s])
	var cb_d := func(d: Dictionary) -> void:
		departs[int(d["track"])] += 1
		if absf(sys.rails[int(d["track"])].project(d["pos"], 6.0).x - sys.rails[int(d["track"])].stop_s) < 20.0:
			last_depart[int(d["track"])] = sim.time
	# Ferne Tafeln rechnen nicht (Auftrag 63): der Spieler steht am Haupthalt, neben der Tafel von Gleis 1
	for bd in sys.boards:
		if int(bd["track"]) == 1 and int(bd["stop"]) == sys.rails[1].main_stop:
			main.player.global_position = (bd["pos"] as Vector3) + Vector3(0, 0.1, 0) - (bd["node"] as Node3D).global_basis.z * 1.5
	EV.on("tram_arrived", cb_a)
	EV.on("tram_departed", cb_d)
	EV.clear_history()
	var seen := {}                             # Zug-Kennung -> Train
	var min_gap := INF
	var overlaps := 0
	var worst_lateral := 0.0
	var corridor_checks := 0
	var max_trains := 0
	var samples := []
	var dt := 1.0 / 60.0
	var total := 15 * 60 * 60
	var t_wall := Time.get_ticks_usec()
	var tram_view_ok := 0
	var first_view_checked := false
	for step in total:
		sys._physics_process(dt)
		for trn in sim.trains:
			seen[trn.id] = trn
		if step % 6 == 0:
			max_trains = maxi(max_trains, sim.trains.size())
			for k in 2:
				var list: Array = sim.trains_on(k)
				for j in range(1, list.size()):
					var gap: float = list[j - 1].s - sim.length - list[j].s
					min_gap = minf(min_gap, gap)
					if gap < 0.0:
						overlaps += 1
		if step % 60 == 30:
			for trn in sim.trains:
				var v = sys.views.get(trn.id)
				if v == null:
					continue
				corridor_checks += 1
				worst_lateral = maxf(worst_lateral, _corridor_worst(v, trn))
			if not first_view_checked and sim.trains.size() > 0:
				first_view_checked = true
		if step % 1200 == 500:
			# Tafel: erste Zeile jeder Tafelseite mit der echten nächsten Ankunft vergleichen (später ausgewertet)
			var rows := []
			for bd in sys.boards:
				if int(bd["stop"]) != sys.rails[int(bd["track"])].main_stop:
					continue                        # verglichen wird am Haupthalt
				var face: Node3D = bd["faces"][0]
				var txt: String = (face.get_meta("line") as Label3D).text.split("\n")[0] + " " + (face.get_meta("time") as Label3D).text.split("\n")[0]
				rows.append([int(bd["track"]), txt])
			var dwelling := [false, false]
			for trn in sim.trains:
				if trn.state == "dwell" and trn.next_stop == sys.rails[trn.track].main_stop:
					dwelling[trn.track] = true
			samples.append({"t": sim.time, "rows": rows, "dwelling": dwelling, "departed": last_depart.duplicate()})
		if step % 7000 == 6999:
			await process_frame            # dem Motor Luft lassen
	var wall := (Time.get_ticks_usec() - t_wall) / 1.0e6
	EV.off("tram_arrived", cb_a)
	EV.off("tram_departed", cb_d)
	print("  (%.0f s Rechenzeit, %d Züge gesehen, höchstens %d gleichzeitig)" % [wall, seen.size(), max_trains])
	for k in 2:
		var arr: Array = arrivals[k]
		ok(arr.size() >= 6, "Gleis %d: %d Halte in 15 Minuten (mindestens 6)" % [k, arr.size()])
		var worst_err: float = stop_err[k]
		ok(worst_err <= B.STOP_TOLERANCE, "Gleis %d: Zugspitze hält höchstens %.2f m neben dem Haltepunkt (Soll 0,5)" % [k, worst_err])
		if arr.size() >= 3:
			var sum := 0.0
			for j in range(1, arr.size()):
				sum += float(arr[j][0]) - float(arr[j - 1][0])
			var avg := sum / (arr.size() - 1)
			ok(avg > 80.0 and avg < 140.0, "Gleis %d: Takt im Mittel %.0f s (Soll 105)" % [k, avg])
	ok(departs[0] >= 5 and departs[1] >= 5, "Ereignis tram_departed kam (%d und %d)" % [departs[0], departs[1]])
	ok(EV.count("tram_arrived") >= 12 and EV.count("tram_departed") >= 10, "Ereignisse tram_arrived (%d) und tram_departed (%d) wurden gesendet" % [EV.count("tram_arrived"), EV.count("tram_departed")])
	ok(overlaps == 0, "zwei Züge überlappen nie (der Takt lässt sie hier nie zugleich auf einem Gleis; strenger Test danach)")
	ok(corridor_checks > 100 and worst_lateral <= 1.535 + 0.45, "kein Wagenteil verlässt den Gleiskorridor (%d Messungen, größter Abstand einer Ecke zur Gleislinie %.2f m, Grenze %.2f m)" % [corridor_checks, worst_lateral, 1.535 + 0.45])
	var max_acc := 0.0
	var max_brk := 0.0
	var max_jerk := 0.0
	var emerg := 0.0
	for id in seen:
		var trn = seen[id]
		max_acc = maxf(max_acc, trn.max_accel)
		max_brk = maxf(max_brk, trn.max_decel_normal)
		max_jerk = maxf(max_jerk, trn.max_jerk_normal)
		emerg += trn.emergency_time
	ok(max_acc <= B.ACCEL + 0.01, "Beschleunigung höchstens %.2f m/s² (Grenze %.1f)" % [max_acc, B.ACCEL])
	ok(max_brk <= B.BRAKE + 0.01, "Bremsung höchstens %.2f m/s² (Grenze %.1f)" % [max_brk, B.BRAKE])
	ok(max_jerk <= B.JERK + 0.02, "Ruck höchstens %.2f m/s³ (Grenze %.1f)" % [max_jerk, B.JERK])
	ok(emerg == 0.0, "ohne Hindernis nie Notbremsung (%.1f s)" % emerg)
	# Tafel
	var board_ok := 0
	var board_bad := 0
	for smp in samples:
		for row in smp["rows"]:
			var track := int(row[0])
			var txt: String = row[1]
			var actual := -1.0
			for a in arrivals[track]:
				if float(a[0]) > float(smp["t"]):
					actual = float(a[0]) - float(smp["t"])
					break
			if actual < 0.0:
				continue
			if txt.ends_with("Sofort"):
				if smp["dwelling"][track] or actual < 30.0 or float(smp["t"]) - float(smp["departed"][track]) < 1.6:
					board_ok += 1
				else:
					board_bad += 1
					print("    Tafel Gleis %d t=%.0f: '%s', echte nächste Ankunft in %.0f s" % [track, float(smp["t"]), txt, actual])
			else:
				var parts := txt.split(" ")
				var n := 0
				for p in parts:
					if p.is_valid_int():
						n = int(p)
				if actual >= (n - 1) * 60.0 - 5.0 and actual <= n * 60.0 + 5.0:
					board_ok += 1
				else:
					board_bad += 1
					print("    Tafel Gleis %d t=%.0f: '%s', echte nächste Ankunft in %.0f s" % [track, float(smp["t"]), txt, actual])
	ok(board_ok >= 20 and board_bad == 0, "Tafel: %d Zeilen passen zur nächsten Ankunft, %d nicht" % [board_ok, board_bad])
	# Räder auf Schienenhöhe: Unterkante der Bilder gegen den Schienenkopf
	sys.clear_trains()
	var tr0 = sys.spawn_test_train(0, sys.rails[0].stop_s, 0.0)
	var v0 = sys.views[tr0.id]
	v0.place(tr0.s, tr0.s, 1.0)
	var low := 99.0
	var high := -99.0
	for p in v0.parts:
		var mi: MeshInstance3D = p["mesh"]
		var bottom: float = mi.global_transform.origin.y + (mi.mesh as ArrayMesh).get_aabb().position.y
		low = minf(low, bottom)
		high = maxf(high, bottom)
	ok(absf(low - 0.045) < 0.05 and absf(high - 0.045) < 0.05, "Räder auf Schienenhöhe: Unterkante %.3f bis %.3f m, Schienenkopf 0.045 m" % [low, high])
	# Zug am Bahnsteig: Schwanz bis Spitze liegt innerhalb des Bahnsteigs
	var t0 = sys.rails[0]
	ok(tr0.s - sim.length >= t0.platform.x - 0.6 and tr0.s <= t0.platform.y + 0.6,
			"Zug steht am Bahnsteig (%.1f bis %.1f, Bahnsteig %.1f bis %.1f)" % [tr0.s - sim.length, tr0.s, t0.platform.x, t0.platform.y])
	# Länge des Zuges aus den Modellen passt zur Simulation
	ok(absf(v0.length - sim.length) < 0.3, "Länge des Zuges %.2f m passt zur Simulation (%.2f m)" % [v0.length, sim.length])
	sys.set_physics_process(true)
	sys.scan_enabled = true
	sys.clear_trains()
	print("  Kosten je Schritt im Zeitraffer: Mittel %.0f µs, größter %d µs (%d Schritte)" % [float(sys.stats["cost_us"]) / maxf(1.0, float(sys.stats["steps"])), sys.stats["cost_max_us"], sys.stats["steps"]])


## Größter Abstand einer Ecke (Grundfläche) eines Wagenteils zur Gleislinie.
func _corridor_worst(v, trn) -> float:
	var worst := 0.0
	var track = sys.rails[trn.track]
	for i in v.parts.size():
		var p: Dictionary = v.parts[i]
		var xf: Transform3D = v.part_transform(i, trn.s)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var w: Vector3 = xf * Vector3(sx * float(p["half_w"]), 0.0, sz * float(p["len"]) * 0.5)
				var pr: Vector3 = track.project(w, 8.0)
				if pr.x < 1.0 or pr.x > track.length - 1.0:
					continue            # im Auslauf vor dem Anfang der Linie: es gibt kein "daneben"
				worst = maxf(worst, absf(pr.y))
	return worst


## Dichter Verkehr: alle 15 s ein neuer Zug auf Gleis 0, der erste wird zwei Minuten am Halt festgehalten (Hindernis in der
## Simulation). Die folgenden müssen auflaufen, ohne sich zu berühren, und danach wieder anfahren.
func part_density() -> void:
	print("Abstand bei dichtem Verkehr (Simulation, Zug festgehalten)")
	var sim = sys.sim
	sys.clear_trains()
	sim.spawn_enabled = false
	sim.time = 0.0
	var dt := 1.0 / 30.0
	var min_gap := INF
	var overlaps := 0
	var spawned := 0
	var hold_until := 140.0
	var leader_id := -1
	var max_on_track := 0
	var emerg := 0.0
	var rested := 0
	var at_release := {}                       # Zug-Kennung -> Strecke beim Freigeben
	for step in int(420.0 / dt):
		if sim.time >= spawned * 15.0 and spawned < 9:
			if sim._try_spawn(0):
				spawned += 1
				if leader_id < 0:
					leader_id = sim.trains[sim.trains.size() - 1].id
		for trn in sim.trains:
			if trn.id == leader_id and sim.time < hold_until:
				trn.obs_s = 150.0
			elif trn.id == leader_id:
				trn.obs_s = INF
		if at_release.is_empty() and sim.time >= hold_until:
			for trn in sim.trains:
				at_release[trn.id] = trn.s
		sim.step(dt)
		sim.take_events()
		var list: Array = sim.trains_on(0)
		max_on_track = maxi(max_on_track, list.size())
		for j in range(1, list.size()):
			var gap: float = list[j - 1].s - sim.length - list[j].s
			min_gap = minf(min_gap, gap)
			if gap < 0.0:
				overlaps += 1
	for trn in sim.trains:
		emerg += trn.emergency_time
	ok(max_on_track >= 3, "bis zu %d Züge gleichzeitig auf einem Gleis" % max_on_track)
	ok(overlaps == 0 and min_gap >= B.FOLLOW_GAP - 1.0, "kein Überlappen, kleinster Abstand %.1f m (Soll mindestens %.0f m)" % [min_gap, B.FOLLOW_GAP])
	# Am Ende stehen auf der langen Strecke immer einige am Halt oder dahinter an: gezählt wird, wer seit dem Freigeben vorankam
	var moving := 0
	var waited := 0
	for trn in sim.trains:
		if at_release.has(trn.id):
			waited += 1
			if trn.s > float(at_release[trn.id]) + 60.0:
				moving += 1
	ok(moving == waited, "nach dem Freigeben fahren alle Züge wieder (%d von %d)" % [moving, waited])
	ok(emerg == 0.0, "Auflaufen ohne Notbremsung (%.1f s)" % emerg)
	sys.clear_trains()
	sim.spawn_enabled = true


# ------------------------------------------------------------------------------------------------ 3. Hindernisse im Gleis

class Thing extends StaticBody3D:
	func _init(size: Vector3, layer: int) -> void:
		collision_layer = layer
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position.y = size.y * 0.5
		add_child(cs)


func _place_on_track(node: Node3D, track, s: float) -> void:
	var p: Vector3 = track.pos_at(s)
	node.global_transform = Transform3D(Basis.looking_at(track.dir_at(s), Vector3.UP), Vector3(p.x, 0.0, p.z))


func _wait_for_stop(trn, max_frames: int) -> bool:
	var n := 0
	while n < max_frames:
		await physics_frame
		n += 1
		if trn.v < 0.01 and trn.state == "run" and n > 30:
			return true
	return false


func _wait_for_move(trn, max_frames: int) -> bool:
	var n := 0
	while n < max_frames:
		await physics_frame
		n += 1
		if trn.v > 1.0:
			return true
	return false


func part_obstacles() -> void:
	print("Hindernisse im Gleis")
	park_peds()
	# Die Verwaltung räumt weit entfernte Passanten ab (große Karte): sie ruht, solange hier einer von Hand gesetzt wird
	main.peds.set_process(false)
	main.peds.set_physics_process(false)
	var sim = sys.sim
	sim.spawn_enabled = false
	var track = sys.rails[0]
	var s_obs := 215.0
	var pl = main.player
	pl.global_position = Vector3(0, 0.3, 0)      # Spieler erst einmal weg vom Gleis (mitten auf dem Platz)
	await frames(2)
	# --- ein Körper auf Ebene 4 (Auto)
	sys.clear_trains()
	var car := Thing.new(Vector3(1.8, 1.4, 4.2), 4)
	main.add_child(car)
	_place_on_track(car, track, s_obs)
	var trn = sys.spawn_test_train(0, 100.0, 12.0)
	var stopped: bool = await _wait_for_stop(trn, 60 * 70)
	var gap: float = (s_obs - 2.1) - trn.s
	ok(stopped, "Zug bleibt vor dem Auto im Gleis stehen (s=%.1f, Tempo %.2f)" % [trn.s, trn.v])
	ok(gap >= 1.0, "Abstand zum Hindernis %.1f m (mindestens 1 m)" % gap)
	ok(trn.emergency_time == 0.0, "rechtzeitig, ohne Notbremsung (%.1f s)" % trn.emergency_time)
	ok(trn.max_decel <= B.BRAKE + 0.01 and trn.max_jerk <= B.JERK + 0.02, "sanft: Bremsung höchstens %.2f m/s², Ruck %.2f m/s³" % [trn.max_decel, trn.max_jerk])
	ok(int(sys.stats["bells"]) >= 1, "Klingel ertönt (%d)" % sys.stats["bells"])
	car.queue_free()
	var moved: bool = await _wait_for_move(trn, 60 * 20)
	ok(moved, "nach dem Wegräumen fährt der Zug weiter (Tempo %.1f)" % trn.v)
	# --- der Spieler zu Fuß im Gleis
	sys.clear_trains()
	var sp: Vector3 = track.pos_at(s_obs)
	pl.global_position = Vector3(sp.x, 0.3, sp.z)
	pl.velocity = Vector3.ZERO
	var tr2 = sys.spawn_test_train(0, 100.0, 12.0)
	stopped = await _wait_for_stop(tr2, 60 * 70)
	var pr: Vector3 = track.project(pl.global_position, 6.0)
	gap = pr.x - tr2.s
	ok(stopped and gap >= 1.0, "Zug hält vor dem Spieler im Gleis, Abstand %.1f m" % gap)
	ok(GS.health >= Balance.HEALTH_MAX - 0.01, "der Spieler hat keinen Schaden genommen (%.0f)" % GS.health)
	var side: Vector3 = Vector3(-track.dir_at(s_obs).z, 0, track.dir_at(s_obs).x) * 6.0
	pl.global_position += side
	moved = await _wait_for_move(tr2, 60 * 20)
	ok(moved, "Spieler geht aus dem Gleis, Zug fährt weiter")
	# --- ein Passant im Gleis
	sys.clear_trains()
	var ped: Node3D = main.peds.peds[0]
	ped.set_meta("keep_live", true)          # sonst kann der Pool die Figur während der Prüfung freigeben (Signal 11)
	ped.global_position = Vector3(sp.x, 0.1, sp.z)
	var tr3 = sys.spawn_test_train(0, 100.0, 12.0)
	stopped = await _wait_for_stop(tr3, 60 * 70)
	ok(stopped and (sp - track.pos_at(tr3.s)).length() >= 3.0, "Zug hält auch vor einem Passanten (s=%.1f)" % tr3.s)
	ped.global_position = Vector3(900, 0, 900)
	moved = await _wait_for_move(tr3, 60 * 20)
	ok(moved, "Passant weg, Zug fährt weiter")
	main.peds.set_process(true)
	main.peds.set_physics_process(true)
	# --- Auto auf dem anderen Gleis (Gleis 1) behindert Gleis 0 nicht
	sys.clear_trains()
	var track1 = sys.rails[1]
	var car2 := Thing.new(Vector3(1.8, 1.4, 4.2), 4)
	main.add_child(car2)
	_place_on_track(car2, track1, 215.0)
	var tr4 = sys.spawn_test_train(0, 100.0, 12.0)
	await frames(60 * 4)
	ok(tr4.v > 8.0, "ein Auto auf dem anderen Gleis stört nicht (Tempo %.1f)" % tr4.v)
	car2.queue_free()
	# --- Sprung vor den Zug: zu knapp zum Bremsen, Spieler wird weggestoßen und nimmt Schaden
	sys.clear_trains()
	GS.health = Balance.HEALTH_MAX
	GS.down = false
	var tr5 = sys.spawn_test_train(0, 100.0, 12.0)
	var spawn_pos: Vector3 = track.pos_at(tr5.s + 9.0)
	pl.global_position = Vector3(spawn_pos.x, 0.3, spawn_pos.z)
	pl.velocity = Vector3.ZERO
	EV.clear_history()
	var hits_before: int = sys.stats["pushes"]
	for push_i in 240:
		await physics_frame
		if push_i >= 90 and int(sys.stats["pushes"]) > hits_before:
			break
	await frames(30)
	ok(int(sys.stats["pushes"]) > hits_before, "zu knapp zum Bremsen: der Zug stößt den Spieler weg")
	ok(GS.health < Balance.HEALTH_MAX - 1.0, "und der Spieler nimmt Schaden (Gesundheit %.0f von %.0f)" % [GS.health, Balance.HEALTH_MAX])
	var pr2: Vector3 = track.project(pl.global_position, 8.0)
	ok(absf(pr2.y) > 1.5, "Spieler liegt danach neben dem Gleis (Abstand %.1f m)" % absf(pr2.y))
	ok(EV.count("tram_hit") >= 1, "Ereignis tram_hit wurde gesendet")
	ok(tr5.emergency_time > 0.0, "dabei Notbremsung (%.1f s)" % tr5.emergency_time)
	GS.health = Balance.HEALTH_MAX
	sys.clear_trains()
	pl.global_position = Vector3(0, 0.3, 0)
	print("  Kosten je Schritt mit Abfragen: Mittel %.0f µs, Abfrage %.0f µs" % [float(sys.stats["cost_us"]) / maxf(1.0, float(sys.stats["steps"])), float(sys.stats["scan_cost_us"]) / maxf(1.0, float(sys.stats["scans"]))])


# ------------------------------------------------------------------------------------------------ 4. Dienste

func part_services() -> void:
	print("Dienste für andere Systeme")
	var sim = sys.sim
	var track = sys.rails[0]
	var t_lines: Array = sys.tracks()
	ok(t_lines.size() == 2 and t_lines[0] is PackedVector3Array and (t_lines[0] as PackedVector3Array).size() > 20,
			"tracks() liefert je Gleis eine Mittellinie (%d Gleise, %d Punkte)" % [t_lines.size(), (t_lines[0] as PackedVector3Array).size() if t_lines.size() > 0 else 0])
	sys.clear_trains()
	ok(not sys.blocked_in(track.pos_at(130.0), 3.0, 10.0), "ohne Zug ist blocked_in falsch")
	var trn = sys.spawn_test_train(0, 100.0, 12.0)
	ok(sys.blocked_in(track.pos_at(130.0), 3.0, 5.0), "blocked_in wahr: Zug erreicht den Punkt 30 m voraus in 2,5 s")
	ok(not sys.blocked_in(track.pos_at(130.0), 3.0, 1.0), "blocked_in falsch: in 1 s ist er noch nicht da")
	ok(sys.blocked_in(track.pos_at(70.0), 1.0, 0.1), "blocked_in wahr: Punkt liegt unter dem Zug")
	ok(not sys.blocked_in(track.pos_at(20.0), 3.0, 8.0), "blocked_in falsch: Punkt hinter dem Zug, der ist schon vorbei")
	ok(not sys.blocked_in(Vector3(0, 0, 0), 3.0, 10.0), "blocked_in falsch: Punkt weit vom Gleis")
	var side_pt: Vector3 = track.pos_at(130.0) + Vector3(-track.dir_at(130.0).z, 0, track.dir_at(130.0).x) * 9.0
	ok(not sys.blocked_in(side_pt, 3.0, 5.0), "blocked_in falsch: Punkt 9 m neben dem Gleis, Radius 3 m")
	var near_pt: Vector3 = track.pos_at(130.0) + Vector3(-track.dir_at(130.0).z, 0, track.dir_at(130.0).x) * 4.0
	ok(sys.blocked_in(near_pt, 3.0, 5.0), "blocked_in wahr: Punkt 4 m neben dem Gleis, Radius 3 m (Zugseite 1,5 m)")
	sys.clear_trains()
	ok(not sys.blocked_in(track.pos_at(130.0), 3.0, 10.0), "und nach dem Wegnehmen wieder falsch")
	sim.spawn_enabled = true


# ------------------------------------------------------------------------------------------------ 5. --tram=0

func part_off() -> void:
	print("Startargument --tram=0")
	await new_main({"systems": "tram", "tram": "0", "nocustomers": "1", "nopatrol": "1"})
	var s = main.systems.get("tram")
	ok(s != null and not s.enabled, "System meldet sich ab")
	ok(s != null and s.passengers == null and s.passengers_count() == 0, "ohne Bahn gibt es keine Fahrgäste")
	ok(main.world.get_node_or_null("Stadtbahn") != null, "der stehende Zug der Welt bleibt")
	ok(get_nodes_in_group("trams").is_empty(), "keine fahrenden Züge")
	main.queue_free()
	await frames(2)
	await new_main({"systems": "tram", "passengers": "0", "nocustomers": "1", "nopatrol": "1"})
	var s0 = main.systems.get("tram")
	await frames(120)
	ok(s0 != null and s0.enabled and s0.passengers == null and s0.passengers_count() == 0, "--passengers=0 schaltet die Fahrgäste ab, die Bahn fährt")
	main.queue_free()
	await frames(2)


# ------------------------------------------------------------------------------------------------ 6. Fahrgäste

func _pax_axis_min(pax) -> float:
	var worst := INF
	for rec in pax.recs:
		if String(rec["mode"]) in ["wait", "back", "evade", "board", "walk_in", "alight"]:
			var ped = rec["ped"]
			if is_instance_valid(ped):
				var pr: Vector3 = sys.rails[int(rec["track"])].project((ped as Node3D).global_position, 30.0)
				worst = minf(worst, absf(pr.y))
	return worst


func part_passengers() -> void:
	print("Fahrgäste am Bahnsteig")
	# Fahrgäste gibt es nur an Halten nahe beim Spieler, und ein neues Spiel beginnt weit weg vom Chlodwigplatz
	main.player.global_position = Vector3(20, 0.3, 40)
	var pax = sys.passengers
	ok(pax != null, "das System hat Fahrgäste (passengers)")
	if pax == null:
		return
	var n := 0
	while not pax.enabled and n < 900:
		await physics_frame
		n += 1
	ok(pax.enabled, "Fahrgäste sind bereit (nach %d Schritten)" % n)
	if not pax.enabled:
		return
	var plat_ok := true
	for i in 2:
		plat_ok = plat_ok and int(pax.sides[i]) != 0 and (pax.spots[i] as Array).size() >= 8 and (pax.exits[i] as Array).size() == 2
	ok(plat_ok, "beide Bahnsteige haben eine Seite, Warteplätze (%d und %d) und zwei Ausgänge" % [(pax.spots[0] as Array).size(), (pax.spots[1] as Array).size()])
	sys.clear_trains()
	sys.sim.spawn_enabled = false
	# Nachts wenige, tagsüber mehr
	GS.hour = 2.0
	pax._roll_targets()
	ok(int(pax._target[0]) <= 2 and int(pax._target[1]) <= 2, "nachts höchstens 2 Wartende je Bahnsteig (Soll %d und %d)" % [pax._target[0], pax._target[1]])
	GS.hour = 12.0
	pax._roll_targets()
	ok(int(pax._target[0]) >= 2 and int(pax._target[1]) >= 2, "tagsüber mindestens 2 je Bahnsteig (Soll %d und %d)" % [pax._target[0], pax._target[1]])
	var max_count := 0
	var min_axis := INF
	# Läuft, bis auf beiden Bahnsteigen jemand wartet (mindestens 900, höchstens 2200 Bilder): früher feste 2200 Bilder
	for i in 2200:
		await physics_frame
		max_count = maxi(max_count, pax.count())
		if i % 10 == 0:
			min_axis = minf(min_axis, _pax_axis_min(pax))
		if i >= 900 and pax.waiting_count(0) >= 1 and pax.waiting_count(1) >= 1 and pax.waiting_count() >= 4:
			break
	ok(pax.waiting_count(0) >= 1 and pax.waiting_count(1) >= 1, "tagsüber warten Leute auf beiden Bahnsteigen (%d und %d)" % [pax.waiting_count(0), pax.waiting_count(1)])
	ok(pax.waiting_count() >= 4, "es warten mehrere (%d)" % pax.waiting_count())
	ok(min_axis >= B.PAX_AXIS_MIN, "niemand näher als %.1f m an der Gleisachse (kleinster Wert %.2f m)" % [B.PAX_AXIS_MIN, min_axis])
	var on_ground := true
	for rec in pax.recs:
		var pd = rec["ped"]
		if is_instance_valid(pd) and absf((pd as Node3D).global_position.y) > 3.0:
			on_ground = false
	ok(on_ground, "alle stehen auf dem Boden (keine Figur unter oder über der Welt)")
	# Zug hält (ganz normal bis zur Abfahrt): Aussteigen und Einsteigen
	var before: Dictionary = pax.stats.duplicate()
	var track_with := 0 if pax.waiting_count(0) >= pax.waiting_count(1) else 1
	sys.clear_trains()
	var trn = sys.sim.spawn_at_stop(track_with, 0.5)
	sys._add_view(trn)
	var door_n: int = 0
	while trn.doors < 0.5 and door_n < 600:
		await physics_frame
		door_n += 1
	ok(trn.doors >= 0.5, "Türen offen nach %.1f s" % (door_n / 60.0))
	var start_pos := {}
	var board_seen := false
	var spawn_axis := INF
	for i in 130:
		await physics_frame
		for rec in pax.recs:
			if String(rec["mode"]) == "alight":
				var pd = rec["ped"]
				if is_instance_valid(pd) and not start_pos.has(pd):
					start_pos[pd] = (pd as Node3D).global_position
					spawn_axis = minf(spawn_axis, absf((sys.rails[track_with].project((pd as Node3D).global_position, 30.0) as Vector3).y))
		if pax.count_mode("board") > 0:
			board_seen = true
	ok(int(pax.stats["alighted"]) - int(before["alighted"]) >= 1, "es steigen Leute aus (%d)" % (int(pax.stats["alighted"]) - int(before["alighted"])))
	ok(start_pos.size() >= 1 and spawn_axis >= B.PAX_AXIS_MIN and pax.count() <= B.PAX_MAX, "Aussteigende erscheinen an den Türen (%.2f m von der Gleisachse), Obergrenze %d gehalten (jetzt %d)" % [spawn_axis, B.PAX_MAX, pax.count()])
	ok(board_seen, "Wartende gehen zur Tür")
	var n_left := 0
	while trn.state == "dwell" and n_left < 2400:
		await physics_frame
		n_left += 1
	ok(int(pax.stats["boarded"]) > int(before["boarded"]), "Wartende steigen ein und sind weg (eingestiegen %d, zu spät %d)" % [int(pax.stats["boarded"]) - int(before["boarded"]), int(pax.stats["late"]) - int(before["late"])])
	var moved := 0
	var gone := 0
	for wait_i in 600:
		await physics_frame
		if wait_i % 30 != 29:
			continue
		moved = 0
		gone = 0
		for pd in start_pos:
			if not is_instance_valid(pd):
				gone += 1
			elif (pd as Node3D).global_position.distance_to(start_pos[pd]) > 8.0:
				moved += 1
		if moved + gone >= maxi(1, start_pos.size() - 1):
			break
	ok(moved + gone >= maxi(1, start_pos.size() - 1), "Aussteigende gehen weg (%d weit gegangen, %d schon verschwunden, von %d)" % [moved, gone, start_pos.size()])
	# Zu spät: gerade am Gehen, schließen die Türen
	sys.clear_trains()
	await frames(120)
	# Wer schon vor der Tür steht, ist im selben Bild eingestiegen und kann nicht zu spät kommen: dann mit den nächsten Wartenden und
	# dem nächsten Zug noch einmal, bis jemand wirklich gehen muss.
	var standing := func() -> int:
		return pax.recs.filter(func(r: Dictionary) -> bool: return int(r["track"]) == track_with and String(r["mode"]) == "wait").size()
	var late_before := 0
	var trn2 = null
	for attempt in 4:
		var refill := 0
		while standing.call() < 1 and refill < 2700:
			await physics_frame
			refill += 1
		ok(standing.call() >= 1, "nach der Abfahrt stellen sich neue Wartende hin (nach %.1f s)" % (refill / 60.0))
		late_before = int(pax.stats["late"])
		var boarded_before := int(pax.stats["boarded"])
		trn2 = sys.sim.spawn_at_stop(track_with, 0.5)
		sys._add_view(trn2)
		var wait_n := 0
		while pax.count_mode("board") == 0 and int(pax.stats["boarded"]) == boarded_before and wait_n < 600:
			await physics_frame
			wait_n += 1
		if pax.count_mode("board") > 0 or int(pax.stats["boarded"]) == boarded_before:
			break                                # jemand geht zur Tür, oder es ging niemand (Fehler unten)
		sys.clear_trains()
		await frames(120)
	if pax.count_mode("board") > 0:
		trn2.dwell_t = trn2.dwell - 2.0
		await frames(10)
		ok(int(pax.stats["late"]) > late_before and pax.count_mode("board") == 0, "wer zu spät kommt, steigt nicht mehr ein und wartet weiter")
	else:
		ok(false, "niemand ging zur Tür (kein Einstieg zum Prüfen des Zuspätkommens)")
	await frames(60)
	sys.clear_trains()
	# Gefallene und freigegebene Figuren
	var victim = null
	for rec in pax.recs:
		if String(rec["mode"]) == "wait":
			victim = rec["ped"]
			break
	if victim != null:
		victim.hit(Vector3(1, 0, 0))
		await frames(20)
		ok(pax.count_mode("down") >= 1, "ein umgeworfener Wartender verlässt den Ablauf (down)")
	else:
		ok(false, "es gab niemanden zum Umwerfen")
	var gone_ped = null
	for rec in pax.recs:
		if String(rec["mode"]) in ["wait", "stray", "back"] and rec["ped"] != victim:
			gone_ped = rec["ped"]
			break
	if gone_ped != null:
		var c0: int = pax.count()
		(gone_ped as Node).free()
		await frames(5)
		ok(pax.count() == c0 - 1, "eine freigegebene Figur wird ohne Fehler aus der Liste genommen")
	else:
		ok(false, "es gab keine Figur zum Freigeben")
	# Nach Schüssen: wer wartet, rennt
	await frames(60)
	var fled_before := int(pax.stats["fled"])
	var wp: Vector3 = Vector3.ZERO
	for rec in pax.recs:
		if String(rec["mode"]) == "wait":
			wp = ((rec["ped"] as Node3D).global_position)
			break
	EV.send("weapon_fired", {"pos": wp + Vector3(4, 1.2, 0), "dir": Vector3(-1, 0, 0), "weapon": "pistol", "by": "player"})
	await frames(30)
	ok(int(pax.stats["fled"]) > fled_before, "nach einem Schuss laufen die Wartenden weg (%d)" % (int(pax.stats["fled"]) - fled_before))
	ok(pax.count_mode("flee") >= 1, "Fliehende stehen im Ablauf als flee")
	# bis die Fliehenden aus dem Ablauf sind (mindestens 300, höchstens 2400 Bilder)
	for flee_i in 2400:
		await physics_frame
		if flee_i >= 300 and pax.count_mode("flee") == 0:
			break
	var live := true
	for rec in pax.recs:
		live = live and is_instance_valid(rec["ped"])
	ok(live and pax.count() <= B.PAX_MAX, "nach Flucht und Freigeben bleibt die Liste sauber (%d Figuren, Obergrenze %d, höchstens %d)" % [pax.count(), B.PAX_MAX, max_count])
	ok(max_count <= B.PAX_MAX, "die Obergrenze wurde nie überschritten (höchstens %d)" % max_count)
	print("  Zahlen: ", pax.stats)

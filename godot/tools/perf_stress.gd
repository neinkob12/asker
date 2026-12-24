extends SceneTree
## Belastungsprobe (Leistung, Rückmeldung vom 20.12.2026: „15 FPS, wenn viel los ist“): stellt die Lagen nach, in denen das Spiel
## einbricht, und misst je Lage die Zeit eines Bildes, aufgeteilt in Skripte (`_process`), Physikschritt und Rest.
##   godot --headless --path godot --fixed-fps 60 --script tools/perf_stress.gd -- [--frames=240] [--lagen=ruhig,menge,schuesse,crash,stau]
## `--fixed-fps 60` macht jedes Bild zu genau einem Physikschritt: Dann ist die Bilddauer die reine Rechenzeit (ohne Grafikkarte).
## `--grafik=hoch|mittel|niedrig` wählt die Grafikstufe, `--probe=0` das alte Bild (docs/grafik.md).
## Lagen:
##   ruhig     Spieler steht am Platz, normales Leben
##   menge     40 Passanten stehen dicht um den Spieler (Ausweichen, Blicke, Animationen)
##   schuesse  danach 25 von ihnen tot oder angeschossen (Ragdolls, Blut, Flucht der anderen)
##   crash     ein Auto fährt mit 70 km/h in die Menge und gegen eine Wand
##   feuer     drei Autos am Platz brennen, explodieren und zerfallen (15 s, Auftrag 66)
##   stau      alle Fahrzeuge in 60 m stehen (Verkehr hält an)
##   stern1 … stern5   Fahndungsstufe: Streifen, Wagen, Sperren, Verstärkung treffen ein (Auftrag 56; `--polizei_frames=1500`)
##   rettung   ein Verletzter: Rettungswagen kommt, Sanitäter steigen aus
##   regen     Gewitter am Platz (Bild: `--bild`), dazu `trocken` zum Vergleich an derselben Stelle
##   nacht     23 Uhr am Platz, `tag` wieder 13 Uhr (danach gilt `--stunde`)
##   fahrt     Betrachter mit 90 km/h quer durch die alte Karte (gleicher Weg in jedem Stand), `fahrtgross` durch die ganze neue
##   strasse   mit 100 km/h auf echten Straßen (Auftrag 67)
##   bummel, vorbei  zu Fuß bzw. im Auto an den Läden am Platz entlang (Räume im Haus entstehen, Auftrag 62)
##   laden     zwölf Läden betreten und verlassen (Größtwert = Bild, in dem der Raum entsteht)
##   severin   an der Severinstraße unter Leuten; `regennacht` Regen bei Nacht am Platz
##   wohnung, hof   in der eigenen Wohnung und im Hof (Auftrag 67)
##   schlaegerei    acht Leute prügeln sich mit dem Spieler
##   stand     einen Spielstand laden (`--stand=boss`): Größtwert = längstes Bild
##   dauer     Dauerlauf: `--minuten=15` Spielminuten quer durch die Karte, jede Minute Speicher, Knoten, Objekte
##   rhein     am Rheinufer stehen (nur große Karte)
## Ausgabe: Tabelle mit Mittel, 95-, 99-%-Wert und Größtwert der Bilddauer in ms, dazu Physik-Paare, aktive Körper und Figuren.
## Unter Linux zählt die Bilddauer als Rechenzeit des Hauptfadens (`/proc/self/schedstat`), nicht als Uhrzeit: andere Programme auf
## demselben Rechner verfälschen die Zahlen dann nicht (`--uhr` misst wieder die Uhrzeit; mit `--bild` gilt immer die Uhrzeit).
## `--ausreisser=8` nennt je Lage die längsten Bilder und was in ihnen neu entstanden ist (Knoten, Figuren, Wagen, Beamte).

var main: Node
var opts := {}
var _cpu_clock := false
var _star := 0                            # laufende Lage „sternN“
var _gpu_sum := 0.0
var _path: Array = []                     # Lage „fahrt“: Wegpunkte des Betrachters
var _path_i := 0
var ride_step := 25.0 / 60.0            # 90 km/h bei 60 Bildern je Sekunde
var _pm                                   # PersonModel (erst zur Laufzeit geladen)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://perf_stress_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": String(opts.get("systems", "all")), "new": "1", "hour": String(opts.get("stunde", "18.7"))}
	for k in ["stream", "akteure", "feel", "grafik", "probe"]:
		if opts.has(k):
			main.args[k] = String(opts[k])
	root.add_child(main)
	var guard := 0
	var t_load := _all_cpu_ms()
	var w_load := Time.get_ticks_msec()
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	print("Laden: %.0f ms Uhr, %.0f ms Rechenzeit, %d Knoten, %.0f MB" % [Time.get_ticks_msec() - w_load, _all_cpu_ms() - t_load,
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	main.day_night.running = false
	for i in 120:
		await process_frame
	_cpu_clock = FileAccess.file_exists("/proc/self/schedstat") and not opts.has("uhr") and not opts.has("bild")
	var frames := int(opts.get("frames", "240"))
	var wanted := String(opts.get("lagen", "ruhig,menge,schuesse,crash,stau")).split(",")
	if opts.has("bild"):
		# Mit Bild (xvfb und Vulkan, auch Lavapipe): Kamera des Spielers misst Draw Calls, Dreiecke und die CPU-Zeit des Renderers
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("%-10s %7s %7s %7s %7s %7s %7s %6s %6s %6s %6s" % ["Lage", "mittel", "p95", "p99", "max", "skript", "physik", "paare", "aktiv", "fig", "ragd"])
	var crowd: Array = []
	for lage in wanted:
		match lage:
			"ruhig":
				pass
			"menge":
				crowd = _gather_crowd(40)
			"schuesse":
				if crowd.is_empty():
					crowd = _gather_crowd(40)
				_shoot(crowd, 25)
			"crash":
				_crash()
			"stau":
				_jam()
			"feuer":
				await _fires()
				await _measure(lage, 900)
				continue
			"stern1", "stern2", "stern3", "stern4", "stern5":
				await _calm_police()
				_star = int(lage.right(1))
				await _measure(lage, int(opts.get("polizei_frames", "1500")))
				_star = 0
				_police_facts()
				continue
			"rettung":
				await _calm_police()
				_injure()
				await _measure(lage, int(opts.get("polizei_frames", "1500")))
				continue
			"regen", "trocken":
				await _weather("storm" if lage == "regen" else "clear")
			"nacht", "tag":
				_hour(23.0 if lage == "nacht" else 13.0)
				await _measure(lage, frames)
				_hour(float(opts.get("stunde", "18.7")))
				continue
			"fahrt":
				await _ride(lage, [Vector3(-4, 0, 31), Vector3(-45, 0, -150), Vector3(-100, 0, 65), Vector3(35, 0, 200), Vector3(150, 0, -20), Vector3(-4, 0, 31)])
				continue
			"fahrtgross":
				await _ride(lage, [Vector3(-4, 0, 31), Vector3(-453, 0, -262), Vector3(-473, 0, 210), Vector3(35, 0, 270), Vector3(521, 0, -205), Vector3(-4, 0, 31)])
				continue
			"strasse":                          # mit 100 km/h auf echten Straßen durch die Karte (`fahrt` schneidet durch Häuser, dabei greift das Sicherheitsnetz)
				var was0 := ride_step
				ride_step = 100.0 / 3.6 / 60.0
				var net = load("res://scripts/ui/map_net.gd").shared()
				var road: Array = []
				var stops := [Vector2(-453, -262), Vector2(521, -205), Vector2(35, 270), Vector2(-473, 210)]
				for k in stops.size() - 1:
					for q: Vector2 in net.route(stops[k], stops[k + 1], true):
						road.append(Vector3(q.x, 0, q.y))
				_player().global_position = road[0]
				for i in 90:
					await process_frame
				await _ride(lage, road)
				ride_step = was0
				continue
			"bummel", "vorbei":              # an den Läden rund um den Platz entlang: zu Fuß (5 m/s), im Auto (15 m/s)
				var was := ride_step
				ride_step = (5.0 if lage == "bummel" else 15.0) / 60.0
				await _ride(lage, [Vector3(1, 0, -15), Vector3(5, 0, 10), Vector3(10, 0, 40), Vector3(13, 0, 55), Vector3(-22, 0, 58), Vector3(-28, 0, 25), Vector3(-29, 0, -50)])
				ride_step = was
				continue
			"laden":
				await _shops(lage)
				continue
			"rhein":
				_player().global_position = Vector3(535.0, 1.0, -190.0)
				for i in 120:
					await process_frame
				await _measure(lage, frames)
				_player().global_position = main.spawn_point
				for i in 60:
					await process_frame
				continue
			"severin":
				_player().global_position = Vector3(-8, 1.0, -30)
				_gather_crowd(25)
			"regennacht":
				await _weather("storm")
				_hour(23.0)
			"wohnung", "hof":
				var hb = load("res://scripts/home/home_balance.gd")
				var home: Node = main.systems.get("home")
				_player().global_position = home.to_global((hb.FLAT as Transform3D) * Vector3(0, 0.3, 0)) if home is Node3D else _player().global_position
				if lage == "hof" or not home is Node3D:
					main.systems["cheats"].collect()
					for e in main.systems["cheats"].entries:
						if String(e["label"]).to_lower().contains("wohnung" if lage == "wohnung" else "hof"):
							print("           ", e["label"], ": ", (e["run"] as Callable).call())
							break
				for i in 120:
					await process_frame
			"schlaegerei":
				for p in _gather_crowd(8):
					if p.has_method("take_hit"):
						p.take_hit((p.global_position - _player().global_position).normalized(), 5.0, _player().global_position)
						if p.has_method("start_fight"):
							p.start_fight()
			"stand":
				main.systems["saves"].load_path("res://data/saves/%s.json" % String(opts.get("stand", "boss")))
			"dauer":
				await _endurance(float(opts.get("minuten", "15")))
				continue
			"beule":
				_dent_cost()
				continue
			"bau":
				_build_cost()
				continue
		await _measure(lage, frames)
		if opts.has("bestand"):
			inventory()
	quit(0)


## Zeit in Mikrosekunden: Rechenzeit des Hauptfadens, wo es sie gibt, sonst die Uhr. Das kurze Schlafen bringt den Kern dazu, den
## Zähler nachzuführen (er zählt sonst nur in Schritten von einigen ms).
func _now_us() -> int:
	if _cpu_clock:
		OS.delay_usec(1)
		var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ)
		if f != null:
			return int(f.get_line().get_slice(" ", 0).to_int() / 1000.0)
	return Time.get_ticks_usec()


## Rechenzeit des ganzen Programms in ms (alle Fäden, mit Lavapipe also auch das Zeichnen): unabhängig davon, was sonst läuft.
func _all_cpu_ms() -> float:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return 0.0
	var p := f.get_line().get_slice(") ", 1).split(" ")
	return (p[11].to_float() + p[12].to_float()) * 10.0


func _hour(h: float) -> void:
	main.day_night.hour = h
	main.day_night.target_hour = h
	main.day_night.apply()


## Fährt den Betrachter mit 25 m/s die Punkte ab (ohne Physik des Spielers): misst das Nachladen der Zellen, Figuren und Fahrzeuge.
func _ride(lage: String, path: Array) -> void:
	var pl := _player()
	pl.set_physics_process(false)
	var total := 0.0
	for i in path.size() - 1:
		total += (path[i] as Vector3).distance_to(path[i + 1])
	_path = path
	_path_i = 0
	await _measure(lage, int(total / ride_step))
	_path = []
	pl.global_position = main.spawn_point
	pl.set_physics_process(true)
	for i in 60:
		await process_frame


## Dauerlauf: im Kreis durch die Karte, dazwischen kurz stehen; wachsen Speicher oder Knoten von Runde zu Runde, bleibt etwas liegen.
func _endurance(minutes: float) -> void:
	var pl := _player()
	pl.set_physics_process(false)
	root.get_node("GameState").set("invulnerable", true)
	_path = [Vector3(-4, 0, 31), Vector3(-453, 0, -262), Vector3(-473, 0, 210), Vector3(35, 0, 270), Vector3(521, 0, -205), Vector3(-4, 0, 31)]
	_path_i = 0
	print("Minute   MB  Knoten  Objekte  Ressourcen  verwaist  längstes Bild")
	var worst := 0.0
	var tp := _now_us()
	for i in int(minutes * 3600.0) + 1:
		await process_frame
		worst = maxf(worst, (_now_us() - tp) / 1000.0)
		tp = _now_us()
		_tick_ride()
		if _path_i >= _path.size() - 1:
			_path_i = 0
		if i % 3600 == 0:
			print("%6d %5.0f %7d %8d %8d %8d %8.1f" % [int(i / 3600.0), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
					int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), worst])
			worst = 0.0
	_path = []
	pl.set_physics_process(true)


func _tick_ride() -> void:
	if _path_i >= _path.size() - 1:
		return
	var pl := _player()
	var to: Vector3 = _path[_path_i + 1]
	to.y = 1.0
	var from := pl.global_position
	from.y = 1.0
	var d := from.distance_to(to)
	if d <= ride_step:
		pl.global_position = to
		_path_i += 1
		return
	pl.global_position = from + (to - from) * (ride_step / d)
	pl.rotation.y = atan2(-(to.x - from.x), -(to.z - from.z))


func _shops(lage: String) -> void:
	var sys: Node = main.systems.get("shops")
	var seen := {}
	var list: Array = []
	for p in sys.call("all_shops"):
		var k := String(p.data.get("kind", ""))
		if not seen.has(k):
			seen[k] = true
			list.append(p)
	var worst: Array = []
	var back := _player().global_position
	for p in list:
		var t0 := _now_us()
		sys.call("_build_room", p)
		var ms := (_now_us() - t0) / 1000.0
		await process_frame
		sys.call("_free_room", p)
		await process_frame
		worst.append([ms, String(p.data.get("kind", ""))])
	_player().global_position = back
	worst.sort_custom(func(a, b): return a[0] > b[0])
	var sum := 0.0
	for w in worst:
		sum += w[0]
	print("%-10s %7.1f %7s %7s %7.1f   (Raum in einem Stück bauen, %d Arten) %s" % [lage, sum / worst.size(), "-", "-", worst[0][0], worst.size(),
			", ".join(worst.slice(0, 5).map(func(w): return "%s %.0f" % [w[1], w[0]]))])


func _player() -> Node3D:
	return main.player as Node3D


func _peds() -> Array:
	var out: Array = []
	for n in get_nodes_in_group("pedestrians"):
		if is_instance_valid(n) and n.has_method("take_shot"):
			out.append(n)
	return out


## Holt `n` Passanten in einen Ring um den Spieler (wacht dafür den Pool auf).
func _gather_crowd(n: int) -> Array:
	var mgr: Node = main.peds
	if mgr != null and mgr.has_method("wake_all"):
		mgr.call("wake_all")
	var pl := _player()
	var peds := _peds().filter(func(p): return p.role == "civil")
	peds.sort_custom(func(a, b): return a.global_position.distance_to(pl.global_position) < b.global_position.distance_to(pl.global_position))
	var got: Array = peds.slice(0, n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var map: RID = pl.get_world_3d().navigation_map
	for i in got.size():
		var p: Node3D = got[i]
		var a := rng.randf() * TAU
		var r := rng.randf_range(2.5, 9.0)
		var want := pl.global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
		p.global_position = NavigationServer3D.map_get_closest_point(map, want) + Vector3(0, 0.05, 0)
		p.velocity = Vector3.ZERO
	return got


func _shoot(crowd: Array, n: int) -> void:
	var pl := _player()
	var i := 0
	for p in crowd:
		if i >= n or not is_instance_valid(p):
			break
		var dir: Vector3 = (p.global_position - pl.global_position).normalized()
		var hit_pos: Vector3 = p.global_position + Vector3(0, 1.3 if i % 2 == 0 else 0.6, 0)
		p.take_shot(dir, 200.0 if i % 3 != 2 else 30.0, pl.global_position, hit_pos)
		i += 1


func _crash() -> void:
	var pl := _player()
	var best: Node3D = null
	var bd := INF
	for v in get_nodes_in_group("traffic_vehicles"):
		var d: float = (v as Node3D).global_position.distance_to(pl.global_position)
		if d < bd:
			bd = d
			best = v
	if best == null:
		print("(kein Fahrzeug für den Crash gefunden)")
		return
	var from := pl.global_position + Vector3(-25.0, 0.6, 0.0)
	best.global_position = from
	best.look_at(pl.global_position + Vector3(0, 0.6, 0), Vector3.UP)
	if best is RigidBody3D:
		(best as RigidBody3D).linear_velocity = -best.global_transform.basis.z * 19.0
	elif best.has_method("set") and "velocity" in best:
		best.set("velocity", -best.global_transform.basis.z * 19.0)


func _fires() -> void:
	var at := _player().global_position
	var mine: Array = []
	for i in 3:
		var v = load("res://scripts/vehicle.gd").new()
		v.setup(["limousine", "suv", "klein"][i], Color(0.2, 0.3, 0.5))
		main.get("vehicles").add_child(v)
		v.global_position = at + Vector3(9.0 + i * 5.0, 0.6, -8.0 + i * 7.0)
		mine.append(v)
	for i in 30:
		await physics_frame
	for v in mine:
		v.ignite(true)


func _jam() -> void:
	var pl := _player()
	for v in get_nodes_in_group("traffic_vehicles"):
		if (v as Node3D).global_position.distance_to(pl.global_position) < 60.0 and "speed" in v:
			v.set("speed", 0.0)


## Fahndung aus, alle Einheiten weg, der Spieler unverwundbar und nicht festzunehmen (sonst endet die Lage nach Sekunden).
func _calm_police() -> void:
	var w: Node = main.systems.get("wanted")
	w.call("clear", "probe")
	w.call("_reset")
	main.patrol.reset()
	for i in 240:
		await process_frame


func _tick_police(i: int) -> void:
	if _star <= 0:
		return
	var w: Node = main.systems.get("wanted")
	main.patrol.arrest_pending = true            # keine Festnahme: die Lage soll laufen
	if "health" in root.get_node("GameState"):
		root.get_node("GameState").set("health", 100.0)
	if i % 60 == 0:
		w.call("set_level", _star)


func _injure() -> void:
	var w: Node = main.systems.get("wanted")
	var ped = w.call("spawn_injured_near", _player().global_position)
	if ped != null:
		w.call("report_injured", ped, 0.0)


func _police_facts() -> void:
	var w: Node = main.systems.get("wanted")
	print("           Wagen %d, angekommen %d, Sperren %d, Beamte ausgestiegen %d, Beamte jetzt %d" % [w.stats["cars_sent"], w.stats["cars_arrived"],
			w.stats["blocks"], w.stats["officers_out"], main.patrol.all_cops().size()])


func _weather(state: String) -> void:
	var life: Node = main.systems.get("life")
	life.model.force(state)
	life.model.step(1, 18.7, 0.001)
	life.model.snap()
	life.model.wet = 1.0 if state == "storm" else 0.0
	life.model.puddle = life.model.wet
	for i in 90:
		await process_frame


## Was seit dem letzten Bild entstanden ist (für die Liste der Ausreißer).
func _marks() -> Dictionary:
	var w: Node = main.systems.get("wanted")
	var out := {"Knoten": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "Figuren": int(_pm.created_total), "Sprung": int(StreamCells.stats.get("flushes", 0))}
	if w != null:
		out["Wagen"] = int(w.stats["cars_sent"]) + int(w.stats["blocks"]) + int(w.stats["ems_sent"])
		out["an"] = int(w.stats["cars_arrived"])
		out["Beamte"] = int(w.stats["officers_out"])
	return out


func _measure(lage: String, frames: int) -> void:
	if _pm == null:
		_pm = load("res://scripts/person_model.gd")
	var times: Array = []
	var notes: Array = []
	var last := _marks()
	var fresh: Array = []                     # Körper, die in diesem Bild entstanden sind (für `--ausreisser`)
	var on_added := func(n: Node) -> void:
		if n is CharacterBody3D:
			fresh.append(n)
	if opts.has("ausreisser"):
		node_added.connect(on_added)
	var scr := 0.0
	var phy := 0.0
	var pairs := 0
	var active := 0
	_gpu_sum = 0.0
	var all0 := _all_cpu_ms()
	var tp := _now_us()
	for i in frames:
		await process_frame
		if opts.has("bild"):
			_gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		var tn := _now_us()
		times.append(float(tn - tp) / 1000.0)
		if opts.has("ausreisser"):
			var now := _marks()
			var txt := ""
			for k in now:
				if int(now[k]) != int(last[k]):
					txt += " %s %+d" % [k, int(now[k]) - int(last[k])]
			for n in fresh:
				if is_instance_valid(n):
					txt += " " + String(n.name)
			fresh.clear()
			last = now
			notes.append([times[-1], i, txt])
		_tick_police(i)
		if not _path.is_empty():
			_tick_ride()
		tp = _now_us()
		scr += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phy += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		pairs = maxi(pairs, int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)))
		active = maxi(active, int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))
	var all1 := _all_cpu_ms()
	var sorted := times.duplicate()
	sorted.sort()
	var mean := 0.0
	for t in times:
		mean += float(t)
	mean /= maxf(times.size(), 1)
	var ragd := 0
	for p in _peds():
		if int(p.state) == int(load("res://scripts/pedestrian.gd").State.RAGDOLL):
			ragd += 1
	print("%-10s %7.1f %7.1f %7.1f %7.1f %7.1f %7.1f %6d %6d %6d %6d" % [lage, mean, float(sorted[int(sorted.size() * 0.95)]), float(sorted[int(sorted.size() * 0.99)]),
			float(sorted[-1]), scr / frames, phy / frames, pairs, active, _peds().size(), ragd])
	if node_added.is_connected(on_added):
		node_added.disconnect(on_added)
	if opts.has("ausreisser"):
		notes.sort_custom(func(a, b): return a[0] > b[0])
		for e in notes.slice(0, maxi(int(opts["ausreisser"]), 1)):
			print("           Bild %4d: %6.1f ms %s" % [e[1], e[0], e[2]])
	if opts.has("bild"):
		var vp := root.get_viewport_rid()
		print("           Bild: %d Draw Calls (davon Schatten %d), %.2f Mio Dreiecke, %d Objekte, Renderer-CPU %.1f ms, Aufbau %.1f ms" % [
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1.0e6,
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
			RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.get_frame_setup_time_cpu()])
		print("           GPU-Zeit (Lavapipe: Software) Mittel %.1f ms, Rechenzeit aller Fäden %.1f ms je Bild" % [_gpu_sum / maxf(frames, 1),
				(all1 - all0) / maxf(frames, 1)])


## Bestand der Physik: Körper nach Klasse und Besitzer, wie viele wach sind.
func inventory() -> void:
	var by := {}
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is PhysicsBody3D:
			var key := n.get_class()
			if n is RigidBody3D:
				key += "/" + ("schläft" if (n as RigidBody3D).sleeping else ("eingefroren" if (n as RigidBody3D).freeze else "wach"))
			if n is PhysicalBone3D:
				var sim := n.get_parent()
				key += "/" + ("aktiv" if sim is PhysicalBoneSimulator3D and (sim as PhysicalBoneSimulator3D).is_simulating_physics() else "ruhend")
			var own := n.get_parent()
			var owner_name := ""
			for k in 4:
				if own == null:
					break
				if own.get_script() != null:
					owner_name = String(own.get_script().resource_path).get_file()
					break
				own = own.get_parent()
			key += " @" + owner_name
			by[key] = int(by.get(key, 0)) + 1
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a] > by[b])
	for k in keys.slice(0, 25):
		print("   %5d  %s" % [by[k], k])


## Was kostet eine Beule am eigenen Auto (Spitze in einem Bild)?
func _dent_cost() -> void:
	for model in ["kombi", "suv", "van"]:
		main.spawn_vehicle(model, Color(0.6, 0.1, 0.1), Transform3D(Basis(), _player().global_position + Vector3(4, 0, 4)))
	for v in get_nodes_in_group("vehicles"):
		if not v.has_method("apply_damage"):
			continue
		var verts := 0
		var cd = v.get("car_damage")
		if cd != null:
			for sf in cd.get("_surfaces"):
				verts += (sf["cur"] as PackedVector3Array).size()
		var t0 := Time.get_ticks_usec()
		v.apply_damage(30.0, Vector3(0.4, 0.5, -1.8))
		var t1 := Time.get_ticks_usec()
		v.apply_damage(60.0, Vector3(-0.6, 0.5, 1.9))
		var t2 := Time.get_ticks_usec()
		print("Beule an %s (%d Eckpunkte): %.1f ms, zweite %.1f ms" % [v.get("model_name"), verts, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0])


## Was kostet eine neue Figur (Passant aus dem Pool, Beamter, Sanitäter)?
func _build_cost() -> void:
	var mgr: Node = main.peds
	var times: Array = []
	for i in 12:
		var r := {"i": 9000 + i, "seed": 777000 + i * 13, "pos": _player().global_position + Vector3(3 + i, 0, 3), "yaw": 0.0, "name": "Probe%d" % i}
		var t0 := Time.get_ticks_usec()
		mgr.spawn_record(r)
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
	print("Neue Figur bauen (ms je Figur): ", times)

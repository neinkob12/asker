extends Node3D
## Stadtbahn (Auftrag 54, Teil Bahn): Züge fahren nach Takt auf beiden Gleisen der Haltestelle, halten am Bahnsteig, bremsen vor
## allem, was im Gleis steht, und die Abfahrtstafel zeigt die echten Wartezeiten. Beschreibung: docs/bahn.md.
##
## Aufbau: `tram_sim.gd` rechnet (feste Schritte, ohne Szenenbaum), `tram_view.gd` zeichnet einen Zug, `tram_track.gd` kennt die
## Gleislinie (Daten aus data/tram.json, tools/build_tram.py), `tram_balance.gd` hat alle Stellwerte. Dieses System verbindet sie
## mit dem Spiel: Hindernis-Abfragen in der Physik, Tafel, Ereignisse, Dienste für andere Systeme.
##
## Dienste: `blocked_in(point, radius, horizon)` und `tracks()` (siehe unten). Ereignisse: `tram_arrived`, `tram_departed`
## (`track`, `pos`). `passengers_count()`: Fahrgäste am Bahnsteig. Gruppe `trams` (jeder Zug, `speed`). Startargumente: `--tram=0` (aus), `--tram_now=1` (ein Zug steht sofort
## am Bahnsteig von Gleis 0), `--tram_at=gleis,s[,tempo]` (nur ein Zug an dieser Stelle, für Bilder), `--passengers=0` (keine Fahrgäste).

const B = preload("res://scripts/life/tram/tram_balance.gd")
const Sim = preload("res://scripts/life/tram/tram_sim.gd")
const Track = preload("res://scripts/life/tram/tram_track.gd")
const View = preload("res://scripts/life/tram/tram_view.gd")
const Passengers = preload("res://scripts/life/tram/tram_passengers.gd")
const Boards = preload("res://scripts/life/tram/tram_boards.gd")
const Signs = preload("res://scripts/life/tram/tram_signs.gd")
const TB = preload("res://scripts/life/transit/transit_balance.gd")
const Models = preload("res://scripts/life/transit/transit_models.gd")

var game: Node
var enabled := false
var scan_enabled := true                # Hindernis-Abfragen (Prüfskripte schalten sie für Zeitraffer aus)
var sim
var rails: Array = []                   # Gleise (tram_track.gd)
var views := {}                         # Zug-Kennung -> View
var sign_view: Node3D                   # rote Stationsschilder (tram_signs.gd)
var boards: Array = []                  # Tafeln je Bahnsteig: {node, faces, track, stop, …} (tram_boards.gd)
var board_view
var stats := {"steps": 0, "cost_us": 0, "cost_max_us": 0, "scans": 0, "scan_cost_us": 0, "pushes": 0, "bells": 0}
var _scan_t := {}                       # Zug-Kennung -> Sekunden seit der letzten Abfrage
var _obs := {}                          # Zug-Kennung -> {"s": Strecke, "until": Zeit}
var _bell_t := {}                       # Zug-Kennung -> Zeit der letzten Klingel
var _pred := {}                         # Zug-Kennung -> {"t": Zeit, "s": PackedFloat32Array, "eta": float, "leave": float}
var _pred_t := 0.0
var _beat := 0                          # Physikschritte und Bilder, für das seltenere Setzen ferner Züge (`TramView.stride`)
var _frame := 0
var _cam_pos := Vector3.ZERO
var _pred_i := 0                        # welcher Zug als Nächster dran ist
var _board_t := 0.0
var _night_t := 99.0
var _exclude: Array[RID] = []
var _query: PhysicsShapeQueryParameters3D
var _box: BoxShape3D
var _refine_boxes: Array = []           # Kästen halber, viertel, achtel … Länge für das Einkreisen
var _push_cd := 0.0
var _rail_y := 0.045
var _half_w := 1.535
var passengers: Node                    # Fahrgäste am Bahnsteig (tram_passengers.gd), null bei --passengers=0
var last_board_rows: Array = [[], []]   # je Gleis: [[Linie, Ziel, Sekunden], ...] (für Prüfskripte)


func setup(g: Node) -> void:
	game = g
	name = "System_tram"
	var args: Dictionary = game.args
	if String(args.get("tram", "1")) == "0":
		set_physics_process(false)
		set_process(false)
		return
	rails = Track.load_all("res://data/tram.json", B.BRAKE * 0.8)
	if rails.is_empty():
		push_warning("Stadtbahn: data/tram.json fehlt oder ist leer, die Bahn fährt nicht (tools/build_tram.py)")
		set_physics_process(false)
		set_process(false)
		return
	var f := FileAccess.open("res://data/tram.json", FileAccess.READ)
	var meta: Dictionary = JSON.parse_string(f.get_as_text())
	_rail_y = float(meta.get("rail_y", 0.045))
	_half_w = float(meta.get("half_width", 1.535))
	sim = Sim.new()
	sim.setup(rails, float(meta.get("train_length", 58.5)))
	sim.night = _is_night_hour()
	# Fahrplan: das zweite Gleis versetzt um den halben Takt, beide Gleise fahren ab Beginn
	for i in rails.size():
		sim.next_spawn[i] = i * sim.headway() * 0.5
	# So lange trocken laufen, wie ein Zug über die ganze Strecke braucht (rund sechs Minuten): Von Beginn an sind alle Halte bedient
	sim.pre_roll(maxf(130.0, float(sim.nominal_run.max())))
	if String(args.get("tram_now", "0")) == "1":
		for trn in sim.trains.duplicate():
			sim.trains.erase(trn)
		sim.spawn_at_stop(0, 2.0)
		sim.events.clear()
	if args.has("tram_at"):
		# für Bilder: `--tram_at=gleis,s[,tempo]` setzt einen Zug dorthin (nur diesen)
		var parts := String(args["tram_at"]).split(",")
		if parts.size() >= 2:
			for trn in sim.trains.duplicate():
				sim.trains.erase(trn)
			var tr_at = sim._spawn(int(parts[0]), float(parts[1]), float(parts[2]) if parts.size() > 2 else 4.0)
			tr_at.prev_s = tr_at.s
			sim.events.clear()
	for trn in sim.trains:
		_add_view(trn)
	_query = PhysicsShapeQueryParameters3D.new()
	_box = BoxShape3D.new()
	_box.size = B.SCAN_BOX
	_query.shape = _box
	for i in 4:
		var rb := BoxShape3D.new()
		rb.size = Vector3(B.SCAN_BOX.x, B.SCAN_BOX.y, B.SCAN_BOX.z / pow(2.0, i + 1))
		_refine_boxes.append(rb)
	_query.collision_mask = B.SCAN_MASK
	_query.collide_with_areas = false
	_remove_standing_tram()
	_predict_all()
	_build_boards()
	_update_boards()
	enabled = true
	Events.on("tram_crash", _on_crash)
	if String(args.get("passengers", "1")) != "0":
		passengers = Passengers.new()
		passengers.name = "Fahrgaeste"
		add_child(passengers)
		passengers.setup(self)


# ------------------------------------------------------------------------------------------------ Welt

## Die abgestellte Kulisse-Bahn der Welt: nur der Knoten "Stadtbahn" (die drei Wagenteile), nicht die Haltestelle.
func _remove_standing_tram() -> void:
	var node: Node = game.world.get_node_or_null("Stadtbahn")
	if node != null:
		node.get_parent().remove_child(node)
		node.queue_free()


## Die Tafeln an den Bahnsteigen (`tram_boards.gd`), wo die Welt Platz für sie hält.
func _build_boards() -> void:
	board_view = Boards.new()
	board_view.name = "Abfahrtstafeln"
	add_child(board_view)
	var stops: Dictionary = game.world.placement.get("stops", {})
	board_view.setup(stops.get("displays", []), rails)
	boards = board_view.boards
	sign_view = Signs.new()
	sign_view.name = "Stationsschilder"
	add_child(sign_view)
	sign_view.setup(boards, stop_name)
	if not (stops.get("displays", []) as Array).is_empty():
		Boards.build_stair_ramps(self, stops.get("stairs", []), WorldBuilder.CURB, float(stops["displays"][0][4]))


func _is_night_hour() -> bool:
	var h: float = GameState.hour
	return h >= B.NIGHT_FROM_HOUR or h < B.NIGHT_TO_HOUR


func _night_amount() -> float:
	if game != null and game.day_night != null:
		return float(game.day_night.night)
	return 0.0


# ------------------------------------------------------------------------------------------------ Dienste für andere Systeme

## Die Gleise: je Gleis ein PackedVector3Array der Mittellinie in Godot-Koordinaten (Schienenkopf-Höhe, vom Anfang des Auslaufs
## hinter dem Kartenrand bis zum Ende; Fahrtrichtung = Reihenfolge der Punkte).
func tracks() -> Array:
	var out := []
	for t in rails:
		out.append((t.points as PackedVector3Array).duplicate())
	return out


## Steht jemand an `point` so nah am Gleis, dass eine Bahn seinetwegen hielte? (Ob gerade eine kommt, ist egal.)
func in_clearance(point: Vector3) -> bool:
	if not enabled:
		return false
	for r in rails:
		if absf(r.project(point, 6.0).y) < _half_w + B.WAIT_CLEAR:
			return true
	return false


## Steht oder kommt innerhalb von `horizon` Sekunden ein Zug näher als `radius` Meter (vom Zugkörper aus gerechnet) an `point`?
## Aus der Voraussage der Simulation (ohne Hindernisse, billig). Gemessen wird von der Seite des Zuges (halbe Breite 1,55 m) und
## in Fahrtrichtung vor der Spitze bzw. hinter dem Ende.
func blocked_in(point: Vector3, radius: float, horizon: float) -> bool:
	if not enabled or sim == null:
		return false
	for i in rails.size():
		var pr: Vector3 = rails[i].project(point, radius + _half_w + 6.0)
		if absf(pr.y) - _half_w > radius:
			continue
		var s_p: float = pr.x
		for trn in sim.trains:
			if trn.track != i:
				continue
			var tail: float = trn.s - sim.length
			var reach := _reach(trn, horizon)
			if s_p >= tail - radius and s_p <= reach + radius:
				return true
	return false


## Strecke der Zugspitze in `horizon` Sekunden (nach der Voraussage, sonst grob aus dem Tempo).
func _reach(trn, horizon: float) -> float:
	var p = _pred.get(trn.id)
	if p == null:
		return trn.s + trn.v * horizon + 0.5 * B.ACCEL * horizon * horizon
	var arr: PackedFloat32Array = p["s"]
	var dt: float = B.PREDICT_DT
	var elapsed: float = sim.time - float(p["t"])
	var x: float = (horizon + elapsed) / dt
	var n := arr.size() - 1
	if x >= n:
		return maxf(trn.s, arr[n])
	var i := int(x)
	# Der Zug kann sich seit der Voraussage verzögert haben (Hindernis): nie hinter den heutigen Stand zurückrechnen
	return maxf(trn.s, lerpf(arr[i], arr[i + 1], x - i))


## Wie viele Fahrgäste (Wartende, Aus- und Einsteigende, Abgehende) gerade am Bahnsteig unterwegs sind.
func passengers_count() -> int:
	return passengers.count() if passengers != null else 0


# ------------------------------------------------------------------------------------------------ Zeitschritt

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	var t0 := Time.get_ticks_usec()
	_night_t += delta
	if _night_t > 5.0:
		_night_t = 0.0
		sim.night = _is_night_hour()
	_beat += 1
	_scan_all(delta)
	_tick_halted(delta)
	sim.step(delta)
	_handle_events()
	for trn in sim.trains:
		var v = views.get(trn.id)
		if v != null:
			if (_beat + trn.id) % v.stride(_cam_pos) == 0:
				v.sync_bodies()
	_push_player(delta)
	# Reihum statt alle Züge im selben Bild (Auftrag 56, Leistung): jeder wird weiter alle PREDICT_EVERY Sekunden neu gerechnet
	if not sim.trains.is_empty():
		_pred_t += delta * sim.trains.size() / B.PREDICT_EVERY
		while _pred_t >= 1.0:
			_pred_t -= 1.0
			_pred_i = (_pred_i + 1) % sim.trains.size()
			_predict(sim.trains[_pred_i])
	_board_t += delta
	if _board_t >= B.BOARD_EVERY:
		_board_t = 0.0
		_update_boards()
	var dt_us := Time.get_ticks_usec() - t0
	stats["steps"] += 1
	stats["cost_us"] += dt_us
	stats["cost_max_us"] = maxi(int(stats["cost_max_us"]), dt_us)


func _exit_tree() -> void:
	Events.off("tram_crash", _on_crash)


## Treffer (Auftrag 55, System `impact` meldet `tram_crash`): Zug `train` bremst voll und steht `hold` Sekunden.
func _on_crash(d: Dictionary) -> void:
	if not enabled or sim == null:
		return
	var id := int(d.get("train", -1))
	for trn in sim.trains:
		if trn.id == id and not trn.manual:
			trn.crash_until = maxf(trn.crash_until, sim.time + float(d.get("hold", 10.0)))
			trn.crash_brake = float(d.get("brake", 4.0))
			var v = views.get(trn.id)
			if v != null:
				v.ring()
			stats["crashes"] = int(stats.get("crashes", 0)) + 1


func _process(delta: float) -> void:
	if not enabled:
		return
	var frac := Engine.get_physics_interpolation_fraction()
	var cam_pos := Vector3.ZERO
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		cam_pos = cam.global_position
	var night := _night_amount()
	Models.set_night(night)
	_cam_pos = cam_pos
	_frame += 1
	for trn in sim.trains:
		var v = views.get(trn.id)
		if v == null:
			continue
		var n: int = v.stride(cam_pos)
		if (_frame + trn.id) % n == 0:
			v.place(trn.prev_s, trn.s, frac)
			v.update_life(cam_pos, night, delta * n)


func _add_view(trn) -> void:
	var v: Node3D = View.new()
	add_child(v)
	v.build(trn, rails[trn.track], _rail_y, String(game.args.get("passengers", "1")) != "0", sim.night)
	views[trn.id] = v
	trn.node = v
	_watch_people(trn, v)
	_update_signs(trn)
	_rebuild_exclude()


# ------------------------------------------------------------------------------------------------ Schüsse an Bord, Totmann, Ablösung (Auftrag 67)

var _halted := {}                       # Zug-Kennung -> {"t": Sekunden seit der Notbremse, "calm": Sekunden seit dem letzten Treffer}


func _watch_people(trn, v: Node3D) -> void:
	v.wagons[0].driver_struck.connect(func(_i: Dictionary) -> void: emergency_stop(trn))
	for w in v.wagons:
		if w.riders != null:
			w.riders.alarmed.connect(emergency_stop.bind(trn))
			w.riders.struck.connect(func(_i: Dictionary) -> void: emergency_stop(trn))
			w.riders.fled.connect(_ran_out)


## Notbremse: Der Zug bremst voll, bleibt stehen, die Türen gehen auf. Der Fahrgastbetrieb beginnt von selbst wieder (`_tick_halted`).
func emergency_stop(trn) -> void:
	if trn.manual:
		return                                  # der Spieler fährt: da hört niemand auf die Notbremse
	if not trn.halt:
		trn.halt = true
		_halted[trn.id] = {"t": 0.0, "calm": 0.0}
		stats["halts"] = int(stats.get("halts", 0)) + 1
		var v = views.get(trn.id)
		if v != null:
			v.panic()
	trn.want_doors = true
	(_halted[trn.id] as Dictionary)["calm"] = 0.0


## Der Spieler setzt sich ans Steuer (`TransitRide`).
func take_over(trn) -> void:
	_halted.erase(trn.id)
	trn.halt = false
	trn.manual = true
	trn.throttle = 0.0
	trn.hard_brake = false
	_predict(trn)


## Er steht auf oder ist weg: Der Zug bleibt stehen (Totmann), bis die Ablösung kommt.
func hand_back(trn) -> void:
	trn.manual = false
	trn.throttle = 0.0
	trn.hard_brake = false
	trn.halt = true
	_halted[trn.id] = {"t": 0.0, "calm": 0.0}
	_predict(trn)


func _tick_halted(delta: float) -> void:
	for id in _halted.keys():
		var trn: Object = null
		for t in sim.trains:
			if t.id == id:
				trn = t
		if trn == null or not trn.halt:
			_halted.erase(id)
			continue
		var h: Dictionary = _halted[id]
		h["t"] = float(h["t"]) + delta
		h["calm"] = float(h["calm"]) + delta
		var cab = views[id].wagons[0]
		if cab.has_driver():
			if float(h["calm"]) > B.HALT_SCARE:
				_go_on(trn)
			continue
		var seen: bool = game.player_pos().distance_to(cab.to_world(cab.driver_seat(), cab.draw)) < B.RELIEF_NEAR
		if float(h["calm"]) > (B.RELIEF_MAX if seen else B.RELIEF_AFTER):
			cab.new_driver()
			stats["reliefs"] = int(stats.get("reliefs", 0)) + 1
			_go_on(trn)


func _go_on(trn) -> void:
	_halted.erase(trn.id)
	sim.resume(trn)
	_predict(trn)
	_update_signs(trn)


## Ein Fahrgast ist aus dem Wagen gerannt: Draußen läuft er als gewöhnlicher Passant weiter.
func _ran_out(seed_value: int, pos: Vector3) -> void:
	var people: Node = game.get("peds")
	var host: Node = people if people != null else self
	var ped := Pedestrian.new()
	host.add_child(ped)
	ped.setup(seed_value, {}, "civil")
	ped.global_position = pos + Vector3(0, 0.03, 0)
	ped.panic(game.player_pos())
	stats["fled"] = int(stats.get("fled", 0)) + 1
	get_tree().create_timer(40.0).timeout.connect(_forget_runner.bind(ped.get_instance_id()))


## Wer weit genug weg ist, geht nach Hause.
func _forget_runner(id: int) -> void:
	var ped := instance_from_id(id) as Pedestrian
	if ped == null or not is_inside_tree():
		return
	if ped.global_position.distance_to(game.player_pos()) > 45.0:
		ped.queue_free()
	else:
		get_tree().create_timer(15.0).timeout.connect(_forget_runner.bind(id))


## Name eines Halts (erfunden): aus der Gleisdatei, sonst der eine bekannte oder eine Nummer.
func stop_name(track: int, k: int) -> String:
	var r = rails[track]
	if k < 0 or k >= r.stops.size():
		return ""
	var n := String(r.stops[k]["name"])
	if n != "":
		return n
	if k == r.main_stop:
		return B.STOP_NAME
	return B.STOP_NAMES[posmod(k - r.main_stop, B.STOP_NAMES.size())] if track % 2 == 0 else B.STOP_NAMES[posmod(r.main_stop - k, B.STOP_NAMES.size())]


func dest_name(trn) -> String:
	return String(B.LINES[trn.line][1 + trn.track % 2])


## Zielanzeigen außen und die Anzeige im Wagen (nächster Halt, sonst das Ziel).
func _update_signs(trn) -> void:
	var v = views.get(trn.id)
	if v == null:
		return
	var nxt := stop_name(trn.track, trn.next_stop)
	for w in v.wagons:
		w.set_texts(String(B.LINES[trn.line][0]), dest_name(trn), nxt)


func _rebuild_exclude() -> void:
	_exclude.clear()
	for k in views:
		for p in (views[k] as Node).parts:
			_exclude.append(((p as Dictionary)["body"] as CollisionObject3D).get_rid())


func _handle_events() -> void:
	for e in sim.take_events():
		var name_: String = e[0]
		var trn = e[1]
		match name_:
			"spawned":
				_add_view(trn)
				_predict(trn)
			"removed":
				var v = views.get(trn.id)
				if v != null:
					views.erase(trn.id)
					v.release()
					_rebuild_exclude()
				_pred.erase(trn.id)
				_obs.erase(trn.id)
				_scan_t.erase(trn.id)
				_bell_t.erase(trn.id)
				_halted.erase(trn.id)
			"passed":
				_update_signs(trn)
			"arrived":
				Events.send("tram_arrived", {"track": trn.track, "pos": rails[trn.track].pos_at(trn.s), "stop": trn.next_stop})
			"departed":
				Events.send("tram_departed", {"track": trn.track, "pos": rails[trn.track].pos_at(trn.s)})
				var v2 = views.get(trn.id)
				if v2 != null:
					v2.ring()
				_update_signs(trn)


# ------------------------------------------------------------------------------------------------ Hindernisse

func _scan_all(delta: float) -> void:
	if not scan_enabled:
		return
	var space := get_world_3d().direct_space_state
	for trn in sim.trains:
		var id: int = trn.id
		_scan_t[id] = float(_scan_t.get(id, 99.0)) + delta
		if float(_scan_t[id]) < B.SCAN_EVERY:
			continue
		_scan_t[id] = 0.0
		var c0 := Time.get_ticks_usec()
		_scan(trn, space)
		stats["scans"] += 1
		stats["scan_cost_us"] += Time.get_ticks_usec() - c0


## Sucht im Gleis vor dem Zug: Körper auf den Ebenen 2, 4 und 8 und den Spieler (auch auf Rad oder im Auto, siehe `player_pos`).
func _scan(trn, space: PhysicsDirectSpaceState3D) -> void:
	var track = rails[trn.track]
	var horizon: float = clampf(trn.v * trn.v / (2.0 * B.BRAKE * 0.85) + trn.v * 1.4 + B.SCAN_RESERVE, 24.0, 160.0)
	var len_box: float = B.SCAN_BOX.z
	var limit: float = track.length - track.ext + 8.0           # hinter dem Kartenrand gibt es nichts mehr
	var best := INF
	_query.exclude = _exclude
	_query.shape = _box
	_query.collision_mask = 4 if trn.manual else B.SCAN_MASK        # fährt der Spieler, bremst die Sicherung nur vor Fahrzeugen
	var k := 0
	while k * len_box < horizon:
		var s0: float = trn.s + 0.3 + k * len_box
		k += 1
		if s0 > limit:
			break
		if _box_hit(track, s0, len_box, space, _box):
			best = _refine(track, s0, len_box, space)
			break
	# Spieler zu Fuß: auch dort, wo die Körperabfrage ihn nicht trifft (liegt, springt)
	if game != null and not trn.manual and game.player_mode() == "" and not WorldDepth.is_below(game.player_pos()):
		var pp: Vector3 = game.player_pos()
		var pr: Vector3 = track.project(pp, 8.0)
		if absf(pr.y) < B.PLAYER_CORRIDOR and pr.x > trn.s - 1.0 and pr.x < trn.s + horizon and pr.x < best:
			best = maxf(pr.x - 0.5, trn.s + 0.3)
	var id: int = trn.id
	if best < INF:
		_obs[id] = {"s": best, "until": sim.time + B.OBSTACLE_HOLD}
	elif _obs.has(id) and float((_obs[id] as Dictionary)["until"]) < sim.time:
		_obs.erase(id)
	if _obs.has(id):
		trn.obs_s = float((_obs[id] as Dictionary)["s"])
		var gap: float = trn.obs_s - trn.s
		if gap < 70.0 and not trn.manual and (trn.v > 0.5 or trn.blocked) and sim.time - float(_bell_t.get(id, -99.0)) > B.BELL_EVERY:
			_bell_t[id] = sim.time
			var v = views.get(id)
			if v != null:
				v.ring()
				stats["bells"] += 1
				if trn.v < B.BELL_WAY_SPEED:
					# Die Bahn steht vor jemandem: Klingeln heißt „Platz machen“, wie die Hupe (sonst wartet er auf die Bahn und die Bahn auf ihn)
					Events.send("horn", {"pos": track.pos_at(trn.s), "dir": track.dir_at(trn.s), "hl": 0.0, "hw": B.BELL_WAY_HALF, "speed": trn.v,
							"who": "tram", "id": 0})
	else:
		trn.obs_s = INF


## Eine Abfrage etwas (Kasten der Breite SCAN_BOX.x, Höhe SCAN_BOX.y)?
func _box_hit(track, s0: float, span: float, space: PhysicsDirectSpaceState3D, shape: BoxShape3D) -> bool:
	var c: float = s0 + span * 0.5
	var p: Vector3 = track.pos_at(c)
	var d: Vector3 = track.dir_at(c)
	_query.shape = shape
	_query.transform = Transform3D(Basis.looking_at(d, Vector3.UP), Vector3(p.x, _rail_y + 0.3 + B.SCAN_BOX.y * 0.5, p.z))
	return not space.intersect_shape(_query, 1).is_empty()


## Im belegten Abschnitt [s0, s0 + span] den Anfang des Hindernisses auf eine Viertelmeter genau einkreisen (Halbieren).
func _refine(track, s0: float, span: float, space: PhysicsDirectSpaceState3D) -> float:
	var lo := s0
	var hi := s0 + span
	for i in _refine_boxes.size():
		var half: float = (hi - lo) * 0.5
		if _box_hit(track, lo, half, space, _refine_boxes[i]):
			hi = lo + half
		else:
			lo = lo + half
	return lo


## Der Zug trifft den Spieler zu Fuß: weggestoßen und Schaden. (Springt jemand so knapp davor, dass es nicht mehr reicht.)
func _push_player(delta: float) -> void:
	_push_cd = maxf(0.0, _push_cd - delta)
	if not get_tree().get_nodes_in_group("impact_tram_player").is_empty():
		return                                  # das System `impact` behandelt den Spieler im Gleis (Wurf, Schaden nach Tempo)
	if _push_cd > 0.0 or game == null or game.player_mode() != "" or game.player == null:
		return
	var pl: Node3D = game.player
	if GameState.down:
		return
	var pp: Vector3 = pl.global_position
	for trn in sim.trains:
		if trn.v < B.PUSH_SPEED_MIN:
			continue
		var track = rails[trn.track]
		var pr: Vector3 = track.project(pp, 6.0)
		if absf(pr.y) > _half_w + 0.35:
			continue
		# im Bereich der vordersten Meter des Zuges (Spitze bis 2,5 m dahinter)
		if pr.x > trn.s + 0.6 or pr.x < trn.s - 2.5:
			continue
		var side: float = signf(pr.z) if absf(pr.z) > 0.05 else 1.0
		var dir: Vector3 = track.dir_at(pr.x)
		var right := Vector3(-dir.z, 0.0, dir.x)               # rechts der Fahrtrichtung (Godot: -z vorn, +x rechts)
		var lateral: Vector3 = right * side
		pl.global_position = pp + lateral * (_half_w + 0.5 - absf(pr.y)) + Vector3(0, 0.05, 0)
		if "velocity" in pl:
			pl.velocity = lateral * 6.0 + Vector3(0, 3.0, 0) + dir * trn.v * 0.4
		if pl.has_method("take_damage"):
			pl.take_damage(B.PUSH_DAMAGE + B.PUSH_DAMAGE_PER_MS * trn.v, track.pos_at(trn.s))
		_push_cd = B.PUSH_COOLDOWN
		stats["pushes"] += 1
		Events.send("tram_hit", {"target": pl, "speed": trn.v})
		break


# ------------------------------------------------------------------------------------------------ Voraussage und Tafel

func _predict(trn) -> void:
	var entry: Dictionary = _pred.get(trn.id, {"etas": {}})
	entry["s"] = sim.predict_path(trn, int(B.PREDICT_SECONDS / B.PREDICT_DT), B.PREDICT_DT)
	entry["t"] = sim.time
	_pred[trn.id] = entry


func _predict_all() -> void:
	for trn in sim.trains:
		_predict(trn)


## Kommende Halte eines Gleises: [{eta, line, here}] nach Zeit geordnet (eta in Sekunden ab jetzt).
func upcoming(track: int, count: int, stop := -1) -> Array:
	var out := []
	var k_stop: int = stop if stop >= 0 else rails[track].main_stop
	for trn in sim.trains:
		if trn.track != track or trn.next_stop > k_stop:
			continue
		if trn.state == "dwell" and trn.next_stop == k_stop:
			out.append({"eta": 0.0, "line": trn.line, "here": true})
		else:
			var eta: float = sim.quick_eta(trn, k_stop)      # abgelesen, nicht vorausgerechnet (Auftrag 56, Leistung)
			if eta >= 0.0:
				# steht ein Zug wegen eines Hindernisses, kommt er später als gerechnet
				if trn.blocked:
					eta += 8.0
				out.append({"eta": eta, "line": trn.line, "here": false})
	# Züge, die noch nicht eingefahren sind
	var ns: float = sim.next_spawn[track]
	var counter: int = sim._counter[track]
	for k in count:
		var spawn_in: float = maxf(0.0, ns - sim.time) + k * sim.headway()
		out.append({"eta": spawn_in + float(sim.nominal_stops[track][k_stop]), "line": (counter + k + track) % B.LINES.size(), "here": false})
	out.sort_custom(func(a, b): return float(a["eta"]) < float(b["eta"]))
	return out.slice(0, count)


func _board_rows(track: int, stop: int) -> Array:
	var rows := []
	for e in upcoming(track, B.BOARD_ROWS, stop):
		var line_def: Array = B.LINES[int(e["line"])]
		rows.append([line_def[0], line_def[1 + (track % 2)], float(e["eta"])])
	return rows


func _update_boards() -> void:
	for i in rails.size():
		last_board_rows[i] = _board_rows(i, rails[i].main_stop)
	var cam := get_viewport().get_camera_3d()
	board_view.refresh(cam.global_position if cam != null else game.player.global_position, _board_rows, _night_amount(), _clock_text())


func _clock_text() -> String:
	var m := floori(GameState.hour * 60.0)
	return "%s   %02d:%02d Uhr" % [GameState.weekday_text(), floori(m / 60.0) % 24, m % 60]


## Wenden am Kartenrand (Auftrag 56, nur unter der Abblende von `TransitRide`): Der Zug kommt auf dem Gleis zurück, dessen Anfang seinem
## Ende am nächsten liegt (dem Gegengleis). `back`: so weit hinter der Zugspitze steht der Spieler; er landet kurz hinter dem Rand
## auf der Karte. Züge, die dort gerade fahren, verschwinden (es ist dunkel).
func turn_around(trn, back: float) -> bool:
	var old = rails[trn.track]
	var end: Vector3 = old.pos_at(old.length - old.ext)
	var best := -1
	var best_d := INF
	for i in rails.size():
		if i == trn.track and rails.size() > 1:
			continue
		var d: float = (rails[i].pos_at(rails[i].ext) as Vector3).distance_to(end)
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		return false
	var track = rails[best]
	var s_new: float = track.ext + TB.RIDE_TURN_IN + back
	for o in sim.trains.duplicate():
		if o != trn and o.track == best and o.s > s_new - sim.length - 40.0 and o.s - sim.length < s_new + 40.0:
			sim.trains.erase(o)
			sim.events.append(["removed", o])
	trn.track = best
	trn.s = s_new
	trn.prev_s = s_new
	trn.v = minf(B.VMAX * 0.6, track.cap_at(s_new))
	trn.prev_v = trn.v
	trn.a = 0.0
	trn.state = "run"
	trn.doors = 0.0
	trn.obs_s = INF
	trn.emergency = false
	trn.stops_n = track.stops.size()
	trn.next_stop = track.next_stop_after(s_new + 6.0)
	_obs.erase(trn.id)
	_pred.erase(trn.id)
	_predict(trn)
	if passengers != null:
		passengers.forget(trn.id)
	var v = views.get(trn.id)
	if v == null:
		return false
	v.resnap(track)
	_update_signs(trn)
	_handle_events()
	return true


# ------------------------------------------------------------------------------------------------ Hilfen für Prüfskripte und Bilder

## Nimmt alle Züge weg (Prüfung, Bild). Der Fahrplan fährt weiter, wenn `sim.spawn_enabled` an bleibt.
func clear_trains() -> void:
	for trn in sim.trains.duplicate():
		var v = views.get(trn.id)
		if v != null:
			v.release()
	views.clear()
	sim.trains.clear()
	sim.events.clear()
	_pred.clear()
	_obs.clear()
	_scan_t.clear()
	_bell_t.clear()
	_rebuild_exclude()


## Setzt einen Zug auf Gleis `track` an Strecke `s` (Spitze) mit Tempo `v`; sofort mit Körpern und Bild.
func spawn_test_train(track: int, s: float, v: float):
	var trn = sim._spawn(track, s, v)
	sim.events.erase(sim.events.back())
	_add_view(trn)
	_predict(trn)
	views[trn.id].sync_bodies()
	return trn

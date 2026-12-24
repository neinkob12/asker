extends SceneTree
## Prüft, dass Leute über die Straße kommen (Auftrag 56): Erreichbarkeit je Ort über das ganze Wegenetz, Schlendern bleibt auf dem Gehweg,
## Kosten der Wegsuche, ein Beamter holt den Spieler auf der anderen Straßenseite ein, Passanten queren einige Minuten lang heil,
## und der Verkehr staut sich dadurch nicht.
##   godot --headless --path godot --script res://tools/check_crossing.gd      (Teile: -- --only=net,cop,walk,stay; --minutes=4)

const PLACES := [Vector3(0, 0, 0), Vector3(60, 0, 80), Vector3(0, 0, -150), Vector3(-180, 0, 60), Vector3(20, 0, 160), Vector3(300, 0, 50),
	Vector3(-450, 0, -200), Vector3(520, 0, -180), Vector3(-300, 0, 200), Vector3(250, 0, -300)]
## Zustände von Pedestrian.State (Prüfskripte kennen den Typ nicht: er zieht Autoloads nach)
const S := {"WANDER": 0, "PAUSE": 1, "RAGDOLL": 2, "GETUP": 3, "KO": 4, "FLEE": 5, "STAND": 6, "ORDER": 7, "FIGHT": 8, "STAGGER": 9, "SIT": 10, "THREAT": 11, "DEAD": 12, "AIM": 13}
const PEDS := 26                          # so viele Leute queren im Dauertest reihum

var failures := 0
var checks := 0
var main: Node
var gs: Node
var only := ""
var minutes := 4.0
var idle := false                         # `--idle`: niemand quert auf Zuruf (Vergleich: wie viel Stau gibt es ohnehin?)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func part(n: String) -> bool:
	return only == "" or n in only.split(",")


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	gs = root.get_node("GameState")
	gs.save_path = "user://check_crossing_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--only="):
			only = String(a).substr(7)
		if String(a) == "--idle":
			idle = true
		if String(a).begins_with("--minutes="):
			minutes = float(String(a).substr(10))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,tram,impact,wanted,crime", "nocustomers": "1", "hour": "12", "new": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	await frames(30)
	if part("net"):
		_net()
	if part("cop"):
		await _cop()
	if part("walk"):
		await _walk()
	if part("stay"):
		await _stay()                        # zuletzt: Er stellt Leute auf die Fahrbahn, die Folgen gehören nicht in die Staumessung davor
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _net() -> void:
	print("-- Wegenetz")
	var map: RID = main.peds.region.get_world_3d().navigation_map
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var us_all := 0
	var us_walk := 0
	var worst := 0
	var total := 0
	for near: Vector3 in PLACES:
		var good := 0
		var old := 0
		var count := 0
		var tries := 0
		while count < 150 and tries < 4000:
			tries += 1
			var a := NavPoints.closest(map, near + Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(-40, 40)))
			var b := NavPoints.closest(map, a + Vector3(rng.randf_range(-30, 30), 0, rng.randf_range(-30, 30)))
			if flat(a, b) < 8.0:
				continue
			count += 1
			var t := Time.get_ticks_usec()
			var p := NavigationServer3D.map_get_path(map, a, b, true, 3)
			var t1 := Time.get_ticks_usec()
			var q := NavigationServer3D.map_get_path(map, a, b, true, 1)
			us_walk += Time.get_ticks_usec() - t1
			us_all += t1 - t
			worst = maxi(worst, t1 - t)
			total += 1
			good += 1 if p.size() > 0 and flat(p[p.size() - 1], b) < 1.0 else 0
			old += 1 if q.size() > 0 and flat(q[q.size() - 1], b) < 1.0 else 0
		ok(count >= 100 and good > 0.95 * count, "Ort (%d, %d): %d von %d Zielen erreichbar (nur auf dem Gehweg %d)" % [near.x, near.z, good, count, old])
	print("  Wegsuche im Mittel %.2f ms (nur Gehweg %.2f ms), längste %.2f ms" % [us_all / 1000.0 / total, us_walk / 1000.0 / total, worst / 1000.0])
	var off := 0
	for i in 400:
		if not NavPoints.on_walk(NavPoints.random_point_near(map, Vector3.ZERO, 5.0, 200.0)):
			off += 1
	ok(off < 8, "Zufallspunkte liegen auf dem Gehweg (%d von 400 daneben)" % off)
	var far := NavPoints.closest(map, Vector3(-60, 0, 95))
	ok(flat(far, Vector3(-60, 0, 95)) < 40.0, "der nächste Gehwegpunkt liegt in der Nähe")
	ok(main.peds.crossings.list.size() > 150, "%d Übergänge" % main.peds.crossings.list.size())


## Verfolgung über mehrere Straßen: Der Spieler steht auf dem einen Gehweg, ein Beamter auf dem anderen.
func _cop() -> void:
	print("-- Beamter über die Straße")
	var guard: Node = main.peds.crossings
	var home: Vector3 = main.player.global_position
	var spots: Array = []
	for c: Dictionary in guard.list:
		if c["road"] and flat(c["a"], c["b"]) > 7.0 and flat(c["a"], home) < 330.0 and spots.all(func(o): return flat(o["a"], c["a"]) > 90.0):
			spots.append(c)
	for c: Dictionary in spots.slice(0, 6):
		main.patrol.reset()
		main.patrol.dismiss_reinforcements()
		gs.health = 100.0
		gs.down = false
		main.player.global_position = (c["a"] as Vector3) + Vector3(0, 0.3, 0)
		main.player.velocity = Vector3.ZERO
		await frames(20)
		# Der Beamte startet nicht am Übergang, sondern 15 m weiter auf der anderen Seite
		var way := ((c["b"] as Vector3) - (c["a"] as Vector3)).normalized()
		var from := NavPoints.closest(main.patrol.nav_map, (c["b"] as Vector3) + way.rotated(Vector3.UP, PI * 0.5) * 15.0)
		var cop: Node = main.patrol.add_officer_at(from)
		var start := flat(cop.global_position, main.player.global_position)
		var near := start
		var t := 0.0
		while t < 32.0 and near > 2.2:           # am Haupthalt führt der Weg um beide Bahnsteige herum (Auftrag 63: Start hinter den Stufen)
			if int(t * 60.0) % 30 == 0:
				cop.go_to(NavPoints.closest_any(main.patrol.nav_map, main.player.global_position), 6.6)
			await physics_frame
			t += 1.0 / 60.0
			gs.health = 100.0
			if not is_instance_valid(cop):
				break
			if t > 31.98:
				print("     Zustand %s, Ort %s, Ziel %s, nächster Punkt %s, wartet %s, Meta %s" % [cop.state, cop.global_position, cop.order_target, cop.agent.get_next_path_position(), cop._road_hold, cop.get_meta_list()])
			near = minf(near, flat(cop.global_position, main.player.global_position))
		ok(near <= 2.2, "bei (%d, %d): von %.0f m auf %.1f m in %.1f s" % [c["a"].x, c["a"].z, start, near, t])
	main.patrol.dismiss_reinforcements()
	main.player.global_position = home
	await frames(20)


## Wer schlendert, hat auf der Straße nichts verloren: Leute, die auf Fahrbahn und Gleis stehen, gehen von selbst auf den Gehweg zurück.
## Und wer an der engen Inselecke am Platz im Gedränge steht, wird nicht hinuntergeschoben.
func _stay() -> void:
	print("-- Schlendernde bleiben auf dem Gehweg")
	var guard: Node = main.peds.crossings
	var home: Vector3 = main.player.global_position
	main.player.global_position = NavPoints.closest(main.patrol.nav_map, Vector3(25, 0, 62)) + Vector3(0, 0.3, 0)
	main.peds.set_pooling(false)
	await frames(30)
	var see: float = main.systems.get("traffic").get_script().get_script_constant_map()["PED_RANGE"]
	ok(see >= ImpactBalance.TRAFFIC_RANGE, "Fahrer sehen jeden, den ihr Wagen treffen kann (%d m, Treffer bis %d m)" % [see, int(ImpactBalance.TRAFFIC_RANGE)])
	var folk: Array = main.peds.peds.filter(func(p: Node) -> bool: return p.role == "civil").slice(0, 16)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var tram: Node = main.systems.get("tram")
	var lost := 0
	for p in folk:
		for k in 300:
			var q: Vector3 = main.player.global_position + Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(-40, 40))
			q.y = 0.05
			if NavPoints.on_road(q) and not tram.blocked_in(q, 0.6, 12.0) and _way(q, NavPoints.closest(main.patrol.nav_map, q)) < 12.0:
				p.global_position = q
				p.cross = {}
				p.state = S["PAUSE"]
				p.pause_time = 30.0
				if lost % 4 == 3:                # jeder vierte steht dort und schaut (nach Ausweichen oder Unfall)
					p.state = S["STAND"]
					p.state_time = 0.0
					p.act_time = 30.0
				lost += 1
				break
	_trail.clear()
	var stay := {}                             # so lange (s) steht oder geht er schon ohne Not auf der Straße
	for i in 60 * 12:
		await physics_frame
		if i % 15 != 0:
			continue
		_mark_trail()
		for p in folk:
			var here: bool = p.state in [S["WANDER"], S["PAUSE"], S["STAND"]] and p.cross.is_empty() and NavPoints.on_road(p.global_position)
			stay[p] = float(stay.get(p, 0.0)) + 0.25 if here else 0.0
	var out: Array = folk.filter(func(p: Node) -> bool: return float(stay[p]) > 9.0)     # wer zwischendurch geflohen ist, bekommt neu Zeit
	for p in out:
		print("     noch auf der Straße: %s Zustand %d, Pause %.1f, Ziel %s, sicher %s, Spur " % [p.name, p.state, p.pause_time, p._home, p.safe_velocity], "  |  ".join(PackedStringArray(_trail.get(p.get_instance_id(), []))))
	ok(lost >= 12 and out.is_empty(), "%d Leute von der Fahrbahn sind nach 9 s zurück (%d noch dort %s)" % [lost, out.size(), out.map(func(p: Node) -> Vector3: return p.global_position)])
	# Gedränge an der Inselecke am Gleis
	var tip := Vector3(-10.6, 0, 96.6)
	for i in folk.size():
		folk[i].global_position = NavPoints.closest(main.patrol.nav_map, tip + Vector3(0.7 * (i % 4), 0, 0.7 * floorf(i / 4.0))) + Vector3(0, 0.1, 0)
		folk[i].cross = {}
		folk[i].state = S["PAUSE"]
		folk[i].pause_time = 0.2 * i
	await frames(60)
	var worst := 0.0
	var time := {}
	for i in 60 * 40:
		await physics_frame
		if i % 6 != 0:
			continue
		for p in folk:
			var id: int = p.get_instance_id()
			var astray: bool = p.state in [S["WANDER"], S["PAUSE"]] and p.cross.get("phase", "") != "over" and (NavPoints.on_road(p.global_position) \
					or guard.train_near(p.global_position))
			time[id] = float(time.get(id, 0.0)) + 0.1 if astray else 0.0
			worst = maxf(worst, time[id])
	ok(worst < 2.0, "im Gedränge an der Inselecke bleibt niemand auf Fahrbahn oder Gleis (längstens %.1f s)" % worst)
	# Wer auf dem Weg zu einer Bank versetzt oder aufgehalten wird, setzt sich nicht aus der Ferne hin
	var sitter: Node = folk[0]
	sitter.cross = {}
	sitter.act = ""
	sitter.seat = Seats.nearest_free(sitter.global_position + Vector3(120, 0, 0), 200.0)
	sitter.state = S["STAND"]
	sitter.act_pending = "sit"
	var was: Vector3 = sitter.global_position
	await frames(60)
	ok(flat(sitter.global_position, was) < 3.0 and sitter.state != S["SIT"], "niemand gleitet durch die Stadt auf eine ferne Bank (%.1f m)" % flat(sitter.global_position, was))
	# Wer frontal gegen etwas läuft, das dem Wegenetz fehlt, geht daran entlang vorbei
	var walker: Node = folk[1]
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 1.2, 1.8)
	shape.shape = box
	block.add_child(shape)
	main.add_child(block)
	block.global_position = Vector3(6.4, 0.7, 69.75)
	walker.cross = {}
	walker.act = ""
	walker.act_pending = ""
	walker.global_position = Vector3(5.4, 0.15, 69.6)
	walker.state = S["WANDER"]
	walker.wander_time = 0.0
	walker.agent.target_position = Vector3(12.5, 0.3, 70.6)
	var past := false
	for i in 780:                          # Zeit für zwei Anläufe: Auf einer Seite kann es eine Sackgasse sein
		await physics_frame
		past = past or walker.global_position.x > 7.2
	ok(past, "um ein Hindernis, das das Wegenetz nicht kennt, geht man herum (steht bei %s)" % walker.global_position.snapped(Vector3.ONE * 0.1))
	block.queue_free()
	main.player.global_position = home
	await frames(20)


## Länge des Fußwegs von `a` nach `b` über alles, was begehbar ist (zwischen den Bahnsteigen führt er bis ans Ende der Haltestelle).
func _way(a: Vector3, b: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(main.patrol.nav_map, a, b, true, 3)
	var out := 0.0
	for i in path.size() - 1:
		out += flat(path[i], path[i + 1])
	return out


func _walk() -> void:
	print("-- Passanten queren (%.0f Minuten)" % minutes)
	var guard: Node = main.peds.crossings
	var tr: Node = main.systems.get("traffic")
	var tram: Node = main.systems.get("tram")
	# Der Spieler steht am Übergang mit Fahrbahn und Gleisen an der Ringstraße
	var best := Vector3(25, 0, 62)
	main.player.global_position = NavPoints.closest(main.patrol.nav_map, best) + Vector3(0, 0.3, 0)
	# Eine belebte Ecke: PEDS Leute stehen rund um den Spieler
	main.peds.set_pooling(false)
	await frames(30)
	for i in mini(PEDS, main.peds.peds.size()):
		main.peds.peds[i].global_position = NavPoints.random_point_near(main.patrol.nav_map, main.player.global_position, 6.0, 45.0) + Vector3(0, 0.1, 0)
	await frames(60)
	for k in guard.stats:
		guard.stats[k] = 0
	var stuck0: int = tr.sim.stats["removed_stuck"]
	var fell := {}
	var on_rail := 0.0
	var on_road_still := {}
	var longest := 0.0
	var near_peds := 0
	var heads := {}
	var told := {}
	_trail.clear()
	root.get_node("Events").on(&"vehicle_hit_ped", func(e: Dictionary) -> void:
		if String(e["by"]) != "player":
			_tell_hit(e, tr))
	var waits := 0.0
	var jam := 0.0
	var cars := 0.0
	var steps := int(minutes * 60.0 * 60.0)
	for i in steps:
		await physics_frame
		gs.health = 100.0
		if i % 10 == 0:
			_mark_trail()
		if i % 30 != 0:
			continue
		var busy := 0
		near_peds = 0
		for p in main.peds.peds:
			if not is_instance_valid(p) or flat(p.global_position, main.player.global_position) > 90.0:
				continue
			if p.state in [S["RAGDOLL"], S["KO"], S["DEAD"]]:
				if not fell.has(p.get_instance_id()):
					fell[p.get_instance_id()] = p.global_position
					print("       Spur ", "  |  ".join(PackedStringArray(_trail.get(p.get_instance_id(), []).slice(-12))))
					print("     gestürzt: ", p.global_position, " Querung ", p.cross, " Rolle ", p.role, " Weg ", NavPoints.on_walk(p.global_position))
				continue
			if not p.cross.is_empty():
				busy += 1
			elif not idle and busy < PEDS and p.state == S["PAUSE"]:
				p.pause_time = 0.0
				p.act_pending = ""
				var was: Dictionary = guard.near(p.global_position, p._cross_last, p.rng)
				if not was.is_empty():
					p.cross = was
					p._cross_last = was["i"]
					p.agent.navigation_layers = 1
					p.agent.target_position = was["from"]
					p.state = S["WANDER"]
					p.wander_time = 0.0
			near_peds += 1
			waits += 1.0 / (steps / 30) if p.cross.get("phase", "") == "wait" else 0.0
			var id: int = p.get_instance_id()
			if not NavPoints.on_walk(p.global_position) and flat(NavPoints.closest(main.patrol.nav_map, p.global_position), p.global_position) > 1.5 and p.speed_now < 0.3:
				on_road_still[id] = float(on_road_still.get(id, 0.0)) + 0.5
				longest = maxf(longest, on_road_still[id])
				if tram.blocked_in(p.global_position, 0.3, 2.0):
					on_rail += 0.5
			else:
				on_road_still.erase(id)
		for v in tr.sim.vehicles:
			if v.stuck > 20.0 and v.block_kind == "ped":
				if not told.has(v.id):
					_tell_stuck(v, tr)
				told[v.id] = v.pos
			if v.pos.distance_to(Vector2(main.player.global_position.x, main.player.global_position.z)) < 120.0:
				cars += 1.0
				jam += 1.0 if v.still > 20.0 and v.kind != "bus" else 0.0
				if v.still > 20.0 and v.block_kind != "vehicle":
					var why := "%s %s %s" % [v.block_kind, v.kind, v.pos.snapped(Vector2.ONE * 3.0)]
					heads[why] = float(heads.get(why, 0.0)) + 0.5
	print("  wer wartet länger als 20 s ganz vorn (s): ", heads)
	print("  zuletzt ", near_peds, " Leute im Umkreis von 90 m, ", waits, " Wartende je Blick")
	print("  ", guard.stats, " gestürzt ", fell.size(), " ", fell.values().slice(0, 4), ", Züge gehalten ", tram.stats.get("crashes", 0))
	ok(guard.stats["done"] >= minutes * 6.0, "%d Querungen in %.0f Minuten" % [guard.stats["done"], minutes])
	ok(guard.stats["yielded"] > 0, "Autos halten für sie (%d-mal)" % guard.stats["yielded"])
	ok(guard.stats["done"] >= 0.7 * guard.stats["started"] - 3, "die meisten kommen hinüber (%d von %d, %d geben auf)" % [guard.stats["done"], guard.stats["started"], guard.stats["gave_up"]])
	ok(fell.is_empty(), "niemand wird angefahren (%d)" % fell.size())
	ok(on_rail <= 0.5, "niemand steht vor der Bahn im Gleis (%.1f s)" % on_rail)
	ok(longest < 6.0, "niemand bleibt auf der Fahrbahn stehen (längstens %.1f s)" % longest)
	ok(jam < 0.12 * cars, "kein Stau: %.1f %% der Autos stehen länger als 20 s" % (100.0 * jam / maxf(cars, 1.0)))
	# Rote Stellen im Verkehr (Bahn, Abbiegen) gibt es auch ohne Querende; hier zählt nur, wer wegen eines Menschen festhängt
	ok(told.is_empty(), "kein Auto hängt hinter Fußgängern fest (%s; insgesamt weggeräumt %d)" % [told.values(), tr.sim.stats["removed_stuck"] - stuck0])
	ok(guard.claims() <= PEDS, "freigehaltene Strecken werden aufgeräumt (%d)" % guard.claims())


# ------------------------------------------------------------------------------------------------ Spuren für die Fehlersuche

var _trail := {}                          # Kennung -> die letzten Lagen, je 1/6 s eine (Ort, Zustand, Tempo, Querung, Gehweg)


func _mark_trail() -> void:
	for p in get_nodes_in_group("pedestrians"):
		var id: int = p.get_instance_id()
		if not _trail.has(id):
			_trail[id] = []
		var g: Vector3 = p.global_position
		_trail[id].append("%.2f/%.2f z%d v%.1f %s%s%s d%d" % [g.x, g.z, p.state, Vector2(p.velocity.x, p.velocity.z).length(), String(p.cross.get("phase", "-")),
				" weg" if NavPoints.on_walk(g) else " STR", " GLEIS" if main.peds.crossings.in_clearance(g) else "", p.detail])
		if _trail[id].size() > 40:
			_trail[id].pop_front()


func _tell_hit(e: Dictionary, tr: Node) -> void:
	var p: Node3D = e["ped"]
	print("     angefahren von %s mit %.1f m/s bei %s: %s unter %s, Rolle %s, Auftragsweg %s, wohin %s" % [e["by"], e["speed"], (e["pos"] as Vector3).snapped(Vector3.ONE * 0.01), p.name, p.get_parent().name,
			p.get("role"), p.get("path_points"), p.get("order_target")])
	print("       Spur ", "  |  ".join(PackedStringArray(_trail.get(p.get_instance_id(), []))))
	for v in tr.sim.vehicles:
		if v.pos.distance_to(Vector2(e["pos"].x, e["pos"].z)) < 9.0:
			print("       Wagen %d %s %s Ort %s Nase %s v %.1f Halt %s" % [v.id, v.kind, v.state, v.pos.snapped(Vector2.ONE * 0.1), v.dir.snapped(Vector2.ONE * 0.01), v.speed, v.block_kind])


## Wer hält das Auto auf?
func _tell_stuck(v: Variant, tr: Node) -> void:
	print("     hängt: Wagen %d %s Ort %s Nase %s" % [v.id, v.kind, v.pos.snapped(Vector2.ONE * 0.1), v.dir.snapped(Vector2.ONE * 0.01)])
	for o: Dictionary in tr.sim.obstacles:
		if (o["pos"] as Vector2).distance_to(v.pos) < 11.0:
			print("       davor ", o)
	for p in get_nodes_in_group("pedestrians"):
		if Vector2(p.global_position.x, p.global_position.z).distance_to(v.pos) < 9.0:
			print("       %s unter %s Rolle %s t %.0f: %s" % [p.name, p.get_parent().name, p.role, p.state_time, "  |  ".join(PackedStringArray(_trail.get(p.get_instance_id(), []).slice(-2)))])

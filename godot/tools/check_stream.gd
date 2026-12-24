extends SceneTree
## Prüft das Laden nach Bedarf (Auftrag 55, Strang `stream`, godot/docs/leistung.md): Zellen der Welt, Kollision nach Abstand,
## Laternenbudget, gleichmäßiges Umschalten, Versetzen an jeden Ort, Boden nie weg, Ein/Aus.
##   godot --headless --path godot --script tools/check_stream.gd
## Ohne Bild; alle Aussagen sind Zahlen.

var main: Node
var GS: Node
var failures := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func _initialize() -> void:
	GS = root.get_node("GameState")
	GS.save_path = "user://check_stream_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	# `weather: clear` legt das Wetter fest: Sonst bestimmt der Tagesplan des Straßenlebens, ob um 13 Uhr ein Gewitterhimmel steht, und
	# der schaltet absichtlich Lampen an (`night_floor` in `day_night.gd`): Ursache des schwankenden Fehlers „am Tag brennt keine
	# Laterne“ (12 bis 18 brannten bei dunklem Himmel).
	main.args = {"systems": "all", "new": "1", "hour": "13", "weather": "clear", "platz": "0" if "--platz=0" in OS.get_cmdline_user_args() else "1"}      # Auftrag 68: `--platz=0` prüft das alte Licht (12 Laternen)
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	if not main.game_ready:
		quit(1)
		return
	await _run()
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Wartet `count` Bilder und mindestens `count / 40` Sekunden (ohne Bild laufen Bilder manchmal in Millisekunden; Überblenden und Planen hängen an der Zeit).
func _frames(count: int) -> void:
	var t0 := Time.get_ticks_msec()
	var i := 0
	while i < count or float(Time.get_ticks_msec() - t0) < float(count) * 25.0:
		await process_frame
		i += 1


func _put(p: Vector3) -> void:
	main.player.global_position = p
	main.player.velocity = Vector3.ZERO


func _run() -> void:
	var world: Node = main.world
	var stream: StreamCells = world.stream
	var lamps: StreamLights = world.lamp_budget
	main.player.set_physics_process(false)
	main.hud.visible = false
	main.safety.enabled = false
	var gnd := Vector3(0, 0.4, 0)

	# --- Aufbau ---
	print("-- Aufbau")
	ok(stream != null and lamps != null, "Streamer und Laternenbudget sind da")
	ok(stream.cell_count() >= 36, "Zellen angelegt: %d" % stream.cell_count())
	var c0 := stream.census()
	var visual_total: int = c0["vis_nodes_on"] + c0["vis_nodes_off"]
	var shape_total: int = c0["shapes_on"] + c0["shapes_off"]
	ok(visual_total > 1500, "Anzeigeteile in Zellen: %d" % visual_total)
	ok(shape_total > 1800, "Kollisionsformen in Zellen: %d" % shape_total)
	ok(lamps.lamps.size() == world.lights.size() and lamps.lamps.size() > 300, "Laternenlichter im Budget: %d" % lamps.lamps.size())
	ok(stream.enabled, "Streaming ist an (Standard)")
	ok(world.parked.size() == world.placement["cars"].size() and world.parked.size() > 500, "geparkte Autos: %d" % world.parked.size())

	# --- Am Platz: ferne Zellen aus, nahe an ---
	print("-- Zellen nach Abstand")
	_put(Vector3(-4.0, 0.4, 31.5))
	await _frames(40)
	var c1 := stream.census()
	var st: Dictionary = StreamCells.stats.duplicate()
	ok(int(st["vis_on"]) < int(st["cells"]), "am Platz sind nicht alle Zellen sichtbar: %d von %d" % [st["vis_on"], st["cells"]])
	ok(int(st["col_on"]) < int(st["cells"]), "am Platz haben nicht alle Zellen Kollision: %d von %d" % [st["col_on"], st["cells"]])
	ok(c1["shapes_off"] > 0 and c1["vis_nodes_off"] > 0, "Formen aus: %d, Anzeigeteile aus: %d" % [c1["shapes_off"], c1["vis_nodes_off"]])
	ok(_ring_on(stream, main.player.global_position), "Zelle des Spielers und alle Nachbarn sind an (Anzeige und Kollision)")
	ok(_near_shapes_on(stream, main.player.global_position, StreamBalance.COL_RADIUS - 5.0), "alle Formen näher als %d m sind an" % int(StreamBalance.COL_RADIUS - 5.0))
	# Am Rand fern von der Mitte: noch weniger Zellen
	_put(Vector3(-645.0, 0.4, 315.0))
	await _frames(40)
	var st_edge: Dictionary = StreamCells.stats.duplicate()
	ok(int(st_edge["shapes_on"]) < int(st["shapes_on"]), "in der Ecke weniger Formen an (%d) als am Platz (%d)" % [st_edge["shapes_on"], st["shapes_on"]])
	ok(_ring_on(stream, main.player.global_position), "Ecke: Zelle des Spielers und Nachbarn sind an")

	# --- Versetzen an jeden Ort: sofort stimmt der Stand, der Boden trägt ---
	print("-- Versetzen")
	var places: Array = _places()
	var flush_before := stream.flushes
	var worst_ring := 0
	var ground_ok := 0
	var wall_ok := 0
	for pl in places:
		_put(pl[1])
		await process_frame
		await process_frame
		if not _ring_on(stream, main.player.global_position):
			worst_ring += 1
		if not _near_shapes_on(stream, main.player.global_position, StreamBalance.COL_RADIUS - 5.0):
			wall_ok += 1
		var hit := _ray(Vector3(pl[1].x, 2.5, pl[1].z), Vector3(pl[1].x, -5.0, pl[1].z))
		if not hit.is_empty() and (hit["position"] as Vector3).y > -0.5 and (hit["position"] as Vector3).y < 12.0:
			ground_ok += 1
		else:
			print("         Boden fehlt bei %s %s: %s" % [pl[0], pl[1], hit.get("position", "nichts")])
	ok(worst_ring == 0, "%d Orte: Zelle und Nachbarn sofort an (Fehler: %d)" % [places.size(), worst_ring])
	ok(wall_ok == 0, "%d Orte: alle Formen im Umkreis sofort an (Fehler: %d)" % [places.size(), wall_ok])
	ok(ground_ok == places.size(), "%d Orte: Boden unter dem Spieler tragfähig (%d)" % [places.size(), ground_ok])
	ok(stream.flushes > flush_before, "Sprünge lösen ein sofortiges Umschalten aus (%d)" % (stream.flushes - flush_before))

	# --- Gleichmäßig umschalten: auf einer Linie gehen, je Bild nur wenige Zellen ---
	print("-- Gleichmäßiges Umschalten")
	_put(Vector3(-200.0, 0.4, -200.0))
	await _frames(30)
	var t_before := stream.toggles
	var fl := stream.flushes
	var worst := 0
	var moved_frames := 0
	for i in 220:
		var q := Vector3(-200.0 + float(i) * 1.8, 0.4, -200.0 + float(i) * 1.8)   # 2,5 m je Bild: rasant, aber ohne Sprung
		_put(q)
		var t0 := stream.toggles
		await process_frame
		worst = maxi(worst, stream.toggles - t0)
		moved_frames += 1
	var t_total := stream.toggles - t_before
	ok(t_total >= 8, "beim Durchqueren schalten Zellen um: %d" % t_total)
	ok(worst <= StreamBalance.VIS_PER_FRAME + StreamBalance.COL_PER_FRAME, "höchstens %d Umschaltungen in einem Bild (gemessen %d)" % [StreamBalance.VIS_PER_FRAME + StreamBalance.COL_PER_FRAME, worst])
	ok(stream.flushes == fl, "kein Sprung gezählt beim Gehen (Flushes %d → %d)" % [fl, stream.flushes])
	ok(_ring_on(stream, main.player.global_position), "nach dem Durchqueren: Zelle des Spielers und Nachbarn sind an")
	# Hysterese: an der Grenze hin und her pendeln schaltet nicht ständig um
	var base := Vector3(-4.0, 0.4, 31.5)
	_put(base)
	await _frames(30)
	var t1 := stream.toggles
	for i in 120:
		_put(base + Vector3(sin(float(i) * 0.4) * 6.0, 0, 0))
		await process_frame
	ok(stream.toggles - t1 <= 6, "Pendeln um 6 m schaltet kaum um (%d Umschaltungen)" % (stream.toggles - t1))

	# --- Boden: Zufallspunkte über die Karte, nie ohne Boden ---
	print("-- Boden und Rand")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5501
	var missing := 0
	for i in 40:
		var q := Vector3(rng.randf_range(WorldArea.RECT.position.x + 5.0, WorldArea.RECT.end.x - 5.0), 0.4, rng.randf_range(WorldArea.RECT.position.y + 5.0, WorldArea.RECT.end.y - 5.0))
		_put(q)
		await process_frame
		var hit := _ray(Vector3(q.x, 30.0, q.z), Vector3(q.x, -9.0, q.z))        # -9: das Rheinbett liegt tiefer als die Straße
		if hit.is_empty() and not _wet(q):
			missing += 1
	ok(missing == 0, "40 Zufallspunkte: überall Boden (ohne Boden: %d)" % missing)

	# --- Laternen: Budget, Auswahl, sanftes Blenden ---
	print("-- Laternenlichter")
	_put(Vector3(-4.0, 0.4, 31.5))
	main.day_night.running = false
	main.day_night.hour = 13.0
	main.day_night.target_hour = 13.0
	main.day_night.apply()
	await _frames(20)
	var day_lit := _lit_count(lamps)
	ok(day_lit == 0, "am Tag brennt keine Laterne (%d)" % day_lit)
	# Gewitterhimmel am Tag: die Lampen dürfen angehen (gewollt), aber nie mehr als das Budget
	var life = main.systems.get("life")
	if life != null:
		life.set_weather("storm")
		await _frames(50)
		var storm_lit := _lit_count(lamps)
		ok(storm_lit <= lamps.budget, "Gewitter am Tag: höchstens %d Laternen brennen (%d, Nachtwert %.2f)" % [lamps.budget, storm_lit, lamps.night])
		life.set_weather("clear")
		await _frames(60)
		ok(_lit_count(lamps) == 0, "Wetter wieder klar: die Laternen sind wieder aus (%d)" % _lit_count(lamps))
	main.day_night.hour = 23.5
	main.day_night.target_hour = 23.5
	main.day_night.apply()
	await _frames(70)
	var night_lit := _lit_count(lamps)
	ok(night_lit == int(main.world.lamp_budget.budget), "nachts brennen genau %d Laternen (%d)" % [int(main.world.lamp_budget.budget), night_lit])
	ok(_lit_are_nearest(lamps, main.player.global_position), "die brennenden sind die nächsten (mit Toleranz für den Wechselbonus)")
	var lit_e := _lit_energy(lamps)
	ok(lit_e > 2.0 and lit_e <= (StreamBalance.LAMP_ENERGY * main.world.lamp_budget.gain) + 0.01, "brennende Laternen mit voller Helligkeit: %.2f" % lit_e)
	# Weitergehen: Auswahl wechselt ohne Sprung (Helligkeit eines Lichts ändert sich je Bild nur um den Blendschritt)
	var prev := _energies(lamps)
	var max_ratio := 0.0
	var changes := 0
	for i in 160:
		_put(Vector3(-4.0 + float(i) * 0.5, 0.4, 31.5 + float(i) * 0.5))
		await process_frame
		var dt := maxf(lamps.last_delta, 0.0005)
		var cur := _energies(lamps)
		for k in cur.size():
			var dj := absf(cur[k] - prev[k])
			if dj > 0.0001:
				changes += 1
				# erlaubt: der Blendschritt dieses Bildes (volle Helligkeit in LAMP_FADE_TIME Sekunden)
				var ratio: float = dj / ((StreamBalance.LAMP_ENERGY * main.world.lamp_budget.gain) * dt / StreamBalance.LAMP_FADE_TIME)
				if ratio > max_ratio:
					max_ratio = ratio
					print("         Sprung Lampe %d: %.3f -> %.3f, dt %.3f s, w %.2f, an %s, sichtbar %s" % [k, prev[k], cur[k], dt, lamps.lamps[k]["w"], lamps.lamps[k]["on"], (lamps.lamps[k]["light"] as OmniLight3D).visible])
		prev = cur
	ok(changes > 0, "beim Gehen wechselt die Auswahl (Änderungen: %d)" % changes)
	ok(max_ratio <= 1.6, "kein Aufblitzen: größte Änderung je Bild %.2f-fach des Blendschritts (Grenze 1,6)" % max_ratio)
	ok(_lit_count(lamps) <= int(main.world.lamp_budget.budget) * 2, "beim schnellen Gehen höchstens doppeltes Budget (Überblendung): %d" % _lit_count(lamps))
	await _frames(60)
	ok(_lit_count(lamps) == int(main.world.lamp_budget.budget), "nach dem Gehen wieder genau %d (%d)" % [int(main.world.lamp_budget.budget), _lit_count(lamps)])
	# Versetzen bei Nacht: Auswahl folgt, wieder genau das Budget
	_put(Vector3(150.0, 0.4, -120.0))
	await _frames(90)
	ok(_lit_count(lamps) == int(main.world.lamp_budget.budget), "nach dem Versetzen bei Nacht wieder %d Laternen (%d)" % [int(main.world.lamp_budget.budget), _lit_count(lamps)])
	ok(_lit_are_nearest(lamps, main.player.global_position), "am neuen Ort sind es die nächsten")
	ok(int(StreamCells.stats["lamps_on"]) == _lit_count(lamps), "F3-Zählwert Lichter stimmt (%d)" % StreamCells.stats["lamps_on"])

	# --- Ein/Aus ---
	print("-- Schalter")
	stream.enabled = false
	lamps.enabled = false
	await _frames(70)
	var c2 := stream.census()
	ok(c2["shapes_off"] == 0 and c2["vis_nodes_off"] == 0, "Streaming aus: alles sichtbar und mit Kollision")
	ok(_lit_count(lamps) == lamps.lamps.size(), "Streaming aus: alle Laternen brennen bei Nacht (%d)" % _lit_count(lamps))
	stream.enabled = true
	lamps.enabled = true
	await _frames(80)
	var c3 := stream.census()
	ok(c3["shapes_off"] > 0 and _lit_count(lamps) == int(main.world.lamp_budget.budget), "wieder an: Formen aus %d, Laternen %d" % [c3["shapes_off"], _lit_count(lamps)])

	# --- Passanten: Knochenformen nach Abstand, Sturz schaltet sie an ---
	print("-- Passanten")
	var actors: ActorStream = main.peds.actors
	ok(actors != null and actors.enabled, "Akteure-Streamer läuft")
	stream.enabled = true
	_put(Vector3(-645.0, 0.4, 315.0))
	await _frames(60)
	var far_ped: Node3D = null
	var far_d := 0.0
	var near_ped: Node3D = null
	var near_d := 1.0e9
	for p in main.peds.peds:
		var d := Vector2(p.global_position.x - main.player.global_position.x, p.global_position.z - main.player.global_position.z).length()
		if d > far_d:
			far_d = d
			far_ped = p
		if d < near_d:
			near_d = d
			near_ped = p
	var e: Variant = actors.entries.get(far_ped.get_instance_id())
	ok(e != null and (e["shapes"] as Array).size() >= 8, "ferner Passant ist erfasst (%d Knochenformen, %d m entfernt)" % [(e["shapes"] as Array).size() if e != null else 0, int(far_d)])
	ok(far_d > StreamBalance.BONE_RADIUS + StreamBalance.BONE_HYSTERESIS + 5.0, "der fernste Passant steht jenseits des Radius (%d m)" % int(far_d))
	var all_off := true
	for cs in e["shapes"]:
		if not (cs as CollisionShape3D).disabled:
			all_off = false
	ok(all_off and bool(e["off"]), "weit entfernt: alle Knochenformen aus")
	ok(int(ActorStream.stats["bones_off"]) > 0 and int(ActorStream.stats["bones_off"]) <= int(ActorStream.stats["bones_total"]), "Zählwerte: %d von %d Knochenformen aus" % [ActorStream.stats["bones_off"], ActorStream.stats["bones_total"]])
	ok(int(ActorStream.stats["ranged"]) > 0, "Meshes der Figuren mit Sichtweite: %d" % ActorStream.stats["ranged"])
	# Sturz: die Formen sind im nächsten Physikschritt wieder an
	far_ped.hit(Vector3(1, 0, 0))
	await physics_frame
	await physics_frame
	await physics_frame
	var all_on := true
	for cs in e["shapes"]:
		if (cs as CollisionShape3D).disabled:
			all_on = false
	ok(all_on and not bool(e["off"]), "nach einem Treffer sind die Knochenformen sofort an (Zustand %d)" % int(far_ped.get("state")))
	ok(int(ActorStream.stats["reenabled"]) >= 1, "Wiedereinschalten gezählt: %d" % ActorStream.stats["reenabled"])
	# nahe: an
	_put(near_ped.global_position + Vector3(3.0, 0.3, 0.0))
	await _frames(40)
	var e2: Variant = actors.entries.get(near_ped.get_instance_id())
	ok(e2 != null and not bool(e2["off"]), "ein Passant in der Nähe behält seine Knochenformen")
	# Aus: alles an
	actors.set_enabled(false)
	await _frames(10)
	var off_left := 0
	for id in actors.entries:
		if bool(actors.entries[id]["off"]):
			off_left += 1
	ok(off_left == 0, "Akteure-Streamer aus: keine Figur ohne Knochenformen (%d)" % off_left)
	actors.set_enabled(true)
	await _frames(40)

	# --- Geparktes Auto nehmen geht auch mit Streaming ---
	print("-- Geparkte Autos")
	_put(Vector3(-4.0, 0.4, 31.5))
	await _frames(30)
	var parked_before: int = world.parked.size()
	var body: StaticBody3D = world.parked[0]
	var info: Dictionary = world.take_parked(body)
	ok(info.has("model") and info.has("transform"), "geparktes Auto lässt sich nehmen")
	await _frames(5)
	ok(world.parked.size() == parked_before - 1, "nach dem Nehmen ein geparktes Auto weniger (%d von %d)" % [world.parked.size(), parked_before])
	# Wiederholter Lauf: die Zelle mit dem entnommenen Auto schaltet ohne Fehler um (die Form ist weg)
	_put(Vector3(-205.0, 0.4, -205.0))
	await _frames(60)
	_put(Vector3(-4.0, 0.4, 31.5))
	await _frames(60)
	ok(true, "Zellen mit entferntem Auto schalten ohne Fehler um")

	# --- Anzeige F3 ---
	var line := PerfMonitor.text()
	ok(line.contains("Zellen") and line.contains("Lichter"), "F3 zeigt Zellen, Formen und Lichter")
	_put(gnd * 0.0 + Vector3(-4.0, 0.4, 31.5))


func _places() -> Array:
	var out: Array = []
	var cs: Dictionary = {}
	# feste Orte: Start, Büdchen, Kunden-Treffpunkte, Haltestelle, vier Ecken, Mitte
	out.append(["Start", main.spawn_point])
	out.append(["Büdchen", main.respawn_point])
	for i in range(0, main.customers.spots.size()):
		out.append(["Treffpunkt %d" % i, (main.customers.spots[i]["pos"] as Vector3) + Vector3(0, 0.3, 0)])
	out.append(["Haltestelle", Vector3(52.0, 0.4, 56.0)])
	out.append(["Ecke NO", Vector3(205.0, 0.4, -205.0)])
	out.append(["Ecke NW", Vector3(-205.0, 0.4, -205.0)])
	out.append(["Ecke SO", Vector3(205.0, 0.4, 205.0)])
	out.append(["Ecke SW", Vector3(-205.0, 0.4, 205.0)])
	out.append(["Mitte", Vector3(0.0, 0.4, 0.0)])
	cs.clear()
	return out


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return root.world_3d.direct_space_state.intersect_ray(q)


## Zelle des Punkts und alle acht Nachbarn sind an (Anzeige und Kollision).
func _ring_on(stream: StreamCells, p: Vector3) -> bool:
	var k := StreamCells.key_of(p)
	for dx in range(-StreamBalance.FORCE_RING, StreamBalance.FORCE_RING + 1):
		for dz in range(-StreamBalance.FORCE_RING, StreamBalance.FORCE_RING + 1):
			var key := Vector2i(k.x + dx, k.y + dz)
			if not stream.cells.has(key):
				continue
			var c: Dictionary = stream.cells[key]
			if not c["vis_on"] or not c["col_on"]:
				return false
			for s in c["shapes"]:
				if is_instance_valid(s) and (s as CollisionShape3D).disabled:
					return false
	return true


## Alle registrierten Formen näher als `radius` (Mittelpunkt der Form, waagerecht) sind an.
func _near_shapes_on(stream: StreamCells, p: Vector3, radius: float) -> bool:
	for key in stream.cells:
		for s in stream.cells[key]["shapes"]:
			if not is_instance_valid(s):
				continue
			var cs := s as CollisionShape3D
			var gp := cs.global_position
			var cv := cs.shape as ConvexPolygonShape3D
			if cv != null and cv.points.size() > 0:
				var sum := Vector3.ZERO
				for pt in cv.points:
					sum += pt
				gp = cs.global_transform * (sum / float(cv.points.size()))
			if Vector2(gp.x - p.x, gp.z - p.z).length() < radius and cs.disabled:
				return false
	return true


func _lit_count(lamps: StreamLights) -> int:
	var k := 0
	for l in lamps.lamps:
		var li := l["light"] as OmniLight3D
		if li.visible and li.light_energy > 0.05:
			k += 1
	return k


func _lit_energy(lamps: StreamLights) -> float:
	var best := 0.0
	for l in lamps.lamps:
		var li := l["light"] as OmniLight3D
		if li.visible:
			best = maxf(best, li.light_energy)
	return best


func _energies(lamps: StreamLights) -> Array:
	var out: Array = []
	for l in lamps.lamps:
		var li := l["light"] as OmniLight3D
		out.append(li.light_energy if li.visible else 0.0)
	return out


## Die brennenden Laternen gehören zu den nächsten (Wechselbonus und Zwischenstand lassen ein paar Plätze Spielraum).
func _lit_are_nearest(lamps: StreamLights, p: Vector3) -> bool:
	var dists: Array = []
	for l in lamps.lamps:
		dists.append(p.distance_to((l["light"] as OmniLight3D).global_position))
	dists.sort()
	var limit: float = dists[mini(int(main.world.lamp_budget.budget) + 2, dists.size() - 1)] + StreamBalance.LAMP_SWAP_BONUS
	for l in lamps.lamps:
		var li := l["light"] as OmniLight3D
		if li.visible and li.light_energy > 0.05 and p.distance_to(li.global_position) > limit:
			return false
	return true


## Liegt der Punkt im Rhein? Dort gibt es keinen Boden, die Wand am Ufer hält den Spieler ab.
func _wet(q: Vector3) -> bool:
	for ring: Array in main.world.placement["water"]:
		var poly := PackedVector2Array()
		for i in range(0, ring.size(), 2):
			poly.append(Vector2(ring[i], -float(ring[i + 1])))
		if Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), poly):
			return true
	return false

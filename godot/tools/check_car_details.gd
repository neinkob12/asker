extends SceneTree
## Autodetails (Auftrag 67, docs/details-autos.md): Bremsspuren, platte Reifen, lose Türen und Hauben, Türen der Streife, brennende Zweiräder.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_car_details.gd -- [--nur=spuren,reifen,teile,streife,rad]
## Gemessen wird auf einer leeren, ebenen Bahn über der Stadt und an echten geparkten Autos. Ausgang 1 bei Fehlern.

const DECK := 70.0

var main: Node
var details: Node
var opts := {}
var checks := 0
var failures := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_car_details.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,riders,impact,obstacles,carfire,details,wanted", "details": "marks,tires,panels,bikefire", "nocustomers": "1", "new": "1", "hour": "12", "stern": "0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	main.day_night.running = false
	details = main.systems["details"]
	var deck := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(80, 2, 900)
	cs.shape = sh
	deck.add_child(cs)
	main.add_child(deck)
	deck.global_position = Vector3(0, DECK - 1.0, 0)
	await frames(5)
	for part: Array in [["spuren", _marks], ["reifen", _tires], ["teile", _panels], ["streife", _police], ["rad", _bikes]]:
		if not opts.has("nur") or String(opts["nur"]).split(",").has(part[0]):
			print("\n%s" % part[0])
			await (part[1] as Callable).call()
	print("\nKosten je Bild (µs, Mittel / Spitze):")
	for key: String in details.cost:
		print("  %s %.0f / %.0f" % [key, details.cost[key], details.peak[key]])
	gs.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Auto auf der Bahn, der Spieler steht daneben (alles rechnet nur in seiner Nähe).
func _car(model: String, x := 0.0, z := 300.0, speed := 0.0) -> Node3D:
	var v = main.spawn_vehicle(model, Color(0.6, 0.1, 0.1), Transform3D(Basis.IDENTITY, Vector3(x, DECK, z)), Vector3(0, 0, -speed))
	v.driven = true
	v.test_input = Vector2.ZERO
	return v


func _drive(v: Node3D, n: int, gas := 0.0, steer := 0.0, brake := 0.0, hand := false) -> void:
	v.test_input = Vector2(gas, steer)
	v.test_brake = brake
	v.test_hand = hand
	for i in n:
		main.player.global_position = v.global_position + Vector3(6, 0.2, 0)
		main.player.velocity = Vector3.ZERO
		await physics_frame


# ---------------------------------------------------------------------------------------------------------------- Bremsspuren

func _marks() -> void:
	var m: Node = details.parts["marks"]
	m.wet = 0.0
	for model: String in ["klein", "van"]:
		var v := _car(model, 0.0, 300.0, 22.0)
		await _drive(v, 20, 0.3)
		m.clear()
		await _drive(v, 60, 0.3)
		ok(m.length == 0.0, "%s: ruhige Fahrt hinterlässt nichts (%.1f m)" % [model, m.length])
		await _drive(v, 150, 0.0, 0.0, 1.0)
		var braked: float = m.length
		ok(braked > 25.0, "%s: Vollbremsung zieht Spuren (%.0f m über alle Räder)" % [model, braked])
		v.queue_free()
		await frames(2)
	var d := _car("coupe", 0.0, 380.0, 20.0)
	await _drive(d, 20, 0.5)
	m.clear()
	await _drive(d, 40, 0.0, 0.0, 0.0, true)
	ok(m.length > 10.0 and m._tracks.size() == 2, "Handbremse: genau die beiden Hinterräder ziehen je eine Spur (%d Spuren, %.0f m)" % [m._tracks.size(), m.length])
	var gap := 0.0
	for t: Dictionary in m._tracks.values():
		gap = maxf(gap, (t["a"] as Vector3).distance_to(t["b"]))
	ok(gap > 0.12 and gap < 0.3, "Spur so breit wie der Reifen (%.2f m)" % gap)
	ok(absf(d._wheel_rate[2]) + absf(d._wheel_rate[3]) < 1.0, "Hinterräder stehen dabei im Bild")
	await _drive(d, 60, 1.0, 1.0, 0.0, true)
	ok(m.smoking > 0, "es raucht (%d Quellen)" % m.smoking)
	await _drive(d, 200, 0.0, 0.0, 1.0)
	m.clear()
	await _drive(d, 70, 1.0)
	ok(m.length > 1.0 and m.length < 25.0, "Sportcoupé: Anfahren mit Vollgas radiert nur auf den ersten Metern (%.1f m)" % m.length)
	m.wet = 1.0
	await _drive(d, 90, 1.0)
	await _drive(d, 40, 0.0, 0.0, 0.0, true)
	var wet_k := 0.0
	for t: Dictionary in m._tracks.values():
		wet_k = maxf(wet_k, float(t["k"]))
	ok(wet_k < 0.3, "auf nasser Straße nur schwach (Deckkraft %.2f)" % wet_k)
	m.wet = 0.0
	var green := 0
	for i in m.lawn._bits:
		green += i
	ok(green > 4000, "Rasen-Raster gefüllt (%.0f m²)" % (green * 0.25))
	d.queue_free()
	for i in m.SEGMENTS + 50:                       # Deckel: der Ring läuft über, ohne zu wachsen
		m._put(Vector3.ZERO, Vector3.RIGHT, Vector3.ONE, Vector3.UP, 0.0, 1.0, 0.5, 0.5, 0.0)
	ok(m.used == m.SEGMENTS and m._next < m.SEGMENTS, "Deckel hält (%d Vierecke)" % m.used)
	m.clear()
	await _traffic_mark(m)


## Ein Auto des Verkehrs macht eine Vollbremsung vor den Augen des Spielers.
func _traffic_mark(m: Node) -> void:
	var traffic: Node = main.systems["traffic"]
	var found: Node3D = null
	for tries in 900:
		await physics_frame
		for b: Node3D in traffic.bodies.values():
			if b.veh.kind == "car" and b.veh.state == "drive" and b.veh.speed > 9.0:
				found = b
				break
		if found != null:
			break
	ok(found != null, "ein fahrendes Auto im Verkehr gefunden")
	if found == null:
		return
	main.player.global_position = found.global_position + Vector3(9, 0.3, 0)
	await frames(3)
	m.clear()
	traffic.brake_hit(found.veh, 2.0, false, 8.5)
	await frames(70)
	ok(m.length > 4.0, "Verkehr: Vollbremsung hinterlässt Spuren (%.0f m)" % m.length)


## Schuss auf ein Rad, so wie `Shot.apply_world` ihn meldet.
func _shoot(node: Node3D, at: Vector3, weapon := "Pistole", holes := true) -> void:
	root.get_node("Events").send("vehicle_shot", {"node": node, "pos": node.to_global(at), "dir": Vector3.RIGHT, "weapon": weapon, "scale": 1.0, "holes": holes, "claimed": false})


func _wheel(model: String, i: int, out := 0.12) -> Vector3:
	var w: Dictionary = load("res://scripts/car_models.gd").parts(model)["wheels"][i]
	var p: Vector3 = w["pos"]
	return p + Vector3(signf(p.x) * out, 0.05, 0.0)


func _tires() -> void:
	var t: Node = details.parts["tires"]
	# fahrbar
	var v := _car("limousine", 0.0, 380.0, 14.0)
	await _drive(v, 30, 0.5)
	_shoot(v, _wheel("limousine", 0) + Vector3(0, 0.75, 0))
	_shoot(v, _wheel("limousine", 0), "Schläger", false)
	ok(not v.wheel_flat.has(true), "Schuss in die Tür und Hieb gegen das Rad lassen den Reifen heil")
	_shoot(v, _wheel("limousine", 0))
	ok(v.wheel_flat[0] and not v.wheel_flat[1], "Schuss ins Vorderrad: genau dieser Reifen ist platt")
	await _drive(v, 60, 0.6)
	var dir: float = v.global_transform.basis.x.y
	ok(absf(v._sag.z) > 0.012 and signf(v._sag.z) == -signf(v._sag.x) * signf(v.wheels[0].position.x) * signf(v.wheels[0].position.z), "die Ecke sackt ab (Wanken %.1f°, Nicken %.1f°, Neigung %.3f)" % [rad_to_deg(v._sag.z), rad_to_deg(v._sag.x), dir])
	var corner: Vector3 = v._sag_goal
	var drop: float = (load("res://scripts/details/car_sag.gd").pose(corner) * v.wheels[0].position).y - v.wheels[0].position.y
	ok(drop < -0.03 and drop > -0.12, "um %.0f mm über dem platten Rad" % (drop * -1000.0))
	ok(t.sparking == 1 and t._rim.playing, "die Felge schlägt Funken und schleift")
	var x0: float = v.global_position.x
	await _drive(v, 100, 0.6)
	ok(absf(v.global_position.x - x0) > 0.4, "der Wagen zieht zur Seite (%.1f m)" % (v.global_position.x - x0))
	_shoot(v, _wheel("limousine", 2), "Messer", false)
	ok(v.wheel_flat[2], "ein Stich mit dem Messer reicht auch")
	v.repair()
	await _drive(v, 60, 0.3)
	ok(not v.wheel_flat.has(true) and v._sag.length() < 0.002, "repariert: steht wieder gerade")
	v.queue_free()
	# Tempo mit und ohne
	var fast := [0.0, 0.0]
	for k in 2:
		var c := _car("kombi", 0.0, 420.0, 18.0)
		if k == 1:
			_shoot(c, _wheel("kombi", 3))
			_shoot(c, _wheel("kombi", 2))
		await _drive(c, 300, 1.0)
		fast[k] = c.linear_velocity.length()
		c.queue_free()
		await frames(2)
	ok(fast[1] < fast[0] * 0.85, "zwei platte Hinterreifen bremsen (%.0f statt %.0f km/h)" % [fast[1] * 3.6, fast[0] * 3.6])
	# geparkt
	var spot: StaticBody3D = null
	for b: StaticBody3D in main.world.parked:
		if is_instance_valid(b):
			spot = b
			break
	var info: Dictionary = spot.get_meta("parked_car")
	main.player.global_position = spot.global_position + Vector3(0, 3, 0)
	_shoot(spot, _wheel(info["model"], 1))
	var sag: Vector3 = spot.get_meta("sag", Vector3.ZERO)
	ok(absf(sag.z) > 0.012, "geparktes Auto neigt sich über den platten Reifen (%.1f°)" % rad_to_deg(sag.z))
	var where := spot.global_position
	main.player.global_position = where + Vector3(0, 3, 0)
	var stolen: Node3D = main.enter_vehicle_from(spot) if main.has_method("enter_vehicle_from") else null
	if stolen == null:
		main.world.take_parked(spot)
		stolen = main.spawn_vehicle(info["model"], info["paint"], Transform3D(Basis.IDENTITY, where))
		root.get_node("Events").send("vehicle_entered", {"vehicle": stolen, "source": "parked", "first_time": true, "info": {}})
	ok(stolen.wheel_flat[1], "geklaut bleibt der Reifen platt")
	stolen.queue_free()
	# Verkehr
	var traffic: Node = main.systems["traffic"]
	var found: Node3D = null
	for tries in 900:
		await physics_frame
		for b: Node3D in traffic.bodies.values():
			if b.veh.kind == "car" and b.veh.state == "drive" and b.veh.speed > 7.0:
				found = b
				break
		if found != null:
			break
	ok(found != null, "ein fahrendes Auto im Verkehr gefunden")
	if found == null:
		return
	var veh = found.veh
	main.player.global_position = found.global_position + Vector3(9, 0.3, 0)
	var before: float = traffic.sim._cruise(veh)
	_shoot(found, _wheel(veh.model, 0))
	ok(traffic.sim._cruise(veh) < before * 0.5, "Verkehr: danach nur noch %.0f statt %.0f km/h" % [traffic.sim._cruise(veh) * 3.6, before * 3.6])
	await frames(200)
	ok(veh.speed < 1.0, "der Fahrer rollt aus (%.1f m/s)" % veh.speed)
	veh.kind = "police"
	veh.pace = 1.0
	before = traffic.sim._cruise(veh)
	t.flats.clear()
	_shoot(found, _wheel(veh.model, 0))
	ok(traffic.sim._cruise(veh) < before * 0.6, "Streife fällt zurück (%.0f statt %.0f km/h)" % [traffic.sim._cruise(veh) * 3.6, before * 3.6])
	veh.kind = "car"


func _panels() -> void:
	var part: Node = details.parts["panels"]
	var cut_c = load("res://scripts/panels/panel_cut.gd")
	var rig_c = load("res://scripts/panels/panel_rig.gd")
	var x := -30.0
	for model: String in cut_c._data:
		var cut = cut_c.of(model)
		var v := _car(model, x, 300.0)
		x += 7.0
		var whole := _tris(v.body_mi.mesh)
		var rig: Node = rig_c.of(v)
		rig._ensure(cut.kinds.keys())
		var rest := _tris(v.body_mi.mesh)
		var parts := 0
		for k: String in cut.kinds:
			var m: Mesh = v.car_damage.panel_meshes[k]
			for s in m.get_surface_count():
				if m.surface_get_name(s) != "liner":
					parts += _surface_tris(m, s)
		var want: Array = ["door_l", "door_r", "hood"]
		want.append_array(["back_l", "back_r"] if cut._spec["back"]["kind"] == "doors" else ["trunk"])
		var wide: Vector3 = (cut.kinds["door_l"]["box"] as AABB).size
		ok(want.all(func(k: String) -> bool: return cut.kinds.has(k)) and rest + parts == whole and parts > 200 and wide.z > 0.8 and wide.y > 0.7,
			"%s: %s, kein Dreieck verloren (%d + %d), Tür %.2f × %.2f m" % [model, ",".join(cut.kinds.keys()), rest, parts, wide.z, wide.y])
		v.queue_free()
	await frames(2)
	# Regeln: welcher Stoß öffnet was
	for e: Array in [["hood", 7.5, Vector3(0, 0.6, -2.3)], ["trunk", 7.5, Vector3(0, 0.6, 2.3)], ["door_l", 7.0, Vector3(-0.95, 0.6, -0.3)], ["door_rr", 7.0, Vector3(0.95, 0.6, 0.7)]]:
		var v := _car("limousine", 0.0, 300.0)
		await frames(3)
		v.take_hit(4.0, v.to_global(e[2]))
		await frames(2)
		var calm: bool = rig_c.of(v, false) == null
		v.take_hit(e[1], v.to_global(e[2]))
		await frames(1)
		var rig: Node = rig_c.of(v, false)
		var sprung: bool = rig != null and rig.panels.has(e[0]) and rig.panels[e[0]]["loose"]
		ok(calm and sprung, "%s springt bei %.1f m/s auf, bei 4 m/s nicht" % [e[0], e[1]])
		if sprung:
			var most := 0.0
			for i in 50:
				await process_frame
				most = maxf(most, rig.panels[e[0]]["open"])
			ok(most > 0.2 and most <= float(rig.cut.kinds[e[0]]["max"]) + 0.001, "... und schwingt auf %.0f°" % rad_to_deg(most))
			var before: int = part.stats["torn"]
			v.take_hit(10.5, v.to_global(e[2]))
			await frames(1)
			ok(part.stats["torn"] > before and v.lost_parts.has(e[0]), "... beim nächsten harten Treffer ist sie ab")
			var leaf: Node3D = null
			for b: Node in get_nodes_in_group("car_parts"):
				if String(b.name).contains(e[0]):
					leaf = b
			ok(leaf != null and leaf.global_position.distance_to(v.global_position) < 5.0 and _tris(leaf.get_child(1).mesh) > 40 and rig._bays.size() > 0, "... als echtes Blech, dahinter liegt ein Raum")
		v.queue_free()
		await frames(2)
	# Fahren: klappert, schwingt in der Kurve
	var d := _car("kombi", 0.0, 420.0, 12.0)
	await _drive(d, 10, 0.5)
	var r: Node = rig_c.of(d)
	for k: String in ["door_l", "door_r", "hood", "trunk"]:
		r.spring(k, 1.5)
	r.hits = 0
	await _drive(d, 200, 0.7)
	ok(r.hits > 3, "lose Teile schlagen beim Fahren an (%d-mal)" % r.hits)
	await _drive(d, 40, 0.3, 1.0)
	var out := [0.0, 0.0]
	for i in 40:
		await _drive(d, 1, 0.3, 1.0)
		out[0] = maxf(out[0], r.panels["door_l"]["open"])
		out[1] = maxf(out[1], r.panels["door_r"]["open"])
	ok(maxf(out[0], out[1]) > 0.25 and minf(out[0], out[1]) < 0.3, "in der Kurve geht die äußere Tür auf, die innere bleibt zu (links %.0f°, rechts %.0f°)" % [rad_to_deg(out[0]), rad_to_deg(out[1])])
	ok(load("res://scripts/saves/vehicle_state.gd").loose_parts(d).size() == 4, "der Spielstand merkt sich lose Teile")
	d.repair()
	await frames(2)
	ok(rig_c.of(d, false) == null and _tris(d.body_mi.mesh) == _tris(load("res://scripts/car_models.gd").parts("kombi")["body"]), "repariert: alles wieder an seinem Platz")
	d.queue_free()


func _tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		n += _surface_tris(m, s)
	return n


func _surface_tris(m: Mesh, s: int) -> int:
	return floori((m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3.0)


func _police() -> void:
	var traffic: Node = main.systems["traffic"]
	var wanted: Node = main.systems["wanted"]
	var v: RefCounted = null
	for c in traffic.sim.vehicles:
		if v == null and c.kind == "car" and c.node != null:
			v = c
	var at: Vector3 = Vector3(v.pos.x, 0, v.pos.y) if v != null else main.player_pos()
	var unit: RefCounted = traffic.emergency_dispatch("police", at)
	ok(unit != null, "eine Streife ist unterwegs")
	if unit == null:
		return
	for i in 120:
		if unit.node != null:
			break
		await physics_frame
	var body = unit.node
	body.set_lod(0)
	var whole: Mesh = body._near.get_child(0).mesh
	for k in 3:
		wanted._open_door(unit, k, 0.6)
	await frames(2)
	var rig: Node = body._near.get_child(0).get_node_or_null("Klappen")
	ok(rig != null and rig._coat.size() >= 3, "Türen lösen sich, Streifen und Schrift gehen mit (%d Stücke)" % (rig._coat.size() if rig != null else 0))
	if rig == null:
		return
	var most := {}
	for i in 45:
		await process_frame
		for k: String in rig.panels:
			most[k] = maxf(float(most.get(k, 0.0)), rig.panels[k]["open"])
	var side: float = (rig.panels["door_l"]["mi"] as Node3D).to_global(rig.cut.kinds["door_l"]["mid"]).distance_to(body.to_global(Vector3(-3, 0.6, -0.5)))
	ok(most["door_l"] > 0.8 and most["door_r"] > 0.8 and maxf(most["door_rl"], most["door_rr"]) > 0.8 and minf(most["door_rl"], most["door_rr"]) == 0.0 and side < 2.2,
		"drei Beamte: beide Vordertüren und eine hintere schwingen nach außen auf (%s)" % ", ".join(most.keys().map(func(k: String) -> String: return "%s %.0f°" % [k, rad_to_deg(most[k])])))
	await frames(130)
	ok(body._near.get_child(0).mesh == whole and body._near.get_child(0).get_node_or_null("Klappen") == null and body._emergency.coat.all(func(n: Node) -> bool: return n.get_parent() == body._emergency),
		"danach sind sie zu, und der Wagen ist wieder aus einem Stück")
	# Der Spieler steigt ein und aus
	var mine := _car("taxi", 0.0, 300.0)
	mine.body_mi.name = "Aufbau"
	var part: Node = details.parts["panels"]
	var before: int = part.stats["swung"]
	root.get_node("Events").send("vehicle_entered", {"vehicle": mine, "source": "own", "first_time": false, "info": {}})
	await frames(20)
	var r: Node = load("res://scripts/panels/panel_rig.gd").of(mine, false)
	ok(part.stats["swung"] > before and r != null and r.is_open("door_l") and not r.is_open("door_r"), "Einsteigen: die Fahrertür geht auf")
	await frames(120)
	ok(load("res://scripts/panels/panel_rig.gd").of(mine, false) == null, "... und wieder zu")
	mine.queue_free()


func _bikes() -> void:
	var part: Node = details.parts["bikefire"]
	var riding: Node = main.riding
	var data: Dictionary = part.D.KINDS
	var x := -12.0
	main.player.global_position = Vector3(-20, DECK + 0.1, 215.0)      # sonst räumt `RunOver` die Wracks weg
	await frames(2)
	for kind: String in data:
		var w: Node3D = riding._make_wheeler(kind, Transform3D(Basis.IDENTITY, Vector3(x, DECK, 200.0)))
		x += 8.0
		await frames(3)
		var at := w.global_position
		var f: Node3D = null
		if data[kind].has("tank"):
			var hits := 0
			while part.burning.is_empty() and hits < 14:
				hits += 1
				root.get_node("Events").send("vehicle_shot", {"node": w, "pos": w.to_global(data[kind]["tank"][0]), "dir": Vector3.RIGHT, "weapon": "Pistole", "scale": 1.0, "holes": true, "claimed": false})
			ok(hits >= 3 and hits <= 6 and not part.burning.is_empty(), "%s: %d Pistolenschüsse in den Tank, dann brennt es" % [kind, hits])
			f = part.burning[-1]["bike"] if not part.burning.is_empty() else null
		else:
			f = part.ignite(w)
			ok(f != null, "%s: brennt" % kind)
		if f == null:
			continue
		var e: Dictionary = part.burning[-1]
		await frames(30)
		ok(f.is_in_group("fallen_bikes") == false and f.global_transform.basis.y.y > 0.9 and f.global_position.distance_to(at) < 0.5 and e["fire"].is_in_group("fires"),
			"... steht noch und ist ein Feuer wie jedes andere")
		var booms: int = part.stats["boom"]
		var n := 0
		while not e["melted"] and n < 1000:
			await physics_frame
			n += 1
		var rubber := 0
		for s: Dictionary in e["skins"]:
			if s["mi"].mesh != null:
				for i in s["mi"].mesh.get_surface_count():
					var m = s["mi"].mesh.surface_get_material(i)
					rubber += 1 if m != null and m.resource_name == "rubber" else 0
		ok(e["melted"] and rubber == 0 and (part.stats["boom"] - booms == (1 if data[kind].has("tank") else 0)), "... nach %.1f s Gerippe ohne Reifen, %s" % [n / 60.0, "der Tank ist verpufft" if data[kind].has("tank") else "kein Knall"])
		await frames(110)
		ok(f.global_transform.basis.y.y < 0.6 and f.global_position.y > DECK - 0.3 and f.global_position.distance_to(at) < 7.0, "... und liegt um")
		e["fire"].kill()
		await frames(3)
		f.queue_free()
	# Löschen: der Lack bleibt halb, nichts verpufft
	var m: Node3D = riding._make_wheeler("moped", Transform3D(Basis.IDENTITY, Vector3(0, DECK, 230.0)))
	await frames(3)
	var g: Node3D = part.ignite(m)
	await frames(90)
	var rec: Dictionary = part.burning[-1]
	root.get_node("Events").send("fire_douse", {"pos": g.global_position + Vector3(0, 0.6, 0), "radius": 3.0, "amount": 400.0, "kind": "foam"})
	await frames(5)
	ok(rec["fire"].state != "burning" or rec["fire"].power < 0.1, "Löschen über fire_douse wirkt (%s)" % rec["fire"].state)
	rec["fire"].kill()
	await frames(5)
	ok(not rec["melted"] and part.burning.is_empty(), "... rechtzeitig gelöscht: kein Gerippe, kein Knall")
	g.queue_free()
	# Übergreifen und Fahrer
	var a: Node3D = riding._make_wheeler("bike", Transform3D(Basis.IDENTITY, Vector3(0, DECK, 250.0)))
	var b: Node3D = riding._make_wheeler("bike", Transform3D(Basis.IDENTITY, Vector3(0.7, DECK, 250.0)))
	var far: Node3D = riding._make_wheeler("bike", Transform3D(Basis.IDENTITY, Vector3(7.0, DECK, 250.0)))
	main.player.global_position = Vector3(-8, DECK + 0.1, 250.0)
	await frames(3)
	part.ignite(a)
	var before: int = part.stats["spread"]
	n_wait = 0
	while part.stats["spread"] == before and n_wait < 900:
		await physics_frame
		n_wait += 1
	ok(part.stats["spread"] > before and is_instance_valid(far) and far.is_in_group("twowheelers"), "das Rad daneben fängt nach %.1f s Feuer, eins in 7 m nicht" % (n_wait / 60.0))
	for r: Dictionary in part.burning:
		r["fire"].kill()
	await frames(3)
	var riders: Node = main.systems["riders"]
	var body = null
	for c in main.systems["traffic"].sim.vehicles:
		if c.kind in ["motorbike", "scooter", "bike"] and c.node != null and c.node.has_rider():
			body = c.node
	if body == null:
		body = riders.spawn_rider("bike", Vector3.ZERO)
	ok(body != null, "ein Fahrer ist unterwegs")
	if body != null:
		main.player.global_position = body.global_position + Vector3(4, 0.3, 0)
		await frames(1)
		var people: int = riders.riders.size()
		var lit: Node3D = part.ignite(body)
		await frames(20)
		ok(lit != null and riders.riders.size() == people + 1, "er springt ab, sein Zweirad brennt (%s, %d)" % [lit, riders.riders.size() - people])
	for r: Dictionary in part.burning:
		r["fire"].kill()


var n_wait := 0

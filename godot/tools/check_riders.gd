extends SceneTree
## Prüft das System „Zweiradfahrer“ (Auftrag 55, Strang „riders“): Fahrer vom Rad ziehen (E), schlagen, erschießen, vom Auto
## rammen, das Rad als Starrkörper, danach ein Rad zum Aufsteigen, der Fahrer steht wieder auf, der Spieler wird vom Rad geworfen.
## Alles mit Zahlen, ohne Bild, endet immer mit quit().
##   godot --headless --path godot --script tools/check_riders.gd
## Läuft mit `--systems=traffic,crime,riders,cheats`.

var failures = 0
var checks = 0
var main: Node
var tr: Node
var rs: Node
var ev: Node
var PedC            # Skripte werden erst zur Laufzeit geladen (Autoloads gibt es im Skriptmodus erst nach dem Start)
var ShotC
var WD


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


func _initialize() -> void:
	var gs = root.get_node("GameState")
	ev = root.get_node("Events")
	PedC = load("res://scripts/pedestrian.gd")
	ShotC = load("res://scripts/weapons/shot.gd")
	WD = load("res://scripts/weapons/weapon_defs.gd")
	gs.save_path = "user://check_riders_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	var sys_list := "traffic,crime,riders,cheats"
	var only := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--only="):
			only = String(a).substr(7)
		if String(a).begins_with("--systems="):
			sys_list = String(a).substr(10)
	main.args = {"systems": sys_list, "nocustomers": "1", "nopatrol": "1", "hour": "8.5"}
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	tr = main.systems.get("traffic")
	rs = main.systems.get("riders")
	if only == "lonely":
		# Mit fehlenden Systemen (`--systems=riders`, `--systems=traffic`, `--systems=none` ...): nichts bricht
		await _check_lonely()
		_finish()
		return
	ok(tr != null and tr.enabled, "Verkehr läuft")
	ok(rs != null and rs.enabled, "System riders ist geladen")
	ok(rs != null and rs.is_in_group("riders_handler"), "Gruppe riders_handler")
	if tr == null or rs == null or not rs.enabled:
		_finish()
		return
	await frames(60)
	if only == "physics":
		await _check_physics()
		_finish()
		return
	if only == "riders2":
		await _check_riders2()
		_finish()
		return
	if only == "edge":
		await _check_edges()
		await _check_new_game()
		_finish()
		return
	if only == "mast":
		await _check_masts()
		await _check_riders3()
		_finish()
		return
	if only == "soak":
		await _check_soak()
		_finish()
		return
	await _check_pull()
	await _check_hint_range()
	await _check_punch()
	await _check_shot()
	await _check_ram()
	await _check_player_thrown()
	await _check_contact_path()
	await _check_physics()
	await _check_cheats()
	await _check_switches()
	await _check_edges()
	await _check_hygiene()
	await _check_new_game()
	await _check_riders2()
	await _check_masts()
	await _check_riders3()
	_finish()


func _finish() -> void:
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Platziert den Spieler 2,2 m vor dem Fahrer, mit Blick auf ihn.
func face(body, dist := 2.2) -> void:
	var pl = main.player
	var back = Vector3(1, 0, 0)
	var veh = body.get("veh")
	if veh != null:
		back = -Vector3(veh.dir.x, 0, veh.dir.y)
	pl.global_position = body.global_position - back * dist
	pl.global_position.y = body.global_position.y + 0.05
	pl.velocity = Vector3.ZERO
	var to = body.global_position - pl.global_position
	pl.rotation.y = atan2(-to.x, -to.z)


func spawn(kind := "bike", still := true):
	var pl = main.player
	var fwd = -pl.global_transform.basis.z
	for dist in [10.0, 6.0, 14.0, 4.0, 20.0, 30.0]:
		var b: Node = rs.spawn_rider(kind, pl.global_position + fwd * dist, Vector3.ZERO, 0.0 if still else -1.0)
		if b != null:
			return b
	return null


func _check_pull() -> void:
	print("Vom Rad ziehen")
	var before: int = tr.sim.count_kind(["bike", "scooter"])
	var body: Node = spawn("bike")
	ok(body != null and body.has_method("has_rider") and body.has_rider(), "Radfahrer auf die Straße gesetzt (spawn_rider)")
	if body == null:
		return
	var veh: TrafficVeh = body.veh
	ok(veh.kind == "bike" and tr.sim.vehicles.has(veh), "Fahrzeug 'bike' ist in der Verkehrsrechnung")
	ok(tr.sim.count_kind(["bike", "scooter"]) == before + 1, "Zahl der Zweiräder +1")
	await frames(2)
	face(body)
	await frames(2)
	var pl = main.player
	var hint: String = body.interact_hint(pl)
	ok(hint == "E  Runterziehen", "Hinweis erscheint nahe am Fahrer: '%s'" % hint)
	# Blickstrahl des Spielers findet den Fahrer als ansprechbar
	await frames(4)
	ok(pl.focus == "E  Runterziehen" and pl.focus_target == body, "Spieler-Fokus zeigt „E Runterziehen“ (focus='%s')" % pl.focus)
	ev.clear_history()
	var xf0: Vector3 = body.global_position
	var at_pull: int = tr.sim.count_kind(["bike", "scooter"])          # erst hier zählen: Der Verkehr setzt inzwischen selbst Räder ein
	var res: Dictionary = body.call("interact", pl) if false else rs.pull_rider(body, pl)
	ok(bool(res.get("ok", false)), "pull_rider gelingt")
	ok(not tr.sim.vehicles.has(veh), "Fahrzeug ist aus der Verkehrsrechnung heraus (kein Geisterfahrzeug)")
	ok(not tr.bodies.has(veh.id), "Körper nicht mehr im Verkehrssystem")
	ok(tr.sim.count_kind(["bike", "scooter"]) == at_pull - 1, "genau ein Zweirad weniger (%d nach %d)" % [tr.sim.count_kind(["bike", "scooter"]), at_pull])
	var bike = res["bike"]
	var ped = res["ped"]
	ok(is_instance_valid(bike) and bike.is_in_group("fallen_bikes"), "das Rad ist ein Starrkörper (RigidBody3D)")
	ok(bike is RigidBody3D and bike.mass > 5.0, "Masse %.0f kg" % bike.mass)
	ok(is_instance_valid(ped) and ped.is_in_group("pedestrians"), "der Fahrer ist ein Passant in der Welt")
	ok(ev.count("rider_knocked_off") == 1, "Ereignis rider_knocked_off")
	ok(ev.count("crime") >= 1, "Ereignis crime (assault)")
	var crime_ok = false
	for h in ev.history:
		if h[0] == &"crime" and (h[1] as Dictionary).get("kind") == "assault":
			crime_ok = true
	ok(crime_ok, "Verbrechen 'assault' gemeldet")
	await frames(6)
	ok(ped.state == PedC.State.RAGDOLL, "der Fahrer fällt als Ragdoll (Zustand %d)" % ped.state)
	# das Rad rutscht: es bewegt sich weg vom Ort des Abwurfs oder liegt
	var slid = 0.0
	var min_speed = 99.0
	for i in 480:
		await physics_frame
		if is_instance_valid(bike):
			slid = maxf(slid, bike.global_position.distance_to(xf0))
			min_speed = minf(min_speed, bike.linear_velocity.length())
		if not is_instance_valid(bike) or bike.is_settled:
			break
	print("  Rad: gerutscht %.2f m, Alter beim Liegen %.2f s" % [slid, bike.age if is_instance_valid(bike) else -1.0])
	await frames(10)
	ok(rs.landed.size() >= 1, "das Rad liegt und ist ein Rad am Boden (landed %d)" % rs.landed.size())
	var two = rs.landed[rs.landed.size() - 1]["two"] if rs.landed.size() > 0 else null
	ok(two != null and main.riding.wheelers.has(two), "in Riding.wheelers aufgenommen")
	ok(two != null and two.fallen > 0.0, "liegt auf der Seite (fallen %.1f)" % (two.fallen if two != null else -1.0))
	ok(two != null and two.is_in_group("twowheelers") and two.rider == null, "Rad ohne Fahrer, in der Gruppe twowheelers")
	ok(two != null and absf(two.global_position.y) < 1.0, "Rad liegt am Boden (y %.2f)" % (two.global_position.y if two != null else 99.0))
	ok(not is_instance_valid(bike) or bike.is_queued_for_deletion(), "der Starrkörper ist weg, nichts hängt")
	# Spieler kann aufsteigen
	if two != null:
		main.player.global_position = two.global_position + Vector3(0.9, 0.05, 0.2)
		main.player.velocity = Vector3.ZERO
		await frames(3)
		var near = main.riding.nearest_mountable()
		ok(near == two, "nearest_mountable findet das gestürzte Rad")
		main.riding.mount(two)
		ok(main.riding.mounted == two and two.fallen == 0.0 and two.rider != null, "aufgestiegen: Rad steht wieder, Spieler-Figur sitzt darauf")
		await frames(30)
		main.riding.dismount()
		ok(main.riding.mounted == null, "wieder abgestiegen")
		await frames(5)
	# Fahrer steht wieder auf
	var stood = false
	for i in 900:
		await physics_frame
		if not is_instance_valid(ped):
			break
		if rs.stats["stood_up"] >= 1:
			stood = true
			break
	ok(stood, "der Fahrer steht nach dem Sturz wieder auf (stood_up %d)" % rs.stats["stood_up"])
	if is_instance_valid(ped):
		ok(not ped.dead and ped.state != PedC.State.RAGDOLL and ped.state != PedC.State.DEAD, "und liegt nicht mehr (Zustand %d)" % ped.state)
		var reaction = ""
		for e in rs.riders:
			if e["ped"] == ped:
				reaction = String(e["reaction"])
		ok(reaction in ["flee", "swear", "call", "fight"], "er reagiert: '%s'" % reaction)


func _check_hint_range() -> void:
	print("Reichweite")
	var body: Node = spawn("scooter")
	ok(body != null, "Roller-Fahrer gesetzt")
	if body == null:
		return
	await frames(2)
	face(body, 8.0)
	ok(body.interact_hint(main.player) == "", "ohne Nähe kein Hinweis")
	ok(rs.pull_rider(body, main.player).is_empty(), "weit weg lässt er sich nicht ziehen")
	# Busse und Autos bieten nie „Runterziehen“ an
	var car: Node = null
	for id in tr.bodies:
		if tr.bodies[id] is TrafficCarBody:
			car = tr.bodies[id]
			break
	ok(car != null and car.interact_hint(main.player) == "", "ein Auto bietet kein „Runterziehen“ an")
	# Aufräumen: Fahrer ziehen, damit er nicht stört
	face(body)
	await frames(2)
	rs.pull_rider(body, main.player)
	await frames(2)


func _check_punch() -> void:
	print("Faustschläge")
	var body: Node = spawn("scooter")
	ok(body != null, "Roller-Fahrer gesetzt")
	if body == null:
		return
	await frames(2)
	face(body)
	await frames(2)
	var veh: TrafficVeh = body.veh
	var knocked = false
	var tries = 0
	while not knocked and tries < 12:
		tries += 1
		body.take_punch(Vector3(0, 0.2, -1).normalized(), 22.0, main.player.global_position)
		knocked = not tr.sim.vehicles.has(veh)
	ok(knocked, "Faustschläge werfen den Fahrer ab (nach %d Schlägen)" % tries)
	ok(rs.stats["punched"] >= 1, "Zähler punched %d" % rs.stats["punched"])
	await frames(40)


func _check_shot() -> void:
	print("Schüsse")
	for p in get_nodes_in_group("pedestrians"):       # der eben Abgeworfene stünde in der Schusslinie
		if String(p.name).begins_with("Radfahrer"):
			p.queue_free()
	var armory = main.systems["crime"].armory
	armory.give("pistol")
	armory.spread_override = 0.0
	var def = WD.get_def("pistol")
	var pl = main.player
	# 1. Kopfschuss
	var body: Node = spawn("bike")
	ok(body != null, "Radfahrer gesetzt")
	if body == null:
		return
	await frames(3)
	face(body, 4.5)
	await frames(2)
	var veh: TrafficVeh = body.veh
	var from = pl.camera.global_position
	var target: Vector3 = body.global_position + Vector3(0, 1.55, 0)
	var dir = (target - from).normalized()
	var space = pl.get_world_3d().direct_space_state
	var hit = ShotC.cast(space, from, dir, 40.0, [pl.get_rid()])
	if hit.is_empty() or hit["collider"] != body:
		print("     getroffen: ", hit.get("collider"), " bei ", hit.get("position"), ", Fahrer bei ", body.global_position, ", Kamera ", from)
	ok(not hit.is_empty() and hit["collider"] == body, "der Schuss trifft den Körper des Fahrers")
	if hit.is_empty() or hit["collider"] != body:
		return
	var out = ShotC.apply(hit, dir, def, pl.global_position, null)
	ok(out["kind"] == "ped" and out["zone"] == "head", "Kopftreffer erkannt (Zone %s)" % out["zone"])
	ok(bool(out["killed"]) and out["ped"] != null, "Kopfschuss tötet den Fahrer")
	ok(not tr.sim.vehicles.has(veh), "Fahrzeug aus der Verkehrsrechnung heraus")
	var ped = out["ped"]
	ok(ped.dead, "der Fahrer ist tot (dead)")
	ev.clear_history()
	await frames(300)
	ok(is_instance_valid(ped) and ped.state == PedC.State.DEAD, "er bleibt liegen (Zustand %d, DEAD=%d)" % [ped.state if is_instance_valid(ped) else -1, PedC.State.DEAD])
	ok(rs.stats["killed"] >= 1, "Zähler killed %d" % rs.stats["killed"])
	# 2. Schuss in den Körper (Torso): überlebt einen Treffer, stürzt
	body = spawn("scooter")
	if body != null:
		await frames(3)
		face(body, 4.5)
		await frames(2)
		veh = body.veh
		from = pl.camera.global_position
		target = body.global_position + Vector3(0, 1.1, 0)
		dir = (target - from).normalized()
		hit = ShotC.cast(pl.get_world_3d().direct_space_state, from, dir, 40.0, [pl.get_rid()])
		if not hit.is_empty() and hit["collider"] == body:
			out = ShotC.apply(hit, dir, def, pl.global_position, null)
			ok(out["zone"] == "torso" and not bool(out["killed"]), "Rumpftreffer: Zone %s, Schaden %.0f, nicht tot" % [out["zone"], out["damage"]])
			ok(not tr.sim.vehicles.has(veh) and out["ped"] != null and not out["ped"].dead, "Fahrer fällt, lebt")
		else:
			print("     getroffen: ", hit.get("collider"), " bei ", hit.get("position"), ", Fahrer bei ", body.global_position, ", Kamera ", from)
			ok(false, "Rumpfschuss trifft den Körper")
	# 3. Schuss auf das Rad (unten): fällt meistens, Schaden klein
	body = spawn("bike")
	if body != null:
		await frames(3)
		face(body, 4.5)
		await frames(2)
		from = pl.camera.global_position
		target = body.global_position + Vector3(0, 0.35, 0)
		dir = (target - from).normalized()
		hit = ShotC.cast(pl.get_world_3d().direct_space_state, from, dir, 40.0, [pl.get_rid()])
		if not hit.is_empty() and hit["collider"] == body:
			var o: Dictionary = body.take_shot(dir, 28.0, pl.global_position, hit["position"], def.get("zones", {}))
			ok(not o.is_empty(), "Schuss aufs Rad wird gemeldet (Zone %s)" % o.get("zone", "?"))
			ok(float(o.get("damage", 99.0)) <= 5.0 and not bool(o.get("killed", false)), "Schaden gering (%.1f), nicht tot" % float(o.get("damage", 99.0)))
		else:
			ok(false, "Schuss aufs Rad trifft den Körper")
	await frames(60)
	# 4. Zwei Tote: Verbrechen kill kommt aus der Waffe
	ev.clear_history()
	var killed_events = 0
	for k in 2:
		var b2: Node = spawn("bike")
		if b2 == null:
			continue
		await frames(3)
		face(b2, 4.0)
		await frames(2)
		var f2 = pl.camera.global_position
		var t2: Vector3 = b2.global_position + Vector3(0, 1.55, 0)
		var d2 = (t2 - f2).normalized()
		armory.cooldown = 0.0
		armory.current = "pistol"
		var ao: Dictionary = armory.try_fire(d2)
		if not ao.is_empty() and bool(ao.get("killed", false)):
			killed_events += 1
		await frames(5)
	ok(killed_events == 2, "zwei Fahrer erschossen (%d)" % killed_events)
	ok(ev.count("crime") >= 2, "Verbrechen gemeldet (crime %d)" % ev.count("crime"))
	var kills = 0
	for h in ev.history:
		if h[0] == &"crime" and (h[1] as Dictionary).get("kind") == "kill":
			kills += 1
	ok(kills == 2, "zwei Mal 'kill' (%d)" % kills)
	armory.holster()


func _check_ram() -> void:
	print("Vom Spielerauto gerammt")
	var body: Node = spawn("bike")
	ok(body != null, "Radfahrer gesetzt")
	if body == null:
		return
	await frames(3)
	var veh: TrafficVeh = body.veh
	var d = {"body": body, "velocity": Vector3(8.0, 0, 0), "speed": 8.0, "handled": false}
	ev.send("rider_rammed", d)
	ok(bool(d["handled"]), "Ereignis rider_rammed wird beantwortet (handled)")
	ok(not tr.sim.vehicles.has(veh), "Fahrzeug nicht mehr in der Rechnung")
	var ped_alive = false
	for e in rs.riders:
		if is_instance_valid(e["ped"]) and (e["ped"] as Node).name == "Radfahrer%d" % veh.id:
			ped_alive = not e["ped"].dead
	ok(ped_alive, "bei 8 m/s lebt er")
	# tödlich schnell
	var body2: Node = spawn("scooter")
	if body2 != null:
		await frames(3)
		var d2 = {"body": body2, "velocity": Vector3(0, 0, 16.0), "speed": 16.0, "handled": false}
		var id2: int = body2.veh.id
		ev.send("rider_rammed", d2)
		ok(bool(d2["handled"]), "zweiter Stoß beantwortet")
		var dead = false
		for e in rs.riders:
			if (e["ped"] as Node).name == "Radfahrer%d" % id2:
				dead = e["ped"].dead
		ok(dead, "bei 16 m/s stirbt der Fahrer")
	await frames(60)


func _check_player_thrown() -> void:
	print("Spieler auf dem Rad vom Auto getroffen")
	var riding = main.riding
	var w = riding.wheelers[0] if riding.wheelers.size() > 0 else null
	for cand in riding.wheelers:
		if is_instance_valid(cand) and cand.fallen == 0.0:
			w = cand
			break
	ok(w != null, "ein Rad zum Fahren")
	if w == null:
		return
	main.player.global_position = w.global_position + Vector3(0.9, 0.05, 0.2)
	await frames(2)
	riding.mount(w)
	ok(riding.mounted == w, "Spieler sitzt auf dem Rad")
	await frames(5)
	var pos0: Vector3 = w.global_position
	var open_dir = free_dir(pos0)
	riding.throw_rider(open_dir * 8.0, 20.0)
	ok(riding.mounted == null, "der Stoß wirft den Spieler vom Rad")
	ok(main.player.active, "Spieler ist wieder handelnd (aktiv)")
	ok(main.player.standing_up > 1.0, "Aufstehzeit läuft (%.1f s)" % main.player.standing_up)
	ok(w.fallen > 0.0 and w.skid_velocity.length() > 3.0, "Rad liegt und rutscht weiter (%.1f m/s)" % w.skid_velocity.length())
	await frames(200)
	ok(w.skid_velocity.length() < 0.2, "Rad ist ausgerutscht (%.2f m/s)" % w.skid_velocity.length())
	ok(w.global_position.distance_to(pos0) > 2.5, "Rad ist ein Stück weiter gerutscht (%.1f m)" % w.global_position.distance_to(pos0))
	ok(main.player.standing_up <= 0.0, "Spieler ist wieder aufgestanden")
	main.player.global_position = w.global_position + Vector3(0.9, 0.05, 0.2)
	await frames(2)
	riding.mount(w)
	ok(riding.mounted == w and w.fallen == 0.0, "Rad lässt sich wieder aufheben und fahren")
	riding.dismount()
	# Schwacher Stoß wirft nicht ab
	main.player.global_position = w.global_position + Vector3(0.9, 0.05, 0.2)
	await frames(2)
	riding.mount(w)
	riding.throw_rider(Vector3(1.0, 0, 0), 5.0)
	ok(riding.mounted == w, "ein sanfter Stoß wirft nicht ab")
	riding.dismount()
	await frames(5)


## Der Weg über den Verkehr: ein Auto, das den Spieler auf dem Rad trifft, ruft `throw_rider` (`TrafficSystem._check_contacts`).
func _check_contact_path() -> void:
	print("Auto trifft den Spieler auf dem Rad (über den Verkehr)")
	var riding = main.riding
	var w = null
	for cand in riding.wheelers:
		if is_instance_valid(cand) and cand.fallen == 0.0:
			w = cand
			break
	ok(w != null, "ein Rad zum Fahren")
	if w == null:
		return
	main.player.global_position = w.global_position + Vector3(0.9, 0.05, 0.2)
	await frames(2)
	riding.mount(w)
	await frames(3)
	var fake = TrafficVeh.new()
	fake.id = 987654
	fake.kind = "car"
	fake.model = "klein"
	fake.hl = 1.965
	fake.hw = 0.95
	var f = -w.global_transform.basis.z
	fake.pos = Vector2(w.global_position.x, w.global_position.z) - Vector2(f.x, f.z) * 1.4
	fake.dir = Vector2(f.x, f.z).normalized()
	fake.speed = 9.0
	tr.sim.vehicles.append(fake)
	var stats_before: int = tr.stats["run_over"]
	tr._check_contacts()
	tr.sim.vehicles.erase(fake)
	ok(tr.stats["run_over"] == stats_before + 1, "der Verkehr meldet den Treffer")
	ok(riding.mounted == null, "der Spieler liegt nicht mehr auf dem Rad (wurde über den Verkehr abgeworfen)")
	await frames(250)
	main.player.global_position = w.global_position + Vector3(0.9, 0.05, 0.2)
	await frames(2)
	riding.mount(w)
	ok(riding.mounted == w, "danach wieder aufsteigen")
	riding.dismount()
	await frames(3)


## Misst Höhe, Tempo und Weg der Räder im Fall (jedes Bild).
func _sample(records: Array, bikes: Array) -> void:
	for j in bikes.size():
		var b = bikes[j]
		if is_instance_valid(b) and not b.is_settled:
			records[j]["max_y"] = maxf(records[j]["max_y"], b.global_position.y)
			records[j]["max_v"] = maxf(records[j]["max_v"], b.linear_velocity.length())
			records[j]["slid"] = maxf(records[j]["slid"], b.global_position.distance_to(records[j]["start"]))


## Zehn Abwürfe mit verschiedenem Tempo: jedes Rad bleibt liegen, fliegt nicht davon, liegt auf der Seite.
func _check_physics() -> void:
	print("Physik der Räder")
	var records: Array = []
	var bikes: Array = []
	for k in 10:
		if k == 5:
			# zweite Welle: die ersten Räder liegen schon (die Obergrenze für Räder im Fall gilt); bis dahin wird mitgemessen
			for i in 240:
				await physics_frame
				_sample(records, bikes)
		var kind = "bike" if k % 2 == 0 else "scooter"
		var body = spawn(kind, false)
		if body == null:
			continue
		await frames(1)
		body.veh.speed = 2.0 + float(k) * 0.9
		var d = Vector3(body.veh.dir.x, 0, body.veh.dir.y)
		var res = rs.knock_off(body, {"impulse": d.rotated(Vector3.UP, (float(k) - 5.0) * 0.4) * 2.0, "cause": "test"})
		if not bool(res["ok"]):
			continue
		var bike = res["bike"]
		var rec = {"speed": body.veh.speed if false else 2.0 + float(k) * 0.9, "age": -1.0, "rest": 0.0, "side": 9.0, "y": 0.0, "max_y": 0.0, "max_v": 0.0, "slid": 0.0, "start": bike.global_position}
		records.append(rec)
		bike.settled.connect(func(b) -> void:
			rec["age"] = b.age
			rec["rest"] = b.rest_time
			rec["side"] = b.lying_side()
			rec["y"] = b.global_position.y)
		bikes.append(bike)
	for i in 600:
		await physics_frame
		_sample(records, bikes)
		var all_done = true
		for r in records:
			if r["age"] < 0.0:
				all_done = false
		if all_done:
			break
	var n_settled = 0
	var n_rest = 0
	var n_lying = 0
	var worst_age = 0.0
	var worst_h = 0.0
	var worst_v = 0.0
	var worst_y = 0.0
	for r in records:
		if r["age"] >= 0.0:
			n_settled += 1
			worst_age = maxf(worst_age, r["age"])
			if r["rest"] >= RidersBalance.BIKE_SETTLE_TIME:
				n_rest += 1
			if r["side"] != 0.0:
				n_lying += 1
			worst_y = maxf(worst_y, absf(r["y"]))
		worst_h = maxf(worst_h, r["max_y"])
		worst_v = maxf(worst_v, r["max_v"])
	for r in records:
		print("    v0 %.1f  max_v %.1f  max_y %.2f  slid %.1f  age %.1f  rest %.1f  side %.0f" % [r["speed"], r["max_v"], r["max_y"], r["slid"], r["age"], r["rest"], r["side"]])
	print("  %d Abwürfe: liegen nach höchstens %.1f s, höchstes Tempo %.1f m/s, höchster Punkt %.2f m" % [records.size(), worst_age, worst_v, worst_h])
	ok(records.size() >= 8, "mindestens acht Abwürfe möglich (%d)" % records.size())
	ok(n_settled == records.size(), "alle Räder bleiben liegen (%d von %d)" % [n_settled, records.size()])
	ok(n_rest >= records.size() - 1, "fast alle liegen ruhig, nicht durch die Zeitgrenze (%d von %d)" % [n_rest, records.size()])
	ok(n_lying >= records.size() - 1, "fast alle liegen auf der Seite (%d von %d)" % [n_lying, records.size()])
	ok(worst_h < 2.5, "kein Rad fliegt davon (höchster Punkt %.2f m)" % worst_h)
	ok(worst_v < 14.0, "kein Rad wird zum Geschoss (höchstes Tempo %.1f m/s)" % worst_v)
	ok(worst_age < RidersBalance.BIKE_MAX_AGE, "alle liegen vor der Zeitgrenze von %.0f s (%.1f s)" % [RidersBalance.BIKE_MAX_AGE, worst_age])
	await frames(30)


## Die Richtung (waagerecht), in der vom Punkt aus am meisten Platz ist.
func free_dir(p: Vector3) -> Vector3:
	var best = Vector3.RIGHT
	var best_d = -1.0
	var space = main.get_world_3d().direct_space_state
	for i in 16:
		var a = TAU * float(i) / 16.0
		var d = Vector3(cos(a), 0, sin(a))
		var q = PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.15, 0), p + Vector3(0, 0.15, 0) + d * 14.0, 1 | 4)
		var h = space.intersect_ray(q)
		var dist = 14.0 if h.is_empty() else p.distance_to(h["position"])
		if dist > best_d:
			best_d = dist
			best = d
	return best


func _check_cheats() -> void:
	print("Testmenü")
	var entries: Array = []
	var places: Array = []
	var add = func(group: String, text: String, action: Callable, _all := false) -> void:
		entries.append([group, text, action])
	var place = func(text: String, _pos) -> void:
		places.append(text)
	ev.send("cheats_collect", {"add": add, "place": place})
	var rows = entries.filter(func(e: Array) -> bool: return e[0] == "Zweiräder")
	ok(rows.size() >= 3, "Gruppe „Zweiräder“ mit %d Einträgen" % rows.size())
	var before: int = tr.sim.count_kind(["bike", "scooter"])
	for r in rows:
		if String(r[1]).begins_with("Radfahrer"):
			var msg: String = r[2].call()
			ok(msg.begins_with("Radfahrer auf der Straße"), "Knopf „Radfahrer vor dir erzeugen“: %s" % msg.substr(0, 40))
		elif String(r[1]).begins_with("Roller"):
			var msg2: String = r[2].call()
			ok(msg2.begins_with("Roller-Fahrer auf der Straße"), "Knopf „Roller-Fahrer vor dir erzeugen“: %s" % msg2.substr(0, 40))
	ok(tr.sim.count_kind(["bike", "scooter"]) >= before + 2, "beide Fahrer stehen im Verkehr")
	await frames(3)          # die neuen Körper stehen erst nach dem ersten Physikbild an ihrem Platz
	for r in rows:
		if String(r[1]).begins_with("Nächsten"):
			var msg3: String = r[2].call()
			ok(msg3 == "Fahrer abgeworfen", "Knopf „Nächsten Fahrer vom Rad werfen“: %s" % msg3)
	await frames(30)


## Ist das System aus (Schalter `ENABLED` bzw. einzelne Teile), fährt der Fahrer im Verkehr wie vorher: kein Hinweis, kein Abwurf.
func _check_switches() -> void:
	print("Schalter")
	var body: Node = spawn("bike")
	if body == null:
		ok(false, "Radfahrer für die Schalterprobe gesetzt")
		return
	await frames(3)
	face(body)
	await frames(2)
	var veh: TrafficVeh = body.veh
	rs.enabled = false
	ok(rs.hint_for(body, main.player) == "", "System aus: kein Hinweis")
	ok(rs.pull_rider(body, main.player).is_empty(), "System aus: Ziehen tut nichts")
	body.take_punch(Vector3(0, 0.2, -1).normalized(), 22.0, main.player.global_position)
	var o: Dictionary = body.take_shot(Vector3(0, 0, -1), 40.0, main.player.global_position, body.global_position + Vector3(0, 1.5, 0), {})
	ok(o.is_empty(), "System aus: Schuss wird nicht übernommen")
	ok(tr.sim.vehicles.has(veh), "System aus: der Fahrer bleibt im Verkehr")
	rs.enabled = true
	ok(rs.hint_for(body, main.player) != "", "System an: der Hinweis ist wieder da")
	await frames(10)


## Randfälle: doppelter Abwurf, Treffer mitten im Abwurf, Spieler weit weg, Neues Spiel, Spielstand, Abwurf des Spielers ohne System.
func _check_edges() -> void:
	print("Randfälle")
	var pl = main.player
	# 1. Dasselbe Rad zweimal: der zweite Aufruf tut nichts, der leere Körper nimmt nichts mehr an
	var b1 = spawn("bike")
	await frames(2)
	ok(b1 != null, "Radfahrer für den Doppelabwurf")
	if b1 != null:
		var r1: Dictionary = rs.knock_off(b1, {"cause": "test"})
		ok(bool(r1["ok"]), "erster Abwurf gelingt")
		var n_bikes = get_nodes_in_group("fallen_bikes").size()
		var n_riders: int = rs.riders.size()
		var r2: Dictionary = rs.knock_off(b1, {"cause": "test"})
		ok(not bool(r2["ok"]), "zweiter Abwurf desselben Körpers tut nichts")
		ok(get_nodes_in_group("fallen_bikes").size() == n_bikes and rs.riders.size() == n_riders, "kein zweites Rad, kein zweiter Fahrer")
		ok(not b1.has_rider() and b1.interact_hint(pl) == "", "der leere Körper bietet nichts an")
		b1.take_punch(Vector3(0, 0.2, -1), 20.0, pl.global_position)
		ok(b1.take_shot(Vector3(0, 0, -1), 50.0, pl.global_position, b1.global_position + Vector3(0, 1.4, 0), {}).is_empty(), "der leere Körper nimmt keinen Schuss an")
		ok(rs.riders.size() == n_riders, "Schlag und Schuss auf den leeren Körper ändern nichts")
	ok(not bool(rs.knock_off(null, {})["ok"]), "knock_off(null) tut nichts")
	rs.punch_rider(null, Vector3.FORWARD, 10.0, Vector3.ZERO)
	ok(rs.shoot_rider(null, Vector3.FORWARD, 10.0, Vector3.ZERO, Vector3.ZERO).is_empty(), "shoot_rider(null) tut nichts")
	await frames(30)
	# 2. Ein zweiter Treffer gleich nach dem Abwurf (in den zwei Bildern vor der Ragdoll): kein Doppelstart, kein Fehler
	var b2 = spawn("scooter", false)
	await frames(2)
	if b2 != null:
		var r: Dictionary = rs.knock_off(b2, {"cause": "test", "impulse": Vector3(2, 0, 0)})
		var ped = r["ped"]
		ped.take_hit(Vector3(1, 0.2, 0), 80.0, pl.global_position)
		await frames(10)
		ok(is_instance_valid(ped), "Fahrer lebt als Knoten nach dem Doppeltreffer")
		await frames(200)
		var st: int = ped.state if is_instance_valid(ped) else -1
		ok(st == PedC.State.KO or st == PedC.State.DEAD or st == PedC.State.GETUP or st == PedC.State.RAGDOLL or st == -1 or ped.health > 0.0,
				"Fahrer nach dem Doppeltreffer in gültigem Zustand (%d)" % st)
	else:
		ok(false, "Roller-Fahrer für den Doppeltreffer")
	# 2b. Jemand anderes gibt den Fahrer oder das liegende Rad frei: die Listen erholen sich, kein Skriptfehler
	var bf = spawn("bike", false)
	await frames(2)
	if bf != null:
		var rf: Dictionary = rs.knock_off(bf, {"cause": "test", "impulse": Vector3(2, 0, 0)})
		await frames(4)
		(rf["ped"] as Node).free()
		var n_landed: int = rs.landed.size()
		for i in 600:
			await physics_frame
			if rs.landed.size() > n_landed:
				break
		if rs.landed.size() > n_landed:
			var lt = rs.landed[rs.landed.size() - 1]["two"]
			main.riding.wheelers.erase(lt)
			lt.free()
		await frames(70)
		var bad := 0
		for e in rs.riders:
			if not is_instance_valid(e["ped"]):
				bad += 1
		for l in rs.landed:
			if not is_instance_valid(l["two"]):
				bad += 1
		ok(bad == 0 and rs.landed.size() <= n_landed, "freigegebene Fahrer und Räder stehen nicht mehr in den Listen (%d übrig)" % bad)
	else:
		ok(false, "Radfahrer für die Freigabeprobe")
	# 3. Spieler weit weg: Fahrer und Räder werden aufgeräumt, nichts hängt
	for k in 3:
		var bx = spawn("bike" if k % 2 == 0 else "scooter", false)
		await frames(2)
		if bx != null:
			rs.knock_off(bx, {"cause": "test", "impulse": Vector3(3, 0, 1)})
	await frames(40)
	var home: Vector3 = pl.global_position
	var away := Vector3(130.0 if home.x < 0.0 else -130.0, 0.0, 0.0)
	pl.global_position = home + away
	pl.velocity = Vector3.ZERO
	var waited := 0
	while waited < 60 * 14 and not (rs.riders.is_empty() and rs.landed.is_empty() and rs.bikes.is_empty()):
		await frames(30)
		waited += 30
	print("  aufgeräumt nach %.1f s" % (waited / 60.0))
	ok(rs.riders.is_empty(), "weit weg: keine Fahrer mehr in der Liste (%d)" % rs.riders.size())
	ok(rs.landed.is_empty() and rs.bikes.is_empty(), "weit weg: keine liegenden Räder in den Listen (%d, %d)" % [rs.landed.size(), rs.bikes.size()])
	var left = 0
	for n in get_nodes_in_group("fallen_bikes"):
		if not (n as Node).is_queued_for_deletion():
			left += 1
	ok(left == 0, "weit weg: keine Starrkörper-Räder mehr in der Welt (%d)" % left)
	pl.global_position = home
	pl.velocity = Vector3.ZERO
	await frames(5)
	# 4. Spielstand: Zähler hin und zurück (auch als JSON), kaputte Daten stören nicht
	var keep_stats: Dictionary = rs.stats.duplicate()
	rs.stats["pulled"] = 7
	rs.stats["killed"] = 3
	var saved: Dictionary = rs._save_section()
	var back = JSON.parse_string(JSON.stringify(saved))
	rs._reset_section()
	ok(int(rs.stats["pulled"]) == 0, "Abschnitt zurückgesetzt")
	rs._load_section(back)
	ok(int(rs.stats["pulled"]) == 7 and int(rs.stats["killed"]) == 3, "Zähler kommen aus dem Spielstand zurück")
	rs._load_section({})
	ok(int(rs.stats["pulled"]) == 7, "leerer Abschnitt ändert nichts")
	rs._load_section({"pulled": "kaputt", "killed": 2.0})
	ok(int(rs.stats["pulled"]) == 0 and int(rs.stats["killed"]) == 2, "Text und Kommazahl im Spielstand werden zu Ganzzahlen")
	rs._load_section(keep_stats)          # die Zähler der Probe zurück (die Sauberkeitsprobe liest sie)
	# 6. Ohne das System bleibt der Abwurf des Spielers aus (keine Änderung am alten Verkehr)
	var riding = main.riding
	var w = null
	for cand in riding.wheelers:
		if is_instance_valid(cand) and cand.fallen == 0.0:
			w = cand
			break
	if w != null:
		pl.global_position = w.global_position + Vector3(0.9, 0.05, 0.2)
		await frames(2)
		riding.mount(w)
		rs.remove_from_group("riders_handler")
		riding.throw_rider(Vector3(8, 0, 0), 20.0)
		ok(riding.mounted == w, "ohne Gruppe riders_handler wirft der Verkehr den Spieler nicht ab")
		rs.add_to_group("riders_handler")
		riding.throw_rider(Vector3(8, 0, 0), 20.0)
		ok(riding.mounted == null, "mit dem System wirft er ihn ab")
		await frames(200)
	else:
		ok(false, "ein Rad für die Abwurfprobe ohne System")


## Neues Spiel (F9) mitten im Abwurf: Zähler weg, nichts bricht, später wird aufgeräumt. Läuft nach der Sauberkeitsprobe (die Zähler braucht).
func _check_new_game() -> void:
	print("Neues Spiel")
	var pl = main.player
	var b3 = spawn("bike", false)
	await frames(2)
	if b3 != null:
		rs.knock_off(b3, {"cause": "test", "impulse": Vector3(2, 0, 0)})
	await frames(5)
	ev.clear_history()
	main.get_node("/root/GameState").new_game()
	await frames(5)
	ok(int(rs.stats["bikes_down"]) == 0, "Neues Spiel: Zähler auf null")
	await frames(150)
	ok(is_instance_valid(pl) and rs.is_inside_tree(), "Neues Spiel: Spieler und System leben")


var _menu_items: Array = []


## Ersatz für die Eintragsfunktionen des Testmenüs (gleiche Form wie `CheatSystem.add_entry`).
func _fake_add(_group: String, label: String, _action: Callable, _close := true) -> void:
	_menu_items.append(label)


func _fake_place(label: String, _target: Node) -> void:
	_menu_items.append(label)


## Mit fehlenden Systemen (`-- --systems=riders|traffic|none|traffic,riders ...` mit `--only=lonely`): nichts bricht, der Verkehr bleibt wie er war.
func _check_lonely() -> void:
	print("Einsam: Systeme traffic=%s riders=%s" % [str(tr != null), str(rs != null)])
	await frames(90)
	var pl = main.player
	ok(pl != null, "Spieler da")
	ev.clear_history()
	# Ereignisse, die andere Systeme senden, dürfen nichts brechen
	ev.send("rider_rammed", {})
	ev.send("rider_rammed", {"body": null, "velocity": Vector3.ZERO})
	_menu_items.clear()
	var items: Array = _menu_items
	ev.send("cheats_collect", {"add": Callable(self, "_fake_add"), "place": Callable(self, "_fake_place")})
	if rs != null and rs.enabled:
		ok(items.size() >= 3, "Testmenü-Einträge kommen auch ohne Verkehr (%d)" % items.size())
		ok(rs.spawn_rider("bike", pl.global_position + Vector3(0, 0, -8)) == null or tr != null, "ohne Verkehr gibt spawn_rider nichts zurück")
		ok(rs.nearest_rider(pl.global_position) == null or tr != null, "ohne Verkehr gibt es keinen nächsten Fahrer")
		ok(rs.hint_for(null, pl) == "", "hint_for(null) ist leer")
		ok(not bool(rs.knock_off(null, {})["ok"]), "knock_off(null) tut nichts")
		var msg: String = rs._cheat_spawn("bike")
		ok(msg != "", "Knopf Radfahrer erzeugen antwortet auch ohne Verkehr: '%s'" % msg)
	else:
		ok(items.is_empty(), "ohne riders keine Einträge im Testmenü")
	if tr != null and tr.enabled:
		var body = null
		for n in get_nodes_in_group("traffic_vehicles"):
			if n.has_method("has_rider") and n.has_rider():
				body = n
				break
		ok(body != null, "ein Zweirad mit Fahrer im Verkehr")
		if body != null:
			face(body)
			await frames(3)
			var h: String = body.interact_hint(pl)
			if rs != null and rs.enabled:
				ok(h == "E  Runterziehen", "mit riders: Hinweis '%s'" % h)
				var res: Dictionary = rs.pull_rider(body, pl)
				ok(bool(res.get("ok", false)), "mit riders: Ziehen gelingt auch ohne crime und cheats")
			else:
				ok(h == "", "ohne riders: kein Hinweis")
				body.interact(pl)
				body.take_punch(Vector3(0, 0.2, -1), 20.0, pl.global_position)
				ok(body.take_shot(Vector3(0, 0, -1), 50.0, pl.global_position, body.global_position + Vector3(0, 1.4, 0), {}).is_empty(), "ohne riders: Schuss wird nicht übernommen")
				ok(tr.sim.vehicles.has(body.veh), "ohne riders: der Fahrer bleibt im Verkehr")
		# Verkehr trifft den Spieler auf dem Rad
		var riding = main.riding
		var w = null
		for cand in riding.wheelers:
			if is_instance_valid(cand) and cand.fallen == 0.0:
				w = cand
				break
		if w != null:
			pl.global_position = w.global_position + Vector3(0.9, 0.05, 0.2)
			await frames(2)
			riding.mount(w)
			await frames(2)
			riding.throw_rider(Vector3(8, 0, 0), 20.0)
			if rs != null and rs.enabled:
				ok(riding.mounted == null, "mit riders: Spieler wird abgeworfen")
			else:
				ok(riding.mounted == w, "ohne riders: kein Abwurf des Spielers")
				riding.dismount()
			await frames(30)
	await frames(120)


## Dauerprobe (nur mit `--only=soak`): zwei Minuten lang jede Sekunde ein Fahrer im Verkehr, der gleich abgeworfen wird; zählt
## hängende Verweise und die Obergrenzen. Skriptfehler stehen im Protokoll („SCRIPT ERROR“).
func _check_soak() -> void:
	print("Dauerprobe")
	var max_riders := 0
	var max_bikes := 0
	var thrown := 0
	for sec in 120:
		var b = spawn("bike" if sec % 2 == 0 else "scooter", sec % 3 != 0)
		if b != null:
			await frames(2)
			if is_instance_valid(b) and b.has_method("has_rider") and b.has_rider():
				var r: Dictionary = rs.knock_off(b, {"impulse": Vector3(1, 0, 0) * (2.0 + sec % 5), "cause": "test"})
				if bool(r["ok"]):
					thrown += 1
		await frames(58)
		max_riders = maxi(max_riders, rs.riders.size())
		max_bikes = maxi(max_bikes, rs.landed.size() + get_nodes_in_group("fallen_bikes").size())
		if sec % 20 == 10:
			# der Spieler geht ein Stück, damit Aufräumen und Nachladen des Verkehrs mitlaufen
			main.player.global_position += Vector3(25, 0, 0)
	print("  Abwürfe %d, höchstens %d Fahrer und %d Räder gleichzeitig" % [thrown, max_riders, max_bikes])
	ok(thrown >= 60, "viele Abwürfe gelungen (%d)" % thrown)
	ok(max_riders <= 12, "Fahrer bleiben unter der Grenze (%d)" % max_riders)
	ok(max_bikes <= 14, "Räder bleiben unter der Grenze (%d)" % max_bikes)
	var live := 0
	for e in rs.riders:
		if not is_instance_valid(e["ped"]):
			live += 1
	ok(live == 0, "keine hängenden Verweise")
	ok(tr.sim.overlaps(0.05) == 0, "keine Überlappung im Verkehr")


func _check_hygiene() -> void:
	print("Sauberkeit")
	await frames(120)
	var bad = 0
	for id in tr.bodies:
		if not is_instance_valid(tr.bodies[id]):
			bad += 1
	ok(bad == 0, "keine hängenden Verweise in den Körpern des Verkehrs")
	var dangling = 0
	for v: TrafficVeh in tr.sim.vehicles:
		if v.node != null and not is_instance_valid(v.node):
			dangling += 1
	ok(dangling == 0, "kein Fahrzeug der Rechnung zeigt auf einen freigegebenen Körper")
	var orphans = 0
	for n in get_nodes_in_group("traffic_vehicles"):
		if not (n as Node).is_queued_for_deletion():
			var id2: int = (n as Object).get("veh").id if (n as Object).get("veh") != null else -1
			if not tr.bodies.has(id2):
				orphans += 1
	ok(orphans == 0, "kein Verkehrskörper ohne Eintrag im System (%d)" % orphans)
	var live_riders = 0
	for e in rs.riders:
		if not is_instance_valid(e["ped"]):
			live_riders += 1
	ok(live_riders == 0, "keine hängenden Verweise bei den abgeworfenen Fahrern")
	ok(tr.sim.overlaps(0.05) == 0, "keine Überlappung im Verkehr")
	# Aufräumen: weit weg vom Spieler verschwinden Fahrer und liegende Räder
	var riders_before: int = rs.riders.size()
	var landed_before: int = rs.landed.size()
	main.player.global_position = Vector3(190.0, 1.0, 190.0)
	main.player.velocity = Vector3.ZERO
	await frames(180)
	ok(rs.riders.size() == 0 and rs.landed.size() == 0, "weit vom Spieler weg wird aufgeräumt: Fahrer %d → %d, Räder %d → %d" % [riders_before, rs.riders.size(), landed_before, rs.landed.size()])
	var stale := 0
	for w in main.riding.wheelers:
		if not is_instance_valid(w):
			stale += 1
	ok(stale == 0, "Riding.wheelers enthält keine freigegebenen Räder")
	# Spielstand
	var d: Dictionary = rs._save_section()
	ok(int(d["pulled"]) >= 1 and int(d["bikes_down"]) >= 3, "Zähler im Spielstand: gezogen %d, Räder gestürzt %d" % [int(d["pulled"]), int(d["bikes_down"])])


## Strang riders2: kein Doppel-Fahrer beim Abschuss, Gänge des Fahrrads, Loskommen an einer Laterne.
func _check_riders2() -> void:
	print("riders2: ein Fahrer, nicht zwei")
	var body: Node = spawn("bike")
	ok(body != null and body.has_rider(), "Radfahrer für den Abschuss")
	if body != null:
		var res: Dictionary = rs.knock_off(body, {"cause": "shot", "zone": "torso", "damage": 12.0, "impulse": Vector3(1, 0, 0)})
		ok(bool(res["ok"]), "Fahrer abgeworfen")
		var bike = res["bike"]
		# sofort, im selben Bild: auf dem Rad sitzt niemand mehr
		var sitting: Node = bike.two.find_child("Skeleton3D", true, false) if bike != null and bike.two != null else null
		ok(bike != null and bike.two != null and bike.two.rider == null and sitting == null, "auf dem Rad sitzt sofort niemand mehr")
		var ped = res["ped"]
		await frames(1)
		ok(not ped.visible, "der Passant erscheint erst mit der Ragdoll (kein Standbild neben dem Rad)")
		await frames(4)
		ok(ped.visible, "Passant ist sichtbar, sobald er fällt")
		var figures := 0
		for f in get_nodes_in_group("pedestrians"):
			if f == ped:
				figures += 1
		ok(figures == 1, "genau eine Figur für den Fahrer (%d)" % figures)
		await frames(240)
		# nach dem Liegenbleiben ist das Rad leer
		var empty := true
		for w in main.riding.wheelers:
			if is_instance_valid(w) and w.rider != null and w.rider.visible and not w.mounted:
				empty = false
		ok(empty, "kein liegendes Rad trägt einen Fahrer")
	print("riders2: Gänge")
	var tw = null
	for cand in main.riding.wheelers:
		if is_instance_valid(cand) and cand.kind == "bike" and cand.fallen == 0.0 and not cand.mounted:
			tw = cand
			break
	ok(tw != null, "ein Fahrrad für die Gänge")
	if tw == null:
		return
	ok(tw.gear == 2, "Standardgang ist 2")
	var prev_dev := 0.0
	var prev_max := 0.0
	var mono := true
	var cad_ok := true
	for g in range(1, tw.GEARS.size() + 1):
		tw.gear = g
		var dev: float = tw.gear_development()
		var mx: float = tw.gear_max_speed()
		if dev <= prev_dev or mx <= prev_max:
			mono = false
		var cad: float = tw.cadence_at(mx)
		if cad > 1.6 or cad < 0.8:
			cad_ok = false
		prev_dev = dev
		prev_max = mx
		print("    Gang %d: %.1f m je Tritt, Höchsttempo %.0f km/h, %.2f Tritte/s bei Höchsttempo" % [g, dev, mx * 3.6, cad])
	ok(mono, "höherer Gang: längere Übersetzung und höheres Höchsttempo")
	ok(cad_ok, "bei Höchsttempo 0,8 bis 1,6 Tritte pro Sekunde in jedem Gang")
	ok(tw.cadence_at(5.0) > 0.0 and tw.cadence_at(5.0) < 1.6, "Gang 5 tritt bei 18 km/h entspannt (%.2f Tritte/s)" % tw.cadence_at(5.0))
	tw.gear = 5
	var slow_5: float = tw.cadence_at(5.0)
	tw.gear = 2
	ok(tw.cadence_at(5.0) > slow_5, "niedriger Gang tritt bei gleichem Tempo schneller")
	# Anfahren: Gang 1 ist nach 2 s schneller als Gang 5, Gang 5 am Ende schneller
	var res_speed := {}
	var home: Transform3D = tw.global_transform
	for g in [1, 5]:
		tw.gear = g
		tw.speed = 0.0
		tw.input_throttle = 1.0
		tw.input_steer = 0.0
		for i in 1200:
			tw.step(1.0 / 60.0)
			if i % 5 == 0:
				tw.global_transform = home          # frei im Raum: immer wieder an den Start (höchstens 1 m Fahrt), damit keine Hauswand im Weg steht
				await physics_frame
			if i == 119:
				res_speed[str(g) + "a"] = tw.speed
		res_speed[str(g) + "b"] = tw.speed
		tw.input_throttle = 0.0
		tw.speed = 0.0
		tw.global_transform = home
		await frames(2)
	ok(res_speed["1a"] > res_speed["5a"], "Gang 1 zieht schneller an (%.1f gegen %.1f m/s nach 2 s)" % [res_speed["1a"], res_speed["5a"]])
	ok(res_speed["5b"] > res_speed["1b"] + 3.0, "Gang 5 erreicht mehr Höchsttempo (%.1f gegen %.1f m/s)" % [res_speed["5b"], res_speed["1b"]])
	tw.gear = 2
	main.riding.mount(tw)
	ok(main.riding.shift_gear(1) == 3 and main.riding.shift_gear(-1) == 2, "Umschalten hoch und runter")
	tw.gear = 5
	ok(main.riding.shift_gear(1) == 5, "über Gang 5 geht es nicht")
	tw.gear = 1
	ok(main.riding.shift_gear(-1) == 1, "unter Gang 1 geht es nicht")
	ok(main.riding.speed_text().begins_with("Gang 1/5"), "Anzeige nennt den Gang: %s" % main.riding.speed_text())
	var heard: int = main.riding.ring_bell()
	ok(heard >= 0, "Klingel auf dem Rad geht (%d Passanten gehört)" % heard)
	ok(main.riding.ring_bell() == -1, "zweimal sofort klingeln: die Pause greift")
	main.riding.dismount()
	ok(main.riding.ring_bell() == -1, "ohne Rad klingelt nichts")
	tw.gear = 2
	print("Ein leeres Rad ist kein unsichtbarer Mensch")
	await frames(3)
	for h: float in [0.5, 0.95, 1.2, 1.5]:
		var at: Vector3 = tw.global_transform * Vector3(0.0, h, 0.12)
		var across: Vector3 = tw.global_transform.basis.x
		var got: Dictionary = ShotC.cast(main.get_world_3d().direct_space_state, at - across * 0.45, across, 0.9, [main.player.get_rid()])
		ok((not got.is_empty() and got["collider"] == tw) == (h < 1.06), "Schuss quer in %.2f m Höhe %s" % [h, "trifft das Rad" if h < 1.06 else "geht über das leere Rad hinweg"])
	print("riders2: an der Laterne loskommen")
	for variant in ["gas", "lenken", "zurueck", "wand rechts", "wand links"]:
		var lamp := StaticBody3D.new()
		lamp.collision_layer = 1
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.14
		cyl.height = 4.0
		cs.shape = cyl
		lamp.add_child(cs)
		main.add_child(lamp)
		var base: Transform3D = tw.global_transform
		var fwd: Vector3 = -base.basis.z
		if String(variant).begins_with("wand"):              # daneben eine Wand, wie bei Laternen vor einem parkenden Wagen: zur freien Seite
			var ws := CollisionShape3D.new()
			ws.shape = BoxShape3D.new()
			ws.shape.size = Vector3(0.3, 4.0, 3.0)
			lamp.add_child(ws)
			ws.position = Vector3(0.62 if variant == "wand rechts" else -0.62, 0, 0.2)
			lamp.global_transform.basis = base.basis
			tw.global_position.y += 40.0                      # weg von allem, was dort zufällig steht
			base.origin.y += 40.0
			var deck := CollisionShape3D.new()
			deck.shape = BoxShape3D.new()
			deck.shape.size = Vector3(12, 1, 12)
			lamp.add_child(deck)
			deck.position = Vector3(0, -2.5, 0)
		lamp.global_position = base.origin + fwd * 1.05 + Vector3(0, 2.0, 0)
		tw.velocity = Vector3.ZERO
		tw.speed = 0.0
		tw.input_steer = 0.0
		tw.input_throttle = 0.0
		await frames(3)
		var start: Vector3 = tw.global_position
		var lamp_pos: Vector3 = lamp.global_position
		var t_free := -1.0
		for i in 150:
			match variant:
				"gas", "wand rechts", "wand links":
					tw.input_throttle = 1.0
				"lenken":
					tw.input_throttle = 1.0
					tw.input_steer = 1.0
				"zurueck":
					tw.input_throttle = -1.0
			tw.step(1.0 / 60.0)
			await physics_frame
			var away := Vector2(tw.global_position.x - lamp_pos.x, tw.global_position.z - lamp_pos.z).length()
			var moved := Vector2(tw.global_position.x - start.x, tw.global_position.z - start.z).length()
			if i % 15 == 0 and OS.get_environment("R2DBG") != "":
				print("      ", variant, " t=", i, " moved=", snappedf(moved, 0.01), " away=", snappedf(away, 0.01), " v=", snappedf(tw.speed, 0.01), " stuck=", snappedf(tw.stuck_time, 0.01), " yaw=", snappedf(tw.rotation.y, 0.01), " n=", tw._wall_normal)
			var done: bool = (moved > 0.5 and tw.speed > 1.0 and tw._wall_normal == Vector3.ZERO and tw.stuck_time < 0.05) if variant != "zurueck" else moved > 0.7
			if done and t_free < 0.0:
				t_free = float(i + 1) / 60.0
				break
		ok(t_free > 0.0 and t_free <= 2.0, "%s: an der Laterne in %.2f s losgekommen (höchstens 2 s)" % [variant, t_free])
		tw.input_throttle = 0.0
		tw.input_steer = 0.0
		lamp.queue_free()
		tw.global_position = start
		tw.global_transform = base
		tw.stuck_time = 0.0
		tw.back = 0.0
		await frames(2)


## riders3: Absteigen nie in Mast, Pfosten oder Baum (Mast links, rechts, vor, hinter dem Rad und alle vier zugleich).
func _check_masts() -> void:
	print("riders3: Absteigen am Mast")
	var riding = main.riding
	for kind in ["bike", "scooter"]:
		var tw = null
		for cand in riding.wheelers:
			if is_instance_valid(cand) and cand.kind == kind and cand.fallen == 0.0 and not cand.mounted:
				tw = cand
				break
		if tw == null:
			ok(false, "%s: Fahrzeug zum Absteigen gefunden" % kind)
			continue
		var base: Transform3D = tw.global_transform
		for variant in ["links", "rechts", "vorn", "hinten", "alle"]:
			var offs: Array[Vector3] = []
			match variant:
				"links":
					offs = [Vector3(-0.9, 0, 0)]
				"rechts":
					offs = [Vector3(0.9, 0, 0)]
				"vorn":
					offs = [Vector3(0, 0, -1.0)]
				"hinten":
					offs = [Vector3(0, 0, 1.0)]
				"alle":
					offs = [Vector3(-0.9, 0, 0), Vector3(0.9, 0, 0), Vector3(0, 0, -1.0), Vector3(0, 0, 1.0)]
			var masts: Array = []
			var poles: Array[Vector3] = []
			for o in offs:
				var m := StaticBody3D.new()
				m.collision_layer = 1
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.2
				cyl.height = 4.0
				cs.shape = cyl
				m.add_child(cs)
				main.add_child(m)
				m.global_position = base * o + Vector3(0, 2.0, 0)
				masts.append(m)
				poles.append(m.global_position)
			await frames(3)
			riding.mount(tw)
			await frames(2)
			var spot: Vector3 = riding.dismount()
			await frames(3)
			var min_d := 99.0
			for pp in poles:
				min_d = minf(min_d, Vector2(spot.x - pp.x, spot.z - pp.z).length())
			ok(min_d >= 0.34 + 0.2 - 0.02, "%s, Mast %s: Spieler steht frei (%.2f m vom Mast)" % [kind, variant, min_d])
			ok(main.player.active and spot.distance_to(tw.global_position) < 4.5, "%s, Mast %s: Spieler ist wieder aktiv und nah am Rad" % [kind, variant])
			for m in masts:
				m.queue_free()
			main.player.global_position = base.origin + Vector3(0, 0.1, 3.0)
			tw.global_transform = base
			await frames(2)


## riders3: Testmenü-Einträge für Gänge, Gänge der Radfahrer im Verkehr, Bremsquietschen, Lenken bei Tempo.
func _check_riders3() -> void:
	print("riders3: Testmenü, KI-Radler, Gefühl")
	var entries: Array = []
	var add = func(group: String, text: String, action: Callable, _all := false) -> void:
		entries.append([group, text, action])
	ev.send("cheats_collect", {"add": add, "place": func(_t: String, _p) -> void: pass})
	var up: Callable
	var down: Callable
	var test: Callable
	for e in entries:
		if e[0] == "Zweiräder":
			if String(e[1]).begins_with("Gang höher"):
				up = e[2]
			elif String(e[1]).begins_with("Gang tiefer"):
				down = e[2]
			elif String(e[1]).begins_with("Rad mit Gängen"):
				test = e[2]
	ok(up.is_valid() and down.is_valid() and test.is_valid(), "drei Einträge für Gänge im Testmenü")
	if not test.is_valid():
		return
	var riding = main.riding
	if riding.mounted != null:
		riding.dismount()
	ok(String(up.call()).begins_with("Erst aufs"), "Gang höher ohne Rad sagt, was fehlt")
	var msg: String = test.call()
	ok(riding.mounted != null and msg.begins_with("Gang"), "„Rad mit Gängen testen“ setzt aufs Rad: %s" % msg)
	var g0: int = riding.mounted.gear
	up.call()
	ok(riding.mounted.gear == mini(g0 + 1, 5), "Gang höher wirkt")
	down.call()
	down.call()
	ok(riding.mounted.gear == maxi(g0 - 1, 1), "Gang tiefer wirkt")
	# Lenken: bei Tempo schlägt der Lenker weniger ein, und kein Sturz ohne Zusammenstoß
	var tw = riding.mounted
	var crashes := [0]
	var cb := func(_i: float, _c: Object) -> void: crashes[0] += 1
	tw.crashed.connect(cb)
	riding.set_physics_process(false)          # sonst überschreibt die Eingabe den Lenker
	tw.speed = 0.0
	tw.input_steer = 1.0
	for i in 30:
		tw.step(1.0 / 60.0)
	var steer_slow: float = absf(tw.steer)
	tw.speed = 8.0
	tw.input_throttle = 1.0
	for i in 20:
		tw.speed = 8.0
		tw.step(1.0 / 60.0)
		await physics_frame
	ok(absf(tw.steer) < steer_slow * 0.6 and absf(tw.steer) > 0.05, "bei 29 km/h schlägt der Lenker weniger ein (%.2f gegen %.2f)" % [absf(tw.steer), steer_slow])
	ok(crashes[0] == 0 and tw.fallen == 0.0 and riding.mounted == tw, "hartes Lenken bei Tempo wirft nicht um")
	tw.crashed.disconnect(cb)
	riding.set_physics_process(true)
	tw.input_steer = 0.0
	tw.input_throttle = 0.0
	riding.dismount()
	# Radler im Verkehr: fester Gang, Tempo 20 bis 30 km/h, Kurbel steht im Stand
	var b: Node = spawn("bike", false)
	var tries := 0
	while b != null and b.veh.kind != "bike" and tries < 8:
		b = spawn("bike", false)
		tries += 1
	ok(b != null and b.veh.kind == "bike", "Fahrrad im Verkehr")
	if b != null and b.veh.kind == "bike":
		ok(b.veh.gear >= 2 and b.veh.gear <= 4, "fester Gang (%d)" % b.veh.gear)
		var kmh: float = tr.sim._cruise(b.veh) * 3.6 / tr.sim.speed_scale
		ok(kmh >= 18.5 and kmh <= 31.5, "Reisetempo %.1f km/h passt zum Gang" % kmh)
		var two = b.two_wheeler()
		ok(two != null and two.gear == b.veh.gear, "Modell fährt im selben Gang")
		b.veh.speed = 0.0
		b.veh.braking = false
		await frames(3)
		var a0: float = two._crank_angle
		await frames(10)
		ok(is_equal_approx(two._crank_angle, a0), "Kurbel steht im Stand")
	ok(riding._squeal_stream().data.size() > 1000 and riding._squeal_stream().data.size() < 40000, "Quietschen ist eine kleine Datei (%d Byte)" % riding._squeal_stream().data.size())

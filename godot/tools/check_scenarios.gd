extends SceneTree
## Szenarien über alle Systeme (Auftrag 55, Strang „qa“): Das ganze Spiel läuft mit allen Systemen, und feste Abläufe, die mehrere
## Systeme zugleich berühren, werden mit Zahlen geprüft. Ohne Bild, endet immer mit quit(). Skriptfehler zählt der Wrapper
## `tools/check_scenarios.sh` im Protokoll (das Skript selbst sieht sie nicht).
##   godot --headless --path godot --script tools/check_scenarios.gd [-- --nur=<Teil,Teil>] [--wiederholungen=10]
## Teile: autoraub, ueberfahren, bahn, zweirad, waffen, laeden, tod, neuesspiel, speichern, lecks
## Die Prüfer (`tools/qa_audit.gd`) laufen alle 20 Bilder mit: keine NaN/INF in Lagen, keine Passanten unter dem Boden, nichts länger
## als 60 Spielsekunden im Zwischenzustand, Spieler nie zugleich im Auto und auf dem Rad.

const Audit = preload("res://tools/qa_audit.gd")
const FLAT := Vector3(3000.0, 0.0, 3000.0)       # eigene ebene Platte weit weg von der Stadt (wie check_impact)

var main: Node
var GS: Node
var EV: Node
var audit
var PedC
var failures := 0
var checks := 0
var label := ""
var only: Array = []
var repeats := 10
var serial := 0
var cj: Node
var tr: Node
var rs: Node
var crime: Node
var shops: Node
var tram: Node
var impact: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


## Wartet `n` Physikbilder, stellt die Uhr der Prüfer vor und lässt sie alle 20 Bilder die Welt ansehen.
func frames(n: int) -> void:
	for i in n:
		await physics_frame
		audit.tick(1.0 / 60.0)
		if i % 20 == 19:
			audit.scan(label)


func until(cond: Callable, limit: int) -> int:
	for i in limit:
		if cond.call():
			return i
		await frames(1)
	return -1


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--%s=" % key):
			return String(a).substr(key.length() + 3)
	return fallback


func wants(part: String) -> bool:
	return only.is_empty() or only.has(part)


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	PedC = load("res://scripts/pedestrian.gd")
	GS.save_path = "user://check_scenarios_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	var only_arg := _arg("nur", "")
	if only_arg != "":
		only = only_arg.split(",")
	repeats = int(_arg("wiederholungen", "10"))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "all", "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1", "stream": _arg("stream", "1"), "akteure": _arg("akteure", "1")}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	if not main.game_ready:
		quit(1)
		return
	audit = Audit.new(self, main)
	cj = main.systems.get("carjack")
	tr = main.systems.get("traffic")
	rs = main.systems.get("riders")
	crime = main.systems.get("crime")
	shops = main.systems.get("shops")
	tram = main.systems.get("tram")
	impact = main.systems.get("impact")
	print("Systeme: ", ", ".join(PackedStringArray(main.systems.keys())))
	for id in ["traffic", "tram", "shops", "crime", "carjack", "riders", "impact", "figures", "game", "cheats"]:
		ok(main.systems.has(id), "System %s ist geladen" % id)
	_add_flat_ground()
	GS.joints = 20
	await frames(60)
	audit.scan("Start")

	if wants("autoraub"):
		await scenario("Autoraub: Ringkampf verloren", "s_carjack_lose")
		await scenario("Autoraub: Ringkampf gewonnen", "s_carjack_win")
		await scenario("Autoraub: Bewaffneter und Neues Spiel mittendrin", "s_carjack_armed_newgame")
		await scenario("Autoraub: Bedrohen, dann Waffe senken", "s_carjack_threat")
	if wants("ueberfahren"):
		await scenario("Spieler fährt Passanten um (Blut, Verbrechen)", "s_runover")
		await scenario("Spieler fährt eine Reihe Passanten um", "s_runover_line")
	if wants("bahn"):
		await scenario("Bahn erfasst Passanten", "s_tram_ped")
		await scenario("Aussteigen im Gleisbereich", "s_tram_exit")
	if wants("zweirad"):
		await scenario("Radfahrer vom Rad geschossen, Rad aufgehoben", "s_rider_shot")
		await scenario("Roller-Fahrer heruntergezogen und geschlagen", "s_rider_pull")
		await scenario("Auto rammt Radfahrer, Spieler auf dem Rad wird gerammt", "s_rider_ram")
	if wants("waffen"):
		await scenario("Waffenwechsel mit allen Waffen", "s_weapons")
	if wants("laeden"):
		await scenario("Waffe im Laden, Überfall", "s_shop_robbery")
		await scenario("Ladendiebstahl", "s_shop_theft")
		await scenario("Laden betreten und verlassen während der Verfolgung", "s_shop_chase")
	if wants("tod"):
		await scenario("Sterben, Joint", "s_death_joint")
		await scenario("Sterben, Aufgeben", "s_death_giveup")
		await scenario("Sterben im Auto und auf dem Rad", "s_death_vehicle")
		await scenario("Festnahme", "s_arrest")
	if wants("neuesspiel"):
		await scenario("Neues Spiel (F9) mitten im Autoraub, auf dem Rad, im Laden, bei gestürztem Rad", "s_newgame_mid")
	if wants("speichern"):
		await scenario("Speichern und Laden mit allen Systemen", "s_save_roundtrip")
	if wants("lecks"):
		await s_leaks()

	label = "Ruhe"
	print("\n== Ruhe: 70 Spielsekunden ohne Eingriff")
	await reset_world()
	await frames(70 * 60)
	audit.scan("Ruhe")
	ok(audit.oldest_transient() <= Audit.STUCK_SECONDS, "keine Figur hängt im Zwischenzustand (älteste: %.0f s)" % audit.oldest_transient())
	var dead_refs: Array = audit.dead_references()
	ok(dead_refs.is_empty(), "keine toten Verweise in den Listen der Systeme (%s)" % "; ".join(PackedStringArray(dead_refs)))
	ok(audit.problems.is_empty(), "die Prüfer fanden nichts (%d Funde)" % audit.problems.size())
	for p in audit.problems:
		print("    Fund: ", p)
	print("\n%d Prüfungen, %d Fehler (%d Prüferläufe)" % [checks, failures, audit.scans])
	quit(1 if failures > 0 else 0)


# ====================================================================================================== Gerüst

func _add_flat_ground() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1200.0, 1.0, 1200.0)      # groß genug für Flüchtende: Auf 400 m liefen Leute über den Rand und fielen
	cs.shape = box
	body.add_child(cs)
	main.add_child(body)
	body.global_position = FLAT + Vector3(0.0, -0.5, 0.0)


func scenario(name: String, method: String) -> void:
	label = name
	print("\n== ", name)
	var p0: int = audit.problems.size()
	var t0 := Time.get_ticks_msec()
	await reset_world()
	await call(method)
	await frames(10)
	audit.scan(name)
	await reset_world()
	audit.prune()
	var found: int = audit.problems.size() - p0
	ok(found == 0, "%s: die Prüfer finden nichts (%d Funde)" % [name, found])
	print("   (%.1f s echte Zeit)" % (float(Time.get_ticks_msec() - t0) / 1000.0))


## Räumt alles weg, was das vorige Szenario hinterlassen hat, und stellt den Spieler an den Start.
func reset_world() -> void:
	var guard := 0
	while main.busy_scene and guard < 900:
		await physics_frame
		guard += 1
	if GS.down:
		GS.joints = maxi(GS.joints, 1)
		main._do_joint()
		await frames(5)
	if main.current_vehicle != null:
		main.exit_vehicle()
	if main.riding != null and main.riding.mounted != null:
		main.riding.force_dismount()
	if shops != null and shops.current_shop() != null:
		await shops.leave(false)
	if crime != null:
		crime.armory.holster()
		crime.armory.spread_override = -1.0
		crime.armory.give("pistol")
	if cj != null:
		cj._abort_all()
		cj.test_aim = false
		cj.forced_type = ""
		cj._last_call = -100.0
	GS.heal(Balance.HEALTH_MAX)
	GS.set_attention(0.0)
	GS.invulnerable = false
	var cheats: Node = main.systems.get("cheats")
	if cheats != null:
		cheats.calm_police()
	main.patrol.enabled = false
	main.day_night.hour = 12.0
	GS.hour = 12.0
	for v in main.vehicles.get_children():
		v.queue_free()
	var pl: Node3D = main.player
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.velocity = Vector3.ZERO
	pl.rotation.y = 0.0
	pl.standing_up = 0.0
	pl.weapon_drawn = false
	if tram != null:
		tram.scan_enabled = true
		tram.sim.spawn_enabled = true
	await frames(3)
	EV.clear_history()


func events_named(event_name: String) -> Array:
	var out: Array = []
	for h in EV.history:
		if h[0] == StringName(event_name):
			out.append(h[1])
	return out


func look_at_point(target: Vector3) -> void:
	var pl: Node3D = main.player
	var eye: Vector3 = pl.camera.global_position
	var d := target - eye
	pl.rotation.y = atan2(-d.x, -d.z)
	var p := atan2(d.y, Vector2(d.x, d.z).length())
	pl.pitch = p
	pl.head.rotation.x = p


func spawn_ped(at: Vector3):
	serial += 1
	var p = PedC.new()
	main.peds.add_child(p)
	p.setup(9500 + serial, {}, "civil")
	p.global_position = at
	p.stand_still(false)
	return p


func hits() -> int:
	return EV.count("vehicle_hit_ped")


## Ein Auto auf der Platte, Spieler sitzt drin, fährt mit `speed` m/s in −Z.
func flat_car(z_off: float, speed: float):
	var car = main.spawn_vehicle("klein", Color(0.2, 0.3, 0.6), Transform3D(Basis.IDENTITY, FLAT + Vector3(0, 0.1, z_off)))
	main.enter_vehicle(car)
	car.test_input = Vector2(0.0, 0.0)
	await frames(45)
	car.linear_velocity = Vector3(0, 0, -speed)
	return car


# ====================================================================================================== Autoraub

func steal_test_car(type: String):
	var body := cj.spawn_test_car(type) as Node3D
	if body == null:
		return null
	await frames(2)
	main.player.global_position = body.global_position + body.global_transform.basis.x * -3.0 + Vector3(0, 0.3, 0)
	await frames(2)
	main._on_request_enter(body)
	await frames(2)
	for h in EV.history:
		if h[0] == &"traffic_driver_out":
			return cj.case_of((h[1] as Dictionary)["driver"])
	return null


func last_result() -> String:
	var r := ""
	for h in EV.history:
		if h[0] == &"carjack_resolved":
			r = String((h[1] as Dictionary)["result"])
	return r


func s_carjack_lose() -> void:
	if cj == null or not cj.enabled:
		return
	var hp0: float = GS.health
	var c = await steal_test_car("angry")
	ok(c != null and main.player_mode() == "car", "Auto geklaut, Spieler sitzt drin")
	var t := await until(func() -> bool: return main.current_vehicle == null, 900)
	ok(t >= 0, "ohne Gegenwehr wird der Spieler aus dem Auto gezerrt (nach %d Bildern)" % t)
	ok(last_result() == "pulled_out", "Ergebnis pulled_out genau einmal (%d)" % events_named("carjack_resolved").size())
	ok(events_named("carjack_resolved").size() == 1, "carjack_resolved kommt genau einmal")
	ok(GS.health < hp0, "Schaden (%.0f → %.0f)" % [hp0, GS.health])
	ok(main.player.active, "Spieler ist wieder handlungsfähig")
	var t2 := await until(func() -> bool: return c == null or c.phase == "done", 1500)
	ok(t2 >= 0, "der Fall endet (Phase done) nach %d Bildern" % t2)
	ok(cj.active_grab() == null, "kein Ringkampf mehr offen, Balken weg")


func s_carjack_win() -> void:
	if cj == null or not cj.enabled:
		return
	var c = await steal_test_car("angry")
	var g := await until(func() -> bool: return cj.active_grab() != null, 300)
	ok(g >= 0, "der Fahrer packt zu")
	var t := await until(func() -> bool:
		if Engine.get_physics_frames() % 8 == 0:
			cj.press()
		return c.phase == "done", 900)
	ok(t >= 0 and last_result() == "escaped", "Hämmern gewinnt: escaped (%s)" % last_result())
	ok(main.current_vehicle != null, "Spieler sitzt noch im Auto")
	# losfahren: das Auto fährt mit dem Spieler, danach aussteigen
	main.current_vehicle.test_input = Vector2(0.0, 1.0)
	await frames(90)
	main.exit_vehicle()
	await frames(10)
	ok(main.player_mode() == "", "wieder zu Fuß")


func s_carjack_armed_newgame() -> void:
	if cj == null or not cj.enabled:
		return
	var c = await steal_test_car("armed")
	ok(c != null and c.type == "armed", "bewaffneter Fahrer")
	await frames(120)
	var shots0: int = cj.counts["shots"]
	await frames(120)
	print("   Schüsse des Fahrers bisher: ", cj.counts["shots"], " (vorher ", shots0, ")")
	GS.new_game()
	await frames(5)
	ok(main.current_vehicle == null, "Neues Spiel: Spieler sitzt nicht mehr im alten Auto")
	ok(cj.active_grab() == null and cj.cases.is_empty(), "Neues Spiel: keine offenen Fälle (%d)" % cj.cases.size())
	ok(GS.health == Balance.HEALTH_MAX and not GS.down, "Neues Spiel: volle Gesundheit")
	ok(not cj.hud_ui.panel.visible, "Neues Spiel: Balken ist weg")
	await frames(120)
	ok(events_named("carjack_resolved").is_empty(), "nach Neuem Spiel kommt kein carjack_resolved des alten Falls")
	GS.joints = 20


func s_carjack_threat() -> void:
	if cj == null or not cj.enabled or crime == null:
		return
	cj.forced_type = "angry"
	var body := cj.spawn_test_car("angry") as Node3D
	await frames(2)
	main.player.global_position = body.global_position + body.global_transform.basis.x * -5.0 + Vector3(0, 0.3, 0)
	await frames(2)
	crime.armory.draw("pistol")
	cj.test_aim = true
	look_at_point(body.global_position + Vector3(0, 1.0, 0))
	var t := await until(func() -> bool: return cj.counts["held_up"] > 0, 300)
	ok(t >= 0, "Fahrer wird bedroht (nach %d Bildern)" % t)
	crime.armory.holster()
	cj.test_aim = false
	await frames(240)
	var open := 0
	for c in cj.cases:
		if c.phase != "done":
			open += 1
	print("   offene Fälle nach dem Senken der Waffe: ", open)
	var t2 := await until(func() -> bool:
		for c in cj.cases:
			if c.phase != "done":
				return false
		return true, 4800)           # `CASE_MAX_TIME` (60 s) zählt ab dem Senken der Waffe neu: 80 s Luft
	ok(t2 >= 0, "alle Fälle enden von selbst (%d Bilder)" % t2)


# ====================================================================================================== Überfahren

func s_runover() -> void:
	if impact == null:
		return
	var ped = spawn_ped(FLAT + Vector3(0, 0.05, -10.0))
	var car = await flat_car(4.0 + 8.0 * 1.6, 8.0)
	var n0 := hits()
	var att0: float = GS.attention
	var f := 0
	while hits() == n0 and f < 900:
		car.linear_velocity = Vector3(0, car.linear_velocity.y, -9.0)
		await frames(1)
		f += 1
	ok(hits() > n0, "Treffer gemeldet (nach %d Bildern)" % f)
	ok(ped.dead or ped.state == PedC.State.RAGDOLL or ped.state == PedC.State.DEAD, "Passant ist tot oder fliegt (Zustand %d, tot %s)" % [ped.state, str(ped.dead)])
	var blood_on: bool = crime != null and crime.gore != null and crime.gore.blood_on
	ok(EV.count("blood_burst") >= 1 or not blood_on, "Blut fließt, wenn es an ist (blood_on=%s)" % str(blood_on))
	var crimes := events_named("crime")
	var kinds := []
	for c in crimes:
		kinds.append(String(c.get("kind", "")))
	ok(kinds.has("run_over") or kinds.has("kill"), "Verbrechen run_over/kill gemeldet (%s)" % ",".join(PackedStringArray(kinds)))
	car.linear_velocity = Vector3(0, car.linear_velocity.y, -9.0)
	await frames(90)
	ok(GS.attention >= att0, "Aufmerksamkeit sinkt nicht (%.0f → %.0f)" % [att0, GS.attention])
	main.exit_vehicle()
	await frames(30)
	ok(is_instance_valid(ped), "Passant noch als Knoten da (liegt)")
	if is_instance_valid(ped):
		ok(ped.global_position.y > -1.0, "Passant liegt nicht im Boden (y %.2f)" % ped.global_position.y)


func s_runover_line() -> void:
	if impact == null:
		return
	var peds := []
	for k in 5:
		peds.append(spawn_ped(FLAT + Vector3((k % 2) * 0.8 - 0.4, 0.05, -12.0 - k * 3.0)))
	var car = await flat_car(4.0, 10.0)
	var n0 := hits()
	for i in 360:
		car.linear_velocity = Vector3(0, car.linear_velocity.y, -10.0)
		await frames(1)
	ok(hits() - n0 >= 3, "mindestens drei Treffer in der Reihe (%d)" % (hits() - n0))
	var down := 0
	for p in peds:
		if is_instance_valid(p) and (p.dead or p.state == PedC.State.RAGDOLL or p.state == PedC.State.KO or p.state == PedC.State.DEAD or p.state == PedC.State.FLEE):
			down += 1
	ok(down >= 3, "die Getroffenen liegen oder fliehen (%d von 5)" % down)
	var v: Vector3 = car.linear_velocity
	ok(is_finite(v.x) and is_finite(v.y) and is_finite(v.z), "Auto hat eine gültige Geschwindigkeit")
	main.exit_vehicle()
	await frames(30)


# ====================================================================================================== Bahn

func s_tram_ped() -> void:
	if tram == null or not tram.enabled or impact == null:
		return
	tram.scan_enabled = false
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	var track = tram.rails[0]
	var s0 := 100.0
	var sp: Vector3 = track.pos_at(s0 + 22.0)
	main.player.global_position = Vector3(0, 0.3, 0)
	# Wartende Fahrgäste am Bahnsteig nehmen sonst der Bahn den Passanten weg (sie hält schon vor dem ersten): sie gehen für den Test
	for other in get_nodes_in_group("pedestrians"):
		var o3 := other as Node3D
		if o3 != null and o3.global_position.distance_to(sp) < 90.0:
			o3.queue_free()
	await frames(3)
	var ped = spawn_ped(Vector3(sp.x, sp.y + 0.1, sp.z))
	ped.stand_timer = 60.0      # sonst geht er nach 2 bis 4 s weiter, die Bahn kommt nach 2,5 s
	var trn = tram.spawn_test_train(0, s0, 8.0)
	trn.served = true
	for part: Dictionary in trn.node.parts:
		ok(part["body"].global_position.distance_to(sp) < 90.0, "die neue Bahn steht sofort im Gleis, nicht am Nullpunkt der Karte")
	var n0 := hits()
	var c0: int = EV.count("tram_crash")
	var t := await until(func() -> bool: return hits() > n0, 400)
	ok(t >= 0, "die Bahn erfasst den Passanten (nach %d Bildern)" % t)
	ok(ped.dead or ped.state == PedC.State.DEAD, "der Passant ist tot")
	ok(EV.count("tram_crash") > c0, "tram_crash gemeldet")
	var ts := await until(func() -> bool: return trn.v < 0.05, 600)
	ok(ts >= 0 and ts < 300, "die Bahn bremst bis zum Stand (%d Bilder)" % ts)
	await frames(120)
	# eine Leiche unter dem Zug hält die Bahn nicht noch einmal an
	var crashes: int = EV.count("tram_crash")
	await frames(60)
	ok(EV.count("tram_crash") == crashes, "kein zweites tram_crash durch die Leiche (%d)" % EV.count("tram_crash"))
	tram.clear_trains()
	await frames(5)
	tram.scan_enabled = true
	tram.sim.spawn_enabled = true


func s_tram_exit() -> void:
	if tram == null or not tram.enabled or impact == null:
		return
	tram.scan_enabled = false
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	var track = tram.rails[0]
	var s0 := 100.0
	var onrail: Vector3 = track.pos_at(s0 + 16.0)
	var car = main.spawn_vehicle("klein", Color(0.7, 0.2, 0.2), Transform3D(Basis.IDENTITY, Vector3(onrail.x, onrail.y + 0.15, onrail.z)))
	main.enter_vehicle(car)
	await frames(30)
	main.exit_vehicle()
	await frames(10)
	ok(main.player_mode() == "", "ausgestiegen im Gleisbereich")
	var hp0: float = GS.health
	var pn0: int = impact.stats.get("player_tram", 0)
	var trn = tram.spawn_test_train(0, s0, 6.0)
	trn.served = true
	var t := await until(func() -> bool: return int(impact.stats.get("player_tram", 0)) > pn0 or GS.down, 600)
	var p: Vector3 = main.player.global_position
	print("   Spieler nach der Bahn: ", p.snapped(Vector3(0.1, 0.1, 0.1)), " Gesundheit ", GS.health, " (Treffer nach ", t, " Bildern)")
	ok(is_finite(p.x) and is_finite(p.y) and is_finite(p.z), "Spieler hat eine gültige Lage")
	ok(t >= 0 or GS.health >= hp0, "entweder wird der Spieler erfasst oder die Bahn hält vorher")
	await frames(60)
	if GS.down:
		GS.joints = 5
		main._do_joint()
	tram.clear_trains()
	await frames(5)
	tram.scan_enabled = true
	tram.sim.spawn_enabled = true


# ====================================================================================================== Zweiräder

func face_rider(body, dist := 4.5) -> void:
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


func spawn_rider(kind: String):
	var pl = main.player
	var fwd = -pl.global_transform.basis.z
	for dist in [10.0, 6.0, 14.0, 4.0, 20.0, 30.0]:
		var b: Node = rs.spawn_rider(kind, pl.global_position + fwd * dist, Vector3.ZERO, 0.0)
		if b != null:
			return b
	return null


func s_rider_shot() -> void:
	if rs == null or not rs.enabled or crime == null:
		return
	var body = spawn_rider("bike")
	ok(body != null, "Radfahrer gesetzt")
	if body == null:
		return
	await frames(3)
	face_rider(body, 4.5)
	await frames(2)
	crime.armory.give("pistol")
	crime.armory.spread_override = 0.0
	crime.armory.draw("pistol")
	await frames(40)
	crime.armory.cooldown = 0.0
	var pl = main.player
	var target: Vector3 = body.global_position + Vector3(0, 1.45, 0)
	look_at_point(target)
	var dir: Vector3 = (target - pl.camera.global_position).normalized()
	var k0: int = rs.stats["killed"] + rs.stats["bikes_down"]
	var res: Dictionary = crime.armory.try_fire(dir)
	ok(not res.is_empty(), "Schuss ist gefallen")
	var t := await until(func() -> bool: return EV.count("rider_knocked_off") > 0, 120)
	ok(t >= 0, "rider_knocked_off nach dem Schuss (%d Bilder)" % t)
	var landed := await until(func() -> bool: return EV.count("rider_bike_landed") > 0, 900)
	ok(landed >= 0, "das Rad liegt (rider_bike_landed nach %d Bildern)" % landed)
	crime.armory.holster()
	if landed >= 0 and rs.landed.size() > 0:
		var two = rs.landed[rs.landed.size() - 1]["two"]
		pl.global_position = two.global_position + Vector3(0.9, 0.05, 0.2)
		pl.velocity = Vector3.ZERO
		await frames(4)
		main.riding.mount(two)
		await frames(20)
		ok(main.riding.mounted == two, "Rad aufgehoben, Spieler sitzt drauf")
		ok(main.player_mode() == "bike", "Spielmodus bike")
		# fahren und absteigen
		await frames(60)
		main.riding.dismount()
		await frames(10)
		ok(main.player_mode() == "", "wieder abgestiegen")
	await frames(60)


func s_rider_pull() -> void:
	if rs == null or not rs.enabled:
		return
	var body = spawn_rider("scooter")
	ok(body != null, "Roller-Fahrer gesetzt")
	if body == null:
		return
	await frames(3)
	face_rider(body, 2.2)
	await frames(3)
	var res: Dictionary = rs.pull_rider(body, main.player)
	ok(bool(res.get("ok", false)), "Fahrer heruntergezogen")
	await frames(120)
	var ped = res.get("ped")
	if ped != null and is_instance_valid(ped):
		# der Fahrer steht auf und reagiert; schlagen: Schlag auf den Passanten
		main.player.global_position = ped.global_position + Vector3(0, 0.1, 1.2)
		look_at_point(ped.global_position + Vector3(0, 1.2, 0))
		await frames(5)
		ped.take_hit(Vector3.FORWARD, 10.0, main.player.global_position)
		await frames(60)
	var gone := await until(func() -> bool: return rs.riders.is_empty(), 3600)
	print("   Fahrer-Liste nach %d Bildern leer: %s" % [gone, str(gone >= 0)])


func s_rider_ram() -> void:
	if rs == null or not rs.enabled or tr == null:
		return
	# Spielerauto rammt Radfahrer (Ereignis rider_rammed der Verkehrsrechnung)
	var body = spawn_rider("bike")
	if body == null:
		return
	await frames(3)
	var car = main.spawn_vehicle("klein", Color(0.3, 0.3, 0.3), Transform3D(Basis(Vector3.UP, 0.0), body.global_position + Vector3(0, 0.3, 6.0)))
	main.enter_vehicle(car)
	await frames(10)
	var d: Vector3 = body.global_position - car.global_position
	car.rotation.y = atan2(-d.x, -d.z)
	for i in 120:
		var dd: Vector3 = (body.global_position - car.global_position)
		dd.y = 0.0
		car.linear_velocity = dd.normalized() * 12.0 + Vector3(0, car.linear_velocity.y, 0)
		await frames(1)
		if EV.count("rider_knocked_off") > 0:
			break
	print("   Rammen: rider_knocked_off = ", EV.count("rider_knocked_off"), ", rider_rammed = ", EV.count("rider_rammed"))
	await frames(60)
	main.exit_vehicle()
	await frames(5)
	# Spieler auf dem Rad wird vom Auto getroffen: Rad suchen und aufsteigen
	if main.riding.wheelers.size() > 0:
		var w = main.riding.wheelers[0]
		main.player.global_position = w.global_position + Vector3(0.8, 0.1, 0.0)
		await frames(3)
		main.riding.mount(w)
		await frames(10)
		ok(main.player_mode() == "bike", "Spieler auf einem Rad")
		main.riding.throw_rider(Vector3(3, 2, 0), 5.0)
		await frames(90)
		ok(main.player_mode() == "", "abgeworfen (throw_rider)")
		ok(main.player.global_position.y > -1.0, "Spieler nicht im Boden")


# ====================================================================================================== Waffen

func s_weapons() -> void:
	if crime == null:
		return
	var arm = crime.armory
	var WD = load("res://scripts/weapons/weapon_defs.gd")
	var spawned = spawn_ped(main.player.global_position + Vector3(0, 0.1, -6.0))
	for id in WD.ORDER:
		arm.give(id)
		var drew: bool = arm.draw(id)
		await frames(40)
		ok(drew and arm.armed(), "%s gezogen" % id)
		look_at_point(spawned.global_position + Vector3(0, 1.1, 0))
		if WD.is_ranged(id):
			var cap := int(arm.mag())
			for k in 3:
				arm.cooldown = 0.0
				arm.try_fire()
				await frames(14)
			ok(arm.mag() >= 0 and arm.mag() <= cap, "%s: Magazin bleibt im Bereich (%d von %d)" % [id, arm.mag(), cap])
			arm.start_reload()
			var t := await until(func() -> bool: return arm.reload_left <= 0.0, 400)
			ok(t >= 0, "%s: Nachladen endet (%d Bilder)" % [id, t])
			ok(arm.reserve() >= 0, "%s: Reserve nicht negativ (%d)" % [id, arm.reserve()])
		else:
			for k in 3:
				arm.try_melee(0.0, true)
				await frames(25)
			ok(arm.melee_state() == "idle" or arm.melee_state() == "", "%s: Schwingen endet (%s)" % [id, arm.melee_state()])
		arm.holster()
		await frames(10)
		if is_instance_valid(spawned):
			spawned.health = 200.0
			spawned.dead = false
	for n in range(1, 7):
		arm.select_slot(n)
	arm.cycle(1)
	arm.cycle(-1)
	arm.holster()
	await frames(10)
	ok(not arm.drawn(), "Waffe weggesteckt")
	ok(arm.bleeding_count() >= 0, "Blutzähler gültig")


# ====================================================================================================== Läden

func pick_shop(kind: String) -> Node:
	for p in shops.all_shops():
		if bool(p.data.get("enterable", false)) and String(p.kind) == kind:
			return p
	return null


func s_shop_robbery() -> void:
	if shops == null or crime == null:
		return
	main.day_night.hour = 20.0
	GS.hour = 20.0
	await frames(4)
	var shop := pick_shop("kneipe")
	ok(shop != null, "Kneipe gefunden")
	if shop == null:
		return
	await shops.enter(shop, false)
	await frames(30)
	ok(shops.current_shop() == shop, "Spieler im Laden")
	var clerk: Node3D = shop.clerk
	if clerk == null:
		return
	var pl: Node3D = main.player
	var turn: Basis = shops.rooms[shop.shop_id].global_basis if shops.in_house() else Basis.IDENTITY        # Räume im Haus sind gedreht
	pl.global_position = clerk.global_position + turn * Vector3(0.0, 0.1, 3.2)
	pl.velocity = Vector3.ZERO
	await frames(6)
	look_at_point(clerk.global_position + Vector3(0.0, 1.35, 0.0))
	var dirty0: float = GS.dirty
	crime.armory.give("pistol")
	crime.armory.spread_override = 0.0
	crime.armory.draw("pistol")
	await frames(int((CrimeBalance.ROBBERY_AIM_HOLD + 0.6) * 60.0))
	ok(crime.robbery.active, "Überfall beginnt (%s)" % crime.robbery.last_reason)
	# Kunden im Laden: Gruppe shoppers
	var shoppers := get_nodes_in_group("shoppers").size()
	print("   Kunden im Laden: ", shoppers)
	await frames(int((CrimeBalance.ROBBERY_ALARM_DELAY + CrimeBalance.ROBBERY_TIME) * 60.0) + 60)
	# Die Beute liegt auf dem Tresen (Auftrag 55): erst hingehen, dann steckt der Spieler sie ein
	ok(crime.robbery.pile != null, "die Beute liegt auf dem Tresen")
	if crime.robbery.pile != null:
		main.player.global_position = crime.robbery.pile.global_position + turn * Vector3(0.0, 0.1, 1.2)
		await frames(6)
	ok(GS.dirty > dirty0, "Beute als Schwarzgeld (%.0f → %.0f)" % [dirty0, GS.dirty])
	ok(not crime.robbery.active, "Überfall ist vorbei")
	crime.armory.holster()
	await shops.leave(false)
	await frames(30)
	ok(shops.current_shop() == null, "wieder draußen")
	ok(not main.busy_scene, "keine Blende hängt")
	# Waffe draußen vor dem Laden ziehen: nichts hängt, Passanten reagieren
	crime.armory.draw("pistol")
	await frames(120)
	crime.armory.holster()


func s_shop_theft() -> void:
	if shops == null:
		return
	main.day_night.hour = 12.0
	GS.hour = 12.0
	var shop: Node = null
	for kind in ["supermarkt", "kiosk", "baeckerei", "drogerie", "apotheke", "kneipe"]:
		shop = pick_shop(kind)
		if shop != null and shop.kind_def.get("wares", []).size() > 0:
			break
	if shop == null:
		for p in shops.all_shops():
			if bool(p.data.get("enterable", false)) and p.kind_def.get("wares", []).size() > 0:
				shop = p
				break
	ok(shop != null, "Laden mit Ware gefunden")
	if shop == null:
		return
	await shops.enter(shop, false)
	await frames(30)
	var wares: Array = shop.kind_def.get("wares", [])
	var taken := 0
	for w in wares:
		if shops.take_ware(shop, w):
			taken += 1
		if taken >= 2:
			break
	ok(taken >= 1, "Ware in den Korb gelegt (%d)" % taken)
	var theft0: int = EV.count("shop_theft")
	await shops.leave(false)
	await frames(60)
	ok(EV.count("shop_theft") > theft0, "Ladendiebstahl gemeldet (shop_theft)")
	ok(shops.current_shop() == null, "draußen")
	await frames(60)


func s_shop_chase() -> void:
	if shops == null:
		return
	main.day_night.hour = 20.0
	GS.hour = 20.0
	var shop := pick_shop("kneipe")
	if shop == null:
		return
	main.patrol.enabled = true
	GS.set_attention(80.0)
	main.patrol.hostile_left = 40.0
	await frames(30)
	for round in 3:
		await shops.enter(shop, false)
		await frames(40)
		await shops.leave(false)
		await frames(40)
	ok(shops.current_shop() == null, "nach dreimal Betreten und Verlassen draußen")
	ok(not main.busy_scene, "keine Blende hängt")
	main.patrol.enabled = false
	main.patrol.reset()


# ====================================================================================================== Sterben, Festnahme

func s_death_joint() -> void:
	GS.joints = 3
	GS.hurt(999.0)
	await frames(90)
	ok(GS.down, "Spieler liegt")
	ok(main.player.down_t > 0.0, "Spieler-Zustand: am Boden")
	main._do_joint()
	await frames(60)
	ok(not GS.down and GS.health > 0.0, "mit Joint wieder auf: Gesundheit %.0f" % GS.health)
	ok(GS.joints == 2, "ein Joint weniger")
	await frames(120)
	ok(main.player.input_enabled, "Eingabe wieder an")


func s_death_giveup() -> void:
	GS.dirty = 1000.0
	GS.hurt(999.0)
	await frames(120)
	var d0: float = GS.dirty
	GS.give_up()
	var t := await until(func() -> bool: return not main.busy_scene and main.player.input_enabled, 1500)
	ok(t >= 0, "Aufgeben: Blende läuft und endet (%d Bilder)" % t)
	ok(not GS.down and GS.health == Balance.HEALTH_MAX, "volle Gesundheit am Büdchen")
	ok(GS.dirty < d0, "Schwarzgeld sinkt (%.0f → %.0f)" % [d0, GS.dirty])
	ok(main.player.global_position.distance_to(main.respawn_point) < 3.0, "Spieler steht am Büdchen")


func s_death_vehicle() -> void:
	var car = main.spawn_vehicle("klein", Color(0.3, 0.6, 0.3), Transform3D(Basis.IDENTITY, main.spawn_point + Vector3(0, 0.3, 4.0)))
	main.enter_vehicle(car)
	await frames(20)
	GS.hurt(999.0)
	await frames(30)
	ok(main.current_vehicle == null, "Tod im Auto: Spieler steigt aus")
	ok(GS.down, "liegt")
	main._do_joint()
	await frames(90)
	# auf dem Rad
	if main.riding.wheelers.size() > 0:
		var w = main.riding.wheelers[0]
		main.player.global_position = w.global_position + Vector3(0.8, 0.1, 0.0)
		await frames(3)
		main.riding.mount(w)
		await frames(10)
		GS.hurt(999.0)
		await frames(30)
		ok(main.riding.mounted == null, "Tod auf dem Rad: abgestiegen")
		main._do_joint()
		await frames(90)


func s_arrest() -> void:
	GS.dirty = 2000.0
	GS.add_grams(Balance.PRODUCT, 20)
	GS.arrest()
	await frames(30)
	ok(main.busy_scene, "Festnahme-Blende läuft")
	var t := await until(func() -> bool: return not main.busy_scene and main.player.input_enabled, 1200)
	ok(t >= 0, "Blende endet (%d Bilder)" % t)
	ok(GS.total_grams() == 0 or GS.grams_of() == 0, "Ware beschlagnahmt")
	ok(main.player.global_position.distance_to(main.respawn_point) < 3.0, "Spieler steht am Büdchen")
	# Festnahme im Auto
	var car = main.spawn_vehicle("klein", Color(0.3, 0.6, 0.3), Transform3D(Basis.IDENTITY, main.spawn_point + Vector3(0, 0.3, 4.0)))
	main.enter_vehicle(car)
	await frames(10)
	GS.arrest()
	var t2 := await until(func() -> bool: return not main.busy_scene and main.player.input_enabled, 1200)
	ok(t2 >= 0 and main.current_vehicle == null, "Festnahme im Auto: ausgestiegen, Blende endet")


# ====================================================================================================== Neues Spiel

func s_newgame_mid() -> void:
	# a) im Ringkampf
	if cj != null and cj.enabled:
		var c = await steal_test_car("angry")
		await until(func() -> bool: return cj.active_grab() != null, 300)
		GS.new_game()
		await frames(10)
		ok(main.current_vehicle == null and cj.active_grab() == null, "a) Ringkampf: Neues Spiel räumt auf")
	await reset_world()
	# b) auf dem Rad
	if main.riding.wheelers.size() > 0:
		var w = main.riding.wheelers[0]
		main.player.global_position = w.global_position + Vector3(0.8, 0.1, 0.0)
		await frames(3)
		main.riding.mount(w)
		await frames(10)
		GS.new_game()
		await frames(10)
		ok(main.riding.mounted == null and main.player_mode() == "", "b) auf dem Rad: Neues Spiel steigt ab (Modus %s)" % main.player_mode())
		await frames(10)
		ok(main.player.global_position.distance_to(main.spawn_point) < 3.0 and main.player.active, "b) und der Spieler steht am Startpunkt (%s)" % str(main.player.global_position.snapped(Vector3(1, 1, 1))))
	await reset_world()
	# c) gestürztes Rad und Fahrer
	if rs != null and rs.enabled:
		var body = spawn_rider("bike")
		if body != null:
			await frames(3)
			face_rider(body, 2.2)
			await frames(2)
			rs.pull_rider(body, main.player)
			await frames(20)
			GS.new_game()
			await frames(30)
			ok(get_nodes_in_group("fallen_bikes").is_empty(), "c) gestürztes Rad: Neues Spiel nimmt die Starrkörper weg (%d)" % get_nodes_in_group("fallen_bikes").size())
			ok(rs.riders.is_empty(), "c) und die Fahrer-Liste ist leer (%d)" % rs.riders.size())
	await reset_world()
	# d) im Laden
	if shops != null:
		main.day_night.hour = 20.0
		GS.hour = 20.0
		var shop := pick_shop("kneipe")
		if shop != null:
			await shops.enter(shop, false)
			await frames(30)
			GS.new_game()
			await frames(60)
			ok(shops.current_shop() == null or main.player.global_position.distance_to(ShopBalance.ROOM_ORIGIN) < 80.0, "d) im Laden: Neues Spiel")
			print("   Laden danach: ", shops.current_shop(), " Spielerort ", main.player.global_position.snapped(Vector3(1, 1, 1)))
	await reset_world()
	# e) am Boden
	GS.hurt(999.0)
	await frames(60)
	GS.new_game()
	await frames(10)
	ok(not GS.down and GS.health == Balance.HEALTH_MAX, "e) am Boden: Neues Spiel richtet auf")
	ok(main.player.active, "e) Spieler handlungsfähig")
	GS.joints = 20
	await frames(30)


# ====================================================================================================== Speichern und Laden

## Zählt und druckt die Stellen, an denen sich zwei Spielstand-Teile unterscheiden. Zahlen dürfen um 0,01 abweichen: Ein Auto setzt sich
## nach dem Laden auf die Federn.
func _print_diff(path: String, a: Variant, b: Variant) -> int:
	var n := 0
	if a is Dictionary and b is Dictionary:
		for k: Variant in a:
			n += _print_diff("%s.%s" % [path, k], a[k], b.get(k))
		for k: Variant in b:
			if not a.has(k):
				print("   anders: %s.%s nur nachher" % [path, k])
				n += 1
	elif a is Array and b is Array and a.size() == b.size():
		for i in a.size():
			n += _print_diff("%s[%d]" % [path, i], a[i], b[i])
	elif (a is float or a is int) and (b is float or b is int):
		if absf(float(a) - float(b)) > 0.01:
			print("   anders: %s: %s → %s" % [path, a, b])
			n += 1
	elif JSON.stringify(a, "", true) != JSON.stringify(b, "", true):
		print("   anders: %s: %s → %s" % [path, JSON.stringify(a).left(160), JSON.stringify(b).left(160)])
		n += 1
	return n


func s_save_roundtrip() -> void:
	# etwas Zustand in möglichst vielen Systemen erzeugen
	GS.dirty = 1234.0
	GS.add_grams(Balance.PRODUCT, 7)
	if crime != null:
		crime.armory.give("shotgun")
		crime.armory.give("bat")
	if rs != null and rs.enabled:
		var body = spawn_rider("bike")
		if body != null:
			await frames(3)
			face_rider(body, 2.2)
			await frames(2)
			rs.pull_rider(body, main.player)
	if cj != null and cj.enabled:
		var c = await steal_test_car("scared")
		await frames(60)
	await frames(60)
	var d1: Dictionary = GS._sections_to_dict()
	ok(GS.save(), "Speichern gelingt")
	var keys: Array = d1.keys()
	print("   Abschnitte: ", ", ".join(PackedStringArray(keys)))
	for id in ["game", "traffic", "shops", "crime", "riders", "wanted"]:       # die Bahn hat keinen Spielstand-Abschnitt (reine Fahrplanwelt)
		ok(d1.has(id), "Abschnitt %s ist im Spielstand" % id)
	ok(GS.load_game(), "Laden gelingt")
	var fresh: Variant = (GS._sections_to_dict().get("deal", {}) as Dictionary).get("jobs")
	await frames(30)
	var d2: Dictionary = GS._sections_to_dict()
	if d2.get("deal") is Dictionary and fresh != null:
		d2["deal"]["jobs"] = fresh                   # das Auftragsbrett füllt sich in den Bildern danach neu: verglichen wird, was geladen wurde
	for d: Dictionary in [d1, d2]:                    # gehupt wird auch in den Bildern nach dem Laden weiter, das ist kein Verlust
		var tr: Variant = d.get("traffic")
		if tr is Dictionary:
			tr.erase("honks")
			if tr.get("stats") is Dictionary:
				(tr["stats"] as Dictionary).erase("honks")
		var wo: Variant = d.get("world")                   # ebenso wäscht der Regen die Autos weiter
		if wo is Dictionary:
			for car: Variant in wo.get("vehicles", []):
				if car is Dictionary:
					car.erase("dirt")
	var same := _print_diff("Stand", d1, d2) == 0
	ok(same, "Rundlauf: Speichern, Laden, Speichern gibt dieselben Abschnitte")
	if not same:
		for key in d1:
			if JSON.stringify(d1[key], "", true) != JSON.stringify(d2.get(key), "", true):
				print("   Unterschied in Abschnitt: ", key)
				print("     vorher:  ", JSON.stringify(d1[key]).substr(0, 300))
				print("     nachher: ", JSON.stringify(d2.get(key)).substr(0, 300))
	# kaputter Stand: Abschnitte fehlen, falsche Typen
	var f := FileAccess.open(GS.save_path, FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	ok(typeof(data) == TYPE_DICTIONARY, "Spielstand ist ein Wörterbuch")
	var broken: Dictionary = data.duplicate(true)
	for key in ["riders", "carjack", "shops", "impact", "crime", "traffic", "tram", "game"]:
		if broken.has(key):
			broken.erase(key)
		if broken.get("sections") is Dictionary and (broken["sections"] as Dictionary).has(key):
			(broken["sections"] as Dictionary).erase(key)
	var g := FileAccess.open(GS.save_path, FileAccess.WRITE)
	g.store_string(JSON.stringify(broken))
	g.close()
	ok(GS.load_game(), "Laden ohne Abschnitte der Systeme gelingt")
	await frames(30)
	var wrong: Dictionary = data.duplicate(true)
	for key in ["riders", "carjack", "shops", "crime", "traffic", "tram", "game"]:
		if wrong.get("sections") is Dictionary:
			(wrong["sections"] as Dictionary)[key] = "kaputt"
		wrong[key] = 12
	var h := FileAccess.open(GS.save_path, FileAccess.WRITE)
	h.store_string(JSON.stringify(wrong))
	h.close()
	GS.load_game()
	await frames(30)
	ok(true, "Laden mit falschen Typen wirft nicht (das Protokoll zeigt Fehler)")
	GS.delete_save()
	GS.new_game()
	await frames(10)
	GS.joints = 20


# ====================================================================================================== Lecks

## Wiederholt kurze Szenarien und vergleicht die Knotenzahl (nicht mehr als +5 % nach `repeats` Durchläufen).
func s_leaks() -> void:
	label = "Lecks"
	print("\n== Knotenzahl nach %d Wiederholungen" % repeats)
	await reset_world()
	for part in ["rider", "runover", "carjack"]:
		if part == "rider" and (rs == null or not rs.enabled):
			continue
		if part == "runover" and impact == null:
			continue
		if part == "carjack" and (cj == null or not cj.enabled):
			continue
		await reset_world()
		for w in 3:                 # Aufwärmen: Zwischenspeicher, Klänge, Blutflecken bis zur Obergrenze
			await _leak_round(part)
			await reset_world()
		await _cleanup_far()
		var n0: int = audit.node_count()
		var o0 := int(Performance.get_monitor(Performance.OBJECT_COUNT))
		for i in repeats:
			await reset_world()
			await _leak_round(part)
			await _cleanup_far()
		await reset_world()
		await _cleanup_far()
		var n1: int = audit.node_count()
		var o1 := int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var growth := float(n1 - n0) / float(maxi(n0, 1))
		print("   %s: Knoten %d → %d (%+.2f %%), Objekte %d → %d" % [part, n0, n1, growth * 100.0, o0, o1])
		ok(growth <= 0.05, "%s: Knotenzahl wächst nach %d Wiederholungen um höchstens 5 %% (%+.2f %%)" % [part, repeats, growth * 100.0])
		# Blutflecken und Teile wachsen bis zu ihrer Obergrenze (Gore, PhysBudget): ein Hinweis, kein Fehler, solange die 5 % halten
		print("   %s: %+d Knoten je Durchlauf (Hinweis, kein Fehler)" % [part, int(round(float(n1 - n0) / float(maxi(repeats, 1))))])


func _leak_round(part: String) -> void:
	match part:
		"rider":
			var body = spawn_rider("bike")
			if body != null:
				await frames(3)
				face_rider(body, 2.2)
				await frames(2)
				rs.pull_rider(body, main.player)
				await frames(150)
		"runover":
			var ped = spawn_ped(FLAT + Vector3(0, 0.05, -10.0))
			var car = await flat_car(12.0, 8.0)
			for i in 150:
				car.linear_velocity = Vector3(0, car.linear_velocity.y, -9.0)
				await frames(1)
			main.exit_vehicle()
			await frames(10)
			if is_instance_valid(ped):          # die Leiche gehört dem Prüfskript (kein Passanten-Verwalter räumt sie ab)
				ped.queue_free()
		"carjack":
			var c = await steal_test_car("angry")
			await frames(240)
			if main.current_vehicle != null:
				main.exit_vehicle()
			await frames(30)


## Stellt den Spieler weit weg, damit die Systeme alles Entfernte wegräumen, und wartet.
func _cleanup_far() -> void:
	for v in main.vehicles.get_children():
		v.queue_free()
	if main.current_vehicle != null:
		main.exit_vehicle()
	main.player.global_position = Vector3(-200.0, 0.3, 200.0)
	await frames(60)
	main.player.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	await frames(30)

extends SceneTree
## Prüft das System „Wucht“ (Auftrag 55, Strang `impact`), ohne Bild:  godot --headless --path godot --script tools/check_impact.gd
## 1. Spielerauto gegen Passanten bei 3 / 7 / 12 m/s (Stufe, Schaden, Zustand, Wurfrichtung, Rückwirkung auf das Auto)
## 2. Überrollen eines Liegenden (zwei Achsen, Schaden steigt, Blut)  3. Verkehrsauto und Bus (Attrappe der Verkehrsrechnung)
## 4. Bahn gegen Passant (Tote, Haltezeit, Fahrgäste) und Spieler im Gleis (Schaden nach Tempo)  5. Lauf ohne andere Systeme,
## Testmenü, Schalter. Jede Prüfung druckt OK oder FEHLER; am Ende steht die Zahl der Fehler. Endet immer mit quit().

const B = preload("res://scripts/impact/impact_balance.gd")
const FLAT := Vector3(3000.0, 0.0, 3000.0)       # eigene ebene Platte weit weg von der Stadt

var main: Node
var sys
var GS: Node
var EV: Node
var PedClass
var failures := 0
var checks := 0
var serial := 0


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
	sys = main.systems.get("impact")


func add_flat_ground() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	cs.shape = box
	body.add_child(cs)
	main.add_child(body)
	body.global_position = FLAT + Vector3(0.0, -0.5, 0.0)


func spawn_ped(at: Vector3):
	serial += 1
	var p = PedClass.new()
	main.peds.add_child(p)
	p.setup(9100 + serial, {}, "civil")
	p.global_position = at
	p.stand_still(false)
	return p


func hits() -> int:
	return EV.count("vehicle_hit_ped")


## Ein Auto auf der Platte, fährt mit `speed` m/s in −Z. Gibt das Auto zurück (Spieler sitzt drin).
func make_car(z_off: float, speed: float):
	var car = main.spawn_vehicle("klein", Color(0.2, 0.3, 0.6), Transform3D(Basis.IDENTITY, FLAT + Vector3(0, 0.1, z_off)))
	if main.current_vehicle == null:
		main.enter_vehicle(car)
	car.test_input = Vector2(0.0, 0.0)
	await frames(45)
	car.linear_velocity = Vector3(0, 0, -speed)
	return car


## Hält das Tempo bis zum Treffer, wartet auf den Treffer. Gibt die Bilder bis dahin zurück (−1 = kein Treffer).
func drive_until_hit(car, speed: float, n0: int, max_frames := 900) -> int:
	for i in max_frames:
		if hits() > n0:
			return i
		car.linear_velocity = Vector3(0, car.linear_velocity.y, -speed)
		await physics_frame
	return -1


func scenario_car(speed: float) -> Dictionary:
	var ped = spawn_ped(FLAT + Vector3(0, 0.05, -10.0))
	var car = await make_car(4.0 + speed * 1.6, speed)
	var n0 := hits()
	var dmg0: float = car.damage
	var f: int = await drive_until_hit(car, speed, n0)
	var out := {"hit": f >= 0, "ped": ped, "car": car}
	if f >= 0:
		var h: Dictionary = sys.last_hit
		out["res"] = h
		out["speed_after"] = Vector3(car.linear_velocity.x, 0, car.linear_velocity.z).length()
		var vmax_up := -99.0
		var vmin_z := 99.0
		for i in 8:
			await physics_frame
			if ped.state == PedClass.State.RAGDOLL and ped.ragdoll != null:
				var pb := Ragdoll.body(ped.ragdoll, "DEF-hips")
				if pb != null:
					vmax_up = maxf(vmax_up, pb.linear_velocity.y)
					vmin_z = minf(vmin_z, pb.linear_velocity.z)
		out["up"] = vmax_up
		out["fwd_z"] = vmin_z
		out["car_dmg"] = car.damage - dmg0
		await frames(260)
		out["state"] = ped.state
	return out


func part_car() -> void:
	print("Spielerauto gegen Passant")
	add_flat_ground()
	main.player.global_position = FLAT + Vector3(0, 1, 60)
	# 3 m/s: Stoß, taumeln, fallen
	var r3: Dictionary = await scenario_car(3.0)
	ok(bool(r3["hit"]), "3 m/s: Treffer erkannt")
	if bool(r3["hit"]):
		var h3: Dictionary = r3["res"]
		ok(str(h3["stage"]) == "stumble", "3 m/s: Stufe Stoß (%s)" % str(h3["stage"]))
		ok(float(h3["damage"]) > 5.0 and float(h3["damage"]) < Balance.PED_HEALTH, "3 m/s: wenig Schaden (%.1f von %.0f)" % [float(h3["damage"]), Balance.PED_HEALTH])
		ok(not bool(h3["killed"]), "3 m/s: überlebt")
		var st3: int = r3["state"]
		ok(st3 != PedClass.State.STAND, "3 m/s: er steht nicht mehr unberührt da (Zustand %d)" % st3)
		ok(float(r3["speed_after"]) < 3.0 and float(r3["speed_after"]) > 1.0, "3 m/s: Auto verliert etwas Tempo (%.2f)" % float(r3["speed_after"]))
	(r3["ped"] as Node).queue_free()
	(r3["car"] as Node).queue_free()
	main.current_vehicle = null
	main.player.set_active(true)
	await frames(5)
	# 7 m/s: Wurf
	var r7: Dictionary = await scenario_car(7.0)
	ok(bool(r7["hit"]), "7 m/s: Treffer erkannt")
	if bool(r7["hit"]):
		var h7: Dictionary = r7["res"]
		ok(str(h7["stage"]) == "hard", "7 m/s: Stufe Wurf (%s)" % str(h7["stage"]))
		ok(float(h7["damage"]) > 25.0, "7 m/s: schwerer Schaden (%.1f)" % float(h7["damage"]))
		ok(float(r7["up"]) > 0.8, "7 m/s: Körper wird nach oben geworfen (%.1f m/s)" % float(r7["up"]))
		ok(float(r7["fwd_z"]) < -2.0, "7 m/s: …und in Fahrtrichtung (−Z) mitgenommen (%.1f m/s)" % float(r7["fwd_z"]))
		ok(float(r7["car_dmg"]) > 0.5, "7 m/s: Delle am Auto (+%.1f)" % float(r7["car_dmg"]))
		ok(float(r7["speed_after"]) < 7.0, "7 m/s: Auto verliert Tempo (%.2f)" % float(r7["speed_after"]))
		ok(int(r7["state"]) in [PedClass.State.RAGDOLL, PedClass.State.KO, PedClass.State.DEAD], "7 m/s: liegt als Ragdoll oder K.O. (Zustand %d)" % int(r7["state"]))
	(r7["ped"] as Node).queue_free()
	(r7["car"] as Node).queue_free()
	main.current_vehicle = null
	main.player.set_active(true)
	await frames(5)
	# 12 m/s: tot
	EV.clear_history()
	var r12: Dictionary = await scenario_car(12.0)
	ok(bool(r12["hit"]), "12 m/s: Treffer erkannt")
	if bool(r12["hit"]):
		var h12: Dictionary = r12["res"]
		ok(str(h12["stage"]) == "lethal" and bool(h12["killed"]), "12 m/s: tödliche Stufe, tot (%s)" % str(h12["stage"]))
		var ped12 = r12["ped"]
		ok(ped12.dead, "12 m/s: der Passant gilt als tot")
		ok(int(r12["state"]) == PedClass.State.DEAD, "12 m/s: er bleibt liegen (Zustand DEAD, war %d)" % int(r12["state"]))
		var crimes := 0
		for e in EV.history:
			if e[0] == &"crime" and str(e[1].get("kind", "")) == "kill":
				crimes += 1
		ok(crimes >= 1, "12 m/s: Verbrechen `kill` an die Polizei gemeldet (%d)" % crimes)
		ok(EV.count("blood_burst") >= 1, "12 m/s: Ereignis `blood_burst` kam (%d)" % EV.count("blood_burst"))
		var gore = main.systems["crime"].gore if main.systems.has("crime") else null
		if gore != null:
			ok(gore.stain_count() >= 1, "12 m/s: ein Blutfleck liegt am Boden (%d)" % gore.stain_count())
	var played: Array = sys._audio.played
	ok("body_hit" in played, "Ton: leichter Aufprall (body_hit) gespielt")
	ok("body_hit_hard" in played, "Ton: harter Aufprall (body_hit_hard) gespielt")
	ok(ResourceLoader.exists("res://assets/audio/impact/body_hit_hard_0.wav"), "Ton: eigene Klangdatei liegt im Ordner assets/audio/impact")
	(r12["ped"] as Node).queue_free()
	(r12["car"] as Node).queue_free()
	main.current_vehicle = null
	main.player.set_active(true)
	await frames(5)


func part_overrun() -> void:
	print("Überrollen")
	# Ein Liegender (K.O., Pose gehalten) mitten auf der Platte, Auto fährt mit 6 m/s darüber
	var ped = spawn_ped(FLAT + Vector3(0, 0.05, -10.0))
	ped.stay_down = true
	ped.health = 200.0
	await frames(3)
	ped.start_ragdoll(Vector3.ZERO)
	var w := 0
	while ped.state != PedClass.State.KO and w < 500:
		await physics_frame
		w += 1
	ok(ped.state == PedClass.State.KO, "Vorbereitung: der Passant liegt K.O. (nach %d Bildern)" % w)
	var h0 := 200.0
	ped.health = h0
	var o0: int = sys.stats["overruns"]
	var b0: int = EV.count("blood_burst")
	var car = await make_car(16.0, 6.0)
	var up_max := 0.0
	var hits0 := hits()
	var healths: Array = []
	for i in 700:
		car.linear_velocity = Vector3(0, car.linear_velocity.y, -6.0)
		await physics_frame
		up_max = maxf(up_max, car.linear_velocity.y)
		if healths.is_empty() or float(healths[healths.size() - 1]) != ped.health:
			healths.append(ped.health)
		if car.global_position.z < FLAT.z - 18.0:
			break
	var o: int = int(sys.stats["overruns"]) - o0
	ok(o == 2, "zwei Achsen rollen über ihn (Überrollungen: %d)" % o)
	ok(hits() - hits0 == 2, "zwei Ereignisse `vehicle_hit_ped` mit overrun (%d)" % (hits() - hits0))
	ok(healths.size() >= 3 and float(healths[1]) < float(healths[0]) and float(healths[2]) < float(healths[1]),
			"der Schaden steigt mit jeder Achse (Gesundheit %s)" % str(healths))
	ok(ped.health < h0 - 20.0, "zusammen deutlich Schaden (%.0f von %.0f)" % [h0 - ped.health, h0])
	ok(EV.count("blood_burst") - b0 >= 2, "Blutspur: je Achse ein `blood_burst` (%d)" % (EV.count("blood_burst") - b0))
	ok(up_max > 0.15, "das Auto holpert (größte Steigung %.2f m/s)" % up_max)
	# Ein Toter wird auch überrollt, ohne Schaden, aber mit Blut und Rutschen
	ped.die(Vector3(0, 0, -1))
	await frames(4)
	for i in 240:                      # der Körper rutscht je nach Zufall noch aus, erst dann liegt er
		if ped.state == PedClass.State.DEAD:
			break
		await physics_frame
	ok(ped.dead and ped.state == PedClass.State.DEAD, "Vorbereitung: er ist tot (Zustand %d)" % ped.state)
	var p0: Vector3 = ped.global_position
	var lay: Vector3 = ped._hips_world()
	var car2 = car
	car2.global_position = FLAT + Vector3(0, 0.4, p0.z - FLAT.z + 12.0)
	car2.linear_velocity = Vector3.ZERO
	car2.rotation = Vector3.ZERO
	await frames(40)
	var o1: int = sys.stats["overruns"]
	for i in 300:
		car2.linear_velocity = Vector3(0, car2.linear_velocity.y, -5.0)
		await physics_frame
		if car2.global_position.z < p0.z - 12.0:
			break
	ok(int(sys.stats["overruns"]) - o1 == 2, "auch ein Toter wird von beiden Achsen überrollt (%d)" % (int(sys.stats["overruns"]) - o1))
	ok(ped._hips_world().distance_to(lay) > 0.3, "die Leiche rutscht mit (%.2f m)" % ped._hips_world().distance_to(lay))      # der Körper, nicht der Knoten: der folgt erst, wenn er wieder liegt
	ok(ped.state == PedClass.State.DEAD and ped.health <= 0.0, "er bleibt tot, nichts wird zerstückelt (Zustand %d)" % ped.state)
	ok("overrun" in sys._audio.played, "Ton: Überrollen (overrun) gespielt")
	ped.queue_free()
	car.queue_free()
	main.current_vehicle = null
	main.player.set_active(true)
	await frames(5)


## Attrappe der Verkehrsrechnung: ein Fahrzeug mit den Feldern, die `impact` liest.
class FakeVeh extends RefCounted:
	var kind := "car"
	var state := "drive"
	var speed := 8.0
	var pos := Vector2.ZERO
	var dir := Vector2(0, -1)
	var hl := 2.0
	var hw := 0.95
	var id := 1


class FakeSim extends RefCounted:
	var vehicles: Array = []


class FakeTraffic extends Node:
	var sim := FakeSim.new()
	var stops: Array = []

	func hit_stop(v, hold := 6.0, horn := true) -> void:
		stops.append([v, hold, horn])
		v.speed = 0.0


func part_traffic() -> void:
	print("Verkehrsauto und Bus (Attrappe)")
	if main.current_vehicle != null:
		main.exit_vehicle()
	main.player.global_position = FLAT + Vector3(0, 0.3, 0)
	var fake := FakeTraffic.new()
	main.add_child(fake)
	main.systems["traffic"] = fake
	for kind in ["car", "bus"]:
		var ped = spawn_ped(FLAT + Vector3(0, 0.05, -20.0))
		var v := FakeVeh.new()
		v.kind = kind
		v.speed = 8.0
		v.hl = 2.0 if kind == "car" else 6.0
		v.hw = 0.95 if kind == "car" else 1.3
		v.pos = Vector2(FLAT.x, FLAT.z - 8.0)
		fake.sim.vehicles.append(v)
		var n0 := hits()
		var s0: int = fake.stops.size()
		var got := false
		for i in 240:
			if v.speed > 0.1:
				v.pos += v.dir * v.speed * (1.0 / 60.0)
			await physics_frame
			if hits() > n0:
				got = true
				break
		ok(got, "%s mit 8 m/s trifft den Passanten im Bremsweg" % kind)
		if got:
			var h: Dictionary = sys.last_hit
			ok(str(h["by"]) == "traffic", "%s: Quelle `traffic`" % kind)
			ok(str(h["stage"]) == ("hard" if kind == "car" else "lethal"), "%s: Stufe %s (Bus wirkt schwerer)" % [kind, str(h["stage"])])
			ok(fake.stops.size() == s0 + 1 and v.speed == 0.0, "%s bremst hart: `hit_stop` gerufen, Tempo 0" % kind)
			ok(float(h["damage"]) > 20.0, "%s: Schaden %.0f" % [kind, float(h["damage"])])
		fake.sim.vehicles.erase(v)
		ped.queue_free()
		await frames(3)
	# zu langsam trifft nichts
	var ped2 = spawn_ped(FLAT + Vector3(0, 0.05, -20.0))
	var slow := FakeVeh.new()
	slow.speed = 1.0
	slow.pos = Vector2(FLAT.x, FLAT.z - 19.0)
	fake.sim.vehicles.append(slow)
	var n1 := hits()
	await frames(60)
	ok(hits() == n1, "ein Auto mit 1 m/s trifft niemanden")
	fake.sim.vehicles.erase(slow)
	ped2.queue_free()
	main.systems.erase("traffic")
	fake.queue_free()
	await frames(2)


func part_real_traffic_stop() -> void:
	print("hit_stop im echten Verkehr")
	var traffic = main.systems.get("traffic")
	ok(traffic != null and traffic.enabled, "Verkehr läuft")
	if traffic == null or not traffic.enabled:
		return
	var v = null
	for c in traffic.sim.vehicles:
		if c.kind == "car":
			v = c
			break
	ok(v != null, "ein Auto im Verkehr gefunden")
	if v == null:
		return
	v.speed = 8.0
	traffic.hit_stop(v, 2.0, false)
	ok(v.speed == 0.0 and v.hazard and v.state == "dwell", "Auto steht, Warnblinker an, Zustand wartend")
	var steps := 0
	while v.state == "dwell" and steps < 400:
		await physics_frame
		steps += 1
	ok(v.state == "drive", "nach der Wartezeit fährt es weiter (nach %d Bildern)" % steps)
	await frames(10)
	ok(not v.hazard, "der Warnblinker ist wieder aus")


func part_tram() -> void:
	print("Bahn")
	var tram = main.systems.get("tram")
	ok(tram != null and tram.enabled, "Bahn läuft")
	if tram == null or not tram.enabled:
		return
	for p in main.peds.peds:
		(p as Node).set_physics_process(false)
		(p as Node3D).global_position = Vector3(900, 0, 900)
	tram.scan_enabled = false
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	var track = tram.rails[0]
	var s0 := 100.0
	var sp: Vector3 = track.pos_at(s0 + 22.0)
	main.player.global_position = Vector3(0, 0.3, 0)
	var ped = spawn_ped(Vector3(sp.x, sp.y + 0.1, sp.z))
	ped.set_physics_process(true)
	var trn = null
	var n0 := hits()
	var c0 := 0
	var scared0: int = tram.passengers.stats.get("scared_by_hit", 0) if tram.passengers != null else 0
	var got := false
	for attempt in 4:
		trn = tram.spawn_test_train(0, s0, 8.0)
		trn.served = true
		c0 = EV.count("tram_crash")
		var early := false
		for i in 400:
			await physics_frame
			if hits() > n0:
				got = true
				break
			if EV.count("tram_crash") > c0:      # ein kreuzendes Auto war zuerst da: Die Bahn bremst zu Recht, neuer Anlauf
				early = true
				break
		if got or not early:
			break
		print("         Anlauf %d: Die Bahn hat vorher ein Fahrzeug getroffen (Tempo %.1f m/s)" % [attempt + 1, trn.v])
		tram.clear_trains()
		await frames(240)
	ok(got, "die Bahn erfasst den Passanten im Gleis")
	if got:
		var h: Dictionary = sys.last_hit
		var v_hit: float = trn.v
		ok(str(h["by"]) == "tram", "Quelle `tram`")
		ok(bool(h["killed"]) and ped.dead, "meist tödlich: der Passant ist tot (Tempo %.1f m/s, Schaden %.0f)" % [float(h["speed"]), float(h["damage"])])
		ok(float(h["speed"]) > 5.0, "die Bahn war schnell (%.1f m/s)" % float(h["speed"]))
		ok(EV.count("tram_crash") > c0, "Ereignis `tram_crash` gemeldet")
		var t_stop := -1.0
		for i in 600:
			await physics_frame
			if trn.v < 0.05:
				t_stop = float(i) / 60.0
				break
		ok(t_stop >= 0.0 and t_stop < 5.0, "die Bahn hält per Notbremse nach %.1f s (aus %.1f m/s)" % [t_stop, v_hit])
		ok(trn.max_decel > 3.0, "Bremsung härter als im Fahrgastbetrieb (%.1f m/s², Notbremse 4)" % trn.max_decel)
		await frames(60 * 4)
		ok(trn.v < 0.05, "sie steht noch (Haltezeit läuft, Tempo %.2f)" % trn.v)
		await frames(60 * 8)
		ok(trn.v > 0.3, "danach fährt sie wieder an (Takt holt sich, Tempo %.2f)" % trn.v)
		if tram.passengers != null:
			ok(int(tram.passengers.stats.get("scared_by_hit", 0)) > scared0, "die Fahrgäste am Bahnsteig reagieren auf `tram_hit`")
	ok("tram_hit" in sys._audio.played, "Ton: Bahn erfasst jemanden (tram_hit) gespielt")
	# Spieler zu Fuß im Gleis, langsame und schnelle Bahn
	tram.clear_trains()
	var results := []
	for v0 in [2.0, 8.0]:
		GS.health = Balance.HEALTH_MAX
		GS.down = false
		var sp2: Vector3 = track.pos_at(s0 + 14.0)
		main.player.global_position = Vector3(sp2.x, 0.3, sp2.z)
		main.player.velocity = Vector3.ZERO
		var t2 = tram.spawn_test_train(0, s0, v0)
		t2.served = true
		var pn0: int = sys.stats["player_tram"]
		for i in 400:
			await physics_frame
			if int(sys.stats["player_tram"]) > pn0:
				break
		var took: float = Balance.HEALTH_MAX - GS.health
		results.append(took)
		ok(int(sys.stats["player_tram"]) > pn0, "Spieler im Gleis wird bei %.0f m/s Anfangstempo erfasst" % v0)
		ok(took > 10.0, "…und nimmt Schaden (%.0f)" % took)
		await frames(30)
		tram.clear_trains()
		await frames(5)
	ok(float(results[0]) < float(results[1]), "langsam weniger Schaden als schnell (%.0f gegen %.0f)" % [float(results[0]), float(results[1])])
	ok(float(results[0]) < 60.0, "bei kleinem Tempo kein sofortiger Tod (%.0f von 100)" % float(results[0]))
	GS.health = Balance.HEALTH_MAX
	GS.down = false


func part_misc() -> void:
	print("Ohne andere Systeme, Testmenü, Stufen")
	ok(sys != null, "System impact ist geladen (%s)" % str(main.systems.keys()))
	var entries := []
	var add := func(group: String, text: String, action: Callable, _all := false) -> void:
		entries.append([group, text, action])
	EV.send("cheats_collect", {"add": add, "place": func(_t: String, _w) -> void: pass})
	var texts := []
	for e in entries:
		texts.append(e[1])
	ok("Passant vor dir erzeugen" in texts, "Testmenü: „Passant vor dir erzeugen“ (Gruppe %s)" % str(entries[0][0] if entries.size() > 0 else "-"))
	var n_before := get_nodes_in_group("pedestrians").size()
	for e in entries:
		if e[1] == "Passant vor dir erzeugen":
			(e[2] as Callable).call()
	ok(get_nodes_in_group("pedestrians").size() == n_before + 1, "…der Knopf stellt einen Passanten hin")
	ok(not ("Bahn losschicken (8 m/s)" in texts), "ohne Bahn kein Knopf „Bahn losschicken“")
	# Stufen als reine Rechnung
	ok(sys.stage_of(1.0) == "shove" and sys.stage_of(3.0) == "stumble" and sys.stage_of(7.0) == "hard" and sys.stage_of(12.0) == "lethal", "Stufen: 1 schieben, 3 Stoß, 7 Wurf, 12 tödlich")
	ok(sys.damage_of(3.0) < sys.damage_of(7.0) and sys.damage_of(7.0) < sys.damage_of(12.0), "Schaden steigt mit dem Tempo (%.0f, %.0f, %.0f)" % [sys.damage_of(3.0), sys.damage_of(7.0), sys.damage_of(12.0)])
	ok(sys.damage_of(9.2) > Balance.PED_HEALTH * 0.9, "ab etwa 9 m/s ist es meist tödlich (Schaden %.0f gegen %.0f Gesundheit)" % [sys.damage_of(9.2), Balance.PED_HEALTH])


## Kosten: Im echten Stadtbild (Verkehr, Bahn, Passanten) mit dem Spieler im Auto die Rechnung des Systems zeitlich messen.
func part_cost() -> void:
	print("Kosten pro Bild")
	var car = main.spawn_vehicle("klein", Color(0.3, 0.3, 0.3), Transform3D(Basis.IDENTITY, main.player_pos() + Vector3(0.0, 1.0, 6.0)))
	main.enter_vehicle(car)
	await frames(90)
	var peds := get_nodes_in_group("pedestrians").size()
	var n := 600
	var total := 0
	var times: Array = []
	for i in n:
		var t0 := Time.get_ticks_usec()
		sys._physics_process(1.0 / 60.0)
		var dt := Time.get_ticks_usec() - t0
		total += dt
		times.append(dt)
	times.sort()
	var worst: int = times[times.size() - 1]
	var p99: int = times[int(float(times.size()) * 0.99)]
	var avg_ms := float(total) / float(n) / 1000.0
	print("  %d Passanten in der Gruppe, Mittel %.3f ms, 99. Perzentil %.3f ms, schlimmster Aufruf %.3f ms" % [peds, avg_ms, float(p99) / 1000.0, float(worst) / 1000.0])
	ok(avg_ms < 1.5, "Rechnung im Mittel unter 1,5 ms pro Bild (%.3f ms)" % avg_ms)
	# Einzelne Ausreißer kommen von der Last des Rechners (Planer, Speicherbereinigung), darum zählt das 99. Perzentil, der schlimmste
	# Aufruf nur mit großer Grenze
	ok(float(p99) / 1000.0 < 8.0, "99 von 100 Aufrufen unter 8 ms (%.3f ms)" % (float(p99) / 1000.0))
	ok(float(worst) / 1000.0 < 40.0, "kein Aufruf über 40 ms (%.3f ms)" % (float(worst) / 1000.0))


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	PedClass = load("res://scripts/pedestrian.gd")
	GS.save_path = "user://check_impact_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	# Teil A: Auto, Überrollen, Verkehr-Attrappe (mit Verkehr und Blut-System für hit_stop und Flecken)
	await new_main({"systems": "impact,crime,traffic", "nocustomers": "1", "nopatrol": "1", "traffic_seed": "3"})
	ok(sys != null, "System impact ist geladen")
	if sys == null:
		print("\n%d Prüfungen, %d Fehler" % [checks, failures])
		quit(1)
		return
	await part_car()
	await part_overrun()
	await part_real_traffic_stop()
	await part_traffic()
	main.queue_free()
	await frames(3)
	# Teil B: Bahn mit Passanten und dem Spieler
	await new_main({"systems": "impact,tram,crime", "nocustomers": "1", "nopatrol": "1"})
	await part_tram()
	main.queue_free()
	await frames(3)
	# Teil C: allein
	await new_main({"systems": "impact", "nocustomers": "1", "nopatrol": "1"})
	await part_misc()
	main.queue_free()
	await frames(3)
	# Teil D: Kosten im Stadtbild
	await new_main({"systems": "impact,traffic,tram,crime", "nopatrol": "1", "traffic_seed": "3"})
	await part_cost()
	main.queue_free()
	await frames(3)
	GS.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)

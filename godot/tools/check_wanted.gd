extends SceneTree
## Prüft das System „Fahndung“ (Auftrag 55, Strang „wanted“): Zeugen (sieht / sieht nicht / Anruf bricht ab / ohne Zeugen kein
## Alarm), Fahndungsstufen (steigen, sinken über simulierte Zeit, Verstecken, Fahrzeugwechsel, Wiedererkennung), Streifenwagen
## im Spurnetz (erreicht das Ziel, Sirene, Beamte steigen aus, Verkehr weicht aus, keine Überlappung), Straßensperren, Rettungswagen
## (belebt Verletzte, deckt Tote zu und räumt ab), Feuerwehr, Sterne und Pfeil im HUD, Spielstand, Lauf allein.
## Alles mit Zahlen, ohne Bild, endet immer mit quit().
##   godot --headless --path godot --script tools/check_wanted.gd
## Teile: `-- --only=lonely|witness|level|cars|ems|ems2`; ohne Angabe laufen level, witness, cars und die Anzeige (ems und ems2
## brauchen je etwa zwei Minuten und laufen einzeln). Läuft mit `--systems=traffic,crime,wanted,cheats`.

var failures = 0
var checks = 0
var main: Node
var tr: Node
var w: Node
var ev: Node
var gs: Node
var PedC
var WS
var WB
var seen_events := {}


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


## n Bilder, in jedem zusätzlich `extra` Schritte der Verkehrssimulation (Zeitraffer, der Verkehr fährt dann schneller als die Uhr).
func lapse(n: int, extra := 10) -> void:
	for i in n:
		if tr != null and tr.enabled:
			for k in extra:
				tr.sim.step(1.0 / 25.0)
			tr.call("_handle_events")
			tr.call("_sync_bodies")
		await physics_frame


func _initialize() -> void:
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	PedC = load("res://scripts/pedestrian.gd")
	WS = load("res://scripts/wanted/wanted_system.gd")
	WB = load("res://scripts/wanted/wanted_balance.gd")
	gs.save_path = "user://check_wanted_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	var sys_list := "traffic,crime,wanted,cheats"
	var only := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--only="):
			only = String(a).substr(7)
		if String(a).begins_with("--systems="):
			sys_list = String(a).substr(10)
	if only == "lonely":
		sys_list = "wanted"
	main.args = {"systems": sys_list, "nocustomers": "1", "hour": "8.5"}
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	tr = main.systems.get("traffic")
	w = main.systems.get("wanted")
	ok(w != null and w.enabled, "System wanted ist geladen")
	if w == null or not w.enabled:
		_finish()
		return
	for name in ["wanted_level", "wanted_reported", "wanted_description", "witness_calling", "witness_aborted",
			"emergency_dispatched", "emergency_arrived", "ped_revived"]:
		var nm: String = name
		seen_events[nm] = 0
		ev.on(nm, func(_d: Dictionary) -> void: seen_events[nm] = int(seen_events[nm]) + 1)
	if only == "lonely":
		await _check_lonely()
		_finish()
		return
	ok(tr != null and tr.enabled, "Verkehr läuft")
	await frames(30)
	var all := only == ""
	var parts := only.split(",")
	if all or parts.has("level"):
		await _check_levels()
	if all or parts.has("witness"):
		await _check_witnesses()
	if all or parts.has("cars"):
		await _check_cars()
	if all or parts.has("spread"):
		_check_spread()
	if parts.has("ems"):
		await _check_ems()
	if parts.has("ems2"):
		await _check_ems_more()
	if all:
		await _check_hud_save()
	_finish()


func _finish() -> void:
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func player_pos() -> Vector3:
	return main.player.global_position


func calm() -> void:
	w.clear("test")
	w.seen_override = 0
	gs.set_attention(0.0)
	gs.down = false


# ====================================================================================================== Stufen

## Ein Ort, an dem im Umkreis von 50 m weder Passanten noch Beamte stehen (für „niemand sieht es“).
func _empty_spot() -> Vector3:
	var best := Vector3(-215.0, 0.0, -215.0)
	var best_d := -1.0
	var x := WorldArea.RECT.position.x
	while x <= WorldArea.RECT.end.x:
		var z := WorldArea.RECT.position.y
		while z <= WorldArea.RECT.end.y:
			var p := Vector3(x, 0.0, z)
			var nearest := 1.0e9
			for n in get_nodes_in_group("pedestrians"):
				nearest = minf(nearest, Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length())
			if nearest > best_d:
				best_d = nearest
				best = p
			z += 55.0
		x += 55.0
	return best


func _check_levels() -> void:
	print("-- Fahndungsstufen")
	calm()
	var prev := -1
	var mono := true
	for i in 5:
		var at: float = WB.STAR_AT[i]
		if WS.level_for(at - 0.01) != i or WS.level_for(at) != i + 1:
			mono = false
	ok(mono and WS.level_for(0.0) == 0 and WS.level_for(500.0) == 5, "Schwellen: Stufe 1 bis 5 ab den Werten in der Balance-Datei")
	# Verbrechen, das niemand sieht, ändert nichts (Gasse, Nacht)
	var far := _empty_spot()
	ok(w.find_witnesses(far).is_empty(), "am entlegenen Ort gibt es keine Zeugen")
	var h0: float = w.heat
	ev.send("crime", {"kind": "kill", "pos": far, "severity": 100})
	await frames(5)
	ok(w.witnesses.is_empty() and w.heat == h0 and gs.attention == 0.0, "ohne Zeugen und ohne Streife kein Alarm (Wert %.1f, Aufmerksamkeit %.1f)" % [w.heat, gs.attention])
	# Stufen steigen
	var seen_levels: Array = []
	for lv in [1, 2, 3, 4, 5]:
		w.set_level(lv)
		seen_levels.append(w.level)
	ok(seen_levels == [1, 2, 3, 4, 5], "set_level setzt Stufe 1 bis 5 genau: %s" % str(seen_levels))
	# Sinken über simulierte Zeit, je höher die Stufe, desto länger
	var times := {}
	for lv in [1, 3, 5]:
		calm()
		w.set_level(lv)
		var t := 0.0
		while w.level > 0 and t < 600.0:
			w._clock += 0.25
			w._tick_level(0.25)
			t += 0.25
		times[lv] = t
	print("   Zeit bis Stufe 0: Stufe 1 %.0f s, Stufe 3 %.0f s, Stufe 5 %.0f s" % [times[1], times[3], times[5]])
	ok(times[1] < times[3] and times[3] < times[5] and times[5] < 600.0, "Stufen sinken außer Sicht, höhere brauchen länger (%.0f < %.0f < %.0f s)" % [times[1], times[3], times[5]])
	# Gesehen: kein Sinken
	calm()
	w.set_level(3)
	w.seen_override = 1
	var h3: float = w.heat
	for i in 80:
		w._clock += 0.25
		w._tick_level(0.25)
	ok(w.level == 3 and w.heat >= h3 - 0.001 and w.recognized, "wer gesehen wird, verliert keinen Stern (Wert %.1f)" % w.heat)
	# Verstecken im Laden, Fahrzeugwechsel: schneller
	calm()
	w.set_level(3)
	var plain := _decay_time(3, false, false)
	var shop := _decay_time(3, true, false)
	var swapped := _decay_time(3, false, true)
	print("   Stufe 3 sinkt in %.0f s, im Laden %.0f s, nach Fahrzeugwechsel %.0f s" % [plain, shop, swapped])
	ok(shop < plain * 0.5, "im Laden verstecken senkt die Stufe viel schneller")
	ok(swapped < plain * 0.7, "ein anderes Fahrzeug senkt die Stufe schneller (Täterbeschreibung passt nicht mehr)")
	# Wiedererkennung: in neuem Fahrzeug erst nach einer Weile
	calm()
	w.set_level(2)
	w.description = {"key": "veh:424242", "on_foot": false, "model": "klein", "color_name": "rot", "text": "klein, rot"}
	w.seen_override = 1
	w._clock += 1.0
	w._tick_level(0.5)
	var first_seen: bool = w.recognized
	for i in 14:
		w._clock += 0.25
		w._tick_level(0.25)
	ok(not first_seen and w.recognized and String(w.description["key"]) == "foot", "andere Beschreibung: erst nach %.0f s Sicht erkennt die Streife den Täter neu" % WB.RECOGNIZE_TIME)
	# Zu Fuß suchen am letzten Ort (Stufe 1)
	calm()
	var patrol = main.patrol
	w.set_level(1)
	w.last_known = player_pos() + Vector3(20.0, 0.0, 0.0)
	w._search_here()
	ok(patrol != null and patrol.search_left > 0.0 and patrol.search_pos.distance_to(w.last_known) < 6.0, "Stufe 1: die Streife sucht am letzten bekannten Ort")
	await frames(120)
	var lead: Node3D = patrol.officers[0]
	var moved_closer: bool = lead.global_position.distance_to(patrol.search_pos) < 80.0
	ok(moved_closer, "der Streifenführer geht dorthin (noch %.0f m)" % lead.global_position.distance_to(patrol.search_pos))
	# Stufe 5: Beamte schießen sofort
	calm()
	w.set_level(5)
	await frames(60)
	ok(patrol.hostile_left > 0.0, "Stufe 5: die Streife ist sofort bewaffnet feindlich")
	calm()
	await frames(10)
	ok(w.level == 0, "Aufheben: Stufe 0")


func _decay_time(lv: int, shop: bool, swap: bool) -> float:
	calm()
	w.set_level(lv)
	w._in_shop = shop
	if swap:
		w.description = {"key": "veh:777", "on_foot": false, "model": "x", "color_name": "x", "text": "x"}
	var t := 0.0
	while w.level > 0 and t < 900.0:
		w._clock += 0.25
		w._tick_level(0.25)
		t += 0.25
	w._in_shop = false
	return t


# ====================================================================================================== Zeugen

func _make_ped(seed_value: int, pos: Vector3, yaw: float) -> Node:
	var p = PedC.new()
	p.name = "Pruef%d" % seed_value
	main.peds.add_child(p)
	p.setup(seed_value)
	p.global_position = pos
	p.stand_still(false)
	p.look_yaw = yaw
	return p


func _check_witnesses() -> void:
	print("-- Zeugen")
	calm()
	# Ein freier Platz vor dem Spieler
	var center: Vector3 = player_pos() + Vector3(0.0, 0.0, 0.0)
	var crime_pos: Vector3 = center
	var a = _make_ped(910001, center + Vector3(9.0, 0.0, 0.0), atan2(-9.0, 0.0))
	var b = _make_ped(910002, center + Vector3(-9.0, 0.0, 0.0), atan2(9.0, 0.0) + PI)   # schaut weg
	var c = _make_ped(910003, center + Vector3(0.0, 0.0, 70.0), atan2(0.0, -70.0))    # zu weit
	var d = _make_ped(910004, center + Vector3(2.0, 0.0, 1.5), 0.0)                     # direkt daneben
	a.look_yaw = atan2(crime_pos.x - a.global_position.x, crime_pos.z - a.global_position.z)
	b.look_yaw = atan2(crime_pos.x - b.global_position.x, crime_pos.z - b.global_position.z) + PI
	c.look_yaw = atan2(crime_pos.x - c.global_position.x, crime_pos.z - c.global_position.z)
	var found: Array = w.find_witnesses(crime_pos)
	ok(found.has(a), "Zeuge: schaut her, 9 m, freie Sicht: er sieht es")
	ok(not found.has(b), "Zeuge: schaut weg: er sieht es nicht")
	ok(not found.has(c), "Zeuge: 70 m entfernt: er sieht es nicht")
	ok(found.has(d), "Zeuge: ganz nah (merkt es auch im Rücken)")
	# Anruf, getroffen: bricht ab
	var calls0: int = w.stats["calls"]
	var aborted0: int = w.stats["calls_aborted"]
	var rep0: int = w.stats["reports"]
	ev.send("crime", {"kind": "assault", "pos": crime_pos, "severity": 30})
	ok(w.witnesses.size() >= 1 and w.stats["calls"] > calls0, "ein Verbrechen mit Zeugen startet Anrufe (%d)" % w.witnesses.size())
	var calling_ped: Node = w.witnesses[0]["ped"] if not w.witnesses.is_empty() else null
	ok(seen_events["witness_calling"] > 0, "Ereignis witness_calling")
	var total: float = w.witnesses[0]["total"] if not w.witnesses.is_empty() else 0.0
	ok(total >= WB.WITNESS_CALL_MIN and total <= WB.WITNESS_CALL_MAX, "Anrufdauer %.1f s liegt zwischen %.0f und %.0f s" % [total, WB.WITNESS_CALL_MIN, WB.WITNESS_CALL_MAX])
	# alle Zeugen werden getroffen: kein Anruf kommt durch
	for e in w.witnesses.duplicate():
		var pp = e["ped"]
		if is_instance_valid(pp):
			pp.take_shot(Vector3.FORWARD, 500.0, crime_pos, pp.global_position + Vector3(0, 1.5, 0))
	await frames(10)
	ok(w.witnesses.is_empty() and w.stats["calls_aborted"] > aborted0 and w.stats["reports"] == rep0, "getroffene Zeugen rufen nicht an (abgebrochen: %d)" % (w.stats["calls_aborted"] - aborted0))
	ok(seen_events["witness_aborted"] > 0, "Ereignis witness_aborted")
	# Ein Zeuge ruft an: Meldung kommt
	calm()
	gs.set_attention(0.0)
	var e1 = _make_ped(910011, center + Vector3(8.0, 0.0, 2.0), 0.0)
	w._cooldown.clear()
	for old in [a, b, c, d]:
		if is_instance_valid(old):
			old.global_position = center + Vector3(0.0, 0.0, 150.0)        # weit weg stellen
	e1.look_yaw = atan2(crime_pos.x - e1.global_position.x, crime_pos.z - e1.global_position.z)
	var desc0: int = seen_events["wanted_description"]
	ev.send("crime", {"kind": "run_over", "pos": crime_pos, "severity": 60})
	var waiting_for_report := 0
	while w.stats["reports"] == rep0 and waiting_for_report < 900:
		await physics_frame
		waiting_for_report += 1
	ok(w.stats["reports"] > rep0, "nach dem Anruf (%.1f s) kommt die Meldung bei der Polizei an" % (waiting_for_report / 60.0))
	ok(w.heat > 0.0 and w.last_known.distance_to(crime_pos) < 45.0, "Fahndungswert %.1f, letzter bekannter Ort beim Täter" % w.heat)
	ok(gs.attention > 0.0 and gs.attention <= WB.REPORT_ATTENTION_MAX, "die Polizei bekommt Aufmerksamkeit (%.0f), aber keine Verfolgung durch die Meldung allein" % gs.attention)
	ok(not w.description.is_empty() and seen_events["wanted_description"] > desc0, "Täterbeschreibung steht: %s" % String(w.description.get("text", "")))
	ok(seen_events["wanted_reported"] > 0, "Ereignis wanted_reported")
	for p in [a, b, c, d, e1]:
		if is_instance_valid(p):
			p.queue_free()
	# Farbnamen
	ok(WS.color_name(Color(0.9, 0.1, 0.1)) == "rot" and WS.color_name(Color(0.1, 0.1, 0.1)) == "schwarz" and WS.color_name(Color(0.2, 0.3, 0.9)) == "blau", "Farbnamen im Fahndungsbild")


# ====================================================================================================== Streifenwagen

## Hilfe für die Fehlersuche: warum steht ein Einsatzfahrzeug seit langem?
func _print_stall(v) -> void:
	var sim = tr.sim
	print("   STAND: lane %d ri %d/%d s %.1f rs %.1f speed %.2f state %s blocked_by %d next_df %.1f wait %.1f lat %.2f yield %s pass %s" % [v.lane, v.ri, v.route.size(), v.s, v.rs, v.speed, v.state, v.blocked_by, v.next_df, v.wait, v.lat, str(v.em_yield), str(v.em_pass)])
	for o in sim.vehicles:
		if o.id == v.blocked_by or (o != v and o.pos.distance_to(v.pos) < 14.0):
			print("      nahe: id %d %s state %s lane %d s %.1f lat %.2f speed %.2f yield %s hl %.1f hw %.1f dwell %.1f dist %.1f" % [o.id, o.kind, o.state, o.lane, o.s, o.lat, o.speed, str(o.em_yield), o.hl, o.hw, o.dwell, o.pos.distance_to(v.pos)])
	for j in range(v.ri, mini(v.route.size(), v.ri + 3)):
		var l: int = v.route[j]
		print("      Weg %d: Spur %d Bogen %s Nutzer %d" % [j, l, str(sim.net.is_arc[l]), sim.users.get(l, []).size()])


func _check_cars() -> void:
	print("-- Streifenwagen, Sperren, Sonderrecht")
	calm()
	ok(WS.new().get_script() != null, "Skript lädt")
	var traffic = tr
	# Wagen aus den Stufen-Prüfungen (mit den schärferen Werten fahren mehr) stehen noch im Netz: erst wegräumen
	for old in traffic.emergency_vehicles():
		traffic.sim.remove_vehicle(old, "test")
	await frames(5)
	var target: Vector3 = player_pos() + Vector3(25.0, 0.0, 10.0)
	var overlaps_max := 0
	var u: Dictionary = w.dispatch_patrol_car(target)
	var tries := 0
	while u.is_empty() and tries < 12:    # beim Start stehen Autos auf den Einfahrten, nach ein paar Sekunden ist eine frei
		await lapse(5, 20)
		u = w.dispatch_patrol_car(target)
		tries += 1
	ok(not u.is_empty(), "ein Streifenwagen fährt an einer Einfahrt los")
	if u.is_empty():
		return
	var v = u["veh"]
	ok(v.kind == "police" and v.siren and v.is_emergency(), "Fahrzeugart police mit Sirene")
	ok(v.node != null and v.node.get("_emergency") != null, "Körper mit Dachbalken, Licht und Sirene")
	ok(WS != null and load("res://scripts/life/traffic/traffic_emergency.gd").siren_stream().get_length() > 1.2, "Sirene als Klang vorhanden (%.1f s)" % load("res://scripts/life/traffic/traffic_emergency.gd").siren_stream().get_length())
	# Ein normales Auto weiter vorne auf dem Weg: es muss Platz machen
	var placed = null
	for ds in [20.0, 16.0, 24.0, 28.0, 32.0, 38.0, 46.0, 55.0, 65.0, 80.0]:
		var j := v.ri as int
		while j < v.route.size() - 1 and v.rs + ds >= v.rstart[j + 1]:
			j += 1
		placed = traffic.sim._try_place(v.route[j], v.rs + ds - v.rstart[j], "car")
		if placed != null:
			break
	ok(placed != null, "ein normales Auto steht auf dem Weg des Streifenwagens")
	var t0: float = traffic.sim.time
	var guard := 0
	var max_lat := 0.0
	var still := 0
	while u["state"] == "going" and guard < 3500:
		await lapse(1, 10)
		guard += 1
		still = still + 1 if v.speed < 0.05 else 0
		if still == 100:
			_print_stall(v)
			break
		for o in traffic.sim.vehicles:
			if not o.is_emergency() and o.kind != "bike" and o.kind != "scooter":
				max_lat = maxf(max_lat, absf(o.lat))
		if guard % 8 == 0:
			overlaps_max = maxi(overlaps_max, traffic.sim.overlaps(0.05))
	var dt: float = traffic.sim.time - t0
	ok(u["state"] != "going", "der Streifenwagen erreicht sein Ziel im Spurnetz nach %.0f s Simulationszeit" % dt)
	ok(dt < 150.0, "die Fahrt dauert höchstens 150 s (%.0f s)" % dt)
	var stop_pos := Vector3(v.pos.x, 0.0, v.pos.y)
	ok(stop_pos.distance_to(target) < 60.0, "er steht in %.0f m Abstand zum Ziel" % stop_pos.distance_to(target))
	ok(v.arrived or v.state == "wreck", "Fahrzeug steht (angekommen)")
	ok(traffic.sim.stats.get("yielded_cars", 0) >= 1, "Verkehr weicht aus: %d Fahrzeug(e) machen Platz (Zähler)" % int(traffic.sim.stats.get("yielded_cars", 0)))
	print("   weichendes Auto rückte bis %.2f m seitlich, Überlappungen höchstens %d" % [max_lat, overlaps_max])
	ok(max_lat > 0.4, "das Auto vor dem Streifenwagen rückte nach rechts (%.2f m)" % max_lat)
	ok(overlaps_max == 0, "keine Überlappung von Fahrzeugen während der Fahrt (%d)" % overlaps_max)
	await frames(2)
	# Beamte steigen nacheinander aus (Fahrer zuerst, dann je 0,45 s später): erst im Wagen, dann an der Tür
	ok(u["officers"].size() < WB.OFFICERS_PER_CAR, "beim Halten steigt noch nicht alles aus (%d im Wagen/Ausstieg)" % u["officers"].size())
	var exit_frames := 0
	while not (u.get("exits", []) as Array).is_empty() and exit_frames < 600:
		await frames(1)
		exit_frames += 1
	ok((u.get("exits", []) as Array).is_empty(), "alle Beamten sind ausgestiegen nach %d Bildern" % exit_frames)
	await frames(10)
	ok(u["officers"].size() == WB.OFFICERS_PER_CAR, "drei Beamte steigen aus (%d)" % u["officers"].size())
	var near := true
	for o in u["officers"]:
		if is_instance_valid(o) and Vector2(o.global_position.x - v.pos.x, o.global_position.z - v.pos.y).length() > 12.0:
			near = false
	ok(near, "die Beamten stehen beim Wagen")
	ok(main.patrol.reinforcements.size() >= 2 and u["officers"][0].is_in_group("officers"), "Beamte gehören zu den Beamten der Streife (Gruppe officers)")
	# Wagen fährt weiter und verschwindet
	w._release_unit(u)
	var left := 0
	while traffic.sim.vehicles.has(v) and left < 3000:
		await lapse(1, 10)
		left += 1
	ok(not traffic.sim.vehicles.has(v), "nach dem Einsatz fährt der Wagen zur Ausfahrt und ist weg (%d Bilder)" % left)
	await frames(5)
	ok(not w.units.has(u), "die Einheit ist abgeschlossen")
	# Stufe 3: Wagen kommen von selbst
	calm()
	w.set_level(3)
	var sent0: int = w.stats["cars_sent"]
	for i in 14:
		await lapse(30, 6)
		if w.heat < WB.STAR_AT[2] + 8.0:
			w.set_heat(WB.STAR_AT[2] + 20.0)      # der Wert sinkt ungesehen: für die Prüfung halten wir die Stufe
	print("   Stufe %d, Wert %.1f, Uhr %.1f, nächster Wagen ab %.1f, Wagen %d, em_failed %s" % [w.level, w.heat, w._clock, w._next_car_at, w.stats["cars_sent"], str(traffic.sim.stats.get("em_failed", 0))])
	ok(w.stats["cars_sent"] > sent0, "Stufe 3: Streifenwagen werden losgeschickt (%d)" % (w.stats["cars_sent"] - sent0))
	ok(w._count_units("patrol") <= WB.CARS_MAX, "höchstens %d Streifenwagen gleichzeitig" % WB.CARS_MAX)
	# Stufe 4: Sperren
	w.set_level(4)
	var blocks0: int = w.stats["blocks"]
	for i in 10:
		await lapse(30, 6)
		if w.level < 4:
			w.set_level(4)
	ok(w.stats["blocks"] > blocks0, "Stufe 4: Straßensperren an den Ausfahrten (%d)" % (w.stats["blocks"] - blocks0))
	var waited := 0
	var block_u: Dictionary = {}
	while block_u.is_empty() and waited < 2500:
		await lapse(1, 12)
		waited += 1
		if waited % 40 == 0 and w.heat < WB.STAR_AT[3] + 8.0:
			w.set_heat(WB.STAR_AT[3] + 20.0)
		for x in w.units:
			if String(x["role"]) == "block" and String(x["state"]) == "arrived":
				block_u = x
	ok(not block_u.is_empty() and block_u["veh"].state == "wreck", "eine Sperre steht quer und bleibt stehen")
	# Die Beamten steigen nacheinander aus (`EXIT_STAGGERED`): Wird die Sperre genau im Bild ihrer Ankunft gefunden, sitzen noch alle drin
	for i in 20:
		if block_u.is_empty() or not (block_u["officers"] as Array).is_empty():
			break
		await lapse(10, 6)
	var holders := 0
	if not block_u.is_empty():
		for o in block_u["officers"]:
			if is_instance_valid(o) and o.get_meta("block", false):
				holders += 1
	ok(holders >= 1, "Beamte bleiben an der Sperre (%d)" % holders)
	ok(main.patrol.all_cops().size() <= WB.TEAM_LIMIT, "nie mehr als %d Beamte auf der Karte (%d)" % [WB.TEAM_LIMIT, main.patrol.all_cops().size()])
	ok(traffic.sim.overlaps(0.05) == 0, "auch mit Sperren keine Überlappung")
	# Aufheben: alles fährt ab
	calm()
	await lapse(900, 12)
	var gone := true
	for x in w.units:
		if String(x["role"]) in ["patrol", "block"] and String(x["state"]) != "leaving":
			gone = false
	ok(gone, "bei Stufe 0 fahren alle Wagen und Sperren ab")


# ====================================================================================================== Rettung und Feuerwehr

func _check_ems() -> void:
	print("-- Rettungsdienst und Feuerwehr")
	calm()
	var pl: Vector3 = player_pos()
	_make_ped(920001, pl + Vector3(7.0, 0.0, 3.0), 0.0)
	var ped = w.spawn_injured_near(pl)
	ok(ped != null, "ein Verletzter liegt in der Nähe")
	if ped == null:
		return
	await frames(90)
	ok(ped.stay_down and not ped.dead, "er ist schwer verletzt (bleibt unten)")
	w.report_injured(ped, 0.0)
	var sent0: int = w.stats["ems_sent"]
	await frames(5)
	ok(w.stats["ems_sent"] > sent0, "ein Rettungswagen fährt los")
	var unit: Dictionary = {}
	for x in w.units:
		if String(x["role"]) == "ems":
			unit = x
	ok(not unit.is_empty() and unit["veh"].kind == "ambulance", "Fahrzeugart ambulance")
	var guard := 0
	var revived0: int = w.stats["revived"]
	while w.stats["revived"] == revived0 and guard < 6000:
		await lapse(1, 8)
		guard += 1
	ok(w.stats["revived"] > revived0, "die Sanitäter beleben den Verletzten (nach %d Bildern)" % guard)
	await frames(30)
	ok(not ped.stay_down and not ped.dead and ped.health > 0.0, "er ist nicht mehr schwer verletzt (Gesundheit %.0f)" % ped.health)
	ok(seen_events["ped_revived"] > 0, "Ereignis ped_revived")
	var up := false
	guard = 0
	while guard < 900 and not up:
		await lapse(1, 8)
		guard += 1
		up = ped.state in [PedC.State.PAUSE, PedC.State.WANDER, PedC.State.FLEE, PedC.State.STAND, PedC.State.GETUP]
	ok(up, "er steht wieder auf und ist ein Passant (Zustand %d)" % ped.state)
	# Crew steigt wieder ein, Wagen fährt ab
	guard = 0
	while w.units.has(unit) and guard < 4000:
		await lapse(1, 10)
		guard += 1
	ok(not w.units.has(unit), "der Rettungswagen ist nach dem Einsatz weg (%d Bilder)" % guard)
	var crew_left := 0
	for n in get_nodes_in_group("pedestrians"):
		if n.has_meta("crew"):
			crew_left += 1
	ok(crew_left == 0, "keine Sanitäter bleiben im Bild")


## Zweiter Teil des Rettungsdienstes (eigener Aufruf `--only=ems2`, damit jeder Lauf unter 250 s bleibt).
func _check_ems_more() -> void:
	print("-- Rettungsdienst: Tote, Feuerwehr")
	calm()
	var guard := 0
	# Tote werden zugedeckt und abgeräumt
	_make_ped(920002, player_pos() + Vector3(-6.0, 0.0, 4.0), 0.0)
	var dead_ped = w.spawn_injured_near(player_pos())
	ok(dead_ped != null, "noch ein Passant für den Toten")
	if dead_ped != null:
		w.collect_dead = false                 # hier der kurze Weg (Spieler weit weg); das Abholen mit dem Wagen prüft `check_rescue`
		dead_ped.die(Vector3.FORWARD)
		await frames(60)
		w.report_injured(dead_ped, 0.0)
		var covered0: int = w.stats["covered"]
		var removed0: int = w.stats["removed"]
		guard = 0
		while w.stats["covered"] == covered0 and guard < 6000:
			await lapse(1, 8)
			guard += 1
		ok(w.stats["covered"] > covered0, "die Sanitäter decken den Toten zu (%d Bilder)" % guard)
		var blanket = null
		for inc in w.incidents:
			if inc["target"] == dead_ped and inc.has("blanket"):
				blanket = inc["blanket"]
		ok(blanket != null and is_instance_valid(blanket), "eine Decke liegt über ihm")
		# erst packen die Sanitäter zusammen und laufen zum Wagen (am Platz hält er bis zu 80 m weg), dann wird abgeräumt
		guard = 0
		while w.units.any(func(u): return u["state"] == "job") and guard < 4000:
			await lapse(1, 10)
			guard += 1
		ok(guard < 4000, "die Sanitäter fahren wieder ab (%d Bilder)" % guard)
		guard = 0
		while w.stats["removed"] == removed0 and guard < 1500:
			await lapse(1, 10)
			guard += 1
		ok(w.stats["removed"] > removed0, "nach %.0f s ist er abgeräumt, kein langes Verweilen" % WB.EMS_REMOVE_AFTER)
		await frames(5)
		ok(blanket == null or not is_instance_valid(blanket), "die Decke ist weg")
		ok(not dead_ped.dead, "an seiner Stelle läuft wieder ein Passant")
	# Feuerwehr: ein brennendes Wrack wird gelöscht
	var src := GDScript.new()
	src.source_code = "extends Node3D\nvar burning := true\nvar _fire_t := -1.0\nfunc _extinguish() -> void:\n\tburning = false\n"
	src.reload()
	var wreck := Node3D.new()
	wreck.set_script(src)
	main.add_child(wreck)
	wreck.global_position = player_pos() + Vector3(20.0, 0.0, 0.0)
	var fires0: int = w.stats["fires_out"]
	ev.send("vehicle_burning", {"vehicle": wreck, "pos": wreck.global_position})
	var ft: Dictionary = {}
	guard = 0
	while w.stats["fires_out"] == fires0 and guard < 7000:
		await lapse(1, 12)
		guard += 1
	for x in w.units:
		if String(x["role"]) == "fire":
			ft = x
	ok(w.stats["fires_out"] > fires0 and not wreck.burning, "die Feuerwehr löscht das brennende Wrack (nach %d Bildern)" % guard)
	ok(wreck._fire_t > 1.0e6, "es zündet nicht gleich wieder")
	wreck.queue_free()


# ====================================================================================================== Anzeige, Spielstand

func _check_hud_save() -> void:
	print("-- Anzeige, Spielstand, Festnahme")
	calm()
	# Die Anzeige folgt der Stufe sofort (nicht erst im nächsten Zeichenbild): Ursache der schwankenden Fehler war, dass sie nur in
	# `_process` nachzog, die Prüfung aber nur Physik-Schritte abwartet (unter Last laufen mehrere davon je Bild).
	w.set_level(3)
	ok(w.hud.panel_visible() and w.hud.lit_stars() == 3, "HUD: Stufe 3 steht sofort in der Anzeige")
	await frames(3)
	ok(w.hud.panel_visible() and w.hud.lit_stars() == 3, "HUD: drei Sterne leuchten")
	await process_frame
	await process_frame
	ok(w.hud.panel_visible() and w.hud.lit_stars() == 3, "HUD: bleibt nach Zeichenbildern an (kein Verschwinden)")
	w.set_level(0)
	ok(not w.hud.panel_visible(), "HUD: Stufe 0 schließt sofort")
	await frames(3)
	ok(not w.hud.panel_visible(), "HUD: bei Stufe 0 keine Anzeige")
	w.set_level(4)
	ok(w.hud.level == 4, "HUD kennt Stufe 4 ohne Wartezeit")
	await frames(2)
	var cam: Camera3D = main.player.camera
	var behind: Vector3 = cam.global_position + cam.global_transform.basis.z * 60.0
	var in_front: Vector3 = cam.global_position - cam.global_transform.basis.z * 20.0
	var arrow_back: Dictionary = w.hud.arrow_for(behind, Vector2(1152.0, 648.0))
	var arrow_front: Dictionary = w.hud.arrow_for(in_front, Vector2(1152.0, 648.0))
	ok(not arrow_back.is_empty() and Rect2(Vector2.ZERO, Vector2(1152.0, 648.0)).has_point(arrow_back["pos"]), "Pfeil am Rand zeigt zur Streife hinter dir")
	ok(arrow_front.is_empty(), "Streife im Bild: kein Pfeil")
	w.set_level(2)
	ok(w.hud.arrow_for(behind, Vector2(1152.0, 648.0)).is_empty(), "unter Stufe 3 gibt es keinen Pfeil")
	w.set_level(3)
	ok(not w.hud.arrow_for(behind, Vector2(1152.0, 648.0)).is_empty(), "ab Stufe 3 sofort ein Pfeil zur Streife hinter dir")
	# Spielstand
	w.set_level(4)
	w.description = {"key": "veh:5", "on_foot": false, "model": "kombi", "color_name": "blau", "text": "kombi, blau"}
	var data: Dictionary = gs.to_dict()
	ok(data["sections"].has("wanted") and float(data["sections"]["wanted"]["heat"]) > 60.0, "Spielstand: Abschnitt wanted mit Wert %.0f" % float(data["sections"].get("wanted", {}).get("heat", 0.0)))
	var json: String = JSON.stringify(data)
	var back: Dictionary = JSON.parse_string(json)
	w.set_heat(0.0)
	w.description = {}
	gs.from_dict(back)
	await frames(2)
	ok(w.level >= 3 and String(w.description.get("text", "")) == "kombi, blau", "Laden: Stufe %d und Beschreibung sind wieder da" % w.level)
	# Festnahme: Stufe 0 und Hinweis
	calm()
	w.set_level(3)
	var arrests0: int = w.stats["arrests"]
	var toasts: Array = []
	gs.toast.connect(func(t: String, _k: String) -> void: toasts.append(t))
	gs.arrest()
	await frames(2)
	ok(w.level == 0 and w.stats["arrests"] == arrests0 + 1, "Festnahme setzt die Fahndung zurück")
	var hint := false
	for t in toasts:
		if String(t).begins_with("Festnahme"):
			hint = true
	ok(hint, "Ablauf-Hinweis „Festnahme“ erscheint")
	# Neues Spiel
	w.set_level(2)
	gs.new_game()
	await frames(3)
	ok(w.heat == 0.0 and w.level == 0, "Neues Spiel: Fahndung zurückgesetzt")
	# Testmenü
	var entries: Array = []
	ev.send("cheats_collect", {"add": func(group: String, text: String, _action: Callable, _all := false) -> void: entries.append([group, text]), "place": func(_t: String, _x) -> void: pass})
	var names: Array = []
	for e in entries:
		if e[0] == "Fahndung":
			names.append(e[1])
	ok(names.has("Fahndung 0") and names.has("Fahndung 1") and names.has("Fahndung 3") and names.has("Fahndung 5") and names.has("Rettungswagen rufen"), "Testmenü: Fahndung 0/1/3/5 und Rettungswagen rufen (%s)" % str(names))


# ====================================================================================================== Beamte eines Wagens (police5)

## Die drei Beamten eines Wagens bekommen je eigene Deckung und einen eigenen Vorrückpunkt (kein Stapeln, kein Hintereinander),
## und feindliche Beamte haben einen Abstand, auf den sie halten (`WantedBalance.KEEP_DISTANCE`).
func _check_spread() -> void:
	print("-- Beamte eines Wagens: je eigener Platz")
	var v := TrafficVeh.new()
	v.kind = "police"
	v.pos = Vector2(20.0, 0.0)
	v.dir = Vector2.RIGHT
	v.hl = 2.4
	v.hw = 0.95
	var saved: Vector3 = w.last_known
	w.last_known = Vector3(0, 0, 0)
	var c0: Vector3 = w.cover_point(Vector3.ZERO, v, 0)
	var c1: Vector3 = w.cover_point(Vector3.ZERO, v, 1)
	var c2: Vector3 = w.cover_point(Vector3.ZERO, v, 2)
	var a0: Vector3 = w._advance_point(0)
	var a1: Vector3 = w._advance_point(1)
	var a2: Vector3 = w._advance_point(2)
	w.last_known = saved
	ok(c0 != Vector3.INF and c1 != Vector3.INF and c2 != Vector3.INF, "Jeder Beamte eines Wagens findet eine Deckung")
	ok(c0.distance_to(c1) > 1.5 and c1.distance_to(c2) > 1.5 and c0.distance_to(c2) > 1.5, "Die drei Deckungspunkte liegen auseinander (%.1f, %.1f m)" % [c0.distance_to(c1), c1.distance_to(c2)])
	ok(a0.distance_to(a1) >= 2.0 and a1.distance_to(a2) >= 2.0 and a0.distance_to(a2) >= 4.0, "Vorrücken: je Beamter eigener Punkt, seitlich versetzt")
	ok(WB.KEEP_DISTANCE_ENABLED and float(WB.KEEP_DISTANCE) >= 6.0 and float(WB.KEEP_DISTANCE) <= 12.0, "Feindliche Beamte halten 6 bis 12 m Abstand (%.1f m)" % WB.KEEP_DISTANCE)


# ====================================================================================================== Lauf allein

func _check_lonely() -> void:
	print("-- Lauf ohne die anderen Systeme")
	ok(main.systems.get("traffic") == null and main.systems.get("crime") == null, "nur wanted geladen")
	w.set_level(3)
	await frames(60)
	ok(w.level == 3 and w.units.is_empty(), "Stufe 3 ohne Verkehr: keine Wagen, kein Fehler")
	ev.send("crime", {"kind": "shot", "pos": player_pos(), "severity": 40})
	await frames(30)
	ok(true, "ein Verbrechen ohne Streife und Verkehr bricht nichts")
	var ped = w.spawn_injured_near(player_pos())
	if ped != null:
		w.report_injured(ped, 0.0)
	await frames(60)
	ok(true, "Verletzter ohne Verkehr bricht nichts")
	w.set_level(0)
	await frames(10)
	ok(w.level == 0, "Stufe zurück auf 0")

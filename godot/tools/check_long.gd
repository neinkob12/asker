extends SceneTree
## Dauerlauf (Auftrag 54): das ganze Spiel mit allen Systemen einige Spielminuten laufen lassen und dabei zählen, was nie
## passieren darf: Fahrzeuge ineinander, ein Fahrzeug in der Bahn, Passanten unter dem Boden, Skriptfehler. In der Mitte stellt
## sich der Spieler auf eine Fahrspur: das Auto muss halten und hupen, ohne ihn zu treffen.
##   godot --headless --path godot --script tools/check_long.gd -- --sekunden=240 --stunde=13
## Die Zahl der Skriptfehler steht nicht hier, sondern im Protokoll (nach „SCRIPT ERROR“ suchen).

var main: Node
var GS: Node
var EV: Node
var failures := 0
var checks := 0
var honks := 0
var hits := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_long_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "all", "new": "1", "hour": _arg("stunde", "13")}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	if not main.game_ready:
		quit(1)
		return
	var traffic: Node = main.systems.get("traffic")
	var tram: Node = main.systems.get("tram")
	ok(traffic != null and traffic.enabled, "Verkehr läuft")
	ok(tram != null and tram.enabled, "Bahn läuft")
	if traffic == null or tram == null:
		quit(1)
		return
	EV.on("traffic_honk", func(_d): honks += 1)
	EV.on("traffic_hit_player", func(_d): hits += 1)

	var total := int(float(_arg("sekunden", "240")) * 60.0)
	var overlap := 0
	var in_tram := 0
	var below := 0
	var most := 0
	var fewest := 9999
	var trams_seen := 0
	var samples := 0
	var worst_pair := ""
	var t0 := Time.get_ticks_msec()
	var stood := false
	for f in total:
		await physics_frame
		if f == int(total / 2.0) and not stood:
			stood = true
			await _stand_in_lane(traffic)
		if f % 30 != 0:
			continue
		samples += 1
		var list: Array = traffic.sim.vehicles
		most = maxi(most, list.size())
		fewest = mini(fewest, list.size())
		trams_seen = maxi(trams_seen, get_nodes_in_group("trams").size())
		for i in list.size():
			var a = list[i]
			if tram.blocked_in(Vector3(a.pos.x, 0.0, a.pos.y), 0.25, 0.0):
				in_tram += 1
			for j in range(i + 1, list.size()):
				var b = list[j]
				if a.pos.distance_squared_to(b.pos) > 400.0:
					continue
				if TrafficSim.obb_gap(a.pos, a.dir, a.hl, a.hw, b.pos, b.dir, b.hl, b.hw) < -0.15:
					overlap += 1
					worst_pair = "%s %d / %s %d" % [a.kind, a.id, b.kind, b.id]
		for p in main.peds.peds:
			if is_instance_valid(p) and (p as Node3D).global_position.y < -1.5:
				below += 1
	var took := (Time.get_ticks_msec() - t0) * 0.001

	print("Dauerlauf: %d Spielsekunden in %.0f s, %d Stichproben" % [int(total / 60.0), took, samples])
	ok(overlap == 0, "kein Fahrzeug steckt in einem anderen (%d Stichproben mit Überlappung%s)" % [overlap, "" if worst_pair == "" else ", zuletzt " + worst_pair])
	ok(in_tram == 0, "kein Fahrzeug steckt in der Bahn (%d)" % in_tram)
	ok(below == 0, "kein Passant unter dem Boden (%d)" % below)
	ok(fewest >= 6 and most <= 70, "Zahl der Fahrzeuge bleibt im Rahmen (%d bis %d)" % [fewest, most])
	ok(trams_seen > 0, "Bahnen waren unterwegs (bis zu %d gleichzeitig)" % trams_seen)
	var st: Dictionary = traffic.sim.stats
	# Auf der großen Karte (Auftrag 56) erreicht kaum ein Auto in vier Minuten den Rand; dass der Verkehr fließt, sieht man an den Nachgerückten
	ok(int(st["spawned"]) >= 80, "der Verkehr fließt: %d Fahrzeuge kamen dazu, %d fuhren über den Rand" % [int(st["spawned"]), int(st["crossed"])])
	ok(float(st["max_stuck"]) < 60.0, "niemand stand länger als 60 s fest (längstes %.1f s)" % float(st["max_stuck"]))
	ok(float(st["max_rail_still"]) < 3.0, "niemand stand länger als 3 s im Gleis (längstes %.1f s)" % float(st["max_rail_still"]))
	print("  Zähler Verkehr: ", st)
	print("  Zähler System:  ", traffic.stats, "  Rechenzeit je Bild: ", traffic.frame_cost_us(), " µs")
	print("  Zähler Bahn:    ", tram.stats)
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Der Spieler stellt sich 24 m vor ein fahrendes Auto mitten in die Spur und bleibt zehn Sekunden stehen.
func _stand_in_lane(traffic: Node) -> void:
	print("Spieler auf der Fahrspur")
	var net: TrafficNet = traffic.net
	var car = null
	for v in traffic.sim.vehicles:
		if v.kind != "car" or v.state != "drive" or v.speed < 3.0:
			continue
		if net.is_arc[v.lane] or net.ring[v.lane] >= 0 or not (net.zones[v.lane] as Array).is_empty():
			continue
		if v.s + 34.0 > net.length[v.lane] - net.hold[v.lane] or v.lead_gap < 40.0:
			continue
		car = v
		break
	ok(car != null, "ein Auto mit freier Strecke gefunden")
	if car == null:
		return
	var p := net.pos_at(car.lane, car.s + 24.0)
	var home: Vector3 = main.player.global_position
	var health_before := float(GS.health)
	var honks_before := honks
	main.player.global_position = Vector3(p.x, 0.3, p.y)
	main.player.velocity = Vector3.ZERO
	var closest := INF
	for i in 600:
		await physics_frame
		var me := Vector2(main.player.global_position.x, main.player.global_position.z)
		closest = minf(closest, car.pos.distance_to(me) - car.hl)
	ok(car.speed < 0.3, "das Auto steht vor dem Spieler (Tempo %.2f m/s)" % car.speed)
	ok(closest > 0.3, "und hält Abstand (kleinster Abstand %.2f m)" % closest)
	ok(float(GS.health) >= health_before and hits == 0, "der Spieler wurde nicht getroffen (Gesundheit %.0f, Treffer %d)" % [float(GS.health), hits])
	ok(honks > honks_before, "es wird gehupt (%d mal)" % (honks - honks_before))
	main.player.global_position = home
	main.player.velocity = Vector3.ZERO
	for i in 240:
		await physics_frame
	ok(car.speed > 1.0 or not traffic.sim.vehicles.has(car), "danach fährt es weiter (Tempo %.1f m/s)" % car.speed)

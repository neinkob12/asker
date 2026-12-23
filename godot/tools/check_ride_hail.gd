extends SceneTree
## Prüft die Fahrdienste (Auftrag 66): Auswahl fest aus dem Samen, Folie und Schild, Halt am Rand, Aus- und Einsteigen durch die offene Tür,
## Klauen, Spielstand und Ausbrennen. Das ganze Spiel ohne Bild, rund eine Minute.
##   godot --headless --fixed-fps 60 --path godot --script res://tools/check_ride_hail.gd

const B := preload("res://scripts/life/traffic/traffic_balance.gd")

var failures := 0
var checks := 0
var main: Node
var sys: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	print("  OK     " if cond else "  FEHLER ", what)
	if not cond:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_data()
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_ride_hail.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "systems": "traffic,feel"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	sys = main.systems["traffic"]
	main.player.set_physics_process(false)
	main.day_night.running = false
	gs.hour = 13.0
	await _wait(30)
	print("Halt und Fahrgäste")
	await _ride("out")
	await _ride("in")
	print("Klauen, während jemand aussteigt")
	await _steal()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _data() -> void:
	print("Daten")
	var n := {"": 0}
	var wrong := 0
	for i in 20000:
		var m: String = B.CAR_WEIGHTS[i % B.CAR_WEIGHTS.size()][0]
		var b := HailBrand.pick(i * 7919, m)
		n[b] = int(n.get(b, 0)) + 1
		if b != "" and not HailBrand.MODELS.has(m):
			wrong += 1
	for b: String in HailBrand.BRANDS:
		var share := float(n.get(b, 0)) / 20000.0
		ok(share > 0.015 and share < 0.08, "%s: %.1f %% der Autos" % [b, share * 100.0])
	ok(wrong == 0, "nur Modelle mit Rückbank und vier Türen")
	ok(HailBrand.pick(4711, "limousine") == HailBrand.pick(4711, "limousine"), "derselbe Samen gibt denselben Wagen")
	for m: String in HailBrand.MODELS:
		var s := CarDoor.span(m)
		var leaf: ArrayMesh = s["leaf"]
		var box := leaf.get_aabb() if leaf.get_surface_count() > 0 else AABB()
		ok(box.size.z > 0.75 and box.size.y > 0.7 and float(s["x"]) > 0.7, "%s: Türblatt %.2f x %.2f m" % [m, box.size.z, box.size.y])
		var plate := HailBrand._sign_mesh(m).get_aabb()
		ok(plate.position.z < -0.25 and plate.size.y > 0.1, "%s: Schild sitzt vor der Frontscheibe (z %.2f)" % [m, plate.position.z])


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


## Fahrende Fahrdienste; fehlen welche, werden gewöhnliche Autos dazu gemacht (gleicher Weg wie beim Bauen).
func _cars() -> Array:
	var out: Array = []
	for v: TrafficVeh in sys.sim.vehicles:
		if v.kind == "car" and v.state == "drive" and HailBrand.MODELS.has(v.model):
			if v.hail == "" and out.size() < 12:
				v.hail = "rueber" if v.id % 2 == 0 else "flitz"
				v.paint = HailBrand.paint_of(v.hail)
				if v.node != null:
					sys._drop_body(v)
			if v.hail != "":
				out.append(v)
	return out


## Wartet, bis irgendein Wagen einen Halt findet, und stellt den Spieler daneben.
func _find_stop(kind: String) -> Dictionary:
	sys.hail.force = kind
	sys.hail.force_near = true
	for i in 60 * 40:
		_cars()
		for r: Dictionary in sys.hail.rides:
			if r["kind"] == kind and r["phase"] == "come":
				var v: TrafficVeh = r["veh"]
				main.player.global_position = (r["spot"] as Vector3) + Vector3(v.dir.x, 0.3, v.dir.y) * -9.0
				sys.hail.force = kind
				return r
		await physics_frame
	return {}


func _ride(kind: String) -> void:
	var tries := 0
	while tries < 6:
		tries += 1
		var r := await _find_stop(kind)
		if r.is_empty():
			break
		var v: TrafficVeh = r["veh"]
		var before: int = sys.hail.stats[kind]
		var widest := 0.0
		var seen := {}
		var off := 0.0
		var kerb := 9.0
		var skew := 90.0
		var jump := 0.0
		var last := Vector3.INF
		var stood := Vector2.INF
		var t := 0
		while sys.hail.rides.has(r) and t < 60 * 75:
			t += 1
			await physics_frame
			seen[r["phase"]] = int(seen.get(r["phase"], 0)) + 1
			if is_instance_valid(r["door"]):
				widest = maxf(widest, (r["door"] as CarDoor).open)
			if v.state == "dwell":
				if stood == Vector2.INF:
					stood = v.pos
					off = v.lat
					kerb = _corners(v)
					skew = rad_to_deg(absf(v.dir.angle_to(sys.sim.net.dir_at(v.lane, v.s))))
				jump = maxf(jump, stood.distance_to(v.pos))
			if is_instance_valid(r["ped"]):
				var p: Vector3 = (r["ped"] as Node3D).global_position
				if last != Vector3.INF and seen.size() > 1 and r["phase"] != "come":
					jump = maxf(jump, last.distance_to(p) - 0.12)
				last = p
			else:
				last = Vector3.INF
		if int(sys.hail.stats[kind]) == before:
			print("         (Versuch %d abgebrochen: %s, Zustand %s)" % [tries, seen, v.state])
			continue
		var what := "Aussteigen" if kind == "out" else "Einsteigen"
		ok(true, "%s: fertig nach %.0f s im %d. Versuch, Phasen %s" % [what, t / 60.0, tries, seen.keys()])
		ok(widest > 0.95, "%s: Tür ging ganz auf (%.2f)" % [what, widest])
		ok(jump < 0.15, "%s: nichts springt, der Wagen steht still (%.2f m)" % [what, jump])
		ok(off > -0.05, "%s: rechts herangefahren (%.2f m aus der Mitte)" % [what, off])
		ok(int(seen.get("walk", 0)) + int(seen.get("sit", 0)) + int(seen.get("stand", 0)) > 30, "%s: zu sehen, nicht nur gezählt" % what)
		ok(kerb < 0.07, "%s: kein Rad und keine Ecke steht auf dem Bordstein (%.2f m, Versatz %.2f von %.2f, Drehung %.1f°)" % [what, kerb, off, v.hail_lat, skew])
		ok(skew < 3.0, "%s: der Wagen steht gerade (%.1f°)" % [what, skew])
		var from := v.pos
		await _wait(60 * 6)
		ok(v.pos.distance_to(from) > 3.0 or not sys.sim.vehicles.has(v) or v.block_kind != "", "%s: fährt danach weiter (%.0f m, %s)" % [what, v.pos.distance_to(from), v.block_kind])
		ok(not v.hazard and not v.pax_hold and v.hail_stop < 0.0 or sys.hail.rides.any(func(q: Dictionary) -> bool: return q["veh"] == v), "%s: Warnblinker aus, nichts hält ihn fest" % what)
		return
	ok(false, "%s: kein Halt gelungen (%d Versuche, %s)" % [kind, tries, sys.hail.stats])


## Größter Höhenunterschied unter den Ecken des stehenden Wagens gegenüber seiner Mitte.
func _corners(v: TrafficVeh) -> float:
	var space: PhysicsDirectSpaceState3D = sys.get_world_3d().direct_space_state
	var out := 0.0
	for k: float in [1.0, 0.0, -1.0]:
		for side: float in [1.0, -1.0]:
			out = maxf(out, sys.hail._y(space, v.pos + v.dir * v.hl * k + TrafficNet.right_of(v.dir) * v.hw * side) - sys.hail._y(space, v.pos))
	return out


func _steal() -> void:
	var r := await _find_stop("in")
	ok(not r.is_empty(), "ein Wagen hält")
	if r.is_empty():
		return
	var v: TrafficVeh = r["veh"]
	var ped: Node = r["ped"]
	for i in 60 * 45:
		if r["phase"] == "walk" or not sys.hail.rides.has(r):
			break
		await physics_frame
	await _wait(20)
	sys._ensure_body(v)
	var brand := v.hail
	main._on_request_enter(v.node)
	await _wait(5)
	var car: Node = main.current_vehicle
	ok(car != null and String(car.get_meta("hail", "")) == brand, "der geklaute Wagen bleibt ein „%s“" % HailBrand.BRANDS[brand]["name"])
	if car == null:
		return
	var mats: Array = car.car_damage.paints()
	ok(not mats.is_empty() and (mats[0] as ShaderMaterial).get_shader_parameter("folie") != null, "die Folie sitzt im Lack des Spielerautos")
	ok(car.body_mi.get_node_or_null("Fahrdienstschild") != null, "das Leuchtschild ist mitgekommen")
	ok(not sys.hail.rides.has(r), "die Fahrt ist abgebrochen")
	ok(is_instance_valid(ped) and ped.state != ped.State.SIT, "der Fahrgast steht als Passant da")
	var states: Variant = load("res://scripts/saves/vehicle_state.gd")      # erst jetzt: Autoloads gibt es beim Übersetzen des Skripts noch nicht
	var e: Dictionary = states.capture(car, main)
	var back: Node = states.restore(JSON.parse_string(JSON.stringify(e)), main)
	ok(back != null and String(back.get_meta("hail", "")) == brand, "aus dem Spielstand kommt er so zurück")
	main.exit_vehicle()
	main.player.global_position += Vector3(40, 0, 0)
	back.ignite(true)
	for i in 60 * 25:
		if back.has_exploded:
			break
		await physics_frame
	await _wait(3)
	ok(back.has_exploded and not (back.body_mi.get_node("Fahrdienstschild") as Node3D).visible, "ausgebrannt: das Schild ist weg")

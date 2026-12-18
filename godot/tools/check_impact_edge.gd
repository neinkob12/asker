extends SceneTree
## Randfälle des Systems „Wucht“ (Auftrag 55, Strang `impact`), ohne Bild:  godot --headless --path godot --script tools/check_impact_edge.gd
## Ergänzt `check_impact.gd` um Fälle, die dort nicht vorkommen: ein geworfener Körper auf der Haube zählt nicht als überrollt,
## Passanten, die mitten im Mitnehmen verschwinden, Neues Spiel (F9) mitten im Treffer, Lauf mit nur
## `impact`, Schutzfiguren, Deckel der Testmenü-Passanten. Jede Prüfung druckt OK oder FEHLER; endet immer mit quit().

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
	p.setup(9500 + serial, {}, "civil")
	p.global_position = at
	p.stand_still(false)
	return p


func hits() -> int:
	return EV.count("vehicle_hit_ped")


func make_car(z_off: float, speed: float):
	var car = main.spawn_vehicle("klein", Color(0.2, 0.3, 0.6), Transform3D(Basis.IDENTITY, FLAT + Vector3(0, 0.1, z_off)))
	if main.current_vehicle == null:
		main.enter_vehicle(car)
	car.test_input = Vector2(0.0, 0.0)
	await frames(45)
	car.linear_velocity = Vector3(0, 0, -speed)
	return car


func drive_until_hit(car, speed: float, n0: int, max_frames := 900) -> int:
	for i in max_frames:
		if hits() > n0:
			return i
		car.linear_velocity = Vector3(0, car.linear_velocity.y, -speed)
		await physics_frame
	return -1


func clear_car(car) -> void:
	car.queue_free()
	main.current_vehicle = null
	main.player.set_active(true)
	await frames(5)


## Ein geworfener Körper fliegt über die Haube: das ist kein Überrollen (keine Achse rollt über ihn). Landet er vor dem Auto und
## steht dort auf, springt das Auto nicht in die Höhe (die Kapsel des Aufstehenden gäbe sonst einen Stoß).
func part_thrown_not_overrun() -> void:
	print("Wurf über die Haube und Aufstehen unter dem Auto")
	add_flat_ground()
	main.player.global_position = FLAT + Vector3(0, 1, 60)
	for speed in [5.0, 7.0, 8.5]:
		var ped = spawn_ped(FLAT + Vector3(0, 0.05, -10.0))
		var car = await make_car(4.0 + speed * 1.6, speed)
		var o0: int = sys.stats["overruns"]
		var n0 := hits()
		var f: int = await drive_until_hit(car, speed, n0)
		ok(f >= 0, "%.1f m/s: Treffer erkannt" % speed)
		EV.clear_history()
		var maxy := -9.0
		for i in 420:
			if i < 60:
				car.linear_velocity = Vector3(0, car.linear_velocity.y, -speed)
			await physics_frame
			maxy = maxf(maxy, car.global_position.y)
		var high := 0
		for e in EV.history:
			if e[0] == &"vehicle_hit_ped" and bool(e[1].get("overrun", false)) and float((e[1]["pos"] as Vector3).y) > 0.7:
				high += 1
		ok(high == 0, "%.1f m/s: kein Überrollen in der Luft (%d Ereignisse über 0,7 m)" % [speed, high])
		ok(maxy < 0.8, "%.1f m/s: das Auto springt nicht hoch (höchster Punkt %.2f m)" % [speed, maxy])
		ped.queue_free()
		await clear_car(car)
	ok(sys._ghosts.is_empty(), "ohne Auto sind alle Kapseln zurückgegeben (Durchlässige: %d)" % sys._ghosts.size())


## Passant verschwindet (queue_free) mitten im Mitnehmen, Neues Spiel mitten im Treffer, Auto verlassen mitten im Wurf.
func part_vanish() -> void:
	print("Verschwindende Passanten, Neues Spiel mitten im Treffer")
	var ped = spawn_ped(FLAT + Vector3(0, 0.05, -10.0))
	var car = await make_car(4.0 + 8.0 * 1.6, 8.0)
	var n0 := hits()
	var f: int = await drive_until_hit(car, 8.0, n0)
	ok(f >= 0, "Vorbereitung: Treffer bei 8 m/s")
	ped.queue_free()
	await frames(30)
	ok(true, "Passant mitten im Mitnehmen freigegeben, kein Absturz")
	await clear_car(car)
	# Neues Spiel mitten im Treffer
	var ped2 = spawn_ped(FLAT + Vector3(0, 0.05, -10.0))
	var car2 = await make_car(4.0 + 8.0 * 1.6, 8.0)
	var n1 := hits()
	var f2: int = await drive_until_hit(car2, 8.0, n1)
	ok(f2 >= 0, "Vorbereitung: zweiter Treffer")
	GS.new_game()
	await frames(30)
	ok(true, "Neues Spiel (F9) mitten im Treffer, kein Absturz")
	ped2.queue_free()
	await clear_car(car2)
	# Auto im Wurf verlassen
	var ped3 = spawn_ped(FLAT + Vector3(0, 0.05, -10.0))
	var car3 = await make_car(4.0 + 8.0 * 1.6, 8.0)
	var n2 := hits()
	var f3: int = await drive_until_hit(car3, 8.0, n2)
	ok(f3 >= 0, "Vorbereitung: dritter Treffer")
	main.exit_vehicle()
	await frames(60)
	ok(true, "Auto im Wurf verlassen, kein Absturz")
	ped3.queue_free()
	car3.queue_free()
	await frames(5)


## Geschützte Figuren (Hein, Kontakte) werden nicht überfahren.
func part_protected() -> void:
	print("Geschützte Figuren")
	var prot = spawn_ped(FLAT + Vector3(0, 0.05, -10.0))
	prot.add_to_group("protected")
	var car = await make_car(4.0 + 8.0 * 1.6, 8.0)
	var n0 := hits()
	for i in 240:
		car.linear_velocity = Vector3(0, car.linear_velocity.y, -8.0)
		await physics_frame
		if car.global_position.z < FLAT.z - 20.0:
			break
	ok(hits() == n0, "Figur der Gruppe `protected` wird nicht getroffen")
	prot.queue_free()
	await clear_car(car)


## Das Testmenü darf nicht beliebig viele Passanten anhäufen.
func part_cheat_cap() -> void:
	print("Deckel der Testmenü-Passanten")
	var entries := []
	var add := func(group: String, text: String, action: Callable, _all := false) -> void:
		entries.append([group, text, action])
	EV.send("cheats_collect", {"add": add, "place": func(_t: String, _w) -> void: pass})
	var five: Callable
	for e in entries:
		if e[1] == "Fünf Passanten in einer Reihe":
			five = e[2]
	ok(five.is_valid(), "Knopf „Fünf Passanten in einer Reihe“ da")
	var before := get_nodes_in_group("pedestrians").size()
	for i in 12:
		five.call()
	await frames(3)
	var grown := get_nodes_in_group("pedestrians").size() - before
	ok(grown <= B.TEST_PEDS_MAX, "zwölfmal gedrückt: höchstens %d Testpassanten bleiben (%d)" % [B.TEST_PEDS_MAX, grown])


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	PedClass = load("res://scripts/pedestrian.gd")
	GS.save_path = "user://check_impact_edge_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	# Teil A: nur `impact` (ohne Blut, Verkehr, Bahn, Polizei)
	await new_main({"systems": "impact", "nocustomers": "1", "nopatrol": "1"})
	ok(sys != null, "System impact ist geladen (allein)")
	if sys == null:
		print("\n%d Prüfungen, %d Fehler" % [checks, failures])
		quit(1)
		return
	await part_thrown_not_overrun()
	await part_vanish()
	await part_protected()
	await part_cheat_cap()
	main.queue_free()
	await frames(3)
	GS.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)

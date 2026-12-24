extends Node
## Rumpf von `check_car_spot.gd`.

const HOUSES := 24                        # so viele Häuser quer über die Karte bekommen ein Auto in die Mitte

var main: Node
var checks := 0
var bad := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		bad += 1
	print("  OK     " if cond else "  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func run() -> int:
	GameState.save_path = "user://check_car_spot/eigener.json"
	GameState.autosave_enabled = false
	Sfx.enabled = false
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "hour": "13", "home": "0"}
	add_child(main)
	while not main.game_ready:
		await get_tree().process_frame
	await _yard()
	await _houses()
	await _shipped()
	print("%d Prüfungen, %d Fehler" % [checks, bad])
	return bad


## Steht jedes Auto noch da, wo es aufgestellt wurde, auf dem Boden und frei?
func _stand(what: String, want: int) -> void:
	var cars: Array = main.vehicles.get_children()
	var start: Array = cars.map(func(v: Vehicle) -> Vector3: return v.global_position)
	await frames(150)
	var low := INF
	var drift := 0.0
	var stuck := 0
	for i in cars.size():
		low = minf(low, cars[i].global_position.y)
		drift = maxf(drift, cars[i].global_position.distance_to(start[i]))
		if not CarSpot._open(cars[i], cars[i].global_transform, -CarSpot.TOUCH, CarSpot.SOLID):
			stuck += 1
	ok(cars.size() == want and low > -0.1 and drift < 0.15 and stuck == 0, "%s: %d Autos, tiefstes %.2f m, größter Weg %.2f m, %d eingeklemmt" % [what, cars.size(), low, drift, stuck])


func _yard() -> void:
	print("Hof der Wohnung")
	var saves: Node = main.systems["saves"]
	var home: Node = main.systems["home"]
	var d: Dictionary = SaveStore.read("res://data/saves/bewaffnet.json")["data"]
	var world: Dictionary = d["sections"]["world"]["vehicles"][0]
	var yard: Dictionary = d["sections"]["home"]["cars"][0]
	# der Platz aus alten Ständen: heute steht dort das Vorderhaus
	var old: Vector3 = home.to_world(Vector3(-9.0, 0.14, 4.4))
	var a := d.duplicate(true)
	a["sections"]["world"]["vehicles"] = []
	for i in 3:
		var w := world.duplicate(true)
		w["pos"] = [old.x, old.y, old.z]
		a["sections"]["world"]["vehicles"].append(w)
	a["pos"] = [old.x, old.y, old.z]
	await saves.put_state(a)
	await _stand("drei Autos am alten Platz", 3)
	var all_in := true
	for v: Vehicle in main.vehicles.get_children():
		all_in = all_in and home.in_lot(home.to_local(v.global_position)) and home.to_local(v.global_position).x > 0.0
	var pl: Player = main.player
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.2
	q.shape = ball
	q.transform.origin = pl.global_position + Vector3.UP * 1.0
	q.collision_mask = 1
	ok(pl.global_position.y > -0.2 and pl.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty(), "der Spieler steckt auch nicht in der Mauer (%s)" % home.to_local(pl.global_position).snappedf(0.1))
	ok(all_in, "alle drei stehen wieder im Hof %s" % [main.vehicles.get_children().map(func(v: Vehicle) -> Vector3: return home.to_local(v.global_position).snappedf(0.1))])
	# Stand ohne Abschnitt „world“: Die Wohnung stellt sie selbst auf
	var b := d.duplicate(true)
	b["sections"].erase("world")
	var c := yard.duplicate(true)
	c["pos"] = [-9.0, 0.14, 4.4]
	b["sections"]["home"]["cars"] = [c]
	await saves.put_state(b)
	await _stand("alter Stand, nur Hof", 1)


func _houses() -> void:
	print("Häuser quer über die Karte")
	saves_clear()
	var rings: Array = main.world.placement["footprints"]
	var sat := 0
	var slow := 0.0
	for i in HOUSES:
		var ring: Array = rings[int((i + 0.5) * rings.size() / HOUSES)]
		var mid := Vector3(0.0, 0.14, 0.0)
		for k in range(0, ring.size(), 2):
			mid += Vector3(float(ring[k]), 0.0, -float(ring[k + 1])) * 2.0 / ring.size()
		var t := Time.get_ticks_usec()
		var v: Vehicle = VehicleState.restore({"model": "kompakt", "pos": [mid.x, mid.y, mid.z], "yaw": 0.4}, main)
		slow = maxf(slow, (Time.get_ticks_usec() - t) / 1000.0)
		if v.global_position.distance_to(mid) > 0.5:
			sat += 1
	print("         %d von %d umgestellt, längstes Aufstellen %.0f ms" % [sat, HOUSES, slow])
	ok(sat > HOUSES / 2.0, "die meisten standen in einer Mauer")
	await _stand("Autos aus Häusern", HOUSES)


func saves_clear() -> void:
	main.systems["saves"].clear_vehicles()


## Was richtig steht, bleibt auf den Zentimeter, wo es war.
func _shipped() -> void:
	print("Mitgelieferte Stände")
	for e: Dictionary in SaveStore.shipped():
		var d: Dictionary = SaveStore.read(e["path"])["data"]
		var list: Array = d["sections"]["world"]["vehicles"]
		if list.is_empty():
			continue
		saves_clear()
		var moved := 0.0
		for c: Dictionary in list:
			var v: Vehicle = VehicleState.restore(c, main)
			moved = maxf(moved, Vector2(v.global_position.x - float(c["pos"][0]), v.global_position.z - float(c["pos"][2])).length())
		ok(moved < 0.05, "%s: %d Autos bleiben am Platz (%.3f m)" % [e["title"], list.size(), moved])
	saves_clear()
	await frames(5)

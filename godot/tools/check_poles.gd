extends SceneTree
## Fährt ein Auto durch Laternen und Masten? Im echten Spiel (main.tscn, Laden nach Entfernung an), Auftrag 63, docs/hindernisse.md.
##   godot --headless --path godot --fixed-fps 60 --script res://tools/check_poles.gd -- --teil=1/3
## Teile: `--teil=1/3` (Autos des Spielers), `--teil=verkehr` (Verkehr und Streifen gegen alle Pfosten).
## Jedes Modell fährt mit 30, 60, 100 und 140 km/h mittig und mit der Ecke dagegen. „Tiefe“: so weit steckt der stehende Mast im Wagen.

const MODELS := ["klein", "van", "suv", "taxi", "mannschaftswagen", "firetruck", "rettungswagen"]
const SPEEDS := [30.0, 60.0, 100.0, 140.0]
const RUN := 9.0
const DEEP := 0.8                       # tiefer als eine Knautschzone: hindurch; ebenso, wer am stehenden Mast mehr als 60 % seines Tempos behält

var main: Node
var opts := {}
var fails := 0
var checks := 0
var space: PhysicsDirectSpaceState3D


func ok(cond: bool, what: String) -> void:
	checks += 1
	fails += 0 if cond else 1
	print(("  OK     " if cond else "  FEHLER ") + what)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		opts[kv[0]] = kv[1] if kv.size() > 1 else ""
	_run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var gs := root.get_node("GameState")
	gs.save_path = "user://check_poles_%d.json" % OS.get_process_id()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await frames(90)
	space = main.get_viewport().world_3d.direct_space_state
	if String(opts.get("teil", "")) == "verkehr":
		await _traffic()
	else:
		await _player_cars()
	print("\n%d Prüfungen, %d Fehler" % [checks, fails])
	gs.delete_save()
	quit(1 if fails > 0 else 0)


func _player_cars() -> void:
	_bodies()
	for kind: String in ["lantern", "mast"]:
		var spots := _spots(kind)
		print("-- ", kind, ": ", spots.size(), " Orte mit freier Anfahrt")
		var i := 0
		var part := String(opts.get("teil", "1/1")).split("/")
		for m: String in MODELS:
			for kmh: float in SPEEDS:
				for side: float in [0.0, 0.8]:
					i += 1
					if i % int(part[1]) != int(part[0]) - 1:
						continue
					var done := false
					for attempt in 10:                     # stand etwas im Weg (Verkehr, Leute), der nächste Ort
						if await _hit(kind, spots[(i + attempt * 7) % spots.size()], m, kmh, side):
							done = true
							break
					if not done:
						ok(false, "%s %s %.0f km/h: ein Ort mit freier Bahn" % [kind, m, kmh])


## Verkehr und Streifen haben keine eigene Physik, sie fahren auf Bahnen: Streift eine Standfläche einen Pfosten? Zwei Minuten an drei
## Orten, die zweite Minute mit Fahndung (Streifenwagen verlassen die Spur).
func _traffic() -> void:
	var all: Array = []                    # [Ort, Art, Radius]
	for k in ["lantern", "mast"]:
		for p: Vector3 in _poles(k):
			all.append([Vector2(p.x, p.z), k, 0.1])
	for p in main.world.placement["props"]:
		if p["model"] in ["litter", "litter_park", "mailbox", "bollard", "bikestand", "hydrant"]:
			all.append([Vector2(p["x"], -p["y"]), p["model"], 0.12])
	for t in main.world.placement["trees"]:
		all.append([Vector2(t["x"], -t["y"]), "tree", 0.12])
	for e in main.world.placement["solids"]:
		var post: Vector3 = main.world.sign_post(e)
		if post != Vector3.INF:
			all.append([Vector2(post.x, post.z), "sign", 0.05])
	var grid := {}
	for e in all:
		var c := Vector2i((e[0] / 8.0).floor())
		if not grid.has(c):
			grid[c] = []
		grid[c].append(e)
	var sim: Object = main.systems["traffic"].sim
	var hits := {}
	var seen := {}
	var things := 0
	var wanted: Node = main.systems.get("wanted")
	for minute in 2:
		for spot: Vector3 in [Vector3(-4, 0.3, 31), Vector3(60, 0.3, 150), Vector3(-150, 0.3, 60)]:
			main.player.global_position = spot
			if minute == 1 and wanted != null:
				wanted.set_level(4)
			await frames(90)
			var small := {}                # was das Kleinleben hier abstellt: Räder, Mopeds, Container, Gitter
			for c in main.systems["finds"].chunks.cells:
				for m in main.systems["finds"].chunks.cells[c]["standing"]:
					if not m["gone"]:
						var o: Vector3 = (m["xf"] as Transform3D).origin
						var k := Vector2i((Vector2(o.x, o.z) / 8.0).floor())
						if not small.has(k):
							small[k] = []
						small[k].append([Vector2(o.x, o.z), m["key"], 0.15])
			things = maxi(things, small.size())
			for i in 1200:
				await physics_frame
				main.player.global_position = spot
				root.get_node("GameState").health = 100.0
				if i % 4 != 0:
					continue
				for v in sim.vehicles:
					if absf(v.speed) < 0.3:
						continue
					seen[v.id] = v.kind
					var side := Vector2(-v.dir.y, v.dir.x)
					var c := Vector2i((v.pos / 8.0).floor())
					for x in range(c.x - 1, c.x + 2):
						for z in range(c.y - 1, c.y + 2):
							for e in (grid.get(Vector2i(x, z), []) as Array) + (small.get(Vector2i(x, z), []) as Array):
								var to: Vector2 = e[0] - v.pos
								var inside: float = v.hw - absf(to.dot(side)) + e[2]
								if inside > 0.05 and absf(to.dot(v.dir)) < v.hl:
									var key := "%s an %s bei %s" % [v.kind, e[1], e[0].snapped(Vector2.ONE * 0.1)]
									hits[key] = maxf(hits.get(key, 0.0), inside)
	var kinds := {}
	for id in seen:
		kinds[seen[id]] = kinds.get(seen[id], 0) + 1
	print("  gefahren: ", kinds)
	var bad := 0
	for k in hits:
		print("     %s, %.2f m tief" % [k, hits[k]])
		# Streifen im Einsatz weichen über die Spur aus und dürfen etwas streifen, hindurchfahren nicht
		bad += 0 if String(k).get_slice(" ", 0) in ["police", "ambulance", "fire"] and hits[k] < 0.3 else 1
	ok(things > 0, "Kleinleben mitgezählt (%d Felder)" % things)
	ok(bad == 0, "kein Fahrzeug des Verkehrs fährt durch etwas am Straßenrand (%d Stellen, %d nur gestreift)" % [bad, hits.size() - bad])


func _poles(kind: String) -> Array:
	var out: Array = []
	if kind == "mast":
		for q in main.world.placement["stops"]["masts"]:
			out.append(Vector3(q[0], 0.14, -q[1]))
	else:
		for p in main.world.placement["props"]:
			if p["model"] == kind:
				out.append(Vector3(p["x"], p.get("h", 0.14), -p["y"]))
	return out


## Jede gezeichnete Laterne und jeder Mast hat am selben Ort eine Form (egal ob der Streamer sie gerade angeschaltet hat).
func _bodies() -> void:
	var have := {}
	for cs in main.world.find_children("*", "CollisionShape3D", true, false):
		if cs.shape is CylinderShape3D:
			have[Vector2i(roundi(cs.global_position.x * 10.0), roundi(cs.global_position.z * 10.0))] = true
	for kind in ["lantern", "mast"]:
		var miss := 0
		var list := _poles(kind)
		for p: Vector3 in list:
			var hit := false
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					hit = hit or have.has(Vector2i(roundi(p.x * 10.0) + dx, roundi(p.z * 10.0) + dz))
			miss += 0 if hit else 1
		ok(miss == 0, "%s: %d gezeichnet, %d ohne festen Körper" % [kind, list.size(), miss])


func _spots(kind: String) -> Array:
	var out: Array = []
	var list := _poles(kind)
	main.world.stream.enabled = false              # für die Suche alles an, danach wieder wie im Spiel
	for i in 3:
		main.world.stream.call("_plan_all_on") if main.world.stream.has_method("_plan_all_on") else null
	for p: Vector3 in list:
		for a in 16:
			var d := Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 16.0)
			var box := BoxShape3D.new()
			box.size = Vector3(2.9, 1.2, RUN + 8.0)
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = box
			q.transform = Transform3D(Basis.looking_at(d, Vector3.UP), p - d * (box.size.z * 0.5 + 0.35) + Vector3.UP * 0.95)
			q.collision_mask = 1 | 4 | 32
			if space.intersect_shape(q, 1).is_empty():
				out.append([p, d])
				break
		if out.size() >= 40:
			break
	main.world.stream.enabled = true
	return out


func _hit(kind: String, spot: Array, model: String, kmh: float, side: float) -> bool:
	var pole: Vector3 = spot[0]
	var d: Vector3 = spot[1]
	var right := d.cross(Vector3.UP)
	main.player.global_position = pole - d * (RUN + 9.0) + Vector3.UP * 0.3
	await frames(45)
	_sweep()
	await frames(2)
	if not _free_run(pole, d):
		return false
	var car = main.spawn_vehicle(model, Color(0.6, 0.2, 0.2), Transform3D(Basis.looking_at(d, Vector3.UP), pole - d * (RUN + 3.0) + Vector3.UP * 0.05))
	await frames(2)
	main.enter_vehicle(car)
	await frames(3)
	var half: Vector3 = car.size * 0.5
	var at := pole - d * (RUN + half.z) + right * side * half.x
	at.y = car.global_position.y
	car.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), at)
	var speed := kmh / 3.6
	car.linear_velocity = d * speed
	car.angular_velocity = Vector3.ZERO
	var deep := 0.0
	var met := false
	var v_in := 0.0
	var v_low := speed
	var broke := false
	var sunk := false
	for i in int(60.0 * (RUN + 7.0) / speed) + 25:
		await physics_frame
		car.test_input = Vector2(1.0 if car.forward_speed() < speed else 0.0, 0.0)
		var l: Vector3 = car.global_transform.affine_inverse() * pole
		if car.global_position.y < -1.0:
			sunk = true                            # durch den Boden: Er führe unter dem Mast hindurch, das sähe hier aus wie „nicht gebremst“
			break
		if not _standing(pole):
			broke = true
			v_low = minf(v_low, car.linear_velocity.length())
			continue
		if absf(l.x) < half.x + 0.15 and absf(l.z) < half.z + 0.3:
			met = true
			v_in = maxf(v_in, car.linear_velocity.length())
		if met:
			v_low = minf(v_low, car.linear_velocity.dot(d))
		if absf(l.x) < half.x - 0.12 and absf(l.z) < half.z:
			deep = maxf(deep, minf(l.z + half.z, half.x - absf(l.x)))
	if main.current_vehicle != null:
		main.exit_vehicle()
	main.vehicles.remove_child(car)
	car.queue_free()
	var ob: Node = main.systems.get("obstacles")
	if ob != null:
		for i in range(ob.broken.size() - 1, -1, -1):
			ob.mend(i)
	await frames(3)
	if sunk:
		ok(false, "%-8s %-17s %3.0f km/h: das Auto ist durch den Boden gefallen, bei %s" % [kind, model, kmh, pole])
		return true
	if not met and not broke:
		return false
	ok(deep < DEEP and (broke or v_low < 0.6 * speed), "%-8s %-17s %3.0f km/h %-7s Tiefe %.2f m, %s, Tempo danach %.0f km/h" % [kind, model, kmh, "Ecke" if side > 0.0 else "mittig", deep, "gebrochen" if broke else "steht", v_low * 3.6])
	return true


## Teile früherer Aufpralle wegräumen: Stünde das nächste Auto auf ihnen, drückte die Physik es durch den Boden.
func _sweep() -> void:
	var fx = load("res://scripts/car_fx.gd")
	for p in fx.parts.duplicate():
		fx.parts.erase(p)
		if is_instance_valid(p):
			p.queue_free()


## Ist die Anfahrt jetzt frei, auch von Verkehr und losen Dingen? `_spots` hat nur einmal am Anfang gesucht.
func _free_run(pole: Vector3, d: Vector3) -> bool:
	var box := BoxShape3D.new()
	box.size = Vector3(2.9, 1.2, RUN + 8.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(Basis.looking_at(d, Vector3.UP), pole - d * (box.size.z * 0.5 + 0.35) + Vector3.UP * 0.95)
	q.collision_mask = 1 | 4 | 32
	return space.intersect_shape(q, 1).is_empty()


func _standing(pole: Vector3) -> bool:
	var ob: Node = main.systems.get("obstacles")
	if ob == null:
		return true
	for e in ob.broken:
		if (e["pole"]["pos"] as Vector3).distance_to(pole) < 0.3:
			return false
	return true

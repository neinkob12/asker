extends SceneTree
## Nichts ist mehr Luft (Auftrag 63, docs/hindernisse.md): fährt mit dem Auto und geht mit einem Passanten gegen jede Art von Straßenmöbel und
## gegen jede Art abgestelltes Rad. Gemessen wird, ob das Ding im Inneren des Autos bzw. des Passanten war, ohne sich zu bewegen.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_obstacles.gd -- [--teil=auto|leute|klauen|poller] [--art=lantern] [--nur_messen]
## Ausgang 1 bei Fehlern; `--nur_messen` druckt nur die Tabelle (Vergleich mit einem alten Stand).

const SLOW := 5.0                    # m/s: langsames Auto (18 km/h)
const FAST := 17.0                   # m/s: schnelles Auto (61 km/h)
const WORLD_KINDS := ["lantern", "litter", "litter_park", "bollard", "bench", "bench_grid", "bench_grid_red", "bikestand", "bin240", "hydrant", "mailbox", "veh_bike", "planter", "planter2", "cabinet", "glasscont", "tree", "sign", "planterbox", "ticket", "column", "sign_round", "sign_square"]
const FINDS_KINDS := ["bike_black", "bike_blue", "bike_green", "bike_ochre", "bike_rent", "escooter", "moped", "container_blue", "container_black", "container_green", "container_full0", "container_full1", "bin_shut0", "bin_full0", "bin_full1", "switchbox", "barrier", "sofa"]
## Was stehen bleibt, auch wenn das Auto schnell ist; alles andere darf umfallen oder abbrechen
const FIXED := ["bollard", "bench", "bench_grid", "bench_grid_red", "bikestand", "hydrant", "cabinet", "glasscont", "tree", "planterbox", "ticket", "column"]

var main: Node
var opts := {}
var checks := 0
var failures := 0
var space: PhysicsDirectSpaceState3D


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond and not opts.has("nur_messen"):
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_obstacles_%s.json" % opts.get("teil", "alle")
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,crime,riders,impact,wanted,finds,obstacles", "nocustomers": "1", "nopatrol": "1", "new": "1", "hour": "12", "stern": "0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	main.day_night.running = false
	main.systems["finds"].finish_setup()
	space = root.world_3d.direct_space_state
	var tr: Node = main.systems.get("traffic")
	if tr != null:
		tr.set_process(false)
		tr.set_physics_process(false)
		for v in tr.bodies.values():
			if is_instance_valid(v):
				v.collision_layer = 0
	for p in get_nodes_in_group("pedestrians"):
		p.queue_free()
	await frames(20)
	var part := String(opts.get("teil", "alle"))
	if part in ["alle", "auto"]:
		await _cars()
	if part in ["alle", "leute"]:
		await _walkers()
	if part in ["alle", "zeit"]:
		await _cost()
	if part in ["alle", "klauen"]:
		await _steal()
	gs.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func wanted_kinds() -> Array:
	var all: Array = WORLD_KINDS + FINDS_KINDS
	if opts.has("art"):
		return all.filter(func(k: String) -> bool: return k in String(opts["art"]).split(","))
	if opts.has("von"):                    # `--von=1/3`: das erste Drittel (für parallele Läufe)
		var q := String(opts["von"]).split("/")
		var out: Array = []
		for i in all.size():
			if i % int(q[1]) == int(q[0]) - 1:
				out.append(all[i])
		return out
	return all


## Alle Standorte einer Art: [Transform3D, Hülle]. Kleinleben nur in der Nähe von ein paar Orten (es entsteht erst dort).
func places(kind: String) -> Array:
	var out: Array = []
	if kind == "sign":
		for e in main.world.placement["solids"]:
			var post: Vector3 = main.world.sign_post(e) if main.world.has_method("sign_post") else Vector3.INF
			if post != Vector3.INF:
				out.append([Transform3D(Basis.IDENTITY, post), AABB(Vector3(-0.05, 0, -0.05), Vector3(0.1, 3, 0.1))])
		return out
	if kind == "tree":
		for t in main.world.placement["trees"]:
			out.append([Transform3D(Basis.IDENTITY, Vector3(t["x"], 0.14, -t["y"])), AABB(Vector3(-0.2, 0, -0.2), Vector3(0.4, 3, 0.4))])
		return out
	if kind in WORLD_KINDS:
		var mi: MeshInstance3D = main.world._furniture_nodes().get_node(kind)
		var hull := AABB(Vector3(-0.12, 0, -0.12), Vector3(0.24, 4, 0.24)) if kind == "lantern" else mi.mesh.get_aabb()      # der Ausleger hängt hoch
		for p in main.world.placement["props"]:
			if p["model"] == kind:
				out.append([Transform3D(Basis(Vector3.UP, float(p["yaw"]) + PI * 0.5), Vector3(p["x"], p.get("h", 0.14), -p["y"])), hull])
		return out
	var ch: Node = main.systems["finds"].chunks
	for c in ch.cells:
		for m in ch.cells[c].get("standing", []):
			if m["key"] == kind and not m["gone"]:
				out.append([m["xf"], load("res://scripts/finds/finds_models.gd").parts[kind]["aabb"]])
		for it in ch.cells[c]["items"]:
			if it[0] == kind and not ch.cells[c].has("standing"):
				out.append([it[1], load("res://scripts/finds/finds_models.gd").parts[kind]["aabb"]])
	return out


## Freie Anfahrt: eine Richtung, aus der `run` m vor dem Ding nichts im Weg steht und der Boden eben ist.
func approach(at: Vector3, run: float, half: float, beyond := 0.0) -> Vector3:
	const MASK := 1 | 4 | 32
	for k in 24:
		var a := TAU * k / 24.0
		var d := Vector3(sin(a), 0, cos(a))
		var side := Vector3(d.z, 0, -d.x)
		var free := true
		for off in [-half, -half * 0.5, 0.0, half * 0.5, half]:
			for h in [0.35, 0.8, 1.3]:
				var from: Vector3 = at - d * (run + 2.5) + side * off + Vector3(0, h, 0)
				var to: Vector3 = at - d * 1.3 + side * off + Vector3(0, h, 0)
				var q := PhysicsRayQueryParameters3D.create(from, to, MASK)
				q.hit_from_inside = true
				if not space.intersect_ray(q).is_empty():
					free = false
					break
				if beyond > 0.0:
					q = PhysicsRayQueryParameters3D.create(at + d * (beyond + 0.3) + side * off + Vector3(0, h, 0), at + d * 1.3 + side * off + Vector3(0, h, 0), MASK)
					q.hit_from_inside = true
					if not space.intersect_ray(q).is_empty():
						free = false
						break
			if not free:
				break
		if not free:
			continue
		var ys: Array = []
		for s in [0.0, 0.33, 0.66, 1.0]:
			var p: Vector3 = at - d * (1.0 + s * (run + 1.0))
			ys.append(ground(p))
		if ys.min() > -0.05 and ys.max() - ys.min() < 0.17:
			return d
	return Vector3.ZERO


func ground(p: Vector3) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.2, 0), p + Vector3(0, -1.0, 0), 1))
	return (hit["position"] as Vector3).y if not hit.is_empty() else -9.0


## Bringt den Betrachter (Spieler) an einen Ort und wartet, bis dort Kollision, Körper und Kleinleben stehen.
func go(at: Vector3) -> void:
	main.player.global_position = at + Vector3(0, 0.3, 0)
	await frames(3)
	main.systems["finds"].chunks.view = at
	main.systems["finds"].chunks.flush(40.0)
	await frames(25)


## Nahe Orte, an denen eine Kleinleben-Art steht: ein paar Plätze der Karte absuchen.
var used := {}


func find_place(kind: String, run: float, half: float, beyond := 0.0) -> Array:
	var spots: Array = [Vector3(-4, 0, 31), Vector3(12, 0, 100), Vector3(-88, 0, 181), Vector3(60, 0, 150), Vector3(-150, 0, 60), Vector3(120, 0, 40), Vector3(-60, 0, -60), Vector3(200, 0, 120), Vector3(-200, 0, 150)] if kind in FINDS_KINDS else [Vector3.INF]
	for s: Vector3 in spots:
		if s != Vector3.INF:
			await go(s)
		var list := places(kind)
		list.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Transform3D).origin.length() < (b[0] as Transform3D).origin.length())
		var tried := 0
		for e in list:
			var at: Vector3 = (e[0] as Transform3D).origin
			if kind in FINDS_KINDS and (e[0] as Transform3D).basis.y.normalized().y < 0.9:
				continue
			if used.has(at.round()):
				continue                       # hier ist beim letzten Mal schon etwas umgefallen
			tried += 1
			if tried > 40:
				break
			if at.distance_to(main.player.global_position) > 30.0:
				await go(at)
			var d := approach(at, run, half, beyond)
			if d != Vector3.ZERO:
				used[at.round()] = true
				await go(at - d * (run + 6.0))
				return [e[0], e[1], d]
	return []


## Wo das Ding jetzt ist (es kann umgefallen oder weggeflogen sein).
func thing_now(kind: String, home: Vector3) -> Vector3:
	var ob: Node = main.systems.get("obstacles")
	if ob != null:
		var w: Vector3 = ob.where_is(home)
		if w != Vector3.INF:
			return w
	var best := home
	var bd := 0.35
	for b in get_nodes_in_group("physprops"):
		if b.get("kind") == kind and b.has_meta("probe"):
			return b.global_position
	for b in get_nodes_in_group("physprops"):
		if b.get("kind") == kind and b.global_position.distance_to(home) < bd:
			b.set_meta("probe", true)
			best = b.global_position
	return best


func _cars() -> void:
	print("\nAuto gegen alles (Tiefe = so weit steckte das Ding unverrückt im Wagen)")
	for kind in wanted_kinds():
		var speeds: Array = [SLOW, FAST] if not opts.has("tempo") else [float(opts["tempo"]) / 3.6]
		for speed: float in speeds:
			var run := 7.0 if speed == SLOW else 11.0
			var p: Array = await find_place(kind, run, 1.25, 0.0 if kind in FIXED else 5.0)
			if p.is_empty():
				p = await find_place(kind, run, 1.0)
			if p.is_empty():                        # Tonnen stehen an der Hauswand: kurzer, schmaler Anlauf (Auftrag 65)
				run = 3.0
				p = await find_place(kind, run, 0.95)
			if p.is_empty():
				print("  ?      %-16s kein Ort mit freier Anfahrt" % kind)
				continue
			for attempt in 7:                       # kam er nicht an (Bordstein, Hauswand), der nächste Ort
				if await _car_run(kind, p[0], p[2], speed, run):
					break
				p = await find_place(kind, run, 1.25)
				if p.is_empty():
					break


func _car_run(kind: String, xf: Transform3D, d: Vector3, speed: float, run: float) -> bool:
	var home := xf.origin
	for b in get_nodes_in_group("physprops"):
		b.remove_meta("probe")
	var start := home - d * (run + 2.2)
	start.y = ground(start) + 0.05
	var car = main.spawn_vehicle("van", Color(0.2, 0.3, 0.6), Transform3D(Basis.looking_at(d, Vector3.UP), start))
	await frames(2)
	main.enter_vehicle(car)
	await frames(20)
	# `spawn_vehicle` rückt den Wagen auf freien Platz: zurück auf die Linie, sonst fährt er nur knapp vorbei
	var slip: Vector3 = (car.global_position - start).slide(Vector3.UP)
	if slip.length() > 0.15:
		car.global_position -= slip
		await frames(3)
	car.linear_velocity = d * speed
	var deep := 0.0
	var moved := 0.0
	var v_min := speed
	var reach := 99.0
	var side_off := 0.0
	for i in (170 if speed > 8.0 else 260):
		await physics_frame
		car.test_input = Vector2(1.0 if car.forward_speed() < speed else 0.0, 0.0)
		var now := thing_now(kind, home)
		moved = maxf(moved, now.distance_to(home))
		var l: Vector3 = car.global_transform.affine_inverse() * now
		var half: Vector3 = car.size * 0.5
		if absf(l.x) < half.x - 0.12 and absf(l.z) < half.z and l.y < 1.2 and now.distance_to(home) < 0.4:
			deep = maxf(deep, l.z + half.z)
		if opts.has("spur") and absf(l.z) < half.z + 2.0:
			print("   ", i, " Wagen ", car.global_position.snapped(Vector3.ONE * 0.01), " v %.1f" % car.linear_velocity.length(), " Ding ", now.snapped(Vector3.ONE * 0.01), " im Wagen ", l.snapped(Vector3.ONE * 0.01), " neben ", what_is_at(car.global_position + d * half.z, 1.0, [car.get_rid()]))
		reach = minf(reach, (home - car.global_position).dot(d) - half.z)
		if now.distance_to(home) < 0.2:
			side_off = absf(l.x) - half.x
		if (car.global_position - home).dot(d) < 1.5:
			v_min = minf(v_min, car.forward_speed())
		if (car.global_position - home).dot(d) > 6.0:
			break
	# Steht das Ding an einer Hauswand, hält die Wand den Wagen, und das platte Wrack liegt zwischen Wand und Stoßstange
	var gap := 99.0
	for y in [0.45, 0.8]:
		for off in [-0.7, 0.0, 0.7]:
			var eye: Vector3 = home - d * 2.5 + d.cross(Vector3.UP) * off + Vector3.UP * y
			var hit: Dictionary = root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + d * 6.0, 1))
			if not hit.is_empty() and String(hit["collider"].get_parent().name) == "BuildingSolids":
				gap = minf(gap, eye.distance_to(hit["position"]) - 2.5)
	if gap < 3.0:
		print("         Hauswand %.2f m hinter dem Ding" % gap)
	var through := deep > 0.75 and moved < (0.3 if gap > 1.0 else 0.3 * maxf(gap, 0.0))       # so viel Platz hat es noch
	if side_off > 0.25:
		reach = 9.0                              # seitlich vorbei
	if reach > 0.6:
		print("         davor: ", what_is_at(car.global_position, 3.2, [car.get_rid()]), " Tempo %.1f" % car.linear_velocity.length())
		print("  ?      %-16s %2.0f km/h  Wagen kam nicht an (%.1f m davor)" % [kind, speed * 3.6, reach])
	else:
		ok(not through, "%-16s %2.0f km/h  Tiefe %.2f m, Ding bewegt %.2f m, langsamstes Tempo %.1f m/s, Schaden %.0f, Stoßstange bis %.2f m davor" % [kind, speed * 3.6, deep, moved, v_min, car.damage, reach])
	if kind in FIXED and not through and reach < 0.6 and not opts.has("nur_messen"):
		ok(moved < 0.05, "%-16s bleibt fest" % kind)
	var ob: Node = main.systems.get("obstacles")
	if kind.begins_with("bike_") or kind in ["escooter", "moped", "veh_bike"]:
		for n in get_nodes_in_group("fallen_bikes"):
			if not is_instance_valid(n):
				continue
			if n.two != null and (n.two.get_meta("home", Vector3.INF) as Vector3).distance_to(home) < 0.1 and not n.parked:
				for j in 150:
					await physics_frame
					if not is_instance_valid(n) or n.global_transform.basis.y.y < 0.6:
						break
				if is_instance_valid(n) and n.global_transform.basis.y.y > 0.75:
					print("         steht bei ", n.global_position, " v ", n.linear_velocity, " w ", n.angular_velocity, " Alter %.1f" % n.age, " kippt ", n.get("tips"), " liegt still ", n.is_settled, " schläft ", n.sleeping, " neben ", what_is_at(n.global_position, 0.6, [n.get_rid()]))
				if is_instance_valid(n):
					ok(n.global_transform.basis.y.y < 0.75, "%-16s ist umgefallen (Neigung %.0f°)" % [kind, rad_to_deg(acos(clampf(n.global_transform.basis.y.y, -1, 1)))])
	if ob != null:
		for e in ob.broken:
			if e["pole"]["pos"].distance_to(home) < 0.3 and is_instance_valid(e["body"]):
				for j in 200:
					await physics_frame
					if e["body"].global_transform.basis.y.y < 0.7:
						break
				ok(e["body"].global_transform.basis.y.y < 0.76, "%-16s abgebrochen und umgefallen (Neigung %.0f°, %.1f m weiter)" % [kind, rad_to_deg(acos(clampf(e["body"].global_transform.basis.y.y, -1, 1))), e["body"].global_position.distance_to(home)])
	if main.current_vehicle != null:
		main.exit_vehicle()
	main.vehicles.remove_child(car)
	car.queue_free()
	await frames(5)
	return reach <= 0.6


func _walkers() -> void:
	print("\nPassant gegen alles (Abstand = kleinster Abstand der Körpermitte zur Hülle)")
	for kind in wanted_kinds():
		var p: Array = await find_place(kind, 5.0, 0.35, 4.5)
		if p.is_empty():
			print("  ?      %-16s kein Ort mit freiem Weg" % kind)
			continue
		await _walk_run(kind, p[0], p[1], p[2])


func _walk_run(kind: String, xf: Transform3D, box: AABB, d: Vector3) -> void:
	var home := xf * box.get_center()
	home.y = xf.origin.y
	var ped = load("res://scripts/pedestrian.gd").new()
	main.peds.add_child(ped)
	ped.setup(4242)
	ped.global_position = Vector3(home.x, ground(home - d * 5.0) + 0.05, home.z) - Vector3(d.x, 0, d.z) * 5.0
	await frames(10)
	# geradewegs hindurch und 4 m dahinter
	ped.walk_path(PackedVector3Array([home + d * 4.0]), 1.4)
	var near := 9.0
	var inv := xf.affine_inverse()
	var i := 0
	var still := 0
	while i < 900 and still < 240 and ped.state == ped.State.ORDER:
		var was: Vector3 = ped.global_position
		await physics_frame
		i += 1
		if opts.has("spur") and i % 20 == 0:
			var rel: Vector3 = ped.global_position - home
			var walls: Array = []
			for a in 12:
				var v := Vector3(cos(a * PI / 6.0), 0, sin(a * PI / 6.0))
				var h: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ped.global_position + Vector3(0, 0.6, 0), ped.global_position + Vector3(0, 0.6, 0) + v * 2.0, 1))
				walls.append("-" if h.is_empty() else "%.1f" % ped.global_position.distance_to(h["position"] - Vector3(0, 0.6, 0)))
			print("   ", i, " ", rel.snapped(Vector3.ONE * 0.01), " v ", ped.velocity.snapped(Vector3.ONE * 0.1), " Seite ", ped.get_meta("walk_side", 0), " lenkt ", load("res://scripts/obstacles/walk_blocks.gd").steer(ped, d, home + d * 4.0).snapped(Vector3.ONE * 0.1), " ringsum ", " ".join(walls))
		still = still + 1 if ped.global_position.distance_to(was) < 0.004 else 0
		var l: Vector3 = inv * ped.global_position
		var c := box.get_center()
		var q := Vector2(maxf(absf(l.x - c.x) - box.size.x * 0.5, 0.0), maxf(absf(l.z - c.z) - box.size.z * 0.5, 0.0))
		var inside := q == Vector2.ZERO
		var dist := q.length()
		if inside:
			dist = -minf(box.size.x * 0.5 - absf(l.x - c.x), box.size.z * 0.5 - absf(l.z - c.z))
		near = minf(near, dist)
	var left := Vector2(ped.global_position.x - (home + d * 4.0).x, ped.global_position.z - (home + d * 4.0).z).length()
	ok(near > 0.05, "%-16s Abstand %.2f m, am Ziel bis auf %.1f m nach %.1f s" % [kind, near, left, i / 60.0])
	if left >= 1.0:
		print("         steht bei ", ped.global_position - home, " Richtung ", d, " neben ", what_is_at(ped.global_position, 0.8, [ped.get_rid()]))
	if not opts.has("nur_messen"):
		ok(left < 1.0, "%-16s kommt vorbei" % kind)
	ped.queue_free()
	await frames(3)


func what_is_at(p: Vector3, r: float, skip: Array[RID]) -> String:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(r * 2.0, 1.6, r * 2.0)
	q.shape = box
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.1, 0))
	q.collision_mask = 1 | 4 | 32
	q.exclude = skip
	var names: Array = []
	for h in main.get_world_3d().direct_space_state.intersect_shape(q, 12):
		names.append("%s/%s" % [h["collider"].get_parent().name, h["collider"].name])
	return str(names)


func press(action: String, n := 3) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await frames(n)
	e = InputEventAction.new()
	e.action = action
	e.pressed = false
	Input.parse_input_event(e)
	await frames(2)


## Vor jede Art abgestelltes Rad stellen, Hinweis lesen, E drücken, ein Stück fahren, absteigen; dann ein Fahrer im Verkehr.
func _steal() -> void:
	print("\nKlauen und fahren")
	var pl: Node3D = main.player
	var crimes: Array = []
	var ev: Node = root.get_node("Events")
	ev.on("crime", func(d: Dictionary) -> void: crimes.append(d["kind"]))
	for kind: String in ["bike_black", "bike_blue", "bike_green", "bike_ochre", "bike_rent", "escooter", "moped"]:
		var p: Array = await find_place(kind, 2.0, 0.4)
		if p.is_empty():
			print("  ?      %-16s kein Ort" % kind)
			continue
		var at: Vector3 = (p[0] as Transform3D).origin
		var d: Vector3 = p[2]
		pl.global_position = at - d * 1.5 + Vector3(0, 0.1, 0)
		pl.rotation.y = atan2(-d.x, -d.z)
		await frames(12)
		var hint: String = main.riding.hint
		ok(hint.ends_with("klauen"), "%-16s Hinweis „%s“" % [kind, hint])
		crimes.clear()
		await press("interact")
		var w = main.riding.mounted
		ok(w != null, "%-16s aufgestiegen" % kind)
		if w == null:
			continue
		var look := String({"bike_black": "korb", "bike_green": "weide", "bike_rent": "miet", "bike_blue": "sport", "bike_ochre": "sport"}.get(kind, ""))
		ok(w.look == look, "%-16s bleibt, wie es aussah (Ausführung „%s“)" % [kind, w.look])
		ok(crimes.has("bike_theft"), "%-16s Diebstahl gemeldet" % kind)
		ok(w.global_position.distance_to(at) < 0.4, "%-16s steht, wo es stand (%.2f m)" % [kind, w.global_position.distance_to(at)])
		var from: Vector3 = w.global_position
		# frei fahren: dorthin drehen, wo Platz ist
		var out := approach(at, 5.0, 0.5)
		for turn in 6:                          # steht es zwischen Autos: in die nächste Richtung
			w.global_position = from
			w.rotation.y = (atan2(out.x, out.z) if out != Vector3.ZERO else w.rotation.y) + turn * PI / 3.0
			Input.action_press("move_forward")
			await frames(110)
			Input.action_release("move_forward")
			if w.global_position.distance_to(from) > 2.0 or main.riding.mounted == null:
				break
		if w.global_position.distance_to(from) <= 2.0:
			print("         neben ", what_is_at(w.global_position, 1.2, [w.get_rid()]), " gestürzt %.1f, sitzt %s" % [w.fallen, w.mounted])
		ok(w.global_position.distance_to(from) > 2.0, "%-16s %s fährt, %.1f m in 1,8 s" % [kind, w.spec["title"], w.global_position.distance_to(from)])
		if main.riding.mounted != null:
			await press("interact")
		ok(main.riding.mounted == null, "%-16s abgestiegen" % kind)
		for side: float in [1.2, -1.2, 0.8, -0.8]:      # steht dort ein fremdes Rad näher: von der anderen Seite
			pl.global_position = w.global_position + w.global_transform.basis.x * side
			pl.rotation.y = atan2(-(w.global_position - pl.global_position).x, -(w.global_position - pl.global_position).z)
			await frames(8)
			if main.riding.reachable().get("node") == w:
				break
		ok(main.riding.hint == "E  Aufsteigen", "%-16s gehört jetzt dir: „%s“" % [kind, main.riding.hint])
		main.riding.release(w)
	# Spielstand: Was geklaut ist, steht nach dem Laden nicht noch einmal am alten Platz
	var f: Node = main.systems["finds"]
	var data: Dictionary = JSON.parse_string(JSON.stringify(f._save()))
	ok((data["ridden"] as Array).size() >= 6, "Spielstand merkt sich %d geklaute Räder" % (data["ridden"] as Array).size())
	f._load(data)
	await frames(60)
	var back := 0
	for c in f.chunks.cells:
		for m in f.chunks.cells[c]["standing"]:
			back += 1 if data["ridden"].has(m["id"]) and not m["gone"] else 0
	ok(back == 0 and f.chunks.cells.size() > 0, "nach dem Laden bleibt ihr Platz leer (%d doppelt)" % back)
	root.get_node("Events").send("game_loaded", {"test": true})
	await _steal_moving(crimes)


func _steal_moving(crimes: Array) -> void:
	var tr: Node = main.systems["traffic"]
	var pl: Node3D = main.player
	tr.set_process(true)
	tr.set_physics_process(true)
	for v in tr.bodies.values():
		if is_instance_valid(v):
			v.collision_layer = 4
	for kind in ["bike", "scooter", "motorbike"]:
		var done := false
		for attempt in 4:
			pl.global_position = Vector3(12, 0.3, 100)
			await frames(20)
			var body = main.systems["riders"].spawn_rider(kind, Vector3(12, 0, 100), Vector3.ZERO, 3.5)
			if body == null:
				continue
			await frames(4)
			if not is_instance_valid(body):
				continue
			# einen Meter neben die Spur, vier Meter voraus, Blick quer zur Fahrbahn: so steht man, wenn man auf jemanden wartet
			var f := Vector3(body.veh.dir.x, 0, body.veh.dir.y)
			var right := Vector3(-f.z, 0, f.x)
			pl.global_position = body.global_position + f * 4.0 + right * 1.6 + Vector3(0, 0.1, 0)
			pl.rotation.y = atan2(right.x, right.z)
			crimes.clear()
			var saw := false
			for i in 200:
				await physics_frame
				if String(main.riding.hint).contains("Runterziehen") or (pl.focus_target != null and is_instance_valid(pl.focus_target)):
					saw = true
					break
			if not saw:
				continue
			# Fährt gerade noch jemand vorbei, holt E den Nächsten herunter: gemessen wird, ob genau einer sein Rad verliert
			var near: Array = tr.bodies.values().filter(func(b: Variant) -> bool: return is_instance_valid(b) and b.has_method("has_rider") and b.has_rider() and b.global_position.distance_to(pl.global_position) < 8.0)
			var kinds := near.map(func(b: Node) -> String: return String(b.veh.kind))
			await press("interact", 2)
			var lost: Array = range(near.size()).filter(func(k: int) -> bool: return not is_instance_valid(near[k]) or not near[k].has_rider())
			var got: String = kinds[lost[0]] if lost.size() == 1 else ""
			ok(lost.size() == 1, "%-16s fahrend: E holt den Fahrer herunter" % kind)
			ok(crimes.has("assault"), "%-16s fahrend: Überfall gemeldet" % kind)
			for i in 240:
				await physics_frame
				var list: Array = get_nodes_in_group("fallen_bikes") + main.riding.wheelers.filter(func(w: Node3D) -> bool: return w.fallen > 0.0)
				if list.is_empty():
					continue
				list.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(pl.global_position) < b.global_position.distance_to(pl.global_position))
				var to: Vector3 = list[0].global_position - pl.global_position
				if to.length() > 1.4:
					pl.global_position += Vector3(to.x, 0, to.z).normalized() * 0.06       # hingehen
				pl.rotation.y = atan2(-to.x, -to.z)
				if String(main.riding.hint).contains("aufheben"):              # Auftrag 66: liegt es, hebt man es erst auf
					done = true
					await press("interact")
					ok(main.riding.mounted == null and main.riding.lift.active(), "%-16s fahrend: wird erst aufgehoben" % kind)
					for ped in main.peds.get_children():      # ein Schlag des Fahrers bräche das Aufheben ab (`check_bikes`): hier geht es ums Klauen
						if ped is Node3D and (ped as Node3D).global_position.distance_to(pl.global_position) < 12.0 and ped.has_method("die"):
							ped.queue_free()
					var hits: String = "Stürze %s, Gesundheit %s" % [main.systems["impact"].stats["player_hits"], root.get_node("GameState").health]
					tr.set_physics_process(false)             # er steht mitten auf der Fahrbahn: solange hält der Verkehr
					for k in 300:
						if main.riding.mounted != null:
							break
						if k % 60 == 59 and not main.riding.lift.active() and String(main.riding.hint).contains("aufheben"):
							await press("interact")      # mitten auf der Fahrbahn angestoßen: noch einmal zugreifen
						await physics_frame
					tr.set_physics_process(true)
					ok(main.riding.mounted != null and main.riding.mounted.kind == got, "%-16s fahrend: nach %.1f s selbst aufgestiegen (%s, %s statt %s)" % [kind, i / 60.0, str(main.riding.lift.stats), main.riding.mounted.kind if main.riding.mounted != null else hits, got])
					break
			break
		ok(done, "%-16s fahrend geklaut" % kind)
		if main.riding.mounted != null:
			main.riding.force_dismount()
			await frames(5)
		for w in main.riding.wheelers.duplicate():
			if w.global_position.distance_to(pl.global_position) < 40.0:
				main.riding.release(w)


## Rechenzeit: eine Frage eines Passanten und der Takt des Systems (nur Zahlen dieses Rechners).
func _cost() -> void:
	var ob: Node = main.systems["obstacles"]
	var wb: GDScript = load("res://scripts/obstacles/walk_blocks.gd")
	await frames(30)
	var who := Node3D.new()
	main.add_child(who)
	var at: Vector3 = main.player.global_position
	var t0 := Time.get_ticks_usec()
	for i in 4000:
		who.global_position = at + Vector3(sin(i * 1.7) * 30.0, 0, cos(i * 2.3) * 30.0)
		wb.steer(who, Vector3(sin(i), 0, cos(i)), at)
	var each := (Time.get_ticks_usec() - t0) / 4000.0
	t0 = Time.get_ticks_usec()
	for i in 50:
		ob._moving_blocks()
	var tick := (Time.get_ticks_usec() - t0) / 50.0
	print("Rechenzeit: Ausweichen %.1f µs je Passant und Schritt, Eintragen %.0f µs alle 0,2 s" % [each, tick])
	ok(each < 60.0 and tick < 2500.0, "bleibt klein")
	who.queue_free()

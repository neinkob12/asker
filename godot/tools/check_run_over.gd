extends SceneTree
## Leichte Dinge halten kein Auto auf (Auftrag 65, docs/hindernisse.md): fährt auf einer ebenen Bahn mit gehaltenem Gas über E-Roller, Räder,
## Mopeds, Stühle, Eimer und Schilder, frontal, mit der Ecke und in der Radspur, stehend und liegend, und misst Springen, Drehen und Hängen.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_run_over.gd -- [--was=scooter,bike] [--tempo=10,30,50,80,120] [--wagen=van] [--nur_messen] [--spur]
##   … --was=verkehr   derselbe Kram auf der Fahrbahn vor Autos des Verkehrs: Nach ein paar Sekunden Geduld fahren sie darüber
## Ausgang 1 bei Fehlern.

const DECK := 70.0                      # m über der Stadt: eine leere, ebene Bahn
const KINDS := ["scooter", "scooter_liegt", "scooter_quer", "bike", "bike_liegt", "moped", "moped_liegt", "fahrer", "fahrer_quer", "gestuerzt", "chair", "table", "veh_bike", "bin240", "litter", "litter_park", "sign", "lantern", "mailbox"]
const POLES := ["litter", "litter_park", "sign", "lantern", "mailbox"]
const LIFT_MAX := 0.16                  # m, die der Wagen steigen darf
const TILT_MAX := 5.0                   # Grad
const YAW_MAX := 6.0                    # Grad
const KEEP_MIN := 0.62                  # so viel vom Tempo bleibt mindestens

var main: Node
var traffic: Node
var opts := {}
var checks := 0
var failures := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond and not opts.has("nur_messen"):
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_run_over.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,riders,impact,finds,obstacles", "nocustomers": "1", "nopatrol": "1", "new": "1", "hour": "12", "stern": "0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	main.day_night.running = false
	traffic = main.systems["traffic"]
	if String(opts.get("was", "")) == "verkehr":
		await _check_traffic()
		print("\n%d Prüfungen, %d Fehler" % [checks, failures])
		quit(1 if failures > 0 else 0)
		return
	traffic.set_process(false)              # der Verkehr steht still; nur das Rammen rechnet die Prüfung selbst (`_check_rams`)
	traffic.set_physics_process(false)
	for b in traffic.bodies.values():
		b.collision_layer = 0
	var deck := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(60, 2, 700)
	cs.shape = sh
	deck.add_child(cs)
	main.add_child(deck)
	deck.global_position = Vector3(0, DECK - 1.0, 0)
	await frames(5)
	var kinds: Array = String(opts["was"]).split(",") if opts.has("was") else KINDS
	var speeds: Array = String(opts.get("tempo", "10,30,50,80,120")).split(",")
	for kind: String in kinds:
		for s: String in speeds:
			for off: float in [0.0, 0.62]:
				await _run(kind, float(s) / 3.6, off)
	gs.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _thing(kind: String, at: Vector3) -> Node:
	var riding: Node = main.riding
	var art := kind.split("_")[0]
	if art in ["scooter", "bike", "moped"]:
		var yaw := PI * 0.5 if kind.ends_with("quer") or kind.ends_with("liegt") else 0.4
		var w = riding._make_wheeler(art, Transform3D(Basis(Vector3.UP, yaw), at))
		if kind.ends_with("liegt"):
			w.lay_down(1.0)
		return w
	if art == "fahrer":
		var body = main.systems["riders"].spawn_rider("scooter", Vector3(-4, 0, 31), Vector3.ZERO, 0.0)
		if body == null:
			return null
		var dir := Vector2(1, 0) if kind.ends_with("quer") else Vector2(0, -1)
		body.veh.dir = dir
		body.veh.speed = 0.0
		body.veh.pos = Vector2(at.x, at.z)
		body.sync_to_physics = false
		body.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), at)
		return body
	if kind == "gestuerzt":
		var w = riding._make_wheeler("scooter", Transform3D(Basis(Vector3.UP, 0.0), at))
		riding.wheelers.erase(w)
		w.get_parent().remove_child(w)
		w.remove_from_group("twowheelers")
		w.collision_layer = 0
		w.collision_mask = 0
		w.set_physics_process(false)
		var b = load("res://scripts/riders/fallen_bike.gd").new()
		main.world.add_child(b)
		b.setup(w, "scooter", Transform3D(Basis(Vector3.UP, 0.8), at), Vector3(0, 0, -2.0), 1.0)
		b.settled.connect(main.systems["riders"]._on_bike_settled)
		return b
	if kind in ["chair", "table", "veh_bike", "bin240"]:
		return main.physprops.make_body(kind, Transform3D(Basis(Vector3.UP, 0.6), at + Vector3(0, 0.02, 0)))
	if kind in POLES:
		return _pole(kind, at)
	return null


## Ein Mast auf der Bahn, wie ihn die Stadt hat: Bild, fester Fuß, Eintrag im System.
func _pole(kind: String, at: Vector3) -> Node:
	var mi := MeshInstance3D.new()
	if kind == "sign":
		var st := SurfaceTool.new()
		var rod := CylinderMesh.new()
		rod.height = 2.6
		rod.top_radius = 0.03
		rod.bottom_radius = 0.03
		rod.radial_segments = 8
		st.append_from(rod, 0, Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0)))
		var plate := BoxMesh.new()
		plate.size = Vector3(0.6, 0.6, 0.02)
		st.append_from(plate, 0, Transform3D(Basis.IDENTITY, Vector3(0, 2.3, 0.05)))
		mi.mesh = st.commit()
	else:
		var lib: Node = (load("res://assets/props/furniture.glb") as PackedScene).instantiate()
		for ch: MeshInstance3D in lib.find_children("*", "MeshInstance3D", true, false):
			if ch.name == kind or (kind == "lantern" and ch.name == "lantern_arc"):
				mi.mesh = ch.mesh
		lib.free()
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.12
	cyl.height = 3.0
	cs.shape = cyl
	cs.position.y = 1.5
	body.add_child(cs)
	mi.add_child(body)
	main.add_child(mi)
	mi.global_position = at
	main.systems["obstacles"].masts.add({"kind": kind, "pos": at, "xf": mi.global_transform, "r": 0.12, "down": false, "node": mi})
	return mi


func _run(kind: String, speed: float, off: float) -> void:
	var at := Vector3(0, DECK, 0)
	var thing := _thing(kind, at)
	if thing == null:
		return
	await frames(3)
	if opts.has("spur") and thing is MeshInstance3D:
		print("    Ding bei ", thing.global_position, " Netz ", thing.mesh, " Mast-Einträge ", main.systems["obstacles"].masts.cells.get(Vector2i(0, 0), []).size())
	var dist := clampf(speed * 1.2, 7.0, 30.0)
	var car = main.spawn_vehicle(String(opts.get("wagen", "limousine")), Color(0.2, 0.3, 0.6), Transform3D(Basis.IDENTITY, Vector3(off, DECK, dist)))
	await frames(2)
	main.enter_vehicle(car)
	await frames(12)
	car.global_position = Vector3(off, car.global_position.y, dist)
	car.linear_velocity = Vector3(0, 0, -speed)
	var y0: float = car.global_position.y
	var lift := 0.0
	var tilt := 0.0
	var yaw := 0.0
	var vmin := speed
	var steps := int(minf(dist / speed + 3.5, 9.0) * 60.0)
	for i in steps:
		car.test_input = Vector2(1.0 if car.forward_speed() < speed else 0.0, 0.0)
		if kind.begins_with("fahrer"):
			traffic._check_rams(car)
		await physics_frame
		lift = maxf(lift, car.global_position.y - y0)
		if kind in POLES and car.global_position.z < -12.0:
			if car.global_position.z < -20.0:
				break
			continue                         # ein verbogenes Auto zieht danach zur Seite (Fahrphysik), hier zählt der Stoß
		tilt = maxf(tilt, rad_to_deg(acos(clampf(car.global_transform.basis.y.y, -1, 1))))
		yaw = maxf(yaw, absf(rad_to_deg(atan2(car.global_transform.basis.z.x, car.global_transform.basis.z.z))))
		vmin = minf(vmin, car.linear_velocity.length())
		if opts.has("spur") and i % 6 == 0 and car.global_position.z < 6.0:
			print("    %d z %.2f y %.2f v %.1f" % [i, car.global_position.z, car.global_position.y - y0, car.linear_velocity.length()])
		if car.global_position.z < -40.0:
			break
	var far: float = -car.global_position.z
	if kind in POLES:
		await _judge_pole(kind, speed, off, car, vmin, yaw, tilt)
		_away(car)
		main.systems["obstacles"].masts.mend_all()
		main.systems["obstacles"].masts.cells.erase(Vector2i(0, 0))
		thing.queue_free()
		await frames(4)
		return
	var good := lift < LIFT_MAX and tilt < TILT_MAX and yaw < YAW_MAX and vmin > speed * KEEP_MIN and far > 5.0
	ok(good, "%-14s %3.0f km/h %s  Höhe %.2f m, Neigung %4.1f°, Drehung %5.1f°, kleinstes Tempo %3.0f %%, dahinter %5.1f m, Schaden %.0f" % [kind, speed * 3.6, "mittig  " if off == 0.0 else "Radspur ", lift, tilt, yaw, 100.0 * vmin / speed, far, car.damage])
	_away(car)
	for g: String in ["fallen_bikes", "twowheelers", "physprops"]:
		for x in get_nodes_in_group(g):
			if x is Node3D and x.global_position.y > DECK - 10.0:
				if x is TwoWheeler and x in main.riding.wheelers:
					main.riding.release(x)
				else:
					x.queue_free()
	main.systems["obstacles"].run_over.clear()
	main.systems["riders"]._clear_all()       # sonst liegen die Fahrer der vorigen Läufe alle auf derselben Stelle
	await frames(4)


func _away(car: Node) -> void:
	if main.current_vehicle != null:
		main.exit_vehicle()
	main.vehicles.remove_child(car)
	car.queue_free()


## Stufe nach Tempo, Stumpf bleibt, Oberteil liegt, Licht aus, der Wagen kommt weiter (außer er war langsamer als der Knick einer Laterne).
func _judge_pole(kind: String, speed: float, off: float, car: Node3D, vmin: float, yaw: float, tilt: float) -> void:
	var masts: Node = main.systems["obstacles"].masts
	var spec: Dictionary = ObstaclesBalance.BREAK[kind]
	var want := "tear" if speed >= spec["tear"] else ("kink" if speed >= spec["kink"] or spec.get("soft", false) else "bent")
	var got := "nichts"
	var where: float = -car.global_position.z
	var stump := 0.0
	var lies := 90.0
	if not masts.bent.is_empty():
		got = "bent"
	if not masts.broken.is_empty():
		var e: Dictionary = masts.broken[0]
		await frames(90)
		# Nach 120 km/h kullert ein abgerissener Eimer manchmal noch: gemessen wird, wenn er liegt (höchstens 4 s)
		for k in 150:
			if not (e["body"] is RigidBody3D):
				break                              # nur geknickt: das Oberteil hängt fest am Stumpf
			if (e["body"] as RigidBody3D).linear_velocity.length() < 0.15 and (e["body"] as RigidBody3D).angular_velocity.length() < 0.3:
				break
			await physics_frame
		got = e["stage"]
		stump = (e["stump"].get_node("Bild") as MeshInstance3D).mesh.get_aabb().end.y
		lies = rad_to_deg(acos(clampf(e["body"].global_transform.basis.y.y, -1, 1)))
	var flat: bool = car.wheel_flat.has(true)          # ein geplatzter Reifen zieht den Wagen zur Seite (Fahrphysik)
	var past := where > 5.0 if want != "bent" else where < 0.0
	var stays := want == "bent" or (stump > 0.04 and stump < 0.8 and lies > 55.0)
	ok(got == want and past and stays and yaw < (20.0 if flat else 10.0) and tilt < 6.0, "%-8s %3.0f km/h %s  %s, Stumpf %.2f m, liegt bei %3.0f°, Wagen %.1f m dahinter, kleinstes Tempo %3.0f %%, Drehung %.1f°, Neigung %.1f°, Schaden %.0f%s"
			% [kind, speed * 3.6, "mittig  " if off == 0.0 else "Radspur ", got, stump, lies, where, 100.0 * vmin / speed, yaw, tilt, car.damage, ", Reifen platt" if flat else ""])


## Vor drei fahrende Autos des Verkehrs kommt etwas Leichtes auf die Spur. Keines bleibt länger als 20 s davor hängen.
func _check_traffic() -> void:
	main.player.global_position = Vector3(12, 0.3, 130)
	await frames(240)
	var ro: Node = main.systems["obstacles"].run_over
	var tries := {}
	var queue := ["scooter_liegt", "gestuerzt", "chair", "bin240"]
	while not queue.is_empty():
		var kind: String = queue.pop_front()
		tries[kind] = int(tries.get(kind, 0)) + 1
		var pick = null
		for i in 1200:
			for b in traffic.bodies.values():
				if is_instance_valid(b) and b.veh != null and b.veh.hl > 1.5 and b.veh.speed > 5.0 and b.global_position.distance_to(main.player.global_position) < 40.0:
					var d0: Vector2 = b.veh.dir
					await frames(20)
					if is_instance_valid(b) and b.veh.dir.dot(d0) > 0.9995 and b.veh.speed > 5.0:
						pick = b
					break
			if pick != null:
				break
			await physics_frame
		if pick == null:
			ok(false, "%s: kein fahrendes Auto in der Nähe gefunden" % kind)
			continue
		var veh = pick.veh
		var at := Vector3(veh.pos.x + veh.dir.x * 9.0, 0.02, veh.pos.y + veh.dir.y * 9.0)
		var before: int = ro.stats["hits"]
		var thing: Node = _thing(kind, at)
		var t := 0.0
		var past := -1.0
		var near := 99.0
		while t < 25.0:
			await physics_frame
			t += 1.0 / 60.0
			near = minf(near, veh.pos.distance_to(Vector2(at.x, at.z)))
			if opts.has("spur") and int(t * 60.0) % 20 == 0:
				var o: Vector2 = Vector2(at.x, at.z) - veh.pos
				print("    t %.1f längs %.1f quer %.1f Tempo %.1f" % [t, o.dot(veh.dir), o.cross(veh.dir), veh.speed], " Ding ", thing.global_position - at if is_instance_valid(thing) else null, " Art ", thing.get("fallen") if is_instance_valid(thing) else null, " ", main.riding.wheelers.size(), " ", ro._traffic_t, " Spieler ", pick.global_position.distance_to(main.player.global_position), " ", pick.global_position.distance_to(Vector3(veh.pos.x, 0, veh.pos.y)))
			if not is_instance_valid(pick) or veh.pos.distance_to(Vector2(at.x, at.z)) > 22.0:
				past = t
				break
		if past > 0.0 and near > 0.9 and tries[kind] < 10:
			queue.push_front(kind)                    # der Wagen ist vorher abgebogen: noch einmal
		else:
			ok(past > 0.0 and past < 20.0 and ro.stats["hits"] > before, "%-14s vor %s: weiter nach %.1f s, kleinster Abstand %.1f m, überfahren %d" % [kind, String(veh.kind), past, near, ro.stats["hits"] - before])
		if is_instance_valid(thing):
			if thing is TwoWheeler and thing in main.riding.wheelers:
				main.riding.release(thing)
			else:
				thing.queue_free()
		ro.clear()
		await frames(30)

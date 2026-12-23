extends "res://tools/film_climb_people.gd"
## Prüft kletternde Verfolger und Fliehende (docs/klettern.md):
##   godot --headless --fixed-fps 60 --path godot --script tools/check_climb_people.gd -- --nur=raum        (auch 30 und 45, dann --bilder-je-s)
##   godot --headless --fixed-fps 60 --path godot --script tools/check_climb_people.gd -- --nur=welt        (ganze Stadt)
## raum: jedes Hindernis mit Beamten, Schlägern und Fliehenden; Hände auf der Kante, Füße nicht im Hindernis, kein Ruck; Treffer, Hindernis weg,
## zu hoch, Schlendernde klettern nicht. welt: zum Spieler auf den Bahnsteig, über geparkte Autos, Bahnsteigkante beim Herausholen.

var failures := 0
var checks := 0
var gs: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func _initialize() -> void:
	await process_frame
	gs = root.get_node("GameState")
	for p in _opt("nur", "raum,welt").split(","):
		print("--- " + p)
		await call("_part_" + p)
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _end_scene() -> void:
	stage.queue_free()
	await process_frame
	await process_frame


## Meldet sich am Ende jedes Bildes, wenn alles gerechnet ist.
class Late extends Node:
	signal done
	func _ready() -> void:
		process_priority = 100000
	func _process(_d: float) -> void:
		done.emit()


func _part_raum() -> void:
	var dt := 1.0 / float(_opt("bilder-je-s", "60"))
	for kind: String in ["polizei", "schlaeger", "flucht"]:
		for name: String in ["gelaender", "kiste", "bahnsteig", "haube", "dach"]:
			await _one(name, kind, dt)
	await _limits()


func _one(name: String, kind: String, dt: float) -> void:
	_with_ped(name, 3.5, kind)
	var cam := Camera3D.new()                   # wer nicht zu sehen ist, rechnet seine Haltung seltener
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(5.2, 1.5, 0.4), Vector3(0, 0.95, -0.1))
	cam.make_current()
	for i in 40:
		await process_frame
	var seen := {}
	var marks := {}                             # hängen am Skelett: zeigen die Haltung nach allen Schichten
	for k: String in ["hand.L", "hand.R", "head"]:
		var m := BoneAttachment3D.new()
		m.bone_name = "DEF-" + k
		ped.skeleton.add_child(m)
		marks[k] = m
	_send(kind)
	var slip := 0.0
	var planted := 0
	var jump := 0.0
	var in_wall := 0
	var log := "--spur" in OS.get_cmdline_user_args()
	var last := Vector3.INF
	var late := Late.new()
	stage.add_child(late)
	var climbed := false
	var ball := SphereShape3D.new()
	ball.radius = 0.02
	var space: PhysicsDirectSpaceState3D = pl.get_world_3d().direct_space_state
	for f in int(4.0 / dt):
		await late.done
		for k: String in marks:
			seen[k] = (marks[k] as Node3D).global_position
		var c: Variant = climb.npcs._by.get(ped.get_instance_id())
		if climbed and "--spur" in OS.get_cmdline_user_args():
			print("      > %s Modell %s Kopf %s Hüfte %s" % [str(ped.global_position.snappedf(0.01)), str(ped.model.global_position.snappedf(0.01)), str((seen["head"] as Vector3).snappedf(0.01)), str(ped.skeleton.get_bone_global_pose(ped.hips_bone).origin.snappedf(0.01))])
		if c != null and c["phase"] == "climb" and c.has("pose") and seen.has("head"):
			climbed = true
			var path = c["path"]
			var u := float(c["u"])
			for i in 2:
				var t: Array = c["pose"].hand_times(i)
				var grip: Variant = path.plan["hands"][i]
				if t.is_empty() or grip == null or u < float(t[1]) + 0.03 or u > float(t[2]) - 0.03:
					continue
				planted += 1
				slip = maxf(slip, (seen["hand." + "LR"[i]] as Vector3).distance_to(grip["at"]) - 0.09)
			var head: Vector3 = seen["head"]
			if log:
				print("      u %.2f Griffe %s %s Füße %s Kopf %s L %s R %s" % [u, str((path.plan["hands"][0]["at"] as Vector3).snappedf(0.01)) if path.plan["hands"][0] != null else "-", str(path.hand_times(0)), str(ped.global_position.snappedf(0.01)), str(head.snappedf(0.01)), str((seen["hand.L"] as Vector3).snappedf(0.01)), str((seen["hand.R"] as Vector3).snappedf(0.01))])
			if last != Vector3.INF:
				jump = maxf(jump, head.distance_to(last) / dt)
				if log and head.distance_to(last) / dt > 6.0:
					print("      schnell: %.1f m/s bei u %.2f" % [head.distance_to(last) / dt, u])
			last = head
			for s: String in (["head"] if name in ["haube", "dach"] else ["hand.L", "hand.R", "head"]):      # Autos haben nur grobe Kästen
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = ball
				q.transform.origin = seen[s]
				q.collision_mask = 1
				if not space.intersect_shape(q, 1).is_empty():
					in_wall += 1
					if log:
						print("      drin: %s bei u %.2f %s" % [s, u, str((seen[s] as Vector3).snappedf(0.01))])
		if climbed and ped.climber == null and ped.global_position.z < -1.6:
			break
	var st: Dictionary = climb.npcs.stats
	var over: bool = ped.global_position.z < -0.4
	ok(climbed and over and ped.climber == null and st["aborted"] == 0, "%s/%s: hinüber (%s, Ende %s)" % [name, kind, "drüber" if st["vault"] > 0 else "hoch", str(ped.global_position.snappedf(0.01))])
	ok(planted > 1 and slip < 0.06, "%s/%s: Hände auf der Kante (%d Bilder, größter Abstand %.1f cm)" % [name, kind, planted, slip * 100.0])
	if log:
		print("      Ende " + name)
	# bei 45 Bildern stecken in manchem Bild zwei Rechenschritte, wie beim Laufen auch
	ok(jump < (12.0 if absf(dt - 1.0 / 45.0) < 0.001 else 9.0) and in_wall == 0, "%s/%s: kein Ruck (Kopf %.1f m/s), nichts im Hindernis (%d)" % [name, kind, jump, in_wall])
	ok(ped.skeleton.get_node_or_null("ClimbPose") == null and (ped.foot_lock == null or ped.foot_lock.active), "%s/%s: danach wieder normale Haltung" % [name, kind])
	await _end_scene()


func _until_mid(kind := "polizei", name := "kiste") -> bool:
	_with_ped(name, 3.5, kind)
	for i in 20:
		await process_frame
	_send(kind)
	for f in 200:
		await process_frame
		var c: Variant = climb.npcs._by.get(ped.get_instance_id())
		if c != null and c["phase"] == "climb" and float(c["u"]) > 0.45:
			return true
	return false


func _limits() -> void:
	# Treffer mittendrin
	var mid := await _until_mid("schlaeger")
	ped.take_hit(Vector3(0, 0, 1), 10.0, pl.global_position)
	for f in 60:
		await process_frame
	ok(mid and climb.npcs.stats["aborted"] >= 1 and ClimbProbe.fits(pl.get_world_3d().direct_space_state, ped.global_position, [ped.get_rid(), pl.get_rid()], 0.28, 1.7), "Schlag mittendrin: bricht ab, steckt nirgends (%s)" % str(ped.global_position.snappedf(0.01)))
	await _end_scene()
	# umgeworfen
	mid = await _until_mid("polizei")
	ped.start_ragdoll(Vector3(0, 1, 3))
	for f in 30:
		await process_frame
	ok(mid and ped.climber == null and ped.skeleton.get_node_or_null("ClimbPose") == null, "umgeworfen: fällt als Figur ohne Kletterhaltung")
	await _end_scene()
	# Hindernis verschwindet
	mid = await _until_mid("polizei")
	var c: Dictionary = climb.npcs._by[ped.get_instance_id()]
	instance_from_id(c["body"]).queue_free()
	for f in 60:
		await process_frame
	ok(mid and climb.npcs.stats["aborted"] == 1 and ped.global_position.y < 0.1, "Hindernis weg: steht wieder unten (%.2f m)" % ped.global_position.y)
	await _end_scene()
	# Figur verschwindet mittendrin
	mid = await _until_mid("polizei")
	ped.queue_free()
	for f in 10:
		await process_frame
	ok(mid and climb.npcs._by.is_empty(), "Figur weg: aufgeräumt")
	await _end_scene()
	# zu hoch
	for name: String in ["mauer", "zaun"]:
		_with_ped(name, 3.0, "polizei")
		for i in 20:
			await process_frame
		_send("polizei")
		for f in 120:
			await process_frame
		ok(climb.npcs.stats["climbs"] == 0, "%s: zu hoch für Verfolger" % name)
		await _end_scene()
	# Schlendern
	_with_ped("kiste", 3.0, "polizei")
	for i in 20:
		await process_frame
	ped.walk_path(PackedVector3Array([pl.global_position]), 1.3)
	for f in 200:
		await process_frame
	ok(climb.npcs.stats["climbs"] == 0, "wer schlendert, klettert nicht")
	await _end_scene()
	# Der Spieler steht oben: der Schläger kommt nach und schlägt zu
	gs.health = 100.0
	gs.down = false
	_with_ped("bahnsteig", 3.5, "schlaeger", 104, 1.6)
	pl.position.y = 0.7
	pl.add_to_group("player")
	for i in 20:
		await process_frame
	_send("schlaeger")
	var close := 99.0
	for f in 360:
		await process_frame
		if f % 60 == 0 and "--spur" in OS.get_cmdline_user_args():
			print("      oben: Zustand %d, Kampf %.2f, cd %.2f, Ausholen %.2f, Abstand %.2f, %s" % [ped.state, ped.fight_time, ped.fight_cd, ped.fight_windup, ped.global_position.distance_to(pl.global_position), str(climb.npcs._by)])
		close = minf(close, ped.global_position.distance_to(pl.global_position))
	ok(climb.npcs.stats["climbs"] >= 1 and close < 1.5 and gs.health < 100.0, "Spieler oben: Schläger kommt nach (%.1f m) und trifft (Gesundheit %.0f, %d Treffer, %s)" % [close, gs.health, ped.fight_landed, climb.npcs._by.get(ped.get_instance_id(), {}).get("phase", "-")])
	await _end_scene()
	gs.health = 100.0
	gs.down = false


# --- Stadt ---------------------------------------------------------------------------------------------------------------

func _part_welt() -> void:
	gs.save_path = "user://check_climb_people_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "tram,crime,actions,deal,underground,obstacles,climb", "nocustomers": "1", "hour": "13.0", "passengers": "0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	pl = main.player
	climb = main.systems.get("climb")
	main.day_night.running = false
	for i in 30:
		await physics_frame
	var people = climb.npcs
	var space: PhysicsDirectSpaceState3D = pl.get_world_3d().direct_space_state
	var map: RID = pl.get_world_3d().navigation_map
	var tram = main.systems.get("tram")
	tram.clear_trains()
	await physics_frame
	var quick := _opt("auto", "")                   # nur ein Auto ansehen: --auto=x,z
	# 1. Der Spieler steht auf dem Bahnsteig, der Verfolger unten im Gleis
	var tried := 0
	var reached := 0
	for t in tram.rails.size():
		var rail = tram.rails[t]
		for h in rail.stops.size():
			if tried >= 8 or quick != "":
				break
			var halt: Dictionary = rail.stops[h]
			var s: float = (float(halt["a"]) + float(halt["b"])) * 0.5
			var p: Vector3 = rail.pos_at(s)
			var fwd: Vector3 = rail.dir_at(s)
			var to := Vector3(-fwd.z, 0, fwd.x) * float(halt["side"])
			tried += 1
			tram.clear_trains()
			var before: int = people.stats["climbs"]
			await _place(p + to * 2.6 + Vector3(0, 0.75, 0))
			await _spawn(main, p - to * 0.4 + Vector3(0, 0.1, 0), 400 + tried)
			var near := 99.0
			for f in 300:
				await physics_frame
				if f % 30 == 0:
					ped.go_to(NavPoints.closest_any(map, pl.global_position), Balance.COP_CHASE_SPEED)
				near = minf(near, ped.global_position.distance_to(pl.global_position))
				if near < 1.3:
					break
			var up: bool = near < 1.6
			if up:
				reached += 1
			print("    Bahnsteig %d/%d: %s, %.1f m, geklettert %d" % [t, h, "erreicht" if up else "nicht erreicht", near, people.stats["climbs"] - before])
			ped.queue_free()
			await physics_frame
	ok(reached == tried and people.stats["climbs"] >= tried - 1, "auf den Bahnsteig: %d von %d erreicht, %d geklettert" % [reached, tried, people.stats["climbs"]])
	# 2. geparktes Auto zwischen Spieler und Verfolger
	var cars: Array = []
	for b: Node in _all(main):
		if b is StaticBody3D and b.has_meta("parked_car"):
			if quick != "" and Vector2(b.global_position.x - float(quick.split(",")[0]), b.global_position.z - float(quick.split(",")[1])).length() > 0.5:
				continue
			cars.append(b)
	var did := 0
	var stuck := 0
	var climbed := 0
	for i in cars.size():
		if did >= 12:
			break
		var car := cars[(i * 7) % cars.size()] as Node3D
		var model := CarProfile.model_of(car)
		var tall := 0.0
		for y: float in (CarProfile.of(model)["top"] if model != "" else []):
			tall = maxf(tall, y)
		if tall > 1.5 or tall <= 0.0:
			continue                                   # Transporter sind für Verfolger zu hoch
		var side := car.global_basis.x.normalized()
		var a := car.global_position + side * 2.4
		var b := car.global_position - side * 2.4
		if NavPoints.closest_any(map, a).distance_to(a) > 0.4 or NavPoints.closest_any(map, b).distance_to(b) > 0.4:
			continue
		did += 1
		var before: int = people.stats["climbs"]
		await _place(NavPoints.closest_any(map, a) + Vector3(0, 0.1, 0))
		await _spawn(main, NavPoints.closest_any(map, b) + Vector3(0, 0.05, 0), 500 + did)
		var near := 99.0
		for f in 420:
			await physics_frame
			if f % 30 == 0:
				ped.go_to(NavPoints.closest_any(map, pl.global_position), Balance.COP_CHASE_SPEED)
			if quick != "" and f % 15 == 0:
				print("      %.2f s %s Zustand %d Ziel %s klettert %s Spieler %s, %s" % [f / 60.0, str(ped.global_position.snappedf(0.1)), ped.state, str(ped.order_target.snappedf(0.1)), str(people._by.get(ped.get_instance_id(), {}).get("phase", "-")), str(pl.global_position.snappedf(0.1)), people.last_why])
			near = minf(near, Vector2(ped.global_position.x - pl.global_position.x, ped.global_position.z - pl.global_position.z).length())
			if near < 1.3 and ped.climber == null:
				break
		climbed += people.stats["climbs"] - before
		if near > 1.6 or not ClimbProbe.fits(space, ped.global_position, [ped.get_rid(), pl.get_rid()], 0.26, 1.7):
			stuck += 1
			print("    Auto %s: %.1f m, Verfolger bei %s" % [str(car.global_position.snappedf(0.1)), near, str(ped.global_position.snappedf(0.1))])
		ped.queue_free()
		await physics_frame
	ok(did >= 6 and stuck == 0, "am geparkten Auto vorbei oder darüber: %d Versuche, %d geklettert, %d hängen" % [did, climbed, stuck])
	if quick != "":
		return
	# 3. Kosten: vierzig Leute auf der Flucht
	var crowd: Array = []
	var base := NavPoints.closest(map, pl.global_position)
	for i in 40:
		var o = (load("res://scripts/pedestrian.gd") as GDScript).new()
		o.setup(700 + i)
		var a := i * 2.4
		o.position = NavPoints.closest(map, base + Vector3(cos(a), 0, sin(a)) * (3.0 + i * 0.5)) + Vector3(0, 0.05, 0)
		main.add_child(o)
		crowd.append(o)
	for i in 20:
		await physics_frame
	for o in crowd:
		o.panic(base)
	var spent := 0
	var worst := 0
	var before_c: int = people.stats["climbs"]
	people.set_physics_process(false)
	for f in 600:
		await physics_frame
		var t0 := Time.get_ticks_usec()
		people._physics_process(1.0 / 60.0)
		var us := Time.get_ticks_usec() - t0
		spent += us
		worst = maxi(worst, us)
	people.set_physics_process(true)
	print("    Suche: im Mittel %.3f ms, höchstens %.2f ms je Schritt; %d geklettert" % [spent / 600000.0, worst / 1000.0, people.stats["climbs"] - before_c])
	ok(spent / 600000.0 < 0.5, "Suche kostet im Mittel unter 0,5 ms")
	var bad := 0
	for f in 120:
		await physics_frame
	for o in crowd:
		if o.climber == null and o.on_feet() and (o.global_position.y < -1.0 or not ClimbProbe.fits(space, o.global_position, [o.get_rid(), pl.get_rid()], 0.2, 1.6)):
			bad += 1
			print("    steckt: %s" % str(o.global_position.snappedf(0.1)))
	ok(bad <= 1, "nach der Flucht steckt niemand fest (%d)" % bad)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(gs.save_path))


func _place(at: Vector3) -> void:
	pl.global_position = at
	pl.velocity = Vector3.ZERO
	for i in 6:
		await physics_frame


func _spawn(main: Node, at: Vector3, seed_value: int) -> void:
	ped = (load("res://scripts/pedestrian.gd") as GDScript).new()
	ped.setup(seed_value, {}, "officer")
	ped.position = at
	main.add_child(ped)
	ped.set_meta("keep_live", true)
	for i in 6:
		await physics_frame


func _all(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		out.append(c)
		out.append_array(_all(c))
	return out

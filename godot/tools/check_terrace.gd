extends SceneTree
## Terrassen der Lokale im Zusammenspiel (Auftrag 56): ein wirklich sitzender Gast sperrt Stuhl und Tisch, danach sind sie frei;
## mit dem Auto durch Stühle und Tische.
##   godot --headless --path godot --script tools/check_terrace.gd

var main: Node
var GS: Node
var EV: Node
var pl
var act
var carry
var props
var fronts
var people
var checks := 0
var failures := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	failures += int(not cond)
	print("  OK     " if cond else "  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_terrace_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "crime,shops,actions,life", "nocustomers": "1", "nopatrol": "1", "hour": "14", "new": "1"}
	root.add_child(main)
	for i in 900:
		await physics_frame
		if main.game_ready:
			break
	pl = main.player
	act = main.systems.get("actions")
	carry = act.throwing.carry
	props = main.physprops
	fronts = props.fronts
	people = main.systems.get("life").parts.get("people")
	GS.invulnerable = true
	await frames(20)
	await _guest()
	await _drive()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _entry(table: int, seat: int) -> Dictionary:
	for e in props.front_entries:
		if e["front"]["table"] == table and e["front"]["seat"] == seat:
			return e
	return {}


func _stand(at: Vector3, look: Vector3) -> void:
	carry.drop_all()
	pl.global_position = at + Vector3(0, 0.1, 0)
	pl.velocity = Vector3.ZERO
	await frames(10)
	var v: Vector3 = look - pl.camera.global_position
	pl.rotation.y = atan2(-v.x, -v.z)
	pl.pitch = atan2(v.y, Vector2(v.x, v.z).length())
	pl.head.rotation.x = pl.pitch


func _guest() -> void:
	print("Ein Gast sitzt da")
	ok(fronts.guests.size() == fronts.tables.size(), "Sitze der Gäste sind mit den Tischen verbunden (%d)" % fronts.guests.size())
	people.clear_all()
	people.spawn_now("cafe", pl.global_position)
	var guest = null
	for e in people.entries:
		if e.kind == "cafe":
			guest = e
			break
	if guest == null:
		ok(false, "Gast kommt")
		return
	var ti := -1
	var ci := -1
	for i in fronts.guests.size():
		for k in fronts.guests[i].size():
			if is_same(fronts.guests[i][k], guest.seat):
				ti = i
				ci = k
	ok(ti >= 0, "sein Sitz gehört zu Tisch %d, Stuhl %d" % [ti, ci])
	# nur dieser eine Gast, die Planung ruht
	people.set_process(false)
	for e in people.entries.duplicate():
		if e != guest:
			people._drop(e, false)
			people.entries.erase(e)
	var chair := _entry(ti, ci)
	var table := _entry(ti, -1)
	var cp: Vector3 = chair["xf"].origin
	var tp: Vector3 = table["xf"].origin
	var side := (cp - tp).normalized()
	await _stand(cp + side * 9.0, cp)
	for i in 1500:
		await frames(1)
		if int(guest.ped.state) == 10 and fronts.piece_ready(chair["front"]):
			break
	await frames(60)
	ok(int(guest.ped.state) == 10 and Vector2(guest.ped.global_position.x - cp.x, guest.ped.global_position.z - cp.z).length() < 0.6, "er sitzt auf dem Stuhl (Zustand %d, %.2f m)" % [int(guest.ped.state), Vector2(guest.ped.global_position.x - cp.x, guest.ped.global_position.z - cp.z).length()])
	var took := false
	for a in [0.0, 0.8, -0.8, 1.5]:
		var dir: Vector3 = side.rotated(Vector3.UP, a)
		await _stand(cp + dir * 1.1, cp + Vector3(0, 0.5, 0))
		await frames(30)
		took = took or chair["body"] != null or table["body"] != null
		for k in 3:
			act.throwing.on_interact()
			took = took or (carry.body != null and carry.body != _entry(ti, 1 - ci)["body"])
			await frames(20)
			carry.drop_all()
	ok(not took and int(guest.ped.state) == 10, "besetzt: E bekommt weder Stuhl noch Tisch, der Gast bleibt sitzen")
	# Er geht: Jetzt ist der Stuhl greifbar
	people._send_away(guest)
	guest.ped.go_to(cp + side * 20.0)
	for i in 600:
		await frames(1)
		if guest.ped.global_position.distance_to(cp) > 5.0:
			break
	await _stand(cp + side * 1.1, cp + Vector3(0, 0.5, 0))
	await frames(40)
	ok(chair["body"] != null and act.throwing.on_interact() and carry.body == chair["body"], "er ist weg: Stuhl lässt sich nehmen")
	carry.drop_all()
	people.set_process(true)
	people.clear_all()


## Steht alles noch am Platz? (Die vorige Fahrt räumt auch Nachbartische ab.)
func _untouched(ti: int) -> bool:
	for c in [-1, 0, 1]:
		var e := _entry(ti, c)
		var at: Vector3 = e["body"].global_position if e["body"] != null else e["xf"].origin
		if at.distance_to(e["front"]["xf"].origin) > 0.05:
			return false
	return true


## Freie Fahrt am Tisch entlang? Kein festes Hindernis außer den Tischen selbst (Schirme zählen als Hindernis).
func _clear_run(ti: int, from: Vector3, dir: Vector3, length: float) -> bool:
	var own := []
	for p in fronts.pieces:
		if p["table"] == ti and int(p["solid"]) >= 0:
			own.append(p)
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 1.2, 1.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1 | 4
	for i in int(length):
		q.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), from + dir * float(i) + Vector3(0, 0.95, 0))
		for hit in main.get_world_3d().direct_space_state.intersect_shape(q, 8):
			var tables_only := false
			var node: Node3D = own[0]["cell"]["node"]
			if node != null and node.get_child_count() > 0 and hit["collider"] == node.get_child(0):
				for p in fronts.pieces:
					tables_only = tables_only or (is_same(p["cell"], own[0]["cell"]) and int(p["solid"]) == int(hit["shape"]))
			if not tables_only:
				return false
	return true


func _drive() -> void:
	print("Mit dem Auto durch die Terrasse")
	var done := 0
	for ti in fronts.tables.size():
		var t: Array = fronts.tables[ti]
		var tp := Vector3(float(t[0]), 0.14, float(t[1]))
		var cp := Vector3(float(t[2][0][0]), 0.14, float(t[2][0][1]))
		for s: float in [1.0, -1.0]:
			var dir := (tp - cp).normalized() * s
			var from := tp - dir * 13.0
			pl.set_physics_process(false)
			pl.global_position = from + Vector3(0, 30, 0)
			await frames(2)
			for i in 200:
				if fronts.piece_ready(_entry(ti, -1)["front"]):
					break
				await frames(1)
			await frames(40)                             # parkende Autos und Kleinteile der Umgebung kommen erst nach
			if not _untouched(ti) or not _clear_run(ti, from - dir * 3.0, dir, 24.0):
				continue
			await _through(ti, tp, from, dir, [5.0, 10.0, 16.0][done])
			done += 1
			break
		if done == 3:
			break
	pl.set_physics_process(true)
	ok(done == 3, "drei Terrassen mit freier Bahn gefahren (%d)" % done)


func _through(ti: int, tp: Vector3, from: Vector3, dir: Vector3, speed: float) -> void:
	for p in get_nodes_in_group("pedestrians"):
		if p is Node3D and p.global_position.distance_to(tp) < 16.0:
			p.global_position += Vector3(0, 0, 60)
	await frames(30)
	var car = main.spawn_vehicle("kombi", Color(0.1, 0.25, 0.5), Transform3D(Basis.looking_at(dir, Vector3.UP), from + Vector3(0, 0.1, 0)))
	await frames(60)
	main.enter_vehicle(car)
	await frames(5)
	# Tempo nur einmal setzen, danach fährt er mit Gas: Wer `linear_velocity` in jedem Schritt überschreibt, löscht die Federkraft der Räder
	car.place(car.global_transform, dir * speed)
	var before := speed
	var after := speed
	var hop := 0.0
	var y0: float = car.global_position.y
	var low := 0.0
	var high := 0.0
	var fast := 0.0
	var hit := false
	var bumped := {}
	var ms := 0.0
	for i in int(20.0 / speed * 60.0):
		await frames(1)
		var along: float = (car.global_position - tp).dot(dir)
		car.test_input = Vector2(1.0 if car.linear_velocity.dot(dir) < speed else 0.0, 0.0)
		if along < -2.6:
			before = car.linear_velocity.dot(dir)
		if along < 2.5:
			after = car.linear_velocity.dot(dir)
		low = minf(low, car.global_position.y - y0)
		for o in car.get_colliding_bodies():
			if o.name != "Boden":
				if not bumped.has(String(o.name)):
					bumped[String(o.name)] = "%s%s bei %.1f" % [o.name, " (%s)" % o.get("kind") if o is RigidBody3D and o.is_in_group("physprops") else "", along]
		hop = maxf(hop, absf(car.global_position.y - y0))
		ms = maxf(ms, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		for c in [-1, 0, 1]:
			var b = _entry(ti, c)["body"]
			if b != null:
				high = maxf(high, b.global_position.y - tp.y)
				fast = maxf(fast, b.linear_velocity.length())
				hit = hit or b.linear_velocity.length() > 0.5
	var moved := []
	for c in [-1, 0, 1]:
		var e := _entry(ti, c)
		var at: Vector3 = e["body"].global_position if e["body"] != null else e["xf"].origin
		moved.append(snappedf(at.distance_to(e["front"]["xf"].origin), 0.01))
	print("    Tisch %d, %.0f m/s: danach %.1f m/s, verschoben %s m, bis %.1f m hoch, höchstens %.1f m/s, Wagen hüpft %.2f m, sinkt %.2f m, Schaden %s, Physik höchstens %.1f ms, berührt %s" % [ti, before, after, moved, high, fast, hop, low, car.get("damage"), ms, bumped.values()])
	ok(hit and float(moved[0]) > 0.5, "%.0f m/s: Tisch und Stühle fliegen weg" % speed)
	ok(after > before * 0.6, "%.0f m/s: der Wagen fährt durch, statt wie gegen eine Wand zu stehen (%.1f nach %.1f m/s)" % [speed, after, before])
	ok(high < 4.0 and fast < speed * 2.5 + 3.0 and hop < 0.6, "%.0f m/s: nichts wird weggeschossen, der Wagen bleibt am Boden" % speed)
	main.exit_vehicle()
	await frames(5)
	car.queue_free()
	pl.set_physics_process(false)

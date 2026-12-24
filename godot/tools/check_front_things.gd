extends SceneTree
## Was vor den Läden steht, gibt nach (Auftrag 66, docs/kontakt.md): Schirme, Ständer, Säcke und Kartons in der echten Stadt.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_front_things.gd -- [--nur=finden,auto,rad,fuss,knall,laden]
##   finden  jeder Schirm wird im Netz gefunden, ist genau ein Schirm, verschwindet und kommt wieder
##   auto    Wagen gegen Schirm und jeden Ständer: je Tempo die richtige Stufe, das Auto springt und dreht sich nicht
##   rad     der Spieler auf dem Zweirad gegen Leichtes und Schweres
##   fuss    Gehen lässt ihn wackeln, er stellt sich wieder auf; unter dem Dach ist Platz
##   knall   eine Explosion wirft ihn um, auch weit weg vom Spieler
##   laden   in Reichweite Körper, unberührt wieder Bild, umgefahren bleibt er liegen und steht nach langer Zeit wieder
## Ausgang 1 bei Fehlern.

const DECK := 70.0
var opts := {}
var checks := 0
var fails := 0
var main: Node
var things: Node
var shops: Node


func ok(good: bool, text: String) -> void:
	checks += 1
	if not good:
		fails += 1
	print("  %s %s" % ["OK    " if good else "FEHLER", text])


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var parts := String(opts.get("nur", "finden,auto,rad,fuss,knall,laden")).split(",")
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_front_things_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,riders,impact,finds,shops,obstacles", "nocustomers": "1", "nopatrol": "1", "new": "1", "hour": "12", "stern": "0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	main.day_night.running = false
	var traffic: Node = main.systems["traffic"]
	traffic.set_process(false)
	traffic.set_physics_process(false)
	for b in traffic.bodies.values():
		b.collision_layer = 0
	things = main.systems["obstacles"].fronts
	shops = things.shops
	var deck := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(60, 2, 2400)
	cs.shape = sh
	deck.add_child(cs)
	main.add_child(deck)
	deck.global_position = Vector3(0, DECK - 1.0, 0)
	shops.follow = false
	shops.load_all()
	await frames(5)
	for p: String in ["finden", "auto", "rad", "fuss", "knall", "laden"]:
		if p in parts:
			print(p)
			await call("_" + p)
			things.clear()
			main.systems["obstacles"].run_over.clear()
			await frames(3)
	print("\ncheck_front_things: %d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


# ====================================================================================================== Finden

func _finden() -> void:
	var bad: Array = []
	var open := 0
	for p: Dictionary in shops.parasols:
		var m: Dictionary = shops.parasol_meshes(p)
		if m.is_empty():
			bad.append("nicht gefunden")
			continue
		open += int(p["open"])
		var f: AABB = m["foot"].get_aabb()
		var s: AABB = m["mast"].get_aabb()
		var r: AABB = m["roof"].get_aabb()
		if f.size.distance_to(Vector3(0.62, 0.34, 0.62)) > 0.05 or absf(f.position.y) > 0.02:
			bad.append("Fuß %s" % f)
		if s.size.x > 0.08 or absf(s.end.y - (2.75 if p["open"] else 0.92)) > 0.03:
			bad.append("Mast %s" % s)
		if absf(r.end.y - (2.86 if p["open"] else 2.7)) > 0.03 or absf(r.size.x - 3.0) > 0.05 and p["open"] or r.size.x > 0.4 and not p["open"] or r.get_center().length() > 3.0:
			bad.append("Dach %s" % r)
		if p["open"] and (p["far_runs"] as Array).is_empty():
			bad.append("fern fehlt bei %s" % (p["xf"] as Transform3D).origin)
	ok(bad.is_empty() and shops.parasols.size() > 20, "%d Schirme einzeln im Netz gefunden, %d davon aufgespannt (%s)" % [shops.parasols.size(), open, str(bad.slice(0, 6))])
	# verschwinden und wiederkommen, ohne dass sonst etwas fehlt
	var wrong := 0
	for p: Dictionary in shops.parasols:
		var node: MeshInstance3D = p["cell"]["node"]
		var before := _near(node, p["xf"])
		shops.hide_parasol(p, true)
		var gone := _near(node, p["xf"])
		shops.hide_parasol(p, false)
		var back := _near(node, p["xf"])
		if DisplayServer.get_name() != "headless" and (gone >= before or back != before):
			wrong += 1
	ok(wrong == 0, "Ausblenden und Einblenden ändert nur den Schirm (%d falsch)" % wrong)
	# jeder Kasten einer Auslage hat eine Art
	var none := {}
	var stands := {}
	for it: Dictionary in shops.items:
		if it.get("goods") is Dictionary:
			for s: Array in it["goods"]["solid"]:
				var k: String = things.stand_kind(Vector3(s[3], s[4], s[5]))
				if k == "":
					none[str(s)] = true
				stands[k] = int(stands.get(k, 0)) + 1
	ok(none.is_empty(), "jede Auslage hat eine Art %s (ohne: %s)" % [stands, none.keys()])


func _near(node: MeshInstance3D, xf: Transform3D) -> int:
	var n := 0
	var at := node.global_transform.affine_inverse() * xf.origin
	for v: Vector3 in (node.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		n += int(Vector2(v.x - at.x, v.z - at.z).length() < 0.3)
	return n


# ====================================================================================================== Auto und Zweirad

func _parasol(open := true) -> Dictionary:
	for p: Dictionary in shops.parasols:
		if p["open"] == open and not p["hidden"]:
			return p
	return {}


func _on_deck(what: String) -> RigidBody3D:
	main.player.global_position = Vector3(4, DECK + 0.1, 4)      # wer weit weg ist, bekommt nur das Bild
	main.player.velocity = Vector3.ZERO
	var b: RigidBody3D
	if what.begins_with("schirm"):
		b = things.loosen_parasol(_parasol(what == "schirm"))
	else:
		b = _stand(what)
	if b == null:
		return null
	b.global_transform = Transform3D(Basis(Vector3.UP, 0.4), Vector3(0, DECK, 0))
	b.sleeping = false
	await frames(30)
	return b


## Ein Ständer dieser Art aus irgendeinem Laden der Stadt.
func _stand(what: String) -> RigidBody3D:
	var before: int = things.loose.size()
	if what in ["trashbags", "cartons"]:
		for n in get_nodes_in_group("movable"):
			if n.has_meta("cell_list") and n.get_meta("kind") == what and n.collision_layer != 0:
				things._loosen_sack(n)
				break
	else:
		for it: Dictionary in shops.items:
			if it.get("goods") is Dictionary and things.stand_kind(_v(it["goods"]["solid"][0])) == what:
				var part: MeshInstance3D = shops.part(it["key"], "goods")
				shops.add_child(part)
				things._loosen_goods(part.get_child(0), 0, what)
				break
	return things.loose[-1]["body"] if things.loose.size() > before else null


static func _v(s: Array) -> Vector3:
	return Vector3(s[3], s[4], s[5])


func _auto() -> void:
	if not opts.has("was"):
		await _behind_table()
	var P = load("res://scripts/obstacles/parasol.gd")
	var stages: Array = load("res://scripts/obstacles/obstacles_balance.gd").PARASOL_STAGES
	var kinds: Array = String(opts["was"]).split(",") if opts.has("was") else ["schirm", "schirm_zu", "board", "clothes", "socks", "papers", "flowers", "bargain", "fruit", "crates", "stack", "trashbags", "cartons"]
	for what: String in kinds:
		for kmh: float in ([8.0, 25.0, 45.0, 80.0, 130.0] if what.begins_with("schirm") else [10.0, 50.0]):
			var b: RigidBody3D = await _on_deck(what)
			if b == null:
				ok(false, what + ": in der Stadt nicht gefunden")
				break
			var bare := 0
			for mi in b.get_children():
				if mi is MeshInstance3D:
					for k in mi.mesh.get_surface_count():
						bare += int(mi.material_override == null and mi.mesh.surface_get_material(k) == null)
			ok(bare == 0, "%s hat sein Material" % what)
			var speed := kmh / 3.6
			var z := 5.0 + speed * 0.7
			var up0 := b.global_basis.y.y
			var car = main.spawn_vehicle("limousine", Color(0.2, 0.3, 0.6), Transform3D(Basis.IDENTITY, Vector3(0.2, DECK, z)))
			await physics_frame
			main.enter_vehicle(car)
			await frames(10)
			car.global_position = Vector3(0.2, car.global_position.y, z)
			car.linear_velocity = Vector3(0, 0, -speed)
			var y0: float = car.global_position.y
			var lift := 0.0
			var low := speed
			var shoved := false
			for i in int((z / speed + 1.6) * 60.0):
				car.test_input = Vector2(1.0 if car.forward_speed() < speed else 0.0, 0.0)
				await physics_frame
				lift = maxf(lift, absf(car.global_position.y - y0))
				low = minf(low, car.linear_velocity.length())
				if is_instance_valid(b) and not shoved and car.global_position.z > 2.9 and b.global_position.distance_to(Vector3(0, DECK, 0)) > 0.1:
					shoved = true
			var turn := absf(rad_to_deg(atan2(car.global_basis.z.x, car.global_basis.z.z)))
			var text := "%-9s %3.0f km/h" % [what, kmh]
			ok(up0 > 0.99 and not shoved, text + " steht vorher ruhig (%.3f) und wird erst vom Blech berührt" % up0)
			ok(lift < 0.16 and turn < 6.0 and low > speed * 0.6 and car.global_position.z < -1.0, text + " Auto: Höhe %.2f m, Drehung %.1f°, kleinstes Tempo %.0f %%, dahinter %.1f m" % [lift, turn, 100.0 * low / speed, -car.global_position.z])
			for i in 240:                                # erst messen, wenn es liegen bleibt
				if not is_instance_valid(b) or b.linear_velocity.length() < 0.1 and b.angular_velocity.length() < 0.2:
					break
				await physics_frame
			if is_instance_valid(b):
				var tip := rad_to_deg(acos(clampf(b.global_basis.y.y, -1, 1)))
				var under := b.global_position.y - DECK
				if what.begins_with("schirm"):
					var want: int = P.stage_of(speed)
					if not b.open:
						want = mini(want, 4)
					ok(b.stage == want and tip > 60.0 and (b.fold > 0.9 or not b.open or b.roof == null), text + " %s (erwartet %s), liegt bei %.0f° (Tempo %.1f m/s), Dach %s" % [stages[b.stage][0], stages[want][0], tip, b.linear_velocity.length(), "ab" if b.roof == null else "zu %.0f %%" % (b.fold * 100.0)])
				elif b.height > 0.6 and kmh > 40.0:
					ok(tip > 45.0 or b.has_meta("flat"), text + " umgefallen (%.0f°)" % tip)
				ok(under > -0.35, text + " nicht im Boden (%.2f m)" % under)
			_away(car)
			for x in get_nodes_in_group("physprops"):
				if x.global_position.y > DECK - 10.0:
					x.queue_free()
			things.clear()
			main.systems["obstacles"].run_over.clear()
			await frames(3)


## Der Wagen trifft den Tisch davor, der Tisch den Schirm: Der darf nicht aufrecht vor ihm herrutschen.
func _behind_table() -> void:
	for kmh: float in [20.0, 45.0]:
		var b: RigidBody3D = await _on_deck("schirm")
		var t: RigidBody3D = main.physprops.make_body("table", Transform3D(Basis.IDENTITY, Vector3(0, DECK + 0.02, 0.85)))
		var speed := kmh / 3.6
		var car = main.spawn_vehicle("limousine", Color(0.2, 0.3, 0.6), Transform3D(Basis.IDENTITY, Vector3(0.0, DECK, 9.0)))
		await physics_frame
		main.enter_vehicle(car)
		await frames(10)
		car.linear_velocity = Vector3(0, 0, -speed)
		var upright := 0                               # so viele Schritte rutscht er aufrecht
		for i in int((9.0 / speed + 1.5) * 60.0):
			car.test_input = Vector2(1.0 if car.forward_speed() < speed else 0.0, 0.0)
			await physics_frame
			if is_instance_valid(b) and b.global_basis.y.y > 0.9:
				upright += int(Vector2(b.global_position.x, b.global_position.z).length() > 0.05)
		ok(upright < 24 and (not is_instance_valid(b) or b.stage > 0), "Tisch zwischen Wagen und Schirm, %.0f km/h: kippt nach %.2f s" % [kmh, upright / 60.0])
		_away(car)
		if is_instance_valid(t):
			t.queue_free()
		if is_instance_valid(b):
			b.queue_free()
		things.clear()
		main.systems["obstacles"].run_over.clear()
		await frames(3)


func _away(car: Node) -> void:
	if main.current_vehicle != null:
		main.exit_vehicle()
	main.vehicles.remove_child(car)
	car.queue_free()


func _rad() -> void:
	var riding: Node = main.riding
	for row: Array in [["schirm", 6.5, true], ["schirm", 2.5, false], ["board", 6.5, false], ["cartons", 6.5, false]]:
		var b: RigidBody3D = await _on_deck(row[0])
		var w = riding._make_wheeler("bike", Transform3D(Basis.IDENTITY, Vector3(0.0, DECK, 6.0)))
		main.player.global_position = w.global_position + Vector3(0.6, 0.3, 0)
		await frames(3)
		riding.mount(w)
		await frames(2)
		var fell := false
		w.speed = row[1]
		var fast := 0.0
		for i in 150:
			if riding.mounted != w:
				fell = true
				break
			if b.has_meta("hit_at"):
				fast = maxf(fast, w.speed)
			else:
				w.speed = row[1]
			await physics_frame
		await frames(60)
		var moved := b.has_meta("hit_at")
		ok(moved, "%s mit dem Rad bei %.0f km/h getroffen" % [row[0], row[1] * 3.6])
		ok(fell == row[2], "  … der Fahrer %s" % ("stürzt" if fell else "fährt weiter (%.1f m/s)" % fast))
		if row[1] > 4.0:
			ok(rad_to_deg(acos(clampf(b.global_basis.y.y, -1, 1))) > 45.0 or b.global_position.distance_to(Vector3(0, DECK, 0)) > 0.4, "  … und es liegt oder ist weggestoßen")
		if riding.mounted != null:
			riding.dismount(0.0)
		if is_instance_valid(w) and w in riding.wheelers:        # nach dem Sturz gehört es dem liegenden Rad
			riding.release(w)
		for f in get_nodes_in_group("fallen_bikes"):
			if f.global_position.y > DECK - 10.0:
				f.queue_free()
		b.queue_free()
		things.clear()
		await frames(5)


# ====================================================================================================== Zu Fuß, Explosion, Laden

func _fuss() -> void:
	for row: Array in [["gehen", 1.6], ["laufen", 4.2]]:
		var b: RigidBody3D = await _on_deck("schirm")
		var sway := 1.0
		for i in 3:                              # dreimal angerempelt, wie `Player._push_props` es tut
			load("res://scripts/phys_props.gd").push(b, Vector3(0, DECK + 0.1, 0.05), Vector3(0, 0, 1), Vector3(0, 0, -float(row[1])))
			for k in 20:
				await physics_frame
				sway = minf(sway, (b.global_basis * b.roof.basis).y.y)
		await frames(180)
		ok(b.global_basis.y.y > 0.995 and b.stage == 0, "%s: wackelt (%.1f°) und steht danach wieder (%.1f°)" % [row[0], rad_to_deg(acos(sway)), rad_to_deg(acos(minf(b.global_basis.y.y, 1.0)))])
		ok(sway < cos(deg_to_rad(1.2)) and sway > cos(deg_to_rad(12.0)), "%s: man sieht es (%.1f°)" % [row[0], rad_to_deg(acos(sway))])
		b.queue_free()
		things.clear()
	var b2: RigidBody3D = await _on_deck("schirm")
	var q := PhysicsShapeQueryParameters3D.new()
	var man := CapsuleShape3D.new()
	man.radius = 0.3
	man.height = 1.8
	q.shape = man
	q.collision_mask = 32
	var free := 0
	for k in 12:
		q.transform = Transform3D(Basis.IDENTITY, Vector3(0, DECK + 1.0, 0) + Vector3(1.0, 0, 0).rotated(Vector3.UP, TAU * k / 12.0))
		free += int(root.world_3d.direct_space_state.intersect_shape(q, 1).is_empty())
	ok(free == 12, "unter dem Dach ist Platz: %d von 12 Stellen frei" % free)
	b2.queue_free()


func _knall() -> void:
	var p: Dictionary = _parasol()
	var at: Vector3 = (p["xf"] as Transform3D).origin
	main.player.global_position = at + Vector3(0, 0.3, 34.0)
	await frames(20)
	ok(not p["hidden"], "aus 34 m ist der Schirm nur Bild")
	var src := Node3D.new()                 # wie ein explodierendes Auto, 2 m vor der Karosserie
	main.world.add_child(src)
	src.global_position = at + Vector3(3.0, 0.3, 0.6)
	load("res://scripts/carfire/blast.gd").run(src, src.global_position, AABB(Vector3(-1, -0.5, -2), Vector3(2, 1.4, 4)))
	await frames(90)
	var b: Variant = null
	for e: Dictionary in things.loose:
		if e["kind"] == "parasol" and (e["home"] as Transform3D).origin.distance_to(at) < 0.1:
			b = e["body"]
	ok(p["hidden"] and b != null, "die Explosion macht ihn zum Körper")
	if b != null:
		ok(b.stage >= 2 and b.global_basis.y.y < 0.6, "… und wirft ihn um (Stufe %d, %.0f°)" % [b.stage, rad_to_deg(acos(clampf(b.global_basis.y.y, -1, 1)))])


func _laden() -> void:
	var stuck: Array = []
	var fell: Array = []
	var worst := 0.0
	for p: Dictionary in shops.parasols:
		var at: Vector3 = (p["xf"] as Transform3D).origin
		main.player.global_position = at + Vector3(0.9, 0.3, 0.9)
		main.player.velocity = Vector3.ZERO
		var t0 := Time.get_ticks_usec()
		things.wake(at, 2.8, false, false)
		worst = maxf(worst, (Time.get_ticks_usec() - t0) / 1000.0)
		await frames(40)
		var b: Variant = null
		for e: Dictionary in things.loose:
			if e["kind"] == "parasol" and (e["home"] as Transform3D).origin.distance_to(at) < 0.05:
				b = e["body"]
		if b == null:
			stuck.append(at)
		else:
			b.sleeping = false
			await frames(60)
			if b.global_basis.y.y < 0.995 or b.global_position.distance_to(at) > 0.06:
				fell.append("%s %.1f° %.2f m" % [at, rad_to_deg(acos(b.global_basis.y.y)), b.global_position.distance_to(at)])
		main.player.global_position = Vector3(0, 0.3, 60)
	ok(stuck.is_empty(), "alle %d Schirme werden in Reichweite Körper (nicht: %s)" % [shops.parasols.size(), str(stuck)])
	ok(fell.is_empty(), "keiner rührt sich, wenn er aufwacht (%s)" % str(fell))
	print("  aufwecken kostet höchstens %.1f ms" % worst)
	var t1 := Time.get_ticks_usec()
	for i in 100:
		things.wake(Vector3(0, 0.2, 60), 2.8, false, false)
	print("  ein Takt ohne etwas in Reichweite: %.3f ms" % ((Time.get_ticks_usec() - t1) / 100000.0))
	await frames(60)
	main.player.global_position = Vector3(400, 0.3, 400)
	await frames(60)
	ok(things.loose.is_empty() and shops.parasols.all(func(q: Dictionary) -> bool: return not q["hidden"]), "weit weg: unberührte sind wieder Bild (%d noch Körper)" % things.loose.size())
	# umgefahren: bleibt liegen, verschwindet in der Ferne, steht nach langer Zeit wieder
	var p1: Dictionary = _parasol()
	var at1: Vector3 = (p1["xf"] as Transform3D).origin
	main.player.global_position = at1 + Vector3(1.5, 0.3, 1.5)
	var b1: Object = things.loosen_parasol(p1)
	await frames(2)
	b1.struck(Vector3(6, 0, 0), 6.0, at1)
	b1.set_meta("hit_at", 0)
	await frames(200)
	ok(is_instance_valid(b1) and b1.stage == 2 and p1["hidden"], "umgefahren bleibt er liegen")
	main.player.global_position = at1 + Vector3(30, 0.3, 0)
	await frames(20)
	ok(is_instance_valid(b1), "aus 30 m liegt er noch da")
	main.player.global_position = at1 + Vector3(80, 0.3, 0)
	await frames(20)
	ok(not is_instance_valid(b1) and p1["hidden"], "aus 80 m ist er weg, der Platz bleibt leer")
	main.player.global_position = at1 + Vector3(200, 0.3, 0)
	await frames(20)
	ok(not p1["hidden"], "nach langem Weg steht er wieder")
	# mehrere Ständer vor einem Laden: nur der getroffene fehlt
	var two := {}
	for it: Dictionary in shops.items:
		if it.get("goods") is Dictionary and (it["goods"]["solid"] as Array).size() > 1:
			two = it
			break
	if not two.is_empty():
		var part: MeshInstance3D = shops.part(two["key"], "goods")
		shops.add_child(part)
		var whole := _count(part.mesh)
		var st: StaticBody3D = part.get_child(0)
		things._loosen_goods(st, 0, things.stand_kind(((st.get_child(0) as CollisionShape3D).shape as BoxShape3D).size))
		var e: Dictionary = things.loose[-1]
		var own := _count((e["body"].get_child(1) as MeshInstance3D).mesh)
		var rest := _count(part.mesh)
		ok(own > 50 and rest > 50 and absi(own + rest - whole) < 8, "Auslage geteilt: %d + %d von %d Ecken" % [own, rest, whole])
		(e["restore"] as Callable).call()
		ok(_count(part.mesh) == whole, "… und wieder ganz")
		e["body"].queue_free()
		things.loose.clear()
		part.queue_free()


## Ecken, die nicht in den Ursprung zusammengefallen sind.
func _count(m: Mesh) -> int:
	var v: PackedVector3Array = (m as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var zero := (m as ArrayMesh).get_aabb().position
	var n := 0
	for q in v:
		n += int(q.distance_to(zero) > 0.002)
	return n

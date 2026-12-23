extends SceneTree
## Hochheben, Tragen, Werfen und die Nahkampfwaffen von der Straße (Auftrag 56, Strang haende): Masseklassen, Griff, Wand, Wurfweite,
## Schaden an Figuren und Autos, Deckung, Einsteigen, Tod, Speichern, Abnutzung, Schlagring, Flasche, Fundstücke, Auswahlrad.
##   godot --headless --path godot --script tools/check_carry.gd
##   ... mit Bild (xvfb, vulkan): `-- --bilder=<Ordner>` schreibt carry_<name>.png

var main: Node
var GS: Node
var EV: Node
var act: Node
var pl
var th
var carry
var props: Node
var PedClass
var home := Vector3.ZERO
var failures := 0
var checks := 0
var out := ""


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


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--bilder="):
			out = String(a).substr(9)
	PedClass = load("res://scripts/pedestrian.gd")
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_carry_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "crime,shops,cheats,actions", "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	pl = main.player
	act = main.systems.get("actions")
	th = act.throwing
	carry = th.carry
	props = main.physprops
	await frames(20)
	GS.invulnerable = true
	home = pl.global_position
	if out != "":
		await _pictures()
	else:
		await _run()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _reset(at := Vector3.INF, yaw := 0.0) -> void:
	carry.drop_all()
	th.carried.clear()
	th.stop_charge()
	th._refresh_held()
	pl.global_position = (home if at == Vector3.INF else at) + Vector3(0, 0.1, 0)
	pl.velocity = Vector3.ZERO
	pl.rotation.y = yaw
	pl.pitch = -0.45
	pl.head.rotation.x = pl.pitch
	carry.try_cd = 0.0
	th.cooldown = 0.0
	act.melee.stamina = 100.0
	await frames(12)


func _put(kind: String, dist := 1.0):
	var f: Vector3 = -pl.global_transform.basis.z
	var b = props.make_body(kind, Transform3D(Basis(Vector3.UP, pl.rotation.y), pl.global_position + f * dist + Vector3(0, 0.04, 0)))
	await frames(10)
	return b


## Abstand der Hand-Griffpunkte zum Ding (größter der Hände), m
func _grip_gap() -> float:
	var worst := 0.0
	for i in 2:
		if i == 0 and not carry.two:
			continue
		var key: String = pl.hands._carry_grip_key(i)
		var g: Dictionary = pl.hands.grip_data(key)
		var arm: Node3D = pl.hands.arms[i]
		var want: Vector3 = pl.hands.carry_node.global_transform * (g["at"] as Vector3)
		var b := arm.global_transform.basis.orthonormalized()
		var got: Vector3 = arm.global_position + b * ((g["palm"] as Vector3) * 1.0)
		worst = maxf(worst, want.distance_to(got))
	return worst


func _run() -> void:
	print("Masseklassen")
	var B = load("res://scripts/actions/carry_balance.gd")
	ok(B.class_of(0.4) == "light" and B.class_of(4.5) == "medium" and B.class_of(18.0) == "heavy" and B.class_of(55.0) == "too_heavy", "leicht, mittel, schwer, zu schwer")
	ok(B.lift_time(14.0) > B.lift_time(3.0) * 1.8 and B.speed_factor(14.0) < B.speed_factor(3.0) and B.look_factor(14.0) < B.look_factor(3.0), "Gewicht spürbar: Hebezeit %.2f/%.2f s, Tempo %.2f/%.2f, Umsehen %.2f/%.2f" % [B.lift_time(3.0), B.lift_time(14.0), B.speed_factor(3.0), B.speed_factor(14.0), B.look_factor(3.0), B.look_factor(14.0)])

	print("Heben und Tragen")
	var reach := {}
	for kind in ["cone", "chair", "crate", "table", "aframe", "veh_bike", "fruitcrate"]:
		await _reset()
		var b = await _put(kind)
		ok(carry.nearest() == b, "%s: wird vor dem Spieler gefunden (Hinweis „%s“)" % [kind, th.hint()])
		ok(carry.pick_up(b), "%s: Hochheben beginnt" % kind)
		await frames(int(carry.step_len * 60.0) + 40)
		var eye: Vector3 = pl.camera.global_position
		var c: Vector3 = carry._center(b) if is_instance_valid(b) else Vector3.INF
		ok(carry.step == 2 and c.distance_to(eye) < 1.35 and c.y > pl.global_position.y + 0.5, "%s: hängt vor dem Körper (%.2f m vom Auge, %.2f m hoch)" % [kind, c.distance_to(eye), c.y - pl.global_position.y])
		ok(_grip_gap() < 0.03, "%s: beide Hände am Ding (Lücke %.1f cm)" % [kind, _grip_gap() * 100.0])
		ok(not pl.load_sprint and pl.load_speed < 1.0 and pl.load_look < 1.0, "%s: kein Rennen, Tempo %.2f, Umsehen %.2f" % [kind, pl.load_speed, pl.load_look])
		# drehen: das Ding schwingt nach und kommt wieder an
		pl.rotation.y += 0.8
		await frames(1)
		var lag: float = carry._target().origin.distance_to(b.global_position)
		await frames(45)
		ok(lag > 0.1 and carry._target().origin.distance_to(b.global_position) < 0.06, "%s: schwingt nach (%.2f m) und beruhigt sich (%.3f m)" % [kind, lag, carry._target().origin.distance_to(b.global_position)])
		# Wurf geradeaus
		pl.pitch = 0.0
		pl.head.rotation.x = 0.0
		await frames(20)
		var from: Vector3 = pl.global_position
		var m: float = b.mass
		th.cooldown = 0.0
		act.test_captured = true
		act.test_attack = true
		ok(th.begin_charge(), "%s: Ausholen" % kind)
		await frames(1)
		var saw := false
		for i in int(B.charge_time(m) * 60.0) + 4:
			saw = saw or th.arc.visible and th.arc.multimesh.visible_instance_count > 2
			await frames(1)
		ok(saw, "%s: Flugbahn angedeutet" % kind)
		act.test_attack = false
		var n0: int = th.thrown_total
		while th.thrown_total == n0 and th.charging:
			await frames(1)
		act.test_captured = false
		var rb = carry.last_thrown
		ok(rb == b and carry.body == null and b.visible and b.collision_layer == 32 and not b.has_meta("carried"), "%s: fliegt als normaler Körper" % kind)
		ok(not th.arc.visible and pl.load_speed == 1.0 and pl.load_sprint, "%s: danach frei" % kind)
		var spd: float = b.linear_velocity.length()
		var far := 0.0
		for i in 80:
			await frames(1)
			far = maxf(far, act.flat_dist(b.global_position, from))
		reach[kind] = [m, far, spd]
		b.queue_free()
	print("  Wurf (kg, m, m/s): ", reach)
	ok(reach["cone"][1] > reach["chair"][1] * 0.9 and reach["chair"][2] > reach["crate"][2] and reach["cone"][2] > reach["table"][2], "je schwerer, desto kürzer")

	print("Schwer und zu schwer")
	await _reset()
	var bin = await _put("bin240", 1.05)
	ok(carry.pick_up(bin) and carry.weight_class == "heavy", "Tonne: schleppen")
	await frames(90)
	ok(_grip_gap() < 0.04, "Tonne: Hände am Griff (Lücke %.1f cm)" % (_grip_gap() * 100.0))
	var at0: Vector3 = bin.global_position
	Input.action_press("move_back")
	await frames(90)
	Input.action_release("move_back")
	var went: float = act.flat_dist(at0, bin.global_position)
	ok(went > 0.8 and went < 3.4 and carry.body == bin, "Tonne: kommt langsam mit (%.2f m in 1,5 s), Ausdauer %.0f" % [went, act.melee.stamina])
	ok(act.melee.stamina < 96.0, "Schleppen kostet Kraft")
	var rb2 = carry.throw_now(1.0)
	await frames(100)
	ok(rb2 == bin and bin.global_transform.basis.y.y < 0.5 and act.flat_dist(bin.global_position, pl.global_position) < 3.5, "Tonne: umgestoßen, nicht geworfen (Neigung %.2f, %.2f m weit)" % [bin.global_transform.basis.y.y, act.flat_dist(bin.global_position, pl.global_position)])
	bin.queue_free()
	await _reset()
	var pot = await _put("planter", 1.2)
	var p0: Vector3 = pot.global_position
	EV.clear_history()
	ok(carry.pick_up(pot) and carry.step == 4, "Pflanzkübel: Versuch")
	await frames(60)
	ok(EV.count("carry_failed") == 1 and carry.body == null and pot.visible and pot.global_position.distance_to(p0) < 0.05 and pl.load_speed == 1.0, "Pflanzkübel: zu schwer, bleibt stehen, Rückmeldung")
	ok(pl.hands.carry_key == "" and act.melee.stamina < 100.0, "Hände wieder frei, Kraft gekostet")
	pot.queue_free()

	print("Wand")
	await _reset()
	var crate = await _put("crate")
	carry.pick_up(crate)
	await frames(80)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(6, 4, 0.2)
	cs.shape = bs
	wall.add_child(cs)
	main.add_child(wall)
	var fwd: Vector3 = -pl.global_transform.basis.z
	wall.global_transform = Transform3D(pl.global_transform.basis, pl.global_position + fwd * 2.2 + Vector3(0, 1.5, 0))
	await frames(5)
	Input.action_press("move_forward")
	var deepest := -1.0
	for i in 90:
		await frames(1)
		if carry.body != null:
			var c2: Vector3 = crate.global_transform * Vector3(0, 0.15, 0)
			var front := (c2 - wall.global_position).dot(fwd) + 0.1 + 0.15
			deepest = maxf(deepest, front)
	Input.action_release("move_forward")
	ok(deepest < 0.04, "Kasten dringt nicht in die Wand (%.1f cm)" % (deepest * 100.0))
	ok(carry.body == crate, "Kasten bleibt in den Händen")
	ok(act.flat_dist(pl.global_position, wall.global_position) > 0.5, "Spieler bleibt vor der Wand (%.2f m)" % act.flat_dist(pl.global_position, wall.global_position))
	wall.queue_free()
	await frames(3)
	print("Absetzen")
	await _reset()
	crate.queue_free()
	crate = await _put("crate")
	carry.pick_up(crate)
	await frames(80)
	th.drop_held()
	var vmax := 0.0
	for i in 60:
		await frames(1)
		vmax = maxf(vmax, crate.linear_velocity.length())
	ok(carry.body == null and crate.global_position.y < pl.global_position.y + 0.15 and crate.global_transform.basis.y.y > 0.95, "Kasten steht sanft auf dem Boden (Höhe %.2f, höchstens %.1f m/s)" % [crate.global_position.y - pl.global_position.y, vmax])

	print("Deckung")
	carry.pick_up(crate)
	await frames(80)
	GS.invulnerable = false
	GS.health = 100.0
	pl.take_damage(20.0, pl.global_position - pl.global_transform.basis.z * 1.5)
	var lost1: float = 100.0 - GS.health
	GS.health = 100.0
	pl.take_damage(20.0, pl.global_position + pl.global_transform.basis.z * 1.5)
	var lost2: float = 100.0 - GS.health
	GS.health = 100.0
	GS.invulnerable = true
	ok(lost1 < lost2 * 0.7 and lost1 > 0.0, "von vorn fängt der Kasten ab (%.1f statt %.1f)" % [lost1, lost2])

	print("Einsteigen, Waffe, Tod, Neues Spiel")
	main.systems.get("crime").armory.give("pistol")
	main.systems.get("crime").armory.draw("pistol")
	await frames(3)
	ok(carry.body == null and crate.visible and pl.load_speed == 1.0, "Waffe ziehen lässt den Kasten fallen")
	main.systems.get("crime").armory.holster()
	await _reset()
	crate.global_position = pl.global_position - pl.global_transform.basis.z * 1.0 + Vector3(0, 0.05, 0)
	crate.linear_velocity = Vector3.ZERO
	await frames(20)
	carry.pick_up(crate)
	await frames(80)
	ok(carry.body == crate, "wieder in den Händen")
	var data: Dictionary = act._save_section()
	ok(JSON.stringify(data).length() > 10 and carry.body == crate, "Speichern beim Tragen geht")
	GS.died.emit()
	await frames(3)
	ok(carry.body == null and crate.visible and not crate.freeze and pl.hands.carry_key == "", "Tod: der Kasten liegt da")
	await _reset()
	crate.global_position = pl.global_position - pl.global_transform.basis.z * 1.0 + Vector3(0, 0.05, 0)
	await frames(20)
	carry.pick_up(crate)
	await frames(40)
	var car2 = main.spawn_vehicle("kombi", Color(0.1, 0.25, 0.5), Transform3D(Basis.IDENTITY, pl.global_position + Vector3(0, 0.5, 4.0)))
	main.enter_vehicle(car2)
	await frames(6)
	ok(carry.body == null and crate.visible, "Einsteigen: der Kasten bleibt draußen")
	main.exit_vehicle()
	await frames(20)
	crate.queue_free()
	var chair = await _put("chair")
	carry.pick_up(chair)
	await frames(30)
	chair.queue_free()
	await frames(4)
	ok(carry.body == null and pl.hands.carry_key == "" and pl.load_speed == 1.0, "Ding verschwindet unter den Händen: kein Absturz")

	print("Treffer")
	for spec in [["crate", true], ["cone", false]]:
		await _reset()
		var ped = await _victim(2.6)
		if ped == null:
			ok(false, "Figur gefunden")
			continue
		var b = await _put(spec[0], 0.9)
		carry.pick_up(b)
		await frames(80)
		pl.pitch = 0.0
		pl.head.rotation.x = 0.0
		await frames(15)
		_hold(ped)
		_make_room(ped)
		await frames(1)
		EV.clear_history()
		ped.health = 100.0
		carry.throw_now(1.2)
		var fell := false
		var on_ped := 0
		var others := 0
		for i in 60:
			if ped.health >= 100.0:
				_hold(ped)                       # bis zum Treffer bleibt sie stehen, auch wenn ein anderes System sie losschickt
			await frames(1)
			fell = fell or ped.state == PedClass.State.RAGDOLL
		for e in EV.history:
			if e[0] == "throwable_hit":
				if e[1].get("ped") == ped:
					on_ped += 1
				else:
					others += 1
		ok(ped.health < 100.0 and on_ped == 1 and EV.count("crime") >= 1, "%s trifft: Gesundheit %.0f, Zeugen erfahren davon (Treffer an ihr %d, an anderen %d)" % [spec[0], ped.health, on_ped, others])
		ok(fell == bool(spec[1]), "%s: %s" % [spec[0], "wirft um" if spec[1] else "wirft nicht um"])
		b.queue_free()
	await _reset()
	var car = car2
	if car != null:
		EV.clear_history()
		var TH = load("res://scripts/actions/throw_hit.gd")
		TH.hit_vehicle(car, "crate", 2.0, true, car.global_position + Vector3(0, 1.0, 0), 4.0)
		ok(EV.count("throwable_hit") == 1, "Auto: Treffer gemeldet")

	print("Kleines in einer Hand")
	for kind in ["bottle", "can", "stone", "brick"]:
		await _reset()
		th.carried.append(kind)
		await frames(40)
		ok(pl.hands.carry_key == kind and pl.hands.carry_node.visible, "%s: liegt sichtbar in der Hand (Lücke %.1f cm)" % [kind, _grip_gap() * 100.0])
		ok(pl.load_sprint and pl.load_speed == 1.0, "%s: rennen geht" % kind)
	act.test_attack = true
	act.test_captured = true
	th.begin_charge()
	await frames(30)
	ok(th.charging and th.arc.visible and pl.hands.carry_charge > 0.4, "Ziegel: ausgeholt, Bahn sichtbar")
	act.test_attack = false
	await frames(2 if pl.hands.motion == null else 14)              # Auftrag 59: Loslassen erst im Wurfbild (0,14 s)
	ok(th.last_thrown != null and is_instance_valid(th.last_thrown) and th.last_thrown.kind == "brick" and th.carried.is_empty(), "Ziegel fliegt beim Loslassen")
	act.test_captured = false

	await _fronts()
	await _weapons()


## Stellt den Spieler `dist` m vor `at` (vom Punkt `from` aus gesehen) und richtet den Blick auf die Höhe `y` darüber.
func _face(at: Vector3, from: Vector3, dist: float, y: float) -> void:
	var d := Vector3(from.x - at.x, 0, from.z - at.z).normalized()
	await _reset(Vector3(at.x, at.y, at.z) + d * dist)
	_aim(at + Vector3(0, y, 0))
	await frames(4)


func _aim(to: Vector3) -> void:
	var v: Vector3 = to - pl.camera.global_position
	pl.rotation.y = atan2(-v.x, -v.z)
	pl.pitch = atan2(v.y, Vector2(v.x, v.z).length())
	pl.head.rotation.x = pl.pitch


func _front_entry(piece: Dictionary) -> Dictionary:
	for e in props.front_entries:
		if e["front"] == piece:
			return e
	return {}


## Ein Tisch vor einem Lokal nahe am Start mit zwei freien Stühlen: [Tisch, Stuhl, Stuhl] als Stücke der Ladenfronten.
func _terrace(skip := 0) -> Array:
	var f = props.fronts
	var best := []
	var order := []
	for i in f.tables.size():
		order.append([Vector2(float(f.tables[i][0]) - home.x, float(f.tables[i][1]) - home.z).length(), i])
	order.sort()
	var ti: int = order[skip][1]
	for p in f.pieces:
		if p["table"] == ti:
			best.append(p)
	return best


## Ein Terrassenstuhl trifft auch auf 5 m: Der Takt von `PhysProps` darf dem fliegenden Körper die Passanten nicht aus der Maske nehmen.
func _hit_with(b) -> void:
	if b == null:
		ok(false, "Terrassenstuhl zum Werfen da")
		return
	b.global_position = home + Vector3(0, 0.1, -1.0)
	await _reset()
	await frames(20)
	var ped = await _victim(5.0)
	ok(carry.pick_up(b), "Terrassenstuhl zum Werfen genommen")
	await frames(80)
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	await frames(15)
	_hold(ped)
	_make_room(ped)
	var spot: Vector3 = ped.global_position - pl.global_transform.basis.z * 2.4
	await frames(1)
	ped.health = 100.0
	carry.throw_now(1.2)
	for i in 70:
		if ped.health >= 100.0:
			_hold(ped)
			ped.global_position = spot
		await frames(1)
	ok(ped.health < 100.0, "geworfener Terrassenstuhl trifft auf 5 m (Gesundheit %.0f)" % ped.health)


## Wo das Möbel gerade ist und warum (für die Fehlermeldung).
func _where(e: Dictionary, at: Vector3) -> String:
	var n: Node3D = e["body"] if e["body"] != null else e["still"]
	if n == null:
		return " (weder Körper noch Bild)"
	var rb := n as RigidBody3D
	return " (%s, %.2f m vom Liegeplatz%s)" % ["Bild" if rb == null else "Körper", n.global_position.distance_to(at), "" if rb == null else ", schläft %s, %.2f m/s, berührt %s" % [rb.sleeping, rb.linear_velocity.length(), rb.get_colliding_bodies()]]


## Geweckt bleibt alles stehen, wo es im Bild stand (nichts steckt in Wand, Boden oder Schirm und springt heraus).
func _settle(count: int) -> void:
	var f = props.fronts
	var worst := 0.0
	var moved := []
	var n := 0
	var fixed := 0
	for ti in range(0, f.tables.size(), maxi(int(ceil(float(f.tables.size()) / count)), 1)):
		var tp := Vector3(float(f.tables[ti][0]), 0.14, float(f.tables[ti][1]))
		pl.set_physics_process(false)
		pl.global_position = tp + Vector3(0, 25.0, 0)            # über dem Tisch: der Takt misst flach, nichts wird angerempelt
		for i in 300:
			await frames(1)
			if props.front_entries.all(func(e: Dictionary) -> bool: return e["front"]["table"] != ti or e["body"] != null or e.has("gone")):
				break
		var list: Array = props.front_entries.filter(func(e: Dictionary) -> bool: return e["front"]["table"] == ti)
		for e in list:
			fixed += int(e.has("gone"))
			if e["body"] != null:
				e["body"].sleeping = false
				e["body"].apply_central_impulse(Vector3(0, -0.1, 0))
		var touched := {}
		for i in 50:
			await frames(1)
			for e in list:
				if e["body"] != null:
					for o in e["body"].get_colliding_bodies():
						if not o is StaticBody3D or String(o.get_path()).contains("ehicle"):
							touched["%s von %s" % [e["kind"], o.name]] = i
		for e in list:
			if e["body"] == null:
				continue
			n += 1
			var d: float = e["body"].global_position.distance_to(e["front"]["xf"].origin)
			var up: float = e["body"].global_basis.y.y
			worst = maxf(worst, d)
			if d > 0.06 or up < 0.99:
				moved.append("%s Tisch %d: %.2f m, Neigung %.2f, bei %s, weg %s, berührt %s" % [e["kind"], ti, d, up, tp, e["body"].global_position - e["front"]["xf"].origin, touched])
	pl.set_physics_process(true)
	ok(n >= count * 2 and moved.size() <= n / 50, "geweckt bleiben sie stehen: %d von %d verrutscht, %d stecken fest, höchstens %.1f cm %s" % [moved.size(), n, fixed, worst * 100.0, moved.slice(0, 40)])


## Stühle, Tische und Obstkisten vor den Lokalen (`ShopFronts` + `PhysProps`)
func _fronts() -> void:
	print("Vor den Lokalen")
	var f = props.fronts
	ok(f != null and f.pieces.size() > 200, "Stühle und Tische der Ladenfronten sind bekannt (%d)" % f.pieces.size())
	var set_ := _terrace()
	var table: Dictionary = set_[0]
	var chair: Dictionary = set_[1]
	var other: Dictionary = set_[2]
	var tp: Vector3 = table["xf"].origin
	var cp: Vector3 = chair["xf"].origin
	pl.global_position = cp + Vector3(12, 0.2, 0)
	for i in 400:
		await frames(1)
		if f.piece_ready(table):
			break
	ok(f.piece_ready(table) and _front_entry(chair)["body"] == null and not chair["hidden"], "von weitem: nur Bild, kein Körper")
	var woke := false
	for i in 40:                                 # 40 Sprünge hin und her, jeder Stand des Takts kommt vor
		pl.global_position = cp + Vector3(12.0 if i % 2 == 0 else 30.0, 0.2, 0)
		for k in 7 + i % 16:
			await frames(1)
			woke = woke or _front_entry(chair)["body"] != null or _front_entry(table)["body"] != null
	ok(not woke, "ein Sprung (Respawn) weckt in 12 m Entfernung nichts")
	# Sitzt jemand da, bleibt alles stehen
	var seats := [{"taken": true}, {"taken": false}]
	f.guests = []
	for i in f.tables.size():
		f.guests.append(seats if i == int(table["table"]) else [{"taken": false}, {"taken": false}])
	var side := cp + (cp - tp).normalized() * 2.0
	await _face(cp, side, 1.15, 0.5)
	await frames(40)
	ok(_front_entry(chair)["body"] == null and _front_entry(table)["body"] == null, "besetzt: Stuhl und Tisch bleiben fest")
	ok(not carry.on_interact() or carry.body == _front_entry(other)["body"], "besetzt: E nimmt ihn nicht")
	carry.drop_all()
	seats[0]["taken"] = false
	await _reset(cp + Vector3(12, 0.0, 0))
	await frames(40)
	ok(not other["hidden"] and not seats[1]["taken"], "unberührter Stuhl wird wieder Bild")
	# jemand setzt sich, während der Stuhl schon Körper ist: Er wird wieder fest
	await _face(cp, side, 1.15, 0.5)
	await frames(40)
	ok(_front_entry(chair)["body"] != null, "Stuhl ist Körper")
	seats[0]["taken"] = true
	seats[0]["gone"] = false
	await frames(20)
	ok(_front_entry(chair)["body"] == null and not chair["hidden"], "besetzt, obwohl er Körper war: wieder fest")
	seats[0]["taken"] = false
	await frames(20)
	# frei: der Stuhl wird zum Körper, sobald man davor steht
	await _face(cp, side, 1.15, 0.5)
	await frames(40)
	var b = _front_entry(chair)["body"]
	ok(b != null and chair["hidden"] and carry.nearest() == b, "frei: Stuhl ist greifbar (Hinweis „%s“)" % th.hint())
	ok(seats[0]["taken"], "solange er ein Körper ist, setzt sich niemand")
	ok(b != null and b.global_position.distance_to(cp) < 0.05 and b.sleeping, "Stuhl steht still am alten Platz (%.1f cm)" % (b.global_position.distance_to(cp) * 100.0))
	# Passanten gehen durch die Terrasse: nichts verrutscht
	var ped = await _victim(3.0)
	var line := (cp - tp).normalized()
	for lap in 2:
		var mid: Vector3 = [cp, tp][lap]             # quer über den Stuhl, dann quer über den Tisch (der Spieler steht dahinter)
		var from: Vector3 = mid + line.cross(Vector3.UP) * 1.5
		var to: Vector3 = mid - line.cross(Vector3.UP) * 1.5
		ped.global_position = from
		for i in 150:
			var step: Vector3 = (to - ped.global_position) * Vector3(1, 0, 1)
			ped.velocity = step.normalized() * 1.4
			ped.move_and_slide()
			await frames(1)
	var pushed := 0.0
	for p in set_:
		var e2 := _front_entry(p)
		if e2["body"] != null:
			pushed = maxf(pushed, e2["body"].global_position.distance_to(p["xf"].origin))
	ok(pushed < 0.05, "ein Passant geht hindurch: nichts verrutscht (%.1f cm)" % (pushed * 100.0))
	ped.global_position = cp + line * 8.0
	await frames(5)
	var node: Node3D = table["cell"]["node"]
	if _front_entry(table)["body"] != null:
		ok(node.get_child(0).get_child(int(table["solid"])).disabled, "Tisch: feste Form ist weg, solange er ein Körper ist")
	ok(carry.on_interact() and carry.body == b, "E hebt den Stuhl hoch")
	await frames(80)
	ok(carry.body == b and carry.step == 2 and _grip_gap() < 0.03, "Stuhl in den Händen (Lücke %.1f cm)" % (_grip_gap() * 100.0))
	pl.rotation.y = atan2(-(side - cp).x, -(side - cp).z)
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	await frames(40)
	carry.throw_now(1.0)
	await frames(150)
	ok(is_instance_valid(b) and act.flat_dist(b.global_position, cp) > 2.0, "geworfen: liegt %.1f m weiter" % act.flat_dist(b.global_position, cp))
	var lies: Vector3 = b.global_position
	# weit weg: liegt als Bild da, die Zelle wird entladen und neu geladen, der Platz bleibt leer
	pl.global_position = cp + Vector3(300, 60, 0)
	pl.velocity = Vector3.ZERO
	pl.set_physics_process(false)
	var e := _front_entry(chair)
	var trail := []                              # wer ihn anstößt, falls er nicht liegen bleibt (für die Fehlermeldung)
	for i in 60:
		await frames(1)
		var cb = e["body"]
		if cb != null and cb.linear_velocity.length() > 0.2 and trail.size() < 5:
			var near := []
			for n in get_nodes_in_group("pedestrians") + get_nodes_in_group("vehicles") + get_nodes_in_group("physprops"):
				if n != cb and n is Node3D and n.global_position.distance_to(cb.global_position) < 3.0:
					near.append("%s %s" % [n.name, n.get("state")])
			trail.append("Bild %d: %s, %s m/s, berührt %s, nah %s" % [i, (cb.global_position - lies).snappedf(0.01), cb.linear_velocity.snappedf(0.1), cb.get_colliding_bodies(), near])
	ok(e["body"] == null and e["still"] != null and (e["still"] as Node3D).global_position.distance_to(lies) < 0.3 and chair["hidden"], "weit weg: bleibt als Bild liegen, der alte Platz ist leer%s" % (_where(e, lies) + ("" if trail.is_empty() else "\n    " + "\n    ".join(trail))))
	ok(not table["hidden"] and _front_entry(table)["body"] == null, "der Tisch ist wieder Bild")
	pl.set_physics_process(true)
	var back: Vector3 = lies
	await _reset(back + (side - cp).normalized() * 1.2)
	await frames(40)
	ok(_front_entry(chair)["body"] != null and _front_entry(chair)["still"] == null, "zurück: wieder greifbar")
	await _hit_with(_front_entry(chair)["body"])
	# Tisch
	var t2 := _terrace(3)
	tp = t2[0]["xf"].origin
	var q: Vector3 = (t2[1]["xf"].origin - tp).normalized().cross(Vector3.UP)
	await _reset(tp + q * 1.25)
	for i in 400:
		await frames(1)
		if f.piece_ready(t2[0]):
			break
	_aim(tp + Vector3(0, 0.72, 0))
	await frames(50)
	var tb = _front_entry(t2[0])["body"]
	ok(tb != null and carry.on_interact() and carry.body == tb, "Tisch hochheben")
	await frames(110)
	ok(carry.body == tb and carry.step == 2, "Tisch in den Händen")
	th.drop_held()
	await frames(60)
	await _settle(int(OS.get_environment("TISCHE")) if OS.get_environment("TISCHE") != "" else 14)
	# Obstkiste
	var found := []
	for it in f.items:
		if f.crates_of(String(it["key"])).size() > 0:
			found.append(it)
	var it: Dictionary = found[0]
	var shop_xf := Transform3D(Basis(Vector3.UP, float(it["yaw"])), Vector3(float(it["x"]), 0, float(it["z"])))
	var crate: Dictionary = f.crates_of(String(it["key"]))[0]
	var at: Vector3 = shop_xf * (crate["xf"] as Transform3D).origin
	GS.hour = 12.0
	await _reset(at + shop_xf.basis.z * 1.0 - Vector3(0, at.y - 0.2, 0))
	_aim(at + Vector3(0, 0.1, 0))
	for i in 600:
		await frames(1)
		if i % 20 == 19 and not carry.fruit_crate().is_empty():
			break
	ok(carry.hint().contains("Obstkiste"), "Auslage %s: Hinweis „%s“" % [it["key"], carry.hint()])
	ok(carry.on_interact() and carry.kind == "fruitcrate", "Obstkiste aus der Auslage genommen")
	await frames(70)
	ok(carry.body != null and carry.step == 2 and _grip_gap() < 0.03, "Obstkiste in den Händen (Lücke %.1f cm)" % (_grip_gap() * 100.0))
	var fb = carry.body
	carry.throw_now(1.0)
	await frames(60)
	ok(fb != null and is_instance_valid(fb) and fb.global_position.y > -0.2, "Obstkiste geworfen")
	_aim(at + Vector3(0, 0.1, 0))
	await frames(5)
	var again: Dictionary = carry.fruit_crate()
	ok(again.is_empty() or again["index"] != 0, "dieselbe Kiste gibt es nicht zweimal")
	f.guests = []
	var t0 := Time.get_ticks_usec()
	for i in 50:
		props._clock = 0.0
		props._physics_process(0.0)
	var tick := (Time.get_ticks_usec() - t0) / 50000.0
	var cell: Dictionary = table["cell"]
	var keep := []
	for i in cell["pieces"]:
		keep.append(f.pieces[i]["runs"])
		f.pieces[i]["runs"] = []
	t0 = Time.get_ticks_usec()
	var surface: Dictionary = f._unpack(cell["near"])
	var t1 := Time.get_ticks_usec()
	f._find_runs(cell, surface)
	var t2_us := Time.get_ticks_usec()
	for i in keep.size():
		f.pieces[cell["pieces"][i]]["runs"] = keep[i]
	print("  Messung: Takt alle 0,25 s %.2f ms (%d Einträge); Suche im Thread %.0f ms zu %.0f ms Auspacken (%d Ecken)" % [tick, props.entries.size() + props.front_entries.size(), (t2_us - t1) / 1000.0, (t1 - t0) / 1000.0, int(cell["near"]["n"])])


func _weapons() -> void:
	print("Nahkampfwaffen")
	var arm = main.systems.get("crime").armory
	await _reset()
	for id in ["crowbar", "plank", "broken_bottle", "knuckles"]:
		arm.give(id)
		ok(arm.draw(id) and arm.current == id, "%s: gezogen" % id)
		await frames(40)
		if id != "knuckles":
			ok(arm.melee_drawn() and pl.hands.weapon_id == id and pl.hands.weapon_node.visible, "%s: in der Hand" % id)
			arm.try_melee(0.0)
			ok(String(arm._melee_state) == "swing" and pl.hands.swing_t >= 0.0, "%s: schlägt" % id)
			await frames(60)
		else:
			ok(not arm.melee_drawn() and pl.fist_mult > 1.5 and pl.hands.fist_id == "knuckles", "Schlagring: Faustschläge × %.1f" % pl.fist_mult)
			ok(pl.punch_now(), "Schlagring: Faust schlägt")
			await frames(60)
	arm.holster()
	await frames(20)
	ok(pl.fist_mult == 1.0 and pl.hands.fist_id == "", "Schlagring abgelegt")
	print("Abnutzung")
	arm.wear.clear()
	arm.draw("plank")
	EV.clear_history()
	var n := 0
	while arm.has_weapon("plank") and n < 40:
		arm.wear_down("plank")
		n += 1
		if n == 5:
			var s: Dictionary = JSON.parse_string(JSON.stringify(arm.save()))
			arm.wear.clear()
			arm.load_data(s)
			ok(int(arm.wear.get("plank", 0)) == 5, "Abnutzung wird gespeichert")
			arm.draw("plank")
	ok(n == 14 and EV.count("weapon_broken") == 1 and not arm.armed(), "Latte zerbricht nach %d Treffern" % n)
	print("Flasche abschlagen, Fundstücke, Rad")
	arm.owned.erase("broken_bottle")
	th.carried.append("bottle")
	await frames(30)
	ok(th.break_bottle() and arm.current == "broken_bottle" and th.carried.is_empty(), "Flasche abgeschlagen")
	arm.holster()
	await frames(20)
	var lying := get_nodes_in_group("found_weapons").size()
	ok(lying >= 4, "%d Fundstücke liegen in der Stadt" % lying)
	var f = th.put_found("plank", pl.global_position - pl.global_transform.basis.z * 1.0, 0.0, "probe")
	# ein Ziegel daneben, näher am Fuß: E nimmt trotzdem, worauf man schaut
	var brick = th.spawn("brick", pl.global_position - pl.global_transform.basis.z * 0.6 + pl.global_transform.basis.x * 0.5 + Vector3(0, 0.05, 0), Vector3.ZERO)
	await frames(20)
	_aim(brick.global_position)
	ok(th.hint().contains("Ziegel"), "Blick auf den Ziegel: %s" % th.hint())
	_aim(f.global_position)
	ok(th.nearest_found() == f and th.hint().contains("Holzlatte"), "Hinweis: %s" % th.hint())
	ok(th.on_interact() and arm.current == "plank" and th.found_taken.has("probe"), "Latte genommen")
	arm.holster()
	await _reset()
	var chair = await _put("chair")
	carry.pick_up(chair)
	await frames(60)
	var list: Array = []
	EV.send("wheel_collect", {"items": list, "in_car": false})
	var got := false
	for it in list:
		got = got or String(it.get("id", "")) == "carry" and String(it["name"]) == "Stuhl"
	ok(got, "Getragenes meldet sich beim Auswahlrad")
	GS.reset_all() if GS.has_method("reset_all") else th.reset()
	await frames(3)
	ok(carry.body == null, "Neues Spiel: Hände leer")


func _victim(dist: float):
	var fwd: Vector3 = -pl.global_transform.basis.z
	for n in get_nodes_in_group("pedestrians"):
		if n is CharacterBody3D and not n.dead and n.role == "civil" and not n.is_in_group("clerks") and not n.is_protected() and n.state in [PedClass.State.WANDER, PedClass.State.PAUSE, PedClass.State.STAND]:
			n.global_position = pl.global_position + fwd * dist
			_hold(n)
			return n
	return null


## Freie Bahn: Umstehende (auch das Opfer des vorigen Wurfs) stellen sich zehn Meter hinter den Spieler, sonst fängt eine andere
## Figur den Wurf ab oder bekommt den Abpraller mit.
func _make_room(ped) -> void:
	var back: Vector3 = pl.global_transform.basis.z
	var i := 0
	for n in get_nodes_in_group("pedestrians"):
		if n is CharacterBody3D and n != ped and not n.dead and n.global_position.distance_to(ped.global_position) < 7.0:
			n.global_position = pl.global_position + back * 10.0 + pl.global_transform.basis.x * (0.9 * i - 4.0)
			i += 1


func _hold(p) -> void:
	var fwd: Vector3 = -pl.global_transform.basis.z
	p.global_position = Vector3(pl.global_position.x + fwd.x * 2.6, p.global_position.y, pl.global_position.z + fwd.z * 2.6)
	p.stand_still(false)
	p._clear_act()
	p.state = PedClass.State.STAND
	p.stand_timer = 1.0e6
	p.watch_player = false
	p.velocity = Vector3.ZERO
	p.look_yaw = atan2(-fwd.x, -fwd.z)
	p.stand_yaw = p.look_yaw
	p.look_yaw_cur = p.look_yaw
	p.rotation.y = p.look_yaw


func _shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("carry_%s.png" % name))
	RenderingServer.render_loop_enabled = false            # dazwischen nur rechnen
	print("  Bild ", name)


## Terrasse: erst nur Bild, dann dieselben Stühle als Körper (darf man nicht sehen), dann einer weggetragen; Kasten und Obstkiste.
func _terrace_pictures() -> void:
	var f = props.fronts
	var set_ := _terrace()
	var tp: Vector3 = set_[0]["xf"].origin
	var cp: Vector3 = set_[1]["xf"].origin
	var away := (cp - tp).normalized().rotated(Vector3.UP, 0.7)
	var reach: float = load("res://scripts/balance.gd").FRONT_REACH
	await _reset(tp + away * (reach + 0.8))
	for i in 400:
		await frames(1)
		if f.piece_ready(set_[0]):
			break
	_aim(tp + Vector3(0, 0.5, 0))
	await frames(40)
	await _shot("terrasse_bild")
	for e in props.front_entries:                 # von Hand auslösen: gleicher Blick, jetzt Körper
		if e["front"]["table"] == set_[0]["table"]:
			props._tick_front(e, tp, 3.0)
	props.set_physics_process(false)
	await frames(4)
	await _shot("terrasse_koerper")
	props.set_physics_process(true)
	await _reset(cp + (cp - tp).normalized() * 1.15)
	_aim(cp + Vector3(0, 0.5, 0))
	await frames(40)
	carry.on_interact()
	await frames(70)
	pl.global_position += (cp - tp).normalized() * 1.2
	_aim(tp + Vector3(0, 0.45, 0))
	await frames(40)
	await _shot("terrasse_stuhl")
	carry.drop_all()
	await _reset()
	var c = await _put("crate", 0.95)
	await _put("fruitcrate", 1.5)
	_aim(c.global_position + Vector3(0, 0.15, -0.1))
	await frames(5)
	await _shot("kasten_boden")
	for it in f.items:
		var list: Array = f.crates_of(String(it["key"]))
		if list.is_empty():
			continue
		var xf := Transform3D(Basis(Vector3.UP, float(it["yaw"])), Vector3(float(it["x"]), 0, float(it["z"])))
		var at: Vector3 = xf * (list[0]["xf"] as Transform3D).origin
		await _reset(at + xf.basis.z * 1.0 - Vector3(0, at.y - 0.2, 0))
		_aim(at + Vector3(0, 0.1, 0))
		for i in 300:
			await frames(1)
			if i % 20 == 19 and not carry.fruit_crate().is_empty():
				break
		carry.on_interact()
		await frames(60)
		pl.global_position += xf.basis.z * 0.7
		_aim(at + Vector3(0, 0.0, 0))
		await frames(40)
		await _shot("obstkiste")
		break
	carry.drop_all()


func _pictures() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	RenderingServer.render_loop_enabled = false
	var only: String = OS.get_environment("NUR")
	for kind in ["bottle", "can", "stone", "brick"]:
		if only != "" and not only.contains(kind):
			continue
		await _reset()
		pl.pitch = -0.1
		pl.head.rotation.x = pl.pitch
		th.carried.append(kind)
		await frames(40)
		await _shot(kind)
	for kind in ["cone", "chair", "crate", "table", "aframe", "veh_bike", "bin240"]:
		if only != "" and not only.contains(kind):
			continue
		await _reset()
		var b = await _put(kind, 1.05)
		carry.pick_up(b)
		await frames(int(carry.step_len * 60.0) + 45)
		pl.pitch = -0.12
		pl.head.rotation.x = pl.pitch
		await frames(30)
		await _shot(kind)
		if kind == "chair":
			pl.pitch = 0.05
			act.test_attack = true
			act.test_captured = true
			th.begin_charge()
			await frames(50)
			await _shot("ausholen")
			act.test_attack = false
			act.test_captured = false
		carry.drop_all()
		b.queue_free()
	if only == "" or only.contains("terrasse"):
		await _terrace_pictures()
	var arm = main.systems.get("crime").armory
	for id in ["crowbar", "plank", "broken_bottle", "knuckles"]:
		if only != "" and not only.contains(id):
			continue
		await _reset()
		pl.pitch = -0.05
		pl.head.rotation.x = pl.pitch
		arm.give(id)
		arm.draw(id)
		await frames(50)
		if id == "knuckles":
			pl.punch_now(1.0)
			await frames(8)
		await _shot(id)
		if id != "knuckles":
			arm.try_melee(0.0)
			var at: float = float(load("res://scripts/weapons/weapon_defs.gd").get_def(id)["melee"]["windup"])
			await frames(maxi(int(at * 60.0 * 0.55), 1))
			await _shot(id + "_hoch")
			await frames(maxi(int(at * 60.0 * 0.45), 1))
			await _shot(id + "_treffer")
			await frames(40)
	arm.holster()
	checks = 1

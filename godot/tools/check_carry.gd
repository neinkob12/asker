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
	for kind in ["cone", "chair", "crate", "table", "aframe", "veh_bike"]:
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
	await frames(2)
	ok(th.last_thrown != null and is_instance_valid(th.last_thrown) and th.last_thrown.kind == "brick" and th.carried.is_empty(), "Ziegel fliegt beim Loslassen")
	act.test_captured = false

	await _weapons()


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
	await frames(2)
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

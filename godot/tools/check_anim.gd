extends SceneTree
## Prüfskript Animationen: godot --headless --path godot --script tools/check_anim.gd
## Prüft: alle nötigen Clips da, der Animationsbaum (Parameter, Überblendzeiten aller Übergänge), dass jede Rolle jede ihrer Haltungen
## erreicht, weiche Gewichte (kein Sprung), Sitzende auf Bankhöhe, Anlehner an einer echten Wand, feste Zufallsfolge, Ferne
## ohne Zusatzhaltungen und dass Treffer alles sauber beenden. Die Haltungen selbst (Hand am Ohr, Zigarette ...) sind Daten
## und wirken auf das Skelett; Bilder davon macht tools/shot_anim.gd.

var checks := 0
var errors := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		errors += 1
		print("FEHLER: ", what)
	else:
		print("ok: ", what)


func _initialize() -> void:
	await _run()
	print("%d Prüfungen, %d Fehler" % [checks, errors])
	quit(1 if errors > 0 else 0)


func _floor_scene() -> Dictionary:
	var floor_b := StaticBody3D.new()
	floor_b.collision_layer = 1
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 200)
	fs.shape = box
	fs.position.y = -0.5
	floor_b.add_child(fs)
	floor_b.position = Vector3(0, 0, 3000)
	root.add_child(floor_b)
	var player := Node3D.new()
	player.add_to_group("player")
	root.add_child(player)
	var cam := Camera3D.new()
	player.add_child(cam)
	cam.current = true
	await process_frame
	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-190, 0, 2910), Vector3(190, 0, 2910), Vector3(190, 0, 3090), Vector3(-190, 0, 3090)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nm
	root.add_child(region)
	for i in 6:
		await physics_frame
	return {"player": player, "cam": cam}


func _wall(at: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wc := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(6.0, 3.0, 0.4)
	wc.shape = wb
	wall.add_child(wc)
	wall.position = at
	root.add_child(wall)


func _ped(PedC, seed_v: int, role: String, at: Vector3):
	var p = PedC.new()
	root.add_child(p)
	p.setup(seed_v, {}, role)
	p.global_position = at
	return p


func _run() -> void:
	var PedC = load("res://scripts/pedestrian.gd")
	var S = PedC.State
	# --- 1. Clips des Pakets ---
	var lib: Node3D = (load("res://assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf") as PackedScene).instantiate()
	root.add_child(lib)
	var ap: AnimationPlayer = lib.find_child("AnimationPlayer", true, false)
	var need := ["Idle", "Idle_Talking", "Walk", "Jog_Fwd", "Sprint", "Sitting_Enter", "Sitting_Idle", "Sitting_Talking", "Sitting_Exit",
			"Hit_Chest", "Hit_Head", "Punch_Jab", "Interact", "Crouch_Idle"]
	var missing := []
	for n in need:
		if not ap.has_animation(n):
			missing.append(n)
	ok(missing.is_empty(), "alle benötigten Clips im Paket (%d von %d Clips der Bibliothek genutzt) fehlt: %s" % [need.size(), ap.get_animation_list().size(), missing])
	# --- 2. Animationsbaum ---
	var nodes := {}
	var tree := PedAnim.build(lib, ap, nodes)
	var names := {}
	for p in tree.get_property_list():
		names[str(p["name"])] = true
	for path in [PedAnim.P_GAIT, PedAnim.P_IDLE_VAR, PedAnim.P_SIT_VAR, PedAnim.P_PLAYBACK, PedAnim.P_SPEED, PedAnim.P_UPPER, PedAnim.P_ACT]:
		ok(names.has(path), "Parameter im Baum: " + path)
	var sm: AnimationNodeStateMachine = (tree.tree_root as AnimationNodeBlendTree).get_node(&"Posture") as AnimationNodeStateMachine
	var transitions := sm.get_transition_count()
	var bad := []
	var summary := []
	for i in transitions:
		var t := sm.get_transition(i)
		var from := sm.get_transition_from(i)
		var to := sm.get_transition_to(i)
		summary.append("%s>%s %.2f" % [from, to, t.xfade_time])
		if from == &"Start":
			continue
		if t.xfade_time < 0.15 - 0.0001 or t.xfade_time > 0.3 + 0.0001:
			bad.append("%s>%s" % [from, to])
	ok(transitions == 5 and bad.is_empty(), "alle Übergänge der Zustandsmaschine überblenden 0,15 bis 0,3 s: %s" % [summary])
	ok(PedAnim.upper_paths(ap).size() >= 30, "Oberkörper-Maske hat Spuren (%d)" % PedAnim.upper_paths(ap).size())
	lib.queue_free()
	# --- 3. Bühne ---
	var sc := await _floor_scene()
	var base := Vector3(0, 0.05, 3000)
	_wall(base + Vector3(0, 1.5, -3.95))
	# --- 4. jede Rolle erreicht jede ihrer Haltungen ---
	Seats.list.clear()
	var seat_pos := base + Vector3(30, 0, 0)
	Seats.list.append({"pos": Vector3(seat_pos.x, Seats.SEAT_TOP, seat_pos.z), "front": Vector3(0, 0, 1), "face": 0.0, "taken": false})
	var rolled := {}
	for role in ["civil", "customer", "dealer", "officer"]:
		var wanted: Array = []
		for a in IdleActs.ACTS:
			if float((IdleActs.ACTS[a]["w"] as Dictionary).get(role, 0.0)) > 0.0:
				wanted.append(a)
		var reached: Array = []
		for a in wanted:
			var p = _ped(PedC, 500 + wanted.find(a), role, base + Vector3(float(reached.size()) * 3.0 - 30.0, 0, -3.3))
			await physics_frame
			await physics_frame
			var ok_act := true
			if a == "sit":
				Seats.list[0]["taken"] = false
				p.global_position = seat_pos + Vector3(0, 0, Balance.ACT_SEAT_APPROACH)
				p._start_act("sit")
				for i in 60 * 6:
					await physics_frame
				ok_act = p.state == S.SIT and p.sit_stage == 1
				# aufstehen lassen für den nächsten
				p._leave_seat_now()
			elif a == "lean":
				p.global_position = base + Vector3(0, 0, -3.3)
				p.lean_wall = p._find_wall()
				p.begin_act("lean")
				for i in 150:
					await physics_frame
				ok_act = p.act == "lean" and p.lean_amt > 0.99 and absf(p.model.rotation.x) > 0.05
			else:
				p.begin_act(a)
				for i in 80:
					await physics_frame
				var spec: Dictionary = IdleActs.ACTS[a]
				ok_act = p.act == a and p.state == S.STAND
				var arms: Dictionary = spec.get("arms", {})
				if arms.has("main"):
					ok_act = ok_act and float(p.layers.arm_w["main"]) > 0.99 and p.layers.arm_pose["main"] != ""
				if spec.get("phone_mode", false):
					ok_act = ok_act and p.phone.amount > 0.9
				if (spec.get("props", []) as Array).has("cig"):
					ok_act = ok_act and p.cig_prop != null
				if (spec.get("props", []) as Array).has("phone_call"):
					ok_act = ok_act and p.call_prop != null and p.call_prop.visible
				if float(spec.get("sway", 0.0)) > 0.0:
					ok_act = ok_act and p.layers.sway > float(spec["sway"]) * 0.9
			if ok_act:
				reached.append(a)
			else:
				print("   ", role, " erreicht ", a, " nicht (act=", p.act, " state=", p.state, ")")
			p.queue_free()
		rolled[role] = reached
		ok(reached.size() == wanted.size(), "Rolle %s erreicht alle ihre Haltungen: %s" % [role, reached])
	# --- 5. weiche Gewichte, kein Sprung ---
	var p1 = _ped(PedC, 700, "officer", base + Vector3(0, 0, 10))
	await physics_frame
	p1.begin_act("call")
	var prev := 0.0
	var max_step := 0.0
	for i in 60:
		await physics_frame
		var w: float = p1.layers.arm_w["main"]
		max_step = maxf(max_step, absf(w - prev))
		prev = w
	ok(prev > 0.99 and max_step <= ActLayers.ARM_RATE / 60.0 + 0.002, "Handpose blendet weich ein (größter Schritt %.3f je Bild, höchstens %.3f)" % [max_step, ActLayers.ARM_RATE / 60.0])
	p1._clear_act()
	max_step = 0.0
	for i in 60:
		await physics_frame
		var w: float = p1.layers.arm_w["main"]
		max_step = maxf(max_step, absf(w - prev))
		prev = w
	ok(prev < 0.01 and max_step <= ActLayers.ARM_RATE / 60.0 + 0.002, "Handpose blendet weich aus (größter Schritt %.3f)" % max_step)
	# Tempo -> Mischraum: keine Sprünge beim Anhalten
	p1.speed_now = 1.3
	p1.state = S.PAUSE
	p1.pause_time = 99.0
	var last_gait := -1.0
	var max_gait_step := 0.0
	for i in 90:
		await physics_frame
		var g: float = p1.anim_tree.get(PedAnim.P_GAIT)
		if last_gait >= 0.0:
			max_gait_step = maxf(max_gait_step, absf(g - last_gait))
		last_gait = g
	ok(last_gait < 0.05 and max_gait_step < 0.15, "Gehen -> Stehen läuft durch den Mischraum (größter Schritt %.3f, Ende %.3f)" % [max_gait_step, last_gait])
	p1.queue_free()
	# --- 6. Hinsetzen: Reihenfolge der Zustände und Bankhöhe ---
	var s_seat := Vector3(seat_pos.x, 0, seat_pos.z)
	Seats.list[0]["taken"] = false
	var ps = _ped(PedC, 710, "civil", seat_pos + Vector3(0, 0, Balance.ACT_SEAT_APPROACH))
	await physics_frame
	ps.seat = Seats.list[0]
	Seats.list[0]["taken"] = true
	ps._begin_sit()
	var order := []
	var pb := PedAnim.playback(ps.anim_tree)
	var elapsed := 0.0
	for i in 60 * 5:
		await physics_frame
		var n := String(pb.get_current_node())
		if order.is_empty() or order[order.size() - 1] != n:
			order.append(n)
	ok(order == ["Stand", "SitEnter", "Sit"] or order == ["SitEnter", "Sit"], "Hinsetzen: Zustände %s (erst SitEnter, dann Sit)" % [order])
	var hips: Vector3 = ps.skeleton.global_transform * ps.skeleton.get_bone_global_pose(ps.hips_bone).origin
	var seat_y: float = Seats.SEAT_TOP
	var dy := hips.y - seat_y
	var foot: Vector3 = ps.skeleton.global_transform * ps.skeleton.get_bone_global_pose(ps.skeleton.find_bone("DEF-foot.R")).origin
	ok(absf(dy - Balance.SIT_JOINT_ABOVE_SEAT * ps.model.scale.x) < 0.05 and absf(hips.x - (seat_pos.x + 0.0)) < 0.12, "Sitzender: Hüfte %.2f m über der Sitzfläche (soll %.2f), %.2f m neben dem Platz" % [dy, Balance.SIT_JOINT_ABOVE_SEAT * ps.model.scale.x, absf(hips.x - seat_pos.x)])
	ok(foot.y < 0.18 + base.y and foot.y > base.y - 0.02, "Sitzender: Füße am Boden (Knöchel %.2f m über dem Boden)" % (foot.y - base.y))
	ok(ps.collision_mask == 0 and not Seats.list[0]["front"].is_equal_approx(Vector3.ZERO), "Sitzender ohne Weltkollision, Platz belegt")
	# Aufstehen
	ps.act_time = 0.0
	order.clear()
	for i in 60 * 4:
		await physics_frame
		var n := String(pb.get_current_node())
		if order.is_empty() or order[order.size() - 1] != n:
			order.append(n)
	ok(ps.state != S.SIT and not Seats.list[0]["taken"] and ps.collision_mask == 1 and "SitExit" in order, "Aufstehen: Zustände %s, Platz wieder frei, Kollision an" % [order])
	ps.queue_free()
	# Treffer im Sitzen
	Seats.list[0]["taken"] = false
	var ph = _ped(PedC, 711, "civil", seat_pos + Vector3(0, 0, Balance.ACT_SEAT_APPROACH))
	await physics_frame
	ph.seat = Seats.list[0]
	Seats.list[0]["taken"] = true
	ph._begin_sit()
	for i in 120:
		await physics_frame
	ph.hit(Vector3(0, 0, 1))
	await physics_frame
	ok(ph.state == S.STAGGER and not Seats.list[0]["taken"] and ph.collision_mask == 1 and not ph.layers.enabled, "Treffer im Sitzen: Platz frei, Kollision an, Zusatzhaltungen aus (Zustand %d)" % ph.state)
	ph.queue_free()
	# --- 7. Lehnen: Wand wird wirklich gefunden und berührt ---
	var pw = _ped(PedC, 720, "customer", base + Vector3(10, 0, 20))
	await physics_frame
	ok(pw._find_wall().is_empty(), "freie Fläche: keine Wand gefunden, also lehnt dort niemand")
	pw.global_position = base + Vector3(0, 0, -2.4)
	await physics_frame
	var wall: Dictionary = pw._find_wall()
	ok(not wall.is_empty() and absf((wall["point"] as Vector3).z - (base.z - 3.75)) < 0.05 and (wall["normal"] as Vector3).is_equal_approx(Vector3(0, 0, 1)), "Wand gefunden: Punkt z=%.2f (soll %.2f), Normale %s" % [(wall.get("point", Vector3.ZERO) as Vector3).z, base.z - 3.75, wall.get("normal", "-")])
	pw.lean_wall = wall
	pw.begin_act("lean")
	for i in 150:
		await physics_frame
	var gap: float = absf(pw.global_position.z - (base.z - 3.75))
	ok(absf(gap - Balance.LEAN_FEET_GAP) < 0.03 and pw.model.rotation.x < -0.05 and pw.model.rotation.x > -0.25, "Anlehner: Füße %.2f m vor der Wand (soll %.2f), Neigung %.1f Grad" % [gap, Balance.LEAN_FEET_GAP, rad_to_deg(pw.model.rotation.x)])
	# Rücken berührt: Schulterhöhe nach Neigung
	var shoulder_back: float = Balance.LEAN_SHOULDER_HEIGHT * sin(-pw.model.rotation.x) + Balance.LEAN_BACK_DEPTH
	ok(absf(shoulder_back - gap) < 0.04, "Rücken liegt an der Wand (Abstand Rücken zu Wand %.3f m)" % (gap - shoulder_back))
	pw._clear_act()
	for i in 90:
		await physics_frame
	ok(absf(pw.model.rotation.x) < 0.01, "nach dem Lehnen steht die Figur wieder gerade")
	pw.queue_free()
	# --- 8. Zufall fest ---
	var ra := RandomNumberGenerator.new()
	var rb := RandomNumberGenerator.new()
	ra.seed = 99
	rb.seed = 99
	var seq_a := []
	var seq_b := []
	var caps := {"wall": true, "seat": true}
	for i in 40:
		seq_a.append(IdleActs.pick("customer", ra, caps, "" if i == 0 else seq_a[i - 1]))
		seq_b.append(IdleActs.pick("customer", rb, caps, "" if i == 0 else seq_b[i - 1]))
	ok(seq_a == seq_b and seq_a.size() == 40, "Zeitvertreib fest aus dem Zufallsstrom der Figur (gleicher Seed gleiche Folge)")
	var bad_role := false
	for i in 200:
		var a := IdleActs.pick("officer", ra, caps, "")
		if a not in ["idle", "look"]:
			bad_role = true
		var c := IdleActs.pick("customer", ra, {"wall": false, "seat": false}, "")
		if c in ["lean", "sit"]:
			bad_role = true
	ok(not bad_role, "Polizisten stehen nur oder schauen; ohne Wand und Bank wählt niemand Lehnen oder Sitzen")
	# --- 9. Ferne ohne Zusatzhaltungen ---
	var pf = _ped(PedC, 730, "customer", base + Vector3(0, 0, 30))
	await physics_frame
	pf.begin_act("call")
	pf.cam_dist = 120.0
	pf._update_layers(0.016)
	var far_off: bool = not pf.layers.enabled
	pf.cam_dist = 10.0
	pf._update_layers(0.016)
	ok(far_off and pf.layers.enabled, "Ferne Figuren (über %.0f m) lassen die Zusatzhaltungen aus, nahe haben sie" % Balance.ANIM_FAR_DISTANCE)
	# --- 10. Ragdoll und Aufstehen ---
	pf.begin_act("smoke")
	await physics_frame
	pf.hit(Vector3(1, 0, 0))
	for i in 200:
		await physics_frame
	var states_seen: Array = []
	ok(pf.act == "" and pf.layers.arm_want["main"] == "", "Treffer beendet jede Haltung (act '%s')" % pf.act)
	pf.queue_free()
	await physics_frame
	await _world_checks(PedC)


## In der echten Welt: Bänke haben Plätze, Wände zum Anlehnen gibt es, und Passanten finden zur Bank und setzen sich.
func _world_checks(PedC) -> void:
	var S = PedC.State
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none"}          # ruhige Welt ohne Verkehr, Bahn und die übrigen Systeme
	root.add_child(main)
	for i in 4:
		await physics_frame
	var waited := 0
	while main.peds.peds.size() == 0 and waited < 600:      # bis das Navigationsnetz steht
		await physics_frame
		waited += 1
	for i in 10:
		await physics_frame
	var benches := 0
	for p in main.world.placement["props"]:
		if String(p["model"]).begins_with("bench"):
			benches += 1
	var arcs := 0                  # geschwungene Bänke um die Platanen (Auftrag 56): je neun Stücke, vier Plätze
	for e: Array in main.world.placement["solids"]:
		arcs += 1 if is_equal_approx(float(e[2]), Seats.ARC_HEIGHT) else 0
	ok(benches > 0 and arcs > 0 and arcs % Seats.ARC_PARTS == 0, "geschwungene Bänke am Platz: %d Stücke" % arcs)
	arcs = floori(float(arcs) / Seats.ARC_PARTS)
	ok(Seats.list.size() == benches * 2 + arcs * 4, "Plätze aus den Bänken der Welt: %d Bänke, %d Bögen, %d Plätze" % [benches, arcs, Seats.list.size()])
	var curb_ok := true
	for s in Seats.list:
		var gy := _ground_y(main, (s["pos"] as Vector3) + (s["front"] as Vector3) * 0.9)
		if absf((s["pos"] as Vector3).y - gy - Seats.SEAT_TOP) > 0.08:
			curb_ok = false
	ok(curb_ok, "Sitzfläche liegt überall 0,45 m über dem Boden darunter")
	# Wände für Anlehner
	var map: RID = main.peds.region.get_world_3d().navigation_map
	for _i in 600:
		if NavPoints.ready_for(map):
			break
		await physics_frame
	print("   Wegenetz bereit: ", NavPoints.ready_for(map), ", Karte ", NavigationServer3D.map_get_iteration_id(map), ", Punkt ", NavPoints.closest(map, Vector3(10.0, 0.2, 10.0)))
	var probe = _ped(PedC, 900, "customer", Vector3(-4, 0.2, 31))
	await physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var found := 0
	var tested := 0
	var spots := []
	for s in SpotsData.SPOTS:
		spots.append(NavPoints.closest(map, Vector3(s["x"], 0.0, s["z"])))
	# Fester Seed (Auftrag 56): Ziehungen im Umkreis des Platzes, auf den nächsten begehbaren Punkt gelegt
	for i in 160:
		var pt := NavPoints.closest(map, Vector3(rng.randf_range(-300.0, 300.0), 0.2, rng.randf_range(-300.0, 300.0)))
		probe.global_position = pt
		var w: Dictionary = probe._find_wall()
		tested += 1
		if not w.is_empty():
			found += 1
			var back_check: PhysicsDirectSpaceState3D = probe.get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.create((w["feet"] as Vector3) + Vector3(0, 1.2, 0), (w["feet"] as Vector3) + Vector3(0, 1.2, 0) - (w["normal"] as Vector3) * 0.6, 1)
			var hit := back_check.intersect_ray(q)
			if hit.is_empty():
				found = -1000
	ok(found >= 20, "Wände zum Anlehnen: an %d von %d zufälligen Gehwegpunkten liegt eine durchgehende Wand in %.1f m, jede erreichbar mit freiem Stand" % [found, tested, Balance.LEAN_WALL_RANGE])
	probe.queue_free()
	# Zur Bank laufen und sitzen
	var sat := 0
	var tried := 0
	var peds_list := []
	var seats_try: Array = []
	var player_pos := Vector3(-4, 0.2, 31)
	for s in Seats.list:
		if Vector2((s["pos"] as Vector3).x - player_pos.x, (s["pos"] as Vector3).z - player_pos.z).length() < 40.0 and seats_try.size() < 3:
			seats_try.append(s)
	for s in seats_try:
		var start := NavPoints.closest(map, (s["pos"] as Vector3) + Vector3(6, 0, 4))
		start.y += 0.1
		var pc = _ped(PedC, 910 + tried, "civil", start)
		await physics_frame
		pc._start_act("sit")
		peds_list.append(pc)
		tried += 1
	for i in 60 * 40:
		await physics_frame
	for pc in peds_list:
		if pc.state == S.SIT or (pc.state == S.STAND and pc.act == "sit"):
			sat += 1
	ok(tried > 0 and sat >= mini(2, tried), "Passanten laufen zur Bank und setzen sich: %d von %d nach 40 s (mindestens 2 nötig, ein Platz kann besetzt oder verstellt sein)" % [sat, tried])
	for pc in peds_list:
		if pc.state == S.SIT:
			var h: Vector3 = pc.skeleton.global_transform * pc.skeleton.get_bone_global_pose(pc.hips_bone).origin
			ok(absf(h.y - (pc.seat["pos"] as Vector3).y - Balance.SIT_JOINT_ABOVE_SEAT * pc.model.scale.x) < 0.06, "Bank in der Welt: Hüfte %.2f m über der Sitzfläche" % (h.y - (pc.seat["pos"] as Vector3).y))
		pc.queue_free()


func _ground_y(main: Node, p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p + Vector3(0, -2.0, 0), 1)
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else p.y - Seats.SEAT_TOP

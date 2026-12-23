extends SceneTree
## Prüft das System „Aktionen“ (Auftrag 55, Strang `actions`): Ausrauben, Taschendiebstahl, Schießen aus dem Auto, Werfen, Nahkampf.
## Ohne Bild, endet immer mit quit().
##   godot --headless --path godot --script tools/check_actions.gd
## Teil 1 ist reine Rechnung (`ActionRules`, viele Samen), Teil 2 startet das Spiel mit `--systems=crime,shops,cheats,actions`.

var main: Node
var GS: Node
var EV: Node
var act: Node
var pl
var armory
var PedClass
var ThrowClass
var BalanceClass
var Rules
var failures := 0
var checks := 0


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
	_pure()
	await _scene()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ====================================================================================================== Teil 1: Rechnung

func _pure() -> void:
	PedClass = load("res://scripts/pedestrian.gd")
	ThrowClass = load("res://scripts/actions/throwable.gd")
	BalanceClass = load("res://scripts/balance.gd")
	Rules = load("res://scripts/actions/action_rules.gd")
	var n = 4000
	print("Ausrauben (Rechnung)")
	var lo = 1.0e9
	var hi = -1.0
	var sum = 0.0
	var vals: Array = []
	for i in n:
		var v = Rules.rob_loot(i * 31 + 7)
		lo = minf(lo, v)
		hi = maxf(hi, v)
		sum += v
		vals.append(v)
	vals.sort()
	var median = float(vals[n / 2])
	print("    Beute: klein %d, groß %d, Mittel %.1f, Median %.1f" % [int(lo), int(hi), sum / n, median])
	ok(lo >= ActionsBalance.ROB_MIN - 0.5 and hi <= ActionsBalance.ROB_MAX + 0.5, "Beute liegt zwischen %d und %d €" % [int(ActionsBalance.ROB_MIN), int(ActionsBalance.ROB_MAX)])
	ok(median < sum / n, "viele kleine, wenige große Beträge (Median unter dem Mittel)")
	ok(Rules.rob_loot(777) == Rules.rob_loot(777), "dieselbe Figur hat immer dieselbe Beute")
	var res_plain = 0
	var res_fight = 0
	for i in n:
		if Rules.rob_resists(i * 17 + 3, false):
			res_plain += 1
		if Rules.rob_resists(i * 17 + 3, true):
			res_fight += 1
	var rp = float(res_plain) / n
	var rf = float(res_fight) / n
	print("    Gegenwehr: gewöhnlich %.3f (Soll %.2f), Kämpfer %.3f (Soll %.2f)" % [rp, ActionsBalance.ROB_RESIST_BASE, rf, ActionsBalance.ROB_RESIST_BASE + ActionsBalance.ROB_RESIST_FIGHT_BONUS])
	ok(absf(rp - ActionsBalance.ROB_RESIST_BASE) < 0.025, "Anteil der Gegenwehr bei gewöhnlichen Figuren stimmt (±2,5 %)")
	ok(absf(rf - (ActionsBalance.ROB_RESIST_BASE + ActionsBalance.ROB_RESIST_FIGHT_BONUS)) < 0.03, "Anteil der Gegenwehr bei Kämpfern stimmt (±3 %)")

	print("Taschendiebstahl (Rechnung)")
	var still = 0
	var walk = 0
	var sprint = 0
	var trials = 200
	for i in trials:
		var s = i * 977 + 11
		if Rules.pick_succeeds(s, 0.0, 1.0):
			still += 1
		if Rules.pick_succeeds(s, 1.2, 1.0):
			walk += 1
		if Rules.pick_succeeds(s, 0.0, 6.0):
			sprint += 1
	print("    Erfolg über %d Samen: stehend %d, gehend %d, Spieler rennt %d" % [trials, still, walk, sprint])
	ok(still > trials * 0.5 and still < trials * 0.85, "stehende Figur: Erfolgsrate im erwarteten Bereich (50 bis 85 %%, hier %d %%)" % (still * 100 / trials))
	ok(walk < still, "eine gehende Figur merkt es eher")
	ok(sprint < still, "wer rennt, wird eher erwischt")
	var chances = {}
	for i in 100:
		chances[snappedf(Rules.pick_chance(i * 13 + 1, 0.0, 1.0), 0.01)] = true
	ok(chances.size() > 20, "das Glück ist je Figur verschieden (%d Werte)" % chances.size())
	ok(Rules.pick_chance(5, 0.0, 1.0) == Rules.pick_chance(5, 0.0, 1.0), "dieselbe Figur hat dasselbe Glück")
	var lo2 = 1.0e9
	var hi2 = -1.0
	for i in 500:
		var l = Rules.pick_loot(i * 3 + 1)
		lo2 = minf(lo2, l)
		hi2 = maxf(hi2, l)
	ok(lo2 >= ActionsBalance.PICK_MIN and hi2 <= ActionsBalance.PICK_MAX, "Beute 10 bis 60 € (%d bis %d)" % [int(lo2), int(hi2)])
	# Rücken: die Figur blickt nach +z (yaw 0), der Spieler steht hinter ihr (−z) oder davor (+z)
	ok(Rules.is_behind(0.0, Vector3(0, 0, -1), 60.0), "direkt im Rücken zählt")
	ok(Rules.is_behind(0.0, Vector3(sin(deg_to_rad(40.0)), 0, -cos(deg_to_rad(40.0))), 60.0), "40° neben dem Rücken zählt noch")
	ok(not Rules.is_behind(0.0, Vector3(1, 0, 0), 60.0), "seitlich zählt nicht")
	ok(not Rules.is_behind(0.0, Vector3(0, 0, 1), 60.0), "vor der Figur zählt nicht")
	ok(Rules.is_behind(PI * 0.5, Vector3(-1, 0, 0), 60.0), "gedrehte Figur (yaw 90°): Rücken zeigt nach −x")

	print("Werfen (Rechnung)")
	var s0 = Rules.throw_speed(0.0)
	var s1 = Rules.throw_speed(ActionsBalance.THROW_CHARGE)
	ok(is_equal_approx(s0, ActionsBalance.THROW_SPEED_MIN) and is_equal_approx(s1, ActionsBalance.THROW_SPEED_MAX), "Wurftempo %.1f bis %.1f m/s" % [s0, s1])
	ok(Rules.throw_speed(0.3) > s0 and Rules.throw_speed(0.3) < s1, "längeres Ausholen wirft schneller")
	ok(is_equal_approx(Rules.throw_speed(5.0), s1), "über die Ladezeit hinaus wird es nicht schneller")
	var d_brick = Rules.throw_damage("brick", s1)
	var d_can = Rules.throw_damage("can", s1)
	var d_slow = Rules.throw_damage("bottle", s0)
	var d_fast = Rules.throw_damage("bottle", s1)
	print("    Schaden: Ziegel %.1f, Dose %.1f, Flasche langsam %.1f, schnell %.1f" % [d_brick, d_can, d_slow, d_fast])
	ok(d_brick > d_can and d_fast > d_slow, "Ziegel schlägt Dose, voller Wurf schlägt halben")

	print("Schlag (Rechnung)")
	ok(Rules.heavy_power(0.1) == 0.0, "kurzes Halten ist ein normaler Schlag (Kraft 0)")
	ok(is_equal_approx(Rules.heavy_power(ActionsBalance.HEAVY_MIN_HOLD), 0.2), "ab %.1f s gilt er als schwer (Kraft 0,2)" % ActionsBalance.HEAVY_MIN_HOLD)
	ok(is_equal_approx(Rules.heavy_power(ActionsBalance.HEAVY_MAX_HOLD), 1.0) and is_equal_approx(Rules.heavy_power(3.0), 1.0), "bei %.1f s ist die Kraft voll und wächst nicht weiter" % ActionsBalance.HEAVY_MAX_HOLD)
	var base = BalanceClass.PUNCH_DAMAGE
	var d_norm = Rules.punch_damage(base, 0.0, false)
	var d_heavy = Rules.punch_damage(base, 1.0, false)
	var d_third = Rules.punch_damage(base, 0.0, true)
	var d_mid = Rules.punch_damage(base, Rules.heavy_power(0.55), false)
	print("    Schaden: normal %.1f, mittel %.1f, schwer %.1f, dritter Schlag %.1f" % [d_norm, d_mid, d_heavy, d_third])
	ok(is_equal_approx(d_norm, base) and is_equal_approx(d_heavy, base * ActionsBalance.HEAVY_DAMAGE_MULT), "normal = Grundschaden, voll geladen = Faktor %.1f" % ActionsBalance.HEAVY_DAMAGE_MULT)
	ok(d_mid > d_norm and d_mid < d_heavy, "Kraft steigt mit der Haltedauer in den Schaden ein")
	ok(is_equal_approx(d_third, base * ActionsBalance.COMBO_THIRD_MULT), "dritter Schlag der Kombination ist stärker (×%.1f)" % ActionsBalance.COMBO_THIRD_MULT)
	ok(ActionsBalance.HEAVY_MAX_HOLD > ActionsBalance.HEAVY_MIN_HOLD and ActionsBalance.DODGE_INVULN >= 0.2 and ActionsBalance.DODGE_INVULN <= 0.3, "Stellwerte: Halte-Fenster ok, Ausweichen unverwundbar %.2f s" % ActionsBalance.DODGE_INVULN)
	var bottle = ThrowClass.create("bottle", 0)
	ok(bottle.is_glass() and bottle.collision_layer == 32, "Flasche ist aus Glas, liegt auf der Ebene der Gegenstände")
	bottle.free()


# ====================================================================================================== Teil 2: Spiel

func _look_at(point: Vector3) -> void:
	var d: Vector3 = point - pl.global_position
	pl.rotation.y = atan2(-d.x, -d.z)
	var flat = Vector2(d.x, d.z).length()
	pl.pitch = atan2(d.y - 1.68, flat)
	pl.head.rotation.x = pl.pitch


func _civil() -> Variant:
	for n in get_nodes_in_group("pedestrians"):
		var p = n
		if p != null and p is CharacterBody3D and not p.dead and p.role == "civil" and not p.is_in_group("clerks") and not p.is_protected() \
				and p.collision_layer != 0:              # wer vom vorigen Schritt noch am Boden liegt, ist für Blick und Taste E nicht da
			return p
	return null


## Stellt die nächste Zivilfigur `dist` Meter vor den Spieler (blickt vom Spieler weg, wenn `away`) und lässt sie stehen.
func _victim(dist := 2.0, away := true, freeze := false) -> Variant:
	var p = _civil()
	if p == null:
		return null
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	await frames(2)
	var fwd: Vector3 = -pl.global_transform.basis.z
	p.global_position = pl.global_position + fwd * dist
	p.stand_still(false)
	p._clear_act()
	p.state = PedClass.State.STAND
	p.stand_timer = 1.0e6
	p.watch_player = false
	p.velocity = Vector3.ZERO
	p.set_physics_process(not freeze)             # eingefroren: bleibt genau stehen (Taschendiebstahl, Wurf)
	var yaw = atan2(fwd.x, fwd.z)
	p.look_yaw = yaw if away else yaw + PI
	p.stand_yaw = p.look_yaw
	p.look_yaw_cur = p.look_yaw
	p.rotation.y = p.look_yaw
	await frames(2)
	return p


func _scene() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_actions_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "crime,shops,cheats,actions", "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1"}
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	act = main.systems.get("actions")
	pl = main.player
	ok(act != null and act.enabled, "System actions ist geladen und an")
	if act == null:
		return
	var crime = main.systems.get("crime")
	armory = crime.armory if crime != null else null
	ok(armory != null, "die Waffen (System crime) sind da")
	ok(pl.attack_hooked and InputMap.has_action("dodge") and InputMap.has_action("shove") and InputMap.has_action("drop_item"), "Haken im Spieler gesetzt, Tasten Alt, F, G angemeldet")
	ok((root.get_node("Controls").help_lines as Array).any(func(l: String) -> bool: return l.begins_with("F  Schubsen")), "Tastenhilfe nennt Schubsen")
	GS.invulnerable = false
	GS.add_dirty(0.0)
	await frames(30)

	await _check_lots()
	await _check_rob()
	await _check_pick()
	await _check_throw()
	await _check_melee()
	await _check_driveby()
	await _check_input_flow()
	await _check_cheats_and_save()


func _check_lots() -> void:
	print("Flaschen vor Türen")
	var lots: int = act.throwing.lots_spawned
	var world: int = act.throwing.world_count()
	print("    %d Wurfdinge vor Türen, %d in der Welt" % [lots, world])
	ok(world <= ActionsBalance.THROW_MAX_ITEMS and lots <= ActionsBalance.THROW_LOT_MAX, "wenige und gedeckelt (höchstens %d)" % ActionsBalance.THROW_LOT_MAX)
	var runs: Array = []
	for r in 2:
		act.throwing.reset()
		await frames(3)
		act._lots_done = false
		act._spawn_lots_once()
		var pts: Array = []
		for t in get_nodes_in_group("throwables"):
			pts.append(snappedf((t as Node3D).global_position.x, 0.01))
			pts.append(snappedf((t as Node3D).global_position.z, 0.01))
		runs.append(pts)
	ok(runs[0] == runs[1] and (lots == 0 or not (runs[0] as Array).is_empty()), "Platzierung ist deterministisch (gleiche Orte beim Neuverteilen: %d Werte)" % (runs[0] as Array).size())
	act.throwing.reset()


func _check_rob() -> void:
	print("Ausrauben")
	var rob = act.rob
	armory.give("pistol")
	armory.draw("pistol")
	await frames(2)
	var p = await _victim(2.5, false)
	ok(p != null, "eine Zivilfigur steht vor dem Spieler")
	if p == null:
		return
	_look_at(p.global_position + Vector3(0, 1.4, 0))
	ok(rob.why_not(p) == "not_threatened", "ohne Bedrohung geht es nicht (%s)" % rob.why_not(p))
	p.threaten(pl.global_position)
	await frames(3)
	ok(p.state == PedClass.State.THREAT, "die Figur hebt die Hände")
	_look_at(p.global_position + Vector3(0, 1.4, 0))
	await frames(2)
	ok(rob.why_not(p) == "", "jetzt kann man sie ausrauben")
	var tgt = rob.target()
	ok(tgt == p, "das Fadenkreuz findet die Figur")
	ok(rob.hint() == "E  Ausrauben", "Hinweis: „%s“" % rob.hint())
	var dirty0: float = GS.dirty
	var seen_before: int = EV.count("crime")
	ok(rob.begin(p) and rob.active, "E beginnt den Balken")
	await frames(10)
	ok(rob.active and act.hud_ui.panel.visible, "der Balken läuft und ist zu sehen")
	var s = Rules.seed_of(p)
	var expect_resist = Rules.rob_resists(s, p.temper == "fight", 0)
	var expect_loot = Rules.rob_loot(s, 0)
	await frames(int(ActionsBalance.ROB_TIME * 60.0) + 10)
	ok(not rob.active, "nach %.1f s ist der Ablauf zu Ende" % ActionsBalance.ROB_TIME)
	if expect_resist:
		ok(rob.count_resisted == 1 and GS.dirty == dirty0, "Opfer wehrt sich (fester Wurf): keine Beute")
	else:
		ok(rob.count_ok == 1 and is_equal_approx(GS.dirty - dirty0, float(expect_loot)), "Beute %d € Schwarzgeld gebucht (fester Wurf der Figur)" % expect_loot)
		ok(p.state == PedClass.State.FLEE, "die Figur rennt weg (Zustand %d, Ziel bleibt bedroht? nein)" % p.state)
	ok(EV.count("crime") > seen_before, "Ereignis crime (robbery_ped) gesendet")
	ok(EV.count("robbery_ped") == 1, "Ereignis robbery_ped gesendet")
	ok(rob.is_locked(p) and rob.why_not(p) == "locked", "Zeitsperre je Figur gilt")
	# Gegenwehr-Anteil über viele Figuren (feste Würfe, wie im Spiel)
	var fights = 0
	var total = 600
	for i in total:
		if Rules.rob_resists(i * 101 + 9, i % 4 == 0):
			fights += 1
	var share = float(fights) / total
	var want = ActionsBalance.ROB_RESIST_BASE + ActionsBalance.ROB_RESIST_FIGHT_BONUS * 0.25
	print("    Gegenwehr über %d Figuren (ein Viertel Kämpfer): %.3f (Soll %.3f)" % [total, share, want])
	ok(absf(share - want) < 0.035, "Anteil der Gegenwehr im Spiel liegt beim Sollwert")
	# Verkäufer, Polizisten, Tote und Liegende werden nie ausgeraubt
	var q = _civil()
	if q != null:
		var role0 = q.role
		q.role = "officer"
		ok(rob.why_not(q) == "role", "Polizisten nie")
		q.role = role0
		q.dead = true
		ok(rob.why_not(q) == "dead", "Tote nie")
		q.dead = false
	armory.holster()
	await frames(2)
	# Abbruch: Waffe weg
	var p2 = await _victim(2.5, false)
	if p2 != null:
		armory.give("pistol")
		armory.draw("pistol")
		p2.threaten(pl.global_position)
		await frames(3)
		_look_at(p2.global_position + Vector3(0, 1.4, 0))
		await frames(2)
		if rob.begin(p2):
			await frames(12)
			armory.holster()
			await frames(30)
			ok(not rob.active and rob.count_aborted >= 1, "Waffe wegstecken bricht das Ausrauben ab")
		armory.holster()
		p2.release_threat()


func _check_pick() -> void:
	print("Taschendiebstahl")
	var pick = act.pick
	armory.holster()
	GS.add_dirty(0.0)
	var p = await _victim(0.9, true, true)
	ok(p != null, "eine Figur steht dicht vor dem Spieler, den Rücken zu ihm")
	if p == null:
		return
	_look_at(p.global_position + Vector3(0, 1.0, 0))
	await frames(3)
	print("    Lage vorab: Zustand %d, Abstand %.2f, hinten %s, gesperrt %s, tot %s, Rolle %s" % [p.state, act.flat_dist(p.global_position, pl.global_position), Rules.is_behind(p.look_yaw, pl.global_position - p.global_position, 60.0), pick.is_locked(p), p.dead, p.role])
	ok(pick.can_pick(p), "von hinten, nah genug: Zugriff möglich")
	ok(pick.target() == p and pick.hint().begins_with("E halten"), "Hinweis: „%s“" % pick.hint())
	var front = await _victim(0.9, false)
	if front != null:
		ok(not pick.can_pick(front), "von vorn geht es nicht")
	p = await _victim(0.9, true, true)
	_look_at(p.global_position + Vector3(0, 1.0, 0))
	await frames(3)
	var far_before: float = act.flat_dist(p.global_position, pl.global_position)
	ok(far_before < ActionsBalance.PICK_RANGE + 0.3, "Abstand %.2f m" % far_before)
	var s = Rules.seed_of(p)
	var dirty0: float = GS.dirty
	act.test_hold = true
	print("    Lage: Zustand %d, can_pick %s, locked %s, Waffe %s, Hände %s, Ziel %s" % [p.state, pick.can_pick(p), pick.is_locked(p), pl.weapon_drawn, pl.hands.is_busy(), pick.target()])
	ok(pick.on_interact() and pick.active, "E startet den Balken")
	await frames(20)
	ok(pick.active and act.hud_ui.panel.visible, "Balken läuft (E halten)")
	await frames(int(ActionsBalance.PICK_TIME * 60.0) + 12)
	act.test_hold = false
	print("    Lage danach: aktiv %s, t %.2f, Erfolg %d, erwischt %d, abgebrochen %d, Zustand %d" % [pick.active, pick.t, pick.count_ok, pick.count_fail, pick.count_aborted, p.state])
	ok(not pick.active, "nach %.1f s ist der Versuch entschieden" % ActionsBalance.PICK_TIME)
	var pspeed = Vector2(pl.velocity.x, pl.velocity.z).length()
	var expect = Rules.pick_succeeds(s, p.speed_now, pspeed, 0)
	ok((pick.count_ok == 1) == expect, "Ausgang entspricht dem festen Wurf der Figur (%s)" % ("Beute" if expect else "erwischt"))
	if expect:
		ok(GS.dirty - dirty0 >= ActionsBalance.PICK_MIN and GS.dirty - dirty0 <= ActionsBalance.PICK_MAX, "Beute %d € im Bereich" % int(GS.dirty - dirty0))
		ok(EV.count("pickpocket") == 1, "Ereignis pickpocket gesendet")
	else:
		ok(GS.dirty == dirty0 and EV.count("pickpocket") == 1, "kein Geld, Ereignis gesendet")
	ok(pick.is_locked(p) and not pick.can_pick(p), "Zeitsperre je Figur gilt")
	# Abbruch: E loslassen
	var p2 = await _victim(0.9, true, true)
	if p2 != null:
		_look_at(p2.global_position + Vector3(0, 1.0, 0))
		await frames(3)
		act.test_hold = true
		pick.begin(p2)
		await frames(10)
		act.test_hold = false
		await frames(30)
		ok(not pick.active and pick.count_aborted >= 1, "E loslassen bricht den Taschendiebstahl ab")
	# Zeugen: ein Misserfolg meldet das Verbrechen
	var crimes0: int = EV.count("crime")
	var p3 = await _victim(0.9, true, true)
	if p3 != null:
		pick._noticed(p3, Rules.seed_of(p3), 0)
		ok(EV.count("crime") == crimes0 + 1 and EV.count("ped_cry") >= 1, "Erwischt: Verbrechen `pickpocket` und Hilferuf gemeldet")


func _check_throw() -> void:
	print("Werfen")
	var th = act.throwing
	th.reset()
	armory.holster()
	await frames(45)                    # die Hand ist nach dem Taschendiebstahl wieder frei
	var cap = ActionsBalance.THROW_MAX_ITEMS
	for i in cap + 6:
		th.spawn("bottle", main.spawn_point + Vector3(8.0 + i * 0.1, 0.5, 8.0), Vector3.ZERO, 0)
	await frames(2)
	ok(th.world_count() <= cap, "Deckel: höchstens %d Dinge in der Welt (%d)" % [cap, th.world_count()])
	th.reset()
	await frames(2)
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	await frames(2)
	var fwd: Vector3 = -pl.global_transform.basis.z
	var item = th.spawn("bottle", pl.global_position + fwd * 1.2 + Vector3(0, 0.1, 0), Vector3.ZERO, 0)
	pl.head.rotation.x = -0.6
	pl.pitch = -0.6
	await frames(20)
	_look_at(item.global_position)
	await frames(2)
	ok(item.get_collision_exceptions().has(pl), "der Spieler stößt nicht gegen liegende Dinge (Ausnahme in der Kollision)")
	ok(th.nearest_pickup() == item, "Flasche vor dem Spieler wird gefunden")
	ok(th.hint() == "E  Flasche aufheben", "Hinweis: „%s“" % th.hint())
	ok(th.on_interact() and th.carried == ["bottle"], "E hebt sie auf")
	ok(EV.count("throw_picked") == 1, "Ereignis throw_picked")
	await frames(3)
	# Wurf: Flugbahn
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	var t_slow = th.throw_now(0.0) if th.has_item() else null
	ok(t_slow != null and not th.has_item(), "die Flasche fliegt (Hand ist leer)")
	if t_slow != null:
		var v0: Vector3 = t_slow.linear_velocity
		ok(absf(v0.length() - Rules.throw_speed(0.0)) < 3.0 and v0.y > 0.5, "Anfangstempo %.1f m/s mit Bogen nach oben (y %.1f)" % [v0.length(), v0.y])
		t_slow.queue_free()
	th.carried.append("stone")
	var t_fast = th.throw_now(ActionsBalance.THROW_CHARGE)
	await frames(1)
	var v1: Vector3 = t_fast.linear_velocity if t_fast != null else Vector3.ZERO
	ok(t_fast != null and v1.length() > ActionsBalance.THROW_SPEED_MAX * 0.8, "voller Wurf: %.1f m/s" % v1.length())
	var y0 = t_fast.global_position.y
	var y_max = y0
	for i in 30:
		await physics_frame
		if is_instance_valid(t_fast):
			y_max = maxf(y_max, t_fast.global_position.y)
	ok(y_max > y0 - 0.01, "Flugbahn: erst hoch (Spitze %.2f m über dem Start), dann runter" % (y_max - y0))
	if is_instance_valid(t_fast):
		t_fast.queue_free()
	# Treffer an einer Figur
	var p = await _victim(4.0, false, true)
	if p != null:
		var hp0 = p.health
		th.carried.append("brick")
		_look_at(p.global_position + Vector3(0, 1.3, 0))
		await frames(2)
		var tb = th.throw_now(ActionsBalance.THROW_CHARGE)
		var hit_frames = 0
		var hits_before: int = EV.count("throwable_hit")
		for i in 90:
			await physics_frame
			hit_frames += 1
			if i % 6 == 0 and is_instance_valid(tb):
				print("      Wurf %d: Ziegel %s v %.1f, Figur %s Zustand %d" % [i, tb.global_position.snapped(Vector3(0.01, 0.01, 0.01)), tb.linear_velocity.length(), p.global_position.snapped(Vector3(0.01, 0.01, 0.01)), p.state])
			if p.health < hp0 or EV.count("throwable_hit") > hits_before:
				break
		ok(EV.count("throwable_hit") > hits_before and (p.health < hp0 or p.state != PedClass.State.WANDER), "Treffer an einer Figur nach %d Bildern (Gesundheit %.0f → %.0f)" % [hit_frames, hp0, p.health])
		if tb != null and is_instance_valid(tb):
			tb.queue_free()
	# Glas splittert
	var shat0: int = EV.count("throwable_shattered")
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	await frames(2)
	th.carried.append("bottle")
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	var tg = th.throw_now(ActionsBalance.THROW_CHARGE)
	var shattered = false
	for i in 240:
		await physics_frame
		if EV.count("throwable_shattered") > shat0:
			shattered = true
			break
	ok(shattered, "eine Flasche mit vollem Wurf zersplittert am Aufprall")
	ok(ThrowClass.live_bursts <= 6, "höchstens sechs Scherbenwolken zugleich (%d)" % ThrowClass.live_bursts)
	# Hand: G legt ab
	th.reset()
	th.carried.append("can")
	th.carried.append("bottle")
	ok(th.drop_held() and th.carried == ["can"], "G legt das Ding in der Hand ab")
	await frames(2)
	ok(th.world_count() >= 1, "es liegt wieder in der Welt")
	th.reset()
	if tg != null and is_instance_valid(tg):
		tg.queue_free()


func _check_melee() -> void:
	print("Nahkampf")
	var m = act.melee
	m.reset()
	await frames(5)
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	await frames(3)
	# Ausweichen
	var start: Vector3 = pl.global_position
	var st0: float = m.stamina
	ok(m.dodge(pl.global_transform.basis.x), "Ausweichen nach rechts beginnt")
	ok(pl.invuln_left > 0.2 and pl.invuln_left <= ActionsBalance.DODGE_INVULN + 0.001, "unverwundbar %.2f s" % pl.invuln_left)
	var hp0: float = GS.health
	pl.take_damage(20.0, pl.global_position + Vector3(0, 0, -2))
	ok(is_equal_approx(GS.health, hp0), "ein Treffer im Fenster richtet keinen Schaden an")
	await frames(int(ActionsBalance.DODGE_TIME * 60.0) + 4)
	var moved: float = act.flat_dist(pl.global_position, start)
	print("    Schrittweite %.2f m (Soll %.2f)" % [moved, ActionsBalance.DODGE_DISTANCE])
	ok(moved > ActionsBalance.DODGE_DISTANCE * 0.5 and moved < ActionsBalance.DODGE_DISTANCE * 1.3, "der Schritt ist kurz und schnell")
	ok(m.stamina < st0, "Ausweichen kostet Ausdauer (%.0f → %.0f)" % [st0, m.stamina])
	ok(not m.dodge(pl.global_transform.basis.x), "Abklingzeit sperrt den nächsten Schritt")
	await frames(int((ActionsBalance.DODGE_INVULN - ActionsBalance.DODGE_TIME) * 60.0) + 30)
	ok(pl.invuln_left == 0.0, "nach dem Fenster ist der Schutz weg")
	hp0 = GS.health
	pl.take_damage(10.0, pl.global_position + Vector3(0, 0, -2))
	ok(GS.health < hp0, "danach trifft ein Schlag wieder")
	# Ausdauer leer: kein Ausweichen
	m.stamina = 5.0
	m.dodge_cd = 0.0
	ok(not m.dodge(pl.global_transform.basis.x), "ohne Ausdauer kein Ausweichen")
	m.stamina = ActionsBalance.STAMINA_MAX
	# Schwerer Schlag: Kraft → Schaden an einer Figur
	var p = await _victim(1.1, false)
	if p != null:
		_look_at(p.global_position + Vector3(0, 1.3, 0))
		pl.punch_cooldown = 0.0
		await frames(2)
		var hp_ped = p.health
		var bonus0 = float(m.counts["bonus_damage"])
		ok(m.punch_after(0.8), "schwerer Schlag (0,8 s gehalten) beginnt")
		ok(m.counts["heavy"] == 1 and m.stamina <= ActionsBalance.STAMINA_MAX - ActionsBalance.STAMINA_HEAVY + 0.01, "kostet Ausdauer (%.0f)" % m.stamina)
		await frames(40)
		var lost = hp_ped - p.health
		var bonus = float(m.counts["bonus_damage"]) - bonus0
		var want = BalanceClass.PUNCH_DAMAGE * ActionsBalance.HEAVY_DAMAGE_MULT
		print("    schwerer Schlag: Schaden %.1f (Soll %.1f), Zuschlag %.1f, Zustand %d" % [lost, want, bonus, p.state])
		ok(lost >= want * 0.6 or p.dead or p.state in [PedClass.State.RAGDOLL, PedClass.State.KO, PedClass.State.GETUP], "volle Kraft: viel Schaden oder umgeworfen")
		ok(bonus > 0.0 or p.dead, "Zuschlag über den normalen Schlag hinaus gebucht")
	# Schubsen
	m.stamina = ActionsBalance.STAMINA_MAX
	var q = await _victim(1.2, false)
	if q != null:
		_look_at(q.global_position + Vector3(0, 1.3, 0))
		await frames(2)
		var hq = q.health
		var pos0: Vector3 = q.global_position
		var force = m.shove(q)
		await frames(10)
		ok(force > 0.0 and is_equal_approx(q.health, hq), "Schubsen: Wucht %.1f, kein Schaden" % force)
		ok(act.flat_dist(q.global_position, pos0) > 0.05 or q.state != PedClass.State.STAND, "die Figur wird weggeschoben")
		ok(force < ActionsBalance.SHOVE_RAGDOLL_FROM, "im Stand fällt niemand (Wucht %.1f unter %.1f)" % [force, ActionsBalance.SHOVE_RAGDOLL_FROM])
		ok(m.shove(q) == 0.0, "Abklingzeit sperrt das nächste Schubsen")
	# Ausdauer wächst von selbst nach
	m.stamina = 10.0
	m.shove_cd = 0.0
	await frames(60)
	ok(m.stamina > 25.0, "Ausdauer wächst nach (%.0f)" % m.stamina)
	# Dreierkombination: der dritte Tipp-Schlag ist stärker
	m.reset()
	pl.punch_cooldown = 0.0
	m.combo = 0
	m.combo_t = 0.0
	var third_before = int(m.counts["third"])
	for i in 3:
		pl.punch_cooldown = 0.0
		pl.hands.punch(0)
		m.punch_after(0.0)
		await frames(6)
	ok(int(m.counts["third"]) == third_before + 1, "dritter Schlag innerhalb %.1f s zählt als Kombination" % ActionsBalance.COMBO_WINDOW)


func _check_driveby() -> void:
	print("Schießen aus dem Auto")
	var db = act.driveby
	armory.holster()
	armory.give("pistol")
	var xf = Transform3D(Basis.IDENTITY, main.spawn_point + Vector3(6.0, 0.8, 6.0))
	var v = main.spawn_vehicle("kombi", Color(0.3, 0.3, 0.35), xf)
	await frames(5)
	if v == null:
		ok(false, "Testauto lässt sich nicht bauen")
		return
	main.enter_vehicle(v)
	await frames(5)
	ok(main.player_mode() == "car", "der Spieler sitzt im Auto")
	armory.draw("pistol")
	await frames(3)
	ok(armory.armed() and db.car_ok(), "Pistole bleibt im Auto in der Hand (nicht weggesteckt)")
	await frames(3)
	ok(db.hint().begins_with("Fenster") and act.hud_ui.held_label.visible, "im Auto steht die Zeile „%s“" % db.hint())
	armory.holster()
	armory.give("shotgun")
	armory.draw("shotgun")
	await frames(3)
	ok(not armory.armed(), "Schrotflinte steckt im Auto weg")
	armory.give("knife")
	armory.draw("knife")
	await frames(3)
	ok(not armory.armed(), "Messer steckt im Auto weg")
	armory.holster()
	ok(db.weapon_ok("smg") and db.weapon_ok("revolver") and db.weapon_ok("pistol") and not db.weapon_ok("shotgun"), "erlaubt: Pistole, Revolver, Maschinenpistole")
	# Q im Auto zieht die Pistole
	db.toggle()
	await frames(3)
	ok(armory.armed() and String(armory.current) == "pistol", "Q im Auto zieht die Pistole")
	await frames(40)
	var ammo0: int = armory.mag()
	var shots0: int = EV.count("driveby_shot")
	var fired0: int = EV.count("weapon_fired")
	var res: Dictionary = db.fire()
	ok(armory.mag() == ammo0 - 1 and db.shots == 1, "Schuss zählt: Magazin %d → %d" % [ammo0, armory.mag()])
	ok(EV.count("driveby_shot") == shots0 + 1 and EV.count("weapon_fired") == fired0 + 1, "Ereignisse driveby_shot und weapon_fired (Polizei und Zeugen hören es)")
	ok(String(res.get("kind", "none")) != "vehicle" and armory.shot_exclude.is_empty(), "der Schuss trifft nicht das eigene Auto (Treffer: %s)" % String(res.get("kind", "none")))
	var dir_fwd: Vector3 = db.last_dir
	ok(dir_fwd.length() > 0.99 and absf(db.last_origin.distance_to(db.muzzle_world())) < 0.5, "Strahl geht von der Mündung am Fenster aus")
	# Streuung wächst mit dem Tempo
	var sp0: float = db.spread_deg()
	v.linear_velocity = -v.global_transform.basis.z * 20.0
	await frames(2)
	var sp1: float = db.spread_deg()
	print("    Streuung: Stand %.2f°, 20 m/s %.2f° (Obergrenze %.1f°)" % [sp0, sp1, ActionsBalance.DRIVEBY_MAX_SPREAD])
	ok(sp0 >= ActionsBalance.DRIVEBY_SPREAD - 0.01 and sp1 > sp0 and sp1 <= ActionsBalance.DRIVEBY_MAX_SPREAD, "Streuung im Auto ist höher und wächst mit dem Tempo")
	v.linear_velocity = Vector3.ZERO
	# Streuung statistisch: viele Schüsse, Winkel zur Sollrichtung
	var off_max = 0.0
	var aim = (db.aim_point() - db.muzzle_world()).normalized()
	for i in 60:
		var d = db._spread(aim, sp0)
		off_max = maxf(off_max, rad_to_deg(aim.angle_to(d)))
	ok(off_max <= sp0 + 0.05 and off_max > sp0 * 0.5, "Streuung hält sich an den Kegel (größte Abweichung %.2f° bei %.2f°)" % [off_max, sp0])
	# Munition leer → trocken, kein Schuss
	armory.ammo["pistol"]["mag"] = 0
	armory.cooldown = 0.0
	var s2: int = db.shots
	db.fire()
	ok(db.shots == s2, "leeres Magazin: kein Schuss")
	armory.ammo["pistol"]["mag"] = 12
	# Nachladen im Auto
	armory.ammo["pistol"]["mag"] = 3
	armory.start_reload()
	ok(armory.reload_left > 0.0, "Nachladen geht im Auto")
	armory.reload_left = 0.0
	armory.holster()
	main.exit_vehicle()
	await frames(5)
	ok(main.player_mode() == "", "wieder draußen")
	if is_instance_valid(v):
		v.queue_free()


func _check_cheats_and_save() -> void:
	print("Testmenü und Spielstand")
	var added = {}
	EV.send("cheats_collect", {"add": func(group: String, text: String, _act: Callable, _all := false) -> void: added[text] = group, "place": func(_t: String, _p: Variant) -> void: pass})
	ok(added.has("Wurfflaschen erhalten") and added.has("Passanten-Szene (Opfer vor dir)"), "Testmenü: „Wurfflaschen erhalten“ und „Passanten-Szene“ hängen ein")
	ok(added.get("Wurfflaschen erhalten", "") == "Aktionen", "eigene Gruppe „Aktionen“")
	var msg: String = act.place_victim()
	ok(msg.begins_with("Figur vor dir") or msg.begins_with("Keine Figur"), "Passanten-Szene meldet: %s" % msg.left(40))
	act.rob.locks[12345] = 99999.0
	var data: Dictionary = act._save_section()
	var json = JSON.stringify(data)
	var back: Variant = JSON.parse_string(json)
	ok(back is Dictionary and (back as Dictionary).has("rob") and (back as Dictionary)["rob"]["locks"].has("12345"), "Spielstand-Abschnitt ist JSON (Sperren bleiben)")
	act.rob.locks.clear()
	act._load_section(back)
	ok(act.rob.locks.has(12345) and is_equal_approx(float(act.rob.locks[12345]), 99999.0), "Laden stellt die Sperren wieder her")
	act._reset_section()
	ok(act.rob.locks.is_empty() and act.melee.stamina == ActionsBalance.STAMINA_MAX, "Neues Spiel setzt zurück")
	var st: Dictionary = act.stats()
	ok(st.has("robbed") and st.has("thrown") and st.has("driveby_shots"), "Zähler für die Anzeige vorhanden")


## Die linke Maustaste, wie sie im Spiel ankommt: Tipp schlägt beim Loslassen, Halten gibt den schweren Schlag, mit Ding in der Hand wirft sie.
func _check_input_flow() -> void:
	print("Eingabe (linke Maustaste)")
	act.test_captured = true                       # ohne Fenster lässt sich die Maus nicht erfassen
	var m = act.melee
	var th = act.throwing
	m.reset()
	th.reset()
	armory.holster()
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	await frames(60)
	pl.punch_cooldown = 0.0
	# Tipp
	var heavy0: int = int(m.counts["heavy"])
	var cd0: float = pl.punch_cooldown
	Input.action_press("attack")
	await frames(3)
	var held_during: bool = m.holding
	ok(held_during, "Maustaste gedrückt: das System hält den Schlag zurück (kein Schlag beim Drücken)")
	ok(pl.punch_cooldown <= 0.0, "…der Spieler schlägt noch nicht von selbst (Haken attack_hooked)")
	Input.action_release("attack")
	await frames(3)
	ok(not m.holding and pl.punch_cooldown > 0.0, "losgelassen: ein normaler Schlag beginnt (Abklingzeit %.2f)" % pl.punch_cooldown)
	ok(int(m.counts["heavy"]) == heavy0, "kurzer Tipp ist kein schwerer Schlag")
	await frames(60)
	# Halten
	pl.punch_cooldown = 0.0
	Input.action_press("attack")
	await frames(int((ActionsBalance.HEAVY_MAX_HOLD + 0.1) * 60.0))
	var bar_shown: bool = act.hud_ui.panel.visible
	Input.action_release("attack")
	await frames(3)
	ok(int(m.counts["heavy"]) == heavy0 + 1, "gehalten und losgelassen: schwerer Schlag (%d)" % int(m.counts["heavy"]))
	ok(bar_shown, "während des Haltens zeigt der Balken „Schwerer Schlag“")
	await frames(90)
	# Ding in der Hand: Maustaste wirft
	th.carried.append("can")
	th._refresh_held()
	var thrown0: int = th.thrown_total
	Input.action_press("attack")
	await frames(20)
	var charging: bool = th.charging
	Input.action_release("attack")
	await frames(3 if pl.hands.motion == null else 14)             # Auftrag 59: Das Ding verlässt die Hand im Bild des Loslassens (0,14 s), nicht beim Tastendruck
	ok(charging, "mit Ding in der Hand holt die Maustaste aus (Balken Wurf)")
	ok(th.thrown_total == thrown0 + 1 and not th.has_item(), "losgelassen: das Ding fliegt")
	await frames(30)
	th.reset()
	Input.action_release("attack")
	# Taste E (Ereignis wie vom Spiel: über `_unhandled_input` des Systems)
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	act.pick.locks.clear()
	act.rob.locks.clear()
	var v = await _victim(0.9, true, true)
	if v != null:
		_look_at(v.global_position + Vector3(0, 1.0, 0))
		await frames(3)
		act._unhandled_input(ev)
		ok(act.pick.active and act.pick.ped == v, "E im Rücken einer Figur beginnt den Taschendiebstahl")
		act.pick.abort()
		await frames(2)
		armory.give("pistol")
		armory.draw("pistol")
		v.threaten(pl.global_position)
		await frames(3)
		_look_at(v.global_position + Vector3(0, 1.4, 0))
		await frames(2)
		act._unhandled_input(ev)
		ok(act.rob.active and act.rob.ped == v, "E mit Waffe auf eine bedrohte Figur beginnt das Ausrauben")
		act.rob.abort()
		armory.holster()
		v.release_threat()
		v.set_physics_process(true)
	if v != null:
		v.global_position += Vector3(12.0, 0.0, 0.0)          # aus dem Weg
	armory.holster()
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	pl.pitch = 0.0
	await frames(30)
	var bottle = act.throwing.spawn("bottle", pl.global_position + (-pl.global_transform.basis.z) * 1.2 + Vector3(0, 0.1, 0), Vector3.ZERO, 0)
	await frames(30)
	_look_at(bottle.global_position)
	await frames(2)
	act._unhandled_input(ev)
	ok(act.throwing.has_item(), "E vor einer Flasche hebt sie auf")
	th.reset()
	act.test_captured = false

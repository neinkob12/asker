extends SceneTree
## Randfälle des Systems „Aktionen“ (Auftrag 55, Strang `actions`, Prüfer): freigegebene Figuren mitten im Ablauf, Pause beim Ausholen,
## Neues Spiel mit Ding in der Hand, Spielstand mit großen Samen, Spiel ohne `actions`, nur mit `actions`, mit `--actions=0`.
## Ohne Bild, endet immer mit quit().
##   godot --headless --path godot --script tools/check_actions_edge.gd

var main: Node
var GS: Node
var EV: Node
var act: Node
var pl
var PedClass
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
	PedClass = load("res://scripts/pedestrian.gd")
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_actions_edge_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	await _with_actions()
	await _only_actions()
	await _without_actions()
	await _switched_off()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _start(args: Dictionary) -> void:
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = args
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	pl = main.player
	act = main.systems.get("actions")
	await frames(20)


func _stop() -> void:
	main.queue_free()
	await frames(3)


func _civil() -> Variant:
	for n in get_nodes_in_group("pedestrians"):
		var p = n
		if p != null and p is CharacterBody3D and not p.dead and p.role == "civil" and not p.is_in_group("clerks") and not p.is_protected():
			return p
	return null


func _victim(dist := 2.0) -> Variant:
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
	var yaw = atan2(fwd.x, fwd.z)
	p.look_yaw = yaw
	p.stand_yaw = yaw
	p.look_yaw_cur = yaw
	p.rotation.y = yaw
	await frames(2)
	return p


# ====================================================================================================== alles an

func _with_actions() -> void:
	print("Spiel mit allen Systemen")
	await _start({"systems": "all", "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1"})
	ok(act != null and act.enabled, "System actions läuft mit allen anderen Systemen")
	if act == null:
		return
	GS.invulnerable = true

	# Figur wird mitten im Taschendiebstahl freigegeben (das Streaming räumt Figuren weg)
	var p = await _victim(1.0)
	if p != null:
		act.pick.begin(p)
		act.test_hold = true
		await frames(5)
		p.free()
		await frames(40)
		act.test_hold = false
		ok(not act.pick.active, "Taschendiebstahl: freigegebene Figur beendet den Ablauf ohne Fehler")
		ok(not act.hud_ui.panel.visible, "Balken ist aus")
	# … und mitten im Ausrauben
	var q = await _victim(2.5)
	if q != null:
		var crime = main.systems.get("crime")
		if crime != null:
			crime.armory.give("pistol")
			crime.armory.draw("pistol")
		q.threaten(pl.global_position)
		await frames(3)
		ok(act.rob.begin(q), "Ausrauben beginnt")
		await frames(5)
		q.free()
		await frames(40)
		ok(not act.rob.active, "Ausrauben: freigegebene Figur beendet den Ablauf ohne Fehler")
		if crime != null:
			crime.armory.holster()

	# Blende (Ladentür) mitten im Ausholen: der Balken „Schwerer Schlag“ bleibt nicht stehen
	await frames(60)
	act.melee.stamina = ActionsBalance.STAMINA_MAX
	act.test_attack = true
	act.test_captured = true
	act.melee.holding = true
	act.melee.hold_t = 0.6
	await frames(3)
	ok(act.hud_ui.panel.visible, "Balken „Schwerer Schlag“ ist beim Halten zu sehen")
	main.busy_scene = true
	await frames(5)
	main.busy_scene = false
	act.test_attack = false
	act.test_captured = false
	ok(not act.melee.holding and not act.hud_ui.panel.visible, "Blende beendet das Ausholen und blendet den Balken aus")
	# Pause beim Ausholen: danach schlägt und wirft niemand von selbst
	await frames(5)
	var punches0: int = int(act.melee.counts["heavy"])
	act.melee.holding = true
	act.melee.hold_t = 0.6
	act.test_captured = true
	act.test_attack = false
	paused = true
	await process_frame
	await process_frame
	paused = false
	await frames(5)
	act.test_captured = false
	ok(not act.melee.holding, "Pause beim Ausholen bricht den Schlag ab")
	ok(int(act.melee.counts["heavy"]) == punches0, "kein schwerer Schlag nach der Pause (%d)" % int(act.melee.counts["heavy"]))
	act.throwing.carried.append("bottle")
	act.throwing._refresh_held()
	act.throwing.charging = true
	act.throwing.charge_t = 0.4
	var thrown0: int = act.throwing.thrown_total
	paused = true
	await process_frame
	await process_frame
	paused = false
	await frames(5)
	ok(not act.throwing.charging and act.throwing.thrown_total == thrown0, "Pause beim Ausholen bricht den Wurf ab, die Flasche bleibt in der Hand")
	ok(act.throwing.has_item(), "Flasche noch in der Hand")

	# Neues Spiel mit Ding in der Hand: nichts bleibt hängen
	var held_nodes = 0
	for n in get_nodes_in_group("throwables"):
		held_nodes += 1
	act.throwing.carried.append("brick")
	act.throwing._refresh_held()
	GS.new_game()
	await frames(10)
	ok(not act.throwing.has_item(), "Neues Spiel: nichts mehr in der Hand")
	ok(not act.throwing.charging and not act.melee.holding and not act.rob.active and not act.pick.active, "Neues Spiel: kein Ablauf hängt")
	ok(pl.invuln_left == 0.0, "Neues Spiel: keine Unverwundbarkeit übrig")
	await frames(10)
	ok(act.throwing.world_count() <= ActionsBalance.THROW_MAX_ITEMS, "Neues Spiel: Wurfdinge gedeckelt (%d)" % act.throwing.world_count())

	# Spielstand mit riesigen Samen (64 Bit) übersteht JSON
	act.rob.locks.clear()
	act.rob.locks[9223372036854775807] = act.rob.now_hours() + 2.0
	act.rob.locks[-9223372036854775807] = act.rob.now_hours() + 3.0
	act.pick.locks[123456789012345678] = act.rob.now_hours() + 2.0
	var data: Dictionary = act._save_section()
	var back: Variant = JSON.parse_string(JSON.stringify(data))
	ok(back is Dictionary, "Abschnitt lässt sich als JSON schreiben und lesen")
	act.rob.locks.clear()
	act.pick.locks.clear()
	act._load_section(back)
	ok(act.rob.locks.has(9223372036854775807) and act.rob.locks.has(-9223372036854775807) and act.pick.locks.has(123456789012345678), "Sperren mit 64-Bit-Samen kommen unverändert zurück")
	act._load_section({})
	act._load_section({"rob": 5, "pick": "x", "stamina": "viel"})
	ok(is_finite(act.melee.stamina) and act.melee.stamina >= 0.0, "kaputter Abschnitt wirft nichts (Ausdauer %.1f)" % act.melee.stamina)
	act._load_section({"stamina": 1.0e30})
	ok(act.melee.stamina <= ActionsBalance.STAMINA_MAX, "Ausdauer aus dem Spielstand ist begrenzt")

	# Wurf: Ding fliegt weit weg und ins Leere, stirbt nach der Lebenszeit
	act.throwing.carried.append("stone")
	var t = act.throwing.throw_now(0.7)
	ok(t != null and is_finite(t.linear_velocity.x) and is_finite(t.linear_velocity.y), "Wurf: endliche Geschwindigkeit")
	t.age = ActionsBalance.THROW_LIFETIME + 1.0
	await frames(3)
	ok(not is_instance_valid(t) or t.is_queued_for_deletion(), "geworfenes Ding verschwindet nach der Lebenszeit")
	# Deckel unter Druck: viel mehr spawnen als erlaubt
	for i in 40:
		act.throwing.spawn("bottle", pl.global_position + Vector3(0, 2.0, -3.0), Vector3.ZERO)
	await frames(3)
	ok(act.throwing.world_count() <= ActionsBalance.THROW_MAX_ITEMS + 2, "Deckel hält bei 40 Aufrufen (%d)" % act.throwing.world_count())
	# Kombination zählt nur ausgeführte Schläge: Versuche im Cooldown verbrauchen den dritten Schlag nicht
	act.melee.reset()
	act.melee.counts["third"] = 0
	pl.punch_cooldown = 0.0
	ok(act.melee.punch_after(0.0) and act.melee.combo == 1, "erster Schlag der Kombination zählt (%d)" % act.melee.combo)
	pl.punch_cooldown = 0.5
	ok(not act.melee.punch_after(0.0) and not act.melee.punch_after(0.0) and act.melee.combo == 1, "Schläge im Cooldown zählen nicht mit (%d)" % act.melee.combo)
	pl.punch_cooldown = 0.0
	act.melee.punch_after(0.0)
	pl.punch_cooldown = 0.0
	act.melee.punch_after(0.0)
	ok(int(act.melee.counts["third"]) == 1 and act.melee.combo == 0, "der dritte ausgeführte Schlag ist stärker, danach beginnt die Kombination neu")
	# Wurf an Hein (geschützt): kein Schaden
	var hein: Variant = null
	for n in get_nodes_in_group("dealer"):
		if n is CharacterBody3D and n.has_method("is_protected"):
			hein = n
			break
	if hein != null:
		var hp: float = hein.health
		var tb = act.throwing.spawn("brick", hein.global_position + Vector3(0, 1.5, 0), Vector3.ZERO)
		tb.thrown = true
		tb._hit_ped(hein, 15.0)
		ok(hein.health == hp, "Wurf an Hein macht keinen Schaden (%.1f)" % hein.health)
	else:
		print("    (Hein nicht als Figur gefunden: Prüfung übersprungen)")
	# Schubsen von Nichts, von freigegebener Figur
	ok(act.melee.shove(null) == 0.0, "Schubsen ohne Ziel tut nichts")
	# Ausweichen ohne Richtung
	ok(not act.melee.dodge(Vector3.ZERO), "Ausweichen ohne Richtung geht nicht")
	await _stop()


# ====================================================================================================== nur actions

func _only_actions() -> void:
	print("Spiel nur mit actions (keine anderen Systeme)")
	await _start({"systems": "actions", "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1"})
	ok(act != null and act.enabled, "System läuft allein")
	if act == null:
		return
	ok(act.driveby.armory == null and act.driveby.hint() == "" and not act.driveby.car_ok(), "ohne Waffen-System tut das Schießen aus dem Auto nichts")
	ok(act.throwing.spawn_lots() == 0, "ohne Läden keine Flaschen vor Türen")
	var p = await _victim(2.0)
	if p != null:
		ok(act.rob.hint() == "", "ohne Waffe kein Hinweis zum Ausrauben")
	act.throwing.carried.append("can")
	var t = act.throwing.throw_now(0.3)
	await frames(30)
	ok(t != null, "Werfen geht allein")
	var cheats: Array = []
	act._on_cheats_collect({"add": func(_g: String, l: String, _f: Callable) -> void: cheats.append(l)})
	ok(cheats.size() >= 3, "Testmenü-Einträge kommen auch allein (%d)" % cheats.size())
	var v = main.spawn_vehicle("kombi", Color(0.3, 0.3, 0.35), Transform3D(Basis.IDENTITY, main.spawn_point + Vector3(6.0, 0.8, 6.0)))
	await frames(5)
	if v != null:
		main.enter_vehicle(v)
		await frames(30)
		ok(main.player_mode() == "car", "im Auto ohne Waffen-System läuft alles weiter")
		main.exit_vehicle()
		await frames(5)
	await _stop()


# ====================================================================================================== ohne actions

func _without_actions() -> void:
	print("Spiel ohne actions (--systems=none)")
	await _start({"systems": "none", "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1"})
	ok(main.systems.get("actions") == null, "System fehlt")
	ok(not pl.attack_hooked and pl.invuln_left == 0.0, "Spieler-Haken sind aus")
	ok(not InputMap.has_action("dodge") or InputMap.action_get_events("dodge").size() >= 0, "Tasten angemeldet oder nicht: kein Absturz")
	pl.punch_cooldown = 0.0
	ok(pl.punch_now(), "Schlag geht wie vorher")
	await frames(30)
	var hp0: float = GS.health
	GS.invulnerable = false
	pl.take_damage(5.0, pl.global_position + Vector3(0, 0, -1))
	ok(GS.health < hp0 or GS.invulnerable, "Schaden wirkt ohne das System")
	await _stop()


func _switched_off() -> void:
	print("Spiel mit --actions=0")
	await _start({"systems": "all", "actions": "0", "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1"})
	ok(act != null and not act.enabled, "System geladen, aber aus")
	if act != null:
		ok(not pl.attack_hooked, "Haken im Spieler aus: die Faust schlägt wie vorher")
		await frames(60)
		ok(pl.invuln_left == 0.0, "keine Unverwundbarkeit")
		var crime = main.systems.get("crime")
		if crime != null:
			var v = main.spawn_vehicle("kombi", Color(0.3, 0.3, 0.35), Transform3D(Basis.IDENTITY, main.spawn_point + Vector3(6.0, 0.8, 6.0)))
			await frames(5)
			if v != null:
				crime.armory.give("pistol")
				main.enter_vehicle(v)
				crime.armory.draw("pistol")
				await frames(5)
				ok(not crime.armory.armed(), "im Auto steckt die Waffe weg wie vorher (System aus)")
				main.exit_vehicle()
	await _stop()

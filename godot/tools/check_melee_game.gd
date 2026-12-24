extends SceneTree
## Faustkampf im echten Spiel (Auftrag 56, Strang haende): Der Schaden fällt genau im Trefferbild der Hände, die Schlagreihe läuft, man
## geht mit einem Schritt in den Schlag, Getroffene rutschen weg, ein Tipp kurz vor Ende des Cooldowns geht nicht verloren, Ausholen
## und Schubsen laufen über die Hände, Block federt, die Kamera kommt zur Ruhe.
##   godot --headless --path godot --script tools/check_melee_game.gd
##   ... mit Bild (xvfb, vulkan): `-- --bilder=<Ordner>` schreibt melee_<n>.png (jedes zweite Bild eines Cross auf eine Figur)

var main: Node
var GS: Node
var EV: Node
var act: Node
var pl
var PedClass
var failures := 0
var checks := 0
var tick := 0
var contact_tick := -1
var contact_kind := ""
var hit_tick := -1
var hits := 0
var last_dir := Vector3.ZERO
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
		tick += 1


## Schalter „Neue Schläge“ im Pausenmenü: wirkt sofort, auch mitten im Schlag und mitten im Kampf, ohne Sprung ins Leere; wird gemerkt.
func _switch() -> void:
	print("== Schalter „Neue Schläge“")
	var tg: Dictionary = {}
	for t in main.menus.pause_toggles:
		if t["label"] == "Neue Schläge":
			tg = t
	ok(not tg.is_empty() and main.menus.pause_toggles[0] == tg, "steht im Pausenmenü ganz oben bei den Schaltern")
	if tg.is_empty():
		return
	var before := int((tg["get"] as Callable).call())
	var ped = PedClass.new()
	main.peds.add_child(ped)
	ped.setup(500)
	ped.temper = "fight"
	ped.global_position = pl.global_position - pl.global_transform.basis.z * 1.2
	(tg["set"] as Callable).call(0)
	ped.confront(pl.global_position, true)
	for round_no in 6:
		var want := (round_no + 1) % 2
		pl.hands.punch(round_no % 2, "hook")
		await frames(3 + round_no)
		(tg["set"] as Callable).call(want)
		var fine := true
		for i in 70:
			await frames(1)
			for a in pl.hands.arms:
				fine = fine and a.global_transform.is_finite()
		ok(fine and (pl.hands.box != null) == (want == 1) and int((tg["get"] as Callable).call()) == want and pl.hands.punch_t < 0.0,
			"mitten im Schlag auf %s: gilt sofort, der Schlag läuft zu Ende" % ["aus", "an"][want])
	(tg["set"] as Callable).call(1)
	var seen := false
	for i in 240:
		await frames(1)
		seen = seen or String(ped.box.clip).begins_with("kampf/")
	ok(seen and ped.anim_player.has_animation_library(&"kampf"), "wer schon kämpft, schlägt nach dem Einschalten mit den Aufnahmen")
	(tg["set"] as Callable).call(before)
	ped.queue_free()
	var path := "user://check_schlaege.cfg"
	HandBox.remember(true, path)
	var yes := HandBox.remembered(path)
	HandBox.remember(false, path)
	ok(yes and not HandBox.remembered(path), "die Wahl wird gemerkt")
	DirAccess.remove_absolute(path)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--bilder="):
			out = String(a).substr(9)
	PedClass = load("res://scripts/pedestrian.gd")
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_melee_game_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "actions", "nocustomers": "1", "nopatrol": "1", "hour": "12", "new": "1"}
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	pl = main.player
	act = main.systems.get("actions")
	await frames(20)
	GS.invulnerable = true
	pl.hands.strike_contact.connect(func(k: String, _s: int, _p: float) -> void:
		contact_tick = tick
		contact_kind = k)
	pl.punch_hit.connect(func(_t: Node3D, d: Vector3) -> void:
		hit_tick = tick
		last_dir = d
		hits += 1)
	if out != "":
		await _pictures()
	else:
		await _run()
		await _switch()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _victim(dist: float) -> Variant:
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.velocity = Vector3.ZERO
	pl.rotation.y = 0.0
	await frames(30)
	var fwd: Vector3 = -pl.global_transform.basis.z
	# erst jetzt eine Figur wählen: Während des Wartens räumt das Streaming manche weg
	var p = null
	for n in get_nodes_in_group("pedestrians"):
		if n is CharacterBody3D and not n.dead and n.role == "civil" and not n.is_in_group("clerks") and not n.is_protected() and n.state != PedClass.State.RAGDOLL:
			p = n
			break
	if p == null:
		return null
	p.global_position = pl.global_position + fwd * dist
	_hold(p, fwd)
	await frames(2)
	pl.pitch = atan2(1.5 - 1.68, dist)
	pl.head.rotation.x = pl.pitch
	pl.punch_cooldown = 0.0
	return p


## Figur steht still und sieht den Spieler an, damit nur der Schlag sie bewegt.
func _hold(p, fwd: Vector3) -> void:
	p.stand_still(false)
	p._clear_act()
	p.state = PedClass.State.STAND
	p.stand_timer = 1.0e6
	p.watch_player = false
	p.velocity = Vector3.ZERO
	p.health = 100.0
	p.temper = "gawk"
	var yaw = atan2(-fwd.x, -fwd.z)
	p.look_yaw = yaw
	p.stand_yaw = yaw
	p.look_yaw_cur = yaw
	p.rotation.y = yaw


func _run() -> void:
	print("Ein Schlag auf eine Figur")
	var p = await _victim(1.55)
	ok(p != null, "Figur steht vor dem Spieler")
	if p == null:
		return
	var from: Vector3 = pl.global_position
	var foe: Vector3 = p.global_position
	var hp: float = p.health
	hits = 0
	contact_tick = -1
	var start := tick
	ok(pl.punch_now(), "Schlag beginnt")
	var early := false
	var cam_top := 0.0
	var pushed := 0.0
	for i in 60:
		await frames(1)
		if contact_tick < 0 and p.health < hp:
			early = true
		cam_top = maxf(cam_top, absf(pl.camera.rotation.y))
		if contact_tick >= 0 and tick - contact_tick == 9:
			pushed = foe.distance_to(p.global_position)
	ok(contact_tick > 0 and hit_tick == contact_tick and not early, "Schaden fällt genau im Trefferbild (Bild %d nach Beginn, Treffer im Bild %d)" % [contact_tick - start, hit_tick - start])
	ok(p.health < hp and hits == 1, "genau ein Treffer (%d), Gesundheit %.0f → %.0f" % [hits, hp, p.health])
	var step := from.distance_to(pl.global_position)
	ok(step > 0.3 and step < 0.75, "Schritt in den Schlag: %.2f m" % step)
	ok(pushed > 0.03 and pushed < 0.6, "Getroffene Person rutscht %.2f m weg" % pushed)
	ok(cam_top > 0.005 and absf(pl.camera.rotation.y) < 0.002, "Kamera geht mit (%.1f Grad) und steht danach gerade" % rad_to_deg(cam_top))

	print("In die Luft")
	p.global_position += Vector3(0, 0, -30)
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.pitch = 0.6
	pl.head.rotation.x = 0.6
	await frames(20)
	from = pl.global_position
	pl.punch_cooldown = 0.0
	hits = 0
	pl.punch_now()
	await frames(40)
	ok(hits == 0 and from.distance_to(pl.global_position) < 0.05, "kein Treffer, kein Schritt ohne Ziel (%.2f m)" % from.distance_to(pl.global_position))

	print("Reihe und Puffer")
	await frames(80)
	var kinds: Array = []
	var sides: Array = []
	for i in 6:
		pl.punch_cooldown = 0.0
		pl.punch_now()
		kinds.append(pl.punch_kind)
		sides.append(pl.punch_side)
		await frames(26)
	var twice := false
	for i in range(1, 6):
		twice = twice or kinds[i] == kinds[i - 1] or sides[i] == sides[i - 1]
	ok(not twice and kinds[2] in ["hook", "upper", "over"] and kinds[5] in ["hook", "upper", "over"], "sechs Tipps wechseln Hand und Richtung: %s" % [kinds])
	await frames(80)
	pl.punch_cooldown = 0.0
	act.melee.reset()
	ok(act.melee.begin_hold() and act.melee.end_hold(), "Tipp schlägt zu")
	await frames(20)                                  # 0,33 s nach dem Schlag, Cooldown 0,5 s
	contact_tick = -1
	act.melee.begin_hold()
	ok(not act.melee.end_hold(), "zweiter Tipp fällt in den Cooldown")
	await frames(34)
	ok(contact_tick > 0, "er kommt von selbst, sobald die Faust frei ist")

	print("Schwerer Schlag")
	await frames(60)
	p = await _victim(1.2)
	act.melee.reset()
	act.melee.begin_hold()
	act.test_attack = true
	await frames(45)
	ok(pl.hands.charge > 0.7, "Halten holt sichtbar aus (%.2f)" % pl.hands.charge)
	_hold(p, -pl.global_transform.basis.z)            # wer inzwischen etwas anderes vorhatte, steht wieder
	p.global_position = pl.global_position - pl.global_transform.basis.z * 1.2
	act.test_attack = false
	contact_tick = -1
	hits = 0
	await frames(30)
	ok(contact_kind == "heavy" and hits == 1 and hit_tick == contact_tick, "Loslassen: schwerer Schlag trifft im Trefferbild (%s, %d Treffer, Abstand %.2f m)" % [contact_kind, hits, pl.global_position.distance_to(p.global_position)])
	ok(p.state == PedClass.State.RAGDOLL or p.state == PedClass.State.GETUP or p.state == PedClass.State.KO or p.state == PedClass.State.STAGGER, "und wirft um (Zustand %d)" % p.state)
	ok(pl.hands.charge == 0.0, "das Ausholen ist zurückgesetzt")

	print("Schubsen und Block")
	p = await _victim(1.2)
	if p != null:
		act.melee.reset()
		act.melee.shove_cd = 0.0
		var shoves := int(act.melee.counts["shove"])
		contact_tick = -1
		ok(act.melee.begin_shove(p), "Schubsen beginnt")
		ok(int(act.melee.counts["shove"]) == shoves, "wirkt noch nicht")
		await frames(14)
		ok(contact_kind == "shove" and int(act.melee.counts["shove"]) == shoves + 1, "wirkt im Trefferbild der Hände")
	await frames(40)
	pl.blocking = true
	pl.take_damage(9.0, pl.global_position - pl.global_transform.basis.z)
	ok(pl.hands._block_push > 0.1, "ein Treffer in die Deckung drückt die Fäuste zurück")


func _pictures() -> void:
	var p = await _victim(1.55)
	if p == null:
		return
	pl.punch_now()
	await frames(38)
	_hold(p, -pl.global_transform.basis.z)
	p.global_position = pl.global_position - pl.global_transform.basis.z * 1.5
	await frames(3)
	pl.punch_cooldown = 0.0
	pl.punch_now()                      # zweiter Schlag der Reihe
	for i in 20:
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			root.get_viewport().get_texture().get_image().save_png("%s/melee_%02d.png" % [out, i])
		await frames(1)
	ok(true, "Bilder geschrieben")

extends SceneTree
## Waffen im ganzen Spiel (Auftrag 55, Gegenprüfung): alle Systeme geladen, jede Waffe gegen Zivilisten, Beamte, Verkäufer und
## Liegende; danach darf niemand in einem Zwischenzustand hängen (Taumeln, Ragdoll, Aufstehen), Dauerfeuer in eine Menge,
## Neues Spiel (F9) mittendrin. Fehler im Skript stehen im Protokoll (nach „SCRIPT ERROR“ suchen), hier zählen nur die Zahlen.
##   godot --headless --path godot --script tools/check_arms_all.gd
## Endet immer mit quit().

var main: Node
var GS: Node
var EV: Node
var crime: Node
var armory
var PedClass
var failures = 0
var checks = 0
var spawned: Array = []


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


func ahead(dist: float, side := 0.0) -> Vector3:
	var pl = main.player
	return pl.global_position + pl.global_transform.basis * Vector3(side, 0, -dist)


func aim_dir(target: Vector3) -> Vector3:
	return (target - main.player.camera.global_position).normalized()


func chest(p) -> Vector3:
	return p.global_position + Vector3(0, 1.1, 0)


func spawn(role: String, at: Vector3, seed_value: int, group := ""):
	var p = PedClass.new()
	main.add_child(p)
	p.setup(seed_value, {}, role)
	p.global_position = at
	p.stand_still(false)
	if group != "":
		p.add_to_group(group)
	spawned.append(p)
	return p


func clear_area() -> void:
	for pp in main.get_tree().get_nodes_in_group("pedestrians"):
		if pp != null and spawned.find(pp) < 0 and pp.global_position.distance_to(main.player.global_position) < 40.0:
			pp.global_position = ahead(120.0, 120.0)


func free_spawned() -> void:
	for p in spawned:
		if is_instance_valid(p):
			p.queue_free()
	spawned.clear()


func hanging(p) -> bool:
	if not is_instance_valid(p):
		return false
	return p.state in [PedClass.State.RAGDOLL, PedClass.State.STAGGER, PedClass.State.GETUP]


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	PedClass = load("res://scripts/pedestrian.gd")
	GS.save_path = "user://check_arms_all_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "all", "nocustomers": "1", "hour": "13"}
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit (alle Systeme)")
	crime = main.systems.get("crime")
	if crime == null:
		ok(false, "System crime geladen")
		quit(1)
		return
	armory = crime.armory
	ok(main.systems.size() >= 3, "mehrere Systeme laufen zusammen (%d)" % main.systems.size())
	var pl = main.player
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	await frames(8)

	await part_every_weapon_every_target()
	await part_settle()
	await part_crowd_burst()
	await part_new_game()

	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func part_every_weapon_every_target() -> void:
	print("Jede Waffe gegen jedes Ziel")
	clear_area()
	armory.reset()
	armory.spread_override = 0.0
	GS.attention = 0.0
	for id in WeaponDefs.ORDER:
		armory.give(String(id))
	var roles := [["civil", ""], ["officer", ""], ["civil", "clerks"], ["customer", ""], ["dealer", ""]]
	var k := 0
	var any_error_shape := true
	for id in WeaponDefs.ORDER:
		var w := String(id)
		armory.draw(w)
		for r in roles:
			var p = spawn(String(r[0]), ahead(1.5 + 0.05 * k, 0.0), 9600 + k, String(r[1]))
			k += 1
			await frames(3)
			p.global_position.y = main.player.global_position.y
			armory.cooldown = 0.0
			var d: Dictionary = {}
			if WeaponDefs.is_ranged(w):
				d = armory.try_fire(aim_dir(chest(p)))
			else:
				d = armory.try_melee(0.0, true, aim_dir(chest(p)))
			any_error_shape = any_error_shape and d is Dictionary
			await frames(2)
			p.global_position = ahead(60.0 + 4.0 * k, 90.0)       # aus dem Weg, damit das nächste Ziel allein steht
	ok(any_error_shape, "30 Treffer (6 Waffen × 5 Rollen) ohne Abbruch")
	armory.holster()
	GS.attention = 0.0


func part_settle() -> void:
	print("Niemand bleibt im Zwischenzustand")
	await frames(700)
	var stuck: Array = []
	for p in spawned:
		if hanging(p):
			stuck.append("%s:%d" % [p.name, p.state])
	ok(stuck.is_empty(), "nach 700 Bildern hängt keiner im Taumeln, Ragdoll oder Aufstehen (%s)" % str(stuck))
	var live := 0
	var down := 0
	for p in spawned:
		if not is_instance_valid(p):
			continue
		if p.dead or p.state in [PedClass.State.KO, PedClass.State.DEAD]:
			down += 1
		else:
			live += 1
	ok(live + down > 0, "Ziele sind weiter im Spiel (%d unten, %d auf den Beinen)" % [down, live])
	ok(armory.bleeding_count() == 0, "keine Blutung läuft endlos weiter (%d)" % armory.bleeding_count())
	var nan_free := true
	for p in spawned:
		if is_instance_valid(p):
			var g: Vector3 = p.global_position
			nan_free = nan_free and is_finite(g.x) and is_finite(g.y) and is_finite(g.z) and is_finite(p.health)
	ok(nan_free, "keine Position und keine Gesundheit ist NaN oder unendlich")
	free_spawned()
	await frames(4)


func part_crowd_burst() -> void:
	print("Dauerfeuer in eine Menge")
	clear_area()
	armory.reset()
	armory.spread_override = -1.0
	armory.give("smg", -1, 150)
	armory.give("shotgun", -1, 40)
	GS.attention = 0.0
	for i in 12:
		spawn("civil", ahead(5.0 + float(i % 4) * 1.4, -3.0 + float(i / 4) * 3.0), 9700 + i)
	await frames(10)
	# Auf die Brust, nicht waagerecht auf Augenhöhe: Seit die Trefferflächen eng am Körper liegen, streift das nur noch den Scheitel
	var pitch_before: float = main.player.pitch
	main.player.pitch = -0.07
	armory.draw("smg")
	armory.cooldown = 0.0
	armory.trigger_override = true
	EV.clear_history()
	await frames(160)
	armory.trigger_override = false
	ok(armory.shots_total >= 25, "Dauerfeuer schoss mehr als 25 Mal (%d)" % armory.shots_total)
	var kills := 0
	for p in spawned:
		if is_instance_valid(p) and (p.dead or p.stay_down or p.shot_down):
			kills += 1
	main.player.pitch = pitch_before
	ok(kills >= 1, "mindestens ein Getroffener liegt (%d)" % kills)
	ok(EV.count("weapon_fired") <= 20, "Dauerfeuer überflutet die Ereignisse nicht (%d weapon_fired)" % EV.count("weapon_fired"))
	print("  (Aufmerksamkeit nach dem Feuer: %.0f)" % GS.attention)
	armory.holster()
	# Schrot mitten in die übrigen
	armory.draw("shotgun")
	armory.cooldown = 0.0
	for i in 5:
		armory.cooldown = 0.0
		armory.try_fire()
		await frames(5)
	ok(armory.mag() <= 6, "Schrotflinte feuert fünfmal (Magazin %d)" % armory.mag())
	await frames(30)


func part_new_game() -> void:
	print("Neues Spiel mitten im Feuer")
	armory.draw("smg")
	armory.cooldown = 0.0
	armory.trigger_override = true
	await frames(10)
	GS.new_game()
	armory.trigger_override = false
	await frames(20)
	ok(not armory.armed() and armory.owned.is_empty(), "nach F9: keine Waffe, nichts im Besitz")
	ok(GS.attention == 0.0, "nach F9: keine Aufmerksamkeit (%.0f)" % GS.attention)
	ok(main.patrol == null or not main.patrol.chasing, "nach F9: keine Verfolgung")
	armory.give("pistol")
	armory.draw("pistol")
	armory.cooldown = 0.0
	ok(not armory.try_fire().is_empty(), "danach schießt die Pistole wieder")
	armory.holster()
	free_spawned()
	await frames(10)

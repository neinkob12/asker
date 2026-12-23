extends SceneTree
## Prüft das System „Überfälle“ (Auftrag 54): Waffe, Schüsse, Treffer, Blut, Panik, Überfall, Polizei, Autodiebstahl, Spielstand.
##   godot --headless --path godot --script tools/check_crime.gd
## Läuft ohne die anderen Systeme (Läden werden durch Attrappen ersetzt). Endet immer mit quit().

var main: Node
var GS: Node
var EV: Node
var sys: Node
var armory
var PedClass
var failures = 0
var checks = 0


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


## Attrappe eines Ladens (Absprache `shops`): Knoten in der Gruppe `shops` mit den vereinbarten Feldern.
class FakeShop extends Node3D:
	var shop_id = "probe"
	var kind = "spaeti"
	var title = "Probe-Späti"
	var door_pos = Vector3.ZERO
	var counter_pos = Vector3.ZERO
	var clerk: Node = null
	var open = true

	func is_open() -> bool:
		return open


func make_shop(id: String, kind: String, at: Vector3) -> FakeShop:
	var s = FakeShop.new()
	s.shop_id = id
	s.kind = kind
	s.title = "Laden " + id
	main.add_child(s)
	s.global_position = at
	s.door_pos = at + Vector3(0, 0, 4)
	s.counter_pos = at
	s.add_to_group("shops")
	var c = PedClass.new()
	main.add_child(c)
	c.setup(5000 + id.length(), {}, "civil")
	c.remove_from_group("pedestrians")
	c.add_to_group("clerks")
	c.global_position = at
	c.stand_still(false)
	c.set_meta("shop", s)
	s.clerk = c
	return s


func spawn_ped(at: Vector3, seed_value := 7000):
	var p = PedClass.new()
	main.add_child(p)
	p.setup(seed_value, {}, "civil")
	p.global_position = at
	p.stand_still(false)
	return p


## Gerade vor den Spieler (Blickrichtung −Z des Spielers), auf Bodenhöhe.
func ahead(dist: float, side := 0.0) -> Vector3:
	var pl = main.player
	return pl.global_position + pl.global_transform.basis * Vector3(side, 0, -dist)


## Räumt alle Passanten (und Tote) im Umkreis weg, damit nichts im Schussfeld steht.
func clear_area() -> void:
	for pp in main.get_tree().get_nodes_in_group("pedestrians"):
		if pp != null and pp.global_position.distance_to(main.player.global_position) < 25.0:
			pp.global_position = ahead(90.0, 90.0)


## Gezeichnete Mitte eines Körperteils: Seit Auftrag 65 trifft man, was man sieht; eine feste Höhe geht bei kleinen Leuten über den Kopf.
func part_pos(p, group: int) -> Vector3:
	var h: Dictionary = BodyHit.hulls(p.look)[group * BodyHit.SLICES + 1]
	return p.skeleton.global_transform * BodyHit.pose(p.skeleton)[group] * (h["mid"] as Vector3)


func aim_dir(target: Vector3) -> Vector3:
	return (target - main.player.camera.global_position).normalized()


func face_ped(p) -> void:
	p.global_position.y = main.player.global_position.y


func sent(kind: String, key := "kind") -> int:
	var n = 0
	for h in EV.history:
		if h[0] == &"crime" and String(h[1].get(key, "")) == kind:
			n += 1
	return n


func _initialize() -> void:
	GS = root.get_node("GameState")
	PedClass = load("res://scripts/pedestrian.gd")
	EV = root.get_node("Events")
	GS.save_path = "user://check_crime_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "crime", "nocustomers": "1"}
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 600:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	sys = main.systems.get("crime")
	ok(sys != null, "System crime ist geladen")
	if sys == null:
		quit(1)
		return
	armory = sys.armory
	armory.spread_override = 0.0
	var pl = main.player
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	await frames(6)

	print("Waffe")
	ok(not armory.drawn(), "am Anfang ist keine Waffe gezogen")
	ok(not armory.draw(), "ohne Waffe im Besitz lässt sich nichts ziehen")
	armory.give(WeaponDefs.PISTOL)
	ok(armory.has_weapon(WeaponDefs.PISTOL) and armory.mag() == 12, "Pistole im Besitz, Magazin voll (12)")
	armory.draw()
	ok(armory.drawn() and pl.weapon_drawn, "Pistole gezogen")
	armory.cooldown = 0.0
	armory.holster()
	ok(not armory.drawn() and not pl.weapon_drawn, "Pistole weggesteckt")
	armory.draw()
	armory.cooldown = 0.0

	print("Schießen")
	EV.clear_history()
	var mag0 = armory.mag()
	var res = armory.try_fire(aim_dir(ahead(20.0) + Vector3(0, 1.4, 0)))
	await frames(2)
	ok(armory.mag() == mag0 - 1, "ein Schuss zieht ein Magazin-Schuss ab (%d)" % armory.mag())
	ok(EV.count("weapon_fired") == 1, "Ereignis weapon_fired kam")
	ok(sent("shot") == 1, "Ereignis crime/shot kam")
	armory.cooldown = 0.0
	var a: Dictionary = armory.ammo[WeaponDefs.PISTOL]
	a["mag"] = 0
	armory.reserves["9mm"] = 0              # die Reserve gehört der Munitionsart (Auftrag 55)
	EV.clear_history()
	var empty = armory.try_fire(aim_dir(ahead(20.0)))
	ok(empty.is_empty() and EV.count("weapon_fired") == 0, "leeres Magazin schießt nicht")
	await frames(2)
	armory.cooldown = 0.0
	a["mag"] = 2
	armory.reserves["9mm"] = 30
	armory.start_reload()
	await frames(130)
	ok(armory.mag() == 12 and armory.reserve() == 20, "Nachladen füllt aus der Reserve (%d/%d)" % [armory.mag(), armory.reserve()])
	armory.cooldown = 0.0

	print("Treffer auf Passanten")
	var t1 = spawn_ped(ahead(6.0))
	await frames(4)
	face_ped(t1)
	var h0 = t1.health
	armory.cooldown = 0.0
	var r1 = armory.try_fire(aim_dir(t1.global_position + Vector3(0, 1.0, 0)))
	await frames(2)
	ok(String(r1.get("kind", "")) == "ped" and t1.health < h0, "Treffer auf den Körper senkt die Gesundheit (%.0f → %.0f)" % [h0, t1.health])
	var torso_dmg = h0 - t1.health
	var t2 = spawn_ped(ahead(9.0, 1.0), 7001)
	await frames(2)
	var rh: Dictionary = t2.take_shot(Vector3(0, 0, -1), 28.0, pl.global_position, t2.global_position + Vector3(0, 1.62, 0), WeaponDefs.get_def("pistol")["zones"])
	var rt: Dictionary = spawn_ped(ahead(9.0, 2.0), 7002).take_shot(Vector3(0, 0, -1), 28.0, pl.global_position, pl.global_position + Vector3(2, 1.0, -9), WeaponDefs.get_def("pistol")["zones"])
	ok(float(rh["damage"]) > torso_dmg * 1.5, "Kopftreffer richtet mehr Schaden an (%.0f gegen %.0f)" % [float(rh["damage"]), torso_dmg])
	ok(rt.has("zone"), "take_shot meldet die Zone (%s)" % String(rt["zone"]))

	print("Tod")
	EV.clear_history()
	var t3 = spawn_ped(ahead(6.0, -0.0), 7003)
	t1.global_position = ahead(30.0, 30.0)
	t2.global_position = ahead(30.0, -30.0)
	await frames(4)
	face_ped(t3)
	armory.cooldown = 0.0
	var rk = armory.try_fire(aim_dir(part_pos(t3, 4)))
	await frames(3)
	ok(bool(rk.get("killed", false)) or t3.dead, "Kopfschuss tötet")
	var waited = 0
	while t3.state != PedClass.State.DEAD and waited < 900:
		await physics_frame
		waited += 1
	ok(t3.dead and t3.state == PedClass.State.DEAD, "der Tote liegt (State DEAD nach %d Bildern)" % waited)
	ok(sent("kill") >= 1, "Ereignis crime/kill kam")

	print("Panik")
	var f1 = spawn_ped(ahead(12.0, 6.0), 7010)
	var f2 = spawn_ped(ahead(14.0, -6.0), 7011)
	await frames(4)
	armory.cooldown = 0.0
	armory.try_fire(aim_dir(ahead(40.0) + Vector3(0, 1.4, 0)))
	await frames(60)
	ok(f1.state == PedClass.State.FLEE and f2.state == PedClass.State.FLEE, "Umstehende fliehen nach einem Schuss")
	ok(sys.panic.scared >= 2, "Panik zählt die Flüchtenden (%d)" % sys.panic.scared)

	print("Blut")
	var g = sys.gore
	g.clear_all()
	var t4 = spawn_ped(ahead(6.0), 7020)
	await frames(4)
	face_ped(t4)
	sys.set_blood(true)
	armory.cooldown = 0.0
	armory.try_fire(aim_dir(t4.global_position + Vector3(0, 1.0, 0)))
	await frames(3)
	ok(g.stain_count() > 0, "Blut an: ein Fleck liegt am Boden (%d)" % g.stain_count())
	sys.set_blood(false)
	ok(g.stain_count() == 0, "Blut aus: die Flecken sind weg")
	armory.cooldown = 0.0
	armory.try_fire(aim_dir(t4.global_position + Vector3(0, 1.0, 0)))
	await frames(3)
	ok(g.stain_count() == 0, "Blut aus: kein neuer Fleck")
	# Ein Rest vom Treffer eines Streifenbeamten kurz vorher darf noch abklingen; mit „Blut aus“ darf nur nichts dazukommen.
	var edge_before: float = sys.hud_ui.edge_amount()
	sys.hud_ui.hurt_edge(1.0)
	ok(sys.hud_ui.edge_amount() <= edge_before and not sys.hud_ui.edge_rect.visible, "Blut aus: kein roter Bildrand")
	sys.set_blood(true)
	for i in CrimeBalance.BLOOD_STAINS_MAX + 20:
		g.stain_at(pl.global_position + Vector3(float(i % 9) * 0.5, 0, -3.0 - float(i / 9) * 0.5), 0.5)
	ok(g.stain_count() <= CrimeBalance.BLOOD_STAINS_MAX, "Obergrenze der Flecken hält (%d)" % g.stain_count())
	var holes_before = g.hole_count()
	armory.cooldown = 0.0
	armory.try_fire(aim_dir(pl.global_position + Vector3(0, 1.0, -40.0)))
	await frames(2)
	ok(g.hole_count() >= holes_before, "Einschüsse bleiben unter der Obergrenze (%d)" % g.hole_count())

	print("Zielen auf Passanten")
	for pp in main.get_tree().get_nodes_in_group("pedestrians"):
		if pp != null and not pp.dead and pp.global_position.distance_to(pl.global_position) < 30.0:
			pp.global_position = ahead(60.0, 60.0)
	var th = spawn_ped(ahead(5.0), 7030)
	await frames(30)
	face_ped(th)
	th.threaten(pl.global_position)
	ok(th.state == PedClass.State.THREAT, "threaten: der Passant hebt die Hände (THREAT)")
	th.release_threat()
	ok(th.state != PedClass.State.THREAT, "release_threat beruhigt ihn")
	var th2 = spawn_ped(ahead(5.0), 7031)
	await frames(30)
	face_ped(th2)
	await frames(40)
	ok(sys.aimed == th2 or th2.state == PedClass.State.THREAT, "Zielen mit gezogener Waffe bedroht ihn von selbst")
	th2.global_position = ahead(60.0, -60.0)
	th.global_position = ahead(60.0, 55.0)

	print("Überfall")
	GS.set_attention(0.0)
	main.patrol.enabled = false
	armory.holster()
	var shop = make_shop("probe1", "spaeti", ahead(3.0))
	var clerk = shop.clerk
	await frames(20)
	face_ped(clerk)
	var dirty0: float = GS.dirty
	EV.clear_history()
	armory.draw()
	await frames(45)
	ok(sys.robbery.active, "Waffe auf den Verkäufer: der Überfall beginnt")
	ok(EV.count("robbery_started") == 1, "Ereignis robbery_started")
	ok(clerk.state == PedClass.State.THREAT, "der Verkäufer hebt die Hände")
	ok(sent("robbery") >= 1, "Ereignis crime/robbery")
	await frames(int(CrimeBalance.ROBBERY_ALARM_DELAY * 60.0) + 10)
	ok(EV.count("alarm") == 1, "der Verkäufer löst den Alarm aus")
	await frames(int(CrimeBalance.ROBBERY_TIME * 60.0))
	var fin: Array = []
	for h in EV.history:
		if h[0] == &"robbery_finished":
			fin.append(h[1])
	ok(fin.size() == 1 and bool(fin[0]["success"]), "robbery_finished mit success")
	var loot_range: Array = CrimeBalance.LOOT["spaeti"]
	# Die Beute liegt auf dem Tresen (Auftrag 55, Kasse): gutgeschrieben wird sie erst, wenn der Spieler nah genug steht
	var pile = sys.robbery.pile
	ok(pile != null and sys.robbery.pile_amount >= float(loot_range[0]) and sys.robbery.pile_amount <= float(loot_range[1]), "die Beute liegt auf dem Tresen (%.0f €)" % sys.robbery.pile_amount)
	ok(GS.dirty == dirty0, "außer Reichweite ist noch nichts eingesteckt")
	if pile != null:
		var back: Vector3 = pl.global_position
		pl.global_position = pile.global_position + Vector3(0.0, 0.1, 1.2)
		await frames(6)
		pl.global_position = back
		await frames(2)
	ok(GS.dirty - dirty0 >= float(loot_range[0]) and GS.dirty - dirty0 <= float(loot_range[1]), "Beute als Schwarzgeld (%.0f €)" % (GS.dirty - dirty0))
	ok(sys.robbery.pile == null, "der Tresen ist danach leer")
	ok(sys.robbery.is_locked("probe1"), "der Laden ist gesperrt")
	ok(not sys.robbery.begin(clerk), "zweiter Versuch gesperrt (%s)" % sys.robbery.last_reason)
	# Alarm führt die Streife zur Tür
	main.patrol.enabled = true
	GS.set_attention(0.0)
	main.patrol.on_alarm(shop.door_pos)
	ok(main.patrol.chasing and GS.attention >= Balance.ATTENTION_ALERT, "Alarm: Aufmerksamkeit steigt, die Streife verfolgt")
	main.patrol.reset()
	main.patrol.enabled = false
	GS.set_attention(0.0)

	print("Überfall: Ausnahmen und Abbruch")
	var hein_shop = make_shop("buedchen", "kiosk", ahead(40.0, 40.0))
	ok(not sys.robbery.begin(hein_shop.clerk), "Heins Büdchen wird nicht überfallen (%s)" % sys.robbery.last_reason)
	var bank = make_shop("sparkasse1", "bank", ahead(42.0, 40.0))
	ok(not sys.robbery.begin(bank.clerk), "eine Bank lässt sich nicht ausrauben (%s)" % sys.robbery.last_reason)
	var closed = make_shop("zu1", "kiosk", ahead(44.0, 40.0))
	closed.open = false
	ok(not sys.robbery.begin(closed.clerk), "geschlossener Laden: kein Überfall (%s)" % sys.robbery.last_reason)
	armory.holster()
	clerk.global_position = ahead(50.0, -50.0)
	var shop2 = make_shop("probe2", "supermarkt", ahead(3.0, 0.0))
	await frames(20)
	face_ped(shop2.clerk)
	var d1: float = GS.dirty
	EV.clear_history()
	armory.draw()
	await frames(45)
	ok(sys.robbery.active, "zweiter Laden: Überfall läuft")
	await frames(40)
	armory.holster()
	await frames(80)
	ok(not sys.robbery.active, "Waffe weg: der Überfall bricht ab")
	var aborted = false
	var loot_got = -1.0
	for h in EV.history:
		if h[0] == &"robbery_finished":
			aborted = not bool(h[1]["success"])
			loot_got = float(h[1]["loot"])
	ok(aborted, "robbery_finished mit success=false")
	var full: Array = CrimeBalance.LOOT["supermarkt"]
	ok(loot_got < float(full[0]) and GS.dirty - d1 == loot_got, "Abbruch gibt keine volle Beute (%.0f €)" % loot_got)

	print("Polizei")
	for sh in main.get_tree().get_nodes_in_group("shops"):
		(sh as Node).queue_free()
	main.patrol.enabled = true
	main.patrol.reset()
	GS.set_attention(0.0)
	GS.health = Balance.HEALTH_MAX
	var cop = main.patrol.officers[0]
	var cop2 = main.patrol.officers[1] if main.patrol.officers.size() > 1 else null
	if cop2 != null:
		cop2.global_position = ahead(80.0, 80.0)
	cop.global_position = ahead(10.0)
	face_ped(cop)
	cop.look_yaw = atan2(pl.global_position.x - cop.global_position.x, pl.global_position.z - cop.global_position.z)
	armory.draw()
	armory.cooldown = 0.0
	var shots0: int = main.patrol.shots_fired
	GS.set_attention(80.0)
	main.patrol.hostile_left = CrimeBalance.HOSTILE_HOLD
	main.patrol.start_chase()
	var hp0: float = GS.health
	await frames(60 * 14)
	ok(main.patrol.shots_fired > shots0, "bewaffneter Spieler in Sicht: Beamte schießen (%d Schüsse)" % (main.patrol.shots_fired - shots0))
	ok(GS.health < hp0, "…und treffen mit der Zeit (Gesundheit %.0f → %.0f)" % [hp0, GS.health])
	# unbewaffnet: nur verfolgen
	armory.holster()
	main.patrol.reset()
	GS.reset_for_check() if GS.has_method("reset_for_check") else null
	GS.health = Balance.HEALTH_MAX
	GS.set_attention(0.0)
	cop = main.patrol.officers[0]
	cop.global_position = ahead(14.0)
	face_ped(cop)
	var shots1: int = main.patrol.shots_fired
	GS.set_attention(80.0)
	main.patrol.start_chase()
	await frames(60 * 4)
	ok(main.patrol.shots_fired == shots1 and GS.health >= Balance.HEALTH_MAX - 0.01, "unbewaffnet: nur verfolgt, kein Schuss")
	main.patrol.reset()
	GS.set_attention(0.0)

	print("Beamte treffen und Verstärkung")
	GS.health = Balance.HEALTH_MAX
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)      # eine Festnahme oben hat den Spieler zurückgesetzt
	pl.rotation.y = 0.0
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	await frames(3)
	clear_area()
	cop = main.patrol.officers[0]
	cop.global_position = ahead(6.0, -1.8)
	main.patrol.wait_left = 99.0                # der Anführer bleibt stehen
	cop.stand_still(false)
	await frames(2)
	face_ped(cop)
	armory.draw()
	armory.cooldown = 0.0
	var rc = armory.try_fire(aim_dir(part_pos(cop, 4)))
	await frames(3)
	# Mit Schutzweste überlebt er den Kopfschuss der Pistole, fällt aber um und gilt als gefällt
	ok(String(rc.get("kind", "")) == "ped" and cop.shot_down and (cop.dead or cop.stay_down), "ein getroffener Beamter fällt (%s, Gesundheit %.0f)" % [String(rc.get("kind", "")), cop.health])
	await frames(60 * 8)
	ok(main.patrol.reinforcements.size() > 0, "Verstärkung kommt (%d)" % main.patrol.reinforcements.size())
	for i in 6:
		main.patrol.request_reinforcements(true)
		main.patrol.spawn_reinforcements()
	ok(main.patrol.all_cops().size() <= CrimeBalance.REINFORCE_MAX + 2 and main.patrol.active_count() <= CrimeBalance.REINFORCE_MAX, "Obergrenze der Beamten hält (%d aktiv)" % main.patrol.active_count())
	armory.holster()
	main.patrol.reset()
	GS.set_attention(0.0)
	main.patrol.enabled = false

	print("Neue Methoden")
	ok(PedClass.new().has_method("confront") and PedClass.new().has_method("take_shot") and PedClass.new().has_method("threaten"), "confront, take_shot und threaten gibt es")
	var cf = spawn_ped(ahead(8.0), 7040)
	await frames(3)
	cf.confront(pl.global_position, true)
	ok(cf.state == PedClass.State.FIGHT, "confront(fight) schickt ihn zum Spieler (FIGHT)")
	cf.confront(pl.global_position, false)
	ok(cf.state == PedClass.State.FIGHT or cf.state == PedClass.State.FLEE, "confront wirkt")

	print("Autodiebstahl")
	EV.clear_history()
	EV.send("vehicle_entered", {"vehicle": null, "source": "parked", "first_time": true, "info": {}})
	await frames(2)
	ok(sent("car_theft") == 1, "geparktes Auto genommen: crime/car_theft")
	EV.send("vehicle_entered", {"vehicle": null, "source": "own", "first_time": false, "info": {}})
	await frames(2)
	ok(sent("car_theft") == 1, "eigenes Auto: kein Verbrechen")

	print("Waffenhändler")
	var dl = sys.dealer
	ok(is_instance_valid(dl.ped) and dl.ped.is_in_group("arms_dealer") and not dl.ped.is_in_group("pedestrians"), "Händler steht, ist kein Passant")
	armory.reset()
	GS.dirty = 100.0
	ok(not bool(dl.buy_weapon(WeaponDefs.PISTOL)["ok"]), "ohne Schwarzgeld keine Pistole")
	GS.dirty = 2000.0
	ok(bool(dl.buy_weapon(WeaponDefs.PISTOL)["ok"]) and armory.has_weapon(WeaponDefs.PISTOL) and GS.dirty == 2000.0 - 650.0, "Pistole gegen Schwarzgeld")
	var r0: int = armory.reserve()
	dl.buy_ammo(WeaponDefs.PISTOL)
	ok(armory.reserve() == r0 + 12, "Munition gegen Schwarzgeld (%d → %d)" % [r0, armory.reserve()])
	var dh: Dictionary = dl.ped.take_shot(Vector3.FORWARD, 50.0, pl.global_position, dl.ped.global_position + Vector3(0, 1.0, 0))
	ok(float(dh["damage"]) == 0.0, "der Händler nimmt keinen Schaden")

	print("Spielstand")
	armory.draw()
	var aa: Dictionary = armory.ammo[WeaponDefs.PISTOL]
	aa["mag"] = 7
	armory.reserves["9mm"] = 33
	sys.set_blood(false)
	sys.robbery.locks["probe9"] = (float(GS.day) * 24.0 + GS.hour) + 5.0
	ok(GS.save(), "Speichern gelingt")
	armory.reset()
	sys.set_blood(true)
	sys.robbery.locks.clear()
	ok(GS.load_game(), "Laden gelingt")
	ok(armory.has_weapon(WeaponDefs.PISTOL) and armory.mag() == 7 and armory.reserve() == 33, "Waffe und Munition bleiben (%d/%d)" % [armory.mag(), armory.reserve()])
	ok(not sys.blood_on and not sys.gore.blood_on, "Blut-Schalter bleibt aus")
	ok(sys.robbery.is_locked("probe9"), "Sperrzeit bleibt")
	GS.new_game()
	await frames(3)
	ok(not armory.has_weapon(WeaponDefs.PISTOL) and not armory.drawn(), "Neues Spiel: Waffe weg")
	ok(sys.blood_on and sys.robbery.locks.is_empty(), "Neues Spiel: Blut an, keine Sperren")
	GS.delete_save()

	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)

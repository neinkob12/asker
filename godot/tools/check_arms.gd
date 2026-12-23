extends SceneTree
## Prüft den Strang „arms“ (Auftrag 55): Waffen als Daten, Auswahl, Munition je Art, Dauerfeuer, Streukegel, Nahkampf (Schläger,
## Messer), Blutung, Händler-Sortiment, Spielstand (alt und neu), Klänge, Anzeige, Testmenü.
##   godot --headless --path godot --script tools/check_arms.gd
## Läuft nur mit dem System `crime` (Läden fehlen). Endet immer mit quit().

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


func spawn_ped(at: Vector3, seed_value := 9000):
	var p = PedClass.new()
	main.add_child(p)
	p.setup(seed_value, {}, "civil")
	p.global_position = at
	p.stand_still(false)
	return p


func ahead(dist: float, side := 0.0) -> Vector3:
	var pl = main.player
	return pl.global_position + pl.global_transform.basis * Vector3(side, 0, -dist)


## Gezeichnete Mitte eines Körperteils: Seit Auftrag 65 trifft man, was man sieht; eine feste Höhe geht bei kleinen Leuten über den Kopf.
func part_pos(p, group: int) -> Vector3:
	var h: Dictionary = BodyHit.hulls(p.look)[group * BodyHit.SLICES + 1]
	return p.skeleton.global_transform * BodyHit.pose(p.skeleton)[group] * (h["mid"] as Vector3)


func aim_dir(target: Vector3) -> Vector3:
	return (target - main.player.camera.global_position).normalized()


func sent(kind: String) -> int:
	var n = 0
	for h in EV.history:
		if h[0] == &"crime" and String(h[1].get("kind", "")) == kind:
			n += 1
	return n


## Räumt alle Passanten im Umkreis weg, damit nichts im Schussfeld steht.
func clear_area() -> void:
	for pp in main.get_tree().get_nodes_in_group("pedestrians"):
		if pp != null and pp.global_position.distance_to(main.player.global_position) < 40.0:
			pp.global_position = ahead(120.0, 120.0)


## Stellt einen Passanten vor den Spieler und wartet kurz, bis er steht.
func put_ped(dist: float, seed_value := 9000, side := 0.0):
	var p = spawn_ped(ahead(dist, side), seed_value)
	await frames(4)
	p.global_position.y = main.player.global_position.y
	return p


func chest(p) -> Vector3:
	return p.global_position + Vector3(0, 1.1, 0)


func fresh_armory() -> void:
	armory.reset()
	armory.spread_override = 0.0
	armory.cooldown = 0.0


func new_main(args: Dictionary) -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = args
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 600:
		await physics_frame
		n += 1


func _initialize() -> void:
	GS = root.get_node("GameState")
	PedClass = load("res://scripts/pedestrian.gd")
	EV = root.get_node("Events")
	GS.save_path = "user://check_arms_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	await new_main({"systems": "crime", "nocustomers": "1"})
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

	part_defs()
	part_select()
	part_ammo()
	await part_ranged()
	await part_knock()
	await part_auto()
	await part_reload()
	await part_melee()
	await part_bleed()
	await part_riders()
	await part_witness()
	part_loud()
	part_save()
	part_dealer()
	await part_dealer_fit()
	await part_hud()
	part_audio()
	part_cheats()
	part_startarg()

	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


# --- Startargument --waffe ---

func part_startarg() -> void:
	print("Startargument --waffe")
	ok(WeaponDefs.parse_arg("revolver,bat") == ["revolver", "bat"], "revolver,bat → genau diese zwei, in der Reihenfolge")
	ok(WeaponDefs.parse_arg("all") == Array(WeaponDefs.ORDER), "all → alle zehn")
	ok(WeaponDefs.parse_arg("gewehr,fists,smg,smg, knife") == ["smg", "knife"], "Unbekanntes, Fäuste und Doppeltes fallen weg")
	ok(WeaponDefs.parse_arg("").is_empty(), "leer → nichts")


# --- Daten ---

func part_defs() -> void:
	print("Waffen als Daten")
	ok(WeaponDefs.ORDER.size() == 10, "zehn Waffen in der Auswahl (Tasten 1 bis 0)")
	var all_ok := true
	for id in WeaponDefs.ORDER:
		var d := WeaponDefs.get_def(String(id))
		if not (d.has("name") and d.has("hold") and d.has("price") and d.has("sound") and d.has("short")):
			all_ok = false
		if WeaponDefs.is_ranged(String(id)):
			all_ok = all_ok and d.has("damage") and d.has("mag") and d.has("fire_interval") and WeaponDefs.AMMO_KINDS.has(WeaponDefs.ammo_kind_of(String(id)))
		else:
			all_ok = all_ok and d.has("silent") and ((WeaponDefs.is_melee(String(id)) and (d["melee"] as Dictionary).has("reach")) or WeaponDefs.fist_mult(String(id)) > 1.0)
	ok(all_ok, "jede Waffe hat Name, Haltung, Preis, Klang und ihre Felder")
	ok(WeaponDefs.is_auto("smg") and not WeaponDefs.is_auto("pistol"), "nur die Maschinenpistole feuert im Dauerfeuer")
	ok(int(WeaponDefs.get_def("shotgun")["pellets"]) >= 6, "die Schrotflinte hat mehrere Strahlen (%d)" % int(WeaponDefs.get_def("shotgun")["pellets"]))
	ok(WeaponDefs.is_silent("bat") and WeaponDefs.is_silent("knife") and not WeaponDefs.is_silent("pistol"), "Schläger und Messer sind leise")
	ok(WeaponDefs.ammo_kind_of("pistol") == WeaponDefs.ammo_kind_of("smg") and WeaponDefs.ammo_kind_of("revolver") != "9mm" and WeaponDefs.ammo_kind_of("shotgun") == "shot", "Munitionsarten: Pistole und MP teilen sich 9 mm")
	ok(WeaponDefs.for_sale().size() == 8 and not WeaponDefs.for_sale().has("plank") and WeaponDefs.slot_of("smg") == 4 and WeaponDefs.slot_of("fists") == 0, "Händler führt acht, Latte und Scherbe nicht, Taste 4 = MP")
	var d := WeaponDefs.get_def("shotgun")
	ok(is_equal_approx(WeaponDefs.falloff_scale(d, 1.0), 1.0) and WeaponDefs.falloff_scale(d, 100.0) == float(d["falloff"]["min"]), "Schrot: Entfernung nahe voll, weit nur noch Rest")
	var mid := WeaponDefs.falloff_scale(d, 22.0)
	ok(mid > float(d["falloff"]["min"]) and mid < 1.0, "Schrot: dazwischen linear (%.2f bei 22 m)" % mid)
	ok(is_equal_approx(WeaponDefs.falloff_scale(WeaponDefs.get_def("pistol"), 70.0), 1.0), "Pistole verliert nichts auf Entfernung")
	ok(float(WeaponDefs.get_def("revolver")["damage"]) > float(WeaponDefs.get_def("pistol")["damage"]) * 2.0 and float(WeaponDefs.get_def("revolver")["fire_interval"]) > float(WeaponDefs.get_def("pistol")["fire_interval"]), "Revolver: mehr Wucht, langsamer")


func part_select() -> void:
	print("Auswahl")
	var pl = main.player
	fresh_armory()
	for id in WeaponDefs.ORDER:
		armory.give(String(id))
	ok(armory.owned_list() == WeaponDefs.ORDER, "alle im Besitz, in Reihenfolge der Auswahl")
	ok(armory.select_slot(2) and armory.current == "revolver" and pl.weapon_drawn and not pl.melee_drawn, "Taste 2 zieht den Revolver")
	ok(armory.drawn() and armory.armed(), "Fernwaffe gezogen")
	armory.cooldown = 0.0
	ok(armory.select_slot(5) and armory.current == "bat" and pl.melee_drawn and not pl.weapon_drawn, "Taste 5 zieht den Schläger (Faust-Schlag aus, weapon_drawn aus)")
	ok(armory.melee_drawn() and not armory.drawn() and armory.armed(), "Schläger: Nahkampf, keine Fernwaffe")
	ok(armory.select_slot(5) and armory.current == "fists" and not pl.melee_drawn, "dieselbe Taste noch einmal steckt weg")
	armory.toggle()
	ok(armory.current == "bat", "Q zieht die zuletzt benutzte Waffe (Schläger)")
	armory.cycle(1)
	ok(armory.current == "knife", "Mausrad weiter: Messer")
	for i in WeaponDefs.ORDER.size() - WeaponDefs.slot_of("knife"):
		armory.cycle(1)
	ok(armory.current == String(WeaponDefs.ORDER.back()), "Mausrad weiter bis zur letzten Waffe (%s)" % armory.current)
	armory.cycle(1)
	ok(armory.current == "fists", "Mausrad hinter der letzten Waffe: weggesteckt")
	armory.cycle(1)
	ok(armory.current == "pistol", "Mausrad weiter: von vorn mit der Pistole")
	armory.cycle(-1)
	ok(armory.current == "fists", "Mausrad zurück vor die erste: weggesteckt")
	armory.holster()
	fresh_armory()
	ok(not armory.select_slot(3) and armory.current == "fists", "eine Waffe, die man nicht hat, lässt sich nicht wählen")
	armory.give("shotgun")
	armory.select_slot(3)
	armory.holster()
	armory.toggle()
	ok(armory.current == "shotgun", "Q nimmt die einzige Waffe im Besitz")
	armory.holster()
	armory.give("revolver")
	armory.draw("revolver")
	ok(is_equal_approx(pl.aim_fov, float(WeaponDefs.get_def("revolver")["aim_fov"])), "Revolver: eigener Zielwinkel (%.0f)" % pl.aim_fov)
	armory.holster()


func part_ammo() -> void:
	print("Munition je Art")
	fresh_armory()
	armory.give("pistol", -1, 20)
	ok(armory.reserve_of("9mm") == 20 and armory.mag() == 12, "Pistole: 9 mm Reserve 20, Magazin 12")
	armory.give("smg", -1, 10)
	ok(armory.reserve_of("9mm") == 20, "MP dazu: die 9-mm-Reserve bleibt, sie wird geteilt (%d)" % armory.reserve_of("9mm"))
	armory.give("revolver", -1, 30)
	ok(armory.reserve_of("revolver") == 30 and armory.reserve_of("9mm") == 20 and armory.reserve_of("shot") == 0, "Revolver-Patronen getrennt von 9 mm und Schrot")
	armory.give("shotgun", -1, 999)
	ok(armory.reserve_of("shot") == int(WeaponDefs.kind_info("shot")["reserve_max"]), "Reserve hat eine Obergrenze je Art (%d Schrot)" % armory.reserve_of("shot"))
	armory.reserves["9mm"] = 140
	ok(armory.add_ammo("smg", 50) == 10 and armory.reserve_of("9mm") == 150, "add_ammo kappt an der Obergrenze (+10)")
	ok(armory.add_ammo("9mm", 5) == 0, "voll: nichts mehr dazu")
	ok(armory.add_ammo("bat", 10) == 0 and armory.add_ammo("knife", 10) == 0, "Nahkampfwaffen haben keine Munition")
	fresh_armory()
	ok(armory.add_ammo("revolver", 6) == 0 and armory.add_ammo("shot", 6) == 0, "ohne Waffe keine Munition für sie")
	armory.give("smg")
	armory.draw("smg")
	ok(armory.mag() == 30 and armory.reserve() == 48, "MP: 30 im Magazin, Reserve aus dem Start (48)")
	armory.holster()


# --- Schießen ---

func part_ranged() -> void:
	print("Schießen: jede Fernwaffe")
	var pl = main.player
	clear_area()
	for id in ["pistol", "revolver", "shotgun", "smg"]:
		fresh_armory()
		armory.give(String(id))
		armory.draw(String(id))
		armory.cooldown = 0.0
		var def := WeaponDefs.get_def(String(id))
		var m0: int = armory.mag()
		EV.clear_history()
		var r: Dictionary = armory.try_fire(aim_dir(ahead(30.0) + Vector3(0, 1.4, 0)))
		await frames(2)
		ok(armory.mag() == m0 - 1 and m0 == int(def["mag"]), "%s: ein Schuss, Magazin %d → %d" % [String(def["name"]), m0, armory.mag()])
		ok(not r.is_empty() and EV.count("weapon_fired") == 1, "%s: Ereignis weapon_fired" % String(def["name"]))
		ok(sent(String(def["crime"])) == 1, "%s: Verbrechen %s gemeldet" % [String(def["name"]), String(def["crime"])])
		var shots_ev := -1.0
		for h in EV.history:
			if h[0] == &"weapon_fired":
				shots_ev = float(h[1].get("loudness", -1.0))
		ok(is_equal_approx(shots_ev, float(def["loudness"])), "%s: Lautstärke %.0f m im Ereignis" % [String(def["name"]), shots_ev])
		ok(armory.cooldown > 0.0, "%s: Pause bis zum nächsten Schuss (%.2f s)" % [String(def["name"]), armory.cooldown])
		armory.holster()
	print("Schaden nach Zone und Waffe")
	var shots_needed := {}
	for pair in [["pistol", "torso"], ["revolver", "torso"], ["smg", "torso"], ["pistol", "head"], ["revolver", "legs"]]:
		fresh_armory()
		var id: String = pair[0]
		armory.give(id)
		armory.draw(id)
		var p = await put_ped(8.0, 9100 + shots_needed.size())
		var y := 1.0 if pair[1] == "torso" else (1.62 if pair[1] == "head" else 0.4)
		var n := 0
		while not p.dead and n < 12 and p.health > 0.0:
			armory.cooldown = 0.0
			armory.try_fire(aim_dir(part_pos(p, 4 if pair[1] == "head" else 2) if pair[1] != "legs" else p.global_position + Vector3(0, y, 0)))
			n += 1
			await frames(1)
		shots_needed["%s/%s" % [id, pair[1]]] = n
		p.global_position = ahead(120.0, 120.0)
		armory.holster()
		await frames(2)
	ok(int(shots_needed["pistol/head"]) == 1, "Pistole: Kopf = ein Schuss")
	ok(int(shots_needed["pistol/torso"]) == 2, "Pistole: Körper = zwei Schuss (%d)" % int(shots_needed["pistol/torso"]))
	ok(int(shots_needed["revolver/torso"]) == 1, "Revolver: Körper = ein Schuss (%d)" % int(shots_needed["revolver/torso"]))
	ok(int(shots_needed["smg/torso"]) >= 3 and int(shots_needed["smg/torso"]) <= 5, "MP: Körper = vier Schuss (%d)" % int(shots_needed["smg/torso"]))
	ok(int(shots_needed["revolver/legs"]) >= 2, "Revolver: Beintreffer tötet nicht gleich (%d Schuss)" % int(shots_needed["revolver/legs"]))
	print("Schrot: Streukegel und Abfall")
	fresh_armory()
	armory.give("shotgun")
	armory.draw("shotgun")
	var near_ped = await put_ped(3.0, 9200)
	armory.cooldown = 0.0
	EV.clear_history()
	var rn: Dictionary = armory.try_fire(aim_dir(chest(near_ped)))
	await frames(2)
	ok(int(rn["pellets"]) == 9 and int(rn["hits"]) >= 7, "Schrot aus 3 m: %d von %d Kugeln treffen" % [int(rn["hits"]), int(rn["pellets"])])
	ok(bool(rn["killed"]) and near_ped.dead, "Schrot aus 3 m tötet (Schaden %.0f)" % float(rn["damage"]))
	ok(EV.count("weapon_fired") == 1 and sent("kill") == 1, "ein Knall, ein Toter (kein Ereignis je Kugel)")
	near_ped.global_position = ahead(120.0, 120.0)
	var far_hits := 0
	var far_dmg := 0.0
	var near_dmg := 0.0
	for k in 6:
		var fp = await put_ped(24.0, 9210 + k)
		fp.health = 5000.0                         # so viel Gesundheit, dass nur der Schaden gemessen wird
		armory.cooldown = 0.0
		armory.ammo["shotgun"]["mag"] = 6
		var rf: Dictionary = armory.try_fire(aim_dir(chest(fp)))
		far_hits += int(rf["hits"])
		far_dmg += float(rf["damage"])
		fp.global_position = ahead(120.0, 120.0)
		var np = await put_ped(3.0, 9220 + k)
		np.health = 5000.0
		armory.cooldown = 0.0
		armory.ammo["shotgun"]["mag"] = 6
		var rnn: Dictionary = armory.try_fire(aim_dir(chest(np)))
		near_dmg += float(rnn["damage"])
		np.global_position = ahead(120.0, 120.0)
	ok(near_dmg > far_dmg * 3.0, "Schrot: nah (%.0f) richtet mehr als dreimal so viel an wie auf 24 m (%.0f)" % [near_dmg, far_dmg])
	ok(far_hits < 6 * 9, "Schrot auf 24 m: der Kegel streut (%d von %d Kugeln treffen)" % [far_hits, 6 * 9])
	armory.holster()


# --- Stoß kräftiger Schüsse ---

func part_knock() -> void:
	print("Stoß der Schüsse")
	clear_area()
	var speeds := {}
	for id in ["pistol", "revolver", "shotgun"]:
		fresh_armory()
		armory.give(String(id))
		armory.draw(String(id))
		armory.cooldown = 0.0
		var p = await put_ped(3.0, 9700 + speeds.size())
		p.health = 20.0                              # ein Treffer reicht bei jeder Waffe
		var r: Dictionary = armory.try_fire(aim_dir(chest(p)))
		speeds[id] = p.stagger_vel.length()
		ok(bool(r["killed"]) and p.state == PedClass.State.STAGGER, "%s: Treffer aus 3 m tötet und lässt taumeln (Zustand %d)" % [String(id), int(p.state)])
		p.global_position = ahead(120.0, 120.0)
		armory.holster()
	ok(is_equal_approx(float(speeds["pistol"]), 2.4), "Pistole: der Standard-Stoß bleibt (%.1f m/s)" % float(speeds["pistol"]))
	ok(float(speeds["revolver"]) > 4.0 and float(speeds["shotgun"]) > float(speeds["revolver"]), "Revolver wirft zurück (%.1f m/s), Schrot noch mehr (%.1f)" % [float(speeds["revolver"]), float(speeds["shotgun"])])


func part_auto() -> void:
	print("Dauerfeuer")
	var pl = main.player
	clear_area()
	fresh_armory()
	armory.give("smg", -1, 150)
	armory.draw("smg")
	armory.cooldown = 0.0
	armory.spread_override = -1.0
	var spread0: float = armory.current_spread()
	EV.clear_history()
	armory.trigger_override = true
	var m0: int = armory.mag()
	await frames(60)
	armory.trigger_override = false
	var fired: int = m0 - armory.mag()
	ok(fired >= 12 and fired <= 15, "MP feuert etwa 13 Schuss je Sekunde (%d in 1 s)" % fired)
	ok(armory.bloom > 1.5 and armory.current_spread() > spread0 + 1.5, "Streuung wächst im Dauerfeuer (%.1f° → %.1f°, Aufschlag %.1f°)" % [spread0, armory.current_spread(), armory.bloom])
	ok(armory.bloom <= float(WeaponDefs.get_def("smg")["spread_gain_max"]) + 0.01, "Streuung wächst nur bis zur Grenze (%.1f°)" % armory.bloom)
	ok(EV.count("weapon_fired") <= 5 and EV.count("weapon_fired") >= 2, "Dauerfeuer meldet nicht jeden Schuss (%d Ereignisse)" % EV.count("weapon_fired"))
	await frames(150)
	ok(armory.bloom < 0.05, "Streuung klingt ab, wenn der Finger runter ist (%.2f°)" % armory.bloom)
	armory.cooldown = 0.0
	armory.ammo["smg"]["mag"] = 3
	armory.reserves["9mm"] = 0
	armory.trigger_override = true
	await frames(40)
	armory.trigger_override = false
	ok(armory.mag() == 0, "Dauerfeuer endet mit dem leeren Magazin")
	armory.spread_override = 0.0
	armory.holster()


func part_reload() -> void:
	print("Nachladen")
	fresh_armory()
	armory.give("revolver", 2, 20)
	armory.draw("revolver")
	armory.cooldown = 0.0
	ok(armory.start_reload(), "Revolver lädt nach")
	await frames(200)
	ok(armory.mag() == 6 and armory.reserve_of("revolver") == 16, "Revolver: sechs im Magazin, vier aus der Reserve genommen (%d/%d)" % [armory.mag(), armory.reserve_of("revolver")])
	armory.holster()
	fresh_armory()
	armory.give("shotgun", 2, 20)
	armory.draw("shotgun")
	armory.cooldown = 0.0
	ok(armory.start_reload(), "Schrot lädt nach (einzeln)")
	await frames(45)
	ok(armory.mag() == 3 and armory.reload_left > 0.0, "nach etwa einer Patrone steht es bei 3 (%d), das Nachladen läuft weiter" % armory.mag())
	armory.cooldown = 0.0
	var r: Dictionary = armory.try_fire(aim_dir(ahead(30.0) + Vector3(0, 1.4, 0)))
	ok(not r.is_empty() and armory.reload_left <= 0.0, "ein Schuss bricht das Nachladen ab")
	armory.cooldown = 0.0
	armory.start_reload()
	await frames(150)
	ok(armory.mag() == 6 and armory.reserve_of("shot") == 15, "Schrot: einzeln bis zum vollen Magazin, Reserve 20 → 15 (%d, Reserve %d)" % [armory.mag(), armory.reserve_of("shot")])
	armory.holster()
	fresh_armory()
	armory.give("pistol", 4, 0)
	armory.draw("pistol")
	ok(not armory.start_reload(), "ohne Reserve gibt es nichts nachzuladen")
	armory.holster()


# --- Nahkampf ---

func part_melee() -> void:
	print("Nahkampf: Schläger")
	var pl = main.player
	clear_area()
	fresh_armory()
	armory.give("bat")
	armory.draw("bat")
	armory.cooldown = 0.0
	var bat := WeaponDefs.get_def("bat")
	var m: Dictionary = bat["melee"]
	ok(String(armory.try_melee(0.0, true, Vector3.UP).get("kind", "")) == "none", "Schlag in die Luft trifft nichts")
	armory.cooldown = 0.0
	var p1 = await put_ped(1.6, 9300)
	var p2 = await put_ped(1.7, 9301, 0.4)
	var p3 = await put_ped(1.7, 9302, -0.4)
	var h1: float = p1.health
	EV.clear_history()
	var weak: Dictionary = armory.try_melee(0.0, true, aim_dir(chest(p1)))
	ok(String(weak["kind"]) == "ped" and weak["ped"] == p1, "ein Schlag auf 1,6 m trifft den Passanten")
	ok(is_equal_approx(float(weak["damage"]), float(bat["damage"]) * 1.0), "Schlag ohne Ausholen: Schaden %.0f (Torso, Kraft %.2f)" % [float(weak["damage"]), float(weak["power"])])
	ok(p1.health > 0.0 and not bool(weak["stunned"]), "ein schwacher Schlag macht nicht bewusstlos (Gesundheit %.0f → %.0f)" % [h1, p1.health])
	ok(sent("assault") == 1 and sent("shot") == 0 and EV.count("weapon_fired") == 0, "Nahkampf = assault, kein Schuss-Alarm")
	ok(EV.count("melee_hit") == 1, "Ereignis melee_hit")
	armory.cooldown = 0.0
	var strong: Dictionary = armory.try_melee(float(m["charge_max"]), true, aim_dir(chest(p2)))
	ok(float(strong["power"]) > float(weak["power"]) * 1.4, "voll ausgeholt: mehr Kraft (%.2f gegen %.2f)" % [float(strong["power"]), float(weak["power"])])
	ok(bool(strong["stunned"]) and not p2.dead, "voll ausgeholter Schlag: bewusstlos, nicht tot (Schaden %.0f)" % float(strong["damage"]))
	ok(p2.stay_down and p2.state == PedClass.State.STAGGER and p2.stagger_vel.length() > 5.0, "Stoß beim Treffer: Taumeln mit %.1f m/s" % p2.stagger_vel.length())
	armory.cooldown = 0.0
	var head: Dictionary = armory.try_melee(0.0, true, aim_dir(p3.global_position + Vector3(0, 1.62, 0)))
	ok(String(head["zone"]) == "head" and float(head["damage"]) > float(weak["damage"]) * 1.4, "Kopftreffer: mehr Schaden (%.0f, Zone %s)" % [float(head["damage"]), String(head["zone"])])
	# Tempo gibt Kraft
	armory.cooldown = 0.0
	var p4 = await put_ped(1.6, 9303, 1.0)
	armory.cooldown = 0.0
	pl.velocity = Vector3(0, 0, -7.4)
	var run: Dictionary = armory.try_melee(0.0, true, aim_dir(chest(p4)))
	pl.velocity = Vector3.ZERO
	ok(float(run["power"]) > float(weak["power"]) * 1.3, "im Rennen mehr Kraft (%.2f gegen %.2f)" % [float(run["power"]), float(weak["power"])])
	p4.global_position = ahead(120.0, 120.0)
	await frames(240)
	ok(p2.state == PedClass.State.KO and p2.knocked_out and not p2.dead, "der Getroffene liegt bewusstlos (KO), lebt")
	armory.cooldown = 0.0
	var again: Dictionary = armory.try_melee(0.0, true, aim_dir(chest(p2)))
	ok(again.get("ped") != p2, "ein Liegender wird nicht noch einmal geschlagen (Ziel: %s)" % str(again.get("kind")))
	ok(pl.weapon_drawn == false and pl.melee_drawn, "Spieler: Waffe in der Hand, Faustschlag gesperrt")
	# Wand
	armory.cooldown = 0.0
	var holes_before: int = sys.gore.hole_count()
	var wall: Dictionary = armory.try_melee(0.0, true, Vector3(0, -1, 0))
	ok(String(wall["kind"]) == "world" or String(wall["kind"]) == "prop" or String(wall["kind"]) == "vehicle", "Schlag auf den Boden trifft die Welt (%s)" % String(wall["kind"]))
	ok(sys.gore.hole_count() == holes_before, "Schlag auf die Welt hinterlässt kein Einschussloch (Löcher %d)" % sys.gore.hole_count())
	p1.global_position = ahead(120.0, 120.0)
	p2.global_position = ahead(120.0, 120.0)
	p3.global_position = ahead(120.0, 120.0)
	armory.holster()


func part_bleed() -> void:
	print("Nahkampf: Messer und Blutung")
	var pl = main.player
	clear_area()
	fresh_armory()
	armory.give("knife")
	armory.draw("knife")
	armory.cooldown = 0.0
	sys.set_blood(true)
	sys.gore.clear_all()
	var k := WeaponDefs.get_def("knife")
	var v1 = await put_ped(1.3, 9400)
	v1.health = 40.0
	var v2 = await put_ped(1.3, 9401, 0.45)
	var h2: float = v2.health
	EV.clear_history()
	var r1: Dictionary = armory.try_melee(0.0, true, aim_dir(chest(v1)))
	ok(String(r1["kind"]) == "ped" and bool(r1["bleeding"]), "Stich trifft und lässt bluten")
	ok(is_equal_approx(float(r1["damage"]), float(k["damage"])), "Stich: Schaden %.0f" % float(r1["damage"]))
	ok(armory.bleeding_count() == 1 and sent("assault") == 1 and sent("shot") == 0, "ein Blutender, assault, kein Schussalarm")
	ok(sys.gore.stain_count() > 0, "Blut an: Fleck vom Stich")
	armory.cooldown = 0.0
	armory.try_melee(0.0, true, aim_dir(chest(v2)))
	ok(armory.bleeding_count() == 2, "zwei Blutende")
	var h2b: float = v2.health
	await frames(30)
	ok(v2.health < h2b, "Blutung zieht Gesundheit ab (%.1f → %.1f nach 0,5 s)" % [h2b, v2.health])
	await frames(20)
	var stains_running: int = sys.gore.stain_count()
	await frames(440)
	ok(v1.dead, "mit 40 Gesundheit: Stich plus Blutung töten in 7 s (tot=%s)" % str(v1.dead))
	ok(EV.count("bled_out") >= 1 and sent("kill") >= 1, "Ereignisse bled_out und crime/kill")
	ok(not v2.dead and v2.health > 0.0 and v2.health < h2 - 22.0, "ein gesunder Passant überlebt zwei Stiche und die Blutung (%.0f von %.0f)" % [v2.health, h2])
	ok(armory.bleeding_count() == 0, "Blutung endet (nach Tod oder Zeit)")
	ok(sys.gore.stain_count() >= stains_running, "unterwegs tropft Blut (%d Flecken)" % sys.gore.stain_count())
	# Blut aus: nichts Rotes
	sys.set_blood(false)
	var v3 = await put_ped(1.3, 9402)
	armory.cooldown = 0.0
	armory.try_melee(0.0, true, aim_dir(chest(v3)))
	await frames(100)
	ok(sys.gore.stain_count() == 0, "Blut aus: auch Stich und Blutung hinterlassen keinen Fleck")
	sys.set_blood(true)
	v1.global_position = ahead(120.0, 120.0)
	v2.global_position = ahead(120.0, 120.0)
	v3.global_position = ahead(120.0, 120.0)
	armory.holster()


# --- Meldungen und Lautstärke ---

# --- Fahrer im Verkehr (Strang riders): nur der Haken, mit einer Attrappe ---

func part_riders() -> void:
	print("Fahrer auf dem Rad (Haken)")
	clear_area()
	var gs := GDScript.new()
	gs.source_code = "extends StaticBody3D\nvar punched := 0\nvar shots := 0\nvar reply := {}\nvar last_dmg := 0.0\nfunc take_punch(d, dmg, from) -> void:\n\tpunched += 1\n\tlast_dmg = dmg\nfunc take_shot(d, dmg, s, hp, z) -> Dictionary:\n\tshots += 1\n\treturn reply\n"
	gs.reload()
	var body := StaticBody3D.new()
	body.set_script(gs)
	body.collision_layer = 4
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 1.8, 1.8)
	cs.shape = box
	body.add_child(cs)
	main.add_child(body)
	body.global_position = ahead(1.7) + Vector3(0, 0.9, 0)
	await frames(3)
	fresh_armory()
	armory.give("bat")
	armory.draw("bat")
	armory.cooldown = 0.0
	var r: Dictionary = armory.try_melee(0.0, true, aim_dir(body.global_position))
	ok(int(body.get("punched")) == 1 and String(r["kind"]) == "rider", "Schläger auf den Fahrer: take_punch (%s)" % String(r["kind"]))
	ok(float(body.get("last_dmg")) > 5.0 and float(body.get("last_dmg")) < 30.0, "Fahrer bekommt nur einen Teil des Waffenschadens (%.1f)" % float(body.get("last_dmg")))
	armory.holster()
	fresh_armory()
	armory.give("pistol")
	armory.draw("pistol")
	armory.cooldown = 0.0
	body.global_position = ahead(6.0) + Vector3(0, 0.9, 0)
	await frames(3)
	var miss: Dictionary = armory.try_fire(aim_dir(body.global_position))
	ok(int(body.get("shots")) >= 1 and String(miss["kind"]) != "ped", "Schuss ohne Fahrer auf dem Körper: geht an die Welt (%s)" % String(miss["kind"]))
	var dummy = spawn_ped(ahead(120.0, 120.0), 9500)
	body.set("reply", {"rider_hit": true, "ped": dummy, "zone": "torso", "damage": 28.0, "killed": false})
	armory.cooldown = 0.0
	var hit: Dictionary = armory.try_fire(aim_dir(body.global_position))
	ok(String(hit["kind"]) == "ped" and float(hit["damage"]) == 28.0, "Schuss auf einen Fahrer: Treffer wie bei einem Passanten (%s, %.0f)" % [String(hit["kind"]), float(hit["damage"])])
	armory.holster()
	body.queue_free()
	dummy.global_position = ahead(120.0, 120.0)


# --- Zeugen eines Nahkampftreffers ---

func part_witness() -> void:
	print("Zeugen von Schlägen")
	clear_area()
	fresh_armory()
	armory.give("bat")
	armory.draw("bat")
	armory.cooldown = 0.0
	var victim = await put_ped(1.6, 9600)
	var near = spawn_ped(ahead(1.8, 6.0), 9601)
	var far = spawn_ped(ahead(1.8, 30.0), 9602)
	var downed = spawn_ped(ahead(1.8, -5.0), 9603)
	await frames(6)
	near.global_position.y = main.player.global_position.y
	far.global_position.y = main.player.global_position.y
	downed.global_position.y = main.player.global_position.y
	downed.stay_down = true
	downed.take_hit(Vector3.FORWARD, 500.0, main.player.global_position)
	var r: Dictionary = armory.try_melee(0.0, true, aim_dir(chest(victim)))
	ok(String(r["kind"]) == "ped", "Schlag trifft den Passanten")
	var radius := float(WeaponDefs.get_def("bat")["melee"]["witness_radius"])
	await frames(75)
	ok(near.state == PedClass.State.FLEE, "Zeuge in %.0f m (Radius %.0f m) rennt weg" % [near.global_position.distance_to(main.player.global_position), radius])
	ok(far.state != PedClass.State.FLEE, "Zeuge in 30 m sieht nichts")
	ok(downed.state != PedClass.State.FLEE, "ein Bewusstloser rennt nicht")
	armory.holster()
	for pp in [victim, near, far, downed]:
		pp.global_position = ahead(120.0, 120.0)


func part_loud() -> void:
	print("Lautstärke und Verbrechen")
	clear_area()
	var kinds := {}
	for id in ["pistol", "revolver", "shotgun", "smg"]:
		fresh_armory()
		armory.give(String(id))
		armory.draw(String(id))
		armory.cooldown = 0.0
		EV.clear_history()
		armory.try_fire(aim_dir(ahead(30.0) + Vector3(0, 1.4, 0)))
		kinds[String(id)] = []
		for h in EV.history:
			if h[0] == &"crime":
				(kinds[String(id)] as Array).append(String(h[1].get("kind", "")))
		armory.holster()
	ok((kinds["pistol"] as Array).has("shot") and (kinds["smg"] as Array).has("shot"), "Pistole und MP: Verbrechen shot")
	ok((kinds["revolver"] as Array).has("shot_loud") and (kinds["shotgun"] as Array).has("shot_loud") and not (kinds["revolver"] as Array).has("shot"), "Revolver und Schrot: lauter, Verbrechen shot_loud (%s)" % str(kinds))
	ok(CrimeBalance.CRIMES.has("shot_loud") and float(CrimeBalance.CRIMES["shot_loud"]["radius"]) > float(CrimeBalance.CRIMES["shot"]["radius"]), "shot_loud hört die Polizei weiter (%.0f m gegen %.0f m)" % [float(CrimeBalance.CRIMES["shot_loud"]["radius"]), float(CrimeBalance.CRIMES["shot"]["radius"])])
	ok(float(WeaponDefs.get_def("shotgun")["loudness"]) > float(WeaponDefs.get_def("revolver")["loudness"]) and float(WeaponDefs.get_def("revolver")["loudness"]) > float(WeaponDefs.get_def("pistol")["loudness"]), "Lautstärke: Schrot > Revolver > Pistole")


# --- Spielstand ---

func part_save() -> void:
	print("Spielstand")
	fresh_armory()
	for id in WeaponDefs.ORDER:
		armory.give(String(id))
	armory.draw("revolver")
	armory.ammo["revolver"]["mag"] = 3
	armory.reserves["revolver"] = 17
	armory.reserves["9mm"] = 77
	armory.ammo["smg"]["mag"] = 11
	ok(GS.save(), "Speichern gelingt")
	var d: Dictionary = armory.save()
	ok(d.has("reserves") and d.has("ammo") and d.has("owned") and d.has("last"), "neues Format: owned, ammo, reserves, last")
	armory.reset()
	ok(not armory.has_weapon("revolver"), "zurückgesetzt: nichts im Besitz")
	ok(GS.load_game(), "Laden gelingt")
	ok(armory.owned_list() == WeaponDefs.ORDER and int(armory.ammo["revolver"]["mag"]) == 3 and int(armory.ammo["smg"]["mag"]) == 11, "alle Waffen und die Magazine sind wieder da")
	ok(armory.reserve_of("revolver") == 17 and armory.reserve_of("9mm") == 77, "Reserven je Art sind wieder da (Revolver 17, 9 mm 77)")
	ok(armory.last_used == "revolver", "zuletzt benutzte Waffe bleibt (Q)")
	# alter Spielstand (Auftrag 54): Reserve je Waffe
	armory.reset()
	armory.load_data({"owned": ["pistol"], "ammo": {"pistol": {"mag": 7, "reserve": 33}}})
	ok(armory.has_weapon("pistol") and armory.ammo["pistol"]["mag"] == 7 and armory.reserve_of("9mm") == 33, "alter Spielstand: Pistole 7/33 wird zu 9 mm 33")
	ok(armory.last_used == "pistol", "alter Spielstand: Q zieht die Pistole")
	armory.load_data({"owned": ["pistol", "ghost"], "ammo": {"ghost": {"mag": 4, "reserve": 4}}})
	ok(not armory.has_weapon("ghost") and armory.owned_list() == ["pistol"], "unbekannte Waffen aus einem Stand werden ignoriert")
	armory.reset()
	armory.load_data({})
	ok(armory.owned_list().is_empty() and armory.reserves.is_empty(), "leerer Abschnitt: nichts im Besitz")
	GS.new_game()
	ok(not armory.has_weapon("pistol") and armory.reserves.is_empty(), "Neues Spiel: alles weg, Reserven leer")
	GS.delete_save()


# --- Händler ---

func part_dealer() -> void:
	print("Waffenhändler")
	var dl = sys.dealer
	fresh_armory()
	var counts := {}
	var sets := {}
	for day in 40:
		var s: Array = dl.stock_for(day)
		sets[str(s)] = true
		for id in s:
			counts[id] = int(counts.get(id, 0)) + 1
	var pistol_every_day: bool = int(counts.get("pistol", 0)) == 40
	ok(pistol_every_day, "die Pistole steht an jedem Tag im Angebot")
	var varied := true
	for id in ["revolver", "shotgun", "smg", "bat", "knife"]:
		var c: int = int(counts.get(id, 0))
		if c == 0 or c == 40:
			varied = false
	ok(varied, "jede andere Waffe fehlt an manchen Tagen und steht an anderen da (%s)" % str(counts))
	ok(sets.size() > 5, "das Sortiment wechselt mit dem Tag (%d verschiedene Angebote in 40 Tagen)" % sets.size())
	var min_extra := 99
	for day in 40:
		min_extra = mini(min_extra, (dl.stock_for(day) as Array).size() - 1)
	ok(min_extra >= ArmsBalance.DEALER_MIN_EXTRA, "mindestens %d weitere Waffen neben der Pistole (kleinste Zahl: %d)" % [ArmsBalance.DEALER_MIN_EXTRA, min_extra])
	# Kaufen
	GS.dirty = 100.0
	var day_now := 0
	GS.day = day_now
	var offered: Array = dl.stock_for(day_now)
	var missing := ""
	for id in WeaponDefs.for_sale():
		if not offered.has(id):
			missing = String(id)
			break
	if missing != "":
		GS.dirty = 99999.0
		var rm: Dictionary = dl.buy_weapon(missing)
		ok(not bool(rm["ok"]) and String(rm["reason"]) == "stock" and not armory.has_weapon(missing) and GS.dirty == 99999.0, "nicht im Angebot: %s lässt sich heute nicht kaufen" % missing)
	var shop_id := ""
	for id in offered:
		if id != "pistol":
			shop_id = String(id)
			break
	GS.dirty = 50.0
	ok(not bool(dl.buy_weapon(shop_id)["ok"]) and String(dl.buy_weapon(shop_id)["reason"]) == "money", "ohne Schwarzgeld keine Waffe")
	GS.dirty = 5000.0
	var price := float(WeaponDefs.get_def(shop_id)["price"])
	ok(bool(dl.buy_weapon(shop_id)["ok"]) and armory.has_weapon(shop_id) and is_equal_approx(GS.dirty, 5000.0 - price), "%s gegen Schwarzgeld (%.0f €)" % [shop_id, price])
	ok(String(dl.buy_weapon(shop_id)["reason"]) == "owned", "doppelt kaufen geht nicht")
	var kind := WeaponDefs.ammo_kind_of(shop_id)
	if kind != "":
		var r0: int = armory.reserve_of(kind)
		var pack := int(WeaponDefs.kind_info(kind)["pack"])
		dl.buy_ammo(kind)
		ok(armory.reserve_of(kind) == mini(r0 + pack, int(WeaponDefs.kind_info(kind)["reserve_max"])), "Munition %s: +%d (%d → %d)" % [kind, pack, r0, armory.reserve_of(kind)])
	ok(String(dl.buy_ammo("revolver")["reason"]) == "noweapon" or armory.uses_kind("revolver"), "Munition ohne die passende Waffe wird abgelehnt")
	ok(String(dl.buy_ammo("bat")["reason"]) == "unknown", "für den Schläger gibt es keine Munition")
	ok(not bool(dl.buy_weapon("fists")["ok"]), "Fäuste sind nicht zu kaufen")
	armory.reserves["9mm"] = 150
	armory.give("pistol")
	GS.dirty = 5000.0
	ok(String(dl.buy_ammo("pistol")["reason"]) == "full", "volle Reserve: nichts mehr zu kaufen")
	# das Fenster baut sich (alle Zeilen)
	dl.open_window()
	ok(dl._list != null and dl._list.get_child_count() >= WeaponDefs.for_sale().size() + WeaponDefs.AMMO_ORDER.size(), "Fenster mit Liste: %d Zeilen" % dl._list.get_child_count())
	main.menus.close()


# --- Händler-Fenster passt in kleine Fenster ---

func get_process_frame_n(n: int) -> void:
	for i in n:
		await process_frame


func part_dealer_fit() -> void:
	print("Waffenhändler: Fenster")
	var dl = sys.dealer
	for size in [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(1024, 600)]:
		root.size = size
		await frames(3)
		dl.open_window()
		await frames(6)
		await get_process_frame_n(3)
		var panel: Control = dl._list
		while panel != null and not (panel is PanelContainer):
			panel = panel.get_parent() as Control
		var vp: Rect2 = root.get_visible_rect()          # Auftrag 56: die Anzeige skaliert mit dem Fenster
		var r: Rect2 = panel.get_global_rect() if panel != null else Rect2()
		if panel != null and not vp.grow(1.0).encloses(r):
			for c in panel.get_child(0).get_children():
				print("    DEBUG ", c.get_class(), " ", c.size, " min ", c.get_combined_minimum_size())
		ok(panel != null and vp.grow(1.0).encloses(r), "Fenster %d×%d: Händler-Fenster liegt im Bild (%.0f×%.0f bei y %.0f)" % [size.x, size.y, r.size.x, r.size.y, r.position.y])
		main.menus.close()
		await frames(3)
	root.size = Vector2i(1600, 900)


# --- Anzeige ---

func part_hud() -> void:
	print("Anzeige")
	var hud = sys.hud_ui
	fresh_armory()
	for id in WeaponDefs.ORDER:
		armory.give(String(id))
	armory.draw("shotgun")
	sys._update_hud()
	ok(hud.ammo_panel.visible and hud.ammo_label.visible and hud.ammo_name.text == "SCHROTFLINTE", "Schrot: Munitionsanzeige mit Namen")
	ok(hud.ammo_label.text == "%d / %d" % [armory.mag(), armory.reserve()], "Anzeige zeigt Magazin / Reserve (%s)" % hud.ammo_label.text)
	ok(hud.ammo_state.text == "Schrot", "unter der Zahl steht die Munitionsart (%s)" % hud.ammo_state.text)
	ok(hud.bar_panel.visible != WheelBalance.ENABLED, "Auswahlleiste nur ohne Rad (Auftrag 56: das Rad ersetzt sie)")
	root.size = Vector2i(1600, 900)               # ohne Fenster ist die Fläche winzig: wie im Spiel rechnen
	await frames(4)
	var vp := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
	var bar_r: Rect2 = hud.bar_panel.get_global_rect()
	var am_r: Rect2 = hud.ammo_panel.get_global_rect()
	ok(vp.encloses(bar_r) and vp.encloses(am_r), "Leiste (%.0f×%.0f) und Munitionsanzeige liegen im Bild (%.0f×%.0f)" % [bar_r.size.x, bar_r.size.y, vp.size.x, vp.size.y])
	ok(WheelBalance.ENABLED or not bar_r.intersects(am_r) and bar_r.end.y <= am_r.position.y + 0.5, "Leiste steht über der Munitionsanzeige, nichts überdeckt sich")
	ok(WheelBalance.ENABLED or bar_r.size.x < vp.size.x * 0.5, "Leiste bleibt auch mit allen zehn schmal (%.0f px von %.0f)" % [bar_r.size.x, vp.size.x])
	var visible_slots := 0
	for id in hud.bar_slots:
		if (hud.bar_slots[id]["panel"] as Control).visible:
			visible_slots += 1
	ok(visible_slots == 10, "Auswahlleiste zeigt zehn Waffen (%d)" % visible_slots)
	ok(hud.reticle.visible and hud.reticle_style == "ring" and hud.ring.visible, "Schrot: weiter Ring als Fadenkreuz")
	armory.draw("pistol")
	sys._update_hud()
	ok(hud.reticle_style == "cross" and not hud.ring.visible, "Pistole: Striche als Fadenkreuz")
	armory.draw("bat")
	sys._update_hud()
	ok(hud.ammo_panel.visible and not hud.ammo_label.visible and hud.ammo_name.text == "SCHLÄGER", "Schläger: Name, keine Munitionszahl")
	ok(hud.reticle_style == "dot" and hud.ring.visible, "Nahkampf: Punkt als Fadenkreuz")
	armory.holster()
	armory.bar_t = 0.0
	sys._update_hud()
	ok(not hud.ammo_panel.visible and not hud.bar_panel.visible and not hud.reticle.visible, "weggesteckt: alles aus")
	armory.draw("knife")
	armory.holster()
	sys._update_hud()
	ok(hud.bar_panel.visible != WheelBalance.ENABLED, "kurz nach dem Wechsel: Leiste nur ohne Rad")
	armory.bar_t = 0.0
	sys._update_hud()
	ok(not hud.bar_panel.visible, "dann verschwindet sie")
	armory.reset()


# --- Klänge ---

func part_audio() -> void:
	print("Klänge")
	var au = sys.audio
	var files: Dictionary = (load("res://scripts/crime/crime_audio.gd") as GDScript).get_script_constant_map()["FILES"]
	var missing: Array = []
	for key in files:
		if (au._streams.get(key, []) as Array).size() != (files[key] as Array).size():
			missing.append(key)
	ok(missing.is_empty(), "alle Klangdateien sind geladen (fehlt: %s)" % str(missing))
	for key in ["revolver", "shotgun", "smg", "pump", "hammer", "shell", "reload_revolver", "reload_smg", "swing_bat", "swing_knife", "thud_body", "stab"]:
		ok(files.has(key), "Klang %s angemeldet" % key)
	au.played.clear()
	fresh_armory()
	armory.give("revolver")
	armory.draw("revolver")
	armory.cooldown = 0.0
	armory.try_fire(aim_dir(ahead(30.0) + Vector3(0, 1.4, 0)))
	ok(au.played.has("revolver"), "Revolver spielt seinen Knall")
	armory.holster()
	armory.give("shotgun")
	armory.draw("shotgun")
	armory.cooldown = 0.0
	armory.try_fire(aim_dir(ahead(30.0) + Vector3(0, 1.4, 0)))
	ok(au.played.has("shotgun"), "Schrotflinte spielt ihren Knall")
	armory.holster()
	armory.give("bat")
	armory.draw("bat")
	armory.cooldown = 0.0
	armory.try_melee(0.0, true)
	ok(au.played.has("swing_bat"), "Schläger: Schwung")
	armory.holster()
	armory.reset()


func part_cheats() -> void:
	print("Testmenü")
	var entries: Array = []
	var places: Array = []
	EV.send("cheats_collect", {
		"add": func(group: String, text: String, action: Callable, in_all := false) -> void: entries.append({"group": group, "text": text, "all": in_all}),
		"place": func(text: String, _where) -> void: places.append(text)})
	var weapons := 0
	var ammo_rows := 0
	for e in entries:
		if e["group"] == "Waffen":
			if String(e["text"]).begins_with("Munition"):
				ammo_rows += 1
			else:
				weapons += 1
	ok(weapons == 10, "Testmenü: ein Knopf je Waffe (%d)" % weapons)
	ok(ammo_rows == 3, "Testmenü: ein Knopf je Munitionsart (%d)" % ammo_rows)
	ok(places.has("Zum Waffenhändler"), "Testmenü: Weg zum Waffenhändler")

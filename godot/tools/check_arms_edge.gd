extends SceneTree
## Randfälle des Strangs „arms“ (Auftrag 55, Gegenprüfung): Laden mit gezogener Waffe, kaputte Spielstände, Ausholen bei Menü und
## Blende, Neues Spiel (F9) mitten im Schlag, in der Blutung und im Nachladen, freigegebene Passanten, schnelles Durchschalten,
## Händler an den Rändern. Zahlen statt Augenmaß, kein Bild.
##   godot --headless --path godot --script tools/check_arms_edge.gd
## Läuft nur mit dem System `crime` (wie check_arms). Endet immer mit quit().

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


func aim_dir(target: Vector3) -> Vector3:
	return (target - main.player.camera.global_position).normalized()


func chest(p) -> Vector3:
	return p.global_position + Vector3(0, 1.1, 0)


func put_ped(dist: float, seed_value := 9000, side := 0.0):
	var p = spawn_ped(ahead(dist, side), seed_value)
	await frames(4)
	p.global_position.y = main.player.global_position.y
	return p


func clear_area() -> void:
	for pp in main.get_tree().get_nodes_in_group("pedestrians"):
		if pp != null and pp.global_position.distance_to(main.player.global_position) < 40.0:
			pp.global_position = ahead(120.0, 120.0)


func fresh_armory() -> void:
	armory.reset()
	armory.spread_override = 0.0
	armory.cooldown = 0.0


func _initialize() -> void:
	GS = root.get_node("GameState")
	PedClass = load("res://scripts/pedestrian.gd")
	EV = root.get_node("Events")
	GS.save_path = "user://check_arms_edge_save.json"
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
	if sys == null:
		ok(false, "System crime ist geladen")
		quit(1)
		return
	armory = sys.armory
	var pl = main.player
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	await frames(6)

	part_load_holding()
	part_load_broken()
	part_missing_ammo()
	await part_charge_cancel()
	await part_holster_mid_swing()
	part_cycle()
	await part_freed_bleeder()
	await part_new_game_midway()
	part_dealer_edges()
	await part_dealer_window_twice()
	await part_real_input()

	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


# --- Laden mit gezogener Waffe ---

func part_load_holding() -> void:
	print("Laden mit gezogener Waffe")
	var pl = main.player
	fresh_armory()
	armory.give("pistol")
	armory.give("revolver")
	armory.draw("revolver")
	armory.cooldown = 0.0
	armory.reload_left = 1.0
	# Der geladene Stand kennt den Revolver nicht
	armory.load_data({"owned": ["pistol"], "ammo": {"pistol": {"mag": 5}}, "reserves": {"9mm": 20}, "last": "pistol"})
	ok(not armory.armed() and armory.current == WeaponDefs.FISTS, "Revolver nicht im geladenen Stand: weggesteckt")
	ok(not pl.weapon_drawn and not pl.melee_drawn, "Spieler hat keine Waffe mehr in der Hand")
	ok(armory.reload_left == 0.0, "das halbe Nachladen ist weg")
	ok(armory.try_fire().is_empty(), "Schuss ohne Waffe: nichts, kein Fehler")
	ok(armory.mag() == 5 and armory.reserve_of("9mm") == 20, "Magazin und Reserve aus dem Stand (5 / 20)")
	# Die Pistole steht im Stand: bleibt gezogen, ohne halbes Nachladen
	armory.draw("pistol")
	armory.reload_left = 1.0
	armory.load_data({"owned": ["pistol"], "ammo": {"pistol": {"mag": 9}}, "reserves": {"9mm": 40}, "last": "pistol"})
	ok(armory.current == "pistol" and pl.weapon_drawn, "Pistole im geladenen Stand: bleibt gezogen")
	ok(armory.reload_left == 0.0 and armory.mag() == 9, "…ohne halbes Nachladen, Magazin 9")
	# Schläger gezogen, geladener Stand ohne Schläger
	armory.give("bat")
	armory.draw("bat")
	armory.cooldown = 0.0
	armory.begin_charge()
	ok(armory.melee_state() == "charge", "Schläger holt aus")
	armory.load_data({"owned": ["pistol"]})
	ok(armory.melee_state() == "" and not pl.melee_drawn and armory.current == WeaponDefs.FISTS, "Laden ohne Schläger: Ausholen weg, Fäuste")
	# Waffe nicht mehr erlaubt: gleiche Folge (Schalter im Stand simuliert: unbekannte Kennung bleibt draußen)
	armory.load_data({"owned": ["pistol", "ghost"], "last": "ghost"})
	ok(armory.last_used == "pistol", "unbekannte zuletzt benutzte Waffe: Q zieht die Pistole")


func part_load_broken() -> void:
	print("Kaputte Spielstände")
	fresh_armory()
	armory.load_data({"owned": 5, "ammo": [1, 2], "reserves": "x", "last": 7})
	ok(armory.owned_list().is_empty(), "owned keine Liste: nichts im Besitz, kein Fehler")
	armory.load_data({"owned": ["pistol", "bat"], "ammo": {"pistol": 7}, "reserves": null})
	ok(armory.has_weapon("pistol") and armory.has_weapon("bat") and armory.mag() == 12, "ammo-Eintrag keine Zahl: Pistole bekommt ein volles Magazin")
	armory.load_data({"owned": ["pistol", "revolver"], "ammo": {"pistol": {"mag": 999}, "revolver": {"mag": -4}}, "reserves": {"9mm": 99999, "revolver": -5, "shot": 3, "gewehr": 40}})
	ok(int(armory.ammo["pistol"]["mag"]) == 12 and int(armory.ammo["revolver"]["mag"]) == 0, "Magazin wird auf 0 bis Größe begrenzt (12, 0)")
	ok(armory.reserve_of("9mm") == int(WeaponDefs.kind_info("9mm")["reserve_max"]), "Reserve über der Grenze wird gekappt")
	ok(armory.reserve_of("revolver") == 0 and armory.reserve_of("gewehr") == 0 and armory.reserve_of("shot") == 3, "negative und unbekannte Reserve: 0, unbekannte Art bleibt draußen")
	# alter Stand mit riesiger Reserve je Waffe
	armory.load_data({"owned": ["pistol"], "ammo": {"pistol": {"mag": 3, "reserve": 100000}}})
	ok(armory.reserve_of("9mm") == int(WeaponDefs.kind_info("9mm")["reserve_max"]), "alter Stand mit riesiger Reserve: auf die Grenze der Art gekürzt")
	# Rundlauf bleibt gleich
	var d: Dictionary = armory.save()
	var again: Dictionary = JSON.parse_string(JSON.stringify(d))
	armory.load_data(again)
	ok(armory.save() == d, "speichern, als JSON schreiben, lesen, laden: dasselbe")


# --- Eine Fernwaffe ohne Magazin-Eintrag ---

func part_missing_ammo() -> void:
	print("Waffe ohne Munitionseintrag")
	fresh_armory()
	armory.owned["smg"] = true                     # Besitz ohne `give` (so ein Zustand darf nie abstürzen)
	ok(armory.draw("smg"), "Maschinenpistole ziehen")
	ok(armory.mag() == 0 and armory.try_fire().is_empty(), "kein Magazin: Schuss meldet nichts, kein Fehler")
	ok(not armory.start_reload(), "Nachladen ohne Reserve: nichts zu tun")
	armory.reserves["9mm"] = 30
	ok(armory.start_reload(), "mit Reserve lädt sie nach")
	armory.reload_left = 0.0
	armory.holster()


# --- Ausholen bei Menü, Blende und freier Maus ---

func part_charge_cancel() -> void:
	print("Ausholen abbrechen")
	var pl = main.player
	fresh_armory()
	armory.give("bat")
	armory.draw("bat")
	armory.cooldown = 0.0
	await frames(3)
	ok(armory.begin_charge() and armory.melee_state() == "charge", "Ausholen beginnt")
	var swings: int = armory.swings_total
	main.menus.open_custom("edge_test", Label.new(), 300.0, "right")
	await frames(3)
	ok(main.menus.is_open(), "Menü ist offen")
	ok(armory.melee_state() == "" and armory.charge_fraction() == 0.0, "Menü auf: Ausholen ist abgebrochen")
	main.menus.close()
	await frames(40)
	ok(armory.swings_total == swings and armory.melee_state() == "", "nach dem Schließen kommt kein verspäteter Schlag (%d)" % armory.swings_total)
	armory.cooldown = 0.0
	armory.begin_charge()
	main.busy_scene = true
	await frames(3)
	ok(armory.melee_state() == "", "Blende (Ladentür): Ausholen abgebrochen")
	main.busy_scene = false
	await frames(2)
	ok(armory.swings_total == swings and armory.bleeding_count() == 0 and pl.melee_drawn, "kein Schlag, Schläger bleibt in der Hand")
	armory.holster()


func part_holster_mid_swing() -> void:
	print("Wegstecken im Schlag")
	clear_area()
	fresh_armory()
	armory.give("bat")
	armory.draw("bat")
	armory.cooldown = 0.0
	var p = await put_ped(1.6, 9400)
	armory.cooldown = 0.0
	var h: float = p.health
	armory.try_melee(0.3, false, aim_dir(chest(p)))
	ok(armory.melee_state() == "swing", "Schlag läuft")
	armory.holster()
	await frames(40)
	ok(p.health == h and armory.swings_total == 0, "im Schlag weggesteckt: es trifft nichts mehr")
	# Waffenwechsel im Schlag: derselbe Fall
	armory.give("knife")
	armory.draw("bat")
	armory.cooldown = 0.0
	armory.try_melee(0.3, false, aim_dir(chest(p)))
	armory.draw("knife")
	await frames(40)
	ok(p.health == h and armory.swings_total == 0, "im Schlag gewechselt: kein Treffer")
	p.global_position = ahead(120.0, 120.0)
	armory.holster()


# --- Durchschalten ---

func part_cycle() -> void:
	print("Durchschalten")
	var pl = main.player
	fresh_armory()
	armory.give("revolver")
	armory.give("bat")
	var seen: Array = []
	var consistent := true
	for step in 12:
		armory.cycle(1)
		seen.append(armory.current)
		consistent = consistent and (pl.weapon_drawn == WeaponDefs.is_ranged(armory.current)) and (pl.melee_drawn == WeaponDefs.is_melee(armory.current))
		consistent = consistent and (armory.current == WeaponDefs.FISTS or armory.has_weapon(armory.current))
	ok(consistent, "zwölfmal vorwärts: Spielerflags passen immer, nur Besitz wird gezogen")
	ok(seen.has("revolver") and seen.has("bat") and seen.has(WeaponDefs.FISTS), "Revolver, Schläger und Wegstecken kommen vor: %s" % str(seen.slice(0, 6)))
	for step in 9:
		armory.cycle(-1)
		consistent = consistent and (pl.weapon_drawn == WeaponDefs.is_ranged(armory.current)) and (pl.melee_drawn == WeaponDefs.is_melee(armory.current))
	ok(consistent, "rückwärts ebenso")
	ok(not armory.select_slot(0) and not armory.select_slot(7) and not armory.select_slot(-3), "Plätze außerhalb 1 bis 6: nichts, kein Fehler")
	ok(not armory.select_slot(4), "Platz einer Waffe, die man nicht hat: nichts")
	armory.reset()
	armory.cycle(1)
	armory.cycle(-1)
	ok(not armory.armed(), "ohne Waffen schaltet das Rad nichts")


# --- Ein Blutender, der verschwindet ---

func part_freed_bleeder() -> void:
	print("Blutender wird freigegeben")
	clear_area()
	fresh_armory()
	armory.give("knife")
	armory.draw("knife")
	armory.cooldown = 0.0
	var a = await put_ped(1.2, 9410)
	var b = await put_ped(1.3, 9411, 0.3)
	armory.cooldown = 0.0
	armory.try_melee(0.0, true, aim_dir(chest(a)))
	armory.cooldown = 0.0
	armory.try_melee(0.0, true, aim_dir(chest(b)))
	ok(armory.bleeding_count() == 2, "zwei Blutende")
	a.free()                                       # sofort weg (nicht erst am Bildende)
	b.get_parent().remove_child(b)                 # aus dem Baum genommen, aber nicht freigegeben
	await frames(8)
	ok(armory.bleeding_count() <= 1, "der freigegebene fällt aus der Liste (%d übrig)" % armory.bleeding_count())
	b.queue_free()
	await frames(8)
	ok(armory.bleeding_count() == 0, "auch der freigegebene zweite ist raus")
	# Obergrenze der Verfolgten
	var many: Array = []
	for i in ArmsBalance.BLEED_MAX_TRACKED + 4:
		var q = spawn_ped(ahead(1.0, 0.0) + Vector3(0, 0, 0), 9500 + i)
		many.append(q)
		armory._start_bleeding(q, WeaponDefs.get_def("knife")["melee"], Vector3.FORWARD)
	ok(armory.bleeding_count() == ArmsBalance.BLEED_MAX_TRACKED, "mehr Blutende als die Obergrenze: genau %d verfolgt" % armory.bleeding_count())
	for q in many:
		q.queue_free()
	await frames(6)
	armory.holster()


# --- Neues Spiel (F9) mitten drin ---

func part_new_game_midway() -> void:
	print("Neues Spiel mitten drin")
	clear_area()
	fresh_armory()
	armory.give("knife")
	armory.give("bat")
	armory.give("shotgun")
	armory.draw("knife")
	armory.cooldown = 0.0
	var p = await put_ped(1.2, 9420)
	armory.try_melee(0.0, true, aim_dir(chest(p)))
	armory.draw("bat")
	armory.cooldown = 0.0
	armory.begin_charge()
	armory._later.append({"t": 99999.0, "key": "pump", "pos": Vector3.ZERO})
	ok(armory.bleeding_count() == 1 and armory.melee_state() == "charge", "Vorbereitung: eine Blutung, Ausholen läuft")
	armory.draw("shotgun")
	armory.reload_left = 0.5
	GS.new_game()
	await frames(4)
	ok(not armory.armed() and armory.owned.is_empty() and armory.reserves.is_empty(), "Neues Spiel: keine Waffen, keine Munition")
	ok(armory.bleeding_count() == 0 and armory.melee_state() == "" and armory._later.is_empty() and armory.reload_left == 0.0, "Blutung, Ausholen, Klangliste und Nachladen sind zurückgesetzt")
	ok(not main.player.weapon_drawn and not main.player.melee_drawn, "Spieler hat nichts in der Hand")
	ok(sys.hud_ui.bar_panel != null and not sys.hud_ui.bar_panel.visible and not sys.hud_ui.ammo_panel.visible, "Anzeige: Leiste und Munition aus")
	# Danach läuft alles wie neu: Pistole geben, ziehen, schießen
	armory.give("pistol")
	armory.draw("pistol")
	armory.cooldown = 0.0
	ok(not armory.try_fire().is_empty() and armory.mag() == 11, "nach dem Neustart schießt die Pistole")
	armory.holster()
	p.queue_free()
	await frames(4)


# --- Händler an den Rändern ---

func part_dealer_edges() -> void:
	print("Händler an den Rändern")
	var dealer = sys.dealer
	ok(dealer != null, "Händler steht")
	if dealer == null:
		return
	fresh_armory()
	for day in [-3, 0, 1, 365, 100000]:
		var stock: Array = dealer.stock_for(day)
		ok(stock.has("pistol") and stock.size() >= 1 + ArmsBalance.DEALER_MIN_EXTRA and stock == dealer.stock_for(day), "Tag %d: Pistole immer da, mindestens %d weitere, stabil" % [day, ArmsBalance.DEALER_MIN_EXTRA])
	ok(not dealer.buy_weapon("fists")["ok"] and not dealer.buy_weapon("gewehr")["ok"] and not dealer.buy_weapon("")["ok"], "unbekannte Waffe, Fäuste, leer: kein Kauf")
	ok(not dealer.buy_ammo("gewehr")["ok"] and not dealer.buy_ammo("")["ok"], "unbekannte Munition: kein Kauf")
	# Genau so viel Geld wie die Pistole kostet
	var price := float(WeaponDefs.get_def("pistol")["price"])
	GS.dirty = price
	ok(bool(dealer.buy_weapon("pistol")["ok"]) and GS.dirty == 0.0, "Pistole für genau das Geld: gekauft, 0 € übrig")
	ok(String(dealer.buy_weapon("pistol")["reason"]) == "owned", "zweimal kaufen: owned, kein Geld weg")
	GS.dirty = float(WeaponDefs.kind_info("9mm")["price"]) - 0.01
	var before: int = armory.reserve_of("9mm")
	ok(String(dealer.buy_ammo("9mm")["reason"]) == "money" and armory.reserve_of("9mm") == before, "einen Cent zu wenig: kein Kauf, Reserve gleich")
	# Reserve voll: kein Kauf, Geld bleibt
	GS.dirty = 5000.0
	armory.reserves["9mm"] = int(WeaponDefs.kind_info("9mm")["reserve_max"])
	var money: float = GS.dirty
	ok(String(dealer.buy_ammo("9mm")["reason"]) == "full" and GS.dirty == money, "Reserve voll: nichts abgebucht")
	# Munition für eine Waffe, die man nicht hat
	ok(String(dealer.buy_ammo("shot")["reason"]) == "noweapon" and GS.dirty == money, "Schrot ohne Schrotflinte: nichts abgebucht")
	# Die Packung passt nicht ganz in die Reserve: es wird bis zur Grenze aufgefüllt, nicht darüber
	armory.reserves["9mm"] = int(WeaponDefs.kind_info("9mm")["reserve_max"]) - 3
	dealer.buy_ammo("9mm")
	ok(armory.reserve_of("9mm") == int(WeaponDefs.kind_info("9mm")["reserve_max"]), "Packung über der Grenze: Reserve bleibt bei der Obergrenze")
	# Ware kaufen, die heute nicht im Angebot ist
	var today: Array = dealer.stock_for(GS.day)
	var missing := ""
	for id in WeaponDefs.for_sale():
		if not today.has(id):
			missing = String(id)
			break
	if missing != "":
		GS.dirty = 100000.0
		var m: float = GS.dirty
		ok(String(dealer.buy_weapon(missing)["reason"]) == "stock" and GS.dirty == m and not armory.has_weapon(missing), "%s heute nicht da: kein Kauf, Geld bleibt" % missing)
	else:
		ok(true, "heute ist alles im Angebot (nichts zu prüfen)")
	GS.dirty = 0.0


func part_dealer_window_twice() -> void:
	print("Händler-Fenster zweimal")
	var dealer = sys.dealer
	if dealer == null:
		return
	dealer.open_window()
	await frames(3)
	dealer.open_window()
	await frames(3)
	ok(main.menus.is_open(), "Fenster offen")
	dealer._rebuild()
	await frames(2)
	ok(dealer._list != null and is_instance_valid(dealer._list) and dealer._list.get_child_count() >= 8, "Liste hat Zeilen (%d)" % dealer._list.get_child_count())
	main.menus.close()
	await frames(3)
	ok(not main.menus.is_open(), "geschlossen")
	# Nach dem Schließen darf ein Kauf per Skript nichts zerlegen (Beschriftungen sind weg)
	GS.dirty = 1000.0
	armory.reset()
	dealer.buy_weapon("pistol")
	await frames(2)
	ok(armory.has_weapon("pistol"), "Kauf ohne offenes Fenster geht (ohne Fehler)")


# --- Der echte Eingabeweg (Aktionen statt Aufrufe) ---

func tap(action: String) -> void:
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)
	await physics_frame


func part_real_input() -> void:
	print("Eingabe über Aktionen")
	var pl = main.player
	clear_area()
	fresh_armory()
	armory.spread_override = 0.0
	for id in WeaponDefs.ORDER:
		armory.give(String(id))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await frames(3)
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not captured:
		print("  (Maus lässt sich kopflos nicht erfassen: Maustaste und Rad entfallen, die Tasten laufen)")
	ok(pl.can_act() and not main.menus.is_open(), "Spieler kann handeln")
	await tap("weapon_2")
	ok(armory.current == "revolver", "Taste 2 zieht den Revolver (%s)" % armory.current)
	await tap("weapon_2")
	ok(armory.current == WeaponDefs.FISTS, "Taste 2 noch einmal steckt ihn weg")
	await tap("weapon_5")
	ok(armory.current == "bat" and pl.melee_drawn and not pl.weapon_drawn, "Taste 5 zieht den Schläger")
	await tap("weapon_toggle")
	ok(armory.current == WeaponDefs.FISTS, "Q steckt weg")
	await tap("weapon_toggle")
	ok(armory.current == "bat", "Q zieht die zuletzt benutzte Waffe (Schläger)")
	await tap("weapon_1")
	ok(armory.current == "pistol" and pl.weapon_drawn and not pl.melee_drawn, "Taste 1 wechselt vom Schläger zur Pistole")
	await tap("weapon_3")
	ok(armory.current == "shotgun" and armory.last_used == "shotgun", "Taste 3: Schrotflinte, Q merkt sie sich")
	await tap("weapon_6")
	ok(armory.current == "knife" and not pl.weapon_drawn and pl.melee_drawn, "Taste 6: Messer, Schusswaffe ist weg")
	await tap("weapon_5")
	if not captured:
		armory.holster()
		return
	# Schlag mit Ausholen über die Maustaste: halten, loslassen, Treffer
	await frames(20)
	var p = await put_ped(1.5, 9800)
	armory.cooldown = 0.0
	var hp: float = p.health
	Input.action_press("attack")
	await frames(3)
	ok(armory.melee_state() == "charge", "Maustaste gehalten: Ausholen")
	await frames(20)
	ok(armory.charge_fraction() > 0.4, "…und die Kraft wächst (%.2f)" % armory.charge_fraction())
	pl.rotation.y = 0.0
	Input.action_release("attack")
	await frames(40)
	ok(armory.swings_total == 1 and p.health < hp, "Loslassen schlägt zu: ein Schlag, Gesundheit %.0f → %.0f" % [hp, p.health])
	p.global_position = ahead(120.0, 120.0)
	# Dauerfeuer der Maschinenpistole über die gehaltene Maustaste
	await tap("weapon_4")
	ok(armory.current == "smg", "Taste 4 zieht die Maschinenpistole")
	await frames(20)
	armory.cooldown = 0.0
	var before: int = armory.shots_total
	Input.action_press("attack")
	await frames(60)
	Input.action_release("attack")
	var burst: int = armory.shots_total - before
	ok(burst >= 8 and burst <= 16, "eine Sekunde gehalten: %d Schuss (Dauerfeuer)" % burst)
	await frames(10)
	var after_release: int = armory.shots_total
	await frames(20)
	ok(armory.shots_total == after_release, "Maustaste los: es hört auf zu schießen")
	# Mausrad
	armory.holster()
	await frames(20)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel)
	await frames(3)
	ok(armory.current == "pistol", "Mausrad hoch zieht die erste Waffe (%s)" % armory.current)
	wheel = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel)
	await frames(30)
	ok(armory.current == "revolver", "noch einmal: die nächste (%s)" % armory.current)
	# Mit offenem Menü tut das Rad nichts
	main.menus.open_custom("edge_test2", Label.new(), 300.0, "right")
	await frames(3)
	wheel = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel)
	await frames(3)
	ok(armory.current == "revolver", "Menü offen: das Rad schaltet nicht")
	main.menus.close()
	await frames(3)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	armory.holster()

extends SceneTree
## Prüft das Testmenü (scripts/cheats):  godot --headless --path godot --script tools/check_cheats.gd
## Seite im Pausenmenü, Geld, Ware, Joints, Heilen, Unverwundbar, Waffen (hängt das Überfall-System ein), Polizei beruhigen,
## Uhrzeit, Versetzen, „Alles holen“, Taste F2, Lauf ohne die anderen Systeme, Startangabe `--cheats`.
## Jede Prüfung druckt OK oder FEHLER; Exit-Code 1 bei Fehlern.

var main: Node
var GS: Node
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


func new_main(args: Dictionary) -> void:
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = args
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	for i in 3:
		await physics_frame


func free_main() -> void:
	main.queue_free()
	await frames(3)


## Der erste Knopf einer Gruppe, dessen Text so anfängt.
func entry(sys, group: String, starts: String) -> Dictionary:
	for e in sys.entries:
		if String(e["group"]) == group and String(e["label"]).begins_with(starts):
			return e
	return {}


func _initialize() -> void:
	GS = root.get_node("GameState")
	GS.save_path = "user://check_cheats_save.json"
	GS.autosave_enabled = false
	await new_main({"systems": "crime,cheats", "new": "1"})
	var sys = main.systems.get("cheats")
	ok(sys != null, "System cheats ist geladen")
	if sys != null:
		await part_page(sys)
		part_goods(sys)
		part_body(sys)
		part_weapons(sys)
		part_police(sys)
		part_hour(sys)
		await part_places(sys)
		part_all(sys)
		await part_key(sys)
	await free_main()
	await part_alone()
	await part_start_arg()
	GS.invulnerable = false
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func part_page(sys) -> void:
	print("Seite")
	var found: Dictionary = {}
	for pg in main.menus.pause_pages:
		if String(pg["label"]) == "Testmenü":
			found = pg
	ok(not found.is_empty(), "das Pausenmenü hat die Seite „Testmenü“")
	if found.is_empty():
		return
	var page: Control = (found["build"] as Callable).call()
	main.add_child(page)
	await frames(2)
	ok(page != null and sys.entries.size() >= 12, "die Seite hat mindestens 12 Knöpfe (%d)" % sys.entries.size())
	var groups := {}
	for e in sys.entries:
		groups[String(e["group"])] = true
	for g in ["Geld", "Ware", "Waffen", "Körper", "Polizei", "Uhrzeit", "Orte"]:
		ok(groups.has(g), "Gruppe „%s“ ist da" % g)
	ok(String(sys.state_label.text).contains("Schwarzgeld"), "oben steht der Stand (%s)" % sys.state_label.text)
	page.queue_free()
	await frames(2)


func part_goods(sys) -> void:
	print("Geld und Ware")
	var dirty: float = GS.dirty
	sys.run_entry(entry(sys, "Geld", "+1.000 € Schwarzgeld"))
	ok(is_equal_approx(GS.dirty, dirty + 1000.0), "Schwarzgeld +1.000 € (%d)" % int(GS.dirty))
	var clean: float = GS.clean
	sys.run_entry(entry(sys, "Geld", "+1.000 € sauber"))
	ok(is_equal_approx(GS.clean, clean + 1000.0), "sauberes Geld +1.000 € (%d)" % int(GS.clean))
	var grams: int = GS.total_grams()
	sys.run_entry(entry(sys, "Ware", "+50 g"))
	ok(GS.total_grams() == grams + 50, "Ware +50 g (%d)" % GS.total_grams())
	var joints: int = GS.joints
	sys.run_entry(entry(sys, "Ware", "+5 Joints"))
	ok(GS.joints == joints + 5, "Joints +5 (%d)" % GS.joints)


func part_body(sys) -> void:
	print("Körper")
	GS.hurt(40.0)
	ok(GS.health < Balance.HEALTH_MAX - 30.0, "Schaden kommt an (%d)" % int(GS.health))
	sys.run_entry(entry(sys, "Körper", "Voll heilen"))
	ok(is_equal_approx(GS.health, Balance.HEALTH_MAX), "Voll heilen füllt die Gesundheit")
	var toggle := entry(sys, "Körper", "Unverwundbar")
	sys.run_entry(toggle)
	ok(GS.invulnerable, "Unverwundbar ist an")
	GS.hurt(60.0)
	ok(is_equal_approx(GS.health, Balance.HEALTH_MAX), "unverwundbar: kein Schaden")
	sys.run_entry(toggle)
	GS.hurt(10.0)
	ok(not GS.invulnerable and GS.health < Balance.HEALTH_MAX, "wieder aus: Schaden kommt an")
	GS.heal(Balance.HEALTH_MAX)


func part_weapons(sys) -> void:
	print("Waffen")
	var crime = main.systems.get("crime")
	ok(crime != null and not crime.armory.has_weapon("pistol"), "am Anfang keine Pistole")
	var said: String = sys.run_entry(entry(sys, "Waffen", "Munition"))
	ok(said.contains("Erst"), "Munition ohne Waffe: Hinweis (%s)" % said)
	sys.run_entry(entry(sys, "Waffen", "Pistole"))
	ok(crime.armory.has_weapon("pistol"), "Pistole geholt")
	ok(int(crime.armory.ammo["pistol"]["mag"]) == 12 and int(crime.armory.ammo["pistol"]["reserve"]) == 96, "Magazin und Reserve voll")
	crime.armory.ammo["pistol"]["reserve"] = 0
	sys.run_entry(entry(sys, "Waffen", "Munition"))
	ok(int(crime.armory.ammo["pistol"]["reserve"]) == 48, "Munition +48 Schuss")
	ok(crime.armory.draw(), "die geholte Pistole lässt sich ziehen")
	crime.armory.holster()


func part_police(sys) -> void:
	print("Polizei")
	GS.set_attention(90.0)
	main.patrol.hostile_left = 20.0
	main.patrol.start_chase()
	ok(main.patrol.chasing, "Verfolgung läuft")
	sys.run_entry(entry(sys, "Polizei", "Polizei beruhigen"))
	ok(is_zero_approx(GS.attention) and not main.patrol.chasing and not main.patrol.is_hostile(), "Polizei beruhigen: Aufmerksamkeit 0, keine Verfolgung")


func part_hour(sys) -> void:
	print("Uhrzeit")
	sys.run_entry(entry(sys, "Uhrzeit", "Nacht"))
	ok(is_equal_approx(GS.hour, 1.0) and is_equal_approx(main.day_night.hour, 1.0), "Nacht: 1 Uhr (%s)" % GS.clock_text())
	sys.run_entry(entry(sys, "Uhrzeit", "Mittag"))
	ok(is_equal_approx(main.day_night.hour, 13.0), "Mittag: 13 Uhr")


func part_places(sys) -> void:
	print("Orte")
	var crime = main.systems.get("crime")
	var to_dealer := entry(sys, "Orte", "Zum Waffenhändler")
	ok(not to_dealer.is_empty(), "der Waffenhändler steht bei den Orten")
	sys.run_entry(to_dealer)
	await frames(2)
	var d: float = main.player.global_position.distance_to(crime.dealer.ped.global_position)
	ok(d < 4.0, "Versetzen zum Waffenhändler (%.1f m)" % d)
	sys.run_entry(entry(sys, "Orte", "Zum Büdchen"))
	await frames(2)
	var k: float = main.player.global_position.distance_to(main.respawn_point)
	ok(k < 2.0, "Versetzen zum Büdchen (%.1f m)" % k)
	ok(not entry(sys, "Orte", "Treffpunkt").is_empty(), "die Treffpunkte der Kunden stehen bei den Orten")
	# weit draußen (so liegt ein Laden-Innenraum): kein Versetzen
	var far := Vector3(3000.0, 0.5, 0.0)
	main.player.global_position = far
	var said: String = sys.run_entry(entry(sys, "Orte", "Zum Büdchen"))
	ok(main.player.global_position.distance_to(far) < 0.5 and said.contains("Laden"), "im Innenraum wird nicht versetzt (%s)" % said)
	main.player.global_position = main.respawn_point
	await frames(2)


func part_all(sys) -> void:
	print("Alles holen")
	var crime = main.systems.get("crime")
	crime.armory.reset()
	GS.hurt(50.0)
	var dirty: float = GS.dirty
	var clean: float = GS.clean
	var grams: int = GS.total_grams()
	var joints: int = GS.joints
	sys.take_all()
	ok(GS.dirty > dirty and GS.clean > clean and GS.total_grams() > grams and GS.joints > joints, "Geld, Ware und Joints sind mehr geworden")
	ok(is_equal_approx(GS.health, Balance.HEALTH_MAX), "Gesundheit ist voll")
	ok(crime.armory.has_weapon("pistol"), "die Pistole ist dabei")
	ok(not GS.invulnerable, "„Alles holen“ schaltet nicht auf unverwundbar")


## Ohne die anderen Systeme: Die Seite baut sich, nur ohne Waffen.
func press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	await process_frame
	await physics_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame


func part_key(sys) -> void:
	print("Taste F2")
	var controls: Node = root.get_node("Controls")
	ok(InputMap.has_action("cheats_menu") and (controls.help_lines as Array).has("F2   Testmenü"), "F2 ist angemeldet und steht in der Tastenhilfe")
	if String(main.menus.kind) != "":
		main.menus.close()
		await frames(3)
	await press("cheats_menu")
	ok(String(main.menus.kind) == "page" and sys.page_open() and paused, "F2 öffnet das Testmenü und hält an (Fenster: %s)" % main.menus.kind)
	await press("cheats_menu")
	await frames(3)
	ok(String(main.menus.kind) == "" and not sys.page_open() and not paused, "F2 schließt es wieder")
	main.menus.open_pause()
	await process_frame
	await press("cheats_menu")
	ok(String(main.menus.kind) == "page" and sys.page_open(), "F2 im Pausenmenü springt auf die Seite")
	main.menus.close()
	await frames(3)
	ok(String(main.menus.build_stamp).length() in [0, 7], "der Stand im Pausenmenü ist leer oder sieben Zeichen lang (%s)" % main.menus.build_stamp)


func part_alone() -> void:
	print("Allein")
	await new_main({"systems": "cheats", "new": "1", "nocustomers": "1", "nopatrol": "1"})
	var sys = main.systems.get("cheats")
	ok(sys != null and main.systems.get("crime") == null, "nur das Testmenü läuft")
	if sys != null:
		sys.collect()
		ok(entry(sys, "Waffen", "").is_empty(), "ohne Überfall-System gibt es keine Gruppe „Waffen“")
		var dirty: float = GS.dirty
		sys.run_entry(entry(sys, "Geld", "+1.000 € Schwarzgeld"))
		ok(GS.dirty > dirty, "Geld holen geht trotzdem")
		sys.run_entry(entry(sys, "Polizei", "Polizei beruhigen"))
		ok(true, "Polizei beruhigen läuft ohne Fehler")
	await free_main()


func part_start_arg() -> void:
	print("Startangabe")
	await new_main({"systems": "cheats", "new": "1", "nocustomers": "1", "nopatrol": "1", "cheats": "1"})
	await frames(4)
	ok(String(main.menus.kind) == "page", "--cheats öffnet die Seite (Fenster: %s)" % main.menus.kind)
	main.menus.close()
	await frames(3)
	await free_main()

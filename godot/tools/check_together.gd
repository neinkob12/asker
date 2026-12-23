extends SceneTree
## Prüft das Zusammenspiel der Systeme (Auftrag 54): alle fünf zusammen geladen, ein Überfall in einem echten Laden,
## Marker der Läden auf der Karte, geschützte Kontakte, die Anzeige ohne Überlappung, Verkehr und Bahn nebeneinander.
##   godot --headless --path godot --script tools/check_together.gd
## Die Prüfungen je System stehen in check_missions, check_tram, check_shops, check_crime und check_traffic.

var main: Node
var GS: Node
var EV: Node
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


func events_named(event_name: String) -> Array:
	var out: Array = []
	for h in EV.history:
		if h[0] == StringName(event_name):
			out.append(h[1])
	return out


## Dreht den Spieler so, dass die Kamera auf `target` zeigt.
func look_at_point(target: Vector3) -> void:
	var pl: Node3D = main.player
	var eye: Vector3 = pl.camera.global_position
	var d := target - eye
	pl.rotation.y = atan2(-d.x, -d.z)
	var p := atan2(d.y, Vector2(d.x, d.z).length())
	pl.pitch = p
	pl.head.rotation.x = p


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_together_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "all", "nocustomers": "1", "hour": "13"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	if not main.game_ready:
		quit(1)
		return

	print("Systeme")
	var wanted: Array = []
	for entry in main.SYSTEMS:
		var id := String(entry[0]) if entry is Array else String(entry.get("id", ""))
		var path := String(entry[1]) if entry is Array else String(entry.get("path", ""))
		if ResourceLoader.exists(path):
			wanted.append(id)
	for id in wanted:
		ok(main.systems.has(id), "System %s ist geladen" % id)
	var game_sys: Node = main.systems.get("game")
	var shops: Node = main.systems.get("shops")
	var crime: Node = main.systems.get("crime")
	var tram: Node = main.systems.get("tram")
	var traffic: Node = main.systems.get("traffic")
	if game_sys == null or shops == null or crime == null:
		print("  (Gerüst, Läden oder Überfälle fehlen: der Rest entfällt)")
		print("%d Prüfungen, %d Fehler" % [checks, failures])
		quit(1 if failures > 0 else 0)
		return
	main.patrol.enabled = false
	await frames(30)

	print("Läden auf der Karte")
	var enterable := 0
	var with_marker := 0
	for p in shops.all_shops():
		if bool(p.data.get("enterable", false)):
			enterable += 1
			if game_sys.markers.has_marker("shop:%s" % p.shop_id):
				with_marker += 1
	ok(enterable >= 20, "mindestens 20 Läden zum Betreten (%d)" % enterable)
	ok(with_marker == enterable, "jeder davon hat einen Marker (%d von %d)" % [with_marker, enterable])
	ok(game_sys.markers.has_marker("crime:dealer"), "der Waffenhändler steht auf der Karte")

	print("Überfall in einem echten Laden")
	var shop: Node = null
	for p in shops.all_shops():
		if bool(p.data.get("enterable", false)) and String(p.kind) == "kneipe":
			shop = p
			break
	ok(shop != null, "es gibt eine Kneipe zum Betreten")
	if shop != null:
		main.day_night.hour = 20.0
		GS.hour = 20.0
		await frames(4)
		ok(shop.is_open(), "die Kneipe hat um 20 Uhr geöffnet")
		await shops.enter(shop, false)
		await frames(10)
		ok(shops.current_shop() == shop, "der Spieler steht im Laden")
		var clerk: Node3D = shop.clerk
		ok(clerk != null and clerk.is_in_group("clerks"), "der Verkäufer steht da (Gruppe clerks)")
		ok(game_sys.stat("shops_entered") >= 1, "das Gerüst zählt den Besuch")
		ok(game_sys.player_pos().distance_to(shop.door_pos) < 0.1, "auf der Karte steht der Spieler an der Ladentür")
		if clerk != null:
			var pl: Node3D = main.player
			var turn: Basis = shops.rooms[shop.shop_id].global_basis if shops.in_house() else Basis.IDENTITY        # Räume im Haus sind gedreht
			pl.global_position = clerk.global_position + turn * Vector3(0.0, 0.1, 3.2)
			pl.velocity = Vector3.ZERO
			await frames(6)
			look_at_point(clerk.global_position + Vector3(0.0, 1.35, 0.0))
			var dirty0: float = GS.dirty
			EV.clear_history()
			crime.armory.give("pistol")
			crime.armory.spread_override = 0.0
			crime.armory.draw()
			await frames(int((CrimeBalance.ROBBERY_AIM_HOLD + 0.6) * 60.0))
			ok(crime.robbery.active, "Waffe auf den Verkäufer: der Überfall beginnt (Grund sonst: %s)" % crime.robbery.last_reason)
			ok(events_named("robbery_started").size() == 1, "Ereignis robbery_started")
			await frames(int((CrimeBalance.ROBBERY_ALARM_DELAY + 0.3) * 60.0))
			var alarms := events_named("alarm")
			ok(alarms.size() == 1, "der Verkäufer löst den Alarm aus")
			if alarms.size() == 1:
				var apos: Vector3 = alarms[0].get("pos", Vector3.ZERO)
				ok(apos.distance_to(shop.door_pos) < 3.0, "der Alarm zeigt auf die Ladentür draußen, nicht in den Innenraum")
			await frames(int(CrimeBalance.ROBBERY_TIME * 60.0) + 30)
			var fin := events_named("robbery_finished")
			ok(fin.size() == 1 and bool(fin[0].get("success", false)), "der Überfall gelingt")
			var range_v: Array = CrimeBalance.LOOT.get("kneipe", CrimeBalance.LOOT["default"])
			# Die Beute liegt auf dem Tresen (Auftrag rob2): erst hingehen, dann steckt der Spieler sie ein
			ok(crime.robbery.pile != null, "die Kassenkraft hat die Beute auf den Tresen gelegt")
			if crime.robbery.pile != null:
				main.player.global_position = crime.robbery.pile.global_position + (shops.rooms[shop.shop_id].global_basis if shops.in_house() else Basis.IDENTITY) * Vector3(0.0, 0.1, 1.2)
				await frames(6)
			var got: float = GS.dirty - dirty0
			ok(got >= float(range_v[0]) and got <= float(range_v[1]), "Beute als Schwarzgeld (%.0f €)" % got)
			ok(game_sys.stat("robberies") >= 1, "das Gerüst zählt den Überfall (%d)" % game_sys.stat("robberies"))
			ok(crime.robbery.is_locked(String(shop.shop_id)), "der Laden ist danach gesperrt")
			crime.armory.holster()
			await frames(10)
		crime.armory.draw()
		await frames(4)
		await shops.leave(false)
		await frames(10)
		ok(crime.armory.drawn(), "durch die Ladentür bleibt die Waffe in der Hand")
		crime.armory.holster()
		ok(shops.current_shop() == null, "wieder draußen")
		ok(main.player.global_position.distance_to(shop.door_pos) < 6.0, "der Spieler steht vor der Ladentür")

	print("Kontakte der Missionen")
	var contact: Node = null
	for id in game_sys.contacts.figures:
		contact = game_sys.contacts.figures[id]
		break
	ok(contact != null, "es gibt einen Kontakt")
	if contact != null:
		var res: Dictionary = contact.take_shot(Vector3.FORWARD, 100.0, contact.global_position + Vector3(0, 1, 4), contact.global_position + Vector3(0, 1.6, 0))
		ok(float(res.get("damage", 1.0)) == 0.0 and not contact.dead, "ein Auftraggeber stirbt nicht durch Schüsse")

	print("Anzeige")
	root.size = Vector2i(1280, 720)        # ohne Bildschirm ist das Fenster winzig, dann überlappt alles
	crime.armory.draw()
	await frames(20)
	print("         Fenster: ", root.get_visible_rect().size)
	var rects := {}
	var hud: Node = main.hud
	rects = hud.areas()                    # Auftrag 56: nur, was gerade zu sehen ist (alle Zustände misst check_hud)
	rects["Munition"] = (crime.hud_ui.ammo_panel as Control).get_global_rect()
	rects["Waffen-Leiste"] = (crime.hud_ui.bar_panel as Control).get_global_rect()
	ok(rects.has("Karte") or rects.size() >= 5, "sichtbar: %s" % ", ".join(PackedStringArray(rects.keys())))
	var names: Array = rects.keys()
	var clash := ""
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: Rect2 = rects[names[i]]
			var b: Rect2 = rects[names[j]]
			if a.size.x > 0.0 and b.size.x > 0.0 and a.intersects(b):
				clash += "%s / %s; " % [names[i], names[j]]
	ok(clash == "", "die Felder der Anzeige überlappen nicht (%s)" % clash)
	if clash != "":
		for key in names:
			print("         ", key, ": ", rects[key])
	crime.armory.holster()

	print("Pausenmenü")
	root.size = Vector2i(960, 540)         # kleines Fenster, etwa der Spiel-Reiter des Editors
	await frames(3)
	main.menus.open_pause()
	for i in 4:
		await process_frame
	var view: Vector2 = main.menus.root.get_viewport_rect().size
	var texts: Array = []
	var outside := ""
	for b in main.menus.root.find_children("*", "Button", true, false):
		var r: Rect2 = (b as Control).get_global_rect()
		texts.append((b as Button).text)
		if r.position.y < 0.0 or r.end.y > view.y or r.position.x < 0.0 or r.end.x > view.x:
			outside += "%s; " % (b as Button).text
	ok(texts.size() >= 8 and outside == "", "alle %d Knöpfe des Pausenmenüs liegen im Fenster %d × %d (%s)" % [texts.size(), int(view.x), int(view.y), outside])
	for button_text in ["Weiter", "Testmenü", "Klangprobe", "Beenden"]:
		ok(texts.has(button_text), "das Pausenmenü hat den Knopf „%s“" % button_text)
	main.menus.close()
	root.size = Vector2i(1280, 720)
	await frames(4)

	if traffic != null and tram != null:
		print("Verkehr und Bahn")
		await frames(600)
		var cars := get_nodes_in_group("traffic_vehicles").size()
		var trams := get_nodes_in_group("trams").size()
		ok(cars > 0, "Fahrzeuge im Verkehr (%d)" % cars)
		ok(trams > 0, "Bahnen unterwegs (%d)" % trams)
		var inside := 0
		for t in get_nodes_in_group("trams"):
			for v in get_nodes_in_group("traffic_vehicles"):
				if (t as Node3D).global_position.distance_to((v as Node3D).global_position) < 1.2:
					inside += 1
		ok(inside == 0, "kein Fahrzeug steckt in einer Bahn (%d)" % inside)

	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _panel_of(c: Control) -> Control:
	var n: Node = c
	while n != null and not (n is PanelContainer):
		n = n.get_parent()
	return n as Control if n != null else c

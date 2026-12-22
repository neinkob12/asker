extends Node
## Prüft die Anzeige (Auftrag 56, Strang hud) ohne die Stadt: keine Anzeige überlappt eine andere und keine ragt aus dem Bild, in allen
## Zuständen und Auflösungen; dazu Weg auf der Karte, Wegpunkt, Mitteilungen, Geldzähler und das Auswahlrad.
## Der Inhalt von `check_hud.gd`; eigene Datei, weil Skripte mit Autoloads im `--script`-Modus erst zur Laufzeit geladen werden dürfen.

const SIZES := [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3440, 1440), Vector2i(3840, 2160)]
var failures := 0
var checks := 0
var fx: Node
var root: Window


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func key(action: String, down: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func real(seconds: float) -> void:
	var t := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < t:
		await get_tree().process_frame


func run() -> int:
	root = get_tree().root
	fx = (load("res://tools/hud_fixture.gd") as GDScript).new()
	root.size = SIZES[0]
	add_child(fx)
	fx.build()
	await frames(3)
	await part_layout()
	Engine.max_fps = 30                    # ab hier geht es um Zeiten: 30 Bilder sind eine Sekunde, auch ohne --fixed-fps
	await part_values()
	await part_map()
	await part_wheel()
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	return failures


# --- Überlappungen ---

func part_layout() -> void:
	print("Aufteilung: jede Anzeige gegen jede andere")
	for s in SIZES:
		root.size = s
		await frames(3)
		var view: Vector2 = root.get_visible_rect().size
		var clash: Array = []
		var outside: Array = []
		var pairs := 0
		var most := 0
		for state in fx.STATES:
			await fx.apply(state)
			if fx.MENU_STATES.has(state):
				for p in fx.menus.root.find_children("*", "PanelContainer", false, false):
					if not Rect2(Vector2.ZERO, view).grow(0.5).encloses((p as Control).get_global_rect()):
						outside.append("%s: Fenster %s" % [state, (p as Control).get_global_rect()])
				continue
			if String(state).begins_with("auswahl"):
				if not Rect2(Vector2.ZERO, view).encloses(fx.wheel.view.area()):
					outside.append("%s: Rad" % state)
				continue
			var rects: Dictionary = fx.rects()
			if state in ["verhaftet", "gestorben"]:
				continue                          # Schwarzblende: nur das Band ist zu sehen
			most = maxi(most, rects.size())
			var names: Array = rects.keys()
			for i in names.size():
				var a: Rect2 = rects[names[i]]
				if names[i] == "Band":
					a = Rect2(a.position.x + a.size.x * 0.15, a.position.y, a.size.x * 0.7, a.size.y)      # Schrift steht in der Mitte
				if not Rect2(Vector2.ZERO, view).grow(0.5).encloses(a):
					outside.append("%s: %s %s" % [state, names[i], a])
				for j in range(i + 1, names.size()):
					pairs += 1
					var b: Rect2 = rects[names[j]]
					if names[j] == "Band":
						b = Rect2(b.position.x + b.size.x * 0.15, b.position.y, b.size.x * 0.7, b.size.y)
					if a.grow(-1.0).intersects(b.grow(-1.0)):
						clash.append("%s: %s %s / %s %s" % [state, names[i], a, names[j], b])
		ok(clash.is_empty() and pairs > 200, "%d × %d (Maßstab %.2f): %d Paare, bis %d Anzeigen zugleich, keine Überlappung" % [s.x, s.y, fx.hud.ui_scale, pairs, most])
		for c in clash:
			print("           ", c)
		ok(outside.is_empty(), "%d × %d: alles liegt im Bild" % [s.x, s.y])
		for c in outside:
			print("           ", c)
	root.size = Vector2i(1600, 900)
	await frames(3)


# --- Werte und Mitteilungen ---

func part_values() -> void:
	var tight: Array = []
	for street in ["Rheinufer-Promenade", "Severinstraße", "Kurt-Hackenberg-Platz am Rheinufer", "Ring"]:
		fx.hud.set_place(street)
		await frames(2)
		var l: Label = fx.hud.place_label
		if l.size.x + 0.5 < UiStyle.text_width(street, l.get_theme_font_size("font_size"), UiStyle.F.BOLD):
			tight.append(street)
	ok(tight.is_empty(), "Straßennamen passen ganz über die Karte %s" % [tight])
	print("Werte und Mitteilungen")
	var hud = fx.hud
	fx.clear()
	await real(0.1)
	await frames(60)
	ok(not hud.money_clean.visible and not hud.money_dirty.visible and not hud.count_goods.visible and not hud.attention_row.visible, "in Ruhe sind Geld, Ware und Aufmerksamkeit ausgeblendet")
	ok(hud.vitals.is_visible_in_tree() and hud.slot_minimap.is_visible_in_tree() and hud.clock_label.is_visible_in_tree(), "Karte, Gesundheit und Uhr stehen immer")
	var gs := root.get_node("GameState")
	gs.dirty += 145.0
	gs.changed.emit()
	await frames(8)
	ok(hud.money_dirty.visible and is_equal_approx(hud.money_dirty.delta_sum, 145.0) and not hud.money_clean.visible, "nur die geänderte Sorte erscheint, mit +145")
	gs.dirty -= 45.0
	gs.changed.emit()
	await frames(2)
	ok(is_equal_approx(hud.money_dirty.delta_sum, 100.0), "schnelle Änderungen werden zusammengezählt")
	await frames(300)
	ok(not hud.money_dirty.visible and is_equal_approx(hud.money_dirty.shown, gs.dirty), "nach ein paar Sekunden ist sie weg, der Zähler steht auf dem richtigen Stand")
	var n: int = hud.toasts.get_child_count()
	gs.toast.emit("+45 €", "gain")
	ok(hud.toasts.get_child_count() == n, "reine Geldbeträge werden keine Mitteilung")
	gs.toast.emit("Hein: „Nicht so laut.“", "info")
	ok(hud.toasts.get_child_count() == n and hud.subtitle.visible and hud.subtitle.get_parsed_text() == "Hein: Nicht so laut.", "Gesagtes steht als Untertitel (%s)" % hud.subtitle.get_parsed_text())
	for i in 7:
		hud.toast("Meldung %d" % i, "info")
	await frames(2)
	ok(hud.toasts.get_child_count() == 4, "höchstens vier Mitteilungen stehen gestapelt")
	hud.toast("Meldung 6", "info")
	ok(hud.toasts.get_child_count() == 4, "dieselbe Meldung steht nicht doppelt")
	ok(UiStyle.colorize("Bring das Paket zu Kalle, 150 €.", {"Kalle": UiStyle.MISSION}).count("[color") == 2, "Schlüsselwörter und Beträge im Ziel sind farbig")
	ok(UiStyle.colorize("Kallendresser", {"Kalle": UiStyle.MISSION}).count("[color") == 0, "nur ganze Wörter werden gefärbt")
	for f in UiStyle.FILES.values():
		ok(ResourceLoader.exists(UiStyle.FONT_DIR + f), "Schrift %s liegt bei" % f)
	ok(FileAccess.file_exists("res://assets/fonts/OFL.txt"), "die Lizenz der Schrift liegt bei")
	for id in WeaponDefs.ORDER:
		ok(not HudIcons.shape(id).is_empty(), "Silhouette für %s kommt aus dem Modell" % id)


# --- Karte und Weg ---

func part_map() -> void:
	print("Karte und Weg")
	fx.clear()
	var net: MapNet = fx.sys.nav.net
	ok(net.ok and net.points.size() > 800 and net.names.size() > 40, "Wegenetz geladen: %d Punkte, %d Straßennamen" % [net.points.size(), net.names.size()])
	ok(MapView.layers().size() >= 9, "gezeichnete Karte hat %d Ebenen" % MapView.layers().size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var found := 0
	var straight := 0.0
	var longest := 0.0
	var off := 0.0
	for i in 60:
		var a: Vector2 = net.points[rng.randi() % net.points.size()]
		var b: Vector2 = net.points[rng.randi() % net.points.size()]
		var t0 := Time.get_ticks_usec()
		var line := net.route(a, b, i % 2 == 0)
		longest = maxf(longest, (Time.get_ticks_usec() - t0) / 1000.0)
		if line.size() < 2:
			continue
		found += 1
		straight += MapNet.length_of(line) / maxf(a.distance_to(b), 1.0)
		for k in line.size() - 2:
			off = maxf(off, float(net.nearest(line[k].lerp(line[k + 1], 0.5)).get("dist", 99.0)))
	ok(found >= 58, "Wege zwischen zufälligen Punkten: %d von 60 gefunden" % found)
	ok(off < 1.5, "jeder Weg läuft auf Straßen und Wegen (größter Abstand %.2f m)" % off)
	print("         Umweg im Mittel %.2f, längste Rechnung %.2f ms" % [straight / maxi(found, 1), longest])
	fx.pos = Vector3(60, 0, 38)
	fx.sys.nav.set_waypoint(Vector2(-120, -160))
	await frames(12)
	var nav: Navigator = fx.sys.nav
	ok(nav.kind == "waypoint" and nav.line.size() > 4 and nav.distance > 200.0, "Wegpunkt gesetzt: %d m über %d Punkte" % [int(nav.distance), nav.line.size()])
	var before := nav.distance
	var calc := nav.computed
	var on_way: Vector2 = nav.line[0].lerp(nav.line[1], 0.9)
	fx.pos = Vector3(on_way.x, 0, on_way.y)
	await frames(12)
	ok(nav.distance < before and nav.computed == calc, "unterwegs schrumpft die Linie, ohne neu zu rechnen (%d -> %d m)" % [int(before), int(nav.distance)])
	fx.pos = Vector3(-120, 0, -156)
	await frames(12)
	ok(nav.waypoint == null and nav.kind == "" and not fx.sys.markers.has_marker("waypoint"), "am Ziel verschwindet der Wegpunkt")
	fx.pos = Vector3(60, 0, 38)
	var map: Minimap = fx.sys.minimap
	var c := map.size * Minimap.PLAYER_AT
	var far := map.place(c + Vector2(900, -40), c)
	ok(not far["inside"] and is_equal_approx((far["pos"] as Vector2).x, map.size.x - Minimap.RIM), "was außerhalb liegt, klemmt am Rand")
	for o in get_tree().get_nodes_in_group("officers"):
		(o as Node).remove_from_group("officers")
	await frames(20)
	var d0 := map.draws
	await frames(60)
	ok(map.draws - d0 <= 6, "steht der Spieler still, wird die Karte kaum neu gezeichnet (%d-mal in 60 Bildern)" % (map.draws - d0))
	# große Karte
	fx.menus.close()
	var content: Control = BigMap.build(fx.sys, fx.sys.markers)
	fx.menus.open_custom("map", content, 420.0)
	await frames(6)
	var big := content.get_child(1) as BigMap
	var w := Vector2(-200, 50)
	ok(big.to_world(big.to_map(w)).distance_to(w) < 0.01, "große Karte: Bild und Welt passen zusammen")
	var under := big.to_world(Vector2(300, 200))
	big.zoom_at(Vector2(300, 200), 2.0)
	ok(big.to_world(Vector2(300, 200)).distance_to(under) < 1.0, "Zoomen hält die Stelle unter dem Zeiger fest")
	big.click(Vector2(320, 260))
	ok(nav.waypoint != null and nav.line.size() > 1, "ein Klick setzt den Wegpunkt samt Weg")
	fx.menus.close()
	nav.clear_waypoint()


# --- Auswahlrad ---

func send_event(what: String, d: Dictionary) -> void:
	root.get_node("Events").send(what, d)


func part_wheel() -> void:
	print("Auswahlrad")
	fx.clear()
	await frames(4)
	var wh = fx.wheel
	var arm = fx.crime.armory
	ok(InputMap.has_action("wheel"), "Tab ist angemeldet")
	var extra := {"n": 0}
	var knuckles := {}
	fx.wheel.collect()
	for g in fx.wheel.groups:
		for it in g["items"]:
			if it["id"] == "knuckles":
				knuckles = {"group": g["id"], "count": it.get("count", "")}
	ok(knuckles.get("group", "") == "melee" and String(knuckles.get("count", "x")) == "", "Schlagring liegt im Fach Nahkampf, ohne Munition (%s)" % knuckles)
	send_event("phone_opened", {"width": 444.0})
	ok(not fx.wheel.can_open(), "mit offenem Handy geht das Rad nicht auf")
	send_event("phone_closed", {})
	ok(fx.wheel.can_open(), "danach wieder")
	var bring := func(d: Dictionary) -> void:
		(d["items"] as Array).append({"id": "verband", "group": "consume", "name": "Verband", "icon": "bandage", "count": "×2", "use": func() -> void: extra["n"] += 1})
	var ev := root.get_node("Events")
	ev.on("wheel_collect", bring)
	ok(wh.open_wheel(), "das Rad geht auf")
	ok(Engine.time_scale < 0.3 and Engine.physics_ticks_per_second == WheelBalance.SLOW_TICKS, "die Zeit läuft langsam (%.2f)" % Engine.time_scale)
	var counts := {}
	for g in wh.groups:
		counts[g["id"]] = (g["items"] as Array).size()
	ok(counts["handgun"] == 2 and counts["shotgun"] == 1 and counts["smg"] == 1 and counts["melee"] >= 2 and counts["fists"] == 1 and counts["consume"] == 2, "Fächer sind gefüllt: %s" % counts)
	wh.move_pointer(Vector2(0, -80))
	ok(wh.groups[wh.picked]["id"] == "handgun" and wh.selected()["id"] == "pistol", "Maus nach oben wählt die Pistolen")
	wh.scroll(1)
	ok(wh.selected()["id"] == "revolver", "das Mausrad blättert im Fach")
	wh.scroll(1)
	ok(wh.selected()["id"] == "shotgun", "und geht im nächsten Fach weiter")
	ok(wh.selected()["count"] == "9 / 12" and (wh.selected()["stats"] as Array).size() == 3, "Munition und Werte stehen dabei")
	wh.pointer = Vector2.ZERO
	for i in 7:
		var a := -PI * 0.5 + TAU * i / 7.0
		wh.pointer = Vector2.ZERO
		wh.move_pointer(Vector2.from_angle(a) * 100.0)
		if wh.picked != i:
			ok(false, "Richtung %d trifft Fach %d" % [i, wh.picked])
	wh.select_group(3)
	wh.picked_item["consume"] = 1
	wh.close(true)
	ok(extra["n"] == 1, "ein fremder Eintrag (über `wheel_collect`) wird ausgeführt")
	ok(is_equal_approx(Engine.time_scale, 1.0) and Engine.physics_ticks_per_second == 60, "danach läuft die Zeit wieder normal")
	ev.off("wheel_collect", bring)
	fx.mode = "car"
	wh.open_wheel()
	var bad: Array = []
	for g in wh.groups:
		for it in g["items"]:
			if it.has("weapon") and bool(it["ok"]) != ActionsBalance.DRIVEBY_ALLOWED.has(it["id"]):
				bad.append(it["id"])
	ok(bad.is_empty(), "im Auto sind nur die erlaubten Waffen wählbar")
	wh.close(false)
	fx.mode = "bike"
	ok(not wh.open_wheel(), "auf dem Rad bleibt es zu")
	fx.mode = ""
	fx.menus.open_pause()
	ok(not wh.open_wheel(), "in einem Fenster bleibt es zu")
	fx.menus.close()
	await frames(3)
	key("wheel", true)
	await real(WheelBalance.HOLD_SECONDS + 0.12)
	ok(wh.open, "Tab halten öffnet es")
	root.get_node("GameState").down = true
	await frames(3)
	ok(not wh.open and is_equal_approx(Engine.time_scale, 1.0), "geht der Spieler zu Boden, schließt es und die Zeit läuft normal")
	root.get_node("GameState").down = false
	key("wheel", false)
	await frames(2)

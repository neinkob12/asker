extends Node
## Rumpf von `check_ui_input.gd`: drückt Tasten und bewegt die Maus über `Input.parse_input_event`, so wie ein Spieler, und sieht nach, ob
## sich öffnet, was soll, ob die Auswahl ankommt und ob der Mausfang, die Zeit und die Steuerung danach wieder stimmen.
## Mit `--out=` entstehen dabei Bilder aus dem laufenden Spiel.

const CAPTURED := Input.MOUSE_MODE_CAPTURED
const VISIBLE_ := Input.MOUSE_MODE_VISIBLE

var main: Node
var checks := 0
var bad := 0
var out := ""
var only := PackedStringArray()
var mouse := Vector2(640, 360)


func arg(key: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		bad += 1
		print("  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Echte Sekunden (die Zeitlupe des Rads zählt nicht).
func wait(sec: float) -> void:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code, true)
	await frames(1)
	key(code, false)
	await frames(3)


## Tab halten, bis das Rad steht (auf diesem Rechner ist ein Bild manchmal so lang wie ein kurzer Druck).
func hold_tab() -> void:
	key(KEY_TAB, true)
	var end := Time.get_ticks_msec() + 3000
	while not main.systems["wheel"].open and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	await frames(3)


## Mausbewegung wie bei gefangener Maus: nur der Weg zählt.
func move(rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = rel
	e.screen_relative = rel
	e.position = mouse
	e.global_position = mouse
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## Zeiger auf einen Punkt des Fensters (in Bildpunkten).
func point(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = at - mouse
	e.screen_relative = e.relative
	mouse = at
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func button(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.position = mouse
	e.global_position = mouse
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func click(at: Vector2, b := MOUSE_BUTTON_LEFT) -> void:
	point(at)
	await frames(2)
	button(b, true)
	await frames(2)
	button(b, false)
	await frames(3)


func center_of(c: Control) -> Vector2:
	return c.get_viewport().get_screen_transform() * c.get_global_transform_with_canvas() * (c.size * 0.5)


func find_button(from: Node, text: String) -> Button:
	for b in from.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(text) and (b as Button).is_visible_in_tree():
			return b
	return null


func click_button(from: Node, text: String) -> bool:
	var b := find_button(from, text)
	if b == null:
		print("         kein Knopf „%s“" % text)
		return false
	await click(center_of(b))
	return true


func shot(name: String) -> void:
	if out == "":
		return
	get_viewport().disable_3d = false
	await frames(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("         Bild ", name)
	get_viewport().disable_3d = true


## Keine Polizei, keine Blende, gesund und am Startplatz.
func calm() -> void:
	main.systems["wanted"].set_level(0)
	main.systems["cheats"].calm_police()
	main.systems["crime"].armory.holster()
	var n := 0
	while (main.busy_scene or GameState.down) and n < 1500:
		await get_tree().process_frame
		n += 1
	for o in main.patrol.officers:                    # sie sollen nicht mitten in der Prüfung verhaften
		(o as Node3D).global_position = home + Vector3(150, 0.3, 90)
	GameState.health = 100.0
	if main.current_vehicle != null:
		main.exit_vehicle()
	main.player.global_position = home
	main.player.velocity = Vector3.ZERO
	await frames(5)


## Alles wie vorher: Maus gefangen, Zeit normal, Baum läuft, der Blick folgt der Maus.
func playing(what: String, look := true) -> void:
	await frames(3)
	ok(Input.mouse_mode == CAPTURED and is_equal_approx(Engine.time_scale, 1.0) and Engine.physics_ticks_per_second == ticks and not get_tree().paused,
			"%s: Maus gefangen (%d), Zeit %.2f, %d Schritte, Pause %s" % [what, Input.mouse_mode, Engine.time_scale, Engine.physics_ticks_per_second, get_tree().paused])
	if look:
		var y: float = main.player.rotation.y
		move(Vector2(60, 0))
		await frames(2)
		ok(absf(angle_difference(y, main.player.rotation.y)) > 0.01, "%s: der Blick folgt der Maus wieder" % what)
		move(Vector2(-60, 0))


var ticks := 60
var home := Vector3.ZERO


func run() -> int:
	out = arg("out")
	only = arg("only").split(",", false)
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
	GameState.save_path = "user://check_ui_input.json"
	GameState.autosave_enabled = false
	GameState.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "hour": arg("hour", "20")}
	get_tree().root.add_child(main)
	get_viewport().disable_3d = true
	var n := 0
	while not main.game_ready and n < 3000:
		await get_tree().process_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	if not main.game_ready:
		return bad
	ticks = Engine.physics_ticks_per_second
	main.day_night.running = false
	await wait(1.0)
	home = main.player.global_position
	for part in ["menue", "stande", "welt", "rad", "handy", "karte", "handel", "auto", "einsatz", "tod"]:
		if only.is_empty() or only.has(part):
			print("== ", part)
			await calm()
			await call("_" + part)
	print("%d Prüfungen, %d Fehler" % [checks, bad])
	GameState.delete_save()
	return bad


# ====================================================================================================== Rad

func _rad() -> void:
	var w: Node = main.systems["wheel"]
	var a: Armory = main.systems["crime"].armory
	for id in ["pistol", "smg", "knife", "bat", "shotgun"]:
		a.give(id)
	a.holster()
	GameState.joints = 3
	await frames(3)
	await hold_tab()
	ok(w.open and Engine.time_scale < 0.2, "Tab halten öffnet das Rad, die Zeit läuft langsam (%.2f)" % Engine.time_scale)
	ok(Input.mouse_mode == Input.MOUSE_MODE_CONFINED_HIDDEN, "der Zeiger ist unsichtbar und bleibt im Fenster")
	var y: float = main.player.rotation.y
	for i in 6:
		move(Vector2(0, -25))
		await frames(1)
	ok(w.groups[w.picked]["id"] == "handgun", "Maus nach oben: Pistolen (%s)" % w.groups[w.picked]["id"])
	ok(is_equal_approx(y, main.player.rotation.y) and not main.player.blocking, "der Blick steht solange still")
	await shot("rad")
	button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	button(MOUSE_BUTTON_LEFT, false)
	ok(w.open and main.player.hands.punch_side >= 0 and a.current == "fists", "ein Klick im Rad schlägt und schießt nicht")
	key(KEY_TAB, false)
	await frames(3)
	ok(not w.open and a.current == "pistol", "Loslassen nimmt die Pistole (%s)" % a.current)
	await playing("nach dem Rad")
	await wait(0.6)
	await tap(KEY_TAB)
	ok(not w.open and a.current == "fists", "Tab kurz: zurück zu den Fäusten (%s)" % a.current)
	await wait(0.6)
	await tap(KEY_TAB)
	ok(a.current == "pistol", "noch einmal: wieder die Pistole (%s)" % a.current)
	await hold_tab()
	button(MOUSE_BUTTON_WHEEL_DOWN, true)
	button(MOUSE_BUTTON_WHEEL_DOWN, false)
	await frames(2)
	var by_wheel := String(w.selected().get("id", ""))
	key(KEY_TAB, false)
	await frames(3)
	ok(by_wheel != "pistol" and a.current == by_wheel, "das Mausrad blättert weiter (%s, in der Hand %s)" % [by_wheel, a.current])
	await hold_tab()
	var before := String(a.current)
	move(Vector2(0, -90))
	await tap(KEY_ESCAPE)
	ok(not w.open and not main.menus.is_open() and a.current == before, "Esc bricht ab, ohne Pause und ohne Wechsel")
	key(KEY_TAB, false)
	await frames(3)
	ok(a.current == before, "das Loslassen danach wechselt nichts")
	await playing("nach dem Abbruch")
	a.holster()


# ====================================================================================================== Handy

func _handy() -> void:
	var ph: Node = main.systems["deal"].phone
	await tap(KEY_P)
	await wait(0.4)
	ok(ph._open and Input.mouse_mode == VISIBLE_, "P öffnet das Handy, der Zeiger ist da")
	ok(not get_tree().paused, "das Spiel läuft weiter")
	var codes := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
	var apps := []
	for c in codes:
		await tap(c)
		apps.append(ph.app)
	ok(apps.size() == 5 and apps[0] != apps[1] and apps[3] != apps[4], "1 bis 5 wechseln die Apps (%s)" % [apps])
	ok(not main.systems["crime"].armory.armed(), "die Ziffern ziehen dabei keine Waffe")
	var tab: Control = ph._tabs[apps[0]]
	var punches: float = main.player.punch_cooldown
	await click(center_of(tab))
	ok(ph.app == apps[0], "Klick auf ein App-Symbol wechselt (%s)" % ph.app)
	ok(main.player.punch_cooldown <= maxf(punches, 0.0), "der Klick schlägt nicht zu")
	await shot("handy")
	var pos: Vector3 = main.player.global_position
	key(KEY_W, true)
	await wait(0.5)
	key(KEY_W, false)
	ok(pos.distance_to(main.player.global_position) > 0.05, "Laufen geht mit offenem Handy (%.2f m)" % pos.distance_to(main.player.global_position))
	key(KEY_TAB, true)
	await wait(0.35)
	ok(not main.systems["wheel"].open, "das Rad bleibt zu, solange das Handy offen ist")
	key(KEY_TAB, false)
	await tap(KEY_ESCAPE)
	await wait(0.3)
	ok(not ph._open and not main.menus.is_open(), "Esc schließt nur das Handy")
	await playing("nach dem Handy")
	await tap(KEY_P)
	await tap(KEY_P)
	ok(not ph._open, "P schließt es auch")
	await playing("nach P")
	await tap(KEY_P)
	await tap(KEY_M)
	await frames(4)
	ok(main.menus.kind == "map" and not ph._open and Input.mouse_mode == VISIBLE_, "M aus dem Handy heraus: Karte auf, Handy zu, Zeiger da")
	await tap(KEY_M)
	await playing("nach Handy und Karte")


# ====================================================================================================== Karte

func _karte() -> void:
	await tap(KEY_M)
	await wait(0.3)
	ok(main.menus.kind == "map" and get_tree().paused and Input.mouse_mode == VISIBLE_, "M öffnet die Karte und hält an")
	var map: Control = null
	for c in main.menus.root.find_children("*", "Control", true, false):
		if c is BigMap:
			map = c
	ok(map != null, "Kartenfläche ist da")
	if map == null:
		return
	var nav: Navigator = main.systems["game"].nav
	var z: float = map.zoom
	var mid := center_of(map)
	point(mid)
	for i in 3:
		button(MOUSE_BUTTON_WHEEL_UP, true)
		button(MOUSE_BUTTON_WHEEL_UP, false)
		await frames(2)
	ok(map.zoom > z * 1.4, "das Mausrad holt heran (%.2f auf %.2f)" % [z, map.zoom])
	var c0: Vector2 = map.center
	button(MOUSE_BUTTON_LEFT, true)
	for i in 5:
		point(mouse + Vector2(-22, 8))
		await frames(1)
	button(MOUSE_BUTTON_LEFT, false)
	await frames(2)
	ok(map.center.distance_to(c0) > 5.0 and nav.waypoint == null, "Ziehen verschiebt und setzt keinen Wegpunkt")
	await click(mid + Vector2(130, -70))
	ok(nav.waypoint != null, "Klick setzt den Wegpunkt")
	await shot("karte")
	await tap(KEY_ESCAPE)
	await wait(0.2)
	ok(not main.menus.is_open() and nav.waypoint != null, "Esc schließt, der Wegpunkt bleibt")
	await playing("nach der Karte")
	await shot("wegpunkt")
	await tap(KEY_M)
	await wait(0.2)
	await click(mid, MOUSE_BUTTON_RIGHT)
	ok(nav.waypoint == null, "Rechtsklick nimmt ihn weg")
	await tap(KEY_M)
	ok(not main.menus.is_open(), "M schließt die Karte")
	await playing("nach M")


# ====================================================================================================== Menüs

func _menue() -> void:
	await shot("start")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	ok(main.menus.kind == "pause" and get_tree().paused and Input.mouse_mode == VISIBLE_, "Esc: Pause, Zeiger da")
	await shot("pause")
	await tap(KEY_P)
	key(KEY_TAB, true)
	await wait(0.35)
	key(KEY_TAB, false)
	ok(not main.systems["deal"].phone._open and not main.systems["wheel"].open, "in der Pause gehen weder Handy noch Rad auf")
	for e in main.menus.pause_pages:
		var label := String(e["label"])
		await click_button(main.menus.root, label)
		await wait(0.2)
		ok(main.menus.kind == "page", "Seite „%s“ öffnet sich" % label)
		await shot("seite_%s" % label.to_lower().replace(" ", "_").replace("ü", "ue"))
		await tap(KEY_ESCAPE)
		await wait(0.1)
		ok(main.menus.kind == "pause", "Esc führt zurück zur Pause")
	await click_button(main.menus.root, "Tasten")
	await wait(0.2)
	ok(main.menus.kind == "keys", "Tasten-Seite")
	await shot("tasten")
	await tap(KEY_ESCAPE)
	await click_button(main.menus.root, "Weiter")
	ok(not main.menus.is_open(), "„Weiter“ schließt")
	await playing("nach der Pause")
	await tap(KEY_F9)
	ok(main.menus.kind == "confirm", "F9 fragt nach")
	await wait(0.2)
	await shot("neues_spiel")
	await tap(KEY_ESCAPE)
	await playing("nach der Rückfrage")


# ====================================================================================================== Spielstände und Hauptmenü (Auftrag 56)

func _panel() -> SavePanel:
	for c in main.menus.root.find_children("*", "VBoxContainer", true, false):
		if c is SavePanel:
			return c
	return null


## Holt einen Knopf der Liste ins Bild und klickt ihn.
func _click_row(text: String, last := false) -> bool:
	var hit: Button
	for b: Button in _panel().find_children("*", "Button", true, false):
		if b.text.strip_edges() == text:
			hit = b
			if not last:
				break
	if hit == null:
		print("         kein Knopf „%s“" % text)
		return false
	(_panel().find_child("Liste", true, false) as ScrollContainer).ensure_control_visible(hit)
	await frames(3)
	await click(center_of(hit))
	return true


func _loaded() -> void:
	await frames(2)
	while main.systems["saves"].loading:
		await get_tree().process_frame
	await wait(1.0)


func _stande() -> void:
	var saves: Node = main.systems["saves"]
	SaveStore.dir = "user://check_ui_saves/"
	for n in range(1, 7):
		SaveStore.delete(SaveStore.slot_path(n))
	GameState.dirty = 420.0
	await tap(KEY_ESCAPE)
	await wait(0.2)
	await click_button(main.menus.root, "Spielstände")
	await wait(0.3)
	ok(_panel() != null, "Klick auf „Spielstände“ öffnet die Ladeseite")
	await _click_row("Speichern")
	ok(is_equal_approx(float(SaveStore.head(SaveStore.slot_path(1)).get("dirty", 0.0)), 420.0), "Klick auf „Speichern“ füllt Platz 1")
	await shot("ladeseite")
	var list := _panel().find_child("Liste", true, false) as ScrollContainer
	point(center_of(list))
	var y := list.scroll_vertical
	for i in 6:
		button(MOUSE_BUTTON_WHEEL_DOWN, true)
		button(MOUSE_BUTTON_WHEEL_DOWN, false)
		await frames(2)
	ok(list.scroll_vertical > y, "das Mausrad blättert zu den Testspielständen (%d)" % list.scroll_vertical)
	await shot("ladeseite_tests")
	GameState.dirty = 1.0
	list.scroll_vertical = 0
	await frames(2)
	await _click_row("Laden")
	await _loaded()
	ok(is_equal_approx(GameState.dirty, 420.0) and not main.menus.is_open(), "Klick auf „Laden“ bringt den Stand zurück")
	await playing("nach dem Laden")
	await tap(KEY_ESCAPE)
	await wait(0.2)
	await click_button(main.menus.root, "Spielstände")
	await wait(0.2)
	await _click_row("Löschen", true)
	await shot("ladeseite_rueckfrage")
	await _click_row("Ja")
	ok(not FileAccess.file_exists(SaveStore.slot_path(1)), "Löschen mit Rückfrage")
	await tap(KEY_ESCAPE)
	ok(main.menus.kind == "pause", "Esc führt zurück zur Pause")
	await tap(KEY_ESCAPE)
	await playing("nach der Ladeseite")

	# Hauptmenü
	GameState.dirty = 430.0
	GameState.save()
	saves.main_menu = MainMenu.new(saves)
	saves.add_child(saves.main_menu)
	saves.main_menu.open()
	await wait(1.5)
	ok(main.menus.kind == "main" and Input.mouse_mode == VISIBLE_ and not get_tree().paused, "Hauptmenü: Zeiger da, die Kulisse läuft")
	await shot("hauptmenue")
	await tap(KEY_ESCAPE)
	await tap(KEY_P)
	await tap(KEY_M)
	ok(main.menus.kind == "main" and not main.systems["deal"].phone._open, "Esc, P und M tun dort nichts")
	await click_button(main.menus.root, "Einstellungen")
	await wait(0.2)
	ok(main.menus.kind == "page", "„Einstellungen“ öffnet sich")
	await shot("hauptmenue_einstellungen")
	await tap(KEY_ESCAPE)
	ok(main.menus.kind == "main", "Esc führt zurück ins Hauptmenü")
	await click_button(main.menus.root, "Laden")
	await wait(0.2)
	ok(_panel() != null and find_button(_panel(), "Speichern") == null, "„Laden“ zeigt die Stände ohne Speichern")
	await shot("hauptmenue_laden")
	await click_button(main.menus.root, "Zurück")
	await click_button(main.menus.root, "Neues Spiel")
	await wait(0.2)
	ok(main.menus.kind == "confirm", "„Neues Spiel“ fragt nach, wenn ein Stand da ist")
	await click_button(main.menus.root, "Nein")
	ok(main.menus.kind == "main", "„Nein“ führt zurück")
	await click_button(main.menus.root, "Weiterspielen")
	await _loaded()
	ok(is_equal_approx(GameState.dirty, 430.0) and main.hud.visible and not saves.in_menu, "„Weiterspielen“ lädt den eigenen Stand")
	await playing("nach dem Hauptmenü")
	saves.main_menu = MainMenu.new(saves)
	saves.add_child(saves.main_menu)
	saves.main_menu.open()
	await wait(0.5)
	await click_button(main.menus.root, "Neues Spiel")
	await click_button(main.menus.root, "Ja, neu anfangen")
	await wait(1.0)
	ok(not saves.in_menu and is_equal_approx(GameState.dirty, Balance.START_DIRTY), "„Neues Spiel“ fängt von vorn an (%d €)" % int(GameState.dirty))
	await wait(4.0)                                          # Aufwachen zu Hause, wenn die Wohnung mitspielt
	await playing("nach dem neuen Spiel")


# ====================================================================================================== Ziele in der Welt

func _look(from: Vector3, at: Vector3) -> void:
	var p: Player = main.player
	p.global_position = from
	p.velocity = Vector3.ZERO
	await frames(3)
	var d: Vector3 = at - p.camera.global_position
	p.rotation.y = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p.head.rotation.x = p.pitch
	await frames(3)


## Zeichen über Leuten und Orten, nah und weit; nichts davon darf die Straße einfärben.
func _welt() -> void:
	var yaw: float = main.player.rotation.y
	var spot := home + Vector3(-sin(yaw), 0, -cos(yaw)) * 6.0
	Events.send("marker_add", {"id": "probe", "pos": spot, "label": "Übergabe", "kind": "mission"})
	for back in [0.0, -4.0]:
		await _look(home - Vector3(-sin(yaw), 0, -cos(yaw)) * float(back), spot + Vector3(0, 1.2, 0))
		await shot("ziel_nah_%d" % int(6.0 + back))
	var far := home + Vector3(-sin(yaw), 0, -cos(yaw)) * 34.0
	Events.send("marker_add", {"id": "probe", "pos": far, "label": "Übergabe", "kind": "mission"})
	await _look(home, far + Vector3(0, 1.2, 0))
	await shot("ziel_mittel")
	var ring := main.get_node_or_null("Marker_probe") as MeshInstance3D
	ok(ring != null and not ring.visible, "der Ring am Boden ist auf 34 m weg")
	Events.send("marker_remove", {"id": "probe"})
	var who: Node3D = null
	for n in main.systems["game"].markers.all():
		if n["follows"] and GameBalance.WORLD_MARKER_KINDS.has(n["kind"]):
			who = main.systems["game"].markers._items[n["id"]]["node"]
	if who != null:
		await _look(who.global_position + Vector3(0, 0.1, 5.0), who.global_position + Vector3(0, 1.3, 0))
		await shot("ziel_person")
	await _look(home, home + Vector3(-sin(yaw), 1.5, -cos(yaw)))


# ====================================================================================================== Handel und Auftrag

func _handel() -> void:
	var c: Pedestrian = main.customers.active[0]
	await _look(c.global_position + Vector3(0, 0.1, 2.0), c.global_position + Vector3(0, 1.45, 0))
	c.look_yaw = PI
	c.model.rotation.y = PI
	await frames(5)
	main.menus.open_trade(main.customers.start_trade(c), c)
	await wait(0.5)
	ok(main.menus.kind == "trade" and Input.mouse_mode == VISIBLE_, "Verhandeln: Fenster auf, Zeiger da")
	await shot("verhandeln")
	await tap(KEY_ESCAPE)
	await playing("nach dem Verhandeln")
	main.player.global_position = main.respawn_point + Vector3(0, 0, 1.0)
	main.player.rotation.y = main.respawn_yaw
	await frames(5)
	main.menus.open_shop(main.hein)
	await wait(0.5)
	ok(main.menus.kind == "shop", "Einkauf bei Hein")
	await shot("hein")
	await tap(KEY_ESCAPE)
	await playing("nach dem Einkauf")
	await calm()
	var g: Node = main.systems["game"]
	ok(g.start_mission("demo_paket"), "Auftrag beginnt")
	await wait(1.2)
	await shot("auftrag")
	await wait(4.0)
	await shot("auftrag_ziel")
	await tap(KEY_L)
	await wait(0.2)
	ok(main.menus.kind == "missions", "L zeigt zu Fuß die Missionen")
	await shot("missionen")
	await tap(KEY_L)
	await playing("nach den Missionen")
	g.abort_mission()
	GameState.set_attention(0.0)
	var a: Armory = main.systems["crime"].armory
	a.give("pistol")
	a.draw("pistol")
	main.systems["wanted"].set_level(3)
	GameState.add_dirty(45.0, true)
	await wait(0.8)
	await shot("fuss_fahndung")


# ====================================================================================================== Im Auto

func _put_car() -> Vehicle:
	var v: Vehicle = main.spawn_vehicle("limousine", Color(0.1, 0.16, 0.3), Transform3D(Basis(Vector3.UP, main.player.rotation.y), main.player.global_position + Vector3(0, 0.3, 0)))
	await get_tree().physics_frame
	main.enter_vehicle(v)
	await wait(0.4)
	return v


func _auto() -> void:
	var a: Armory = main.systems["crime"].armory
	for id in ["pistol", "smg", "shotgun"]:
		a.give(id)
	a.holster()
	var w: Node = main.systems["wheel"]
	var ph: Node = main.systems["deal"].phone
	var v := await _put_car()
	await hold_tab()
	ok(w.open, "im Auto geht das Rad auf")
	for i in 4:
		move(Vector2(0, -30))
	await frames(2)
	await shot("rad_auto")
	key(KEY_TAB, false)
	await frames(3)
	ok(a.current == "pistol", "Pistole aus dem Fenster (%s)" % a.current)
	await playing("im Auto nach dem Rad", false)
	await hold_tab()
	for i in w.groups.size():
		if w.groups[i]["id"] == "shotgun":
			var ang: float = TAU * i / w.groups.size() - PI * 0.5
			w.pointer = Vector2.ZERO
			move(Vector2.from_angle(ang) * 100.0 * main.hud.ui_scale)
	await frames(2)
	key(KEY_TAB, false)
	await frames(3)
	ok(a.current == "pistol", "die Schrotflinte passt nicht durchs Fenster (%s)" % a.current)
	a.holster()
	await tap(KEY_P)
	await wait(0.4)
	ok(ph._open and Input.mouse_mode == VISIBLE_, "Handy im Auto")
	await shot("handy_auto")
	await tap(KEY_ESCAPE)
	await playing("im Auto nach dem Handy", false)
	await tap(KEY_M)
	await wait(0.2)
	ok(main.menus.kind == "map", "Karte im Auto")
	await tap(KEY_M)
	await playing("im Auto nach der Karte", false)
	v.ignite(true)
	await wait(0.5)
	ok(main.systems["carfire"]._alert.visible, "Warnung: „%s“" % main.systems["carfire"]._alert.text)
	await shot("auto_brennt")
	await tap(KEY_E)
	await wait(0.4)
	ok(main.current_vehicle == null, "E steigt aus")
	main.systems["carfire"].clear()
	if is_instance_valid(v):
		v.queue_free()
	await frames(3)
	GameState.health = 100.0
	await playing("nach dem Aussteigen")


# ====================================================================================================== Geklauter Einsatzwagen

func _einsatz() -> void:
	var tr: Node = main.systems["traffic"]
	var wa: Node = main.systems["wanted"]
	print("         ", wa._give_car(TrafficBalance.TEAM_MODEL))
	await wait(0.6)
	if main.current_vehicle == null:
		var best: Vehicle = null
		for v in get_tree().get_nodes_in_group("vehicles"):
			if v is Vehicle and (best == null or (v as Node3D).global_position.distance_to(main.player.global_position) < best.global_position.distance_to(main.player.global_position)):
				best = v
		if best != null:
			main.enter_vehicle(best)
			Events.send("vehicle_entered", {"vehicle": best, "source": "own", "first_time": false, "info": {}})
			await wait(0.4)
	var before: String = tr.stolen.hud_text()
	ok(before != "", "Schalter neben dem Tacho: %s" % before)
	await tap(KEY_L)
	await wait(0.2)
	ok(not main.menus.is_open() and tr.stolen.hud_text() != before, "L schaltet das Blaulicht, nicht die Missionen (%s)" % tr.stolen.hud_text())
	if main.menus.is_open():
		main.menus.close()
		await frames(3)
	var mid: String = tr.stolen.hud_text()
	await tap(KEY_K)
	await wait(0.1)
	ok(tr.stolen.hud_text() != mid, "K schaltet die Sirene (%s)" % tr.stolen.hud_text())
	wa.set_level(4)
	main.hud.show_all = true
	main.hud.show_tip("Halte Umschalt zum Rennen.", 2, 3)
	await wait(0.6)
	await frames(40)                                  # das Geld gleitet unter die Sterne
	var stars: Rect2 = wa.hud.panel_rect()
	var hit := ""
	for k in main.hud.areas():
		if (main.hud.areas()[k] as Rect2).intersects(stars):
			hit += k + " "
	ok(hit == "", "nichts liegt über den Sternen %s" % hit)
	main.hud.show_all = false
	main.hud.hide_tip()
	await shot("einsatzwagen")
	wa.set_level(0)
	if main.current_vehicle != null:
		await tap(KEY_E)
	await wait(0.3)


# ====================================================================================================== Sterben

func _tod() -> void:
	var w: Node = main.systems["wheel"]
	var ph: Node = main.systems["deal"].phone
	GameState.joints = 2
	for what in ["rad", "handy", "frei"]:
		if what == "rad":
			await hold_tab()
			ok(w.open, "Rad offen, dann kommt der Tod (Art „%s“, Blende %s, Menü „%s“, Handy %s, am Boden %s)" % [main.player_mode(), main.busy_scene, main.menus.kind, w.phone_open, GameState.down])
		elif what == "handy":
			await tap(KEY_P)
			await wait(0.2)
			ok(ph._open, "Handy offen, dann kommt der Tod")
		GameState.since_hit = 99.0
		GameState.hurt(999.0)
		await frames(4)
		ok(GameState.down and not w.open and not ph._open, "am Boden: Rad und Handy sind zu (%s)" % what)
		key(KEY_TAB, false)
		await playing("am Boden (%s)" % what, false)
		await tap(KEY_P)
		key(KEY_TAB, true)
		await wait(0.35)
		ok(not w.open and not ph._open, "am Boden gehen sie nicht auf")
		key(KEY_TAB, false)
		await wait(1.0)
		if what == "frei":
			await shot("boden")
			await tap(KEY_ESCAPE)
			ok(main.menus.kind == "pause", "Pause geht auch am Boden")
			await tap(KEY_ESCAPE)
			await playing("am Boden nach der Pause", false)
			await tap(KEY_ENTER)
			var n := 0
			while (GameState.down or main.busy_scene) and n < 1500:
				await get_tree().process_frame
				n += 1
			ok(not GameState.down, "Enter gibt auf, am Büdchen geht es weiter")
		else:
			await tap(KEY_J)
			var n := 0
			while (GameState.down or main.player.standing_up > 0.0) and n < 900:
				await get_tree().process_frame
				n += 1
			ok(not GameState.down, "J: Joint, wieder auf den Beinen")
		await wait(0.4)
		await playing("nach dem Sterben (%s)" % what)

extends Node3D
## Die ganze Anzeige ohne die Stadt (Auftrag 56, Strang hud): echte Anzeigen (HUD, Karte, Fahndung, Waffen, Aktionen, Rad, Menüs) an einem
## Stellvertreter-Spiel, dazu die Zustände, die `shot_hud.gd` fotografiert und `check_hud.gd` ausmisst. Erst zur Laufzeit laden
## (`load("res://tools/hud_fixture.gd")`), sonst fehlen die Autoloads.

const STATES := ["ruhe", "alles", "meldungen", "geld", "waffe", "wechsel", "messer", "treffer", "kasse", "auftrag", "ziel", "erledigt", "untertitel", "auto", "auto_kaputt", "rad", "roller", "roller_leer", "wheelie",
	"fahndung3", "fahndung5", "auto_fahndung", "boden", "verhaftet", "gestorben", "hinweis", "taste", "wurf", "tragen", "nachricht", "handy", "wegpunkt", "auswahl", "auswahl_joint", "karte", "karte_nah", "pause", "tasten"]
const MENU_STATES := ["karte", "karte_nah", "pause", "tasten"]

var hud: Hud
var menus: Menus
var player: Node3D
var systems := {}
var args := {}
var game_ready := true
var busy_scene := false
var current_vehicle: Variant = null
var mode := ""
var pos := Vector3(60, 0, 38)
var yaw := 0.6
var sys: FakeSystem
var crime: FakeCrime
var actions_hud: ActionsHud
var carjack_hud: CarjackHud
var wanted: WantedHud
var wheel: Node
var alert: HudAlert
var cam: Camera3D
var wheelie: WheelieShow
var state := ""
var _cop: Node3D
var _focus: Node3D


class FakeRunner extends RefCounted:
	var active := false
	func is_active() -> bool:
		return active


class FakeDeal extends Node:
	var orders := self
	var phone: Variant = null
	var list: Array

	func _init(l: Array) -> void:
		list = l

	func agreed() -> Array:
		return list.duplicate()

	func where() -> Vector3:
		return Vector3.ZERO

	func order_pos(_o: Dictionary) -> Vector3:
		return Vector3(180, 0, 90)

	func flat(a: Vector3, b: Vector3) -> float:
		return Vector2(a.x - b.x, a.z - b.z).length()


class FakeSystem extends Node:
	var game: Node
	var runner := FakeRunner.new()
	var markers: Markers
	var nav: Navigator
	var objective: ObjectivePanel
	var minimap: Minimap
	var banner: MissionBanner
	func player_pos() -> Vector3:
		return game.pos
	func player_yaw() -> float:
		return game.yaw
	func player_mode() -> String:
		return game.mode


class FakeCrime extends Node:
	var armory := Armory.new()
	var hud_ui: CrimeHud


class FakeCar extends RefCounted:
	var damage := 0.0
	var burning := false


class FakePlayer extends Node3D:
	var focus_target: Node3D = null
	var hands := RefCounted.new()
	var input_enabled := true


class FakeCop extends Node3D:
	var look_yaw := 0.0


func player_mode() -> String:
	return mode


func player_pos() -> Vector3:
	return pos


func build(background: Texture2D = null) -> void:
	if background != null:
		var bg_layer := CanvasLayer.new()
		bg_layer.layer = -5
		var bg := TextureRect.new()
		bg.name = "Bild"
		bg.texture = background
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg_layer.add_child(bg)
		add_child(bg_layer)
	cam = Camera3D.new()
	add_child(cam)
	cam.global_position = pos + Vector3(0, 1.7, 0)
	cam.rotation.y = yaw
	cam.make_current()
	player = FakePlayer.new()
	add_child(player)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.set_help_text((load("res://scripts/main.gd") as GDScript).get_script_constant_map()["HELP_TEXT"])
	menus = Menus.new()
	add_child(menus)
	sys = FakeSystem.new()
	sys.game = self
	add_child(sys)
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	sys.markers = Markers.new()
	add_child(sys.markers)
	sys.markers.setup(sys, layer)
	sys.nav = Navigator.new()
	sys.nav.setup(sys, sys.markers)
	sys.objective = ObjectivePanel.new()
	sys.objective.hud = hud
	hud.slot_bottom_center.add_child(sys.objective)
	sys.minimap = Minimap.new()
	sys.minimap.sys = sys
	sys.minimap.markers = sys.markers
	sys.minimap.nav = sys.nav
	hud.slot_minimap.add_child(sys.minimap)
	sys.banner = MissionBanner.new(hud.banner)
	crime = FakeCrime.new()
	add_child(crime)
	crime.hud_ui = CrimeHud.new()
	crime.add_child(crime.hud_ui)
	crime.hud_ui.setup(hud)
	systems["crime"] = crime
	actions_hud = ActionsHud.new()
	actions_hud.hud = hud
	add_child(actions_hud)
	actions_hud.setup()
	carjack_hud = CarjackHud.new()
	add_child(carjack_hud)
	carjack_hud.setup()
	alert = HudAlert.new()
	hud.add_child(alert)
	wanted = WantedHud.new()
	add_child(wanted)
	wanted.setup(cam)
	wheel = (load("res://scripts/ui/wheel_system.gd") as GDScript).new()
	add_child(wheel)
	wheel.setup(self)
	# Läden und Personen auf der Karte
	for s in ShopKinds.shops():
		if bool(s.get("enterable", false)):
			Events.send("marker_add", {"id": "shop:%s" % s["id"], "pos": Vector3(float(s["door"][0]), 0, -float(s["door"][1])), "label": String(s["name"]), "kind": "shop",
					"icon": HudIcons.for_shop(String(s["kind"]))})
	Events.send("marker_add", {"id": "contact:x", "pos": pos + Vector3(-14, 0, -30), "label": "Kalle", "kind": "info"})
	_cop = FakeCop.new()
	add_child(_cop)
	_cop.add_to_group("officers")
	_focus = Node3D.new()
	add_child(_focus)
	_focus.global_position = pos + Vector3(-sin(yaw), 0.2, -cos(yaw)) * 2.4


func _process(delta: float) -> void:
	if sys != null:
		sys.nav.tick(delta)
		hud.set_place(sys.nav.net.street_at(Vector2(pos.x, pos.z)))


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _weapon(id: String, drawn := true) -> void:
	var def := WeaponDefs.get_def(id)
	var melee := WeaponDefs.is_melee(id) or WeaponDefs.is_fist(id)
	crime.armory.current = id if drawn else WeaponDefs.FISTS
	var kind := WeaponDefs.ammo_kind_of(id)
	crime.hud_ui.set_weapon_bar(crime.armory.owned_list(), id, drawn)
	crime.hud_ui.set_ammo(drawn, String(def.get("name", "")), 9, 48, "", WeaponDefs.kind_name(kind) if kind != "" else "", melee)
	crime.hud_ui.set_reticle(drawn, 0.35, "dot" if melee else ("ring" if def.has("pellets") else "cross"))


## Alles zurück auf „ruhig auf dem Gehweg“.
func clear() -> void:
	if menus.is_open():
		menus.close()
	wheel.close(false)
	mode = ""
	current_vehicle = null
	hud.show_all = false
	hud.set_speed("")
	hud.set_hint("")
	hud.hide_tip()
	Events.send("phone_closed")
	wanted.shift_by(0.0)
	for c in hud.slot_feed.get_children():
		c.free()
	hud.set_gray(0.0)
	hud.show_down(false, false, 0, 0.0)
	hud.fade_to(0.0, 0.01, "")
	hud.fade_banner.visible = false
	hud.fade_banner._busy = false
	hud.banner._queue.clear()
	hud.banner.close(0.01)
	hud.show_help = false
	hud.help_panel.visible = false
	hud.fps_label.visible = false
	hud.slot_switches.set_items([])
	alert.off()
	hud.subtitle.visible = false
	for t in hud.toasts.get_children():
		t.queue_free()
	for m in [hud.money_clean, hud.money_dirty, hud.count_goods, hud.count_joints]:
		m.fade.off()
		m.fade.keep = false
		m.modulate.a = 0.0
	hud._attention_fade.off()
	GameState.attention = 10.0
	GameState.health = 100.0
	GameState.clean = 1240.0
	GameState.dirty = 3850.0
	GameState.joints = 3
	GameState.down = false
	GameState.changed.emit()
	for m in [hud.money_clean, hud.money_dirty]:
		m.shown = m.value
		m.delta_sum = 0.0
		m.fade.off()
	hud.set_clock("22:14")
	hud.set_stamina(1.0)
	sys.runner.active = false
	sys.objective.clear()
	sys.markers.remove("mission:target")
	sys.nav.clear_waypoint()
	crime.armory.owned = {}
	for id in WeaponDefs.ORDER:
		crime.armory.owned[id] = true
		if WeaponDefs.is_ranged(id):
			crime.armory.ammo[id] = {"mag": 9}
	crime.armory.reserves = {"9mm": 48, "revolver": 18, "shot": 12}
	_weapon("pistol", false)
	crime.hud_ui.set_robbery(false)
	crime.hud_ui.hurt.clear()
	crime.hud_ui._edge = 0.0
	actions_hud.set_bar(false)
	actions_hud.set_held("")
	actions_hud.set_hint("")
	carjack_hud.set_bar(false)
	carjack_hud.set_hint("")
	_set_wanted(0)
	player.focus_target = null
	_cop.global_position = pos + Vector3(26, 0, -18)
	_cop.look_yaw = -2.2


func _set_wanted(n: int, seen := true) -> void:
	wanted.set_state(n, seen, n > 0 and not seen)
	wanted.show_arrow = n > 0
	wanted.target = pos + Vector3(-60, 0, 40)
	Events.send("wanted_level", {"level": n, "old": 0})


## Drei abgemachte Bestellungen, gezeichnet vom echten Streifen des Handels.
func _orders() -> void:
	var now := GameState.abs_hour()
	var list: Array = []
	for r in [["Gras", 1, 6, -0.5, 1.0], ["Rosenmontag", 21, 12, 1.0, 4.0], ["Platanenharz", 5, 150, 2.0, 6.0]]:
		list.append({"sort": r[0], "cid": r[1], "grams": r[2], "from": now + float(r[3]), "until": now + float(r[4])})
	var strip := OrderStrip.new()
	strip.sys = FakeDeal.new(list)
	hud.slot_feed.add_child(strip)
	strip.refresh()


func _mission() -> void:
	sys.runner.active = true
	Events.send("marker_add", {"id": "mission:target", "pos": Vector3(-150, 0, 120), "label": "Übergabe", "kind": "mission"})
	sys.objective.words = {"Hinterhof": UiStyle.MISSION, "Paket": UiStyle.GOODS, "Polizei": UiStyle.LAW}
	sys.objective.show_mission("Ein Paket für Kalle", false)


## Stellt einen Zustand her und wartet, bis die Einblendungen stehen.
func apply(name: String) -> void:
	state = name
	clear()
	await frames(4)
	match name:
		"alles":
			_mission()
			sys.objective.set_goal("Bring das Paket zum Hinterhof und pass auf die Polizei auf.", "2 von 3", true)
			hud.show_all = true
			GameState.attention = 60.0
			GameState.changed.emit()
			hud.set_hint("E  Ansprechen")
			hud.toast("9 mm: +12 Schuss", "gain")
			_weapon("smg")
		"meldungen":
			hud.toast("Streife in der Nähe", "warn")
			hud.toast("Ware bekommen: 20 g", "gain")
			hud.toast("Der Kunde hat abgelehnt, weil ihm der Preis zu hoch war.", "loss")
			hud.toast("Kein Joint mehr.", "warn")
		"geld":
			GameState.dirty += 145.0
			GameState.changed.emit()
			await frames(3)
			GameState.clean -= 60.0
			GameState.changed.emit()
		"waffe":
			_weapon("smg")
		"wechsel":
			_weapon("shotgun")
		"messer":
			_weapon("knife")
		"treffer":
			_weapon("revolver")
			GameState.health = 21.0
			GameState.changed.emit()
			crime.hud_ui.hurt_edge(0.9)
			crime.hud_ui.hurt_from(pos + Vector3(-20, 0, 6), 1.0)
			crime.hud_ui.hit_marker(false)
		"kasse":
			_weapon("pistol")
			crime.hud_ui.set_robbery(true, 0.6)
		"auftrag":
			_mission()
			sys.banner.show_start("Ein Paket für Kalle")
		"ziel":
			_mission()
			sys.objective.set_goal("Bring das Paket zum Hinterhof, bevor die Zeit um ist.", "1:42", true)
		"erledigt":
			sys.banner.show_result(true, "Ein Paket für Kalle", "150 € Schwarzgeld · Kalle vertraut dir mehr")
		"untertitel":
			_mission()
			sys.objective.set_goal("Sprich mit Kalle.", "", true)
			hud.toast("Kalle: „Pass auf, hinter der Torburg steht heute Abend eine Streife. Nimm lieber die Merowingerstraße.“", "info")
		"auto", "auto_kaputt", "auto_fahndung":
			mode = "car"
			var car := FakeCar.new()
			current_vehicle = car
			hud.set_speed("47 km/h")
			hud.set_hint("E  Aussteigen")
			if name == "auto_kaputt":
				car.damage = 88.0
				car.burning = true
				hud.set_speed("23 km/h")
				alert.warn("Motor brennt", "E  Aussteigen", 4)
			if name == "auto_fahndung":
				car.damage = 45.0
				hud.slot_switches.set_items([["L", "Blaulicht", true], ["K", "Sirene", false]])
				hud.show_subtitle("Radio Südstrom", "Eilmeldung: In der Südstadt ist die Hölle los. Wenn ihr Blaulicht seht: winken und weiterfahren. Es sei denn, ihr seid gemeint.")
				hud.set_speed("112 km/h")
				_weapon("smg")
				_set_wanted(4)
				actions_hud.set_held("Fenster: Linke Maustaste schießt · R lädt nach · Q steckt weg")
				GameState.dirty += 45.0
				GameState.changed.emit()
		"rad":
			mode = "bike"
			hud.set_speed("Gang 3/5   21 km/h")
		"roller":
			mode = "bike"
			hud.set_speed("Akku 62   20 km/h")
		"roller_leer":
			mode = "bike"
			hud.set_speed("Akku 0   4 km/h")
		"wheelie":
			mode = "bike"
			hud.set_speed("Gang 3/5   21 km/h")
			_weapon("pistol")
			if wheelie == null:
				wheelie = WheelieShow.new()
				hud.add_child(wheelie)
				wheelie.setup(hud)
			var v: HudWheelie = wheelie.view
			v.time = 4.2
			v.dist = 23.0
			v.best = Vector2(6.1, 38.0)
			v.angle = 0.72
			v.left = 6.0
		"fahndung3":
			_set_wanted(3)
			_weapon("pistol")
		"fahndung5":
			_set_wanted(5, false)
			GameState.dirty -= 500.0
			GameState.changed.emit()
			hud.toast("Verstärkung ist unterwegs", "warn")
		"boden":
			GameState.health = 0.0
			GameState.changed.emit()
			hud.set_gray(1.0)
			hud.show_down(true, true, 2, 9.0)
		"verhaftet":
			hud.fade_to(1.0, 0.2, "Festgenommen.\nWare beschlagnahmt: 45 g\nSchwarzgeld eingezogen: 1.250 €")
		"gestorben":
			hud.fade_to(1.0, 0.2, "Du wachst am Büdchen auf.\n6 Stunden später")
		"hinweis":
			hud.show_tip("Such einen Kunden: Wer am Platz wartet und aufs Handy schaut, will etwas.", 2, 3)
		"taste":
			player.focus_target = _focus
			hud.set_hint("E  Ansprechen (Stammkunde)")
			actions_hud.set_bar(true, "Taschen durchsuchen …", 0.45, "E halten · ruhig bleiben", UiStyle.GOODS)
		"wurf":                                          # ein Ding in der Hand, zielen, ein Auto daneben
			hud.set_hint("E  Einsteigen")
			actions_hud.set_hint("E  Hochheben: Mülltonne, 14 kg")
			actions_hud.set_bar(true, "Wurf: Blumenkübel", 0.7, "Loslassen wirft · G ablegen", UiStyle.FIRE)
			actions_hud.set_held("Blumenkübel · Linke Maustaste: werfen · Rechte: Deckung · G: abstellen")
		"tragen":
			_mission()
			sys.objective.set_goal("Bring das Paket zum Hinterhof und pass auf die Polizei auf.", "2 von 3", true)
			_set_wanted(2)
			actions_hud.set_held("Glasflasche ×4 · Linke Maustaste: werfen · G: ablegen · R: abschlagen")
		"nachricht", "handy":
			_orders()
			hud.message("Mehmet", "Hey, hast du 6 g Gras? An der Bottmühle, 21:30. Zahl 70 €.", HudPortrait.customer(1))
			hud.toast("Streife in der Nähe", "warn")
			if name == "handy":
				_mission()
				sys.objective.set_goal("Bring das Paket zum Hinterhof und pass auf die Polizei auf.", "2 von 3", true)
				hud.set_hint("E  Ansprechen (Stammkunde)")
				hud.show_all = true
				_weapon("smg")
				_set_wanted(3)
				Events.send("phone_opened", {"width": 444.0})
				wanted.shift_by(444.0)
		"wegpunkt":
			sys.nav.set_waypoint(Vector2(-120, -160))
			mode = "car"
			current_vehicle = FakeCar.new()
			hud.set_speed("38 km/h")
		"auswahl", "auswahl_joint":
			crime.armory.current = "smg"
			wheel._track()
			wheel.open_wheel()
			if name == "auswahl_joint":
				wheel.select_group(3)
		"karte", "karte_nah":
			sys.nav.set_waypoint(Vector2(-120, -160))
			await frames(4)
			var content := BigMap.build(sys, sys.markers)
			menus.open_custom("map", content, 420.0)
			if name == "karte_nah":
				await frames(3)
				var m := content.get_child(1) as BigMap
				m.zoom_at(m.size * 0.5, 2.6)
		"pause":
			menus.open_pause()
		"tasten":
			menus.open_keys()
	await frames(22)
	if name == "handy":                                       # Geld und Sterne gleiten daneben: die Bewegung abwarten
		await get_tree().create_timer(0.6).timeout


## Alle belegten Flächen: Name -> Rechteck.
func rects() -> Dictionary:
	var out := hud.areas()
	if wanted.panel_visible():
		out["Sterne"] = wanted._panel.get_global_rect()
	var c := crime.hud_ui
	if c.ammo_panel.visible and c.ammo_panel.modulate.a > 0.02:
		out["Waffe"] = c.ammo_panel.get_global_rect()
	if c.bar_panel.visible and c.bar_panel.modulate.a > 0.02:
		out["Waffen-Leiste"] = c.bar_panel.get_global_rect()
	if c.robbery_panel.visible:
		out["Balken Kasse"] = c.robbery_panel.get_global_rect()
	if actions_hud.panel.visible:
		out["Balken Aktion"] = actions_hud.panel.get_global_rect()
	if actions_hud.held_label.visible and actions_hud.held_label.modulate.a > 0.02:
		out["In der Hand"] = actions_hud.held_label.area()
	if hud.side > 0.0:
		var v := hud.get_viewport().get_visible_rect().size
		out["Handy"] = Rect2(v.x - hud.side, 0, hud.side, v.y)
	if actions_hud.hint.visible:
		out["Taste Aktion"] = actions_hud.hint.area()
	return out

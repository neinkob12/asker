extends Node
## Rumpf von `build_saves.gd`: Jeder Stand ist ein Eintrag in `DEFS` und eine Funktion `_make_<id>`. Den Handel spielt der Bot aus
## `deal_bot.gd` nach den echten Regeln, bis Uhrzeit, Ruf und Geschäft passen. Danach wird der Stand in der laufenden Welt aufgestellt,
## ergänzt (Waffen, Autos, Lager, Fahndung) und über den normalen Weg gespeichert. Nach einer Änderung am Format reicht ein neuer Lauf.

const DEFS := [
	["aufwachen", "Aufwachen", "Der erste Morgen im eigenen Bett. Gleich meldet sich Hein mit dem ersten Auftrag."],
	["erster_deal", "Der erste Deal", "Mittag am Büdchen, die ersten Scheine in der Tasche. Hein gibt ein Kölsch aus."],
	["haltestelle", "An der Haltestelle", "Der erste Deal ist gemacht, das Kölsch getrunken. Steig in die nächste Bahn oder den Bus."],
	["stammkunden", "Kleiner Dealer", "Früher Abend am Chlodwigplatz. Ein paar Kunden kennen dich, einer hat schon geschrieben."],
	["lieferanten", "Mehrere Lieferanten", "Mehrere Quellen, offene Bestellungen und kleine Aufträge. Schau zuerst aufs Handy."],
	["bewaffnet", "Gut bewaffnet", "Du stehst im Hof neben deinem Coupé, Waffen und Munition am Mann, Ware im Schrank."],
	["verfolgung", "Mitten in der Verfolgung", "Drei Sterne, die Polizei am Heck, du sitzt am Steuer. Gib Gas."],
	["streifenwagen", "Im geklauten Streifenwagen", "Blaulicht an, zwei Sterne. L schaltet das Licht, K das Martinshorn."],
	["regennacht", "Nachts im Regen", "Nasse Straßen, wenig Zeugen, gelbe Regenjacke. Die Nachtkunden warten."],
	["rheinufer", "Am Rheinufer", "Mit dem Rad am Rhein, freie Bahn nach Norden und Süden."],
	["boss", "Reich mit allem", "Alle Lieferanten, alle Sorten, volles Lager, jede Waffe und drei Autos im Hof."],
]

var main: Node
var saves: Node
var home: Node
var GS: Node
var bot: RefCounted
var out_dir := "res://data/saves/"
var only := PackedStringArray()


func arg(key: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + key:
			return "1"
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func run() -> int:
	GS = get_node("/root/GameState")
	GS.autosave_enabled = false
	GS.save_path = "user://build_saves.json"
	get_node("/root/Sfx").enabled = false
	only = arg("nur").split(",", false)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0"}
	add_child(main)
	while not main.game_ready:
		await get_tree().process_frame
	saves = main.systems["saves"]
	home = main.systems["home"]
	bot = load("res://tools/deal_bot.gd").new()
	bot.GS = GS
	bot.arg = {"quiet": "1"}
	if arg("bilder") != "":
		return await _pictures()
	if arg("menue") != "":
		return await _menu_pictures(arg("menue"))
	var bad := 0
	for e: Array in DEFS:
		if not only.is_empty() and not only.has(e[0]):
			continue
		if not await _build(e):
			bad += 1
	_write_index()
	return bad


func _write_index() -> void:
	var list: Array = []
	for e: Array in DEFS:
		list.append({"id": e[0], "title": e[1], "text": e[2]})
	var f := FileAccess.open(out_dir + "index.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(list, "\t", false) + "\n")


func _build(e: Array) -> bool:
	var id: String = e[0]
	seed(hash(id))
	await call("_make_" + id)
	var d: Dictionary = GS.snapshot()
	d["test"] = id
	d["run"] = "test-" + id
	d["meta"]["title"] = e[1]
	d["meta"]["text"] = e[2]
	d["meta"]["saved_at"] = 0
	for k: String in ["pos"]:
		d[k] = (d[k] as Array).map(func(x: float) -> float: return snappedf(x, 0.01))
	var f := FileAccess.open(out_dir + id + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "\t", true, true) + "\n")
	f.close()
	var r := SaveStore.read(out_dir + id + ".json")
	print("%-14s %s  %s, Ruf %d, %d Lieferanten, Stufe %d, %s %s" % [id, "ok" if r["ok"] else String(r["error"]),
			SavePanel.line_of(SaveStore.head(out_dir + id + ".json")), int(d["reputation"]), Suppliers.met_ids().size(), int(main.systems["wanted"].level),
			Glass.euro(d["dirty"]), str(d["stock"])])
	return r["ok"]


# ====================================================================================================== Bausteine

## Der Bot handelt, bis `until` zutrifft: frühestens nach `from_min` Minuten Spielzeit, spätestens nach `max_min`, sonst mit dem nächsten Samen.
func trade(sd: int, from_min: int, until: Callable, max_min := 0) -> void:
	var limit := (max_min if max_min > 0 else from_min + 70) * 60
	var found := false
	for k in 40:
		bot.play(sd + k * 101, 0)
		for s in limit:
			bot.step(1.0)
			if s >= from_min * 60 and s % 5 == 0 and until.call():
				found = true
				break
		if found:
			break
	if not found:
		push_error("Bot: Bedingung nie erfüllt")
	GS.weekday = posmod(Balance.START_WEEKDAY + GS.day, 7)
	GS.attention = 6.0                                  # der Bot kennt kein Abklingen; ohne das stünde jeder Stand gleich in der Fahndung


func hour_in(a: float, b: float) -> bool:
	return GS.hour >= a and GS.hour < b


func dry() -> bool:
	return main.systems["life"].model.planned_state(GS.day, GS.hour) in ["clear", "cloudy"]


## Stellt den Stand des Bots (oder den frischen) in der Welt auf: über den normalen Ladeweg, der dabei gleich mitgeprüft wird.
func place(p: Vector3, yaw: float, with_bot := true, first_day := true) -> void:
	GS.position = p
	GS.yaw = yaw
	GS.has_position = true
	GS.tips_seen = ["tip_hein", "tip_customer", "tip_patrol"]
	var core: Dictionary = GS.to_dict_core()
	core["test"] = "bau"
	core["sections"] = {}
	if with_bot:
		core["sections"]["deal"] = {"market": bot.market.save(), "orders": bot.orders.save(), "jobs": bot.jobs.save(), "stashes": {}, "battery": 82.0}
	if first_day:
		core["sections"]["game"] = {"done": {"erster_tag": 1}, "stats": {"sales": GS.sales_count}}
		core["sections"]["feel"] = {"first_day": {"told": 10}}
	core = JSON.parse_string(JSON.stringify(core, "", true, true))
	await saves.put_state(core)
	main.day_night.running = false                      # die Uhr steht, bis der Stand geschrieben ist
	await frames(30)


func ground(x: float, z: float) -> Vector3:
	var gs: Node = main.systems["game"]
	return gs.ground(gs.snap(Vector3(x, 0.2, z))) + Vector3(0, 0.05, 0)


func yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))


## Freie Spur in der Nähe mit mindestens 80 m Straße davor: [Ort, Blickrichtung].
func on_road(x: float, z: float) -> Array:
	var net: TrafficNet = main.systems["traffic"].net
	var best := [Vector3(x, 0.05, z), 0.0]
	var least := INF
	for i in net.probes_in(Vector2(x, z), 0.0, 140.0):
		var lane := net.probe_lane[i]
		var c: PackedFloat32Array = net.cum[lane]
		var at := net.probe_s[i]
		if at < 8.0 or c[c.size() - 1] - at < 80.0:
			continue
		var d := net.probe_pos[i].distance_to(Vector2(x, z))
		if d < least:
			least = d
			var p := net.pos_at(lane, at)
			var dir := net.dir_at(lane, at)
			best = [Vector3(p.x, 0.05, p.y), atan2(-dir.x, -dir.y)]
	return best


func car(model: String, paint: Color, p: Vector3, yaw: float) -> Vehicle:
	var v: Vehicle = main.spawn_vehicle(model, paint, Transform3D(Basis(Vector3.UP, yaw), p))
	v.set_meta("stolen_from", "own")
	return v


func yard_car(model: String, paint: Color, x: float, z: float) -> Vehicle:
	var xf: Transform3D = home.root.global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, HomeBuilder.GROUND, z))
	return car(model, paint, xf.origin, xf.basis.get_euler().y)


func give(list: Array) -> void:
	var a: Node = main.systems["crime"].armory
	for e: Array in list:
		a.give(e[0], e[1], e[2])
	a.holster()


## Ware in den Schrank zu Hause (kommt dazu, nicht aus der Tasche).
func store(items: Dictionary) -> void:
	for s: String in items:
		GS.add_grams(s, int(items[s]))
		main.systems["deal"].stash_put("home", s, int(items[s]))


func outfit(id: String) -> void:
	home.outfit = id
	home._apply_outfit()


# ====================================================================================================== Die Stände

func _make_aufwachen() -> void:
	GS.reset()
	GS.hour = home.B.START_HOUR
	await place(home.wake_place(), home.wake_yaw(), false, false)
	home._lie_down()
	await frames(20)
	GS.position = home.wake_place()
	GS.yaw = home.wake_yaw()


## Ein Schritt aus „Erster Tag“: Hein hat bis `step` − 1 alles gesagt, die Nachricht dieses Schritts kommt gleich nach dem Laden.
func _first_day(step: int, hour: float, dirty: float, sold: int, at: Vector3, yaw: float) -> void:
	GS.reset()
	GS.hour = hour
	GS.dirty = dirty
	GS.stock = {Balance.PRODUCT: Balance.START_GRAMS + 10 - sold}
	GS.sales_count = 1
	GS.sales_total = 34.0
	GS.reputation = 1.0
	GS.regulars = {"7": 1}
	GS.position = at
	GS.yaw = yaw
	GS.has_position = true
	GS.tips_seen = ["tip_hein", "tip_customer"]
	var core: Dictionary = GS.to_dict()
	core["sections"]["game"] = {"mission": "erster_tag", "step": step, "stats": {"sales": 1}}
	core["sections"]["feel"] = {"first_day": {"told": step - 1}}
	await saves.put_state(JSON.parse_string(JSON.stringify(core, "", true, true)))
	main.day_night.running = false
	main.systems["feel"].parts["first_day"]._queue.clear()
	await frames(20)
	main.systems["feel"].parts["first_day"].told = step - 1


func _make_erster_deal() -> void:
	var p := ground(-6.5, 9.5)
	await _first_day(4, 11.6, 296.0, 3, p, yaw_to(p, main.kiosk.global_position))


func _make_haltestelle() -> void:
	var p := ground(57.6, 71.2)                         # hinter den Automaten, die Bahnsteigkante rechts
	await _first_day(5, 12.4, 292.0, 3, p, yaw_to(p, p + Vector3(-0.99, 0.0, 0.08)))


func _make_stammkunden() -> void:
	trade(11, 22, func() -> bool: return hour_in(17.0, 19.5) and GS.reputation >= 8.0 and GS.total_grams() >= 20 and _count("ask") + _count("agreed") >= 1)
	var p := ground(-4.0, 27.0)
	await place(p, yaw_to(p, Vector3(-3.5, 0.0, -3.0)))


func _make_lieferanten() -> void:
	trade(48, 30, func() -> bool: return hour_in(16.0, 21.0) and Suppliers.met_ids().size() in [3, 4] and _count("agreed") >= 2 and _count("ask") >= 1 and bot.jobs.offers.size() >= 1 and GS.total_grams() >= 30)
	var p := ground(-59.8, -219.5)
	await place(p, yaw_to(p, Vector3(-58.3, 0.0, -229.8)))


func _count(status: String) -> int:
	return bot.orders.orders.filter(func(o: Dictionary) -> bool: return String(o["status"]) == status).size()


func _make_bewaffnet() -> void:
	trade(85, 70, func() -> bool: return hour_in(18.0, 21.0) and GS.dirty > 1500.0 and GS.total_grams() >= 40 and dry(), 400)
	await place(home.to_world(Vector3(-6.0, 0.2, 2.2)), home.yaw_to(Vector2(-0.8, 0.6)))
	yard_car("coupe", Color(0.42, 0.03, 0.05), -9.0, 4.4)
	give([["pistol", 12, 48], ["shotgun", 6, 18], ["smg", 30, 90], ["bat", -1, 0], ["knife", -1, 0]])
	outfit("schwarz")
	store({"Gras": 120, "Hopfengold": 60})
	await frames(60)
	_look_at_car()


func _look_at_car() -> void:
	var v: Node3D = main.vehicles.get_child(0)
	main.player.rotation.y = yaw_to(main.player.global_position, v.global_position)
	GS.position = main.player.global_position
	GS.yaw = main.player.rotation.y


func _make_verfolgung() -> void:
	trade(122, 40, func() -> bool: return hour_in(20.5, 23.0) and GS.dirty > 600.0 and GS.total_grams() >= 20 and dry(), 400)
	var r := on_road(120.0, 20.0)
	await place(r[0], r[1])
	give([["pistol", 9, 24]])
	outfit("schwarz")
	var v := car("limousine", Color(0.09, 0.1, 0.12), r[0], r[1])
	v.damage = 34.0
	v.damage_rear = 30.0
	v.damage_front = 8.0
	v.glass_level = 1
	await frames(30)
	main.enter_vehicle(v)
	var w: Node = main.systems["wanted"]
	w.set_level(3)
	w.set_heat(78.0)
	GS.set_attention(80.0)
	main.patrol.chasing = true                          # nur fürs Speichern: Die Jagd selbst beginnt beim Laden


func _make_streifenwagen() -> void:
	trade(159, 40, func() -> bool: return hour_in(21.5, 24.0) and GS.dirty > 500.0 and dry(), 400)
	var r := on_road(-150.0, -60.0)
	await place(r[0], r[1])
	give([["pistol", 12, 12]])
	var v := car("kombi", TrafficBalance.EM_PAINT["police"], r[0], r[1])
	v.set_meta("stolen_from", "traffic")
	main.systems["traffic"].stolen.attach(v, "police", true)
	await frames(30)
	main.enter_vehicle(v)
	var w: Node = main.systems["wanted"]
	w.set_level(2)
	w.set_heat(56.0)
	GS.set_attention(45.0)


func _make_regennacht() -> void:
	var model: Object = main.systems["life"].model
	trade(196, 45, func() -> bool:
		if not (GS.hour >= 22.5 or GS.hour < 2.5) or GS.total_grams() < 20:
			return false
		# es soll auch eine Weile weiterregnen
		return model.planned_state(GS.day, GS.hour) in ["shower", "storm"] and model.planned_state(GS.day, minf(GS.hour + 0.9, 23.99)) in ["shower", "storm", "drizzle"], 400)
	var p := ground(-9.8, -60.7)
	await place(p, yaw_to(p, p + Vector3(0.37, 0.0, -0.93)))
	give([["knife", -1, 0]])
	outfit("regen")
	main.systems["life"].set_weather("", true)
	await frames(10)


func _make_rheinufer() -> void:
	trade(233, 50, func() -> bool: return hour_in(15.5, 18.2) and GS.total_grams() >= 15 and dry(), 400)
	var p := ground(637.0, 28.0) + Vector3(2.6, 0.0, 0.0)      # weg von der Hausecke
	await place(p, yaw_to(p, p + Vector3(0.05, 0.0, -1.0)))
	var w: TwoWheeler = main.riding.wheelers[0]
	w.global_transform = Transform3D(Basis(Vector3.UP, GS.yaw), p)
	await frames(10)
	main.riding.mount(w)


func _make_boss() -> void:
	trade(270, 150, func() -> bool: return hour_in(19.0, 21.0))
	GS.dirty = 48250.0
	GS.clean = 12400.0
	GS.reputation = 92.0
	GS.joints = 6
	GS.sales_count += 180
	GS.sales_total += 61000.0
	for id: String in Suppliers.DEFS:
		var s := Suppliers.state(id)
		s["met"] = true
		s["hint"] = 1
		s["trust"] = 9
	GS.stock = {}
	for s: String in Sorts.ids():
		GS.stock[s] = 25
	for c in ["3", "7", "12", "18", "21"]:
		GS.regulars[c] = Balance.TRUST_MAX
	await place(home.to_world(Vector3(6.0, home.B.FLOOR_Y + 0.02, -3.3)), home.yaw_to(Vector2(1, 0.6)))
	yard_car("coupe", Color(0.75, 0.55, 0.08), -9.0, 4.4)
	yard_car("suv", Color(0.03, 0.03, 0.035), -3.4, 6.6)
	yard_car("kompakt", Color(0.1, 0.16, 0.42), -3.4, 3.2)
	give([["pistol", 12, 96], ["revolver", 6, 36], ["shotgun", 6, 30], ["smg", 30, 180], ["bat", -1, 0], ["knife", -1, 0], ["crowbar", -1, 0], ["knuckles", -1, 0], ["plank", -1, 0]])
	outfit("trainer")
	var full := {}
	for s: String in Sorts.ids():
		full[s] = 150
	store(full)
	await frames(60)


# ====================================================================================================== Bilder

## Lädt jeden Stand so wie der Spieler und legt ein Bild davon für die Ladeseite ab.
func _pictures() -> int:
	var big := arg("gross")
	for e: Array in DEFS:
		if not only.is_empty() and not only.has(e[0]):
			continue
		var r := SaveStore.read(out_dir + String(e[0]) + ".json")
		if not r["ok"]:
			return 1
		get_viewport().disable_3d = true               # ohne Welt vergehen die Sekunden schnell, gezeichnet wird nur am Ende
		await saves.put_state(r["data"])
		if e[0] == "aufwachen":
			await get_tree().create_timer(3.2).timeout
		elif main.current_vehicle != null:
			main.current_vehicle.test_input = Vector2(0.6, 0.0)
			await get_tree().create_timer(2.2).timeout
		else:
			await get_tree().create_timer(2.5).timeout
		get_viewport().disable_3d = false
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if big != "":
			DirAccess.make_dir_recursive_absolute(big)
			img.save_png("%s/%s.png" % [big, e[0]])
		main.hud.visible = false
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		SaveStore.write_image(out_dir + String(e[0]) + ".json", get_viewport().get_texture().get_image())
		main.hud.visible = true
		print("Bild ", e[0])
	return 0


## Bilder des Hauptmenüs: Anfang, Mitte und Ende jeder Kamerafahrt (`--menue=/abs/ordner`).
func _menu_pictures(folder: String) -> int:
	DirAccess.make_dir_recursive_absolute(folder)
	var mm := MainMenu.new(saves)
	saves.main_menu = mm
	saves.add_child(mm)
	mm.open()
	for leg in MainMenu.LEGS.size():
		for k: float in [0.05, 0.5, 0.95]:
			mm._leg = leg
			mm._t = MainMenu.LEG * k
			for i in 5:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/menue_%d_%d.png" % [folder, leg, int(k * 100.0)])
	mm.leave()
	return 0

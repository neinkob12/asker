extends Node
## System „Spielstände“ (Auftrag 56, Beschreibung: docs/spielstaende.md). Es hält fest, was sonst niemand speichert (Fahrzeuge samt Schaden
## und Einsatzwagen, Zweiräder, genommene Autos vom Straßenrand, Wetter, Sitzplatz, Verfolgung), lädt Stände im laufenden Spiel unter einer
## Schwarzblende, speichert von selbst an sicheren Stellen ohne Ruckler, macht die kleinen Bilder und zeigt Ladeseite und Hauptmenü.
## `main.gd` lädt es als letztes System: Sein Abschnitt `world` gilt vor dem, was andere über Autos wissen (Hof der Wohnung).
##
## Ereignisse hinaus: `game_saved {auto}`, `game_loaded {test}`. Hinein: `game_ready`, `home_slept`, `mission_finished`.

const SECTION := "world"
const VEHICLES_MAX := 30
const RETRY := 1.5                        # Sekunden bis zum nächsten Versuch, wenn die Stelle nicht sicher ist
const SOON := 4.0                         # nach einem wichtigen Moment
const SEAT_CLEAR := 35.0                  # so weit um den Spieler am Steuer verschwindet beim Laden der Verkehr
const PARKED_CLEAR := 2.6                 # steht ein Kulissenauto näher an einem geladenen Auto, verschwindet es

var game: Node
var menu_start := false                   # dieses Spiel beginnt mit dem Hauptmenü
var in_menu := false
var loading := false
var panel_mode := ""                      # "menu" im Hauptmenü, "pause" im Spiel
var main_menu: MainMenu
var shot: Image                           # Bild von vor dem Pausenmenü (für einen eigenen Platz)
var stats := {"autosaves": 0, "blocked": 0, "snapshot_ms": 0.0, "max_ms": 0.0}
var last_block := ""

var _pending := {}                        # geladener Abschnitt, noch nicht aufgestellt
var _placing := false
var _due := -1.0                          # Sekunden bis zum nächsten Versuch, −1 = nichts zu tun
var _old_kind := ""
var _parked: Array = []                   # alle Autos am Straßenrand vom Start, in fester Reihenfolge
var _waiting_shot := -1.0


func setup(g: Node) -> void:
	game = g
	process_mode = Node.PROCESS_MODE_ALWAYS
	_parked = game.world.parked.duplicate()
	menu_start = _wants_menu()
	if menu_start:
		GameState.hold_saves = true
	GameState.autosave_fn = func() -> void: request(0.0)
	GameState.meta_fn = make_meta
	GameState.register_section(SECTION, capture, _load, func() -> void: _pending = {})
	GameState.new_game_started.connect(_on_new_game)
	game.menus.pause_pages.insert(0, {"label": "Spielstände", "build": func() -> Control: return SavePanel.new(self), "width": SavePanel.WIDTH})
	Events.on("game_ready", _on_game_ready)
	Events.on("home_slept", _on_moment)
	Events.on("mission_finished", _on_moment)


func _exit_tree() -> void:
	SaveStore.finish()
	GameState.autosave_fn = Callable()
	GameState.meta_fn = Callable()
	if in_menu:
		GameState.hold_saves = false
		GameState.invulnerable = false
	Events.off("game_ready", _on_game_ready)
	Events.off("home_slept", _on_moment)
	Events.off("mission_finished", _on_moment)


## Hauptmenü nur, wenn jemand das Spiel ganz normal startet: Prüfskripte und Startangaben überspringen es (`-- --menu=1` erzwingt es).
func _wants_menu() -> bool:
	match String(game.args.get("menu", "")):
		"1":
			return true
		"":
			return game.args.is_empty() and get_tree().current_scene == game
	return false


func _on_game_ready(_d: Dictionary) -> void:
	if menu_start:
		main_menu = MainMenu.new(self)
		add_child(main_menu)
		main_menu.open()
		return
	if not _pending.is_empty():
		apply_world(_pending)
		_pending = {}
		_after_load(0)
	if GameState.load_error != "":
		game.hud.toast(GameState.load_error, "warn")
		GameState.load_error = ""


## Ein neues Spiel fängt ohne die Autos des alten an (nur im echten Spiel; Prüfskripte halten ihre Autos selbst).
func _on_new_game() -> void:
	if get_tree().current_scene == game and game.game_ready:
		clear_vehicles()


# ====================================================================================================== Abschnitt „world“

func capture() -> Dictionary:
	if not _pending.is_empty():
		return _pending.duplicate(true)               # geladen, aber noch nicht aufgestellt
	var out := {"vehicles": [], "bikes": [], "taken": [], "seat": "", "seat_index": -1}
	if game.vehicles == null or not game.game_ready:
		return out
	var here: Vector3 = game.player_pos()
	var cars: Array = []
	for n: Node in game.vehicles.get_children():
		var v := n as Vehicle
		if v == null or v.is_queued_for_deletion() or v.has_exploded or v.burning:
			continue                                  # Brennendes und Ausgebranntes räumt das Spiel ohnehin weg
		cars.append(v)
	if cars.size() > VEHICLES_MAX:
		cars.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
		cars.resize(VEHICLES_MAX)
	for v: Vehicle in cars:
		if v == game.current_vehicle:
			out["seat"] = "car"
			out["seat_index"] = (out["vehicles"] as Array).size()
		(out["vehicles"] as Array).append(VehicleState.capture(v, game))
	if game.riding != null:
		for w: TwoWheeler in game.riding.wheelers:
			if not is_instance_valid(w) or w.is_queued_for_deletion():
				continue
			if w == game.riding.mounted:
				out["seat"] = "bike"
				out["seat_index"] = (out["bikes"] as Array).size()
			var p := w.global_position
			(out["bikes"] as Array).append({"kind": w.kind, "pos": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)],
					"yaw": snappedf(w.rotation.y, 0.001), "lies": signf(w.model.rotation.z) if w.fallen > 0.0 else 0.0, "paint": w.paint_color.to_html(false), "look": w.look, "own": w.has_meta("own"),
					"charge": snappedf(w.charge, 0.001)})
	for i in _parked.size():
		if not is_instance_valid(_parked[i]) or (_parked[i] as Node).is_queued_for_deletion():
			(out["taken"] as Array).append(i)
	var life: Node = game.systems.get("life")
	if life != null and life.model != null:
		out["weather"] = life.model.state
		out["weather_forced"] = life.model.forced
	var wanted: Node = game.systems.get("wanted")
	if wanted != null and int(wanted.level) > 0:
		out["described"] = wanted.matches_description()
	out["chasing"] = game.patrol != null and game.patrol.chasing
	out["pitch"] = snappedf(game.player.pitch, 0.01)
	return GameState.plain(out)


## Aufgestellt wird später (`apply_world`). Liest jemand mitten im Spiel nur die Regeln neu ein (Prüfskripte), bleibt die Welt stehen.
func _load(d: Dictionary) -> void:
	_pending = d.duplicate(true) if _placing or not game.game_ready else {}


func clear_vehicles() -> void:
	if game.current_vehicle != null:
		game.exit_vehicle()
	var traffic: Node = game.systems.get("traffic")
	var box: Node = traffic.get_node_or_null("Geklaut") if traffic != null else null
	for n: Node in game.vehicles.get_children():
		if box != null:
			var u: Dictionary = box.unit_of(n)
			if not u.is_empty():
				traffic.sirens.remove_source(u["veh"])
				box.units.erase(u)
		game.vehicles.remove_child(n)
		n.queue_free()


## Stellt Fahrzeuge, Zweiräder und Wetter so auf, wie sie gespeichert sind, und setzt den Spieler wieder ans Steuer.
func apply_world(d: Dictionary) -> void:
	var life: Node = game.systems.get("life")
	if life != null and life.model != null:
		var forced := String(d.get("weather_forced", ""))
		life.model.force(forced)
		life.set_weather(forced if forced != "" else String(d.get("weather", "")), true)
		life.model.force(forced)
	for i: Variant in _list(d, "taken"):
		if int(i) >= 0 and int(i) < _parked.size() and is_instance_valid(_parked[int(i)]) and not (_parked[int(i)] as Node).is_queued_for_deletion():
			game.world.take_parked(_parked[int(i)])
	var cars: Array = []
	if d.has("vehicles"):
		clear_vehicles()
		for e: Variant in _list(d, "vehicles"):
			if not e is Dictionary:
				cars.append(null)
				continue
			_clear_parked(e)
			cars.append(VehicleState.restore(e, game))
	var bikes: Array = []
	if game.riding != null and not _list(d, "bikes").is_empty():
		game.riding.force_dismount()
		# Stände von vor den Motorrädern kennen keine Lackfarbe: Dann bleiben die Motorräder am Start stehen
		var old := _list(d, "bikes").all(func(e: Variant) -> bool: return not (e is Dictionary and e.has("paint")))
		for w: TwoWheeler in game.riding.wheelers.duplicate():
			if not (old and w.kind == "motorbike"):
				game.riding.release(w)
		for e: Variant in _list(d, "bikes"):
			bikes.append(_make_bike(e))
	if String(d.get("seat", "")) != "":
		_clear_traffic(game.player.global_position)
	var i := int(d.get("seat_index", -1))
	match String(d.get("seat", "")):
		"car":
			if i >= 0 and i < cars.size() and cars[i] != null and not cars[i].wrecked:
				game.enter_vehicle(cars[i])
				var rules: Node = game.systems.get("game")
				var stats_before: Dictionary = rules.stats.duplicate() if rules != null else {}
				Events.send("vehicle_entered", {"vehicle": cars[i], "source": "own", "first_time": false, "info": {}})
				if rules != null:
					rules.stats = stats_before               # Laden zählt nicht als Einsteigen
		"bike":
			if i >= 0 and i < bikes.size() and bikes[i] != null:
				game.riding.mount(bikes[i])
	if d.has("pitch"):
		game.player.pitch = clampf(float(d["pitch"]), -1.4, 1.4)
		game.player.head.rotation.x = game.player.pitch


func _list(d: Dictionary, key: String) -> Array:
	return d[key] if d.get(key) is Array else []


func _make_bike(e: Variant) -> TwoWheeler:
	if not e is Dictionary or not TwoWheeler.SPECS.has(String(e.get("kind", ""))) or _list(e, "pos").size() < 3:
		return null
	var a: Array = e["pos"]
	var w: TwoWheeler = game.riding._make_wheeler(String(e["kind"]), Transform3D(Basis(Vector3.UP, float(e.get("yaw", 0.0))), Vector3(float(a[0]), float(a[1]), float(a[2]))),
			Color.from_string(String(e.get("paint", "")), Color(0, 0, 0, 0)), String(e.get("look", "")))
	w.charge = clampf(float(e.get("charge", -1.0)), -1.0, 1.0)
	if bool(e.get("own", false)):
		w.set_meta("own", true)
	if float(e.get("lies", 0.0)) != 0.0:
		w.lay_down(signf(float(e["lies"])))
	return w


## Wer im Auto lädt, soll nicht in einem Wagen des Verkehrs stecken, der gerade zufällig dort fährt.
func _clear_traffic(p: Vector3) -> void:
	var traffic: Node = game.systems.get("traffic")
	if traffic == null or traffic.sim == null:
		return
	for v: TrafficVeh in traffic.sim.vehicles.duplicate():
		if v.pos.distance_to(Vector2(p.x, p.z)) < SEAT_CLEAR:
			traffic.sim.remove_vehicle(v, "load")


## Steht ein Auto der Kulisse dort, wo gleich ein geladenes steht, verschwindet es.
func _clear_parked(e: Dictionary) -> void:
	var a := _list(e, "pos")
	if a.size() < 3:
		return
	var p := Vector2(float(a[0]), float(a[2]))
	for body: Node3D in game.world.parked.duplicate():
		if is_instance_valid(body) and Vector2(body.global_position.x, body.global_position.z).distance_to(p) < PARKED_CLEAR:
			game.world.take_parked(body)


## Fahndung und Verfolgung laufen nach dem Laden weiter: Die anderen Systeme erfahren die Stufe erst durch das Ereignis.
func _after_load(old_level: int) -> void:
	var wanted: Node = game.systems.get("wanted")
	if wanted == null:
		return
	var level := int(wanted.level)
	if level > 0 and bool(_last_world.get("described", false)):
		wanted.description = wanted.signature()       # die Beschreibung passte: Sie passt auch auf das neu aufgestellte Auto
	wanted._sync_hud()
	if level != old_level:
		Events.send("wanted_level", {"level": level, "old": old_level})
	if level > 0 and bool(_last_world.get("chasing", false)):
		wanted._remember_player()
		if game.patrol != null and game.patrol.enabled:
			game.patrol.start_chase()


# ====================================================================================================== Laden im laufenden Spiel

## Lädt eine Datei. `caption` steht auf der Schwarzblende ([Titel, Satz]). Gibt die Meldung zurück, wenn es nicht geht ("" = läuft).
func load_path(path: String, caption := PackedStringArray()) -> String:
	if loading:
		return "Es wird schon geladen."
	var r := SaveStore.read(path)
	if not r["ok"]:
		return String(r["error"])
	loading = true
	_load_flow(path, r, caption)
	return ""


func _load_flow(path: String, r: Dictionary, caption: PackedStringArray) -> void:
	var data: Dictionary = r["data"]
	var own: String = GameState.save_path
	if not in_menu and path != own and GameState.test_run == "" and not GameState.down:
		GameState.save()                              # der eigene Lauf geht nicht verloren
	if str(data.get("test", "")) == "" and path != own:
		SaveStore.copy(own, SaveStore.previous_path(own))      # ab jetzt gehört die automatische Datei dem geladenen Stand (`data` ist schon gelesen)
	if in_menu:
		main_menu.leave()
	game.menus.home_fn = Callable()
	if game.menus.is_open():
		game.menus.close()
	game.busy_scene = true
	game.player.input_enabled = false
	var text := "\n".join(caption) if not caption.is_empty() else "%s, %s Uhr" % [_weekday(data), _clock(data)]
	await game.hud.fade_to(1.0, 0.35, text).finished
	await get_tree().physics_frame
	put_state(data)
	if GameState.test_run == "":
		GameState._own_run = GameState.run()          # die Kopie des vorigen Stands ist schon gemacht
	for i in 4:
		await get_tree().physics_frame
	await get_tree().create_timer(0.6 if caption.size() < 2 else 2.4).timeout
	game.hud.fade_to(0.0, 0.8, "")
	game.player.input_enabled = true
	game.busy_scene = false
	loading = false
	if String(r["error"]) != "":
		game.hud.toast(String(r["error"]), "warn")
	Events.send("game_loaded", {"test": GameState.test_run})


## Setzt das laufende Spiel auf einen geladenen Stand: erst alles Laufende beenden, dann Regeln, Ort, Fahrzeuge, Fahndung.
func put_state(data: Dictionary) -> void:
	var player: Player = game.player
	_get_out()
	clear_vehicles()                                     # auch ein alter Stand ohne Abschnitt „world“ fährt nicht mit den Autos von eben weiter
	var wanted: Node = game.systems.get("wanted")
	var old_level := int(wanted.level) if wanted != null else 0
	# Wer beim Neuen Spiel etwas abbricht (Autoraub, Brände, Raub, Handy), bricht es auch hier ab; der Kern und die Wohnung fangen dort
	# ein neues Spiel an, das ist hier nicht gemeint
	for c: Dictionary in GameState.new_game_started.get_connections():
		var cb: Callable = c["callable"]
		if cb.get_object() != game and cb.get_object() != game.systems.get("home") and cb.get_object() != self:
			cb.call()
	GameState.reset()
	_placing = true
	GameState.from_dict(data)
	_placing = false
	game.shop_visited = true
	game.traded = GameState.sales_count > 0
	game.tip_step = -1
	game.hud.hide_tip()
	game.hud.set_gray(0.0)
	player.down_t = 0.0
	player.global_position = GameState.position if GameState.has_position else game.spawn_point
	player.rotation.y = GameState.yaw if GameState.has_position else game.respawn_yaw
	player.velocity = Vector3.ZERO
	game.day_night.load_from_state()
	game.day_night.running = true
	game.world.stream.flush()
	var home: Node = game.systems.get("home")
	if home != null and home.root != null and home.flat_dist(home.to_local(player.global_position)) < 38.0:
		home.build_now()
	var shops: Node = game.systems.get("shops")
	if shops != null and (absf(player.global_position.x) > ShopBalance.OUTSIDE_LIMIT or absf(player.global_position.z) > ShopBalance.OUTSIDE_LIMIT):
		await shops._on_game_ready({})                # im Laden gespeichert: vor die Ladentür
	elif shops != null:
		await shops.settle_position()                 # im Laden im Haus gespeichert: Der Raum steht gleich wieder (Auftrag 62)
	game.customers.reset()
	game.customers.spawn_customer(true)
	game.customers.spawn_customer(true)
	game.patrol.reset()
	game.safety.safe_points.clear()
	_last_world = _pending
	_pending = {}
	if not _last_world.is_empty():
		apply_world(_last_world)
	_after_load(old_level)
	game.hud.money_clean.jump(GameState.clean)
	game.hud.money_dirty.jump(GameState.dirty)
	for t in game.hud.toasts.get_children():             # Meldungen aus dem alten Spiel
		t.queue_free()
	game.hud.refresh()
	game.hud.set_clock(game.day_night.clock_text())


var _last_world := {}                     # zuletzt aufgestellter Abschnitt


## Raus aus Auto, Rad, Bahn und Laden, ohne dass etwas davon nachwirkt.
func _get_out() -> void:
	if game.current_vehicle != null:
		game.exit_vehicle()
	if game.riding != null:
		game.riding.force_dismount()
	if game.player.ride != null:
		game.player.ride.leave(false)
	GameState.down = false


static func _weekday(d: Dictionary) -> String:
	return GameState.WEEKDAYS[posmod(int(SaveStore.num(d, "weekday")), 7)]


static func _clock(d: Dictionary) -> String:
	var h := SaveStore.num(d, "hour")
	return "%02d:%02d" % [int(h), int(fposmod(h, 1.0) * 60.0)]


# ====================================================================================================== Speichern

## Wo man gerade ist, in Worten.
func place_name() -> String:
	var home: Node = game.systems.get("home")
	if home != null and home.root != null:
		var l: Vector3 = home.to_local(game.player_pos())
		if home.in_flat(l):
			return "Zu Hause, %s" % home.B.STREET
		if home.in_lot(l):
			return "Im Hof, %s" % home.B.STREET
	var shops: Node = game.systems.get("shops")
	if shops != null and shops.current_shop() != null:
		return String(shops.current_shop().title)
	var p: Vector3 = game.player_pos()
	var street := MapNet.shared().street_at(Vector2(p.x, p.z))
	if game.player_mode() == "ride":
		return "Unterwegs, %s" % street if street != "" else "Unterwegs"
	return street if street != "" else "Südstadt"


## Kopf des Stands. Zu Fuß hält `main.gd` den Ort laufend fest, im Auto und auf dem Rad geschieht es hier (ein Platz daneben, falls das
## Fahrzeug beim Laden fehlt).
func make_meta() -> Dictionary:
	if game.game_ready and not GameState.down and not in_menu:
		var mode: String = game.player_mode()
		if mode == "car" or mode == "bike":
			var v: Node3D = game.current_vehicle if mode == "car" else game.riding.mounted
			GameState.position = v.global_position + v.global_transform.basis.x * -1.9 + Vector3(0, 0.3, 0)
			GameState.yaw = v.global_rotation.y
			GameState.has_position = true
	return {"saved_at": int(Time.get_unix_time_from_system()), "place": place_name(), "title": "", "text": ""}


func save_slot(n: int) -> String:
	if in_menu or not game.game_ready:
		return "Speichern geht erst im Spiel."
	if GameState.down:
		return "Am Boden kannst du nicht speichern."
	var err := SaveStore.write(SaveStore.slot_path(n), GameState.snapshot())
	if err == "":
		if shot != null:
			SaveStore.write_image(SaveStore.slot_path(n), shot)
		elif FileAccess.file_exists(SaveStore.image_path(SaveStore.slot_path(n))):
			DirAccess.remove_absolute(SaveStore.image_path(SaveStore.slot_path(n)))
		Events.send("game_saved", {"auto": false})
	return err


## Bitte bald von selbst speichern (an der nächsten sicheren Stelle).
func request(delay := SOON) -> void:
	if GameState.autosave_enabled and not GameState.hold_saves:
		_due = delay if _due < 0.0 else minf(_due, delay)


func _on_moment(_d: Dictionary) -> void:
	request()


## Warum hier gerade nicht von selbst gespeichert wird ("" = sicher). Wer dort lädt, soll nicht sofort in Schwierigkeiten stecken.
func unsafe() -> String:
	if not game.game_ready or in_menu or loading or GameState.hold_saves:
		return "kein Spiel"
	if game.busy_scene or game.menus.is_open():
		return "Szene"
	if GameState.down or GameState.health < 35.0:
		return "verletzt"
	var wanted: Node = game.systems.get("wanted")
	if (wanted != null and int(wanted.level) > 0) or (game.patrol != null and (game.patrol.chasing or game.patrol.arrest_pending)):
		return "Fahndung"
	var carjack: Node = game.systems.get("carjack")
	if carjack != null and not carjack.cases.is_empty():
		return "Autoraub"
	match game.player_mode():
		"car":
			var v: Vehicle = game.current_vehicle
			if v.linear_velocity.length() > 3.0 or v.global_transform.basis.y.y < 0.8 or v.burning:
				return "in Fahrt"
		"bike":
			if game.riding.mounted.speed > 2.0:
				return "in Fahrt"
		"":
			if not game.player.is_on_floor():
				return "in der Luft"
	return ""


func _process(delta: float) -> void:
	# Bild von vor dem Pausenmenü: In diesem Bild steht noch das letzte gezeichnete auf dem Schirm
	var kind: String = game.menus.kind
	if kind == "pause" and _old_kind == "" and not in_menu:
		shot = screen_image()
	_old_kind = kind
	if get_tree().paused:
		return
	if _waiting_shot >= 0.0:
		_waiting_shot -= delta
		if _waiting_shot < 0.0:
			_autosave(null)                           # kein Bild gekommen: dann ohne
		return
	if _due < 0.0:
		return
	_due -= delta
	if _due > 0.0:
		return
	last_block = unsafe()
	if last_block != "" or SaveStore.busy():
		stats["blocked"] += 1
		_due = RETRY
		return
	_due = -1.0
	if _grab(_autosave):
		_waiting_shot = 1.0
	else:
		_autosave(null)


## Sammelt den Stand ein (Hauptfaden, wenige Millisekunden) und schreibt ihn im Hintergrund.
func _autosave(image: Image) -> void:
	_waiting_shot = -1.0
	if unsafe() != "" or not GameState.autosave_enabled:
		_due = RETRY if GameState.autosave_enabled else -1.0
		return
	var t := Time.get_ticks_usec()
	GameState.keep_previous()
	SaveStore.write_later(GameState.active_path(), GameState.snapshot(), image)
	var ms := float(Time.get_ticks_usec() - t) / 1000.0
	stats["autosaves"] += 1
	stats["snapshot_ms"] = ms
	stats["max_ms"] = maxf(float(stats["max_ms"]), ms)
	Events.send("game_saved", {"auto": true})


## Das letzte gezeichnete Bild, sofort (hält die Grafik kurz an; nur, wenn das Spiel ohnehin steht).
func screen_image() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return null
	img.resize(SaveStore.IMAGE_SIZE.x, floori(float(SaveStore.IMAGE_SIZE.x) * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	return img


## Holt das Bild im Laufen, ohne auf die Grafikkarte zu warten. false, wenn es hier nicht geht.
func _grab(done: Callable) -> bool:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return false
	var tex := RenderingServer.texture_get_rd_texture(get_viewport().get_texture().get_rid())
	if not tex.is_valid():
		return false
	var f := rd.texture_get_format(tex)
	if f.format != RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM or not (f.usage_bits & RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT):
		return false
	var w := f.width
	var h := f.height
	return rd.texture_get_data_async(tex, 0, func(bytes: PackedByteArray) -> void:
		if _waiting_shot >= 0.0 and bytes.size() == w * h * 4:
			done.call(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes))) == OK

extends Node3D
## Läden (Auftrag 54, Teil „Läden“, Kurzname `shops`): Betretbare Läden rund um den Platz mit Tür, Blende, Innenraum,
## Verkäufer und Kauf-Fenster. Beschreibung: godot/docs/laeden.md.
##
## Schnittstelle für andere Systeme (Absprache):
##   Gruppe `shops`: je betretbarem Laden ein `ShopPlace` mit shop_id, kind, title, door_pos, counter_pos, clerk, is_open().
##   Gruppe `clerks`: der Verkäufer (Pedestrian, Meta `shop` = der Laden), nicht in `pedestrians`.
##   current_shop() (null draußen), shop_by_id(id), all_shops().
##   Ereignisse shop_entered / shop_left {shop}; Marker "shop:<id>" nach game_ready.
## Startargument: `--laden=<kennung>` setzt den Spieler gleich in diesen Laden (für Bilder und Prüfungen).
## Auftrag 55: Regale zum Nehmen (E am Regal legt die Ware in den Korb, bezahlt wird am Tresen), Bestand je Ware (füllt sich über
## Spielstunden nach), Kunden im Raum (`ShopCustomers`), Ladendiebstahl (`ShopTheft`), Überfall-Varianten (`ShopRobberyExt`),
## Rollgitter und Eingangslicht draußen (`ShopFront`), Feiertage und Ladenschluss. Jede Neuerung hat einen Schalter in ShopBalance.

var game: Node
var places: Array = []
var _by_id := {}
var _current: ShopPlace = null
var _room: Node3D = null
var _busy := false
var _saved_inside := ""
var _fallback_before := Vector3.ZERO
var _light_masks := {}                 # Sonne und Mond: Lichtmaske von draußen, solange der Spieler drinnen ist
var _room_info: Dictionary = {}
var _money_label: Label
var customers: ShopCustomers = null       # Kunden und Blick des Verkäufers (solange der Spieler drin ist)
var theft: ShopTheft = null
var front: ShopFront = null
var robbery_ext: ShopRobberyExt = null
var _outfits := {}                      # shop_id -> Aussehen des Verkäufers (clerk_outfit)
var _stock := {}                          # Bestand je Laden (Spielstand), siehe ShopStock
var _bag := 0                             # Taschen aus dem Laden: so viele Plätze mehr im Korb (Spielstand)
var _basket: Array = []                   # Waren im Korb (noch unbezahlt)
var _basket_layer: CanvasLayer = null
var _basket_label: Label = null
var _closing_t := -1.0                    # läuft, sobald der Laden zu hat und der Spieler noch drin ist
var rooms := {}                           # Auftrag 62: shop_id -> ShopRoom, die Läden mit echtem Raum im Haus
var _in_house := false                    # der Spieler ist in so einem Raum (und nicht in einem alten weit draußen)
var _strollers: Array = []                # Kunden, die auf die Straße hinausgegangen sind
var _room_t := 0.0
var _shown := {}                          # shop_id -> 0 gemalte Auslage, 1 man sieht hinein, 2 man kann hinein
var _doors := {}                          # shop_id -> Tür (Welt)
var _wanted: Array = []                   # Räume, an denen gebaut werden darf: [ShopRoom, mit Leuten?], der wichtigste zuerst
var _active: Array = []
var _last_at := Vector3.ZERO
var _entering: ShopRoom = null            # wird gerade ohne Laufen betreten: Der Raum bleibt
var _buy_buttons: Array = []              # [Button, Ware] im offenen Kauf-Fenster


func setup(g: Node) -> void:
	game = g
	await get_tree().physics_frame
	_build_places()
	_build_house_rooms()
	GameState.register_section("shops", _save, _load, _reset)
	Events.on("game_ready", _on_game_ready)
	Events.on("cheats_collect", _on_cheats_collect)
	front = ShopFront.new()
	front.name = "Fronten"
	add_child(front)
	front.setup(self, game)
	robbery_ext = ShopRobberyExt.new()
	robbery_ext.name = "UeberfallVarianten"
	add_child(robbery_ext)
	robbery_ext.setup(self, game)
	_build_basket_hud()


# --- Abfragen für andere Systeme ---

func current_shop() -> Node:
	return _current


## Steht der Spieler in einem Raum, der wirklich im Haus liegt (Auftrag 62)?
func in_house() -> bool:
	return _current != null and _in_house


## Hat dieser Laden seinen Raum im Haus? (Mit `-- --laeden=alt` oder den alten Häusern: nein.)
func has_house(p: ShopPlace) -> bool:
	return p != null and rooms.has(p.shop_id) and RoomPlan.on()


## Steht hinter der Front gerade ein echter Raum, in den man schauen kann?
func room_ready(id: String) -> bool:
	return rooms.has(id) and (rooms[id] as ShopRoom).is_shown()


func shop_by_id(id: String) -> Node:
	return _by_id.get(id)


func all_shops() -> Array:
	return places.duplicate()


func open_now(place: ShopPlace) -> bool:
	return open_def(place.kind_def)


## Dasselbe für eine Art mit Öffnungszeiten (auch für Läden, die man nicht betreten kann).
func open_def(def: Dictionary) -> bool:
	if ShopBalance.CLOSING_ENABLED and is_holiday(GameState.day) and not bool(def.get("open_on_holiday", false)):
		return false
	return ShopKinds.is_open(def, GameState.weekday, float(game.day_night.hour))


func closed_text_of(place: ShopPlace) -> String:
	if _holiday_closed(place):
		return "Geschlossen, Feiertag"
	return ShopKinds.closed_text(place.kind_def, GameState.weekday, float(game.day_night.hour))


## Feiertag (jeder `HOLIDAY_PERIOD`-te Spieltag ab `HOLIDAY_OFFSET`): nur Läden mit `open_on_holiday` haben auf.
static func is_holiday(day: int) -> bool:
	return day >= ShopBalance.HOLIDAY_OFFSET and (day - ShopBalance.HOLIDAY_OFFSET) % ShopBalance.HOLIDAY_PERIOD == 0


func _holiday_closed(place: ShopPlace) -> bool:
	return ShopBalance.CLOSING_ENABLED and is_holiday(GameState.day) and not bool(place.kind_def.get("open_on_holiday", false))


## Darf man gerade eine Tür benutzen (nicht im Auto, auf dem Rad, in einer Blende, in einem Fenster)?
func can_enter_now() -> bool:
	return _current == null and not _busy and not game.busy_scene and not game.menus.is_open() \
			and game.player_mode() == "" and not GameState.down


func can_leave_now() -> bool:
	return _current != null and not _busy and not game.busy_scene and not game.menus.is_open() and not GameState.down \
			and not (theft != null and theft.holding > 0.0)


# --- Aufbau der Türen ---

func _ground_at(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p + Vector3(0, -3, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else WorldBuilder.CURB


func _build_places() -> void:
	for s in ShopKinds.shops():
		if not bool(s.get("enterable", false)):
			continue
		var kd := ShopKinds.def_of(s)
		if kd.is_empty() or not Rooms.has_room(ShopKinds.interior(s, kd)):
			continue
		var p := ShopPlace.new()
		p.name = "Laden_%s" % s["id"]
		p.system = self
		p.data = s
		p.kind_def = kd
		p.shop_id = String(s["id"])
		p.kind = String(s["kind"])
		p.title = String(s["name"])
		var wall := Vector3(float(s["door"][0]), 0.0, -float(s["door"][1]))
		var n := Vector3(float(s["facing"][0]), 0.0, -float(s["facing"][1])).normalized()
		p.facing = n
		var out := wall + n * ShopBalance.OUT_DISTANCE
		var gy := _ground_at(out)
		p.door_pos = Vector3(out.x, gy + 0.1, out.z)
		p.counter_pos = ShopBalance.ROOM_ORIGIN
		# Ansprechbarer Körper: dünn, dicht vor der Wand, +Z zeigt aus der Tür heraus
		p.collision_layer = 1
		p.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = ShopBalance.DOOR_BODY_SIZE
		cs.shape = box
		p.add_child(cs)
		add_child(p)
		p.global_position = Vector3(wall.x, gy + ShopBalance.DOOR_BODY_SIZE.y / 2.0, wall.z) + n * ShopBalance.DOOR_BODY_OFFSET
		p.rotation.y = atan2(n.x, n.z)
		p.add_to_group("shops")
		places.append(p)
		_by_id[p.shop_id] = p


func _on_game_ready(_d: Dictionary) -> void:
	for p in places:
		var pl: ShopPlace = p
		Events.send("marker_add", {"id": "shop:%s" % pl.shop_id, "pos": pl.door_pos, "label": pl.title, "kind": ShopBalance.MARKER_KIND,
				"icon": HudIcons.for_shop(pl.kind)})          # Auftrag 56: Symbol nach der Art des Ladens
	_add_house_nav()
	var wanted := String(game.args.get("laden", ""))
	if wanted != "" and _by_id.has(wanted):
		await enter(_by_id[wanted], false)
		return
	var pos: Vector3 = game.player.global_position
	if absf(pos.x) > ShopBalance.OUTSIDE_LIMIT or absf(pos.z) > ShopBalance.OUTSIDE_LIMIT:
		# Gespeichert im Innenraum: den gibt es nach dem Laden nicht, der Spieler steht wieder vor der Tür des Ladens.
		if _by_id.has(_saved_inside):
			_place_outside(_by_id[_saved_inside])
		else:
			game.player.global_position = game.spawn_point
			game.player.velocity = Vector3.ZERO
		GameState.position = game.player.global_position
		GameState.yaw = game.player.rotation.y
	else:
		await settle_position()
	_saved_inside = ""


## Nach dem Laden: Steht der Spieler im Raum eines Hauses, muss es den Raum sofort geben; hat der Laden zu, steht er davor.
func settle_position() -> void:
	var id := RoomPlan.at(game.player.global_position)
	if id == "" or not _by_id.has(id):
		return
	var p: ShopPlace = _by_id[id]
	if has_house(p) and open_now(p):
		(rooms[id] as ShopRoom).build_now()
		_pick_rooms(1.0)
		await get_tree().physics_frame
		_tick_threshold()
		return
	_place_outside(p)
	GameState.position = game.player.global_position
	GameState.yaw = game.player.rotation.y


func _place_outside(p: ShopPlace) -> void:
	game.player.global_position = p.door_pos
	game.player.velocity = Vector3.ZERO
	game.player.rotation.y = atan2(-p.facing.x, -p.facing.z) + PI     # Blick von der Tür weg (nach draußen)
	game.player.pitch = 0.0
	game.player.head.rotation.x = 0.0


# --- Betreten und Verlassen ---

func request_enter(p: ShopPlace) -> void:
	if not can_enter_now():
		return
	if not open_now(p):
		game.hud.toast(closed_text_of(p), "warn")
		return
	enter(p, true)


## Betritt einen Laden (mit `fade` über die Schwarzblende). Nur für offene Läden gedacht; die Prüfung macht request_enter.
func enter(p: ShopPlace, fade := true) -> void:
	if p == null or _busy or _current != null:
		return
	if has_house(p):
		await _enter_house(p)
		return
	_busy = true
	game.busy_scene = true
	if fade:
		game.hud.fade_to(1.0, ShopBalance.FADE_OUT)
		await get_tree().create_timer(ShopBalance.FADE_OUT + 0.05).timeout
	_build_room(p)
	# Der Boden braucht einen Physik-Schritt, bis er Kollision hat; erst dann kommt der Spieler.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var spawn: Vector3 = ShopBalance.ROOM_ORIGIN + Vector3(0.0, 0.12, float(_room_info["d"]) / 2.0 - 1.4)
	game.player.global_position = spawn
	game.player.velocity = Vector3.ZERO
	game.player.rotation.y = 0.0
	game.player.pitch = 0.0
	game.player.head.rotation.x = 0.0
	game.safety.safe_points.clear()
	_fallback_before = game.safety.fallback
	game.safety.fallback = spawn
	_set_outdoor_light(false)
	_current = p
	Events.send("shop_entered", {"shop": p})
	if fade:
		game.hud.fade_to(0.0, ShopBalance.FADE_IN)
	game.busy_scene = false
	_busy = false


func leave(fade := true) -> void:
	if _current == null or _busy:
		return
	_busy = true
	game.busy_scene = true
	if fade:
		game.hud.fade_to(1.0, ShopBalance.FADE_OUT)
		await get_tree().create_timer(ShopBalance.FADE_OUT + 0.05).timeout
	var p := _current
	if p != null and _in_house:
		_settle_basket_on_leave(p)
		_place_outside(p)
		_leave_house(p)
		if fade:
			game.hud.fade_to(0.0, ShopBalance.FADE_IN)
		game.busy_scene = false
		_busy = false
		return
	if p == null:
		# Während der Blende wurde alles zurückgesetzt (Neues Spiel, Spielstand geladen): der Raum ist schon weg.
		if fade:
			game.hud.fade_to(0.0, ShopBalance.FADE_IN)
		game.busy_scene = false
		_busy = false
		return
	_settle_basket_on_leave(p)
	_place_outside(p)
	_finish_leaving(p)
	if fade:
		game.hud.fade_to(0.0, ShopBalance.FADE_IN)
	game.busy_scene = false
	_busy = false


## Räumt den Innenraum weg und meldet shop_left (auch für den Fall, dass der Spieler anders hinausgekommen ist).
func _finish_leaving(p: ShopPlace) -> void:
	if _in_house:
		_leave_house(p)
		return
	put_back_basket(true)                   # Ware im Korb kommt ins Regal zurück (nur wer über `leave` hinausgeht, hat sie geklaut)
	_current = null
	_closing_t = -1.0
	_free_room(p)
	game.safety.safe_points.clear()
	game.safety.fallback = _fallback_before
	_set_outdoor_light(true)
	Events.send("shop_left", {"shop": p})


func _process(delta: float) -> void:
	_tick_house(delta)
	if _in_house:
		return
	# Wer drinnen aufgibt oder festgenommen wird, steht plötzlich wieder draußen: dann den Raum wegräumen.
	if _current != null and not _busy and game != null and game.player != null:
		if game.player.global_position.distance_to(ShopBalance.ROOM_ORIGIN) > 80.0:
			_finish_leaving(_current)
			return
		_tick_closing(delta)


## Ladenschluss, während der Spieler drin ist: erst ein Hinweis, nach `CLOSING_GRACE` Sekunden schickt der Verkäufer ihn hinaus
## (kein Diebstahl: die Ware im Korb kommt zurück). Bei einem Überfall oder einer Verfolgung wartet er.
func _tick_closing(delta: float) -> void:
	if not ShopBalance.CLOSING_ENABLED:
		return
	if open_now(_current):
		_closing_t = -1.0
		return
	if theft != null and (theft.alerted or theft.holding > 0.0):
		return
	if _robbery_active():
		return
	if _closing_t == -1.0:
		_closing_t = ShopBalance.CLOSING_GRACE
		game.hud.toast("Verkäufer: „Wir schließen gleich, bitte zahlen und gehen.“", "warn")
		return
	_closing_t -= delta
	if _in_house:
		_closing_house()
		return
	if _closing_t <= 0.0 and can_leave_now():
		_closing_t = -1.0
		game.hud.toast("Der Verkäufer schickt dich hinaus: Feierabend.", "warn")
		put_back_basket(true)
		leave(true)
	elif _closing_t <= 0.0 and game.menus.is_open():
		game.menus.close()


func _robbery_active() -> bool:
	var crime: Variant = game.systems.get("crime")
	if crime == null:
		return false
	var r: Variant = crime.get("robbery")
	return r is Object and bool((r as Object).get("active"))


func _set_outdoor_light(on: bool) -> void:
	# Drinnen sind Sonne und Mond ganz aus (Maske 0): Der Raum hat keine Wände, die Schatten werfen, sonst stünden
	# Verkäufer und Hände im Sonnenlicht. Das Umgebungslicht bleibt, die Lampen des Raums leuchten dazu.
	for l in [game.sun, game.moon]:
		var light := l as Light3D
		if light == null:
			continue
		var key := light.get_instance_id()
		if on:
			if _light_masks.has(key):
				light.light_cull_mask = int(_light_masks[key])
				_light_masks.erase(key)
		elif not _light_masks.has(key):
			_light_masks[key] = light.light_cull_mask
			light.light_cull_mask = 0


# --- Innenraum ---

func _build_room(p: ShopPlace) -> void:
	_free_room(p)
	_room = Node3D.new()
	_room.name = "Innenraum"
	add_child(_room)
	_room.global_position = ShopBalance.ROOM_ORIGIN
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(p.shop_id)
	var accent := Color(String(p.kind_def["sign"]["bg"]))
	ShopRoom.lock_builder()                      # baut gerade ein Thread einen Raum im Haus, wartet dieser hier hinter dem Schwarzbild
	RoomKit.light_factor = _lamp_factor()
	RoomKit.daylight = _daylight()
	RoomKit.solids = []
	_room_info = Rooms.build(ShopKinds.interior(p.data, p.kind_def), _room, p.title, rng, accent)
	_room.add_child(RoomKit.body_of(RoomKit.solids))      # Boden, Wände und Decke
	RoomKit.solids = []
	RoomKit.lock.unlock()
	# Tür nach draußen
	var door := RoomDoor.new()
	door.name = "Ausgang"
	door.system = self
	door.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.2, 2.3, 0.06)
	cs.shape = bs
	door.add_child(cs)
	_room.add_child(door)
	door.position = Vector3(0.0, 1.15, float(_room_info["d"]) / 2.0 - 0.08)
	make_clerk(p, _room, _room_info)
	make_shelves(p, _room, _room_info)
	var life := make_life(p, _room, _room_info, ShopGrid.new(float(_room_info["w"]), float(_room_info["d"])))
	customers = life[0]
	theft = life[1]
	_basket.clear()
	_closing_t = -1.0
	_refresh_basket_hud()


func clerk_seed(p: ShopPlace) -> int:
	return 7000 + (hash(p.shop_id) & 0xFFFF)


## Kleidung und Körper des Verkäufers (Auftrag 64): je Laden immer dieselben, einmal gewürfelt und gemerkt. ShopRoom bereitet damit den Körper vor.
func clerk_outfit(p: ShopPlace) -> Dictionary:
	if not _outfits.has(p.shop_id):
		_outfits[p.shop_id] = ClerkLook.outfit(ShopKinds.interior(p.data, p.kind_def), p.shop_id, Color(String(p.kind_def["sign"]["bg"])))
	return _outfits[p.shop_id]


func make_clerk(p: ShopPlace, room: Node3D, info: Dictionary) -> void:
	p.counter_pos = room.global_transform * (info["counter"] as Vector3)
	var clerk := Pedestrian.new()
	clerk.name = "Verkaeufer"
	room.add_child(clerk)
	var kind := ShopKinds.interior(p.data, p.kind_def)
	clerk.setup(clerk_seed(p), clerk_outfit(p), "dealer")     # Auftrag 64: Kleidung je Laden, Verhalten wie bisher
	clerk.remove_from_group("pedestrians")
	clerk.add_to_group("clerks")
	clerk.set_meta("shop", p)
	clerk.player_ref = game.player
	var talk := ClerkTalk.new()
	talk.shop = p
	talk.system = self
	clerk.set_meta("interactable", talk)
	clerk.global_position = room.global_transform * ((info["clerk"] as Vector3) + Vector3(0, 0.08, 0))
	clerk.look_yaw = float(info["clerk_yaw"]) + room.global_rotation.y
	clerk.stand_still(false)
	clerk.face(clerk.look_yaw)
	clerk.begin_act("idle")
	clerk.act_time = 1.0e9                  # der Verkäufer bleibt bei „stehen und schauen“ (kein Rauchen im Laden)
	p.clerk = clerk
	clerk.set_meta("till", info.get("till", {}))      # Überfall: wo die Kasse steht (`TillSpot`, Raumkoordinaten)
	ClerkWork.attach(clerk, kind, info)     # Auftrag 64: Handgriffe hinter der Theke


func make_shelves(p: ShopPlace, room: Node3D, info: Dictionary) -> void:
	var wares: Array = p.kind_def.get("wares", [])
	ShopStock.refresh(_stock, p.shop_id, wares, _now_hours(), GameState.day)
	_build_shelves(p, wares, room, info)


## Kunden und Diebstahl-Wache eines Raums: [ShopCustomers, ShopTheft].
func make_life(p: ShopPlace, room: Node3D, info: Dictionary, grid: ShopGrid) -> Array:
	var c := ShopCustomers.new()
	c.name = "Kunden"
	c.grid = grid
	room.add_child(c)
	c.setup(self, game, p, room, info, p.clerk as Pedestrian)
	if p.clerk is Pedestrian:
		(p.clerk as Pedestrian).set_meta("grid", grid)
	var t := ShopTheft.new()
	t.name = "Diebstahl"
	t.grid = grid
	room.add_child(t)
	t.setup(self, game, p, c)
	return [c, t]


# --- Läden ohne Ladebild (Auftrag 62, Teil B) ---

func _build_house_rooms() -> void:
	Mats.shader("flat")                     # im Hauptthread geladen, die Räume baut ein anderer (siehe RoomKit)
	for id: String in RoomPlan.all():
		if not _by_id.has(id):
			continue
		var r := ShopRoom.new()
		rooms[id] = r
		add_child(r)
		r.setup(self, game, _by_id[id], RoomPlan.of(id))
		_doors[id] = r.door_at()
	# Sonne, Mond und Laternen scheinen nicht durch die Hauswand auf Boden und Regale
	for l: Variant in [game.get("sun"), game.get("moon")] + (game.day_night.lamp_lights as Array):
		if l is Light3D:
			(l as Light3D).light_cull_mask &= ~RoomKit.LAYER


## Wege durch die Türen: Wer ein Ziel hat (Polizei, Flucht), kommt hinein, wer schlendert, bleibt draußen. Einmal beim Start, ein Raum, der
## gerade fehlt, stört nicht: Dort hat niemand ein Ziel.
func _add_house_nav() -> void:
	if not NavPoints.rooms.is_empty() and NavPoints.rooms_owner == get_instance_id():
		return
	NavPoints.rooms.clear()
	NavPoints.rooms_owner = get_instance_id()
	var map := get_world_3d().navigation_map
	for id: String in rooms:
		var plan := RoomPlan.of(id)
		var r: ShopRoom = rooms[id]
		var rects := RoomPlan.nav_rects(plan)
		var verts := PackedVector3Array()
		var nm := NavigationMesh.new()
		nm.cell_size = NavigationServer3D.map_get_cell_size(map)
		nm.cell_height = NavigationServer3D.map_get_cell_height(map)
		for q: Rect2 in rects:
			for c: Vector2 in [q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)]:
				verts.append(Vector3(c.x, 0.0, c.y))
		nm.vertices = verts
		for i in rects.size():
			nm.add_polygon(PackedInt32Array([i * 4, i * 4 + 1, i * 4 + 2, i * 4 + 3]))
		var region := NavigationRegion3D.new()
		region.name = "Netz"
		region.navigation_mesh = nm
		region.navigation_layers = Pedestrian.NAV_STREET
		r.add_child(region)
		var link := NavigationLink3D.new()
		link.name = "Schwelle"
		link.navigation_layers = Pedestrian.NAV_STREET
		link.start_position = RoomPlan.door(plan, RoomPlan.NAV_OUT - 0.1)
		link.end_position = r.to_room(NavPoints.closest(map, r.door_at(ShopBalance.HOUSE_OUT + 0.3)))
		r.add_child(link)
		NavPoints.rooms.append({"xf": r.global_transform, "inv": r.global_transform.affine_inverse(), "rects": rects, "id": id,
				"hx": float(plan["w"]) * 0.5 + 0.1, "z0": -float(plan["d"]) * 0.5 - 0.1, "z1": float(plan["d"]) * 0.5 + RoomPlan.wall, "plan": plan})


func _tick_house(delta: float) -> void:
	if rooms.is_empty() or game == null or game.player == null:
		return
	_tick_threshold()
	if _in_house:
		_tick_closing(delta)
	_room_t -= delta
	if _room_t <= 0.0:
		_pick_rooms(ShopBalance.HOUSE_TICK - _room_t)
		_room_t = ShopBalance.HOUSE_TICK
		_tick_strollers()
	# höchstens ein Schritt je Bild, der nächste Laden zuerst
	for e: Array in _wanted:
		var r: ShopRoom = e[0]
		if r.advance(e[1]):
			break
	for r: ShopRoom in _active:
		_sync_front(r)


## Welche Läden brauchen gerade einen Raum, und wie viel davon (docs/laeden.md, „Welche Räume da sind“)? `_wanted`: [ShopRoom, mit Leuten?].
func _pick_rooms(dt: float) -> void:
	var at: Vector3 = game.player.global_position
	var on := RoomPlan.on() and not WorldDepth.is_below(at)          # aus der U-Bahn sieht niemand in einen Laden
	var speed := at.distance_to(_last_at) / maxf(dt, 0.01)
	_last_at = at
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else at
	var look := -cam.global_basis.z if cam != null else Vector3.ZERO
	var list: Array = []
	for id: String in rooms:
		var r: ShopRoom = rooms[id]
		var door: Vector3 = _doors[id]
		var there := r.step != ShopRoom.Step.EMPTY
		var d := door.distance_to(at)
		if d > ShopBalance.HOUSE_FREE and not there:
			continue
		var inside := r == _entering or (_in_house and _current == r.place)
		var want := inside or (on and d < (ShopBalance.HOUSE_FREE if there else ShopBalance.HOUSE_BUILD) and open_now(r.place))
		if want and not there and not inside:
			want = speed < ShopBalance.HOUSE_SPEED and (d < ShopBalance.HOUSE_BEHIND or r.global_basis.z.dot(eye - door) > 0.5)
		if want:
			var turned := look.dot(door - eye) < 0.0 and d > ShopBalance.HOUSE_BEHIND         # hinter dem Rücken: später
			list.append([-1.0 if inside else d * (1.6 if turned else 1.0), r, d, inside])
		elif there and not r.holds(at, 0.6):
			r.free_room()
	list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	_wanted.clear()
	_active.clear()
	var live := 0
	for i in list.size():
		var r: ShopRoom = list[i][1]
		var inside: bool = list[i][3] or r.holds(at, 0.6)
		if i >= ShopBalance.HOUSE_MAX and not inside:
			if r.step != ShopRoom.Step.EMPTY:
				r.free_room()
			continue
		var d := float(list[i][2])
		var full := inside or (live < ShopBalance.HOUSE_LIVE_MAX and (d < ShopBalance.HOUSE_LIVE or (d < ShopBalance.HOUSE_LIVE_FREE and r.is_up())))
		if full:
			live += 1
		elif r.step > ShopRoom.Step.VIEW:
			r.settle_down()
		_wanted.append([r, full])
		_active.append(r)
	for id: String in _shown:                        # gerade weggeräumt
		if _shown[id] != 0 and not _active.has(rooms[id]):
			_sync_front(rooms[id])


## Ladenfront und Türkörper richten sich nach dem Raum: Die gemalte Auslage weicht, sobald man hineinschauen kann, der Körper vor der Tür,
## sobald man hindurchgehen kann.
func _sync_front(r: ShopRoom) -> void:
	var id := r.place.shop_id
	var now := int(r.is_shown()) + int(r.is_up())
	if int(_shown.get(id, 0)) == now:
		return
	_shown[id] = now
	if front != null:
		front.show_inner(id, not r.is_shown())
	_place_solid(r.place, not (r.is_up() and RoomPlan.on()))


## Der ansprechbare Körper vor der Tür steht nur, solange man nicht hindurch kann (zu, oder die alte Art mit Taste E).
func _place_solid(p: ShopPlace, solid: bool) -> void:
	for cs in p.get_children():
		if cs is CollisionShape3D and (cs as CollisionShape3D).disabled == solid:
			(cs as CollisionShape3D).set_deferred("disabled", not solid)


## Schwelle: Wer über die Innenseite der Hauswand tritt, ist im Laden, wer aus der Laibung heraus ist, wieder draußen.
func _tick_threshold() -> void:
	if _busy:
		return
	var at: Vector3 = game.player.global_position
	if _in_house:
		var r: ShopRoom = rooms[_current.shop_id]
		if r.holds(at, 0.25):
			return
		var p := _current
		if ShopCustomers._flat(at, r.door_at(RoomPlan.wall)) < 3.0:
			_settle_basket_on_leave(p)           # zur Tür hinaus: Unbezahltes ist geklaut
		_leave_house(p)                          # sonst (festgenommen, Klinik, versetzt): Ware zurück ins Regal
		return
	if _current != null or game.player_mode() != "":
		return
	for r: ShopRoom in _active:
		if r.is_up() and r.holds(at, -0.15):
			_come_in(r)
			return


func _come_in(r: ShopRoom) -> void:
	_current = r.place
	_in_house = true
	_room = r.life
	_room_info = r.info
	customers = r.customers
	theft = r.theft
	_basket.clear()
	_closing_t = -1.0
	_refresh_basket_hud()
	Events.send("shop_entered", {"shop": r.place, "house": true})


func _leave_house(p: ShopPlace) -> void:
	put_back_basket(true)
	_current = null
	_in_house = false
	_room = null
	_room_info = {}
	customers = null
	theft = null
	_closing_t = -1.0
	_refresh_basket_hud()
	Events.send("shop_left", {"shop": p, "house": true})


## Ohne Laufen hinein (Startparameter, Prüfskripte).
func _enter_house(p: ShopPlace) -> void:
	_busy = true
	var r: ShopRoom = rooms[p.shop_id]
	_entering = r
	r.build_now()
	await get_tree().physics_frame
	await get_tree().physics_frame
	game.player.global_position = r.door_at(-1.4) + Vector3(0, 0.12, 0)
	game.player.velocity = Vector3.ZERO
	game.player.rotation.y = r.global_rotation.y
	game.player.pitch = 0.0
	game.player.head.rotation.x = 0.0
	_busy = false
	_entering = null
	_come_in(r)


## Feierabend im echten Laden: Der Verkäufer kommt zu dir und schickt dich hinaus. Erst ganz am Ende stehst du ohne eigenes Zutun davor.
func _closing_house() -> void:
	if game.menus.is_open() and _closing_t <= 0.0:
		game.menus.close()
	if _closing_t <= 0.0 and theft != null and theft._repath <= 0.0:
		put_back_basket(true)
		if _closing_t > -0.5:
			game.hud.toast("Verkäufer: „Feierabend! Da ist die Tür.“", "warn")
		theft._repath = 1.0
		if is_instance_valid(theft.clerk) and theft.clerk.global_position.distance_to(game.player.global_position) > 1.6:
			theft._go(game.player.global_position, 2.0)
	if theft != null:
		theft._repath -= get_process_delta_time()
	if _closing_t <= -ShopBalance.CLOSING_LAST and can_leave_now():
		leave(true)


## Ein Kunde ist zur Tür hinaus: Er gehört jetzt dem System, nicht mehr dem Raum.
func adopt_stroller(ped: Pedestrian) -> void:
	var at := ped.global_transform
	ped.reparent(self)
	ped.global_transform = at
	ShopRoom.light_figure(ped, false)
	ped.stand_still(false)
	ped.state = Pedestrian.State.WANDER if ped.order_speed < ShopBalance.FLEE_SPEED else Pedestrian.State.PAUSE
	_strollers.append(ped)
	var map := get_world_3d().navigation_map
	ped.go_to(NavPoints.random_point_near(map, ped.global_position, 18.0, 40.0), ped.order_speed)


func _tick_strollers() -> void:
	var cam := get_viewport().get_camera_3d()
	for ped: Variant in _strollers.duplicate():
		if not is_instance_valid(ped):
			_strollers.erase(ped)
			continue
		var p := ped as Pedestrian
		var d: float = p.global_position.distance_to(game.player.global_position)
		if d > ShopBalance.STROLLER_FAR or (d > 12.0 and not p.dead and cam != null and not cam.is_position_in_frustum(p.global_position + Vector3(0, 1, 0))):
			_strollers.erase(ped)
			p.queue_free()


## Tageslicht draußen (0 Nacht bis 1 Tag) aus dem Umgebungslicht: bestimmt Schaufenster und das Licht, das hereinfällt.
func _daylight() -> float:
	if game == null or game.day_night == null or game.day_night.env == null:
		return 0.0
	return clampf(inverse_lerp(0.34, 0.85, game.day_night.env.ambient_light_energy), 0.0, 1.0)


## Wie stark die Lampen im Raum leuchten: nachts voll, am Tag weniger (das Umgebungslicht von draußen wirkt auch drinnen).
func _lamp_factor() -> float:
	if game == null or game.day_night == null or game.day_night.env == null:
		return 1.0
	var day := clampf(inverse_lerp(0.34, 0.85, game.day_night.env.ambient_light_energy), 0.0, 1.0)
	return lerpf(1.0, ShopBalance.LIGHT_DAY, day)


func _free_room(p: ShopPlace) -> void:
	if p != null:
		p.clerk = null
	customers = null
	theft = null
	if _room != null:
		_room.queue_free()
		_room = null


# --- Regale, Korb und Kaufen ---

func _now_hours() -> float:
	return float(GameState.day) * 24.0 + float(GameState.hour)


## Warenfächer aus der Raumbeschreibung (`stations`): je Fach ein dünner Körper vor dem Möbel, der E annimmt.
func _build_shelves(p: ShopPlace, wares: Array, room: Node3D, info: Dictionary) -> void:
	if not ShopBalance.SHELVES_ENABLED:
		return
	var i := 0
	for st in info.get("stations", []):
		var wi := int(st["ware"])
		if wares.is_empty() or wi < 0 or wi >= 99:
			continue
		var spot := ShelfSpot.new()
		spot.name = "Fach_%d" % i
		spot.system = self
		spot.shop = p
		spot.ware = wares[wi % wares.size()]
		spot.collision_layer = 1
		spot.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var sz := st["size"] as Vector2
		box.size = Vector3(sz.x, sz.y, 0.04)
		cs.shape = box
		spot.add_child(cs)
		room.add_child(spot)
		spot.position = st["pos"] as Vector3
		spot.rotation.y = float(st["yaw"])
		i += 1
	var atm: Variant = info.get("atm")
	if atm is Dictionary:
		var a := ShelfSpot.new()
		a.name = "Automat"
		a.system = self
		a.shop = p
		a.hint_label = "E  Geldautomat"
		a.action = func() -> void: game.hud.toast("Der Automat nimmt hier nur Karten, und Bargeld holst du nicht ab.", "warn")
		a.collision_layer = 1
		a.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.7, 1.0, 0.05)
		cs.shape = box
		a.add_child(cs)
		room.add_child(a)
		a.position = (atm as Dictionary)["pos"] + Vector3(0.0, 1.2, 0.0)
		a.rotation.y = float((atm as Dictionary)["yaw"])


func stock_of(p: Node, ware: Dictionary) -> int:
	return ShopStock.count(_stock, String(p.get("shop_id")), ware)


func basket_max() -> int:
	return ShopBalance.BASKET_MAX + _bag * ShopBalance.BASKET_BAG_BONUS


func basket_count() -> int:
	return _basket.size()


func basket_can_add() -> bool:
	return _basket.size() < basket_max()


func basket_total() -> float:
	var t := 0.0
	for w in _basket:
		t += float(w["price"])
	return t


func clerk_busy() -> bool:
	return theft != null and (theft.alerted or theft.holding > 0.0)


## E am Regal: die Ware kommt in den Korb (der Bestand sinkt sofort), bezahlt wird am Tresen.
func take_ware(p: Node, ware: Dictionary) -> bool:
	if p != _current:
		return false
	if not basket_can_add():
		Sfx.play("deny", -6.0)
		game.hud.toast("Der Korb ist voll.", "warn")
		return false
	if ShopStock.count(_stock, _current.shop_id, ware) <= 0:
		Sfx.play("deny", -6.0)
		game.hud.toast("%s ist ausverkauft." % ware["name"], "warn")
		return false
	ShopStock.change(_stock, _current.shop_id, ware, -1)
	_basket.append(ware)
	Sfx.play("click", -8.0)
	_refresh_basket_hud()
	Events.send("shop_taken", {"shop": p, "ware": ware["name"]})
	return true


## Legt den Korb zurück ins Regal (der Bestand kommt wieder). `quiet` ohne Hinweis.
func put_back_basket(quiet := false) -> void:
	if _basket.is_empty():
		return
	if _current != null:
		for w in _basket:
			ShopStock.change(_stock, _current.shop_id, w, 1)
	_basket.clear()
	_refresh_basket_hud()
	if not quiet:
		game.hud.toast("Alles zurückgelegt.", "")


func _bag_add(n: int) -> void:
	_bag = mini(_bag + n, ShopBalance.BAG_MAX)


## Bezahlt den Korb: erst Schwarzgeld, dann sauberes Geld; jede Ware wirkt (Heilung, Pflaster, Joints, Taschen …).
func checkout(p: ShopPlace) -> bool:
	if _basket.is_empty() or _current != p:
		return false
	var total := basket_total()
	if not ShopWare.pay(total):
		Sfx.play("deny", -4.0)
		game.hud.toast("Zu wenig Bargeld (%s)." % ShopWare.euro(total), "warn")
		return false
	var items := _basket.duplicate()
	_basket.clear()
	Sfx.play("cash")
	var lines: Array = []
	for w in items:
		lines.append(ShopWare.apply(w, p, _bag_add))
		Events.send("shop_bought", {"shop": p, "ware": w["name"], "price": float(w["price"])})
	game.hud.toast("Bezahlt: %s" % ShopWare.euro(total), "gain")
	if lines.size() <= 3:
		for l in lines:
			game.hud.toast(String(l), "gain")
	_refresh_basket_hud()
	_refresh_money()
	game.menus.close()
	return true


## Der Spieler geht hinaus: Ware im Korb ist geklaut (Ladendiebstahl), sonst nichts.
func _settle_basket_on_leave(p: ShopPlace) -> void:
	if _basket.is_empty():
		return
	var items := _basket.duplicate()
	var value := basket_total()
	_basket.clear()
	_refresh_basket_hud()
	if ShopBalance.THEFT_ENABLED and theft != null:
		theft.on_leave(items, value)
		for w in items:
			ShopWare.apply(w, p, _bag_add)
	else:
		# ohne Diebstahl-Regel kommt die Ware ins Regal zurück
		for w in items:
			ShopStock.change(_stock, p.shop_id, w, 1)


func _build_basket_hud() -> void:
	_basket_layer = CanvasLayer.new()
	_basket_layer.layer = 4
	_basket_layer.visible = false
	add_child(_basket_layer)
	_basket_label = Glass.label("", 18, Glass.TEXT)
	_basket_label.position = Vector2(24.0, 150.0)
	_basket_layer.add_child(_basket_label)


func _refresh_basket_hud() -> void:
	if _basket_label == null:
		return
	_basket_layer.visible = not _basket.is_empty() and _current != null
	if _basket.is_empty():
		return
	var names: Array = []
	for w in _basket:
		names.append(String(w["name"]))
	_basket_label.text = "Korb %d/%d: %s  (%s)" % [_basket.size(), basket_max(), ", ".join(names), ShopWare.euro(basket_total())]


func open_buy(p: ShopPlace) -> void:
	if game.menus.is_open() or _current != p:
		return
	if _in_house and not open_now(p):
		game.hud.toast("Verkäufer: „Die Kasse ist schon zu.“", "warn")
		return
	var wares: Array = p.kind_def.get("wares", [])
	if wares.is_empty() and _basket.is_empty():
		game.hud.toast("Am Schalter wird nur Geld bewegt – hier gibt es nichts zu kaufen.", "warn")
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var t := Glass.label(p.title, 28)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var sub := Glass.label(String(p.kind_def.get("label", "")), 14, Glass.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	_money_label = Glass.label("", 16, Glass.MONEY_DIRTY)
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_money_label)
	_refresh_money()
	if not _basket.is_empty():
		box.add_child(Glass.label("Dein Korb", 15, Glass.DIM))
		for w in _basket:
			box.add_child(Glass.label("%s   %s" % [w["name"], ShopWare.euro(float(w["price"]))], 15))
		box.add_child(game.menus.button("Bezahlen (%s)" % ShopWare.euro(basket_total()), func() -> void: checkout(p), 18))
		box.add_child(game.menus.button("Alles zurücklegen", func() -> void: _put_back_and_close(), 16))
	if not wares.is_empty():
		if not _basket.is_empty():
			box.add_child(Glass.label("Gleich mitnehmen", 15, Glass.DIM))
		_buy_buttons.clear()
		for w in wares:
			var ware: Dictionary = w
			var b: Button = game.menus.button(_ware_text(p, ware), func() -> void: _quick_buy(p, ware), 17)
			box.add_child(b)
			_buy_buttons.append([b, ware])
	# Auftrag 56: andere Systeme dürfen Zeilen anhängen (Pfand, Fundsachen); jede schließt das Menü nach der Aktion
	Events.send("shop_menu", {"shop": p, "kind": p.kind, "add": func(text: String, run: Callable) -> void:
		box.add_child(game.menus.button(text, func() -> void:
			run.call()
			game.menus.close(), 17))})
	box.add_child(game.menus.button("Gehen", func() -> void: game.menus.close(), 17))
	game.menus.open_custom("shop_buy", box, 460.0)


func _put_back_and_close() -> void:
	put_back_basket(false)
	game.menus.close()


func _ware_text(p: ShopPlace, ware: Dictionary) -> String:
	var left := ShopStock.count(_stock, p.shop_id, ware)
	var tail := "(+%d Gesundheit)" % int(ware["heal"]) if int(ware["heal"]) > 0 else "(%s)" % ShopWare.KIND_TEXT.get(String(ware.get("kind", "")), "")
	if left <= 0:
		return "%s   ausverkauft" % ware["name"]
	var stock := "" if ShopStock.unlimited(ware) else "   noch %d" % left
	return "%s   %s   %s%s" % [ware["name"], ShopWare.euro(float(ware["price"])), tail, stock]


func _quick_buy(p: ShopPlace, ware: Dictionary) -> void:
	buy(p, ware)
	for e in _buy_buttons:
		if is_instance_valid(e[0]):
			(e[0] as Button).text = _ware_text(p, e[1])


func buy(p: ShopPlace, ware: Dictionary) -> bool:
	if ShopStock.count(_stock, p.shop_id, ware) <= 0:
		game.hud.toast("%s ist ausverkauft." % ware["name"], "warn")
		return false
	var price := float(ware["price"])
	if not ShopWare.pay(price):
		game.hud.toast("Zu wenig Bargeld.", "warn")
		return false
	ShopStock.change(_stock, p.shop_id, ware, -1)
	game.hud.toast(ShopWare.apply(ware, p, _bag_add), "gain")
	_refresh_money()
	Events.send("shop_bought", {"shop": p, "ware": ware["name"], "price": price})
	return true


func _refresh_money() -> void:
	if _money_label != null and is_instance_valid(_money_label):
		_money_label.text = "Bargeld: %s" % ShopWare.euro(GameState.dirty + GameState.clean)


func _euro(v: float) -> String:
	return ShopWare.euro(v)


# --- Testmenü ---

## Einträge fürs Testmenü (Ereignis `cheats_collect`): zu jedem Laden springen (nach Art) und die Ladenzeit stellen.
func _on_cheats_collect(d: Dictionary) -> void:
	if not d.has("add") or not d.has("place"):
		return
	var add: Callable = d["add"]
	var place: Callable = d["place"]
	var kinds_seen := {}
	for p in places:
		var pl: ShopPlace = p
		if kinds_seen.has(pl.kind):
			continue
		kinds_seen[pl.kind] = true
		place.call("Zu %s (%s)" % [pl.title, String(pl.kind_def.get("label", pl.kind))], pl.door_pos)
	add.call("Läden", "Ladenzeit: Mitternacht", func() -> String: return _set_hour_cheat(0.0))
	add.call("Läden", "Ladenzeit: Mittag", func() -> String: return _set_hour_cheat(12.0))
	add.call("Läden", "Läden auffüllen", func() -> String:
		_stock.clear()
		if _current != null:
			# Wer gerade im Laden steht: das Regal hier sofort neu anlegen (sonst zählt `change` ins Leere).
			ShopStock.fill(_stock, _current.shop_id, _current.kind_def.get("wares", []), _now_hours(), GameState.day)
		return "Alle Regale sind wieder voll.")


func _set_hour_cheat(h: float) -> String:
	var dn: Node = game.day_night
	dn.hold = false
	dn.hour = h
	dn.target_hour = h
	GameState.hour = h
	if dn.has_method("apply"):
		dn.call("apply")
	return "Uhrzeit: %d Uhr" % int(h)


# --- Spielstand ---

func _save() -> Dictionary:
	# Was im Korb liegt, gehört beim Laden wieder ins Regal (der Korb selbst wird nicht gespeichert).
	var st := _stock.duplicate(true)
	if _current != null:
		for w in _basket:
			ShopStock.change(st, _current.shop_id, w, 1)
	return {"inside": _current.shop_id if _current != null else "", "stock": st, "bag": _bag}


func _load(d: Dictionary) -> void:
	_saved_inside = String(d.get("inside", ""))
	_stock = ShopStock.sanitize(d.get("stock", {}))
	_bag = clampi(int(d.get("bag", 0)), 0, ShopBalance.BAG_MAX)


func _reset() -> void:
	_saved_inside = ""
	_stock.clear()
	_bag = 0
	_basket.clear()
	_closing_t = -1.0
	if robbery_ext != null:
		robbery_ext.reset()
	if _current != null:
		_finish_leaving(_current)
	for id: String in rooms:
		(rooms[id] as ShopRoom).free_room()        # auch erschossene Verkäufer und geflohene Kunden beginnen neu
	for ped: Variant in _strollers:
		if is_instance_valid(ped):
			(ped as Node).queue_free()
	_strollers.clear()
	_refresh_basket_hud()                       # sonst bliebe die Korb-Anzeige des alten Spiels stehen

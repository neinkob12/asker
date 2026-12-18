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


func setup(g: Node) -> void:
	game = g
	await get_tree().physics_frame
	_build_places()
	GameState.register_section("shops", _save, _load, _reset)
	Events.on("game_ready", _on_game_ready)


# --- Abfragen für andere Systeme ---

func current_shop() -> Node:
	return _current


func shop_by_id(id: String) -> Node:
	return _by_id.get(id)


func all_shops() -> Array:
	return places.duplicate()


func open_now(place: ShopPlace) -> bool:
	return ShopKinds.is_open(place.kind_def, GameState.weekday, float(game.day_night.hour))


func closed_text_of(place: ShopPlace) -> String:
	return ShopKinds.closed_text(place.kind_def, GameState.weekday, float(game.day_night.hour))


## Darf man gerade eine Tür benutzen (nicht im Auto, auf dem Rad, in einer Blende, in einem Fenster)?
func can_enter_now() -> bool:
	return _current == null and not _busy and not game.busy_scene and not game.menus.is_open() \
			and game.player_mode() == "" and not GameState.down


func can_leave_now() -> bool:
	return _current != null and not _busy and not game.busy_scene and not game.menus.is_open() and not GameState.down


# --- Aufbau der Türen ---

func _ground_at(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p + Vector3(0, -3, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else WorldBuilder.CURB


func _build_places() -> void:
	for s in ShopKinds.shops():
		if not bool(s.get("enterable", false)):
			continue
		var kd := ShopKinds.kind(String(s["kind"]))
		if kd.is_empty() or not Rooms.has_room(String(kd.get("interior", ""))):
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
		Events.send("marker_add", {"id": "shop:%s" % pl.shop_id, "pos": pl.door_pos, "label": pl.title, "kind": ShopBalance.MARKER_KIND})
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
	_saved_inside = ""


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
	if _busy or _current != null:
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
	_place_outside(p)
	_finish_leaving(p)
	if fade:
		game.hud.fade_to(0.0, ShopBalance.FADE_IN)
	game.busy_scene = false
	_busy = false


## Räumt den Innenraum weg und meldet shop_left (auch für den Fall, dass der Spieler anders hinausgekommen ist).
func _finish_leaving(p: ShopPlace) -> void:
	_current = null
	_free_room(p)
	game.safety.safe_points.clear()
	game.safety.fallback = _fallback_before
	_set_outdoor_light(true)
	Events.send("shop_left", {"shop": p})


func _process(_delta: float) -> void:
	# Wer drinnen aufgibt oder festgenommen wird, steht plötzlich wieder draußen: dann den Raum wegräumen.
	if _current != null and not _busy and game != null and game.player != null:
		if game.player.global_position.distance_to(ShopBalance.ROOM_ORIGIN) > 80.0:
			_finish_leaving(_current)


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
	RoomKit.light_factor = _lamp_factor()
	RoomKit.daylight = _daylight()
	_room_info = Rooms.build(String(p.kind_def["interior"]), _room, p.title, rng, accent)
	p.counter_pos = ShopBalance.ROOM_ORIGIN + (_room_info["counter"] as Vector3)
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
	# Verkäufer
	var clerk := Pedestrian.new()
	clerk.name = "Verkaeufer"
	_room.add_child(clerk)
	clerk.setup(7000 + (hash(p.shop_id) & 0xFFFF), {"outfit": "clerk"}, "dealer")     # Auftrag 55: Aussehen Verkäufer (Schürze), Verhalten wie bisher
	clerk.remove_from_group("pedestrians")
	clerk.add_to_group("clerks")
	clerk.set_meta("shop", p)
	clerk.player_ref = game.player
	var talk := ClerkTalk.new()
	talk.shop = p
	talk.system = self
	clerk.set_meta("interactable", talk)
	clerk.global_position = ShopBalance.ROOM_ORIGIN + (_room_info["clerk"] as Vector3) + Vector3(0, 0.08, 0)
	clerk.look_yaw = float(_room_info["clerk_yaw"])
	clerk.stand_still(false)
	clerk.model.rotation.y = clerk.look_yaw
	p.clerk = clerk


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
	if _room != null:
		_room.queue_free()
		_room = null


# --- Kaufen ---

func open_buy(p: ShopPlace) -> void:
	if game.menus.is_open() or _current != p:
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
	for w in p.kind_def.get("wares", []):
		var ware: Dictionary = w
		var text := "%s   %s   (+%d Gesundheit)" % [ware["name"], _euro(float(ware["price"])), int(ware["heal"])]
		box.add_child(game.menus.button(text, func() -> void: buy(p, ware), 17))
	box.add_child(game.menus.button("Gehen", func() -> void: game.menus.close(), 17))
	game.menus.open_custom("shop_buy", box, 460.0)


func buy(p: ShopPlace, ware: Dictionary) -> bool:
	if not GameState.spend_dirty(float(ware["price"])):
		game.hud.toast("Zu wenig Bargeld.", "warn")
		return false
	GameState.heal(float(ware["heal"]))
	game.hud.toast("%s: +%d Gesundheit" % [ware["name"], int(ware["heal"])], "gain")
	_refresh_money()
	Events.send("shop_bought", {"shop": p, "ware": ware["name"], "price": float(ware["price"])})
	return true


func _refresh_money() -> void:
	if _money_label != null and is_instance_valid(_money_label):
		_money_label.text = "Bargeld: %s" % _euro(GameState.dirty)


func _euro(v: float) -> String:
	return ("%.2f €" % v).replace(".", ",")


# --- Spielstand ---

func _save() -> Dictionary:
	return {"inside": _current.shop_id if _current != null else ""}


func _load(d: Dictionary) -> void:
	_saved_inside = String(d.get("inside", ""))


func _reset() -> void:
	_saved_inside = ""
	if _current != null:
		_finish_leaving(_current)

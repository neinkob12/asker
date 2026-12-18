class_name ShopTheft
extends Node
## Ladendiebstahl (Auftrag 55): Wer mit Ware im Korb hinausgeht, ohne zu bezahlen, klaut. Der Verkäufer sieht dich nur, wenn du in
## seinem Sichtkegel bist (`ShopCustomers.clerk_sees`, 100°, Sichtlinie frei); dreht er sich gerade weg, kommst du unbemerkt zur Tür.
## Sieht er dich nahe der Tür mit Ware, ruft er, läuft hinter dir her und packt zu (nimmt die Ware zurück und schubst dich, selten
## holt er den Schläger). Wer draußen ist, hat gestohlen: kleiner Alarmton am Ausgang, Ereignis `crime` (kind `theft`; unbemerkt nur
## klein, die Kamera sieht es), bei bemerktem Diebstahl mit hohem Warenwert dazu `alarm`. Ereignis `shop_theft {shop, value, seen}`.

var system: Node
var game: Node
var customers: ShopCustomers
var shop: ShopPlace
var clerk: Pedestrian = null
var alerted := false                    # der Verkäufer hat dich bemerkt und läuft hinter dir her
var holding := 0.0                      # Sekunden, in denen er dich festhält (Tür gesperrt)
var grabs := 0                          # wie oft er zugepackt hat (Prüfskript)
var _repath := 0.0
var _poll := 0.0
var _bat_t := -1.0
var _rng := RandomNumberGenerator.new()


func setup(sys: Node, g: Node, p: ShopPlace, c: ShopCustomers) -> void:
	system = sys
	game = g
	shop = p
	clerk = p.clerk as Pedestrian
	customers = c
	_rng.seed = hash("%s|klau|%d" % [p.shop_id, GameState.day])


func _door_pos() -> Vector3:
	return ShopBalance.ROOM_ORIGIN + Vector3(0.0, 0.0, float(system.get("_room_info")["d"]) / 2.0)


func _physics_process(delta: float) -> void:
	if not ShopBalance.THEFT_ENABLED or clerk == null or not is_instance_valid(clerk) or clerk.dead:
		return
	if holding > 0.0:
		holding -= delta
	if _bat_t >= 0.0:
		_bat_t -= delta
		if _bat_t < 0.0:
			_bat_t = -1.0
			_hit(ShopBalance.THEFT_BAT_DAMAGE, "Der Verkäufer schlägt mit dem Schläger zu!")
	var unpaid: bool = system.call("basket_count") > 0
	if not unpaid:
		if alerted:
			_calm()
		return
	var ppos: Vector3 = game.player.global_position
	if not alerted:
		_poll -= delta
		if _poll > 0.0:
			return
		_poll = 0.12
		var to_door := Vector2(ppos.x - _door_pos().x, ppos.z - _door_pos().z).length()
		if to_door <= ShopBalance.THEFT_WATCH_DOOR and customers.clerk_sees(ppos):
			_alert()
		return
	# verfolgt
	_repath -= delta
	var d := clerk.global_position.distance_to(ppos)
	if d <= ShopBalance.THEFT_GRAB_DISTANCE and holding <= 0.0:
		_grab()
	elif _repath <= 0.0 and holding <= 0.0:
		_repath = 0.3
		clerk.walk_path(PackedVector3Array([Vector3(ppos.x, clerk.global_position.y, ppos.z)]), ShopBalance.THEFT_CHASE_SPEED)


func _alert() -> void:
	alerted = true
	customers.force_clerk_watch()
	Sfx.play("alert", -10.0)
	GameState.toast.emit("Verkäufer: „Hey! Erst bezahlen!“", "warn")
	Events.send("shop_theft_noticed", {"shop": shop})


func _calm() -> void:
	alerted = false
	if is_instance_valid(clerk) and not clerk.dead:
		var back := ShopBalance.ROOM_ORIGIN + (system.get("_room_info")["clerk"] as Vector3) + Vector3(0, 0.08, 0)
		clerk.walk_path(PackedVector3Array([back]), 2.0)


func _hit(dmg: float, text: String) -> void:
	game.player.take_damage(dmg, clerk.global_position)
	GameState.toast.emit(text, "bad")


## Er packt zu: Ware zurück ins Regal, ein Schubser (selten der Schläger), die Tür ist kurz zu.
func _grab() -> void:
	grabs += 1
	holding = 1.6
	system.call("put_back_basket", true)
	var bat := _rng.randf() < ShopBalance.THEFT_BAT_CHANCE
	Sfx.play("deny", -4.0)
	if bat:
		GameState.toast.emit("Der Verkäufer packt dich und greift unter den Tresen …", "bad")
		_bat_t = ShopBalance.THEFT_BAT_DELAY
	else:
		_hit(ShopBalance.THEFT_SHOVE_DAMAGE, "Der Verkäufer packt dich, nimmt die Ware zurück und schubst dich.")
	Events.send("shop_theft_stopped", {"shop": shop, "bat": bat})
	_calm()
	customers.force_clerk_watch()


## Der Spieler geht mit unbezahlter Ware hinaus: gestohlen. `value` = Preis der Ware, `items` = die Waren.
func on_leave(_items: Array, value: float) -> void:
	var seen := alerted or (clerk != null and is_instance_valid(clerk) and not clerk.dead and customers.clerk_sees(game.player.global_position))
	Sfx.play("alert", ShopBalance.THEFT_ALARM_VOLUME)
	var pos: Vector3 = shop.door_pos
	var sev := ShopBalance.THEFT_SEVERITY_SEEN if seen else ShopBalance.THEFT_SEVERITY_QUIET
	Events.send("crime", {"kind": "theft", "pos": pos, "severity": sev})
	if seen and value >= ShopBalance.THEFT_ALARM_VALUE:
		Events.send("alarm", {"pos": pos, "shop": shop})
	Events.send("shop_theft", {"shop": shop, "value": value, "seen": seen})
	GameState.toast.emit("Geklaut (%s)%s" % [ShopWare.euro(value), " – der Verkäufer hat es gesehen!" if seen else ""], "warn" if seen else "gain")
	alerted = false

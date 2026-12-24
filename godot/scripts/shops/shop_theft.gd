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
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _bat_t := -1.0
var _back_in := -1.0                    # so lange bleibt er nach einem Diebstahl noch in der Tür stehen
var grid: ShopGrid = null                 # Wege im Raum (kommt vom ShopSystem)
var _rng := RandomNumberGenerator.new()


func setup(sys: Node, g: Node, p: ShopPlace, c: ShopCustomers) -> void:
	system = sys
	game = g
	shop = p
	clerk = p.clerk as Pedestrian
	customers = c
	_rng.seed = hash("%s|klau|%d" % [p.shop_id, GameState.day])


func _door_pos() -> Vector3:
	return customers.door_at()


func _physics_process(delta: float) -> void:
	if holding > 0.0:
		holding -= delta
	if not ShopBalance.THEFT_ENABLED or clerk == null or not is_instance_valid(clerk) or clerk.dead:
		# Ohne Verkäufer (tot, ausgeschaltet oder weg) hält niemand die Tür zu und niemand verfolgt dich.
		holding = 0.0
		alerted = false
		_bat_t = -1.0
		return
	if _bat_t >= 0.0:
		_bat_t -= delta
		if _bat_t < 0.0:
			_bat_t = -1.0
			_hit(ShopBalance.THEFT_BAT_DAMAGE, "Der Verkäufer schlägt mit dem Schläger zu!")
	if _back_in >= 0.0:
		_back_in -= delta
		if _back_in < 0.0:
			_calm()
	if system.call("current_shop") != shop:
		return                               # im Haus steht der Verkäufer auch da, wenn du draußen vorbeigehst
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
		var here := customers.to_room(ppos)
		var line := float(customers.info["d"]) / 2.0
		if line - here.z < -0.5:
			return                               # schon draußen: `on_leave` rechnet ab
		var to_door := Vector2(here.x, here.z).distance_to(Vector2(float(customers.info.get("door_x", 0.0)), line))      # Eckläden und Schläuche: der Weg zählt, nicht die Tiefe
		var v: Vector3 = customers.xf.basis.inverse() * (game.player.velocity as Vector3)
		var heading := Vector2(v.x, v.z).dot((Vector2(float(customers.info.get("door_x", 0.0)), line) - Vector2(here.x, here.z)).normalized()) > 0.5        # läuft zur Tür
		if (to_door <= ShopBalance.THEFT_WATCH_NEAR or (heading and to_door <= ShopBalance.THEFT_WATCH_DOOR)) and customers.clerk_sees(ppos):
			_alert()
		return
	# verfolgt (ist er niedergeschlagen oder am Boden, rührt er sich nicht: sonst bräche `walk_path` seine Ragdoll ab)
	if _clerk_down():
		return
	_repath -= delta
	var d := clerk.global_position.distance_to(ppos)
	_track_stuck(delta, ppos)
	if d <= ShopBalance.THEFT_GRAB_DISTANCE and holding <= 0.0:
		_grab()
	elif _repath <= 0.0 and holding <= 0.0:
		_repath = 0.3
		_go(ppos, ShopBalance.THEFT_CHASE_SPEED)


## Liegt der Verkäufer am Boden, wird er gerade getroffen (Schlag, Ragdoll, Betäubung) oder hat er die Hände oben (Überfall)?
func _clerk_down() -> bool:
	return clerk.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.STAGGER, Pedestrian.State.GETUP, Pedestrian.State.DEAD,
			Pedestrian.State.FIGHT, Pedestrian.State.THREAT]


## Geht auf eigenem Weg um die Möbel herum zu einem Weltpunkt.
func _go(world: Vector3, speed: float) -> void:
	if _clerk_down():
		return
	var y := clerk.global_position.y
	var pts := PackedVector3Array()
	if grid != null:
		pts = grid.path(clerk.get_world_3d().direct_space_state, customers.to_room(clerk.global_position), customers.to_room(world), y)
	if pts.is_empty():
		pts = PackedVector3Array([Vector3(world.x, y, world.z)])
	clerk.walk_path(pts, speed)


## Kommt der Verkäufer trotz Wegsuche nicht voran (zugestellter Raum), steht er nach kurzer Zeit neben dir: „über die Theke gelangt“.
func _track_stuck(delta: float, ppos: Vector3) -> void:
	if clerk.global_position.distance_to(_last_pos) < 0.12 * delta * 10.0:
		_stuck_t += delta
	else:
		_stuck_t = 0.0
		_last_pos = clerk.global_position
	if _stuck_t > 1.2 and clerk.global_position.distance_to(ppos) > ShopBalance.THEFT_GRAB_DISTANCE:
		_stuck_t = 0.0
		var dir := (clerk.global_position - ppos)
		dir.y = 0.0
		var step := dir.normalized() * (ShopBalance.THEFT_GRAB_DISTANCE - 0.2)
		clerk.global_position = Vector3(ppos.x + step.x, clerk.global_position.y, ppos.z + step.z)
		_last_pos = clerk.global_position


func _alert() -> void:
	alerted = true
	customers.force_clerk_watch()
	Sfx.play("alert", -10.0)
	GameState.toast.emit("Verkäufer: „Hey! Erst bezahlen!“", "warn")
	Events.send("shop_theft_noticed", {"shop": shop})


func _calm() -> void:
	alerted = false
	if is_instance_valid(clerk) and not clerk.dead:
		_go(customers.xf * (customers.info["clerk"] as Vector3), 2.0)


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
	if seen and customers.in_house and is_instance_valid(clerk) and not clerk.dead:
		_go(customers.door_at(-0.8), ShopBalance.THEFT_CHASE_SPEED)      # bis zur Tür hinterher, dann zurück an die Kasse
		_back_in = 5.0

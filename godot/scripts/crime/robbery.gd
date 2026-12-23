class_name Robbery
extends Node
## Laden überfallen (Auftrag 54). Der Verkäufer (Gruppe `clerks`, Meta `shop`) hebt die Hände, sobald die gezogene Waffe auf
## ihn zeigt; hält der Spieler sie `ROBBERY_AIM_HOLD` lang drauf, beginnt der Überfall: ein Balken „Kasse wird geleert“ läuft
## `ROBBERY_TIME` Sekunden, nach `ROBBERY_ALARM_DELAY` löst der Verkäufer den Alarm aus. Am Ende kommt die Beute als Schwarzgeld.
## Kasse (rob2): Der Verkäufer geht an die Kasse, öffnet sie und legt die Beute (300 bis 1000 € je Laden und Tag) auf den Tresen;
## der Spieler steckt sie ein, wenn er nah genug steht (`pile`). Bricht der Spieler vor dem Öffnen ab (länger als `ROBBERY_GRACE`
## wegsehen, Waffe weg, Laden verlassen, zu weit, am Boden), gibt es kein Geld. Danach ist der Laden gesperrt (Spielstunden).
## Die Läden kommen aus der Absprache `shops` (Knoten in Gruppe `shops`: shop_id, kind, title, door_pos, counter_pos, clerk,
## is_open()), das System `shops` ist nicht nötig. Ereignisse: robbery_started, robbery_finished, alarm, crime (robbery).

var game: Node
var armory: Armory
var hud_ui: CrimeHud
var audio: CrimeAudio
var active := false
var shop: Node = null
var clerk: Pedestrian = null
var t := 0.0
var loot := 0.0
var alarm_sent := false
var locks := {}                  # shop_id -> Spielstunde (absolut), bis zu der der Laden gesperrt ist
var rng := RandomNumberGenerator.new()
var last_reason := ""            # warum der letzte Versuch nicht zustande kam: "locked", "closed", "kind", "range" …
var _grace := 0.0
var _aim_hold := 0.0
var _aim_clerk: Pedestrian = null
var _till := Vector3.ZERO        # Stelle am Boden vor der Kasse, an die die Kassenkraft geht
var _counter := Vector3.ZERO     # Kasse (Tresen) selbst, Höhe der Ablage
var _walking := false            # die Kassenkraft geht gerade zur Kasse
var _walk_t := 0.0
var _open_t := -1.0              # > 0: die Kasse wird geöffnet (Sekunden übrig)
var _till_open := false          # die Beute liegt auf dem Tresen
var pile: MeshInstance3D = null  # das Geld auf dem Tresen
var pile_amount := 0.0
var _pile_t := 0.0


func setup(g: Node, a: Armory, h: CrimeHud, au: CrimeAudio) -> void:
	game = g
	armory = a
	hud_ui = h
	audio = au
	rng.seed = 31337


func reset() -> void:
	active = false
	shop = null
	clerk = null
	t = 0.0
	alarm_sent = false
	locks.clear()
	_grace = 0.0
	_aim_hold = 0.0
	_walking = false
	_open_t = -1.0
	_till_open = false
	_free_pile()
	if hud_ui != null:
		hud_ui.set_robbery(false)


static func now_hours() -> float:
	return float(GameState.day) * 24.0 + GameState.hour


func is_locked(shop_id: String) -> bool:
	return float(locks.get(shop_id, -1.0)) > now_hours()


func lock_hours_left(shop_id: String) -> float:
	return maxf(float(locks.get(shop_id, 0.0)) - now_hours(), 0.0)


## Der Laden, zu dem dieser Verkäufer gehört (Meta `shop`, das System `shops` oder die Gruppe `shops`), sonst null.
func shop_of(ped: Node) -> Node:
	if ped.has_meta("shop"):
		var m: Variant = ped.get_meta("shop")
		if typeof(m) == TYPE_OBJECT and is_instance_valid(m) and m is Node:
			return m as Node
		for n in get_tree().get_nodes_in_group("shops"):
			if String(m) == String(n.get("shop_id")):
				return n
	var sys: Variant = game.systems.get("shops") if game != null else null
	if sys != null and sys.has_method("current_shop"):
		var cur: Variant = sys.call("current_shop")
		if cur != null and cur.get("clerk") == ped:
			return cur as Node
	for n in get_tree().get_nodes_in_group("shops"):
		if n.get("clerk") == ped:
			return n
	return null


## Warum ein Überfall hier nicht geht, oder "" wenn er geht.
func why_not(shop_node: Node, ped: Node) -> String:
	if shop_node == null:
		return "noshop"
	var id := String(shop_node.get("shop_id"))
	var kind := String(shop_node.get("kind")).to_lower()
	if ped.is_in_group("dealer") or id in CrimeBalance.NOT_ROBBABLE_IDS:
		return "hein"
	if kind in CrimeBalance.NOT_ROBBABLE:
		return "kind"
	if shop_node.has_method("is_open") and not bool(shop_node.call("is_open")):
		return "closed"
	if is_locked(id):
		return "locked"
	return ""


## Kassenbestand dieses Ladens an diesem Tag: fest aus Laden und Tag gewürfelt (nicht aus dem globalen Zufall).
func loot_for(shop_id: String, kind: String) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%s|kasse|%d" % [shop_id, GameState.day])
	var range_v: Array = CrimeBalance.LOOT.get(kind.to_lower(), CrimeBalance.LOOT["default"])
	return roundf(lerpf(float(range_v[0]), float(range_v[1]), r.randf()))


## Beginnt den Überfall am Verkäufer `ped`. Gibt true zurück, wenn er läuft.
func begin(ped: Pedestrian) -> bool:
	if active or ped == null or ped.dead:
		return false
	var s := shop_of(ped)
	last_reason = why_not(s, ped)
	if last_reason == "" and shop_from_outside(s):
		last_reason = "outside"
	if last_reason != "":
		return false
	clerk = ped
	shop = s
	t = 0.0
	alarm_sent = false
	_grace = 0.0
	loot = loot_for(String(s.get("shop_id")), String(s.get("kind")))
	active = true
	_till_open = false
	_open_t = -1.0
	_walk_t = 0.0
	# Die Kasse liegt auf Tischhöhe; der Weg führt über den Boden (Höhe der Kassenkraft)
	var cp: Variant = s.get("counter_pos")
	_counter = cp if cp is Vector3 else clerk.global_position
	_till = Vector3(_counter.x, clerk.global_position.y, _counter.z)
	clerk.threaten(_player_pos())
	# Die Kassenkraft geht an die Kasse (zu Fuß, ohne Navigationsnetz: die Kasse liegt im Innenraum)
	if Vector2(clerk.global_position.x - _till.x, clerk.global_position.z - _till.z).length() > CrimeBalance.TILL_REACH:
		clerk.walk_path(PackedVector3Array([_till]))
		_walking = true
	else:
		_walking = false
		_open_t = CrimeBalance.TILL_OPEN_TIME
	Events.send("robbery_started", {"shop": shop})
	Events.send("crime", {"kind": "robbery", "pos": _door(), "severity": 60})
	Sfx.play("alert", -8.0)
	GameState.toast.emit("Überfall: %s" % String(s.get("title")), "warn")
	return true


func _door() -> Vector3:
	var d: Variant = shop.get("door_pos") if shop != null else null
	return d as Vector3 if d is Vector3 else _player_pos()


func _player_pos() -> Vector3:
	return game.player_pos() if game != null else Vector3.ZERO


func progress() -> float:
	return clampf(t / CrimeBalance.ROBBERY_TIME, 0.0, 1.0)


## Zielt der Spieler noch auf den Verkäufer? Waffe gezogen, Verkäufer lebt und steht in Reichweite, Blick im Winkel.
func _still_aiming() -> bool:
	if not armory.drawn() or not is_instance_valid(clerk) or clerk.dead:
		return false
	var cam: Camera3D = game.player.camera
	var head := clerk.global_position + Vector3(0, 1.3, 0)
	var to := head - cam.global_position
	if to.length() > CrimeBalance.ROBBERY_RANGE:
		return false
	var ang := rad_to_deg((-cam.global_transform.basis.z).angle_to(to))
	# Seit die Kassenkraft zur Kasse geht, wandert ihr Kopf mit dem Blick: etwas mehr Spielraum
	var angle_max := CrimeBalance.ROBBERY_AIM_ANGLE + (CrimeBalance.ROBBERY_AIM_MOVING if (_walking or _open_t > 0.0 or _till_open) else 0.0)
	return ang <= angle_max


## Durch Tür oder Fenster gezielt (Auftrag 62): Ein Überfall beginnt erst drinnen.
func shop_from_outside(s: Node) -> bool:
	var sys: Variant = game.systems.get("shops") if game != null else null
	return sys != null and (sys as Object).has_method("has_house") and bool(sys.call("has_house", s)) and sys.call("current_shop") != s


func _left_shop() -> bool:
	var sys: Variant = game.systems.get("shops")
	if sys != null and sys.has_method("current_shop"):
		return sys.call("current_shop") != shop
	return false


## Jede Physik-Schritt: `aimed` ist der Passant, auf den gerade gezielt wird (oder null).
func tick(delta: float, aimed: Pedestrian) -> void:
	_pile_tick(delta)
	if not active:
		_tick_start(delta, aimed)
		return
	t += delta
	if GameState.down or _left_shop() or not is_instance_valid(clerk):
		abort()
		return
	if _still_aiming():
		_grace = 0.0
	else:
		_grace += delta
		if _grace > CrimeBalance.ROBBERY_GRACE:
			abort()
			return
	if _walking:
		# Unterwegs zur Kasse: am Ziel (oder nach zu langer Zeit direkt dort) öffnet sie die Kasse
		_walk_t += delta
		var reached := Vector2(clerk.global_position.x - _till.x, clerk.global_position.z - _till.z).length() <= CrimeBalance.TILL_REACH
		if reached or _walk_t > CrimeBalance.TILL_WALK_MAX:
			if not reached:
				clerk.global_position = Vector3(_till.x, clerk.global_position.y, _till.z)
			_walking = false
			_open_t = CrimeBalance.TILL_OPEN_TIME
	elif _open_t > 0.0:
		_open_t -= delta
		if _open_t <= 0.0:
			_open_till()
	else:
		clerk.threaten(_player_pos())
	if not alarm_sent and t >= CrimeBalance.ROBBERY_ALARM_DELAY:
		_send_alarm()
	hud_ui.set_robbery(true, progress())
	if t >= CrimeBalance.ROBBERY_TIME and _till_open:
		finish()


## Die Kasse wird geöffnet: die Beute liegt auf dem Tresen, die Kassenkraft hebt wieder die Hände.
func _open_till() -> void:
	_open_t = -1.0
	_till_open = true
	_spawn_pile(loot)
	Sfx.play("cash", -4.0)
	GameState.toast.emit("Die Kasse ist offen: Hol dir das Geld vom Tresen.", "info")
	if is_instance_valid(clerk):
		clerk.threaten(_player_pos())


func _spawn_pile(amount: float) -> void:
	_free_pile()
	var box := BoxMesh.new()
	box.size = Vector3(0.34, 0.06, 0.16)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.52, 0.34)      # Geldscheine, neutrales Grün
	var m := ItemView.create("geldstapel", box, mat)      # Auftrag 58: Bündel und lose Scheine
	var root: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	root.add_child(m)
	m.global_position = _counter + Vector3(0, 0.03, 0)
	pile = m
	pile_amount = amount
	_pile_t = 0.0


func _free_pile() -> void:
	if pile != null and is_instance_valid(pile):
		pile.queue_free()
	pile = null
	pile_amount = 0.0
	_pile_t = 0.0


## Das Geld auf dem Tresen: verfällt nach einer Weile, steckt der Spieler es ein, sobald er nah genug steht.
func _pile_tick(delta: float) -> void:
	if pile == null:
		return
	if not is_instance_valid(pile):
		pile = null
		pile_amount = 0.0
		return
	_pile_t += delta
	if _pile_t > CrimeBalance.TILL_PILE_LIFETIME:
		_free_pile()
		return
	if game == null or pile.global_position.distance_to(_player_pos()) > CrimeBalance.TILL_PICK_RANGE:
		return
	var amount := pile_amount
	GameState.add_dirty(amount)
	Sfx.play("cash")
	GameState.toast.emit("Geld eingesteckt: %s" % ShopWare.euro(amount), "gain")
	_free_pile()


func _tick_start(delta: float, aimed: Pedestrian) -> void:
	if aimed == null or not aimed.is_in_group("clerks") or not armory.drawn():
		_aim_hold = 0.0
		_aim_clerk = null
		return
	if aimed != _aim_clerk:
		_aim_clerk = aimed
		_aim_hold = 0.0
	if aimed.global_position.distance_to(game.player.global_position) > CrimeBalance.ROBBERY_RANGE:
		return
	_aim_hold += delta
	if _aim_hold >= CrimeBalance.ROBBERY_AIM_HOLD:
		_aim_hold = 0.0
		begin(aimed)


func _send_alarm() -> void:
	alarm_sent = true
	var pos := _door()
	Events.send("alarm", {"pos": pos, "shop": shop})
	if audio != null:
		audio.alarm(pos + Vector3(0, 2.2, 0))
	GameState.toast.emit("Der Verkäufer hat Alarm ausgelöst!", "warn")


## Fertig: die Beute ist Schwarzgeld.
func finish() -> void:
	if not active:
		return
	var s := shop
	var id := String(s.get("shop_id"))
	# Die Beute liegt auf dem Tresen (`pile`) und wird eingesteckt, sobald der Spieler nah genug steht.
	locks[id] = now_hours() + CrimeBalance.LOCKOUT_HOURS
	_end()
	Events.send("robbery_finished", {"shop": s, "loot": loot, "success": true})


## Abbruch: nur ein Teil der Beute (oder nichts), der Laden ist trotzdem eine Weile gesperrt.
func abort() -> void:
	if not active:
		return
	var s := shop
	var id := String(s.get("shop_id"))
	# Vor dem Öffnen der Kasse gibt es kein Geld; liegt es schon auf dem Tresen, bleibt es dort liegen.
	var on_counter := _till_open and pile != null
	locks[id] = now_hours() + CrimeBalance.LOCKOUT_ABORT_HOURS
	_end()
	Events.send("robbery_finished", {"shop": s, "loot": 0.0, "success": false})
	GameState.toast.emit("Überfall abgebrochen, das Geld liegt noch auf dem Tresen." if on_counter else "Überfall abgebrochen.", "warn")


func _end() -> void:
	active = false
	_walking = false
	_open_t = -1.0
	_till_open = false
	hud_ui.set_robbery(false)
	var c := clerk
	clerk = null
	shop = null
	if is_instance_valid(c):
		var cid := c.get_instance_id()        # über die Kennung: Wer den Laden bis dahin verlässt, räumt die Kassenkraft weg
		get_tree().create_timer(CrimeBalance.CLERK_RELEASE).timeout.connect(func() -> void:
			var q := instance_from_id(cid) as Pedestrian
			if q != null and not q.dead:
				q.release_threat())


func save() -> Dictionary:
	return {"locks": locks.duplicate()}


func load_data(d: Dictionary) -> void:
	locks.clear()
	var l: Dictionary = d.get("locks", {})
	for k in l:
		locks[String(k)] = float(l[k])

class_name ShopCustomers
extends Node
## Leben im Laden (Auftrag 55): Kunden im Raum und der Blick des Verkäufers. Wie viele (0 bis `CUSTOMERS_MAX`), steht fest aus
## Laden, Tag und Stunde fest (eigener Zufall, nie das globale `randf()`); sie sehen aus wie ihr Samen aus der Ladenkennung.
## Sie gehören dem Laden: Gruppe `shoppers`, nicht `pedestrians` (kein Weltpassant, keine Panik von `crime/panic.gd`), und stehen
## nur, solange der Spieler drin ist. Sie reagieren auf Schüsse im Raum und auf die gezogene Waffe: erst Hände hoch (ducken), dann
## rennen sie zur Tür und sind weg. Keine Kenntnis fremder Systeme: gezogene Waffe lesen wir über die Eigenschaft `armory` des
## Systems `crime` (falls es läuft), Schüsse über das Ereignis `weapon_fired`.
##
## Der Verkäufer dreht sich ab und zu weg (Regal einräumen): `clerk_sees(player)` sagt, ob er den Spieler gerade sieht
## (Sichtkegel 100°, Sichtlinie frei) – gebraucht der Ladendiebstahl.

signal customer_left(ped: Node)

var system: Node
var game: Node
var shop: Node
var room: Node3D
var info: Dictionary = {}
var customers: Array = []             # [{ped, state, t, spot}]
var _rng := RandomNumberGenerator.new()
var _clerk: Pedestrian = null
var _clerk_turn_in := 10.0
var _clerk_turned_for := 0.0
var _clerk_face_yaw := 0.0
var _weapon_seen := 0.0
var _poll := 0.0
var _populate_in := -1                    # Physik-Schritte bis zum Aufstellen der Kunden (-1: nichts offen)
var grid: ShopGrid = null                 # Wege im Raum (kommt vom ShopSystem)
var xf := Transform3D(Basis.IDENTITY, ShopBalance.ROOM_ORIGIN)      # Raum → Welt
var yaw := 0.0                        # Drehung des Raums
var in_house := false                 # Auftrag 62: der Raum liegt wirklich im Haus, hinter der Tür ist die Straße
var _body_stage := 0
var _spawn_todo: Array = []           # [Nummer, Platz]: noch aufzustellende Kunden (im Haus einer je Bild)
var fled_total := 0                   # wie viele Kunden seit dem Aufbau geflohen sind (Prüfskripte)


func setup(sys: Node, g: Node, p: Node, r: Node3D, room_info: Dictionary, clerk: Pedestrian) -> void:
	system = sys
	game = g
	shop = p
	room = r
	info = room_info
	_clerk = clerk
	xf = r.global_transform
	yaw = r.global_rotation.y
	in_house = info.has("door_x")
	_rng.seed = hash(String(p.get("shop_id")) + "|schau")
	_clerk_turn_in = _rng.randf_range(ShopBalance.CLERK_TURN_EVERY.x, ShopBalance.CLERK_TURN_EVERY.y)
	_face_clerk_to_door()
	Events.on("weapon_fired", _on_weapon_fired)
	Events.on("crime", _on_crime)
	if ShopBalance.CUSTOMERS_ENABLED:
		_populate_in = 2                    # erst nach zwei Physik-Schritten, wenn die Möbel Kollision haben (die Probe auf freie Stellen braucht sie)


func to_room(p: Vector3) -> Vector3:
	return xf.affine_inverse() * p


## Punkt auf der Türlinie, `out` Meter weiter draußen (negativ: drinnen).
func door_at(out := 0.0) -> Vector3:
	return xf * Vector3(float(info.get("door_x", 0.0)), 0.0, float(info["d"]) / 2.0 + out)


func _exit_tree() -> void:
	Events.off("weapon_fired", _on_weapon_fired)
	Events.off("crime", _on_crime)


# --- Wie viele und wo ---

## Stoßzeit-Faktor 0..1 je Stunde: Mittag und früher Abend voll, nachts leer (Kneipen und Bars abends).
static func hour_factor(kind: String, hour: float) -> float:
	var nightlife := kind in ["kneipe", "bar", "doener", "imbiss", "pizzeria", "spaeti", "getraenke"]
	var f := 0.35
	if hour >= 11.0 and hour < 14.5:
		f = 1.0
	elif hour >= 16.0 and hour < 20.0:
		f = 0.9
	elif hour >= 8.0 and hour < 11.0:
		f = 0.55
	elif hour >= 20.0 or hour < 2.0:
		f = 0.9 if nightlife else 0.25
	return f


static func customer_count(shop_id: String, kind: String, day: int, hour: float) -> int:
	var max_n := mini(int(ShopBalance.CUSTOMER_DENSITY.get(kind, ShopBalance.CUSTOMER_DENSITY_DEFAULT)), ShopBalance.CUSTOMERS_MAX)
	var r := RandomNumberGenerator.new()
	r.seed = hash("%s|%d|%d" % [shop_id, day, int(floor(hour))])
	var n := int(round(float(max_n) * hour_factor(kind, hour) * r.randf_range(0.65, 1.25)))
	return clampi(n, 0, max_n)


func _hour() -> float:
	return float(game.day_night.hour) if game != null and game.day_night != null else 12.0


## Thekenrahmen im Raum: Ursprung an der Kasse auf dem Boden, +z zu den Kunden (Auftrag 67: Theken stehen auch quer).
func _till_frame() -> Transform3D:
	var reg: Vector3 = info["counter"]
	return Transform3D(Basis(Vector3.UP, float(info.get("counter_yaw", 0.0))), Vector3(reg.x, 0.0, reg.z))


## Standplätze: erst die der Art (`spots`), dann die Schlange an der Kasse, sonst freie Stellen im Raum (gerastert).
func _spots(want: int) -> Array:
	var out: Array = []
	var kind := String(shop.get("kind"))
	var w := float(info["w"])
	var d := float(info["d"])
	var at_till := _till_frame()
	var queue_on := kind in ShopBalance.QUEUE_KINDS and want >= 1
	if queue_on:
		# Schlange seitlich vor der Kasse, auf der Seite, die vom Erscheinungspunkt weiter weg und frei ist
		var sides := [ShopBalance.QUEUE_X, -ShopBalance.QUEUE_X]
		var door := Vector3(float(info.get("door_x", 0.0)), 0.0, d / 2.0)
		sides.sort_custom(func(a: float, b: float) -> bool: return door.distance_squared_to(at_till * Vector3(a, 0, 0)) > door.distance_squared_to(at_till * Vector3(b, 0, 0)))
		for sx in sides:
			var slots: Array = []
			for i in 2:
				var qp := at_till * Vector3(float(sx), 0.0, ShopBalance.QUEUE_Z + float(i) * ShopBalance.QUEUE_STEP)
				if _spot_ok(qp, w, d) and _stands_free(qp):
					slots.append({"pos": qp, "yaw": 0.0, "act": "queue"})
			if slots.size() >= 1:
				out.append_array(slots.slice(0, mini(want, 2)))
				break
	var pool: Array = (info.get("spots", []) as Array).duplicate()
	if pool.is_empty():
		pool = _free_spots(w, d)
	# mischen (fest)
	for i in range(pool.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var t = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	for s in pool:
		if out.size() >= want:
			break
		var sp := s["pos"] as Vector3
		if not _spot_ok(sp, w, d) and String(s.get("act", "browse")) != "chair":
			continue
		var clash := false
		for o in out:
			if (o["pos"] as Vector3).distance_to(sp) < 0.9:
				clash = true
		if not clash:
			out.append(s)
	return out


## Darf hier ein Kunde stehen? Nicht am Erscheinungspunkt, nicht auf dem freien Weg vom Erscheinungspunkt zur Kasse, im Raum.
func _spot_ok(p: Vector3, w: float, d: float) -> bool:
	if info.has("layout"):
		return _spot_ok_layout(p, d)
	if absf(p.x) > w / 2.0 - 0.45 or p.z > d / 2.0 - 0.8 or p.z < -d / 2.0 + 0.45:
		return false
	var spawn := Vector2(float(info.get("door_x", 0.0)), d / 2.0 - 1.4)
	var reg: Vector3 = info["counter"]
	var goal := Vector2(reg.x, reg.z + 1.05)
	var pt := Vector2(p.x, p.z)
	if pt.distance_to(spawn) < ShopBalance.SPOT_MIN_DIST_SPAWN:
		return false
	var corner_a := Vector2(goal.x, spawn.y)
	var corner_b := Vector2(spawn.x, goal.y)
	for seg in [[spawn, corner_a], [corner_a, goal], [spawn, corner_b], [corner_b, goal]]:
		var cp := Geometry2D.get_closest_point_to_segment(pt, seg[0], seg[1])
		if pt.distance_to(cp) < ShopBalance.SPOT_PATH_CLEAR:
			return false
	return true


## Räume nach Grundriss (Auftrag 67): Der Laufweg steht im Plan (`nav`), auf ihm und gleich hinter der Tür wartet niemand.
func _spot_ok_layout(p: Vector3, d: float) -> bool:
	if Vector2(p.x - float(info.get("door_x", 0.0)), p.z - d / 2.0 + 1.0).length() < 1.2:
		return false
	var till := _till_frame().affine_inverse() * p
	return absf(till.x) > 0.55 or till.z < 0.3 or till.z > 1.35           # direkt vor der Kasse steht der Spieler


## Ist hier Platz für einen Menschen (Möbel, Wände)?
func _stands_free(p: Vector3) -> bool:
	if not info.has("layout") or not room.is_inside_tree():
		return true
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.26
	cap.height = 1.5
	q.shape = cap
	q.transform = xf * Transform3D(Basis(), p + Vector3(0, 0.95, 0))
	q.collision_mask = 1
	return room.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Freie Stellen im Raum, wenn eine Art keine Standplätze mitgibt: Raster, nichts Festes im Weg (Kapsel-Probe).
func _free_spots(w: float, d: float) -> Array:
	var list: Array = []
	var space: PhysicsDirectSpaceState3D = room.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.7
	var reg: Vector3 = info["counter"]
	var x := -w / 2.0 + 0.7
	while x <= w / 2.0 - 0.7:
		var z := -d / 2.0 + 0.9
		while z <= d / 2.0 - 1.8:
			var p := Vector3(x, 0.0, z)
			# nicht hinter oder auf der Theke, nicht auf dem Weg zur Kasse
			if absf(z - reg.z) > 0.9 and z > reg.z - 0.2 or z > reg.z + 0.2:
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = cap
				q.transform = xf * Transform3D(Basis(), p + Vector3(0, 0.1 + 0.85, 0))
				q.collision_mask = 1
				if space.intersect_shape(q, 1).is_empty() and absf(x - reg.x) > 0.8:
					list.append({"pos": p, "yaw": 0.0, "act": "browse"})
			z += 0.9
		x += 0.9
	return list


func _populate() -> void:
	var id := String(shop.get("shop_id"))
	var kind := String(shop.get("kind"))
	var n := customer_count(id, kind, GameState.day, _hour())
	if n <= 0:
		return
	var spots := _spots(n)
	for i in mini(n, spots.size()):
		_spawn_todo.append([i, spots[i]])
	while not _spawn_todo.is_empty() and not in_house:
		_spawn_next()


func _spawn_next() -> void:
	var id := String(shop.get("shop_id"))
	if in_house and _body_stage < 3:            # erst der Körper in drei Stufen, je Bild eine (wie `FigureReserve`), sonst ruckelt es
		PersonModel.prepare(PersonLook.roll(8000 + ((hash(id) + int(_spawn_todo[0][0]) * 977) & 0xFFFF), "customer"), _body_stage)
		_body_stage += 1
		return
	_body_stage = 0
	var job: Array = _spawn_todo.pop_front()
	var i := int(job[0])
	var s: Dictionary = job[1]
	var ped := Pedestrian.new()
	ped.name = "Kunde_%d" % i
	room.add_child(ped)
	ped.setup(8000 + ((hash(id) + i * 977) & 0xFFFF), {}, "customer")
	ped.remove_from_group("pedestrians")
	ped.add_to_group("shoppers")
	ped.set_meta("shop", shop)
	ped.player_ref = game.player
	var p := s["pos"] as Vector3
	ped.global_position = xf * (p + Vector3(0, 0.08, 0))
	var act := String(s.get("act", "browse"))
	var rec := {"ped": ped, "state": "browse", "t": _rng.randf_range(ShopBalance.BROWSE_MOVE_EVERY.x, ShopBalance.BROWSE_MOVE_EVERY.y), "spot": s, "act": act}
	match act:
		"queue":
			# schaut zur Kasse: Blick zur Theke
			ped.look_yaw = ped.yaw_to(xf * (info["counter"] as Vector3))
			ped.stand_still(false)
			ped.begin_act("nervous" if i % 2 == 0 else "phone")
		"chair":
			# setzt sich auf den Stuhl (eigener Sitzplatz im Raum, wie bei den Bänken der Welt)
			var cy := float(s.get("yaw", 0.0)) + yaw
			var fw := Vector3(sin(cy), 0.0, cos(cy))
			ped.look_yaw = cy
			ped.global_position = xf * p + fw * 0.5 + Vector3(0, 0.08, 0)
			ped.stand_still(false)
			ped.seat = {"pos": xf * p + fw * 0.02 + Vector3(0.0, 0.5, 0.0), "front": fw, "face": cy, "taken": true}
			ped.act_pending = "sit"
			rec["state"] = "seated"
		_:
			ped.look_yaw = float(s.get("yaw", 0.0)) + yaw
			ped.stand_still(false)
			ped.begin_act(["look", "idle", "phone"][i % 3])
	ped.act_time = 1.0e9                 # bleibt bei seiner Beschäftigung (kein Rauchen und Lehnen im Laden)
	ped.stand_yaw = ped.look_yaw
	ped.face(ped.look_yaw)
	ped.curious = true
	customers.append(rec)


# --- Verkäufer: Blick ---

func _face_clerk_to_door() -> void:
	if _clerk == null or not is_instance_valid(_clerk):
		return
	_clerk_face_yaw = _clerk.yaw_to(door_at())
	if info.has("counter_yaw"):                      # quer stehende Theke: zu den Kunden gewandt, nur halb zur Tür
		var ahead := float(info["counter_yaw"]) + yaw
		_clerk_face_yaw = ahead + clampf(wrapf(_clerk_face_yaw - ahead, -PI, PI), -0.45, 0.45)
	_clerk.look_yaw = _clerk_face_yaw
	_clerk.stand_yaw = _clerk_face_yaw
	_clerk.stand_timer = 99999.0
	_clerk.face(_clerk.look_yaw)


## Schaut der Verkäufer gerade (Kegel 100°, Reichweite, freie Sichtlinie) auf `pos`?
func clerk_sees(pos: Vector3) -> bool:
	if _clerk == null or not is_instance_valid(_clerk) or _clerk.dead or _clerk_turned_for > 0.0:
		return false
	if _clerk.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.DEAD, Pedestrian.State.THREAT]:
		return false
	var d := pos - _clerk.global_position
	d.y = 0.0
	if d.length() > ShopBalance.CLERK_VIEW_RANGE:
		return false
	var rel := absf(wrapf(atan2(d.x, d.z) - _clerk.look_yaw, -PI, PI))
	if rel > deg_to_rad(ShopBalance.CLERK_VIEW_ANGLE):
		return false
	var space := _clerk.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(_clerk.global_position + Vector3(0, 1.55, 0), pos + Vector3(0, 1.4, 0), 1)
	return space.intersect_ray(q).is_empty()


func clerk_turned() -> bool:
	return _clerk_turned_for > 0.0


# --- Takt ---

func _physics_process(delta: float) -> void:
	if _populate_in >= 0:
		# Kein `await` hier: wird der Raum vorher weggeräumt (Aufgeben, Neues Spiel), bliebe sonst eine Fortsetzung ohne Knoten übrig.
		_populate_in -= 1
		if _populate_in < 0 and is_instance_valid(room) and room.is_inside_tree():
			_populate()
	elif not _spawn_todo.is_empty():
		_spawn_next()
	if _clerk != null and is_instance_valid(_clerk) and not _clerk.dead and _clerk.state == Pedestrian.State.STAND and not system.call("clerk_busy"):
		_tick_clerk_turn(delta)
	_poll -= delta
	for rec in customers:
		_tick_customer(rec, delta)
	if _poll <= 0.0:
		_poll = 0.25
		_check_weapon(0.25)


func _tick_clerk_turn(delta: float) -> void:
	if _clerk_turned_for > 0.0:
		_clerk_turned_for -= delta
		_clerk.stand_timer = 99999.0
		_clerk.stand_yaw = _clerk_face_yaw + PI
		if _clerk_turned_for <= 0.0:
			_clerk_turned_for = 0.0
			_clerk.stand_yaw = _clerk_face_yaw
			_clerk_turn_in = _rng.randf_range(ShopBalance.CLERK_TURN_EVERY.x, ShopBalance.CLERK_TURN_EVERY.y)
	else:
		_clerk.stand_timer = 99999.0
		_clerk.stand_yaw = _clerk_face_yaw
		_clerk.watch_player = false
		_clerk_turn_in -= delta
		if _clerk_turn_in <= 0.0:
			_clerk_turned_for = _rng.randf_range(ShopBalance.CLERK_TURN_TIME.x, ShopBalance.CLERK_TURN_TIME.y)


## Der Verkäufer ist gerade mit etwas anderem beschäftigt (Überfall, Verfolgung): dann dreht er sich nicht weg.
func force_clerk_watch() -> void:
	_clerk_turned_for = 0.0
	_clerk_turn_in = 99.0


func _tick_customer(rec: Dictionary, delta: float) -> void:
	var ped: Variant = rec["ped"]
	if not is_instance_valid(ped):
		return
	if ped.dead:
		return
	match String(rec["state"]):
		"threat":
			rec["t"] = float(rec["t"]) - delta
			if float(rec["t"]) <= 0.0:
				_flee(rec)
		"fled":
			# Die Tür hat einen Körper (Ausgang): wer nahe genug heran ist, gilt als hinaus, statt bis zum Ablauf des Weges davorzustehen.
			if in_house and to_room(ped.global_position).z > float(info["d"]) / 2.0 + 0.6:
				_to_street(rec)
			elif not in_house and ped.visible and _flat(ped.global_position, door_at(-0.6)) < ShopBalance.FLEE_EXIT_DIST:
				_leave_room(ped)
			elif ped.visible:
				# Bleibt er an einer Möbelkante hängen, ist er nach kurzer Zeit weg (statt bis zum Ablauf des Weges dort zu stehen).
				var here: Vector3 = ped.global_position
				var anchor: Vector3 = rec.get("last", here)
				if here.distance_to(anchor) >= ShopBalance.FLEE_STUCK_MOVE:
					rec["last"] = here
					rec["stuck"] = 0.0
				else:
					rec["stuck"] = float(rec.get("stuck", 0.0)) + delta
					if float(rec["stuck"]) > ShopBalance.FLEE_STUCK_TIME:
						if in_house:
							# sichtbar verschwinden soll niemand: neuer Weg von der nächsten freien Stelle
							rec["stuck"] = 0.0
							_walk_out(rec, ped, ped.order_speed)
						else:
							_leave_room(ped)
		"browse", "seated":
			# Wer getroffen wurde (Schlag, Stoß), bekommt von der Figur selbst eine Flucht über das Navigationsnetz der Stadt; das gibt es im Raum
			# nicht, er liefe gegen die Wand. Stattdessen rennt er auf unserem Raster zur Tür.
			if ped.state == Pedestrian.State.FLEE:
				_flee(rec)
				return
			if ped.state in [Pedestrian.State.PAUSE, Pedestrian.State.WANDER]:
				# Ist fertig (der Friseurstuhl ist abgesessen) oder wieder auf den Beinen: geht in Ruhe hinaus, ohne Panik.
				_flee(rec, ShopBalance.LEAVE_SPEED)
				return
			if String(rec["state"]) == "seated":
				return
			if String(rec["act"]) == "browse" and not ped.dead and ped.state == Pedestrian.State.STAND:
				rec["t"] = float(rec["t"]) - delta
				if float(rec["t"]) <= 0.0:
					rec["t"] = _rng.randf_range(ShopBalance.BROWSE_MOVE_EVERY.x, ShopBalance.BROWSE_MOVE_EVERY.y)
					_wander(rec)


## Geht zu einem anderen Standplatz der Art (ohne Navigationsnetz, auf eigenem Weg).
func _wander(rec: Dictionary) -> void:
	var pool: Array = info.get("spots", [])
	if pool.size() < 2:
		return
	var ped: Variant = rec["ped"]
	var pick: Dictionary = pool[_rng.randi() % pool.size()]
	var target := xf * (pick["pos"] as Vector3)
	for o in customers:
		if o != rec and is_instance_valid(o["ped"]) and (o["ped"] as Node3D).global_position.distance_to(target) < 0.9:
			return
	if _flat(target, door_at(-1.4)) < ShopBalance.SPOT_MIN_DIST_SPAWN:
		return
	rec["spot"] = pick
	ped.walk_path(_route(ped, target), 1.1)
	if not ped.arrived.is_connected(_on_arrived.bind(rec)):
		ped.arrived.connect(_on_arrived.bind(rec), CONNECT_ONE_SHOT)


## Weg um die Möbel herum (Raster), sonst gerade.
func _route(ped: Node3D, world: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array()
	if grid != null:
		pts = grid.path(ped.get_world_3d().direct_space_state, to_room(ped.global_position), to_room(world), world.y, to_room(_player_pos()))
	if pts.is_empty():
		pts = PackedVector3Array([world])
	return pts


func _on_arrived(rec: Dictionary) -> void:
	var ped: Variant = rec["ped"]
	if not is_instance_valid(ped) or String(rec["state"]) != "browse":
		return
	var s: Dictionary = rec["spot"]
	ped.look_yaw = float(s["yaw"]) + yaw if s.has("yaw") else ped.look_yaw
	ped.stand_yaw = ped.look_yaw
	ped.begin_act("look")
	ped.act_time = 1.0e9


# --- Reaktion auf Gewalt ---

## Auch ohne Knall (Messer, Schläger, Faust): Wer im Laden sieht, wie jemand verletzt wird, will hinaus (Auftrag 67).
func _on_crime(d: Dictionary) -> void:
	if room == null or not is_instance_valid(room) or not String(d.get("kind", "")) in ["kill", "assault"]:
		return
	var pos: Vector3 = d.get("pos", Vector3.INF)
	if not pos.is_finite() or pos.distance_to(xf.origin) > 12.0 or system.call("current_shop") != shop:
		return
	for rec in customers:
		if String(rec["state"]) in ["browse", "seated"]:
			_scare(rec, pos, 0.3)


func _on_weapon_fired(d: Dictionary) -> void:
	if room == null or not is_instance_valid(room):
		return
	var pos: Vector3 = d.get("pos", Vector3.ZERO)
	if pos.distance_to(xf.origin) > (ShopBalance.HOUSE_SHOT_RANGE if in_house else 30.0):
		return
	for rec in customers:
		if String(rec["state"]) in ["browse", "seated"]:
			_scare(rec, pos, 0.15)


func _player_pos() -> Vector3:
	return game.player.global_position


func _armory() -> Object:
	var crime: Variant = game.systems.get("crime")
	if crime == null:
		return null
	var a: Variant = crime.get("armory")
	return a as Object if a is Object else null


func _weapon_drawn() -> bool:
	var a := _armory()
	return a != null and a.has_method("drawn") and bool(a.call("drawn"))


func _check_weapon(step: float) -> void:
	if not _weapon_drawn() or system.call("current_shop") != shop:
		_weapon_seen = 0.0
		return
	_weapon_seen += step
	var cam: Camera3D = game.player.camera
	var fwd := -cam.global_transform.basis.z
	for rec in customers:
		if String(rec["state"]) not in ["browse", "seated"]:
			continue
		var ped: Variant = rec["ped"]
		if not is_instance_valid(ped):
			continue
		var to: Vector3 = (ped as Node3D).global_position + Vector3(0, 1.4, 0) - cam.global_position
		var in_view: bool = to.length() < ShopBalance.WEAPON_VIEW_RANGE and rad_to_deg(fwd.angle_to(to)) < ShopBalance.WEAPON_VIEW_ANGLE
		if in_view or _weapon_seen >= ShopBalance.WEAPON_ALL_AFTER:
			_scare(rec, _player_pos(), ShopBalance.THREAT_DELAY if not in_view else 0.4)


## Hände hoch (oder ducken), dann zur Tür. `delay` bis zur Reaktion.
func _scare(rec: Dictionary, from: Vector3, delay: float) -> void:
	var ped: Variant = rec["ped"]
	if not is_instance_valid(ped) or ped.dead:
		return
	rec["state"] = "threat"
	rec["t"] = delay + _rng.randf_range(ShopBalance.THREAT_TIME.x, ShopBalance.THREAT_TIME.y)
	var snd := delay
	var pid: int = (ped as Object).get_instance_id()
	get_tree().create_timer(maxf(snd, 0.01)).timeout.connect(func() -> void:
		var q := instance_from_id(pid) as Pedestrian
		if q != null and not q.dead and String(rec["state"]) == "threat":
			q.threaten(from)
			q.threat_left = INF)           # Weglaufen macht `_flee` selbst (im Raum gibt es kein Navigationsnetz)
	Events.send("shop_panic", {"shop": shop, "ped": ped})


## Der Kunde geht zur Tür und ist weg. `speed` = Tempo (Standard Flucht; `LEAVE_SPEED` = ruhig hinausgehen, zählt nicht als Flucht).
func _flee(rec: Dictionary, speed := ShopBalance.FLEE_SPEED) -> void:
	var ped: Variant = rec["ped"]
	if not is_instance_valid(ped) or ped.dead:
		rec["state"] = "fled"
		return
	var from_chair := String(rec["state"]) == "seated"
	rec["state"] = "fled"
	rec["last"] = ped.global_position
	rec["stuck"] = 0.0
	if speed >= ShopBalance.FLEE_SPEED:
		fled_total += 1
	if from_chair and grid != null:
		# Der Stuhl steht oft dicht an Wand und Spiegel: wer aufsteht, würde dort feststecken. Er geht von der nächsten freien Stelle los.
		_to_free(ped)
	ped.release_threat()
	_walk_out(rec, ped, speed)
	if in_house:
		return                               # draußen übernimmt `_to_street`
	ped.arrived.connect(func() -> void:
		if is_instance_valid(ped):
			_leave_room(ped), CONNECT_ONE_SHOT)


func _to_free(ped: Node3D) -> void:
	var free := xf * grid.free_near(ped.get_world_3d().direct_space_state, to_room(ped.global_position))
	ped.global_position = Vector3(free.x, xf.origin.y + 0.08, free.z)


## Auf unserem Raster zur Tür und gerade hinaus.
func _walk_out(_rec: Dictionary, ped: Pedestrian, speed: float) -> void:
	var up := Vector3(0, 0.08, 0)
	var route := _route(ped, door_at(-0.6) + up)
	route.append(door_at(ShopBalance.HOUSE_OUT if in_house else 1.2) + up)
	ped.walk_path(route, speed)


## Draußen gehört der Kunde zur Straße: Er geht seiner Wege und verschwindet erst, wenn ihn niemand sieht.
func _to_street(rec: Dictionary) -> void:
	var ped: Pedestrian = rec["ped"]
	customers.erase.call_deferred(rec)
	customer_left.emit(ped)
	system.call("adopt_stroller", ped)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Der Kunde ist zur Tür hinaus: unsichtbar, ohne Körper, kein Takt mehr (einmal melden).
func _leave_room(ped: Node) -> void:
	if not is_instance_valid(ped) or not (ped as Node3D).visible:
		return
	(ped as Node3D).visible = false
	ped.set("collision_layer", 0)
	ped.set("collision_mask", 0)
	ped.set_physics_process(false)
	customer_left.emit(ped)


func active_count() -> int:
	var n := 0
	for rec in customers:
		if is_instance_valid(rec["ped"]) and String(rec["state"]) != "fled":
			n += 1
	return n

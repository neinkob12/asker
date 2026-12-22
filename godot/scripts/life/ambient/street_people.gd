extends Node
## Menschen am Platz (Auftrag 55, Strang `life`): zusätzliche Figuren, die etwas tun, statt nur zu laufen.
##   - Gäste an den Café-Tischen draußen (Tische und Stühle aus data/placement.json; sie sitzen, reden, gehen irgendwann)
##   - Gesprächsgruppen (2 bis 4 im Kreis, Gesten, Sprechen), Raucher vor Kneipen und Bars am Abend,
##     Straßenmusiker abends (Gitarre aus Karplus-Strong als Schleife im Raum, Hut mit Münzen, E gibt ihm etwas),
##     Betrunkene nachts (torkeln langsam, rufen), Lieferanten morgens (tragen Kisten zu Ladentüren).
## Es sind echte `Pedestrian`-Figuren in der Gruppe `pedestrians` (sie sind ansprechbar, schlagbar, Hindernis für Autos). Wer
## umgehauen, erschossen oder von etwas anderem übernommen wird (Zustand nicht mehr gehen oder warten), gehört danach dem Spiel:
## das System lässt ihn los. Höchstzahl `PEOPLE_BUDGET`; je Art ein eigenes Maximum. Alles aus eigenen Generatoren mit Samen.
## Nutzt nur öffentliche Felder und Methoden der Figuren (`go_to`, `begin_act`, `act_time`, `stand_yaw`, `seat`, `act_pending`,
## `play_action`, `idle_var_target`, `layers.set_arm`).

const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
const B := preload("res://scripts/life/ambient/life_balance.gd")
const GROUP := "life_people"

class Extra:
	var ped: Pedestrian
	var kind := ""
	var slot := Vector3.ZERO          # Platz (Gruppe, Raucher, Lieferant, Musiker)
	var yaw := 0.0
	var born := 0.0
	var stay := 60.0
	var leaving := false
	var group_id := -1
	var seat := {}
	var stand_at := Vector3.ZERO
	var act_name := "idle"
	var props: Array = []             # Knoten, die mit der Figur verschwinden (Kisten, Gitarre …)
	var gesture_in := 6.0
	var wander_to := Vector3.ZERO
	var sent_far := false
	var arrived := false

var game: Node
var system: Node
var entries: Array = []
var shops: Array = []                 # {kind, name, door: Vector3 (Welt), face: Vector3 (nach außen), spot: Vector3 (auf dem Netz)}
var cafe_sets: Array = []             # [{table: Vector3, seats: [{pos, front, face, taken}]}]
var stats := {"spawned": 0, "released": 0, "removed": 0, "groups": 0, "tips": 0}
var busker: Extra = null
var orphans: Array = []               # [{ped, born}] ehemalige Figuren dieses Teils, die das Spiel übernommen hat (werden später entfernt)
var busker_player: AudioStreamPlayer3D
var busker_tip: Node3D
var coins := 0
var _rng := RandomNumberGenerator.new()
var _map := RID()
var _timer := 1.0
var _time := 0.0
var _hold_timer := 0.0
var _counter := 0
var _group_counter := 0
var _hour := 12.0
var _rain := 0.0
var _busker_spot := Vector3.ZERO
var _sway_t := 0.0
var _show_pending := false
var _scared_until := 0.0                  # so lange kommt niemand Neues dazu (jemand ist geflohen oder verletzt)


func setup(sys: Node) -> void:
	system = sys
	game = sys.game
	name = "Leute"
	_rng.seed = 5517
	if game.get("peds") != null and game.peds != null and game.peds.region != null:
		_map = game.peds.region.get_world_3d().navigation_map
	_load_shops()
	_load_cafes()
	var origin: Vector3 = game.spawn_point if game.get("spawn_point") != null else Vector3.ZERO
	_busker_spot = _snap(origin + Vector3(-9.0, 0.0, 9.0))
	var args: Dictionary = game.get("args") if game.get("args") != null else {}
	_show_pending = String(args.get("leute", "1")) == "zeigen"       # Bilder: Musiker und Gruppe gleich am Start
	FigureReserve.register(game, "leben", self, B.PEOPLE_RESERVE, 7000)   # beim Laden bauen, nicht erst beim ersten Auftritt


func _exit_tree() -> void:
	clear_all()


# ------------------------------------------------------------------------------------------------ Orte

func _snap(p: Vector3) -> Vector3:
	return NavPoints.closest(_map, p) if _map.is_valid() else p


func _load_shops() -> void:
	shops.clear()
	var f := FileAccess.open("res://data/shops.json", FileAccess.READ)
	if f == null or not _map.is_valid():
		return
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return
	for s in data.get("shops", []):
		var door: Array = s["door"]
		var face: Array = s.get("facing", [0, 0])
		var door_w := Vector3(float(door[0]), 0.0, -float(door[1]))
		var face_w := Vector3(float(face[0]), 0.0, -float(face[1]))
		var spot := _snap(door_w + face_w * 1.3)
		if Vector2(spot.x - door_w.x - face_w.x * 1.3, spot.z - door_w.z - face_w.z * 1.3).length() > 1.8:
			continue                                          # Tür liegt nicht am begehbaren Netz
		shops.append({"kind": String(s["kind"]), "name": String(s["name"]), "door": door_w, "face": face_w, "spot": spot})


## Café-Tische aus der Welt: je Tisch die Stühle in 1,3 m Umkreis, Blick zum Tisch (Sitzfläche 0,45 m über dem Boden).
func _load_cafes() -> void:
	cafe_sets.clear()
	var placement: Dictionary = game.world.placement if game.get("world") != null and game.world != null else {}
	var tables := []
	var chairs := []
	for p in placement.get("props", []):
		var pos := Vector3(float(p["x"]), 0.0, -float(p["y"]))
		if p["model"] == "table":
			tables.append(pos)
		elif p["model"] == "chair":
			chairs.append(pos)
	for t: Vector3 in tables:
		var seats := []
		for c: Vector3 in chairs:
			if Vector2(c.x - t.x, c.z - t.z).length() < 1.3:
				var base := _snap(c)
				var front := Vector3(t.x - c.x, 0.0, t.z - c.z).normalized()
				var pos := Vector3(c.x, base.y + Seats.SEAT_TOP, c.z)
				seats.append({"pos": pos, "front": front, "face": atan2(front.x, front.z), "taken": false})
		if not seats.is_empty():
			cafe_sets.append({"table": t, "seats": seats})
	# Auftrag 56: Die Tische vor den Lokalen kommen aus den Ladenfronten (Knoten der Gruppe `shop_fronts`, Feld `tables`).
	var fronts := get_tree().get_first_node_in_group("shop_fronts")
	if fronts != null:
		(fronts.get("guests") as Array).clear()
	for t: Array in (fronts.get("tables") if fronts != null else []):
		var table := Vector3(float(t[0]), 0.0, float(t[1]))
		var pair := []
		for q: Array in t[2]:
			var c := Vector3(float(q[0]), 0.0, float(q[1]))
			var ahead := (table - c).normalized()
			pair.append({"pos": Vector3(c.x, _snap(c).y + Seats.SEAT_TOP, c.z), "front": ahead, "face": atan2(ahead.x, ahead.z), "taken": false})
		cafe_sets.append({"table": table, "seats": pair})
		(fronts.get("guests") as Array).append(pair)        # Auftrag 56: Wo jemand sitzt, lässt sich der Stuhl nicht wegtragen


# ------------------------------------------------------------------------------------------------ Planung

func _count(kind: String) -> int:
	var n := 0
	for e: Extra in entries:
		if e.kind == kind and not e.leaving:
			n += 1
	return n


func _player_pos() -> Vector3:
	return game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO


func _in_hours(h: float, win: Array) -> bool:
	var a: float = win[0]
	var b2: float = win[1]
	if b2 > 24.0:
		return h >= a or h < b2 - 24.0
	return h >= a and h < b2


func _dist(a: Vector3, b2: Vector3) -> float:
	return Vector2(a.x - b2.x, a.z - b2.z).length()


func _process(delta: float) -> void:
	if game == null or not game.game_ready or not _map.is_valid():
		return
	delta = minf(delta, 0.2)
	if _show_pending:
		_show_pending = false
		spawn_now("busker", _busker_spot)
		spawn_now("group", _busker_spot + Vector3(4.5, 0.0, -3.0))
	_time += delta
	_sway_t += delta
	_timer -= delta
	_hold_timer -= delta
	_animate_drunks()
	if _hold_timer <= 0.0:
		_hold_timer = 0.5
		_maintain()
	if _timer <= 0.0:
		_timer = B.PEOPLE_TICK
		_hour = GameState.hour
		_rain = system.rain_amount() if system.has_method("rain_amount") else 0.0
		_plan()


func _plan() -> void:
	var pp := _player_pos()
	var rainy := _rain > 0.3
	# Rechtzeitig verabschieden: Regen, falsche Tageszeit oder Aufenthalt zu Ende
	for e: Extra in entries:
		if e.leaving:
			continue
		if not is_instance_valid(e.ped):
			continue                       # `_maintain` räumt den Eintrag gleich ab
		var over := _time - e.born > e.stay
		var wrong_time := false
		match e.kind:
			"cafe":
				wrong_time = not _in_hours(_hour, B.CAFE_HOURS)
			"group":
				wrong_time = not _in_hours(_hour, B.GROUP_HOURS)
			"smoker":
				wrong_time = not _in_hours(_hour, B.SMOKER_HOURS)
			"waiter":
				wrong_time = not _in_hours(_hour, B.WAITER_HOURS)
			"busker":
				wrong_time = not _in_hours(_hour, B.BUSKER_HOURS) or not _busker_tonight()
			"drunk":
				wrong_time = not _in_hours(_hour, B.DRUNK_HOURS)
			"delivery":
				wrong_time = not _in_hours(_hour, B.DELIVERY_HOURS)
		if over or wrong_time or (rainy and e.kind != "delivery") or _dist(e.ped.global_position, pp) > B.PEOPLE_RANGE * 1.6:
			_send_away(e)
	_cull(pp)
	# Auftrag 56: Wer flieht, wird ein gewöhnlicher Passant und machte seinen Platz frei; bei einer Schießerei kam deshalb alle zwei Sekunden
	# jemand Neues dazu (40 Figuren in 50 s), der sofort auch floh. Darum Pause nach einem Schreck, und Geflohene zählen mit.
	if entries.size() + orphans.size() >= B.PEOPLE_BUDGET or rainy or _time < _scared_until:
		return
	# Neues: höchstens eine Sache je Durchgang, damit nicht alles auf einmal erscheint
	if _try_cafe(pp) or _try_group(pp) or _try_smoker(pp) or _try_waiter(pp) or _try_busker(pp) or _try_drunk(pp) or _try_delivery(pp):
		return


func _busker_tonight() -> bool:
	return (absi(GameState.day * 104729 + 7) % 100) < int(B.BUSKER_NIGHTLY_CHANCE * 100.0)


# ------------------------------------------------------------------------------------------------ Figuren

func _make_ped(pos: Vector3) -> Pedestrian:
	_counter += 1
	# Auftrag 56: fertig gebaut aus dem Vorrat (eine Gruppe von drei kostete sonst drei Bauten in einem Bild)
	var ped := FigureReserve.civilian(game, "leben", self, 7000 + _counter * 17, pos)
	ped.name = "Leben%d" % _counter
	ped.add_to_group(GROUP)
	stats["spawned"] += 1
	return ped


func _register(ped: Pedestrian, kind: String, slot: Vector3, stay: float) -> Extra:
	var e := Extra.new()
	e.ped = ped
	e.kind = kind
	e.slot = slot
	e.born = _time
	e.stay = stay
	e.gesture_in = _rng.randf_range(B.GROUP_LAUGH_EVERY[0], B.GROUP_LAUGH_EVERY[1])
	entries.append(e)
	return e


func _fix_facing(ped: Pedestrian, yaw: float) -> void:
	ped.look_yaw = yaw
	ped.stand_yaw = yaw
	ped.model.rotation.y = yaw


## Die Figur tut `act`, bis das System sie wegschickt (nicht `stand_still`: das würfelt einen eigenen Zeitvertreib mit Bank und Wand).
func _hold_act(e: Extra, act: String) -> void:
	var ped := e.ped
	ped.begin_act(act)
	ped.act_time = 1.0e9
	e.act_name = act


## Zurück zum Platz; angekommen, macht sie sofort wieder ihr Ding (sonst würfelt die Figur einen Zeitvertreib).
func _return_to(e: Extra, pos: Vector3, speed := 1.2) -> void:
	e.ped.go_to(pos, speed)
	e.ped.act_pending = e.act_name


## Mindestabstand zum Spieler beim Erscheinen: nicht vor der Nase, aber noch in Hörweite und nahe genug, damit man es sieht.
func _spawn_ok(p: Vector3, pp: Vector3) -> bool:
	var d := _dist(p, pp)
	if d <= 16.0 or d >= B.PEOPLE_RANGE:
		return false
	# nicht vor den Augen des Spielers auftauchen: in der Nähe nur außerhalb des Bildes
	var cam := get_viewport().get_camera_3d()
	if cam != null and d < B.PEOPLE_POP_SAFE and cam.is_position_in_frustum(p + Vector3(0, 1, 0)):
		return false
	return true


func _try_cafe(pp: Vector3) -> bool:
	if _count("cafe") >= B.CAFE_GUESTS_MAX or not _in_hours(_hour, B.CAFE_HOURS):
		return false
	for cset in cafe_sets:
		var table: Vector3 = cset["table"]
		if not _spawn_ok(table, pp):
			continue
		for s in cset["seats"]:
			if s["taken"]:
				continue
			if _rng.randf() < 0.45:
				continue                                      # nicht jeder Stuhl ist besetzt
			var front: Vector3 = s["front"]
			var stand_at := _snap((s["pos"] as Vector3) + front * Balance.ACT_SEAT_APPROACH)
			stand_at.y = (s["pos"] as Vector3).y - Seats.SEAT_TOP
			var ped := _make_ped(stand_at)
			var e := _register(ped, "cafe", stand_at, _rng.randf_range(B.CAFE_STAY[0], B.CAFE_STAY[1]))
			e.seat = s
			e.stand_at = stand_at
			s["taken"] = true
			_sit(e)
			return true
	return false


func _sit(e: Extra) -> void:
	var ped := e.ped
	ped.go_to(e.stand_at, Pedestrian.WALK_SPEED)
	ped.seat = e.seat
	ped.act_pending = "sit"


func _try_group(pp: Vector3) -> bool:
	if _count("group") >= B.GROUPS_MAX * 4 or not _in_hours(_hour, B.GROUP_HOURS):
		return false
	var groups := {}
	for e: Extra in entries:
		if e.kind == "group":
			groups[e.group_id] = true
	if groups.size() >= B.GROUPS_MAX:
		return false
	var size := _rng.randi_range(B.GROUP_SIZE[0], B.GROUP_SIZE[1])
	if entries.size() + size > B.PEOPLE_BUDGET:
		return false
	var center := Vector3.ZERO
	var found := false
	for i in 12:
		var p := NavPoints.random_point_near(_map, pp, 24.0, 150.0)
		if _spawn_ok(p, pp) and _dist(p, pp) > 24.0 and _free_of_extras(p, 6.0):
			center = p
			found = true
			break
	if not found:
		return false
	_group_counter += 1
	var base_a := _rng.randf() * TAU
	var stay := _rng.randf_range(B.GROUP_STAY[0], B.GROUP_STAY[1])
	for k in size:
		var a := base_a + float(k) * TAU / float(size)
		var slot := _snap(center + Vector3(cos(a), 0.0, sin(a)) * B.GROUP_RADIUS)
		var ped := _make_ped(slot)
		var e := _register(ped, "group", slot, stay)
		e.group_id = _group_counter
		e.yaw = ped.yaw_to(center)
		_fix_facing(ped, e.yaw)
		e.wander_to = center
		_hold_act(e, "idle")
	stats["groups"] += 1
	return true


func _free_of_extras(p: Vector3, radius: float) -> bool:
	for e: Extra in entries:
		if not is_instance_valid(e.ped):
			continue                          # das Spiel hat die Figur schon entfernt (`_maintain` räumt den Eintrag gleich ab)
		if _dist(e.ped.global_position, p) < radius:
			return false
	return true


func _try_smoker(pp: Vector3) -> bool:
	if _count("smoker") >= B.SMOKERS_MAX or not _in_hours(_hour, B.SMOKER_HOURS):
		return false
	for s in shops:
		if String(s["kind"]) not in B.SMOKER_KINDS or not _spawn_ok(s["door"], pp):
			continue
		if not _free_of_extras(s["spot"], 3.0) or _rng.randf() < 0.6:
			continue
		var ped := _make_ped(s["spot"])
		var e := _register(ped, "smoker", s["spot"], _rng.randf_range(B.SMOKER_STAY[0], B.SMOKER_STAY[1]))
		e.yaw = atan2(-(s["face"] as Vector3).x, -(s["face"] as Vector3).z) + PI
		_fix_facing(ped, e.yaw)
		_hold_act(e, "smoke")
		return true
	return false


## Wartende: stehen an einem Ladeneingang und sehen aufs Handy oder telefonieren (warten auf jemanden).
func _try_waiter(pp: Vector3) -> bool:
	if _count("waiter") >= B.WAITERS_MAX or not _in_hours(_hour, B.WAITER_HOURS):
		return false
	for s in shops:
		if not _spawn_ok(s["door"], pp):
			continue
		if not _free_of_extras(s["spot"], 3.0) or _rng.randf() < 0.85:
			continue
		var ped := _make_ped(s["spot"])
		var e := _register(ped, "waiter", s["spot"], _rng.randf_range(B.WAITER_STAY[0], B.WAITER_STAY[1]))
		e.yaw = atan2(-(s["face"] as Vector3).x, -(s["face"] as Vector3).z) + PI + _rng.randf_range(-0.9, 0.9)
		_fix_facing(ped, e.yaw)
		_hold_act(e, B.WAITER_ACTS[_rng.randi() % B.WAITER_ACTS.size()])
		return true
	return false


func _try_busker(pp: Vector3) -> bool:
	if busker != null or not _in_hours(_hour, B.BUSKER_HOURS) or not _busker_tonight():
		return false
	if not _spawn_ok(_busker_spot, pp):
		return false
	var ped := _make_ped(_busker_spot)
	var e := _register(ped, "busker", _busker_spot, (B.BUSKER_HOURS[1] - _hour) * 80.0 + 10.0)
	busker = e
	e.yaw = ped.yaw_to(_busker_spot + Vector3(0, 0, 5.0))
	var toward := _snap(_busker_spot + Vector3(2.0, 0.0, 2.0))
	e.yaw = ped.yaw_to(toward)
	_fix_facing(ped, e.yaw)
	_hold_act(e, "idle")
	ped.layers.set_arm("main", "fidget_main")
	ped.layers.set_arm("off", "cross_off")
	_attach_guitar(e)
	_attach_hat(e)
	_start_music(e)
	return true


func _attach_guitar(e: Extra) -> void:
	var g := Node3D.new()
	g.name = "Gitarre"
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.32, 0.14)
	wood.roughness = 0.6
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.07, 0.06)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.36, 0.42, 0.09)
	body.mesh = bm
	body.material_override = wood
	g.add_child(body)
	var hole := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.06
	hm.bottom_radius = 0.06
	hm.height = 0.01
	hm.radial_segments = 10
	hole.mesh = hm
	hole.material_override = dark
	hole.rotation.x = PI * 0.5
	hole.position = Vector3(0, 0.0, 0.05)
	g.add_child(hole)
	var neck := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(0.06, 0.62, 0.05)
	neck.mesh = nm
	neck.material_override = dark
	neck.position = Vector3(0, 0.5, 0.0)
	g.add_child(neck)
	for m in g.get_children():
		(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Quer vor dem Bauch, der Hals nach links oben (aus Sicht der Figur)
	g.position = Vector3(0.0, 1.0, 0.24)
	g.rotation = Vector3(0.0, 0.0, deg_to_rad(62.0))
	e.ped.model.add_child(g)
	e.props.append(g)


func _attach_hat(e: Extra) -> void:
	var hat := Node3D.new()
	hat.name = "Hut"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.11, 0.1)
	var rim := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.2
	cm.bottom_radius = 0.17
	cm.height = 0.09
	cm.radial_segments = 12
	rim.mesh = cm
	rim.material_override = mat
	rim.position = Vector3(0, 0.045, 0)
	hat.add_child(rim)
	var coin_mat := StandardMaterial3D.new()
	coin_mat.albedo_color = Color(0.85, 0.68, 0.2)
	coin_mat.metallic = 0.7
	coin_mat.roughness = 0.35
	var coins_node := Node3D.new()
	coins_node.name = "Muenzen"
	hat.add_child(coins_node)
	for i in 3:
		_add_coin(coins_node, coin_mat, i)
	var forward := Vector3(sin(e.yaw), 0.0, cos(e.yaw))           # Figuren schauen in Richtung (sin yaw, cos yaw), siehe Pedestrian.yaw_to
	var spot := e.ped.global_position + forward * 1.1
	hat.top_level = true
	add_child(hat)
	hat.global_position = Vector3(spot.x, e.ped.global_position.y + 0.02, spot.z)
	# Ansprechbar (E): etwas in den Hut werfen
	var body := StaticBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.5
	sh.height = 0.8
	cs.shape = sh
	cs.position = Vector3(0, 0.4, 0)
	body.add_child(cs)
	hat.add_child(body)
	var tip := TipBox.new()
	tip.owner_part = self
	body.set_meta("interactable", tip)
	busker_tip = hat
	e.props.append(hat)


func _add_coin(parent: Node3D, mat: Material, i: int) -> void:
	var c := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.016
	cm.bottom_radius = 0.016
	cm.height = 0.004
	cm.radial_segments = 8
	c.mesh = cm
	c.material_override = mat
	var a := float(i) * 2.399
	c.position = Vector3(cos(a) * 0.09 * (0.3 + 0.1 * float(i % 5)), 0.065 + 0.002 * float(i), sin(a) * 0.09 * (0.3 + 0.1 * float(i % 5)))
	c.rotation = Vector3(0.0, a, 0.0)
	c.name = "Muenze%d" % i
	parent.add_child(c)
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _start_music(e: Extra) -> void:
	var s: AudioStream = system.sound.loop_stream("busker") if system.sound != null else null
	if s == null:
		return
	busker_player = AudioStreamPlayer3D.new()
	busker_player.stream = s
	busker_player.bus = "Effects" if AudioServer.get_bus_index("Effects") != -1 else "Master"
	busker_player.volume_db = B.BUSKER_VOLUME_DB
	busker_player.max_distance = B.BUSKER_HEARING
	busker_player.unit_size = 4.0
	busker_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	busker_player.top_level = true
	add_child(busker_player)
	busker_player.global_position = e.ped.global_position + Vector3(0, 1.1, 0)
	if system.sound.enabled:
		busker_player.play()


class TipBox extends RefCounted:
	var owner_part: Node

	func interact_hint(_player: Node) -> String:
		return "E  Dem Musiker etwas in den Hut werfen"

	func interact(_player: Node) -> void:
		if owner_part != null and is_instance_valid(owner_part):
			owner_part.call("give_tip")


## E am Hut: ein Euro aus dem sauberen Geld (sonst Schwarzgeld) in den Hut, der Musiker bedankt sich.
func give_tip() -> bool:
	if busker == null or not is_instance_valid(busker.ped):
		return false
	var amount := snappedf(_rng.randf_range(B.BUSKER_TIP[0], B.BUSKER_TIP[1]), 0.5)
	if GameState.clean >= amount:
		GameState.clean -= amount
		GameState.changed.emit()
	elif GameState.dirty >= amount:
		GameState.spend_dirty(amount)
	else:
		return false
	coins = mini(coins + 1, B.BUSKER_COIN_MAX)
	var coins_node: Node = busker_tip.get_node_or_null("Muenzen") if busker_tip != null else null
	if coins_node != null and coins_node.get_child_count() < B.BUSKER_COIN_MAX:
		_add_coin(coins_node, (coins_node.get_child(0) as MeshInstance3D).material_override, coins_node.get_child_count() + 3)
	busker.ped.play_action(&"Interact")
	stats["tips"] += 1
	if game.get("hud") != null and game.hud != null:
		game.hud.toast("Danke, Chef!", "info")
	return true


func _try_drunk(pp: Vector3) -> bool:
	if _count("drunk") >= B.DRUNK_MAX or not _in_hours(_hour, B.DRUNK_HOURS):
		return false
	for s in shops:
		if String(s["kind"]) not in B.SMOKER_KINDS or not _spawn_ok(s["door"], pp):
			continue
		if not _free_of_extras(s["spot"], 3.0) or _rng.randf() < 0.5:
			continue
		var ped := _make_ped(s["spot"])
		var e := _register(ped, "drunk", s["spot"], _rng.randf_range(120.0, 300.0))
		e.wander_to = s["spot"]
		_drunk_walk(e)
		return true
	return false


func _drunk_walk(e: Extra) -> void:
	var to := _snap(e.slot + Vector3(_rng.randf_range(-22.0, 22.0), 0.0, _rng.randf_range(-22.0, 22.0)))
	e.wander_to = to
	e.ped.go_to(to, B.DRUNK_SPEED)


## Torkeln: das Modell kippt und wandert seitlich hin und her (nur Darstellung, die Figur geht geradeaus weiter).
func _animate_drunks() -> void:
	for e: Extra in entries:
		if e.kind != "drunk" or e.leaving or not is_instance_valid(e.ped) or e.ped.model == null:
			continue
		var ph := _sway_t * TAU / B.DRUNK_SWAY_PERIOD + float(e.group_id + int(e.born))
		var moving := e.ped.speed_now > 0.2
		var amp := 1.0 if moving else 0.5
		e.ped.model.rotation.z = sin(ph) * 0.1 * amp
		var yaw: float = e.ped.model.rotation.y
		var side := Vector3(cos(yaw), 0.0, -sin(yaw))
		e.ped.model.position = Vector3(side.x, 0.0, side.z) * sin(ph * 0.5) * B.DRUNK_SWAY * 0.3 * amp


func _try_delivery(pp: Vector3) -> bool:
	if _count("delivery") >= B.DELIVERY_MAX or not _in_hours(_hour, B.DELIVERY_HOURS):
		return false
	for s in shops:
		if String(s["kind"]) not in ["laden", "restaurant", "cafe", "supermarkt", "kiosk", "baeckerei", "feinkost", "getraenke", "bar", "kneipe"]:
			continue
		if not _spawn_ok(s["door"], pp) or not _free_of_extras(s["spot"], 4.0) or _rng.randf() < 0.7:
			continue
		var start := _snap((s["door"] as Vector3) + (s["face"] as Vector3) * 14.0)
		if _dist(start, s["spot"]) < 5.0 or _dist(start, pp) < 14.0:
			continue
		var ped := _make_ped(start)
		var e := _register(ped, "delivery", s["spot"], _rng.randf_range(B.DELIVERY_STAY[0], B.DELIVERY_STAY[1]) + 25.0)
		e.yaw = atan2(-(s["face"] as Vector3).x, -(s["face"] as Vector3).z)
		_attach_crates(e)
		ped.go_to(s["spot"], Pedestrian.WALK_SPEED * 1.1)
		return true
	return false


func _attach_crates(e: Extra) -> void:
	var stack := Node3D.new()
	stack.name = "Kisten"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.38, 0.22)
	mat.roughness = 0.9
	var color2 := StandardMaterial3D.new()
	color2.albedo_color = Color(0.25, 0.4, 0.25)
	for i in 2:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, 0.26, 0.32)
		m.mesh = bm
		m.material_override = mat if i == 0 else color2
		m.position = Vector3(0, 0.13 + 0.26 * float(i), 0)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack.add_child(m)
	stack.position = Vector3(0.0, 0.85, 0.32)
	e.ped.model.add_child(stack)
	e.props.append(stack)


# ------------------------------------------------------------------------------------------------ Pflege

## Alle 0,5 s: jeden an seinem Platz halten, Gesten, Aufräumen.
func _maintain() -> void:
	var pp := _player_pos()
	for e: Extra in entries.duplicate():
		if not is_instance_valid(e.ped) or e.ped.is_queued_for_deletion():
			_drop(e, false)                # das Spiel hat die Figur entfernt (z. B. eine Leiche nach einer Weile)
			continue
		var ped := e.ped
		if _taken_over(ped):
			_drop(e, true)             # umgehauen, erschossen, auf der Flucht: gehört dem Spiel
			continue
		if e.leaving:
			continue
		match e.kind:
			"group":
				_hold_group(e)
			"smoker", "waiter":
				_hold_spot(e)
			"cafe":
				_hold_cafe(e)
			"busker":
				_hold_busker(e)
			"drunk":
				_hold_drunk(e)
			"delivery":
				_hold_delivery(e)
		# Gesten und Sprechen
		e.gesture_in -= 0.5
		if e.gesture_in <= 0.0:
			e.gesture_in = _rng.randf_range(B.GROUP_LAUGH_EVERY[0], B.GROUP_LAUGH_EVERY[1])
			if (e.kind == "group" and int(ped.state) == Pedestrian.State.STAND) or e.kind == "drunk":
				ped.play_action(&"Interact")
			if e.kind in ["group", "cafe", "drunk"]:
				ped.idle_var_target = 1.0
				ped.idle_var_timer = _rng.randf_range(4.0, 8.0)
	# Musik folgt dem Musiker
	if busker != null and busker_player != null and is_instance_valid(busker.ped):
		busker_player.global_position = busker.ped.global_position + Vector3(0, 1.1, 0)
		var should_play: bool = system.sound.enabled and not busker.leaving
		if should_play and not busker_player.playing:
			busker_player.play()
		elif not should_play and busker_player.playing:
			busker_player.stop()
	_leave_check(pp)


func _taken_over(ped: Pedestrian) -> bool:
	if ped.dead or ped.knocked_out or ped.wounded or ped.stay_down:
		return true
	var st := int(ped.state)
	return st == Pedestrian.State.RAGDOLL or st == Pedestrian.State.GETUP or st == Pedestrian.State.KO or st == Pedestrian.State.FLEE \
			or st == Pedestrian.State.FIGHT or st == Pedestrian.State.STAGGER or st == Pedestrian.State.THREAT \
			or st == Pedestrian.State.DEAD or st == Pedestrian.State.AIM


func _hold_group(e: Extra) -> void:
	var ped := e.ped
	var st := int(ped.state)
	if st == Pedestrian.State.STAND:
		if _dist(ped.global_position, e.slot) > 1.5:
			_return_to(e, e.slot)
		else:
			if ped.act != e.act_name:
				_hold_act(e, e.act_name)
			elif ped.act_time < 1.0e8:
				ped.act_time = 1.0e9
			ped.stand_yaw = e.yaw
			ped.stand_timer = 5.0
	elif st == Pedestrian.State.WANDER or st == Pedestrian.State.PAUSE or st == Pedestrian.State.SIT:
		_return_to(e, e.slot)


func _hold_spot(e: Extra) -> void:
	var ped := e.ped
	var st := int(ped.state)
	if st == Pedestrian.State.STAND:
		if ped.act != e.act_name:
			_hold_act(e, e.act_name)
		elif ped.act_time < 1.0e8:
			ped.act_time = 1.0e9
		ped.stand_timer = 5.0
	elif st == Pedestrian.State.WANDER or st == Pedestrian.State.PAUSE or st == Pedestrian.State.SIT:
		_return_to(e, e.slot, 1.0)


func _hold_cafe(e: Extra) -> void:
	var ped := e.ped
	var st := int(ped.state)
	if st == Pedestrian.State.WANDER or st == Pedestrian.State.PAUSE:
		if ped.seat.is_empty():
			_sit(e)


func _hold_busker(e: Extra) -> void:
	var ped := e.ped
	var st := int(ped.state)
	if st == Pedestrian.State.STAND:
		if ped.act != "idle":
			_hold_act(e, "idle")
			ped.layers.set_arm("main", "fidget_main")
			ped.layers.set_arm("off", "cross_off")
		elif ped.act_time < 1.0e8:
			ped.act_time = 1.0e9
		ped.stand_yaw = e.yaw
		ped.stand_timer = 5.0
	elif st == Pedestrian.State.WANDER or st == Pedestrian.State.PAUSE or st == Pedestrian.State.SIT:
		_return_to(e, e.slot, 1.0)


func _hold_drunk(e: Extra) -> void:
	var ped := e.ped
	var st := int(ped.state)
	if st == Pedestrian.State.STAND or st == Pedestrian.State.PAUSE or st == Pedestrian.State.WANDER:
		if _dist(ped.global_position, e.wander_to) < 1.5 or st != Pedestrian.State.ORDER and _rng.randf() < 0.25:
			_drunk_walk(e)


func _hold_delivery(e: Extra) -> void:
	var ped := e.ped
	var st := int(ped.state)
	if st == Pedestrian.State.STAND and not e.arrived and _dist(ped.global_position, e.slot) < 2.0:
		e.arrived = true
		_hold_act(e, "idle")
		e.born = _time                     # die Aufenthaltszeit zählt ab jetzt (er ist angekommen)
		e.stay = _rng.randf_range(B.DELIVERY_STAY[0], B.DELIVERY_STAY[1])
	elif st == Pedestrian.State.STAND and e.arrived and ped.act_time < 1.0e8:
		ped.act_time = 1.0e9
	elif (st == Pedestrian.State.WANDER or st == Pedestrian.State.PAUSE) and not e.arrived:
		ped.go_to(e.slot, Pedestrian.WALK_SPEED)
		ped.act_pending = "idle"


func _send_away(e: Extra) -> void:
	e.leaving = true
	e.born = _time                         # ab jetzt zählt die Frist zum Verschwinden
	e.stay = 70.0
	var ped := e.ped
	if not is_instance_valid(ped):
		return
	if not e.seat.is_empty():
		e.seat["taken"] = false
		e.seat = {}                            # der Stuhl gehört ab jetzt dem Nächsten: `_drop` darf ihn nicht noch einmal freigeben
	for p in e.props:
		if is_instance_valid(p) and e.kind != "busker":
			(p as Node).queue_free()
	e.props = e.props.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())
	if ped.model != null:
		ped.model.rotation.z = 0.0
		ped.model.position = Vector3.ZERO
	if e.kind == "busker" and busker_player != null and busker_player.playing:
		busker_player.stop()
	# Weggehen: Sitzende stehen erst auf
	if int(ped.state) == Pedestrian.State.SIT:
		ped.act_time = 0.0
		return
	var far := _snap(ped.global_position + Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized() * 45.0)
	ped.go_to(far, Pedestrian.WALK_SPEED * 1.1)


## Wer geht, ist nach einer Weile weit weg oder lange genug unterwegs: dann verschwindet die Figur (außerhalb der Sicht).
func _leave_check(pp: Vector3) -> void:
	for e: Extra in entries.duplicate():
		if not e.leaving or not is_instance_valid(e.ped):
			continue
		var ped := e.ped
		# nach dem Aufstehen (Café) oder am Ziel angekommen: noch einmal weit weg schicken
		if not e.sent_far and _time - e.born > 2.0 and (int(ped.state) == Pedestrian.State.PAUSE or int(ped.state) == Pedestrian.State.WANDER):
			e.sent_far = true
			ped.go_to(_snap(ped.global_position + Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized() * 45.0), Pedestrian.WALK_SPEED * 1.1)
		var d := _dist(ped.global_position, pp)
		var cam := get_viewport().get_camera_3d()
		var visible_now := false
		if cam != null:
			visible_now = not cam.is_position_behind(ped.global_position + Vector3(0, 1, 0)) and d < 40.0
		if (d > 38.0 and not visible_now) or _time - e.born > e.stay + 60.0:
			_drop(e, false)


## Figuren, die das Spiel übernommen hat (umgehauen, geflohen), verwaltet niemand mehr: Sind sie aus dem Bild und weit weg,
## oder liegen sie schon lange, werden sie entfernt, damit sich nichts ansammelt.
func _cull(pp: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	for o in orphans.duplicate():
		var raw: Variant = o["ped"]                # erst prüfen, dann in eine getypte Variable: eine freigegebene Figur wirft sonst einen Fehler
		if not is_instance_valid(raw) or (raw as Node).is_queued_for_deletion():
			orphans.erase(o)
			continue
		var ped: Pedestrian = raw
		var age: float = _time - float(o["born"])
		if age < B.ORPHAN_MIN_SECONDS:
			continue
		var d := _dist(ped.global_position, pp)
		var seen := cam != null and not cam.is_position_behind(ped.global_position + Vector3(0, 1, 0)) and d < 60.0
		if (d > B.ORPHAN_FAR and not seen) or (age > B.ORPHAN_MAX_SECONDS and not seen):
			ped.queue_free()
			orphans.erase(o)
			stats["removed"] += 1


## Aus der Verwaltung nehmen. `release`: die Figur bleibt als gewöhnlicher Passant im Spiel (sie wurde übernommen); sonst wird sie entfernt.
func _drop(e: Extra, release: bool) -> void:
	entries.erase(e)
	if e == busker:
		busker = null
		if busker_player != null and is_instance_valid(busker_player):
			busker_player.stop()
			busker_player.queue_free()
		busker_player = null
		busker_tip = null
	if not e.seat.is_empty():
		e.seat["taken"] = false
		e.seat = {}
	for p in e.props:
		if is_instance_valid(p) and (not release or not (p as Node).get_parent() == e.ped.model):
			(p as Node).queue_free()
	if is_instance_valid(e.ped):
		if release:
			e.ped.remove_from_group(GROUP)
			if e.ped.model != null:
				e.ped.model.rotation.z = 0.0
				e.ped.model.position = Vector3.ZERO
			if int(e.ped.state) == Pedestrian.State.SIT:
				e.ped._leave_seat_now()
			stats["released"] += 1
			_scared_until = _time + B.PEOPLE_SCARED_PAUSE
			orphans.append({"ped": e.ped, "born": _time})
		else:
			e.ped.queue_free()
			stats["removed"] += 1


func clear_all() -> void:
	for e: Extra in entries.duplicate():
		_drop(e, false)
	entries.clear()
	if busker_player != null and is_instance_valid(busker_player):
		busker_player.queue_free()
	busker_player = null


# ------------------------------------------------------------------------------------------------ Abfragen und Testmenü

func count_kind(kind: String) -> int:
	var n := 0
	for e: Extra in entries:
		if e.kind == kind:
			n += 1
	return n


## Sofort eine Art Szene erzeugen (Testmenü und Prüfungen), unabhängig von Uhrzeit und Entfernung. Gibt die Zahl neuer Figuren zurück.
func spawn_now(kind: String, near: Vector3) -> int:
	var before := entries.size()
	var saved_hour := _hour
	var saved_rain := _rain
	match kind:
		"group":
			var size := _rng.randi_range(B.GROUP_SIZE[0], B.GROUP_SIZE[1])
			var center := _snap(near)
			_group_counter += 1
			var base_a := _rng.randf() * TAU
			for k in size:
				var a := base_a + float(k) * TAU / float(size)
				var slot := _snap(center + Vector3(cos(a), 0.0, sin(a)) * B.GROUP_RADIUS)
				var ped := _make_ped(slot)
				var e := _register(ped, "group", slot, 90.0)
				e.group_id = _group_counter
				e.yaw = ped.yaw_to(center)
				_fix_facing(ped, e.yaw)
				_hold_act(e, "idle")
			stats["groups"] += 1
		"smoker":
			var ped := _make_ped(_snap(near))
			var e := _register(ped, "smoker", ped.global_position, 90.0)
			e.yaw = ped.look_yaw
			_hold_act(e, "smoke")
		"waiter":
			var ped := _make_ped(_snap(near))
			var e := _register(ped, "waiter", ped.global_position, 90.0)
			e.yaw = ped.look_yaw
			_hold_act(e, B.WAITER_ACTS[_rng.randi() % B.WAITER_ACTS.size()])
		"drunk":
			var ped := _make_ped(_snap(near))
			var e := _register(ped, "drunk", ped.global_position, 200.0)
			_drunk_walk(e)
		"busker":
			if busker == null:
				_busker_spot = _snap(near)
				var ped := _make_ped(_busker_spot)
				var e := _register(ped, "busker", _busker_spot, 400.0)
				busker = e
				e.yaw = ped.yaw_to(_snap(_busker_spot + Vector3(2.0, 0.0, 2.0)))
				_fix_facing(ped, e.yaw)
				_hold_act(e, "idle")
				ped.layers.set_arm("main", "fidget_main")
				ped.layers.set_arm("off", "cross_off")
				_attach_guitar(e)
				_attach_hat(e)
				_start_music(e)
		"cafe":
			for cset in cafe_sets:
				for s in cset["seats"]:
					if not s["taken"] and _count("cafe") < B.CAFE_GUESTS_MAX:
						var front: Vector3 = s["front"]
						var stand_at := _snap((s["pos"] as Vector3) + front * Balance.ACT_SEAT_APPROACH)
						stand_at.y = (s["pos"] as Vector3).y - Seats.SEAT_TOP
						var ped := _make_ped(stand_at)
						var e := _register(ped, "cafe", stand_at, 300.0)
						e.seat = s
						e.stand_at = stand_at
						s["taken"] = true
						_sit(e)
		"delivery":
			for s in shops:
				if _dist(s["door"], near) < 30.0:
					var ped := _make_ped(_snap((s["door"] as Vector3) + (s["face"] as Vector3) * 10.0))
					var e := _register(ped, "delivery", s["spot"], 60.0)
					_attach_crates(e)
					ped.go_to(s["spot"], Pedestrian.WALK_SPEED * 1.1)
					break
	_hour = saved_hour
	_rain = saved_rain
	return entries.size() - before


func collect(d: Dictionary) -> void:
	for pair in [["group", "Gesprächsgruppe"], ["smoker", "Raucher"], ["waiter", "Wartender"], ["busker", "Straßenmusiker"], ["drunk", "Betrunkener"], ["delivery", "Lieferant"], ["cafe", "Café-Gäste"]]:
		var kind: String = pair[0]
		var label: String = pair[1]
		d["add"].call("Leben", "%s vor dir" % label, func() -> String:
			var p: Vector3 = _player_pos()
			var fwd: Vector3 = -game.player.global_transform.basis.z
			var n := spawn_now(kind, p + Vector3(fwd.x, 0.0, fwd.z) * 6.0)
			return "%s: %d Figuren" % [label, n])
	d["place"].call("Zum Straßenmusiker", _busker_spot + Vector3(2.5, 0.3, 2.5))
	d["add"].call("Leben", "Leute wegschicken", func() -> String:
		var n := entries.size()
		clear_all()
		return "%d Figuren weg" % n)

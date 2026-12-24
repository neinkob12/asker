extends Node3D
## Dinge zum Anfassen (Auftrag 56). Alles hängt an E wie der Rest des Spiels: Eine Liste von Punkten (`points`), und ein kleiner Vorrat
## Körper, der alle 0,35 s auf die nächsten Punkte wandert. Die Körper liegen auf einer eigenen Ebene, die nur der Blickstrahl des
## Spielers sieht: nichts davon steht jemandem im Weg. Was ein Ding tut, steht in `_use_<art>`, was dran steht in `hint_of`.
##   zigaretten  Automat: Schachtel kaufen, U raucht eine (macht die Streife ruhiger, weil du nur dastehst und rauchst)
##   bank        Hinsetzen: die Uhr läuft schneller, du kommst zu Kräften, eine Bewegungstaste steht auf
##   klingel     Gegensprechanlage: meistens Unsinn, manchmal eine Bestellung
##   papierkorb  Pfandflaschen, einmal am Tag je Korb
##   tonne       Versteck für Ware (dasselbe Fenster wie der Schrank zu Hause)
##   hydrant     Hände waschen: Blut geht ab
##   koelsch     am Büdchen
##   radio       am Büdchen: Sender wechseln
##   taxi        Rufsäule: fährt dich für sauberes Geld
##   (Bahn, Bus, Rad, Roller und Auto gibt es schon, siehe docs/bahn.md, zweiraeder.md)

const POOL := 5
const CELL := 12.0
const HEIGHTS := {"klingel": 1.35, "papierkorb": 0.75, "tonne": 0.75, "hydrant": 0.6, "bank": 0.5}
const RADII := {"klingel": 0.3, "papierkorb": 0.55, "tonne": 0.68, "hydrant": 0.35, "bank": 0.55, "zigaretten": 0.45, "koelsch": 0.45, "radio": 0.3, "taxi": 0.45}
const BODY_BUTTON_KEY := KEY_U
const RADIO_SOUNDS := ["radio_beat", "radio_talk", "radio_classic"]

const STOP_TOP := 0.60                    # Oberkante der Bahnsteige (tools/stops.py, PLATFORM_TOP)

var sys: Node
var game: Node
var points: Array = []                   # [{kind, pos, id, …}]
var cigs := 0
var koelsch: Array = []                  # Spielstunden der letzten Gläser
var emptied := {}                        # Papierkorb -> Tag
var sitting := {}                        # {pos, face} oder leer
var rising := {}                         # steht gerade von der Bank auf: {t, from, to, drop} (Auftrag 63)
var kiosk_radio := 1                     # Sender am Büdchen, 3 = aus
var _grid := {}
var _pool: Array = []
var _tick := 0.0
var _built := false
var _radio: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()


class Handler extends RefCounted:
	var part: Node
	var point := {}

	func interact_hint(_player: Node) -> String:
		return String(part.call("hint_of", point)) if not point.is_empty() else ""

	func interact(_player: Node) -> void:
		if not point.is_empty():
			part.call("use", point)


func setup(s: Node) -> void:
	sys = s
	game = s.game
	_rng.seed = 5603
	Controls.add_key("smoke", BODY_BUTTON_KEY, "U   Kippe rauchen (Schachtel vom Automaten)")
	for i in POOL:
		var body := StaticBody3D.new()
		body.collision_layer = 0
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = SphereShape3D.new()
		body.add_child(cs)
		var h := Handler.new()
		h.part = self
		body.set_meta("interactable", h)
		add_child(body)
		_pool.append({"body": body, "shape": cs.shape, "handler": h})
	Events.on("game_ready", _on_ready)


func _exit_tree() -> void:
	Events.off("game_ready", _on_ready)


func _on_ready(_d: Dictionary) -> void:
	if _built:
		return
	_built = true
	game.player.ray.collision_mask |= FeelBalance.TOUCH_LAYER
	_build_points()


# ------------------------------------------------------------------------------------------------ Punkte

func _build_points() -> void:
	var data: Dictionary = game.world.placement                 # samt Parkbänken und Eimern, die erst beim Laden dazukommen
	var kinds := {"bench": "bank", "litter": "papierkorb", "litter_park": "papierkorb", "bin240": "tonne", "hydrant": "hydrant"}
	var n := 0
	for p: Dictionary in data["props"]:
		var kind := String(kinds.get(p["model"], ""))
		if kind != "" and kind != "bank":
			add_point(kind, Vector3(p["x"], float(HEIGHTS[kind]) + 0.12, -float(p["y"])), "%s%d" % [kind, n])
			n += 1
	for s: Dictionary in Seats.list:
		add_point("bank", (s["pos"] as Vector3) + Vector3(0, 0.12, 0), "bank%d" % n, {"seat": s})
		n += 1
	var front: Dictionary = data["shopfront"]
	var bell: int = (front["kinds"] as Array).find("bell")
	var box: int = (front["kinds"] as Array).find("wallbox")
	var spots: Array = []
	for it: Array in front["items"]:
		var pos := Vector3(it[1], 0.0, -float(it[2]))
		if int(it[0]) == bell:
			add_point("klingel", pos + Vector3(0, float(it[3]), 0), "klingel%d" % n)
			n += 1
		elif int(it[0]) == box:
			spots.append([pos, float(it[4]), float(it[3])])
	_build_machines(spots)
	_build_stop_machines(data["stops"])
	_build_kiosk()
	_build_taxi()


func add_point(kind: String, pos: Vector3, id: String, extra := {}) -> Dictionary:
	var p := {"kind": kind, "pos": pos, "id": id}
	p.merge(extra)
	points.append(p)
	var key := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	if not _grid.has(key):
		_grid[key] = []
	(_grid[key] as Array).append(p)
	return p


func near(p: Vector3, reach: float) -> Array:
	var out: Array = []
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for x in range(-1, 2):
		for z in range(-1, 2):
			for q: Dictionary in _grid.get(c + Vector2i(x, z), []):
				var d := (q["pos"] as Vector3).distance_to(p)
				if d < reach:
					out.append([d, q])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


## Zigarettenautomaten hängen an Hauswänden (dort, wo ein Verteilerkasten an der Wand sitzt: da ist kein Fenster).
func _build_machines(spots: Array) -> void:
	var done: Array = []
	spots.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).length_squared() < (b[0] as Vector3).length_squared())
	for s: Array in spots:
		if done.size() >= FeelBalance.CIG_MACHINES:
			break
		var pos: Vector3 = s[0]
		if done.any(func(q: Vector3) -> bool: return q.distance_to(pos) < FeelBalance.CIG_SPACING):
			continue
		done.append(pos)
		var node := Node3D.new()
		add_child(node)
		node.global_position = pos + Vector3(0, float(s[2]) + WorldBuilder.CURB, 0)
		node.rotation.y = float(s[1])
		FeelModels.add(node, "zigaretten")
		add_point("zigaretten", node.global_transform * Vector3(0, 1.3, 0.3), "zigaretten%d" % done.size())


func _build_kiosk() -> void:
	var k: Node3D = game.kiosk
	if k == null:
		return
	var node := Node3D.new()
	add_child(node)
	node.global_transform = k.global_transform * Transform3D(Basis(), Vector3(-0.95, 1.08, -1.32))
	FeelModels.add(node, "radio", 45.0)
	add_point("radio", node.global_position + Vector3(0, 0.1, 0), "radio")
	_radio = AudioStreamPlayer3D.new()
	_radio.bus = "Effects"
	_radio.max_distance = 16.0
	_radio.unit_size = 1.6
	_radio.volume_db = -13.0
	node.add_child(_radio)
	# Zapfhahn und ein Kranz Gläser
	var tap := Node3D.new()
	add_child(tap)
	tap.global_transform = k.global_transform * Transform3D(Basis(), Vector3(0.85, 1.08, -1.32))
	FeelModels.add(tap, "zapfhahn", 45.0)
	add_point("koelsch", tap.global_position + Vector3(0, 0.15, 0), "koelsch")
	_tune()


## Zwei Rufsäulen: am Platz und vor der Wohnung. Ziele stehen in `taxi_targets`.
func _build_taxi() -> void:
	var map: RID = game.peds.region.get_world_3d().navigation_map
	var i := 0
	for t: Dictionary in taxi_targets():
		if i >= 3:
			break
		var pos := NavPoints.closest(map, (t["pos"] as Vector3) + Vector3(2.4, 0, 1.6))
		var node := Node3D.new()
		add_child(node)
		node.global_position = pos
		FeelModels.add(node, "taxi")
		node.rotation.y = _face_street(pos)
		for back in [0.0, PI]:
			var l := Label3D.new()
			l.text = "TAXI"
			l.font_size = 40
			l.pixel_size = 0.004
			l.modulate = Color(0.1, 0.09, 0.07)
			l.outline_size = 0
			l.rotation.y = back
			l.position = Vector3(0, 2.205, 0.104 if back == 0.0 else -0.104)
			l.visibility_range_end = 60.0
			node.add_child(l)
		var post := StaticBody3D.new()                # durch die Säule läuft man nicht hindurch
		post.collision_layer = 8
		post.collision_mask = 0
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.38, 2.3, 0.2)
		cs.shape = shape
		cs.position = Vector3(0, 1.15, 0)
		post.add_child(cs)
		node.add_child(post)
		add_point("taxi", pos + Vector3(0, 1.3, 0), "taxi%d" % i, {"target": t["id"]})
		i += 1


func taxi_targets() -> Array:
	var out: Array = [{"id": "platz", "name": "Büdchen am Chlodwigplatz", "pos": game.respawn_point}]
	var home: Variant = game.systems.get("home")
	if home != null:
		out.append({"id": "zuhause", "name": "Nach Hause, Elsaßstraße", "pos": home.to_world(Vector3(float(home.home["gate_x"]) - 3.0, 0.0, home.foot_z()))})
	out.append({"id": "bonner", "name": "Bonner Straße, Süden", "pos": Vector3(27.0, 0.0, 180.0)})
	out.append({"id": "ubier", "name": "Alteburger Straße", "pos": Vector3(160.0, 0.0, 146.0)})
	return out



## Die Bedienseite zeigt dorthin, wo am meisten Platz ist (nicht an die Hauswand).
func _face_street(p: Vector3) -> float:
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var best := 0.0
	var most := -1.0
	for i in 8:
		var a := TAU * i / 8.0
		var free := 0.0
		for off: float in [-0.5, 0.0, 0.5]:
			var dir := Vector3(sin(a + off), 0, cos(a + off))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.2, 0), p + Vector3(0, 1.2, 0) + dir * 9.0, 1))
			free += 9.0 if hit.is_empty() else (hit["position"] as Vector3).distance_to(p)
		if free > most + 0.5:
			most = free
			best = a
	return best


## Fronten für die Automaten an den Haltestellen (Lage aus placement["stops"]["solids"]: je Bahnsteig an dritter und vierter Stelle).
func _build_stop_machines(stops: Dictionary) -> void:
	var solids: Array = stops.get("solids", [])
	for i in solids.size():
		if i % 4 < 2:
			continue
		var r: Array = solids[i]
		var p0 := Vector3(r[0], 0, -float(r[1]))
		var p1 := Vector3(r[2], 0, -float(r[3]))
		var p2 := Vector3(r[4], 0, -float(r[5]))
		var out := (p1 - p2).normalized()
		var node := Node3D.new()
		add_child(node)
		node.global_position = (p0 + p1) * 0.5 + out * 0.024 + Vector3(0, STOP_TOP, 0)
		node.rotation.y = atan2(out.x, out.z)
		FeelModels.add(node, "fahrkarten" if i % 4 == 2 else "snacks", 60.0)


# ------------------------------------------------------------------------------------------------ Ablauf

func _process(delta: float) -> void:
	if not _built:
		return
	if not sitting.is_empty():
		_sit(delta)
	elif not rising.is_empty():
		_rise(delta)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = FeelBalance.TOUCH_TICK
	var list: Array = [] if sys.indoors() or game.player_mode() != "" or not sitting.is_empty() else near(game.player.camera.global_position, FeelBalance.TOUCH_REACH + 1.0)
	if not list.is_empty():
		list = _people_first(list)
	for i in POOL:
		var e: Dictionary = _pool[i]
		var h: Handler = e["handler"]
		var body: StaticBody3D = e["body"]
		if i < list.size():
			var p: Dictionary = list[i][1]
			if h.point.get("id", "") != p["id"]:
				h.point = p
				(e["shape"] as SphereShape3D).radius = float(RADII[p["kind"]])
				body.global_position = p["pos"]
			body.collision_layer = FeelBalance.TOUCH_LAYER
		elif body.collision_layer != 0:
			body.collision_layer = 0
			h.point = {}


## Menschen gehen vor Dingen: Steht jemand zum Reden (Kundschaft, Hein) dichter am Fadenkreuz als der Punkt, schnappt der Punkt das E nicht weg.
func _people_first(list: Array) -> Array:
	var cam: Transform3D = game.player.camera.global_transform
	var best := -1.0
	for group in ["customers", "dealer"]:
		for c in get_tree().get_nodes_in_group(group):
			var to := (c as Node3D).global_position - cam.origin
			to.y = 0.0
			if to.length_squared() < 9.0:
				best = maxf(best, _flat_aim(cam, to))
	if best < 0.6:
		return list
	return list.filter(func(q: Array) -> bool: return (q[1]["kind"] == "koelsch" and on_the_house()) or _flat_aim(cam, (q[1]["pos"] as Vector3) - cam.origin) > best)


## Wie genau die Blickrichtung (in der Ebene) auf `to` zeigt: 1 = genau.
func _flat_aim(cam: Transform3D, to: Vector3) -> float:
	var f := Vector2(-cam.basis.z.x, -cam.basis.z.z).normalized()
	return f.dot(Vector2(to.x, to.z).normalized())


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("smoke") and game.game_ready:
		smoke()


func hint_of(p: Dictionary) -> String:
	match String(p["kind"]):
		"zigaretten":
			return "E  Zigaretten ziehen (%s)" % price(FeelBalance.CIG_PRICE)
		"bank":
			return "" if bool(p["seat"]["taken"]) else "E  Hinsetzen"
		"klingel":
			return "E  Klingeln"
		"papierkorb":
			return "" if int(emptied.get(p["id"], -1)) == GameState.day else "E  Nach Pfand suchen"
		"tonne":
			return "E  Versteck hinter der Tonne" if game.systems.get("deal") != null else ""
		"hydrant":
			return "E  Hände waschen"
		"koelsch":
			return "E  Ein Kölsch (%s)" % ("geht aufs Haus" if on_the_house() else price(FeelBalance.KOELSCH_PRICE))
		"radio":
			return "E  Radio: anderer Sender"
		"taxi":
			return "E  Taxi rufen"
	return ""


## Kleine Preise mit Cent (`Glass.euro` rundet auf ganze Euro).
static func price(v: float) -> String:
	return ("%.2f €" % v).replace(".", ",")


func use(p: Dictionary) -> void:
	match String(p["kind"]):
		"zigaretten":
			if pay(FeelBalance.CIG_PRICE):
				cigs += FeelBalance.CIG_PACK
				sys.sound_here("vending")
				game.hud.toast("Eine Schachtel. U zündet eine an.", "info")
				sys.used("zigaretten")
		"bank":
			sit(p["seat"])
		"klingel":
			ring(p)
		"papierkorb":
			rummage(p)
		"tonne":
			hide_goods(p)
		"hydrant":
			sys.sound_here("spray_water")
			game.player.hands.shove()
			Events.send("player_washed", {})
			game.hud.toast("Sauber. Zumindest die Hände.", "info")
			sys.used("hydrant")
		"koelsch":
			drink()
		"radio":
			kiosk_radio = (kiosk_radio + 1) % 4
			_tune()
			Sfx.play("click")
			sys.used("radio")
		"taxi":
			open_taxi(p)


## Bargeld zuerst sauber, dann schwarz (am Automaten fragt keiner).
func pay(amount: float) -> bool:
	if GameState.clean + GameState.dirty + 0.0001 < amount:
		Sfx.play("deny")
		game.hud.toast("Dafür reicht das Geld nicht.", "warn")
		return false
	var c := minf(GameState.clean, amount)
	GameState.clean -= c
	if amount - c > 0.004:
		GameState.add_dirty(-(amount - c))
	GameState.changed.emit()
	return true


func smoke() -> bool:
	if cigs <= 0 or not game.player.can_act() or game.menus.is_open() or game.busy_scene or game.player_mode() != "" or game.player.weapon_drawn or game.player.hands.is_busy() or game.player.hands.smoke.active():
		if cigs <= 0 and game.player_mode() == "" and not game.menus.is_open():
			game.hud.toast("Keine Kippen. Die gibt es am Automaten.", "info")
		return false
	cigs -= 1
	game.player.hands.start_smoke("stand", false)          # Auftrag 66: Feuerzeug, Zug und Ausatmen kommen von dort
	if sys.stars() == 0:
		GameState.set_attention(maxf(GameState.attention - FeelBalance.CIG_CALM, 0.0))
	sys.used("kippe")
	return true


# --- Bank ---

func sit(seat: Dictionary) -> void:
	if bool(seat["taken"]) or not sitting.is_empty() or not rising.is_empty() or sys.stars() > 0:
		if sys.stars() > 0:
			game.hud.toast("Jetzt nicht. Die suchen dich.", "warn")
		return
	seat["taken"] = true
	sitting = {"seat": seat, "from": game.player.global_position, "t": 0.0}
	game.hud.toast("Die Zeit vergeht. Losgehen steht auf.", "info")
	sys.used("bank")


func stand_up() -> void:
	if sitting.is_empty():
		return
	var s := sitting
	sitting = {}
	s["seat"]["taken"] = false
	var front: Vector3 = s["seat"]["front"]
	var spot: Vector3 = (s["seat"]["pos"] as Vector3) + front * 0.75
	# von der gesetzten Lage aus, nicht von `global_position`: dort hat die Physik den Körper schon 2 cm aus der Bank geschoben
	var at := (s["from"] as Vector3).lerp(s["seat"]["pos"], smoothstep(0.0, 0.7, float(s["t"])))
	at.y = (s["from"] as Vector3).y
	rising = {"t": 0.0, "from": at, "to": Vector3(spot.x, (s["from"] as Vector3).y + 0.01, spot.z), "drop": game.player.sit_drop}
	if GameState.down or game.busy_scene or game.player_mode() != "":
		_rise(FeelBalance.RISE_TIME)                 # keine Zeit für eine Bewegung


## Aufstehen von der Bank: Augen und Körper kommen auf einer Kurve hoch und nach vorn (vorher sprang das Bild um 61 cm).
func _rise(delta: float) -> void:
	var pl: Player = game.player
	var t := float(rising["t"]) + delta
	rising["t"] = t
	if GameState.down or game.busy_scene or game.player_mode() != "":
		pl.sit_drop = 0.0                            # jemand anders hat jetzt das Wort: nicht mehr verschieben
		rising = {}
		return
	var k := smoothstep(0.0, FeelBalance.RISE_TIME, t)
	pl.sit_drop = float(rising["drop"]) * (1.0 - k)
	pl.global_position = (rising["from"] as Vector3).lerp(rising["to"], k)
	pl.velocity = Vector3.ZERO
	if t >= FeelBalance.RISE_TIME:
		pl.sit_drop = 0.0
		rising = {}


func _sit(delta: float) -> void:
	var pl: Player = game.player
	var t := float(sitting["t"]) + delta
	sitting["t"] = t
	if GameState.down or game.busy_scene or sys.stars() > 0 or game.player_mode() != "" or pl.damage_shake > 0.4 \
			or (t > 0.8 and not game.menus.is_open() and Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3):
		stand_up()
		return
	var k := smoothstep(0.0, 0.7, t)
	var seat: Dictionary = sitting["seat"]
	var to: Vector3 = seat["pos"]
	var from: Vector3 = sitting["from"]
	pl.global_position = Vector3(lerpf(from.x, to.x, k), from.y, lerpf(from.z, to.z, k))
	pl.velocity = Vector3.ZERO
	pl.sit_drop = FeelBalance.SIT_DROP * k
	if t < 0.7:
		pl.rotation.y = lerp_angle(pl.rotation.y, float(seat["face"]) + PI, 1.0 - exp(-7.0 * delta))
	elif t > 1.6 and not game.menus.is_open():
		GameState.heal(FeelBalance.SIT_HEAL * delta)
		if game.day_night.running:
			game.day_night.advance_hours(delta * Balance.HOURS_PER_SECOND * (FeelBalance.SIT_TIME - 1.0))


# --- Klingel, Papierkorb, Tonne ---

func ring(p: Dictionary) -> void:
	sys.voice_at("doorbell", p["pos"])
	sys.used("klingel")
	if not sys.quiet():
		return
	var h := GameState.hour
	var deal: Variant = game.systems.get("deal")
	if deal != null and GameState.sales_count > 0 and h >= 10.0 and h < 23.0 and _rng.randf() < FeelBalance.BELL_ORDER_CHANCE and not deal.orders.new_order().is_empty():
		sys.say(String(FeelLines.DOOR_ORDER[0]), String(FeelLines.DOOR_ORDER[1]), null, p["pos"])
		return
	var list: Array = FeelLines.DOORS_NIGHT if h >= 22.0 or h < 6.5 else FeelLines.DOORS
	var line: Variant = list[_rng.randi() % list.size()]
	if line is Array:
		sys.say(String(line[0]), String(line[1]), null, p["pos"])
	else:
		sys.say("Gegensprechanlage", String(line), null, p["pos"])


func rummage(p: Dictionary) -> void:
	if int(emptied.get(p["id"], -1)) == GameState.day:
		return
	emptied[p["id"]] = GameState.day
	sys.voice_at("bin_lid", p["pos"])
	game.player.hands.shove()
	sys.used("papierkorb")
	if _rng.randf() < FeelBalance.PFAND_CHANCE:
		var v := float(FeelBalance.PFAND[_rng.randi() % FeelBalance.PFAND.size()])
		var finds: Variant = game.systems.get("finds")
		if finds != null and (finds.pfand as Array).size() < finds.B.PFAND_MAX:
			(finds.pfand as Array).append(int(v * 100.0))      # kommt in die Tüte, abgeben am Büdchen (System finds)
			game.hud.toast("Pfandflasche. Abgeben kannst du sie am Büdchen.", "info")
		else:
			GameState.clean += v
			GameState.changed.emit()
			game.hud.toast("Pfandflasche verkauft: +%s" % ("%.2f €" % v).replace(".", ","), "gain")
	else:
		game.hud.toast("Nur eine halbe Frikadelle.", "info")


func hide_goods(p: Dictionary) -> void:
	sys.voice_at("bin_lid", p["pos"])
	Events.send("stash_register", {"id": "feel:" + String(p["id"]), "name": "Hinter der Mülltonne", "pos": p["pos"], "capacity": FeelBalance.BIN_CAPACITY})
	Events.send("stash_open", {"id": "feel:" + String(p["id"])})
	sys.used("tonne")


# --- Büdchen ---

## Das erste gibt Hein aus („Erster Tag“).
func on_the_house() -> bool:
	return sys.parts.has("first_day") and sys.parts["first_day"].wants("drink")


func drink() -> void:
	if not on_the_house() and not pay(FeelBalance.KOELSCH_PRICE):
		return
	sys.sound_here("bottle_open")
	get_tree().create_timer(0.7).timeout.connect(func() -> void: sys.sound_here("gulp"))
	GameState.heal(FeelBalance.KOELSCH_HEAL)
	var now := GameState.day * 24.0 + GameState.hour
	koelsch = koelsch.filter(func(t: float) -> bool: return now - t < 1.0 and t <= now)
	koelsch.append(now)
	if koelsch.size() >= FeelBalance.KOELSCH_FULL:
		GameState.dizzy_left = maxf(GameState.dizzy_left, 9.0)
		game.hud.toast(FeelLines.DRUNK, "warn")
	elif sys.quiet() and is_instance_valid(game.hein):
		sys.say("Hein", String(FeelLines.KOELSCH[_rng.randi() % FeelLines.KOELSCH.size()]), game.hein)
	sys.used("koelsch")


func _tune() -> void:
	if _radio == null:
		return
	var life: Variant = game.systems.get("life")
	_radio.stop()
	if kiosk_radio >= 3 or life == null or life.get("sound") == null or not Sfx.enabled:
		return
	_radio.stream = life.sound.loop_stream(RADIO_SOUNDS[kiosk_radio])
	_radio.play()


# --- Taxi ---

func fare(to: Vector3) -> float:
	var d: float = (game.player_pos() as Vector3).distance_to(to) * 1.3
	return snappedf(FeelBalance.TAXI_BASE + d / 100.0 * FeelBalance.TAXI_PER_100M, 0.5)


func open_taxi(p: Dictionary) -> void:
	if sys.stars() > 0:
		game.hud.toast("Kein Taxi hält, wenn die Polizei hinter dir her ist.", "warn")
		return
	var box := DealUi.vbox(8)
	box.add_child(Glass.label("Taxi", 24))
	box.add_child(DealUi.text("Zahlbar nur mit sauberem Geld. Du hast %s." % price(GameState.clean), 15, 390.0, Glass.DIM, 2))
	for t: Dictionary in taxi_targets():
		if t["id"] == p["target"]:
			continue
		var cost := fare(t["pos"])
		var b: Button = game.menus.button("%s, %s" % [t["name"], price(cost)], func() -> void:
			game.menus.close()
			ride_taxi(t, cost))
		b.disabled = GameState.clean < cost
		box.add_child(b)
	box.add_child(game.menus.button("Doch laufen", game.menus.close))
	game.menus.open_custom("feel_taxi", box, 430.0)


func ride_taxi(t: Dictionary, cost: float) -> void:
	if GameState.clean < cost or game.busy_scene:
		return
	GameState.clean -= cost
	GameState.changed.emit()
	game.busy_scene = true
	var pl: Player = game.player
	pl.input_enabled = false
	pl.velocity = Vector3.ZERO
	sys.sound_here("horn_taxi")
	var minutes: float = maxf((pl.global_position.distance_to(t["pos"]) * 1.3) / 1000.0 / FeelBalance.TAXI_KMH * 60.0, 2.0) + 3.0
	var words := String(FeelLines.TAXI[_rng.randi() % FeelLines.TAXI.size()])
	await game.hud.fade_to(1.0, 0.8, "„%s“\n%d Minuten später" % [words, int(minutes)]).finished
	sys.sound_here("car_door_shut")
	var map: RID = game.peds.region.get_world_3d().navigation_map
	pl.global_position = NavPoints.closest(map, t["pos"]) + Vector3(0, 0.15, 0)
	pl.velocity = Vector3.ZERO
	GameState.position = pl.global_position
	GameState.skip_hours(minutes / 60.0)
	game.day_night.load_from_state()
	await get_tree().create_timer(1.7).timeout
	sys.sound_here("car_door_open")
	game.hud.fade_to(0.0, 0.9, "")
	pl.input_enabled = true
	game.busy_scene = false
	sys.used("taxi")


# ------------------------------------------------------------------------------------------------ Zustand, Testmenü

func save_state() -> Dictionary:
	return {"cigs": cigs, "radio": kiosk_radio, "emptied": emptied}


func load_state(d: Dictionary) -> void:
	stand_up()
	cigs = maxi(int(d.get("cigs", 0)), 0)
	kiosk_radio = clampi(int(d.get("radio", 1)), 0, 3)
	emptied = d["emptied"] if d.get("emptied") is Dictionary else {}
	koelsch.clear()
	_tune()


func reset_state() -> void:
	load_state({})


func collect(add: Callable) -> void:
	add.call("Gefühl", "Schachtel Zigaretten", func() -> String:
		cigs += FeelBalance.CIG_PACK
		return "U raucht eine.")
	var seen := {}
	for p: Dictionary in points:
		if seen.has(p["kind"]):
			continue
		seen[p["kind"]] = true
		add.call("Gefühl", "Zum nächsten Ding: %s" % p["kind"], func() -> String:
			var map: RID = game.peds.region.get_world_3d().navigation_map
			var best: Dictionary = p
			for q: Dictionary in points:
				if q["kind"] == p["kind"] and (q["pos"] as Vector3).distance_to(game.player_pos()) < (best["pos"] as Vector3).distance_to(game.player_pos()):
					best = q
			game.player.global_position = NavPoints.closest(map, best["pos"]) + Vector3(0, 0.15, 0)
			return "Da bist du.")

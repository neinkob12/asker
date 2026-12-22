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

var sys: Node
var game: Node
var points: Array = []                   # [{kind, pos, id, …}]
var cigs := 0
var koelsch: Array = []                  # Spielstunden der letzten Gläser
var emptied := {}                        # Papierkorb -> Tag
var sitting := {}                        # {pos, face} oder leer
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
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/placement.json"))
	if not (data is Dictionary):
		return
	var kinds := {"bench": "bank", "litter": "papierkorb", "bin240": "tonne", "hydrant": "hydrant"}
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
		var body := _mat(Color(0.62, 0.12, 0.1))
		var dark := _mat(Color(0.09, 0.09, 0.1))
		_box(node, Vector3(0.74, 0.95, 0.29), Vector3(0, 1.25, 0.145), body)
		_box(node, Vector3(0.62, 0.34, 0.02), Vector3(0, 1.48, 0.295), _glow(Color(1.0, 0.85, 0.55), 0.9))
		for i in 5:
			_box(node, Vector3(0.09, 0.15, 0.02), Vector3(-0.24 + 0.12 * i, 1.48, 0.308), _mat([Color(0.85, 0.85, 0.8), Color(0.75, 0.6, 0.2), Color(0.15, 0.3, 0.55), Color(0.2, 0.42, 0.25), Color(0.7, 0.2, 0.2)][i]))
			_box(node, Vector3(0.09, 0.05, 0.04), Vector3(-0.24 + 0.12 * i, 1.16, 0.3), dark)
		_box(node, Vector3(0.5, 0.1, 0.03), Vector3(0, 0.9, 0.295), dark)
		add_point("zigaretten", node.global_transform * Vector3(0, 1.3, 0.3), "zigaretten%d" % done.size())


func _build_kiosk() -> void:
	var k: Node3D = game.kiosk
	if k == null:
		return
	var node := Node3D.new()
	add_child(node)
	node.global_transform = k.global_transform * Transform3D(Basis(), Vector3(-0.95, 1.08, -1.32))
	_box(node, Vector3(0.34, 0.2, 0.12), Vector3(0, 0.1, 0), _mat(Color(0.16, 0.3, 0.33)))
	_box(node, Vector3(0.1, 0.1, 0.02), Vector3(-0.09, 0.1, -0.065), _mat(Color(0.08, 0.08, 0.08)))
	_box(node, Vector3(0.12, 0.04, 0.02), Vector3(0.08, 0.13, -0.065), _glow(Color(1.0, 0.7, 0.35), 1.2))
	_box(node, Vector3(0.008, 0.3, 0.008), Vector3(0.14, 0.33, 0), _mat(Color(0.7, 0.7, 0.7)))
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
	_box(tap, Vector3(0.07, 0.34, 0.07), Vector3(0.16, 0.17, 0), _mat(Color(0.75, 0.62, 0.3)))
	_box(tap, Vector3(0.05, 0.05, 0.16), Vector3(0.16, 0.3, -0.08), _mat(Color(0.75, 0.62, 0.3)))
	for i in 3:
		_box(tap, Vector3(0.055, 0.15, 0.055), Vector3(-0.12 + 0.09 * i, 0.075, -0.03 * (i % 2)), _glow(Color(0.95, 0.72, 0.2), 0.25))
		_box(tap, Vector3(0.056, 0.03, 0.056), Vector3(-0.12 + 0.09 * i, 0.165, -0.03 * (i % 2)), _mat(Color(0.97, 0.95, 0.9)))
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
		_box(node, Vector3(0.16, 2.1, 0.16), Vector3(0, 1.05, 0), _mat(Color(0.86, 0.8, 0.66)))
		_box(node, Vector3(0.62, 0.26, 0.2), Vector3(0, 2.2, 0), _glow(Color(1.0, 0.82, 0.3), 1.1))
		_box(node, Vector3(0.22, 0.34, 0.24), Vector3(0, 1.25, 0), _mat(Color(0.12, 0.12, 0.13)))
		for back in [0.0, PI]:
			var l := Label3D.new()
			l.text = "TAXI"
			l.font_size = 48
			l.pixel_size = 0.004
			l.modulate = Color(0.1, 0.09, 0.07)
			l.outline_size = 0
			l.rotation.y = back
			l.position = Vector3(0, 2.2, 0.105 if back == 0.0 else -0.105)
			l.visibility_range_end = 60.0
			node.add_child(l)
		var post := StaticBody3D.new()                # durch die Säule läuft man nicht hindurch
		post.collision_layer = 8
		post.collision_mask = 0
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.2, 2.2, 0.2)
		cs.shape = shape
		cs.position = Vector3(0, 1.1, 0)
		post.add_child(cs)
		node.add_child(post)
		add_point("taxi", pos + Vector3(0, 1.3, 0), "taxi%d" % i, {"target": t["id"]})
		i += 1


func taxi_targets() -> Array:
	var out: Array = [{"id": "platz", "name": "Büdchen am Chlodwigplatz", "pos": game.respawn_point}]
	var home: Variant = game.systems.get("home")
	if home != null:
		out.append({"id": "zuhause", "name": "Nach Hause, Elsaßstraße", "pos": home.to_world(Vector3(float(home.home["gate_x"]) - 3.0, 0.0, 2.6))})
	out.append({"id": "bonner", "name": "Bonner Straße, Süden", "pos": Vector3(27.0, 0.0, 180.0)})
	out.append({"id": "ubier", "name": "Alteburger Straße", "pos": Vector3(160.0, 0.0, 146.0)})
	return out


static var _mats := {}

func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.75
		_mats[key] = m
	return _mats[key]


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var key := "%s*%.2f" % [c.to_html(), energy]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
		_mats[key] = m
	return _mats[key]


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = at
	m.visibility_range_end = 90.0
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)


# ------------------------------------------------------------------------------------------------ Ablauf

func _process(delta: float) -> void:
	if not _built:
		return
	if not sitting.is_empty():
		_sit(delta)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = FeelBalance.TOUCH_TICK
	var list: Array = [] if sys.indoors() or game.player_mode() != "" or not sitting.is_empty() else near(game.player.camera.global_position, FeelBalance.TOUCH_REACH + 1.0)
	if not list.is_empty():                      # Kundschaft geht vor: Was hinter oder neben ihr steht, soll E nicht wegschnappen
		for c in get_tree().get_nodes_in_group("customers"):
			var at := (c as Node3D).global_position
			list = list.filter(func(q: Array) -> bool: return Vector2(q[1]["pos"].x - at.x, q[1]["pos"].z - at.z).length() > 1.6)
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
			return "E  Ein Kölsch (%s)" % price(FeelBalance.KOELSCH_PRICE)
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
	if cigs <= 0 or not game.player.can_act() or game.menus.is_open() or game.busy_scene or game.player_mode() != "" or game.player.weapon_drawn or game.player.hands.is_busy():
		if cigs <= 0 and game.player_mode() == "" and not game.menus.is_open():
			game.hud.toast("Keine Kippen. Die gibt es am Automaten.", "info")
		return false
	cigs -= 1
	sys.sound_here("lighter")
	game.player.hands.start_joint(3.2)
	if sys.stars() == 0:
		GameState.set_attention(maxf(GameState.attention - FeelBalance.CIG_CALM, 0.0))
	sys.used("kippe")
	return true


# --- Bank ---

func sit(seat: Dictionary) -> void:
	if bool(seat["taken"]) or not sitting.is_empty() or sys.stars() > 0:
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
	game.player.sit_drop = 0.0
	var front: Vector3 = s["seat"]["front"]
	var spot: Vector3 = (s["seat"]["pos"] as Vector3) + front * 0.75
	game.player.global_position = Vector3(spot.x, (s["from"] as Vector3).y + 0.05, spot.z)
	game.player.velocity = Vector3.ZERO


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

func drink() -> void:
	if not pay(FeelBalance.KOELSCH_PRICE):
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

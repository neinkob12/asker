class_name AlltagPlaces
extends Node3D
## Feste Szenen (Auftrag 69 H): Schachspieler, ein Lager an der Hauswand, Schlangen vor Läden, Zeitung auf der Bank, Jogger, Karneval.
## Es lebt immer nur, was in Reichweite liegt; die Figuren kommen aus dem gemeinsamen Vorrat (`FigureReserve`) oder sind Leute, die gerade frei sind.

const B := preload("res://scripts/alltag/alltag_balance.gd")
const D := preload("res://scripts/alltag/places_data.gd")
const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
const S := Pedestrian.State
const NEAR := 48.0
const GONE := 62.0

class Spot extends RefCounted:
	var part: AlltagPlaces
	var scene: Dictionary

	func interact_hint(_player: Node) -> String:
		return part.hint(scene) if is_instance_valid(part) else ""

	func interact(_player: Node) -> void:
		if is_instance_valid(part):
			part.use(scene)

var sys: AlltagSystem
var sites: Array = []                    # {key, pos, yaw} mögliche Orte
var live: Array = []                     # {key, kind, pos, yaw, root, peds, t, coins}
var queue := {}                          # {pos, dir, kind, ware, peds, t}
var joggers: Array = []                  # {ped, t, rest}
var given := 0                           # Euro an Leute auf der Straße (Spielstand)
var party := false                       # Testmenü: Karneval jetzt
var _doors: Array = []
var _t := 1.0
var _tour := 0
var _next_jog := 20.0
var _next_queue := 6.0
var _serial := 0
var _asked := 0                          # Wegsuchen im letzten `_who_comes`
var _gave_up := {}                       # Figur -> Uhrzeit, bis zu der sie sich nicht wieder anstellt


func setup(s: AlltagSystem) -> void:
	sys = s
	var world: Variant = sys.game.get("world")
	if world == null:
		return
	_find_sites(world.placement)
	FigureReserve.register(sys.game, "alltag", self, 3, 69000)


func _find_sites(pl: Dictionary) -> void:
	# Schach: neben Bänken, die Platz um sich haben; Lager: an Hauswänden neben geschlossenen Türen (fest gewürfelt aus der Karte)
	var r := RandomNumberGenerator.new()
	r.seed = 6901
	var benches: Array = (pl.get("props", []) as Array).filter(func(p: Dictionary) -> bool: return String(p["model"]).begins_with("bench"))
	for i in range(3, benches.size(), 19):
		var b: Dictionary = benches[i]
		var bas := Basis(Vector3.UP, float(b["yaw"]) + PI * 0.5)
		sites.append({"key": "schach", "pos": Vector3(float(b["x"]), 0, -float(b["y"])) + bas * Vector3(2.6, 0, 0.5), "yaw": bas.get_euler().y + 0.4})
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shops.json"))
	if data is Dictionary:
		var shops: Array = data["shops"]
		for sh: Dictionary in shops:
			var f := Vector3(float(sh["facing"][0]), 0, -float(sh["facing"][1])).normalized()
			var d := Vector3(float(sh["door"][0]), 0, -float(sh["door"][1]))
			if D.QUEUES.has(String(sh["kind"])):
				_doors.append({"pos": d + f * 1.1, "face": f, "kind": String(sh["kind"]), "name": sh["name"]})
			elif String(sh["kind"]) in ["bank", "kino", "kaufhaus", "reisebuero", "sonderposten"]:
				var side := f.cross(Vector3.UP) * (1.0 if r.randf() < 0.5 else -1.0)
				sites.append({"key": "lager", "pos": d + f * 0.62 + side * 2.7, "yaw": atan2(f.x, f.z)})


func is_carnival() -> bool:
	return party or (GameState.day > 0 and GameState.day % D.CARNIVAL_EVERY == 0)


func tick(delta: float) -> void:
	for l: Dictionary in live.duplicate():
		_live(l, delta)
	if not queue.is_empty():
		_queue(delta)
	for j: Dictionary in joggers.duplicate():
		_jog(j, delta)
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.8
	if sys.indoors():
		return
	if _gave_up.size() > 200:
		_gave_up.clear()
	_tour = (_tour + 1) % 4
	match _tour:
		0: _open_sites()
		1: _start_queue(0.8 * 4.0)
		2: _readers()
		3: _start_jog(0.8 * 4.0)
	if is_carnival():
		_carnival()
	elif sys.audio != null and _drum > 0.0:
		_drum = 0.0
		sys.audio.loop("trommel", Vector3.ZERO, 0.0)


# ------------------------------------------------------------------------------------------------ Schach und Lager

func _open(site: Dictionary) -> bool:
	var spec: Dictionary = D.PLACES[site["key"]]
	var h := sys.hour()
	return h >= float(spec["hours"][0]) and h < float(spec["hours"][1]) and not (spec.has("wet") and sys.rain() > 0.12)


func _open_sites() -> void:
	var pp := sys.player_pos()
	for l: Dictionary in live.duplicate():
		if (l["pos"] as Vector3).distance_to(pp) > GONE or (not _open(l) and not sys.in_view(l["pos"])):
			_close(l)
	if live.size() >= 2:
		return
	for s: Dictionary in sites:
		var d := Vector2(s["pos"].x - pp.x, s["pos"].z - pp.z).length()
		if d > NEAR or d < 14.0 or s.has("bad") or not _open(s) or (d < 34.0 and sys.in_view(s["pos"])):
			continue
		if live.any(func(l: Dictionary) -> bool: return l["site"] == s or l["key"] == s["key"]):
			continue
		var reserve := FigureReserve._of(sys.game)
		if reserve != null and int(reserve.call("stock", "alltag")) < (D.PLACES[s["key"]]["seats"] as Array).size():
			return                                               # eine Figur jetzt zu bauen kostet rund 12 ms: warten, bis der Vorrat nachgebaut ist
		if open_site(s):
			return


func open_site(s: Dictionary) -> bool:
	var spec: Dictionary = D.PLACES[s["key"]]
	var pos: Vector3 = s["pos"]
	var y := sys.ground(Vector3(pos.x, sys.player_pos().y, pos.z))
	if is_nan(y) or not _free(Vector3(pos.x, y, pos.z), s["yaw"], 1.0 if s["key"] == "schach" else 0.45):
		s["bad"] = true
		return false
	pos.y = y
	var root := Node3D.new()
	add_child(root)
	root.global_transform = Transform3D(Basis(Vector3.UP, s["yaw"]), pos)
	var l := {"site": s, "key": s["key"], "kind": spec["kind"], "pos": pos, "yaw": s["yaw"], "root": root, "peds": [], "t": 4.0, "turn": 0, "coins": 0}
	var blocks: Array = []
	for p: Array in spec["props"]:
		var tint: Color = p[4] if p[4] != null else Color(0, 0, 0, 0)
		var n := AlltagModels.make(p[0], tint, 60.0, 16.0)
		root.add_child(n)
		n.transform = Transform3D(Basis(Vector3.UP, p[3]), Vector3(p[1], 0, p[2]))
		blocks.append(WalkBlocks.from_box(n.global_transform, AlltagModels.box(p[0])))
	WalkBlocks.put(root, blocks)
	var body := StaticBody3D.new()                             # man läuft nicht hindurch, und E trifft etwas
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.6, 0.74, 0.6) if s["key"] == "schach" else Vector3(1.0, 0.3, 0.7)
	cs.shape = b
	cs.position.y = b.size.y * 0.5
	body.add_child(cs)
	root.add_child(body)
	var spot := Spot.new()
	spot.part = self
	spot.scene = l
	body.set_meta("interactable", spot)
	for q: Array in spec["seats"]:
		var at := root.global_transform * Vector3(q[0], 0, q[1])
		_serial += 1
		var ped := FigureReserve.civilian(sys.game, "alltag", self, 69000 + _serial * 13, at)
		ped.set_meta("interactable", spot)
		sys.take(ped, "platz")
		_seat(ped, at, float(s["yaw"]) + float(q[2]))
		l["peds"].append(ped)
	live.append(l)
	return true


func _free(pos: Vector3, yaw: float, half: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(half * 2.4, 0.9, half * 2.0)
	q.shape = b
	q.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, 0.75, 0))
	q.collision_mask = 1 | 4 | 16 | 32
	if not sys.game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
		return false
	var near := NavPoints.closest(sys.map(), pos)                # gehört zum Gehweg, nicht zur Fahrbahn
	return Vector2(near.x - pos.x, near.z - pos.z).length() < 0.9


## Sitzt sofort (ohne Hinsetz-Bewegung: sie entstehen außerhalb deines Blicks)
func _seat(ped: Pedestrian, at: Vector3, yaw: float) -> void:
	var f := Basis(Vector3.UP, yaw) * Vector3.BACK
	ped.global_position = at + f * Balance.ACT_SEAT_APPROACH
	ped.look_yaw = yaw
	ped.seat = {"pos": at + Vector3(0, Seats.SEAT_TOP, 0), "front": f, "face": yaw, "taken": true}
	ped._begin_sit()
	ped.act_time = 1.0e9


func hint(l: Dictionary) -> String:
	if l["kind"] == "chess":
		return "E  Zuschauen"
	return "E  Einen Euro geben" if GameState.clean >= 1.0 or GameState.dirty >= 1.0 else "E  Ein paar Worte wechseln"


func use(l: Dictionary) -> void:
	var peds: Array = (l["peds"] as Array).filter(func(p: Variant) -> bool: return sys.alive(p))
	if peds.is_empty():
		return
	var ped: Pedestrian = peds[sys.rng.randi() % peds.size()]
	if l["kind"] == "chess":
		sys.say(ped, D.CHESS_WATCH, 12.0, true)
		sys.count("watched")
		return
	if GameState.clean >= 1.0:
		GameState.clean -= 1.0
		GameState.changed.emit()
	elif GameState.dirty >= 1.0:
		GameState.spend_dirty(1.0)
	else:
		sys.say(ped, D.CAMP_TALK, 12.0, true)
		return
	given += 1
	l["coins"] = int(l["coins"]) + 1
	sys.sound("muenzen", (l["pos"] as Vector3) + Vector3(0, 0.2, 0), -3.0)
	sys.count("gave")
	sys.say(ped, D.CAMP_THANKS if int(l["coins"]) % 3 != 0 else D.CAMP_TALK, 12.0, true)
	l["wave"] = 1.8


func _live(l: Dictionary, delta: float) -> void:
	var here := 0
	for v: Variant in l["peds"]:
		if sys.alive(v) and (v as Pedestrian).state == S.SIT:
			here += 1
	if here < (l["peds"] as Array).size():                       # jemand ist geflohen oder wurde getroffen: Sie gehören jetzt dem Spiel
		_scatter(l)
		return
	l["t"] = float(l["t"]) - delta
	if l["kind"] == "chess":
		_chess(l, delta)
	else:
		var ap := sys.poser(l["peds"][0])
		if l.has("wave"):
			l["wave"] = float(l["wave"]) - delta
			ap.set_arm("main", "brust" if float(l["wave"]) > 0.0 else "")
			ap.nod = 0.25 if float(l["wave"]) > 0.0 else 0.0
			if float(l["wave"]) <= 0.0:
				l.erase("wave")
		elif float(l["t"]) < 0.0:
			l["t"] = sys.rng.randf_range(4.0, 9.0)
			ap.turn = sys.rng.randf_range(-0.6, 0.6)
			ap.nod = sys.rng.randf_range(-0.05, 0.25)


## Ein Zug: nachdenken (Kinn in der Hand), vorbeugen, setzen, Uhr drücken; dann ist der andere dran
func _chess(l: Dictionary, _delta: float) -> void:
	var t := float(l["t"])
	var me := sys.poser(l["peds"][int(l["turn"])])
	var other := sys.poser(l["peds"][1 - int(l["turn"])])
	if t > 1.6:
		me.set_arm("main", "nase")
		me.nod = 0.42
		me.bend = 0.12
		other.set_arm("main", "")
		other.nod = 0.3 + 0.1 * sin(me.time * 0.7)
		other.bend = 0.0
	elif t > 0.7:
		me.bend = 0.30
		me.set_arm("main", "zieht_figur")
		if not l.has("moved") and t < 1.1:
			l["moved"] = true
			sys.sound("schach", l["pos"] + Vector3(0, 0.75, 0), -5.0)
	elif t > 0.0:
		me.set_arm("main", "uhr_druecken")
		if l.has("moved"):
			l.erase("moved")
			sys.sound("schachuhr", l["pos"] + Vector3(0, 0.75, 0), -4.0)
	else:
		me.rest()
		l["turn"] = 1 - int(l["turn"])
		l["t"] = sys.rng.randf_range(4.5, 13.0)
		if sys.rng.randf() < 0.3:
			sys.say(l["peds"][int(l["turn"])], D.CHESS_SAY, 7.0)


func _scatter(l: Dictionary) -> void:
	for v: Variant in l["peds"]:
		if is_instance_valid(v):
			(v as Node).remove_meta("interactable")
			sys.let_go(v)
	(l["peds"] as Array).clear()
	l["t"] = 1.0e9
	_close(l, true)


func _close(l: Dictionary, keep_props := false) -> void:
	live.erase(l)
	for v: Variant in l["peds"]:
		if is_instance_valid(v):
			sys.drop_poser(v)
			(v as Node).queue_free()
	var root: Node3D = l["root"]
	if keep_props:                                               # der Tisch bleibt stehen, bis du weg bist
		get_tree().create_timer(60.0).timeout.connect(_drop_root.bind(root.get_instance_id()))
		(l["site"] as Dictionary)["bad"] = true
	else:
		_drop_root(root.get_instance_id())


func _drop_root(id: int) -> void:
	var n: Variant = instance_from_id(id)
	if is_instance_valid(n):
		WalkBlocks.drop(n)
		(n as Node).queue_free()


# ------------------------------------------------------------------------------------------------ Schlange vor dem Laden

func _start_queue(step: float) -> void:
	_next_queue -= step
	if not queue.is_empty() or _next_queue > 0.0 or sys.rain() > 0.4:
		return
	var pp := sys.player_pos()
	for d: Dictionary in _doors:
		var p: Vector3 = d["pos"]
		if Vector2(p.x - pp.x, p.z - pp.z).length() > 30.0:
			continue
		var h := sys.hour()
		var hrs: Array = D.QUEUE_HOURS.get(d["kind"], [6.0, 24.0])
		if h < float(hrs[0]) or h > float(hrs[1]) or float(d.get("rest", 0.0)) > sys.clock:
			continue
		var first: Pedestrian = _who_comes(p)
		if first == null:
			if _asked > 0:
				return                                           # Wegsuchen kosten: beim nächsten Mal weiter mit den übrigen Läden
			continue                                             # wo niemand hinkommt, steht auch niemand an
		for deg: float in [90.0, -90.0, 65.0, -65.0, 40.0, -40.0, 15.0]:      # an der Wand entlang, sonst schräg hinaus, wo Platz ist
			var dir := (d["face"] as Vector3).rotated(Vector3.UP, deg_to_rad(deg))
			var from := Vector3(p.x, pp.y, p.z)
			var y := sys.ground(from)
			if is_nan(y):
				break
			from.y = y
			var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 0.6, 0) + dir * 0.3, from + dir * 3.2 + Vector3(0, 0.6, 0), 1 | 4 | 16 | 32)
			var hh: Dictionary = sys.game.get_world_3d().direct_space_state.intersect_ray(q)
			if hh.is_empty() and _room(from, dir):
				queue = {"pos": from, "dir": dir, "face": d["face"], "kind": d["kind"], "peds": [], "t": 8.0, "door": d, "served": 0, "life": 0.0}
				join(first)
				return


## Kann man hier wirklich anstehen? Die ersten drei Plätze sind frei (Tische, Auslagen, Autos).
func _room(from: Vector3, dir: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = sys.game.get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.24
	shape.height = 1.3
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1 | 4 | 16 | 32
	for i in 3:
		var at := from + dir * (0.15 + 0.82 * i)
		q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.95, 0))
		if space.intersect_shape(q, 6).any(func(h: Dictionary) -> bool: return not (h["collider"] is PhysicalBone3D or h["collider"] is CharacterBody3D)):
			return false                                         # Vorbeigehende zählen nicht
		var n := NavPoints.closest(sys.map(), at)
		if Vector2(n.x - at.x, n.z - at.z).length() > 0.5:
			return false
	return true


## Kommt man wirklich von `a` nach `b`? Das Wegenetz kennt Tische und Auslagen vor den Läden nicht (sie stehen als Wand in der Welt): Die letzten
## zehn Meter des Weges fährt deshalb eine Kapsel ab. Tonnen, Räder und Masten zählen nicht, um sie herum geht jeder von selbst.
func _way_open(a: Vector3, b: Vector3) -> bool:
	var way := NavigationServer3D.map_get_path(sys.map(), a, b, true, Pedestrian.NAV_ALL)
	if way.size() < 2 or Vector2(way[-1].x - b.x, way[-1].z - b.z).length() > 0.7:
		return false
	var shape := CapsuleShape3D.new()
	shape.radius = 0.22
	shape.height = 1.2
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1 | 4
	var space: PhysicsDirectSpaceState3D = sys.game.get_world_3d().direct_space_state
	var left := 10.0
	for i in range(way.size() - 1, 0, -1):
		var step := (way[i - 1] - way[i]).limit_length(left)
		q.transform = Transform3D(Basis.IDENTITY, way[i] + Vector3(0, 0.85, 0))
		q.motion = step
		if space.cast_motion(q)[0] < 0.98:
			return false
		left -= step.length()
		if left <= 0.05:
			break
	return true


func _queue(delta: float) -> void:
	var q := queue
	q["life"] = float(q["life"]) + delta
	var list: Array = q["peds"]
	for v: Variant in list.duplicate():
		if not sys.alive(v) or not (v as Pedestrian).state in [S.STAND, S.ORDER] or String((v as Node).get_meta("alltag", "")) != "schlange":
			list.erase(v)
			if is_instance_valid(v) and String((v as Node).get_meta("alltag", "")) == "schlange":
				sys.let_go(v)
	var over: bool = sys.player_pos().distance_to(q["pos"]) > 50.0 or float(q["life"]) > 150.0 or int(q.get("blocked", 0)) >= 2
	if over:
		for v: Variant in list:
			sys.let_go(v)
		(q["door"] as Dictionary)["rest"] = sys.clock + 60.0
		queue = {}
		_next_queue = 12.0
		return
	# Wer schon steht, ist vor dem dran, der noch unterwegs ist: Sonst hält ein Nachzügler alle auf
	for i in range(1, list.size()):
		var k := i
		while k > 0 and _in_line(list[k]) and not _in_line(list[k - 1]):
			var o: Variant = list[k]
			list[k] = list[k - 1]
			list[k - 1] = o
			k -= 1
	for i in list.size():
		if not _to_place(q, list[i], i, delta):                 # kommt nicht hin: gibt auf, der Nächste rückt nach
			var lost: Pedestrian = list[i]
			_gave_up[lost.get_instance_id()] = float(sys.clock) + 60.0
			list.remove_at(i)
			if Vector2(lost.global_position.x - q["pos"].x, lost.global_position.z - q["pos"].z).length() < 5.0:
				q["blocked"] = int(q.get("blocked", 0)) + 1         # so nah und doch nicht hin: Der Platz selbst ist verstellt
			sys.let_go(lost)
			break
	q["t"] = float(q["t"]) - delta
	if list.size() < D.QUEUE_MAX and fmod(float(q["life"]), 3.0) < delta:       # noch jemand stellt sich an
		var next: Pedestrian = _who_comes(q["pos"])
		if next != null:
			join(next)
	if float(q["t"]) > 0.0 or list.is_empty() or not _in_line(list[0]):
		return
	q["t"] = sys.rng.randf_range(D.QUEUE_TURN[0], D.QUEUE_TURN[1])
	var first: Pedestrian = list.pop_front()                    # dran gewesen: geht mit seiner Ware weiter
	sys.let_go(first)
	q["served"] = int(q["served"]) + 1
	sys.count("served")
	var carry: AlltagCarry = sys.part("carry")
	if carry != null:
		for it: Dictionary in carry.items_of(first).duplicate():
			if it["side"] in ["L", "R"]:
				carry.remove(first, it)
		if carry.items_of(first).all(func(it: Dictionary) -> bool: return it["side"] == ""):
			carry.give(first, D.QUEUES[q["kind"]])
	sys.sound("muenzen", first.global_position + Vector3(0, 1, 0), -8.0)
	first.go_to(NavPoints.closest(sys.map(), first.global_position - (q["dir"] as Vector3) * 9.0 + (q["face"] as Vector3) * 1.5), 1.35)


## Der Nächste, der frei ist und wirklich hinkommt (eine Wegsuche je Aufruf: sie kostet 1 bis 2 ms), sonst null
func _who_comes(at: Vector3) -> Pedestrian:
	_asked = 0
	for e: Array in sys.near(at, 26.0):
		var ped: Pedestrian = e[1]
		var here := ped.get_instance_id() ^ hash(Vector2i(int(at.x), int(at.z)))      # von hier aus nicht zu diesem Laden, zum nächsten vielleicht schon
		if not sys.is_free(ped) or ped.walk_call or maxf(float(_gave_up.get(ped.get_instance_id(), 0.0)), float(_gave_up.get(here, 0.0))) > sys.clock:
			continue
		if _way_open(ped.global_position, Vector3(at.x, ped.global_position.y, at.z)):
			return ped
		_gave_up[here] = sys.clock + 20.0
		_asked = 1
		return null
	return null


## Stellt sich hinten an
func join(ped: Pedestrian) -> void:
	sys.take(ped, "schlange")
	ped.set_meta("schlange", {"still": 0.0, "tries": 0})
	(queue["peds"] as Array).append(ped)


func _in_line(v: Variant) -> bool:
	var ped := v as Pedestrian
	return ped.state == S.STAND and ped.act == "alltag" and bool((ped.get_meta("schlange", {}) as Dictionary).get("there", false))


## Führt jemanden an seinen Platz in der Schlange: weit weg über das Wegenetz, die letzten zwei Meter geradeaus. Kommt er dem Platz einige
## Sekunden lang nicht näher (Auto, Tisch, Wand dazwischen), sucht er neu; hilft das nicht, gibt er auf. false = aufgegeben.
func _to_place(q: Dictionary, ped: Pedestrian, i: int, delta: float) -> bool:
	var m: Dictionary = ped.get_meta("schlange", {})
	var at: Vector3 = q["pos"] + (q["dir"] as Vector3) * (0.15 + 0.82 * i)
	var d := Vector2(ped.global_position.x - at.x, ped.global_position.z - at.z).length()
	var here := Vector2(ped.global_position.x, ped.global_position.z)
	if not m.has("until"):
		m["until"] = sys.clock + 25.0 + d * 2.0                 # so lange darf der ganze Weg dauern, auch um den Block
	if int(m.get("place", -1)) != i:
		m["place"] = i
		if bool(m.get("there", false)):                          # rückt auf: Geduld von vorn; wer noch unterwegs ist, behält seine Uhr
			m["still"] = 0.0
			m["tries"] = 0
			m["until"] = sys.clock + 25.0
		m["slack"] = 0.62
	if d < 0.45 or (bool(m.get("there", false)) and d < float(m.get("slack", 0.62))):
		m["there"] = true
		if ped.state != S.STAND or ped.act != "alltag":
			sys.hold_still(ped)
		ped.stand_yaw = atan2(-q["face"].x, -q["face"].z) if i == 0 else ped.yaw_to(ped.global_position - (q["dir"] as Vector3))
		return true
	m["there"] = false
	# Vom Fleck kommen zählt, nicht die Luftlinie: Wer um eine Ecke muss, entfernt sich erst einmal
	if here.distance_to(m.get("at", Vector2.INF)) > 0.6:
		m["at"] = here
		m["still"] = 0.0
	else:
		m["still"] = float(m["still"]) + delta * (0.15 if ped.state == S.ORDER and ped._road_hold else 1.0)      # wartet am Bordstein: das ist kein Hängen
	var stuck := float(m["still"]) > D.QUEUE_PATIENCE
	if stuck:
		if d < 1.3:                                              # nah dran genügt: steht eben etwas daneben
			m["there"] = true
			m["slack"] = 1.4
			sys.hold_still(ped)
			ped.stand_yaw = ped.yaw_to(q["pos"])
			return true
		m["tries"] = int(m["tries"]) + 1
		m["still"] = 0.0
		if int(m["tries"]) >= 2:
			return false
	if sys.clock > float(m["until"]):
		return false
	if ped.state == S.STAND or stuck:
		if d > 2.0:
			ped.go_to(at, 1.35)
		else:
			ped.walk_path(PackedVector3Array([at + (at - ped.global_position).limit_length(0.3)]), 0.9)
	return true


# ------------------------------------------------------------------------------------------------ Zeitung und Jogger

## Wer schon auf einer Bank sitzt und älter ist, schlägt die Zeitung auf
func _readers() -> void:
	var carry: AlltagCarry = sys.part("carry")
	if carry == null:
		return
	var h := sys.hour()
	for e: Array in sys.near(sys.player_pos(), 26.0):
		var ped: Pedestrian = e[1]
		if ped.state != S.SIT or ped.sit_stage != 1 or ped.role != "civil" or ped.has_meta("interactable"):
			var it := carry.item_of(ped, ["zeitung"])
			if not it.is_empty() and ped.state != S.SIT:
				carry.remove(ped, it)
			continue
		if h < 6.0 or h > 20.5 or sys.rain() > 0.1 or ped.has_meta("zeitung") or hash([int(ped.look.get("seed", 1)), GameState.day, 3]) % 100 > (70 if bool(ped.look.get("old", false)) else 22):
			continue
		ped.set_meta("zeitung", true)
		ped.act_time = maxf(ped.act_time, 50.0)
		carry.give(ped, "zeitung")
		sys.sound("papier", ped.global_position + Vector3(0, 1.2, 0), -8.0)
		return


func _start_jog(step: float) -> void:
	_next_jog -= step
	var h := sys.hour()
	if _next_jog > 0.0 or not joggers.is_empty() or not (h > 6.0 and h < 10.5 or h > 17.0 and h < 21.5):
		return
	_next_jog = 25.0
	for e: Array in sys.near(sys.player_pos(), 45.0):
		var ped: Pedestrian = e[1]
		if float(e[0]) > 18.0 and sys.is_free(ped) and not sys.in_view(ped.global_position) and int(ped.look.get("age", 1)) < 2 and not bool(ped.look.get("old", false)) and String(ped.look.get("bag", "")) == "":
			jog(ped)
			return


func jog(ped: Pedestrian) -> void:
	var carry: AlltagCarry = sys.part("carry")
	if carry != null:
		carry.strip(ped)
		carry.has[ped.get_instance_id()] = {"ped": ped, "items": [], "state": ped.state}
		if sys.rng.randf() < 0.6:
			carry.give(ped, "kopfhoerer")
	sys.take(ped, "joggen")
	joggers.append({"ped": ped, "t": 0.0, "rest": 0.0, "legs": 0, "dir": ped.look_yaw})


func _jog(j: Dictionary, delta: float) -> void:
	var v: Variant = j["ped"]
	if not sys.alive(v) or not (v as Pedestrian).state in [S.STAND, S.ORDER] or (v as Node3D).global_position.distance_to(sys.player_pos()) > 75.0:
		joggers.erase(j)
		if is_instance_valid(v):
			sys.let_go(v)
		return
	var ped := v as Pedestrian
	var ap := sys.poser(ped)
	if float(j["rest"]) > 0.0:                                   # verschnaufen: Hände auf die Knie, dann dehnen
		j["rest"] = float(j["rest"]) - delta
		var r := float(j["rest"])
		ap.bend = 0.75 if r > 4.0 else (-0.1 if r > 1.0 else 0.0)
		ap.nod = 0.1 if r > 4.0 else -0.15
		for w in ["main", "off"]:
			ap.set_arm(w, "knie" if r > 4.0 else ("strecken" if r > 1.0 else ""))
		if r <= 0.0:
			ap.rest()
		return
	if ped.state == S.STAND:
		j["legs"] = int(j["legs"]) + 1
		if int(j["legs"]) % 6 == 5:
			sys.hold_still(ped)
			j["rest"] = 8.0
			return
		for i in 6:
			var a: float = float(j["dir"]) + sys.rng.randf_range(-0.5, 0.5) * (1 + i)
			var to := ped.global_position + Vector3(sin(a), 0, cos(a)) * 22.0
			var p := NavPoints.closest(sys.map(), to)
			if p.distance_to(ped.global_position) > 12.0:
				j["dir"] = a
				ped.go_to(p, 3.1)
				return
		j["dir"] = float(j["dir"]) + PI


# ------------------------------------------------------------------------------------------------ Karneval

var _drum := 0.0
var _fest := 0.0

func _carnival() -> void:
	var carry: AlltagCarry = sys.part("carry")
	var doings: AlltagDoings = sys.part("doings")
	if carry == null or doings == null:
		return
	var n := 0
	var first := Vector3.INF
	for e: Array in sys.near(sys.player_pos(), 30.0):
		var ped: Pedestrian = e[1]
		if not carry.has.has(ped.get_instance_id()) or ped.role != "civil":
			continue
		var h := hash([int(ped.look.get("seed", 1)), "jeck"]) % 100
		if h > 55:
			continue
		n += 1
		if carry.item_of(ped, ["narrenkappe", "rote_nase"]).is_empty():
			carry.give(ped, "narrenkappe" if h < 25 and String(ped.look.get("hat", "")) == "" else "rote_nase")
		if first == Vector3.INF and float(e[0]) > 6.0:
			first = ped.global_position
	_fest -= 0.8
	if _fest <= 0.0:
		_fest = sys.rng.randf_range(6.0, 14.0)
		for e: Array in sys.near(sys.player_pos(), 14.0):
			var ped: Pedestrian = e[1]
			if float(e[0]) > 3.0 and sys.is_free(ped) and not carry.item_of(ped, ["narrenkappe", "rote_nase"]).is_empty():
				if sys.rng.randf() < 0.65:
					doings.start(ped, "kamelle", [], [ped.global_position, sys.player_pos()])
				else:
					sys.say(ped, D.CARNIVAL_SAY)
				break
	_drum = 1.0 if n > 0 and first != Vector3.INF else 0.0
	if sys.audio != null:
		sys.audio.loop("trommel", (first if _drum > 0.0 else Vector3.ZERO) + Vector3(0, 1, 0), 0.6 * _drum, -9.0)


# ------------------------------------------------------------------------------------------------ Aufräumen, Spielstand, Testmenü

func clear() -> void:
	for l: Dictionary in live.duplicate():
		_close(l)
	for v: Variant in queue.get("peds", []):
		sys.let_go(v)
	queue = {}
	for j: Dictionary in joggers:
		sys.let_go(j["ped"])
	joggers.clear()
	_gave_up.clear()
	party = false
	given = 0


func save() -> Dictionary:
	return {"given": given}


func load_state(d: Dictionary) -> void:
	given = int(d.get("given", 0))


func cheats(add: Callable, _place: Callable) -> void:
	for key: String in D.PLACES:
		var k := key
		add.call("Alltag: Orte", k.capitalize() + " hier aufbauen", func() -> String:
			var cam := get_viewport().get_camera_3d()
			var f := -cam.global_basis.z
			f = Vector3(f.x, 0, f.z).normalized()
			for d: float in [3.5, 5.0, 2.5, 7.0]:
				var s := {"key": k, "pos": sys.player_pos() + f * d, "yaw": atan2(-f.x, -f.z) + (0.6 if k == "schach" else 0.0)}
				if open_site(s):
					return "Steht. E: ansprechen."
			return "Hier ist kein Platz dafür, geh auf einen breiten Gehweg.")
	add.call("Alltag: Orte", "Karneval an und aus", func() -> String:
		party = not party
		return "Alaaf! Kappen, rote Nasen, Trommeln, Kamelle." if party else "Aschermittwoch.")
	add.call("Alltag: Orte", "Jemand geht joggen", func() -> String:
		for e: Array in sys.near(sys.player_pos(), 30.0):
			if sys.is_free(e[1]) and float(e[0]) > 4.0:
				jog(e[1])
				return "Da läuft jemand."
		return "Niemand frei.")
	add.call("Alltag: Orte", "Zur nächsten Schlange vor einem Laden", func() -> String:
		_next_queue = 0.0
		return "Warte kurz: Vor dem nächsten Bäcker, Büdchen, Eis- oder Dönerladen stellen sich Leute an.")

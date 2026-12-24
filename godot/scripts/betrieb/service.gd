extends Node
## Dienstfahrten der Stadt (Auftrag 69): Müllabfuhr, Zusteller, Lieferlaster, Kehrmaschine. Entscheidet nach Uhrzeit und Wochentag, welche Fahrt in der Nähe
## des Spielers beginnt, setzt den Wagen ungesehen in den Verkehr und lässt die Fahrt (`ServiceRound`) laufen. Neue Fahrt = Zeile in `ROUNDS`.

const B := preload("res://scripts/betrieb/betrieb_balance.gd")
const Rows := preload("res://scripts/betrieb/parked_rows.gd")

const DOOR_CELL := 32.0

var sys: BetriebSystem
var traffic: TrafficSystem
var rounds: Array[ServiceRound] = []
var emptied := {}                        # Zelle -> {Kennung der Tonne: Transform3D}: heute geleert
var done := {}                           # erledigte Ziele von heute (Lieferungen)
var stats := {"started": 0, "failed": 0, "bins": 0, "sacks": 0, "parcels": 0, "cargo": 0, "stops": 0}
var left_things: Array = []              # Pakete und Container vor Türen: {node, inside, t, kind}
var _shops: Array = []
var doors := {}                          # Feld -> Haustüren: [Ort, Richtung nach draußen, Kennung]
var _pending := {}                       # Fahrt, die gerade losgeschickt wird, ein Schritt je Bild
var towed: Array = []                    # abgeschleppt: {body, t}
var strays: Array = []                   # Leute im Feierabend
var auto := true                         # Prüfungen schalten die Uhr ab und schicken selbst
var _next := {}                          # Fahrt -> Spielminute, ab der sie wieder kommen darf
var _t := 2.0
var _day := -1
var _rng := RandomNumberGenerator.new()
var _probe := {}                         # Fahrt -> Muster-Wagen (Maße), zum Suchen von Halteplätzen


func setup(s: BetriebSystem) -> void:
	sys = s
	_rng.seed = 6900
	traffic = sys.other("traffic") as TrafficSystem
	_warm()
	var finds := sys.other("finds")
	if finds != null and finds.get("chunks") != null:
		finds.chunks.cell_ready.connect(func(c: Vector2i) -> void: _cell_ready.call_deferred(c))
		finds.chunks.cell_freed.connect(_cell_freed)


## Alles, was eine Fahrt zum ersten Mal lädt, kommt schon während der Ladeseite (sonst stockt das Bild 20 bis 200 ms).
func _warm() -> void:
	for k: String in B.ROUNDS:
		if ResourceLoader.exists(String(B.ROUNDS[k]["file"])):
			var script := load(String(B.ROUNDS[k]["file"])) as GDScript
			if script.get_script_method_list().any(func(m: Dictionary) -> bool: return m["name"] == "warm"):
				script.call("warm")
		var model: String = preload("res://scripts/life/traffic/traffic_balance.gd").SERVICE_MODEL[k]
		if ResourceLoader.exists("res://assets/vehicles/%s.glb" % model):
			CarModels.parts(model)
			CarModels.far(model)
			CarDoor.span(model)
	preload("res://scripts/betrieb/betrieb_kit.gd").data("koffer")
	preload("res://scripts/betrieb/betrieb_kit.gd").has("Paket_a")
	for s: String in ["hydraulik", "tonne_rollt", "container_rollt", "kehren"]:
		sys.stream(s, true)
	for s: String in ["luftbremse", "tonne_griff", "tonne_haken", "schuettung", "muell_faellt", "tonne_steht", "paket", "scanner", "knopf"]:
		sys.stream(s)
	shop_list()
	for d: Array in sys.game.world.placement.get("doors", []):
		var at := Vector2(d[0], -d[1])
		(doors.get_or_add(Vector2i((at / DOOR_CELL).floor()), []) as Array).append([at, Vector3(d[2], 0, -d[3]).normalized(), "p%d_%d" % [int(at.x * 10.0), int(at.y * 10.0)]])
	Rows.index(sys.game.world)


## Haustüren im Umkreis: [[Ort, Richtung nach draußen, Kennung], …]
func doors_near(at: Vector2, r: float) -> Array:
	var out: Array = []
	var a := Vector2i(((at - Vector2(r, r)) / DOOR_CELL).floor())
	var b := Vector2i(((at + Vector2(r, r)) / DOOR_CELL).floor())
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			out.append_array(doors.get(Vector2i(x, z), []))
	return out


static func minute() -> float:
	return GameState.day * 1440.0 + GameState.hour * 60.0


func active(kind := "") -> int:
	return rounds.filter(func(r: ServiceRound) -> bool: return (kind == "" or r.kind == kind) and r.phase != "leave").size()


func tick(delta: float) -> void:
	if traffic == null:
		traffic = sys.other("traffic") as TrafficSystem
	if traffic == null or not traffic.enabled or not sys.game.game_ready:
		return
	if GameState.day != _day:
		_day = GameState.day
		done.clear()
		for c in emptied.keys():
			_cell_freed(c)
		emptied.clear()
	for i in range(rounds.size() - 1, -1, -1):
		if not rounds[i].tick(delta):
			rounds[i].fire_all()
			rounds.remove_at(i)
	if not _pending.is_empty():
		_step_send()
		return
	_t -= delta
	if _t <= 0.0:
		_t = 1.7
		_tick_strays()
		_tick_left()
		_tick_towed()
		if auto:
			_plan()


# ------------------------------------------------------------------------------------------------------ Wer fährt wann?

func due(kind: String) -> bool:
	var r: Dictionary = B.ROUNDS[kind]
	var h: Vector2 = r["hours"]
	return GameState.hour >= h.x and GameState.hour < h.y and (r["days"] as Array).has(posmod(GameState.weekday, 7)) and minute() >= float(_next.get(kind, 0.0))


func _plan() -> void:
	if WorldArea.is_indoors(sys.player_pos()) or sys.player_pos().y < -3.0:
		return
	var private := B.PRIVATE.reduce(func(sum: int, n: String) -> int: return sum + active(n), 0) as int
	var kinds: Array = B.ROUNDS.keys().filter(func(n: String) -> bool:
		return due(n) and active(n) == 0 and (private < B.PRIVATE_MAX if B.PRIVATE.has(n) else active() - private < B.ROUNDS_MAX))
	if kinds.is_empty():
		return
	var k: String = kinds[_rng.randi() % kinds.size()]
	if _can_send(k, false):
		_pending = {"kind": k, "step": 0}


## Losschicken, verteilt auf mehrere Bilder: Ziel suchen, Wagen einsetzen, aufbauen.
func _step_send() -> void:
	var p := _pending
	var kind: String = p["kind"]
	match int(p["step"]):
		0:
			p["round"] = _make_round(kind)
			p["target"] = (p["round"] as ServiceRound).find_target(traffic.sim.viewer)
			if (p["target"] as Dictionary).is_empty():
				_fail(kind)
		1:
			p["veh"] = (p["round"] as ServiceRound).spawn(p["target"], false)
			if p["veh"] == null:
				_fail(kind)
		2:
			_pending = {}
			_begin(kind, p["round"], p["veh"], p["target"])
	p["step"] = int(p["step"]) + 1


func _fail(kind: String) -> void:
	_pending = {}
	stats["failed"] += 1
	_next[kind] = minute() + 1.5                      # hier ist gerade nichts zu tun


func _can_send(kind: String, seen: bool) -> bool:
	var staff: Array = B.ROUNDS[kind]["staff"]
	for s: String in staff:
		if not sys.staff.has_ready(s, staff.count(s)) and not seen:
			return false                              # die Leute sind noch nicht fertig gebaut
	return ResourceLoader.exists(String(B.ROUNDS[kind]["file"])) and ResourceLoader.exists("res://assets/vehicles/%s.glb" % traffic.sim.B.SERVICE_MODEL[kind])


func _make_round(kind: String) -> ServiceRound:
	var r: ServiceRound = (load(String(B.ROUNDS[kind]["file"])) as GDScript).new()
	r.service = self
	r.sys = sys
	r.traffic = traffic
	r.world = traffic
	r.kind = kind
	r.v = _sample(kind)
	return r


func _begin(kind: String, r: ServiceRound, veh: TrafficVeh, target: Dictionary) -> void:
	var rest: Vector2 = B.ROUNDS[kind]["rest"]
	_next[kind] = minute() + _rng.randf_range(rest.x, rest.y)
	r.phase = "to"
	rounds.append(r)
	r.setup(self, kind, veh, target)
	stats["started"] += 1
	Events.send("service_started", {"kind": kind, "at": Vector3(veh.pos.x, 0, veh.pos.y), "vehicle_id": veh.id})


## Schickt eine Fahrt los. `seen`: darf auch vor den Augen des Spielers auftauchen (Testmenü).
func send(kind: String, seen := false) -> bool:
	if not _can_send(kind, seen):
		return false
	var r := _make_round(kind)
	var target := r.find_target(traffic.sim.viewer)
	var veh := r.spawn(target, seen) if not target.is_empty() else null
	if veh == null:
		stats["failed"] += 1
		return false
	_begin(kind, r, veh, target)
	return true


func _sample(kind: String) -> TrafficVeh:
	if not _probe.has(kind):
		var v := TrafficVeh.new()
		v.service = kind
		v.model = traffic.sim.B.SERVICE_MODEL[kind]
		v.hl = float(traffic.sim.B.DIMS[v.model][0])
		v.hw = float(traffic.sim.B.DIMS[v.model][1])
		_probe[kind] = v
	return _probe[kind]


func _spawn(kind: String, target: Dictionary, seen: bool) -> TrafficVeh:
	var sim := traffic.sim
	var net := sim.net
	var lane: int = target["lane"]
	var dist := net.dist_to(lane)
	var range_ := Vector2(25.0, 90.0) if seen else B.SPAWN
	var spots: Array = []
	for i in net.probes_in(sim.viewer, range_.x, range_.y):
		var l: int = net.probe_lane[i]
		var d := dist[l] if l != lane else (0.0 if net.probe_s[i] < float(target["s"]) - 25.0 else INF)
		if d < 420.0:
			spots.append([d + _rng.randf() * 60.0, i])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for n in mini(spots.size(), 14):
		var i: int = spots[n][1]
		if not seen and traffic._in_view(net.probe_pos[i]):
			continue
		var v := sim._try_place(net.probe_lane[i], net.probe_s[i], "service_" + kind, true)
		if v != null:
			return v
	return null


## Eine Kraft hat Feierabend: Sie geht zu Fuß davon und verschwindet, sobald niemand hinsieht. `now`: sofort (stand auf dem Wagen).
func leave(ped: Pedestrian, now := false) -> void:
	if now or not is_instance_valid(ped) or not ped.visible:
		sys.staff.give(ped)
		return
	if ped.state == Pedestrian.State.STAND:
		ped.go_to(NavPoints.closest(ped.get_world_3d().navigation_map, ped.global_position + Vector3(_rng.randf_range(-30, 30), 0, _rng.randf_range(-30, 30))))
	strays.append(ped)


## Wer abgeschleppt wurde, holt sein Auto irgendwann ab: Es steht wieder da, wenn niemand hinsieht.
func _tick_towed() -> void:
	for i in range(towed.size() - 1, -1, -1):
		var e: Dictionary = towed[i]
		if not is_instance_valid(e["body"]):
			towed.remove_at(i)
		elif GameState.abs_hour() - float(e["t"]) > B.TOWED_HOURS and Rows.home(e["body"]).origin.distance_to(sys.player_pos()) > 150.0:
			Rows.put_back(e["body"])
			towed.remove_at(i)


## Jemand, der danebensteht, sagt etwas dazu.
func comment(at: Vector3) -> void:
	for o: Node3D in get_tree().get_nodes_in_group("pedestrians"):
		if o is Pedestrian and o.global_position.distance_to(at) < 14.0 and (o as Pedestrian).state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE, Pedestrian.State.STAND] and (o as Pedestrian).climber == null:
			if o.global_position.distance_to(sys.player_pos()) < 20.0:
				sys.say("Passant", B.TOW_LINES[_rng.randi() % B.TOW_LINES.size()], o as Pedestrian)
			return


func _tick_strays() -> void:
	for i in range(strays.size() - 1, -1, -1):
		var o: Variant = strays[i]
		if not is_instance_valid(o):
			strays.remove_at(i)
			continue
		var at: Vector3 = (o as Node3D).global_position
		var d := at.distance_to(sys.player_pos())
		if d > B.FREE_AWAY * 2.0 or d > B.FREE_AWAY * 0.5 and not sys.in_view(at):
			strays.remove_at(i)
			sys.staff.give(o)


# ------------------------------------------------------------------------------------------------------ Was vor den Türen stehen bleibt

func shop_list() -> Array:
	if _shops.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shops.json"))
		_shops = (d as Dictionary)["shops"] if d is Dictionary else []
	return _shops


func leave_parcel(box: MeshInstance3D, _inside: Vector3) -> void:
	var p := LeftParcel.new()
	p.service = self
	box.add_child(p)
	_keep(box, "parcel", B.PARCELS_MAX)


func leave_cage(cage: MeshInstance3D) -> void:
	_keep(cage, "cage", B.CAGES_MAX)
	WalkBlocks.put("betrieb_%d" % cage.get_instance_id(), [WalkBlocks.from_box(cage.global_transform, cage.mesh.get_aabb())])


func _keep(n: Node3D, kind: String, most: int) -> void:
	left_things.append({"node": n, "kind": kind, "t": GameState.abs_hour()})
	var same := left_things.filter(func(e: Dictionary) -> bool: return e["kind"] == kind)
	if same.size() > most:
		_take_in(same[0])


func _take_in(e: Dictionary) -> void:
	left_things.erase(e)
	if is_instance_valid(e["node"]):
		WalkBlocks.drop("betrieb_%d" % (e["node"] as Node).get_instance_id())
		(e["node"] as Node).queue_free()


func _tick_left() -> void:
	for e: Dictionary in left_things.duplicate():
		if not is_instance_valid(e["node"]):
			left_things.erase(e)
		elif (GameState.abs_hour() - float(e["t"])) * 60.0 > B.INSIDE_AFTER and not sys.in_view((e["node"] as Node3D).global_position):
			_take_in(e)


## Ein Paket vor einer Haustür: Taste E nimmt es mit.
class LeftParcel extends StaticBody3D:
	var service: Node

	func _ready() -> void:
		collision_layer = 8
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(0.5, 0.45, 0.5)
		cs.shape = b
		cs.position.y = 0.2
		add_child(cs)

	func interact_hint(_player: Node) -> String:
		return "E  Paket mitnehmen"

	func interact(_player: Node) -> void:
		var cash := randi_range(B.PARCEL_CASH.x, B.PARCEL_CASH.y)
		GameState.add_dirty(float(cash))
		Events.send("parcel_stolen", {"at": global_position, "cash": cash})
		service.sys.play("paket", global_position, -2.0, 20.0)
		get_parent().queue_free()


# ------------------------------------------------------------------------------------------------------ Geleerte Tonnen

## Diese Tonne ist leer: Statt der vollen steht ab jetzt eine zugeklappte da, bis Mitternacht.
func bin_emptied(c: Vector2i, id: String, xf: Transform3D) -> void:
	if not emptied.has(c):
		emptied[c] = {}
	emptied[c][id] = xf
	stats["bins"] += 1
	_show_cell(c)


func _chunks() -> FindsChunks:
	var f := sys.other("finds")
	return f.get("chunks") if f != null else null


func _cell_ready(c: Vector2i) -> void:
	var ch := _chunks()
	if ch == null or not ch.cells.has(c):
		return
	# Straßen, durch die der Wagen heute schon war, ohne dass jemand zusah
	if GameState.hour >= B.FULL_AFTER and GameState.day == ch.day:
		for m: Dictionary in ch.cells[c]["standing"]:
			if String(m["key"]).begins_with("bin_full") and not m["gone"] and is_due(ch, m["xf"].origin):
				if not emptied.has(c):
					emptied[c] = {}
				emptied[c][m["id"]] = m["xf"]
	if not emptied.has(c):
		return
	for m: Dictionary in ch.cells[c]["standing"]:
		if (emptied[c] as Dictionary).has(m["id"]) and not m["gone"]:
			ch.hide_item(c, m)
	_show_cell(c)


## Steht diese Tonne heute zur Abfuhr am Bordstein (und nicht die ganze Woche an der Hauswand)?
func is_due(ch: FindsChunks, at: Vector3) -> bool:
	if ch.plan.collection(at, ch.weekday) != 2:
		return false
	for q: Array in ch.plan.ground.curbs.get(FindsGround.cell_of(at), []):
		if Vector2(q[0].x - at.x, q[0].z - at.z).length() < 1.6:
			return true
	return false


func _cell_freed(c: Vector2i) -> void:
	var n := get_node_or_null("Leer_%d_%d" % [c.x, c.y])
	if n != null:
		n.name = "Weg"
		n.queue_free()
	WalkBlocks.drop("betrieb%s" % c)


func _show_cell(c: Vector2i) -> void:
	_cell_freed(c)
	var ch := _chunks()
	var list: Dictionary = emptied.get(c, {})
	if ch == null or list.is_empty() or not ch.cells.has(c):
		return
	var by_sort := {}
	for m: Dictionary in ch.cells[c]["standing"]:
		if list.has(m["id"]):
			var key := "bin_shut" + String(m["key"]).right(1)
			if not by_sort.has(key):
				by_sort[key] = []
			by_sort[key].append(list[m["id"]])
	var root := Node3D.new()
	root.name = "Leer_%d_%d" % [c.x, c.y]
	add_child(root)
	var blocks: Array = []
	for key: String in by_sort:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = FindsModels.mesh_of(key)
		mm.instance_count = by_sort[key].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, by_sort[key][i])
			blocks.append(WalkBlocks.from_box(by_sort[key][i], FindsModels.parts[key]["aabb"]))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = 85.0
		root.add_child(mi)
	WalkBlocks.put("betrieb%s" % c, blocks)


# ------------------------------------------------------------------------------------------------------ Neues Spiel, Spielstand, Testmenü

func clear() -> void:
	for r in rounds:
		r.over()
		r.fire_all()
		for n: String in r.rigs:
			if is_instance_valid(r.rigs[n]):
				(r.rigs[n] as Node).queue_free()
		if traffic != null and traffic.sim != null:
			traffic.sim.remove_vehicle(r.v, "clear")
	rounds.clear()
	for e: Dictionary in left_things.duplicate():
		_take_in(e)
	for o: Variant in strays:
		if is_instance_valid(o):
			sys.staff.give(o)
	strays.clear()
	for c in emptied.keys():
		_cell_freed(c)
	emptied.clear()
	_pending = {}
	for e: Dictionary in towed:
		Rows.put_back(e["body"])
	towed.clear()
	done.clear()
	_next.clear()
	_day = -1


func load_state(_d: Dictionary) -> void:
	clear()


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Betrieb", "Müllabfuhr kommt jetzt", func() -> String:
		var f := sys.other("finds")
		if f == null:
			return "Dafür braucht es das Kleinleben"
		f.show_collection_day()
		get_tree().create_timer(2.5).timeout.connect(func() -> void: send("garbage", true))
		return "Die Tonnen stehen draußen, der Wagen kommt gleich")
	for e: Array in [["parcel", "Paketbote kommt"], ["cargo", "Lieferung für einen Laden"], ["sweeper", "Kehrmaschine kommt"], ["tow", "Abschleppwagen kommt"], ["away", "Jemand parkt aus"], ["home", "Jemand parkt ein"], ["errand", "Zweite Reihe: „Bin sofort wieder da“"]]:
		add.call("Betrieb", e[1], func() -> String: return "Unterwegs" if send(e[0], true) else "Hier in der Nähe geht das gerade nicht")

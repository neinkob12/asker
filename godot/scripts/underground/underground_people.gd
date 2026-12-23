class_name UndergroundPeople
extends Node
## Leute in der Station: Einige warten auf dem Bahnsteig, andere kommen von der Straße herunter oder gehen hinauf, über Rolltreppen und
## feste Treppen, dazu jemand im Kiosk. Sie laufen eigene Wege (`Pedestrian.walk_path`), die aus den Punkten der Station gebaut sind.
## Wer erschrickt, getroffen wird oder flieht, ist ab da ein gewöhnlicher Passant (Wegenetz unten: data/underground/<name>_nav.res).

const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
const MAX := 11
const BY_HOUR := [[0.0, 4], [5.0, 6], [7.0, 11], [10.0, 8], [16.0, 11], [20.0, 7], [23.0, 5]]
const ABOVE := 3                          # so viele sind unten, solange der Spieler oben ist
const WAIT := Vector2(35.0, 130.0)
const LANE := 3.42                        # Gehlinie neben den Treppenblöcken
const LEG := 22.0                         # so lang ist ein Wegstück höchstens (ein Auftrag der Figur endet nach 30 s)
const KEEP_AWAY := 14.0                   # so weit vom Spieler darf unten jemand neu erscheinen, wenn er dort nicht hinsieht

var station: UndergroundStation
var game: Node
var recs: Array = []                      # {ped, mode: wait|down|up, legs, spot, t}
var clerk: Pedestrian
var enabled := true
var stats := {"spawned": 0, "down": 0, "up": 0, "freed": 0, "escalator": 0}
var _rng := RandomNumberGenerator.new()
var _seed := 0
var _refill := 0.0
var _graph := {}


func build(st: UndergroundStation, g: Node) -> void:
	station = st
	game = g
	_rng.seed = 62620
	enabled = String(game.args.get("passengers", "1")) != "0"
	for l: Array in st.data["links"]:
		for k in 2:
			if not _graph.has(l[k]):
				_graph[l[k]] = []
			_graph[l[k]].append(l[1 - k])
	if enabled:
		FigureReserve.register(game, "ubahn", self, 4, 62000)


func _node(n: String) -> Vector3:
	return UndergroundStation.vec(station.data["nodes"][n])


func _path_between(a: String, b: String) -> Array:
	var from := {a: ""}
	var todo := [a]
	while not todo.is_empty():
		var n: String = todo.pop_front()
		if n == b:
			break
		for m: String in _graph[n]:
			if not from.has(m):
				from[m] = n
				todo.append(m)
	var out: Array = []
	var k := b
	while k != "":
		out.push_front(_node(k))
		k = from[k]
	return out


## Ganzer Weg von einem Eingang (0 Bonner Straße, 1 Merowingerstraße) zu einem Platz am Bahnsteig; `up` dreht ihn um.
func route(entry: int, spot: Vector3, side: float, up: bool) -> PackedVector3Array:
	var l := station.local(spot)
	var bank := 0 if absf(station.local(UndergroundStation.vec(station.data["banks"][0]["foot"])).x - l.x) \
			< absf(station.local(UndergroundStation.vec(station.data["banks"][1]["foot"])).x - l.x) else 1
	var b: Dictionary = station.data["banks"][bank]
	var stair: Dictionary = station.data["stairs"][entry]
	var top := UndergroundStation.vec(stair["top"])
	var pts: Array = [top, UndergroundStation.vec(stair["mid"]), UndergroundStation.vec(stair["foot"])]
	pts.append_array(_path_between("passA" if entry == 0 else "passB", "midW" if side > 0.0 else "midE"))
	var btop := station.local(UndergroundStation.vec(b["top"]))
	var bfoot := station.local(UndergroundStation.vec(b["foot"]))
	pts.append(station.at(btop.x, btop.y, 0.0))
	# Rolltreppe in Laufrichtung, manchmal die feste Treppe
	if _rng.randf() < 0.75:
		for e: Dictionary in station.data["escalators"]:
			var et := UndergroundStation.vec(e["top"])
			var eb := UndergroundStation.vec(e["bottom"])
			# Zu diesem Block gehört, was in dieselbe Richtung hinunterführt. Oben liegen beide Blöcke nur vier Meter auseinander: Nach dem
			# Abstand allein nahm jeder Dritte die Rolltreppe des anderen Blocks und wollte dann durch die Wand (Auftrag 63).
			if bool(e["down"]) == (not up) and signf(station.local(eb).x - station.local(et).x) == signf(bfoot.x - btop.x):
				var d := UndergroundStation.vec(e["dir"])
				pts.append(et - d * 1.5)
				pts.append(et - d * 0.2)
				pts.append(eb + d * 0.2)
				pts.append(eb + d * 1.6)
				stats["escalator"] += 1
				break
	else:
		pts.append(UndergroundStation.vec(b["stair_top"]))
		pts.append(UndergroundStation.vec(b["stair_foot"]))
	pts.append(station.at(bfoot.x, bfoot.y, signf(side) * 0.8))
	pts.append(station.at(bfoot.x + signf(bfoot.x - btop.x) * 0.9, bfoot.y, signf(side) * LANE))
	pts.append(station.at(l.x, bfoot.y, signf(side) * LANE))
	pts.append(spot)
	if up:
		pts.reverse()
	return PackedVector3Array(pts)


## In Stücke teilen, die eine Figur in einem Auftrag schafft; der erste Punkt fällt weg, wenn sie schon dort steht.
static func legs_of(pts: PackedVector3Array) -> Array:
	var fine := PackedVector3Array([pts[0]])
	for i in range(1, pts.size()):
		var n := ceili(pts[i - 1].distance_to(pts[i]) / 6.0)
		for k in range(1, n + 1):
			fine.append(pts[i - 1].lerp(pts[i], float(k) / float(n)))
	var out: Array = []
	var leg := PackedVector3Array()
	var sum := 0.0
	for i in range(1, fine.size()):
		leg.append(fine[i])
		sum += fine[i - 1].distance_to(fine[i])
		if sum > LEG:
			out.append(leg)
			leg = PackedVector3Array()
			sum = 0.0
	if not leg.is_empty():
		out.append(leg)
	return out


func _want() -> int:
	var n := 4
	for row: Array in BY_HOUR:
		if GameState.hour >= float(row[0]):
			n = int(row[1])
	return n


func _free_spot() -> Array:
	var free: Array = []
	for s: Array in station.data["wait_spots"]:
		var p := UndergroundStation.vec(s)
		var ok := true
		for r: Dictionary in recs:
			if (r["spot"] as Vector3).distance_to(p) < 1.2:
				ok = false
		if ok:
			free.append([p, float(s[3])])
	return free[_rng.randi() % free.size()] if not free.is_empty() else []


func _hidden(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return true
	var d := cam.global_position.distance_to(p)
	if WorldDepth.is_below(cam.global_position) != WorldDepth.is_below(p):
		return d > 9.0
	return d > KEEP_AWAY and (d > 60.0 or not cam.is_position_in_frustum(p + Vector3(0, 1, 0)))


func _make(pos: Vector3) -> Pedestrian:
	var ped: Pedestrian = FigureReserve.civilian(game, "ubahn", self, 62000 + _seed, pos + Vector3(0, 0.05, 0))
	_seed += 1
	ped.set_meta("underground", true)
	stats["spawned"] += 1
	return ped


func _start_leg(r: Dictionary) -> void:
	var legs: Array = r["legs"]
	if legs.is_empty():
		return
	r["leg"] = legs.pop_front()
	(r["ped"] as Pedestrian).walk_path(r["leg"], float(r["speed"]))
	r["t"] = 0.0


## Ein Auftrag endet nach 30 Sekunden von selbst, auch mitten auf der Treppe (wenn unten jemand im Weg stand). Dann geht es auf demselben
## Stück weiter; vorher galt die Person als angekommen und wartete auf der Treppe (Auftrag 63).
func _resume_leg(r: Dictionary) -> bool:
	var ped: Pedestrian = r["ped"]
	var leg: PackedVector3Array = r.get("leg", PackedVector3Array())
	if ped.path_i >= leg.size() or leg[leg.size() - 1].distance_to(ped.global_position) < 1.0:
		return false
	r["leg"] = leg.slice(ped.path_i)
	ped.walk_path(r["leg"], float(r["speed"]))
	return true


## Jemanden losschicken. `how`: "wait" steht schon da, "down" kommt von der Straße, "up" war gerade am Bahnsteig.
func add(how: String, force := false) -> Dictionary:
	var s := _free_spot()
	if s.is_empty():
		return {}
	var spot: Vector3 = s[0]
	var entry := _rng.randi_range(0, 1)
	var pts := route(entry, spot, s[1], how == "up")
	var start := spot if how == "wait" else pts[0]
	if not force and not _hidden(start):
		return {}
	var ped := _make(start)
	var r := {"ped": ped, "mode": how, "spot": spot, "side": s[1], "legs": [], "t": 0.0, "speed": _rng.randf_range(1.25, 1.65), "stay": _rng.randf_range(WAIT.x, WAIT.y), "last": start, "stuck": 0.0}
	recs.append(r)
	if how == "wait":
		_wait(r)
	else:
		r["legs"] = legs_of(pts)
		_start_leg(r)
	return r


func _wait(r: Dictionary) -> void:
	var ped: Pedestrian = r["ped"]
	r["mode"] = "wait"
	r["t"] = 0.0
	var yaw := ped.yaw_to(r["spot"] + (station.at(0, 0, 1.0) - station.at(0, 0, 0.0)) * float(r["side"]) * 4.0)
	ped.stand_still(false)
	ped.look_yaw = yaw
	ped.stand_yaw = yaw
	ped.begin_act("phone" if _rng.randf() < 0.55 else "look")


func _release(r: Dictionary) -> void:
	var ped: Pedestrian = r["ped"]
	if is_instance_valid(ped):
		ped.set_meta("loose", true)
	stats["freed"] += 1


func tick(delta: float, active: bool) -> void:
	if not enabled:
		return
	for i in range(recs.size() - 1, -1, -1):
		var r: Dictionary = recs[i]
		if not is_instance_valid(r["ped"]):
			recs.remove_at(i)
			continue
		var ped: Pedestrian = r["ped"]
		r["t"] = float(r["t"]) + delta
		if not active:
			if _hidden(ped.global_position):
				ped.queue_free()
				recs.remove_at(i)
			continue
		if r["mode"] == "gone":
			if _hidden(ped.global_position) or float(r["t"]) > 240.0:
				ped.queue_free()
				recs.remove_at(i)
			continue
		if not (ped.state in [Pedestrian.State.ORDER, Pedestrian.State.STAND, Pedestrian.State.PAUSE, Pedestrian.State.WANDER]):
			r["mode"] = "gone"                     # Schreck, Treffer, Flucht: ab jetzt frei; weg, wenn niemand hinsieht
			r["t"] = 0.0
			_release(r)
			continue
		if r["mode"] == "wait":
			if float(r["t"]) > float(r["stay"]):
				r["mode"] = "up"
				r["legs"] = legs_of(route(_rng.randi_range(0, 1), r["spot"], r["side"], true))
				_start_leg(r)
			elif ped.state == Pedestrian.State.WANDER:      # Weg oder Handgriff zu Ende: nicht losschlendern, weiter warten
				var waited := float(r["t"])
				_wait(r)
				r["t"] = waited
			continue
		if ped.state != Pedestrian.State.ORDER:
			if _resume_leg(r):
				pass
			elif (r["legs"] as Array).is_empty():
				if r["mode"] == "down":
					stats["down"] += 1
					_wait(r)
				else:
					stats["up"] += 1
					r["mode"] = "gone"             # oben angekommen: geht in der Stadt auf
					r["t"] = 0.0
					ped.state = Pedestrian.State.PAUSE
			else:
				_start_leg(r)
		else:
			# Kommt jemand nicht weiter (steht im Weg), nimmt er nach ein paar Sekunden den nächsten Abschnitt neu auf
			if ped.global_position.distance_to(r["last"]) < 0.25:
				r["stuck"] = float(r["stuck"]) + delta
			else:
				r["stuck"] = 0.0
				r["last"] = ped.global_position
			if float(r["stuck"]) > 6.0:
				r["mode"] = "gone"
				r["t"] = 0.0
				_release(r)
	if not active:
		if clerk != null and is_instance_valid(clerk) and _hidden(clerk.global_position):
			clerk.queue_free()
			clerk = null
		return
	if clerk == null or not is_instance_valid(clerk):
		var kd: Dictionary = station.data["kiosk"]
		var at := UndergroundStation.vec(kd["seller"])
		if _hidden(at):
			clerk = _make(at)
			clerk.stand_still(false)
			clerk.look_yaw = clerk.yaw_to(UndergroundStation.vec(kd["stand"]))
			clerk.stand_yaw = clerk.look_yaw
			clerk.rotation.y = clerk.look_yaw
	_refill -= delta
	if _refill > 0.0:
		return
	_refill = 0.15 if recs.size() < 3 else 1.6
	var here := 0
	for r: Dictionary in recs:
		if r["mode"] != "gone":
			here += 1
	var cam := get_viewport().get_camera_3d()
	var below := cam != null and WorldDepth.is_below(cam.global_position)
	# Solange der Spieler oben ist, reichen ein paar: Sie kosten Rechenzeit, und unten füllt es sich, bevor er am Bahnsteig ist
	if here < (mini(_want(), MAX) if below else ABOVE) and recs.size() < MAX + 4:
		add("wait" if not below or _rng.randf() < 0.35 else ("down" if _rng.randf() < 0.7 else "up"))

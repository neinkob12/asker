class_name TrafficPursuit
extends RefCounted
## Vorbeifahren, Rettungsgasse und Entklemmen im Verkehr (Auftrag 56, Strang `verfolgung`). Gehört einer `TrafficSim` und rechnet nur mit
## deren Daten. Drei Dinge:
##   1. **Seitenplan** (`plan`): Für ein Fahrzeug, das nicht einfach in der Spur bleiben soll (Einsatzfahrzeug, oder ein Auto hinter einem
##      Hindernis, das nicht wegfährt), wird alle `PLAN_EVERY` Sekunden der seitliche Versatz gesucht, auf dem es am weitesten frei fahren
##      kann. Alles in der Nähe (Fahrzeuge mit ihrem Tempo vorausgerechnet, Hindernisse) wird dazu einmal auf den Weg projiziert.
##   2. **Weg neu** (`reroute`, `begin_turn`): neues Ziel mitten in der Fahrt, Wenden auf Straßen mit Gegenspur.
##   3. **Wächter** (`watch_emergency`, `watch_civil`): Wer steht, setzt zurück, wendet, nimmt einen anderen Weg; hilft nichts, meldet
##      sich das Einsatzfahrzeug als angekommen (die Beamten laufen den Rest).
## Die Grundregel der Simulation bleibt: Bewegt wird nur, wenn die neue Standfläche frei ist (`TrafficSim._move`).

const B := preload("res://scripts/life/traffic/traffic_balance.gd")

var sim                                   # TrafficSim (ohne Typ: die Klassen verweisen sonst im Kreis aufeinander)
var net: TrafficNet
var _opp := PackedInt32Array()            # je Spur die Gegenspur (-1: keine, -2: noch nicht gesucht)
var _parked_near := false                 # Ergebnis von `_park_side`: Steht dort schon ein Einsatzwagen?
var intruders: Array = []                 # Fahrzeuge auf der Gegenspur: {pos, dir, hl, hw, id}, je Schritt neu


func setup(owner_sim: Object) -> void:
	sim = owner_sim
	net = sim.net
	_opp.resize(net.count)
	_opp.fill(-2)


# ====================================================================================================== Platz auf der Straße

## Die Gegenspur einer Straße mit zwei Richtungen (gleicher Name, vertauschte Enden) oder -1.
func opposite(lane: int) -> int:
	if _opp[lane] != -2:
		return _opp[lane]
	_opp[lane] = -1
	if net.is_arc[lane] or net.oneway[lane]:
		return -1
	var a := net.pos_at(lane, 0.0)
	var b := net.pos_at(lane, net.length[lane])
	var best := net.strip[lane] * 1.6 + 6.0
	for o in net.road_lanes():
		if o == lane or net.oneway[o] or net.lane_name[o] != net.lane_name[lane]:
			continue
		var d := net.pos_at(o, 0.0).distance_to(b) + net.pos_at(o, net.length[o]).distance_to(a)
		if d < best * 2.0 and absf(net.length[o] - net.length[lane]) < 12.0:
			best = d * 0.5
			_opp[lane] = o
	return _opp[lane]


## Seitlicher Spielraum (links negativ, rechts positiv) der Fahrzeugmitte auf der Spur `lane`. `over`: so weit darf es über die Kante
## (Bordstein, Gleisbett) hinaus; `cross`: die Gegenspur zählt mit.
func lat_range(v: TrafficVeh, lane: int, over: float, cross: bool) -> Vector2:
	var half := maxf(net.strip[lane] * 0.5 - v.hw - 0.08, 0.0) + (over if net.roomy[lane] or net.is_arc[lane] else 0.0)
	var left := -half
	if cross and not net.is_arc[lane] and opposite(lane) >= 0:
		left = -(net.strip[lane] + half)
	return Vector2(left, half)


## Passt ein Einsatzfahrzeug auf dieser Spur an `v` vorbei, wenn es rechts heranfährt?
func can_be_passed(v: TrafficVeh, lane: int) -> bool:
	if net.is_arc[lane] or v.in_zone:
		return false
	var width := net.strip[lane] + B.EM_KERB
	if opposite(lane) >= 0:
		width += net.strip[lane]
	return width >= 2.0 * v.hw + 2.0 + B.PASS_SIDE * 2.0


# ====================================================================================================== Seitenplan

## Sucht den besten Versatz für `v`: {lat, free, blocker} mit `free` = Meter bis zum ersten Hindernis auf diesem Versatz (höchstens
## `reach`). `prefer` ist der Versatz, zu dem es bei gleicher Freiheit neigt (0 = Spurmitte).
func plan(v: TrafficVeh, reach: float, over: float, cross: bool, prefer := 0.0, only := false) -> Dictionary:
	var near: Array = []
	var r := reach + v.hl + 8.0
	for o: TrafficVeh in sim.vehicles:
		if o != v and o.pos.distance_squared_to(v.pos) < r * r:
			near.append([o.pos, o.dir, o.hl, o.hw, o.speed, o])
	for o: Dictionary in sim.obstacles:
		if (o["pos"] as Vector2).distance_squared_to(v.pos) < r * r:
			near.append([o["pos"], o["dir"], float(o["hl"]), float(o["hw"]), 0.0, null])
	# Weg vor dem Fahrzeug in Proben; je Probe die gesperrten Bereiche quer zur Fahrt
	var n := int(ceil(reach / B.PLAN_STEP))
	var blocked: Array = []
	var ranges: Array = []
	var ref := maxf(v.speed, 5.0)
	var j := v.ri
	var last := v.route.size() - 1
	for k in range(0, n + 1):
		var d := float(k) * B.PLAN_STEP
		var p := v.rs + d
		while j < last and p >= v.rstart[j + 1]:
			j += 1
		var lane: int = v.route[j]
		var s := clampf(p - v.rstart[j], 0.0, net.length[lane])
		var pp := net.pos_at(lane, s)
		var dd := net.dir_at(lane, s)
		var rr := TrafficNet.right_of(dd)
		var list: Array = []
		var t := minf(d / ref, 2.5)
		for o in near:
			var op: Vector2 = o[0]
			var od: Vector2 = o[1]
			if o[4] != 0.0:
				op += od * float(o[4]) * t
			var rel := op - pp
			var ca := absf(od.dot(dd))
			var sa := absf(od.dot(rr))
			if absf(rel.dot(dd)) > v.hl + float(o[2]) * ca + float(o[3]) * sa + 0.15:
				continue
			var side := float(o[2]) * sa + float(o[3]) * ca + v.hw + (B.PASS_SIDE if float(o[2]) > 0.6 else B.PASS_SIDE_PERSON)
			var m := rel.dot(rr)
			list.append([m - side, m + side, o[5]])
		blocked.append(list)
		ranges.append(lat_range(v, lane, over, cross))
	# Kandidaten: die Spurmitte, der jetzige Versatz und ein Raster über den Spielraum
	var lo: float = (ranges[0] as Vector2).x
	var hi: float = (ranges[0] as Vector2).y
	for rg: Vector2 in ranges:
		lo = minf(lo, rg.x)
		hi = maxf(hi, rg.y)
	var cands: Array = [0.0, v.lat, prefer]
	var c := lo
	while c < hi + 0.01:
		cands.append(c)
		c += 0.4
	cands.append(hi)
	if only:
		cands = [prefer]
	var best := {"lat": 0.0, "free": -1.0, "blocker": null}
	var steep := slope(v)
	var best_score := -INF
	for cand: float in cands:
		if cand < lo - 0.01 or cand > hi + 0.01:
			continue
		var free := reach
		var who: Variant = null
		for k in range(0, n + 1):
			var d := float(k) * B.PLAN_STEP
			var rg: Vector2 = ranges[k]
			var lat := move_toward(v.lat, clampf(cand, rg.x, rg.y), d * steep)
			var hit := false
			for b in blocked[k]:
				if lat > float(b[0]) and lat < float(b[1]):
					# steht es schon jetzt daneben, zählt nur, was es näher heranführt
					if k == 0:
						continue
					hit = true
					who = b[2]
					break
			if hit:
				free = maxf(d - B.PLAN_STEP, 0.0)
				break
		var half := maxf(net.strip[v.lane] * 0.5 - v.hw, 0.0) + B.EM_KERB
		var score := free - 0.5 * absf(cand - prefer) - 0.8 * absf(cand - v.lat_goal) - (2.5 if cand < -half - 0.3 else 0.0)
		if score > best_score:
			best_score = score
			best = {"lat": cand, "free": free, "blocker": who}
	return best


## Seitlicher Weg je Meter Fahrt: langsam mit vollem Einschlag, schnell flacher.
static func slope(v: TrafficVeh) -> float:
	return B.PLAN_SLOPE_SLOW if absf(v.speed) < 3.0 else B.PLAN_SLOPE


## Seitenplan eines Einsatzfahrzeugs auffrischen (`lat_goal`, `plan_free`).
func steer_emergency(v: TrafficVeh, dt: float) -> void:
	v.plan_left -= dt
	if v.plan_left > 0.0:
		v.plan_free = maxf(v.plan_free - v.speed * dt, 0.0)
		return
	v.plan_left = B.PLAN_EVERY
	var reach := clampf(v.speed * v.speed / (2.0 * v.comfort) + 14.0, 16.0, B.PLAN_REACH_MAX)
	if v.target_rs >= 0.0 and v.target_rs - v.rs < B.PARK_FROM and not net.is_arc[v.lane]:
		# am Einsatzort an den Rand, damit die Straße frei bleibt; hinter dem, der schon dort steht, in dieselbe Reihe
		var edge := _park_side(v)
		var reach_p := maxf(v.target_rs - v.rs, 6.0)
		var pk := plan(v, reach_p, B.EM_KERB, false, edge, true)
		if not _parked_near and float(pk["free"]) < reach_p - 1.0 and pk["blocker"] != null:
			var pk2 := plan(v, reach_p, B.EM_KERB, false, -edge, true)       # rechts stehen die, die Platz machen: dann links (nie links neben das Auto des Spielers)
			if float(pk2["free"]) > float(pk["free"]) + 1.0:
				pk = pk2
				edge = -edge
		if float(pk["free"]) > 3.0:
			v.lat_goal = pk["lat"]
			v.plan_free = pk["free"]
			v.plan_blocker = pk["blocker"]
			return
		if pk["blocker"] == null and float(pk["free"]) < reach_p - 1.0:
			v.target_rs = minf(v.target_rs, v.rs + maxf(float(pk["free"]) - 1.0, 0.5))      # das Auto des Spielers: dahinter halten
			v.lat_goal = pk["lat"]
			v.plan_free = pk["free"]
			return
		if absf(v.lat - edge) < 0.35:
			v.plan_free = 0.0                  # steht schon in der Reihe hinter dem Nächsten: hier halten (`_drive` meldet die Ankunft)
			v.target_rs = minf(v.target_rs, v.rs + 0.5)
			return
	var prefer := 0.0
	var pl := plan(v, reach, B.EM_KERB, true, prefer)
	v.lat_goal = pl["lat"]
	v.plan_free = pl["free"]
	v.plan_blocker = pl["blocker"]


## Rand, an dem ein Einsatzfahrzeug hält: rechts, oder dort, wo in der Nähe schon eines steht (nie eine Straße von beiden Seiten zustellen).
func _park_side(v: TrafficVeh) -> float:
	var rg := lat_range(v, v.lane, B.EM_KERB, false)
	_parked_near = false
	for o: TrafficVeh in sim.lane_veh[v.lane]:
		if o != v and o.arrived and absf(o.s - v.s) < 45.0:
			_parked_near = true
			return rg.x if o.lat < -0.3 else rg.y
	return rg.y


## Ein ziviles Fahrzeug steht hinter etwas, das nicht wegfährt: einen Weg daran vorbei suchen. Gibt true zurück, solange es vorbeifährt.
func steer_civil(v: TrafficVeh, dt: float) -> bool:
	v.plan_left -= dt
	if v.plan_left > 0.0:
		v.plan_free = maxf(v.plan_free - v.speed * dt, 0.0)
		return v.passing
	v.plan_left = B.PLAN_EVERY * 1.5
	var cross := opposite(v.lane) >= 0 and _oncoming_clear(v)
	if v.passing and v.lat < -0.8:
		cross = true                       # schon drüben: nicht mitten im Vorbeifahren umplanen
	var home: float = sim.home_lat(v)
	var pl := plan(v, B.PASS_REACH, B.PASS_KERB if v.held_up < B.PASS_KERB_AFTER else B.PASS_KERB_LATE, cross, home)
	if not v.passing:
		if float(pl["free"]) < (4.0 if v.blocked_by != 0 else B.PASS_NEED + v.hl) or absf(float(pl["lat"]) - home) < 0.15:
			return false
		v.passing = true
		sim.stats["passed"] = int(sim.stats.get("passed", 0)) + 1
	v.lat_goal = pl["lat"]
	v.plan_free = pl["free"]
	v.plan_blocker = pl["blocker"]
	if absf(v.lat - home) < 0.12 and absf(v.lat_goal - home) < 0.12:
		v.passing = false                  # wieder in der Spurmitte und vor ihm ist frei
	return v.passing


## Kommt auf der Gegenspur jemand entgegen?
func _oncoming_clear(v: TrafficVeh) -> bool:
	var o := opposite(v.lane)
	if o < 0:
		return false
	for u: TrafficVeh in sim.vehicles:
		if u == v or u.speed < 0.3 or u.pos.distance_squared_to(v.pos) > B.PASS_ONCOMING * B.PASS_ONCOMING:
			continue
		var rel := u.pos - v.pos
		if rel.dot(v.dir) > 0.0 and u.dir.dot(v.dir) < -0.3 and absf(rel.dot(TrafficNet.right_of(v.dir))) < 9.0:
			return false
	return true


## Liegt `o` seitlich so weit weg, dass `v` daran vorbeikommt (auf dem geplanten Versatz)? Dann ist es kein Vordermann.
static func beside(v: TrafficVeh, o: TrafficVeh) -> bool:
	var need := v.hw + o.hw + 0.08
	return absf(o.lat - v.lat) > need and absf(o.lat - v.lat_goal) > need


## Fahrzeuge, die gerade auf der Gegenspur fahren, als Hindernisse für den Gegenverkehr (samt dem Stück, das sie noch brauchen).
func collect_intruders() -> void:
	intruders.clear()
	for v: TrafficVeh in sim.vehicles:
		if v.turn_t >= 0.0:
			intruders.append({"pos": v.pos, "dir": v.dir, "hl": v.hl + 1.0, "hw": v.hw, "id": v.id, "any": true})
		elif (v.passing or v.siren) and v.state == "drive" and v.lat < -(net.strip[v.lane] * 0.5):
			# Steht er selbst schon, zählt nur noch sein Körper: Sonst wartet ein Abbieger vor ihm und er auf den Abbieger (Auftrag 63)
			var need := 5.0 if v.still < 3.0 else 0.3
			intruders.append({"pos": v.pos + v.dir * need, "dir": v.dir, "hl": v.hl + need, "hw": v.hw, "id": v.id, "any": false})


## Bremst den Gegenverkehr vor einem, der auf seiner Spur entgegenkommt oder wendet: freies Tempo oder weniger.
func intruder_speed(v: TrafficVeh) -> float:
	var best := INF
	for it: Dictionary in intruders:
		if int(it["id"]) == v.id or (it["pos"] as Vector2).distance_squared_to(v.pos) > 1600.0:
			continue
		if not bool(it["any"]) and (it["dir"] as Vector2).dot(v.dir) > -0.3:
			continue
		var d := 1.0
		while d < 26.0:
			var p := v.rs + d
			var j := v.ri
			while j < v.route.size() - 1 and p >= v.rstart[j + 1]:
				j += 1
			var lane: int = v.route[j]
			var s := clampf(p - v.rstart[j], 0.0, net.length[lane])
			var dd := net.dir_at(lane, s)
			var pp := net.pos_at(lane, s) + TrafficNet.right_of(dd) * v.lat
			if TrafficSim.obb_gap(pp, dd, v.hl, v.hw + 0.15, it["pos"], it["dir"], it["hl"], it["hw"]) < 0.0:
				best = minf(best, d)
				break
			d += 1.5
	return INF if best == INF else TrafficSim._stop_speed(maxf(best - 1.5, 0.0), v.comfort)


# ====================================================================================================== Weg neu

## Straßenstelle [Spur, Stelle] am Punkt `target`. Bevorzugt Straßen, auf denen man neben dem stehenden Wagen noch vorbeikommt, und (mit
## `from` ≥ 0) die, die von dort aus schneller zu erreichen ist: Auf einer Straße mit Mittelstreifen liegt die falsche Seite oft gleich nah.
func place_near(target: Vector2, from := -1) -> Array:
	var best := [-1, 0.0]
	var best_score := INF
	var dist := PackedFloat32Array()
	if from >= 0:
		dist = net._paths_from(from)["dist"]
	for lane in net.lanes_near(target, 40.0):
		if from >= 0 and dist[lane] == INF:
			continue
		var ls := 0.0
		var ld := INF
		var s := minf(9.0, net.length[lane] * 0.5)
		var s_end := maxf(net.length[lane] - net.hold[lane] - 7.0, s + 0.1)
		while s < s_end:
			var here := net.pos_at(lane, s)
			var d := here.distance_to(target)
			for o: Dictionary in sim.obstacles:         # nicht genau neben das Auto des Spielers (die Straße wäre zu)
				if float(o["hl"]) > 1.0 and here.distance_squared_to(o["pos"]) < 72.0:
					d += 9.0
			if d < ld:
				ld = d
				ls = s
			s += 2.0
		if ld == INF:
			continue
		var score := ld * 3.0
		if net.strip[lane] < B.EM_STOP_WIDTH and opposite(lane) < 0:
			score += 25.0
		if net.length[lane] < 30.0 or net.ring[lane] >= 0:
			score += 30.0                       # kurze Stücke in Kreuzung und Kreisel: dort steht es allen im Weg
		if from >= 0:
			score += minf(dist[lane], 400.0) * 0.12
		if score < best_score:
			best_score = score
			best = [lane, ls]
	return best


## Kürzester Weg [Spur, Bogen, …] von `a` nach `b`, der die Spuren in `avoid` meidet; leer, wenn es keinen gibt.
func route_avoiding(a: int, b: int, avoid: Dictionary) -> Array[int]:
	if avoid.is_empty():
		return net.route(a, b)
	var dist := {a: 0.0}
	var via := {}
	var open: Array[int] = [a]
	while not open.is_empty():
		var bi := 0
		for k in open.size():
			if dist[open[k]] < dist[open[bi]]:
				bi = k
		var i := open[bi]
		open.remove_at(bi)
		if i == b:
			break
		for arc in net.next[i]:
			for t in net.next[arc]:
				if avoid.has(t):
					continue
				var nd: float = dist[i] + net.length[arc] + net.length[t]
				if nd < float(dist.get(t, INF)):
					dist[t] = nd
					via[t] = [i, arc]
					if not open.has(t):
						open.append(t)
	var out: Array[int] = []
	if a != b and not via.has(b):
		return out
	var x := b
	out.append(b)
	while x != a:
		var e: Array = via[x]
		out.push_front(int(e[1]))
		out.push_front(int(e[0]))
		x = e[0]
	return out


## Neuer Weg ab der nächsten Straßenspur zu [`lane`, `s`] (danach endet er) oder, mit `lane` < 0, zur nächsten Ausfahrt. Gibt false zurück,
## wenn es keinen gibt; dann bleibt der alte.
func reroute(v: TrafficVeh, lane: int, s: float, avoid := {}) -> bool:
	# erste Straßenspur, die noch frei gewählt werden darf: Wer in einem Bogen steckt (oder ihn schon berührt), fährt ihn zu Ende
	var k := v.ri
	while k < v.route.size() and net.is_arc[v.route[k]]:
		k += 1
	if k >= v.route.size():
		return false
	if k == v.ri and k + 1 < v.route.size() and v.front() > v.rstart[k + 1] - sim._hold_of(v, v.route[k]) - 0.1:
		k += 2
	if k >= v.route.size() or net.is_arc[v.route[k]]:
		return false
	var from: int = v.route[k]
	var tail: Array[int] = []
	if lane < 0:
		tail = exit_route(from)
	elif lane == from and (k > v.ri or s > v.s + 1.0):
		tail.append(from)
	elif lane == from:
		# das Ziel liegt auf derselben Spur hinter uns: einmal um den Block
		var best := INF
		for arc in net.next[from]:
			for t in net.next[arc]:
				if avoid.has(t):
					continue
				var back := net.dist_to(from)[t]
				if back < best:
					best = back
					tail.assign([from, arc])
					tail.append_array(net.route(t, from))
		if tail.is_empty():
			return false
	else:
		tail = route_avoiding(from, lane, avoid)
	if tail.is_empty():
		return false
	var out: Array[int] = []
	for i in range(v.ri, k):
		out.append(v.route[i])
	out.append_array(tail)
	_set_route(v, out, v.s)
	v.target_rs = -1.0
	if lane >= 0:
		var idx := v.route.size() - 1
		v.target_rs = v.rstart[idx] + s
	return true


## Weg von `lane` zur nächsten Ausfahrt aus dem Netz.
func exit_route(lane: int) -> Array[int]:
	var dist: PackedFloat32Array = net._paths_from(lane)["dist"]
	var best := -1
	for k in net.sinks:
		if dist[k] < INF and (best < 0 or dist[k] < dist[best]):
			best = k
	var out: Array[int] = []
	if best >= 0:
		out = net.route(lane, best)
	return out


## Tauscht den Weg eines Fahrzeugs aus: `out` beginnt mit seiner jetzigen Spur. Bögen, die es schon berührt, bleiben reserviert.
func _set_route(v: TrafficVeh, out: Array[int], s: float) -> void:
	var keep: Array[int] = []
	for j in v.granted:
		var nj := j - v.ri
		if j >= v.ri and nj < out.size() and out[nj] == v.route[j]:
			keep.append(nj)
		elif sim.users.has(v.route[j]):
			sim.users[v.route[j]].erase(v)
	v.granted = keep
	v.route = out
	sim._compute_rstart(v)
	v.ri = 0
	v.rs = s
	v.next_stop = 0
	v.hail_stop = -1.0                                     # der Halt galt für den alten Weg (Auftrag 66)
	v.wait = 0.0


# ====================================================================================================== Wenden

## Kann `v` hier auf die Gegenspur wenden?
func can_turn(v: TrafficVeh) -> bool:
	if v.turn_t >= 0.0 or net.is_arc[v.lane] or v.in_zone or v.kind == "bus" or v.hl > 3.2 or v.speed > 5.0:
		return false
	var o := opposite(v.lane)
	if o < 0:
		return false
	var s2 := _opposite_s(v, o)
	if s2 < v.hl + 2.0 or s2 > net.length[o] - v.hl - 3.0:
		return false
	if v.front() + B.TURN_AHEAD > v.rstart[v.ri] + net.length[v.lane]:
		return false
	var center := v.pos + v.dir * 3.0 + net.dir_at(o, s2).orthogonal() * 0.0
	for u: TrafficVeh in sim.vehicles:
		if u == v:
			continue
		var d := u.pos.distance_to(center)
		if d < u.hl + v.hl + 3.0 and absf((u.pos - v.pos).dot(v.dir)) < u.hl + v.hl + B.TURN_AHEAD and (u.pos - v.pos).dot(v.dir) > -v.hl:
			return false
		if u.lane == o and u.speed > 1.0 and u.s < s2 and s2 - u.s < 22.0:
			return false
	return true


func _opposite_s(v: TrafficVeh, o: int) -> float:
	var best := 0.0
	var bd := INF
	var s := 0.0
	while s <= net.length[o]:
		var d := net.pos_at(o, s).distance_squared_to(v.pos)
		if d < bd:
			bd = d
			best = s
		s += 1.0
	return best


## Wenden: das Fahrzeug fährt eine enge Schleife auf die Gegenspur (`tick_turn`), danach gilt der Weg zu [`lane`, `s`] bzw. zur Ausfahrt.
func begin_turn(v: TrafficVeh, lane := -1, s := 0.0) -> bool:
	if not can_turn(v):
		return false
	var o := opposite(v.lane)
	var s2 := _opposite_s(v, o)
	var tail: Array[int] = []
	if lane < 0:
		tail = exit_route(o)
	elif lane == o and s > s2 + 2.0:
		tail.append(o)
	elif lane != o:
		tail = net.route(o, lane)
	if tail.is_empty():
		return false
	for j in v.granted:
		if sim.users.has(v.route[j]):
			sim.users[v.route[j]].erase(v)
	v.granted.clear()
	v.turn_t = 0.0
	v.turn_wait = 0.0
	v.turn_from = [v.pos, v.dir]
	v.turn_to = [net.pos_at(o, s2), net.dir_at(o, s2)]
	v.turn_route = tail
	v.turn_s = s2
	v.turn_goal = s if lane >= 0 else -1.0
	v.speed = 0.0
	v.passing = false
	sim.stats["turns"] = int(sim.stats.get("turns", 0)) + 1
	return true


## Ein Schritt der Wendeschleife. Bewegt nur, wenn die neue Lage frei ist; am Ende ist das Fahrzeug auf der Gegenspur.
func tick_turn(v: TrafficVeh, dt: float) -> void:
	var a: Vector2 = v.turn_from[0]
	var ad: Vector2 = v.turn_from[1]
	var b: Vector2 = v.turn_to[0]
	var bd: Vector2 = v.turn_to[1]
	var k := B.TURN_AHEAD * 1.25
	var p1 := a + ad * k
	var p2 := b - bd * k
	var nt := minf(v.turn_t + dt / B.TURN_TIME, 1.0)
	var np := a.bezier_interpolate(p1, p2, b, nt)
	var der := a.bezier_derivative(p1, p2, b, nt)
	var nd := der.normalized() if der.length() > 0.05 else v.dir
	for o: TrafficVeh in sim.vehicles:
		if o == v or o.pos.distance_squared_to(np) > 400.0:
			continue
		var gn := TrafficSim.obb_gap(np, nd, v.hl, v.hw, o.pos, o.dir, o.hl, o.hw)
		if gn < 0.02 and gn < TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw, o.pos, o.dir, o.hl, o.hw) - 0.0005:
			v.speed = 0.0
			v.turn_wait += dt
			v.still += dt
			return
	v.speed = np.distance_to(v.pos) / dt
	v.still = 0.0
	v.pos = np
	v.dir = nd
	v.turn_t = nt
	if nt >= 1.0:
		v.turn_t = -1.0
		sim.lane_veh[v.lane].erase(v)
		var out: Array[int] = []
		out.assign(v.turn_route)
		v.lane = out[0]
		v.ri = 0
		_set_route(v, out, v.turn_s)
		v.s = v.turn_s
		sim.lane_veh[v.lane].append(v)
		v.lat = 0.0
		v.lat_goal = 0.0
		v.target_rs = v.rstart[v.route.size() - 1] + v.turn_goal if v.turn_goal >= 0.0 else -1.0
		v.speed = 4.0
		v.jam = 0.0


# ====================================================================================================== Wächter

## Ein Einsatzfahrzeug, das steht, obwohl es fahren will: zurücksetzen, anderer Weg oder wenden, zuletzt aussteigen lassen.
func watch_emergency(v: TrafficVeh, dt: float) -> void:
	if v.rev_left > 0.0:
		return
	if v.speed > 1.2:
		v.jam = maxf(v.jam - dt * 0.7, 0.0)
		if v.jam <= 0.0:
			v.jam_stage = 0
			v.jam_rounds = 0
		return
	if v.speed < 0.5:
		v.jam += dt
	if v.block_kind == "rail" and v.jam < B.EM_JAM_RAIL:
		return                                  # die Bahn kommt: kurz warten ist richtig
	if v.jam_stage == 0 and v.jam > B.EM_JAM_REVERSE:
		v.jam_stage = 1
		if v.plan_free < 6.0 and _room_behind(v) > 2.0:
			v.rev_left = minf(B.EM_REVERSE, _room_behind(v) - 0.6)
			sim.stats["em_reversed"] = int(sim.stats.get("em_reversed", 0)) + 1
	elif v.jam_stage == 1 and v.jam > B.EM_JAM_REROUTE:
		v.jam_stage = 2
		_other_way(v)
	elif v.jam_stage == 2 and v.jam > B.EM_JAM_LEAVE and not _may_leave(v):
		v.jam_stage = 0                         # auf dem Heimweg läuft niemand: von vorn versuchen
		v.jam = 0.5
		v.jam_rounds += 1
	elif v.jam_stage == 2 and v.jam > B.EM_JAM_LEAVE:
		v.jam_stage = 3
		sim.stats["em_on_foot"] = int(sim.stats.get("em_on_foot", 0)) + 1
		sim.arrive(v, true)


## Dürfen die Beamten hier aussteigen und laufen? Nah am Einsatzort überall außer im Gleis, weiter weg nicht in einer Kreuzung oder
## ihrer Mündung (dort sperrte der leere Wagen allen den Weg), ganz weit weg gar nicht.
## Hat er schon zweimal vergeblich zurückgesetzt und einen anderen Weg gesucht, gilt auch das Gleis nicht mehr als Grund: Er stand dort sonst
## zwei Minuten und verschwand dann samt Besatzung (`STUCK_REMOVE_NEAR`).
func _may_leave(v: TrafficVeh) -> bool:
	if v.target_rs < 0.0 or (v.in_zone and v.jam_rounds < 2):
		return false
	var d := minf(target_pos(v).distance_to(v.pos), v.goal.distance_to(v.pos) if v.goal.is_finite() else INF)
	if d < B.EM_FOOT_ANY or (v.jam_rounds >= 2 and d < B.EM_FOOT_LAST):
		return true
	if v.in_zone or d > B.EM_FOOT_MAX or net.is_arc[v.lane] or net.ring[v.lane] >= 0 or v.s < v.hl + 3.0:
		return false
	return v.front() < v.rstart[v.ri] + net.length[v.lane] - net.hold[v.lane] - 2.0


## Wo das Ziel eines Einsatzfahrzeugs liegt (ohne Ziel: wo es gerade ist).
func target_pos(v: TrafficVeh) -> Vector2:
	if v.target_rs < 0.0:
		return v.pos
	var j := v.route.size() - 1
	while j > 0 and v.rstart[j] > v.target_rs:
		j -= 1
	return net.pos_at(v.route[j], clampf(v.target_rs - v.rstart[j], 0.0, net.length[v.route[j]]))


func _other_way(v: TrafficVeh) -> void:
	var goal_lane := -1
	var goal_s := 0.0
	if v.target_rs >= 0.0:
		# Der Einsatzort liegt mitten auf dem Weg, dahinter geht er bis zu einer Ausfahrt weiter: Mit der letzten Spur als Ziel führe der
		# Wagen am Einsatz vorbei bis zum Kartenrand
		var at := v.route.size() - 1
		while at > 0 and v.rstart[at] > v.target_rs:
			at -= 1
		goal_lane = v.route[at]
		goal_s = v.target_rs - v.rstart[at]
	# Durch Einbahnstraßen kann das ein Kilometer sein: Dann lieber stehen bleiben, die Beamten laufen den Rest
	var most := v.target_rs - v.rs + B.EM_DETOUR
	var opp := opposite(v.lane)
	if (goal_lane < 0 or opp < 0 or float(net._paths_from(opp)["dist"][goal_lane]) < most) and begin_turn(v, goal_lane, goal_s):
		return
	# die nächste Spur meiden (dort klemmt es)
	var avoid := {}
	for k in range(v.ri + 1, mini(v.ri + 4, v.route.size())):
		if not net.is_arc[v.route[k]] and v.route[k] != goal_lane:
			avoid[v.route[k]] = true
	if goal_lane >= 0 and not avoid.is_empty():
		var way := 0.0
		for k in route_avoiding(net.next[v.lane][0] if net.is_arc[v.lane] else v.lane, goal_lane, avoid):
			way += net.length[k]
		if way > most:
			return
	if not avoid.is_empty() and reroute(v, goal_lane, goal_s, avoid):
		sim.stats["em_rerouted"] = int(sim.stats.get("em_rerouted", 0)) + 1


## Freier Weg hinter dem Fahrzeug auf seiner Spur (Meter), höchstens bis zum Spuranfang.
func _room_behind(v: TrafficVeh) -> float:
	if net.is_arc[v.lane]:
		return 0.0
	var room := v.s - v.hl - 0.4
	for o: TrafficVeh in sim.vehicles:
		if o == v or o.pos.distance_squared_to(v.pos) > 400.0:
			continue
		var rel := o.pos - v.pos
		var back := -rel.dot(v.dir)
		if back > 0.0 and absf(rel.dot(TrafficNet.right_of(v.dir))) < v.hw + o.hw + 0.2:
			room = minf(room, back - v.hl - o.hl)
	return room


## Rückwärts: ein kleines Stück auf der eigenen Spur, bis es hinten nicht weitergeht.
func reverse_step(v: TrafficVeh, dt: float) -> void:
	v.speed = -B.EM_REVERSE_SPEED
	v.lat_goal = v.lat
	if v.s - v.hl - B.EM_REVERSE_SPEED * dt < 0.3 or not sim._move(v, dt):
		v.rev_left = 0.0
		v.speed = 0.0
		v.plan_left = 0.0
		return
	v.rev_left -= B.EM_REVERSE_SPEED * dt
	if v.rev_left <= 0.0:
		v.speed = 0.0
		v.plan_left = 0.0


## Ein ziviles Fahrzeug steht lange: erst vorbei (das macht `steer_civil`), dann wenden.
func watch_civil(v: TrafficVeh) -> void:
	if v.stuck > B.CIVIL_TURN_AFTER and v.jam_stage == 0 and v.kind != "bus" and v.kind not in B.TWO_WHEELERS:
		v.jam_stage = 1
		begin_turn(v)
	elif v.stuck <= 0.0:
		v.jam_stage = 0

class_name TrafficNet
extends RefCounted
## Spurnetz des Verkehrs aus `data/lanes.json` (gebaut von `tools/build_lanes.py`): Spuren auf Straßen und Bögen über die
## Kreuzungen als Linienzüge in Godot-Koordinaten (Vector2: x, z), dazu Vorrang, Konflikte, Gleiszonen und Buslinien.
## Reine Daten ohne Szenenbaum, damit die Simulation ohne Spiel läuft.

const PATH := "res://data/lanes.json"

var ok := false
var half := 660.0                   # größte halbe Kante der Karte; die Fläche selbst steht in `area`
var area := Rect2()                 # Kartenfläche (x, z), Auftrag 56
var count := 0
var pts: Array = []                 # PackedVector2Array je Spur
var cum: Array = []                 # PackedFloat32Array: Bogenlänge je Punkt
var length := PackedFloat32Array()
var limit: Array = []               # PackedFloat32Array: erlaubtes Tempo je Meter (Krümmung)
var speed := PackedFloat32Array()   # Richtgeschwindigkeit der Straßenklasse
var bus_hold := PackedFloat32Array()  # zusätzlicher Abstand vor der Haltelinie für Busse
var hold := PackedFloat32Array()    # Haltelinie: so weit vor dem Spurende steht die Front
var bike_side := PackedFloat32Array()
var strip := PackedFloat32Array()
var is_arc: Array[bool] = []
var is_exit: Array[bool] = []
var is_entry: Array[bool] = []
var next: Array = []                # PackedInt32Array je Spur
var cls: Array[String] = []
var lane_name: Array[String] = []
var ring := PackedInt32Array()      # Kreisel-Nummer oder -1
var arc_ring := PackedInt32Array()  # bei Bögen: Kreisel, in den oder in dem sie führen
var prio := PackedInt32Array()      # Vorrang eines Bogens (Kreisel 10, Hauptstraße höher als Nebenstraße, Einfädeln 1)
var source := PackedInt32Array()    # Bogen: die Spur, aus der er kommt
var conflicts: Array = []           # PackedInt32Array je Bogen
var conflicts_big: Array = []       # PackedInt32Array je Bogen: Konflikte, wenn ein Bus beteiligt ist (lange Standfläche)
var yield_to: Array = []            # PackedInt32Array je Bogen: weicht diesen Bögen
var oneway: Array[bool] = []        # Straßenspur ohne Gegenverkehr (Auftrag 56); Bögen zählen als solche
var roomy: Array[bool] = []        # keine parkenden Autos am Rand: neben der Spur ist noch Platz (Auftrag 56)
var zones: Array = []               # je Spur Array von {s0, s1, crossings: [{track, t0, t1}]}
var sources: Array[int] = []        # Spuren, auf denen Fahrzeuge am Rand hereinkommen
var sinks: Array[int] = []          # Spuren, die aus dem Ausschnitt hinausführen
var buses: Array = []               # {id, dest, lanes, begin, stops, length, headway, offset}
var ring_length: Array = []
var tracks: Array = []              # PackedVector2Array je Gleis (Godot-Koordinaten)
var _dist_cache := {}
var _to_cache := {}
var _pred: Array = []               # je Spur: Straßenspuren, aus denen man hierher kommt (mit Bogen): Array[[Spur, Bogen]]
## Probepunkte auf allen Straßenspuren, alle `PROBE_STEP` Meter: damit findet man Spuren in der Nähe, ohne das ganze Netz abzutasten.
const PROBE_STEP := 12.0
const PROBE_CELL := 48.0
const NO_PROBES: Array = []
var _probe_cells := {}              # Feld -> Nummern der Probepunkte
var probe_pos := PackedVector2Array()
var probe_dir := PackedVector2Array()
var probe_lane := PackedInt32Array()
var probe_s := PackedFloat32Array()


func load_net(path := PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return false
	half = float(d["half"])
	var ar: Array = d.get("area", [-half, -half, half, half])
	area = Rect2(float(ar[0]), float(ar[1]), float(ar[2]) - float(ar[0]), float(ar[3]) - float(ar[1]))
	var lanes: Array = d["lanes"]
	count = lanes.size()
	length.resize(count)
	speed.resize(count)
	hold.resize(count)
	bus_hold.resize(count)
	bike_side.resize(count)
	strip.resize(count)
	ring.resize(count)
	arc_ring.resize(count)
	prio.resize(count)
	source.resize(count)
	for i in count:
		var l: Dictionary = lanes[i]
		var raw: Array = l["pts"]
		var pa := PackedVector2Array()
		var ca := PackedFloat32Array()
		var acc := 0.0
		for k in range(0, raw.size(), 2):
			var p := Vector2(float(raw[k]), float(raw[k + 1]))
			if k > 0:
				acc += p.distance_to(pa[pa.size() - 1])
			pa.append(p)
			ca.append(acc)
		pts.append(pa)
		cum.append(ca)
		length[i] = acc
		var lim := PackedFloat32Array()
		for v in l["limit"]:
			lim.append(float(v))
		limit.append(lim)
		speed[i] = float(l["speed"])
		hold[i] = float(l["hold"])
		bus_hold[i] = float(l.get("bus_hold", 0.0))
		bike_side[i] = float(l["bike_side"])
		strip[i] = float(l["strip"])
		is_arc.append(l["kind"] == "junction")
		is_exit.append(bool(l["exit"]))
		is_entry.append(bool(l["entry"]))
		var nx := PackedInt32Array()
		for j in l["next"]:
			nx.append(int(j))
		next.append(nx)
		cls.append(String(l["cls"]))
		lane_name.append(String(l["name"]))
		ring[i] = int(l["ring"])
		arc_ring[i] = int(l.get("arc_ring", -1))
		prio[i] = int(l.get("prio", 0))
		source[i] = int(l.get("source", -1))
		var cf := PackedInt32Array()
		for j in l.get("conflicts", []):
			cf.append(int(j))
		conflicts.append(cf)
		var cb := PackedInt32Array()
		for j in l.get("conflicts_big", []):
			cb.append(int(j))
		conflicts_big.append(cb)
		var yt := PackedInt32Array()
		for j in l.get("yield_to", []):
			yt.append(int(j))
		yield_to.append(yt)
		roomy.append(absf(float(l.get("width", 0.0)) - float(l["strip"]) * (1.0 if bool(l.get("oneway", true)) else 2.0)) < 0.6)
		oneway.append(bool(l.get("oneway", true)))
		zones.append(l.get("zones", []))
	for i in d["sources"]:
		sources.append(int(i))
	for i in d["sinks"]:
		sinks.append(int(i))
	buses = d["buses"]
	ring_length = d["rings"]
	for t in d["tracks"]:
		var ta := PackedVector2Array()
		for k in range(0, t.size(), 2):
			ta.append(Vector2(float(t[k]), float(t[k + 1])))
		tracks.append(ta)
	for i in count:                     # geradeaus über die Kreuzung bleiben Räder am Rand, statt zur Mitte und zurück zu schwenken (Auftrag 63)
		if is_arc[i] and source[i] >= 0 and not next[i].is_empty() and absf(dir_at(i, 0.0).angle_to(dir_at(i, length[i]))) < 0.5:
			bike_side[i] = minf(bike_side[source[i]], bike_side[next[i][0]])
	_make_probes()
	_make_profiles()
	ok = true
	return true


func _make_probes() -> void:
	_pred.resize(count)
	for i in count:
		_pred[i] = []
	for i in count:
		if is_arc[i]:
			continue
		for a in next[i]:
			for t in next[a]:
				(_pred[t] as Array).append([i, a])
		var n := maxi(1, roundi(length[i] / PROBE_STEP))
		for k in n:
			var s := (float(k) + 0.5) * length[i] / float(n)
			probe_pos.append(pos_at(i, s))
			(_probe_cells.get_or_add(Vector2i((probe_pos[-1] / PROBE_CELL).floor()), []) as Array).append(probe_pos.size() - 1)
			probe_dir.append(dir_at(i, s))
			probe_lane.append(i)
			probe_s.append(s)


## Probepunkte (Nummern) mit Abstand `r0` bis `r1` von `c`.
func probes_in(c: Vector2, r0: float, r1: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	if r1 > 1500.0:                                   # fast die ganze Karte: ohne Felder
		for i in probe_pos.size():
			var d := probe_pos[i].distance_to(c)
			if d >= r0 and d <= r1:
				out.append(i)
		return out
	var a := r0 * r0
	var b := r1 * r1
	for x in range(floori((c.x - r1) / PROBE_CELL), floori((c.x + r1) / PROBE_CELL) + 1):
		for y in range(floori((c.y - r1) / PROBE_CELL), floori((c.y + r1) / PROBE_CELL) + 1):
			for i: int in _probe_cells.get(Vector2i(x, y), NO_PROBES):
				var d := probe_pos[i].distance_squared_to(c)
				if d >= a and d <= b:
					out.append(i)
	out.sort()                                        # dieselbe Reihenfolge wie ohne Felder: Der Verkehr würfelt darauf
	return out


## Straßenspuren, die näher als etwa `r` an `c` vorbeiführen; ist keine so nah, wird der Umkreis verdoppelt.
func lanes_near(c: Vector2, r: float) -> Array[int]:
	var out: Array[int] = []
	while out.is_empty() and r < 4000.0:
		var seen := {}
		for i in probes_in(c, 0.0, r + PROBE_STEP):
			if not seen.has(probe_lane[i]):
				seen[probe_lane[i]] = true
				out.append(probe_lane[i])
		r *= 2.0
	out.sort()
	return out


## Punkt auf der Spur bei Bogenlänge `s` (an den Enden begrenzt).
func pos_at(lane: int, s: float) -> Vector2:
	var p: PackedVector2Array = pts[lane]
	var c: PackedFloat32Array = cum[lane]
	var n := c.size()
	if s <= 0.0:
		return p[0]
	if s >= c[n - 1]:
		return p[n - 1]
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if c[mid] <= s:
			lo = mid
		else:
			hi = mid
	var f := (s - c[lo]) / maxf(c[hi] - c[lo], 0.000001)
	return p[lo].lerp(p[hi], f)


## Fahrtrichtung (Einheitsvektor) bei `s`: Sehne über 1,4 m, an den Enden einseitig.
func dir_at(lane: int, s: float) -> Vector2:
	var a := pos_at(lane, s - 0.7)
	var b := pos_at(lane, s + 0.7)
	var d := b - a
	if d.length_squared() < 0.0001:
		var p: PackedVector2Array = pts[lane]
		d = p[p.size() - 1] - p[0]
	return d.normalized()


## Ort und Richtung zugleich, dasselbe wie `pos_at` und `dir_at`, aber nur einmal gesucht (der Verkehr fragt das für jeden Wagen in jedem Schritt).
func frame_at(lane: int, s: float) -> PackedVector2Array:
	var p: PackedVector2Array = pts[lane]
	var c: PackedFloat32Array = cum[lane]
	var last := c.size() - 1
	if s <= 0.7 or s >= c[last] - 0.7:
		return PackedVector2Array([pos_at(lane, s), dir_at(lane, s)])
	var lo := 0
	var hi := last
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if c[mid] <= s:
			lo = mid
		else:
			hi = mid
	var at := p[lo].lerp(p[hi], (s - c[lo]) / maxf(c[hi] - c[lo], 0.000001))
	var i := lo
	while c[i] > s - 0.7:
		i -= 1
	var a := p[i].lerp(p[i + 1], (s - 0.7 - c[i]) / maxf(c[i + 1] - c[i], 0.000001))
	i = lo
	while c[i + 1] <= s + 0.7:
		i += 1
	var d := p[i].lerp(p[i + 1], (s + 0.7 - c[i]) / maxf(c[i + 1] - c[i], 0.000001)) - a
	if d.length_squared() < 0.0001:
		d = p[last] - p[0]
	return PackedVector2Array([at, d.normalized()])


## Kurventempo mit Bremsweg (Auftrag 63): je Spur und Meter das Tempo, bei dem eine bequeme Bremsung für den Rest der Spur noch reicht.
## Drei Sätze: Bus (ruhiger, stehende Fahrgäste), Pkw und Zweiräder, Einsatzfahrzeuge.
const PROFILE_BRAKE := [1.5, 2.3, 4.0]
const PROFILE_FACTOR := [0.85, 1.0, 1.1]
var _profile := [[], [], []]


func _make_profiles() -> void:
	for kind in 3:
		var brake: float = PROFILE_BRAKE[kind]
		for i in count:
			var lim: PackedFloat32Array = limit[i].duplicate()
			var n := lim.size()
			for k in range(n - 1, -1, -1):
				lim[k] *= PROFILE_FACTOR[kind]
				if k < n - 1:
					var ds := 1.0 if k < n - 2 else maxf(length[i] - float(n - 2), 0.0)       # das letzte Stück ist kürzer als ein Meter
					lim[k] = minf(lim[k], sqrt(lim[k + 1] * lim[k + 1] + 2.0 * brake * ds))
			_profile[kind].append(lim)


func profile_at(kind: int, lane: int, s: float) -> float:
	var lim: PackedFloat32Array = _profile[kind][lane]
	var i := clampi(int(s), 0, lim.size() - 2)
	return lerpf(lim[i], lim[i + 1], clampf(s - float(i), 0.0, 1.0))


func limit_at(lane: int, s: float) -> float:
	var lim: PackedFloat32Array = limit[lane]
	var i := clampi(roundi(s), 0, lim.size() - 1)
	return lim[i]


## Rechts der Fahrtrichtung (Godot: x Osten, z Süden, von oben gesehen).
static func right_of(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)


## Kürzeste Wege von einer Straßenspur zu allen anderen (über Bögen): {dist, via_lane, via_arc}. Gerechnet einmal je Spur.
func _paths_from(start: int) -> Dictionary:
	if _dist_cache.has(start):
		return _dist_cache[start]
	var dist := PackedFloat32Array()
	dist.resize(count)
	dist.fill(INF)
	var via_lane := PackedInt32Array()
	via_lane.resize(count)
	via_lane.fill(-1)
	var via_arc := PackedInt32Array()
	via_arc.resize(count)
	via_arc.fill(-1)
	dist[start] = 0.0
	var open: Array = [start]
	while not open.is_empty():
		var bi := 0
		for k in open.size():
			if dist[open[k]] < dist[open[bi]]:
				bi = k
		var i: int = open[bi]
		open.remove_at(bi)
		for a in next[i]:
			for t in next[a]:
				var nd: float = dist[i] + length[a] + length[t]
				if nd < dist[t]:
					dist[t] = nd
					via_lane[t] = i
					via_arc[t] = a
					if not open.has(t):
						open.append(t)
	var r := {"dist": dist, "via_lane": via_lane, "via_arc": via_arc}
	_dist_cache[start] = r
	return r


## Kürzeste Wege von allen Straßenspuren zu `target` (rückwärts gerechnet): Entfernung je Spur, INF ohne Weg.
func dist_to(target: int) -> PackedFloat32Array:
	if _to_cache.has(target):
		return _to_cache[target]
	var dist := PackedFloat32Array()
	dist.resize(count)
	dist.fill(INF)
	dist[target] = 0.0
	var open: Array = [target]
	while not open.is_empty():
		var bi := 0
		for k in open.size():
			if dist[open[k]] < dist[open[bi]]:
				bi = k
		var i: int = open[bi]
		open.remove_at(bi)
		for e in _pred[i]:
			var nd: float = dist[i] + length[e[1]] + length[i]
			if nd < dist[e[0]]:
				dist[e[0]] = nd
				if not open.has(e[0]):
					open.append(e[0])
	if _to_cache.size() > 60:
		_to_cache.clear()
	_to_cache[target] = dist
	return dist


## Weg [Spur, Bogen, Spur, ...] von `a` nach `b` oder leer, wenn es keinen gibt (a == b: nur [a]).
func route(a: int, b: int) -> Array[int]:
	var out: Array[int] = []
	if a == b:
		out.append(a)
		return out
	var r := _paths_from(a)
	if r["dist"][b] == INF:
		return out
	var t := b
	var chain: Array[int] = [b]
	var guard := 0
	while t != a and guard < 400:
		chain.push_front(r["via_arc"][t])
		chain.push_front(r["via_lane"][t])
		t = r["via_lane"][t]
		guard += 1
	return chain


func reachable_from(a: int) -> int:
	var r := _paths_from(a)
	var n := 0
	for i in count:
		if r["dist"][i] < INF:
			n += 1
	return n


func road_lanes() -> Array[int]:
	var out: Array[int] = []
	for i in count:
		if not is_arc[i]:
			out.append(i)
	return out

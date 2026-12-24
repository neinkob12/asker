class_name TrafficSim
extends RefCounted
## Die Verkehrssimulation: reine Daten, feste Schritte (`TrafficBalance.STEP`), ohne Szenenbaum (so prüft sie `tools/check_traffic.gd`
## im Zeitraffer). Drei Schichten gegen Überlappung, wie im Browserspiel:
##   1. Abstand in der Spur (Krauss-Modell über Spuren und Bögen hinweg, auch auf Geschwister-Bögen),
##   2. Reservierung der Kreuzungsbögen (nur hinein, wenn kein kreuzender Bogen benutzt wird, Vorrang beachtet, hinter der
##      Kreuzung Platz für das ganze Fahrzeug ist; Kreisel mit Fassungsgrenze),
##   3. „nur fahren, wenn die neue Standfläche frei ist“ (Rechteck gegen Rechteck, nie umgangen).
## Dazu: Gleiszonen (vor jeder Zone fragt `tram_probe`, nie in der Zone anhalten), Hindernisse (Spieler, Passanten, Spielerauto,
## Rad), Busse mit Haltestellen, Unfallautos, Zufallsverkehr nach Uhrzeit. Alle Würfe aus einem eigenen Generator mit Samen.

const B := preload("res://scripts/life/traffic/traffic_balance.gd")

var net: TrafficNet
var rng := RandomNumberGenerator.new()
var em_rng := RandomNumberGenerator.new()    # eigene Würfel für Einsatzfahrzeuge (der Verkehr bleibt unverändert)
var time := 0.0
var hour := 12.0
var vehicles: Array[TrafficVeh] = []
var lane_veh: Array = []                  # je Spur Array[TrafficVeh]
var users: Dictionary = {}                # Bogen -> Array[TrafficVeh], die ihn reserviert haben
var waiting: Dictionary = {}              # Bogen -> Array[TrafficVeh], die ihn als Nächstes brauchen
var ring_load: Array[float] = []
var guest := {}                           # Auto eines Anwohners für `service_home` …: {model, paint, seed}
var obstacles: Array = []                 # {pos: Vector2, dir: Vector2, hl, hw, kind: String}
var viewer := Vector2(1.0e6, 1.0e6)       # wo der Spieler ist (nichts Sichtbares entfernen, nichts vor der Nase einsetzen)
var window := 0.0                         # > 0: Verkehr nur in diesem Umkreis des Betrachters (Auftrag 56); 0 = ganze Karte (Prüfungen)
var tram_probe := Callable()              # (point: Vector3, radius: float, horizon: float) -> bool
var enabled_density := 1.0
var day_factor := 1.0                    # Wochentag und Uhrzeit (Auftrag 69, betrieb/rhythm.gd): Sonntag leer, Freitagnachmittag voll
var speed_scale := 1.0                    # Tempo aller Fahrzeuge mal diesem Faktor (Wetter: Regen und Nebel bremsen; Strang life)
var stats := {
	"spawned": 0, "crossed": 0, "removed_stuck": 0, "removed_wreck": 0, "blocked_by_check": 0, "stops_served": {},
	"max_stuck": 0.0, "max_rail_still": 0.0, "grants": 0, "refused": 0, "spawn_failed": 0, "left": 0,
}
var events: Array = []                    # {type: "honk"|"removed", veh}; das System leert die Liste jedes Bild

var _next_id := 1
var _yield_ids := {}                       # Fahrzeuge, die einem Einsatzfahrzeug schon einmal Platz gemacht haben (Zähler)
var _spawn_timer := 0.0
var _bus_next: Array[float] = []
var _rail_cache := {}
var pursuit := TrafficPursuit.new()         # Rettungsgasse, Vorbeifahren, Entklemmen (Auftrag 56)
var seen_fn := Callable()                  # (pos: Vector2) -> bool: Sieht der Spieler diese Stelle? Ohne Angabe zählt nur der Abstand
var _hit: TrafficVeh = null                 # wer in `_hits` im Weg war
var player_siren := {}                     # Einsatzwagen des Spielers mit Blaulicht: {pos, dir, hl, hw}; der Verkehr macht Platz
var _window_at := Vector2(1.0e6, 1.0e6)    # Betrachter im letzten Schritt (Sprungerkennung)


func setup(traffic_net: TrafficNet, seed_value := 7) -> void:
	net = traffic_net
	rng.seed = seed_value
	em_rng.seed = seed_value + 5501
	pursuit.setup(self)
	lane_veh.clear()
	for i in net.count:
		lane_veh.append([])
	ring_load.clear()
	for r in net.ring_length.size():
		ring_load.append(0.0)
	_bus_next.clear()
	for b in net.buses:
		_bus_next.append(float(b["offset"]))


# ====================================================================================================== Aufbau, Dichte

## Wunschzahl an Autos und Rädern zur Stunde `h` (aus `TrafficBalance.DENSITY`, gerade verbunden).
func density(h: float) -> Vector2:
	var tab: Array = B.DENSITY
	for i in range(1, tab.size()):
		if h <= float(tab[i][0]):
			var a: Array = tab[i - 1]
			var b: Array = tab[i]
			var f := (h - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001)
			return Vector2(lerpf(float(a[1]), float(b[1]), f), lerpf(float(a[2]), float(b[2]), f)) * enabled_density * day_factor
	return Vector2(tab[tab.size() - 1][1], tab[tab.size() - 1][2]) * enabled_density * day_factor


func count_kind(kinds: Array) -> int:
	var n := 0
	for v in vehicles:
		if kinds.has(v.kind) and v.state != "wreck":
			n += 1
	return n


## Anfangsbild: so viele Fahrzeuge, wie zur Uhrzeit gehören, verteilt über das Netz (nur auf freien Stellen).
func fill_initial() -> void:
	_window_at = viewer
	_fill(0.0)
	# ein Bus je Linie, wenn die Uhrzeit nach Busfahren aussieht
	if hour > 5.5:
		for bi in net.buses.size():
			if rng.randf() < 0.7:
				var b: Dictionary = net.buses[bi]
				var total := float(b["length"])
				for k in 6:
					if _spawn_bus(bi, rng.randf_range(10.0, total * 0.45)):
						break


## Ist das Fenster um den Betrachter an? (Prüfskripte ohne Betrachter rechnen die ganze Karte.)
func windowed() -> bool:
	return window > 0.0 and absf(viewer.x) < 1.0e5


## Füllt bis zur Wunschzahl auf: im Fenster um den Betrachter (nicht näher als `away`) oder auf der ganzen Karte.
func _fill(away: float) -> void:
	var want := density(hour)
	var roads := net.road_lanes()
	if windowed():
		var spots := net.probes_in(viewer, away, window)
		if spots.is_empty():
			return
		for kind_name: String in ["car", "bike"]:
			var kinds: Array = ["car"] if kind_name == "car" else B.TWO_WHEELERS
			var left := 200
			while count_kind(kinds) < int(want.x if kind_name == "car" else want.y) and left > 0:
				left -= 1
				var i := spots[rng.randi() % spots.size()]
				_try_place(net.probe_lane[i], net.probe_s[i] + rng.randf_range(-5.0, 5.0), kind_name)
		return
	var tries := 0
	while count_kind(["car"]) < int(want.x) and tries < 400:
		tries += 1
		var lane: int = roads[rng.randi() % roads.size()]
		_try_place(lane, rng.randf_range(2.0, maxf(2.5, net.length[lane] - 2.0)), "car")
	tries = 0
	while count_kind(B.TWO_WHEELERS) < int(want.y) and tries < 400:
		tries += 1
		var lane: int = roads[rng.randi() % roads.size()]
		_try_place(lane, rng.randf_range(2.0, maxf(2.5, net.length[lane] - 2.0)), "bike")


func _try_place(lane: int, s: float, kind_name: String, exact := false) -> TrafficVeh:
	if net.is_arc[lane]:
		return null
	var v := _make_vehicle(kind_name, exact)
	# die Front muss vor der Haltelinie des Spurendes bleiben (sonst stünde sie schon ungefragt in der Kreuzung)
	if s + v.hl > net.length[lane] - _hold_of(v, lane) - 0.6 and not net.next[lane].is_empty():
		return null
	var r := _plan_route(lane)
	if r.is_empty():
		return null
	v.route = r
	_compute_rstart(v)
	v.ri = 0
	v.rs = s
	v.speed = 0.0
	_locate(v)
	_pose(v)
	v.snap_pose()
	if not _is_free(v):
		return null
	v.speed = minf(net.speed[lane] * 0.6, 8.0) if kind_name == "car" else 3.0
	if not _add(v):
		return null
	return v


## Ein geparktes Auto wird zum Fahrzeug: Es steht am Anfang seiner Lenkspur `t`, neben der Spur, und hält niemanden auf. null = kein Weg von dort.
func add_parked(t: Dictionary, kind_name: String) -> TrafficVeh:
	var v := _make_vehicle(kind_name)
	var r := _plan_route(int(t["lane"]))
	if r.is_empty():
		return null
	v.route = r
	_compute_rstart(v)
	v.ri = 0
	v.rs = t["s"][0]
	_locate(v)
	v.lat = t["lat"][0]
	v.pos = t["pos"][0]
	v.dir = t["dir"][0]
	v.state = "dwell"
	v.dwell = INF
	v.snap_pose()
	return v if _add(v) else null


## Ein Schritt auf der Lenkspur: langsam an, vor dem Richtungswechsel und am Ende langsam aus, und nie in jemanden hinein.
func _follow_track(v: TrafficVeh, dt: float) -> void:
	var t := v.track
	var ways: PackedFloat32Array = t["len"]
	var i := ways.bsearch(v.track_u)
	i = clampi(i, 1, ways.size() - 1)
	var back: bool = t["rev"][i]
	var j := i
	while j < ways.size() - 1 and t["rev"][j + 1] == back:
		j += 1
	var stop: bool = j < ways.size() - 1 or bool(t.get("stop", false))
	var left := ways[j] - v.track_u
	var want := minf(v.track_v, sqrt(2.0 * 0.9 * left) + 0.06) if stop else v.track_v
	if _track_blocked(v, minf(v.track_u + 0.9 + absf(v.speed) * 0.7, ways[ways.size() - 1])):
		want = 0.0
		v.still += dt
	else:
		v.still = 0.0
	var now := move_toward(absf(v.speed), want, dt * (1.1 if want > absf(v.speed) else 2.6))
	v.braking = want < absf(v.speed) - 0.02
	v.track_u = minf(v.track_u + now * dt, ways[ways.size() - 1])
	v.speed = -now if back else now
	_track_pose(v, v.track_u)
	if v.track_u >= ways[ways.size() - 1] - 0.004:
		v.track = {}
		v.turn_signal = 0
		if stop:
			v.speed = 0.0
			v.state = "dwell"
			v.dwell = INF
		else:
			v.state = "drive"
			v.dwell = 0.0
			v.lat_vel = 0.0


func _track_pose(v: TrafficVeh, u: float) -> void:
	var at := _on_track(v.track, u)
	v.pos = at[0]
	v.dir = at[1]
	v.lat = at[2]
	v.rs = v.rstart[v.route.find(int(v.track["lane"]))] + float(at[3])
	_locate_light(v)


static func _on_track(t: Dictionary, u: float) -> Array:
	var ways: PackedFloat32Array = t["len"]
	var i := clampi(ways.bsearch(u), 1, ways.size() - 1)
	var k := clampf((u - ways[i - 1]) / maxf(ways[i] - ways[i - 1], 0.0001), 0.0, 1.0)
	return [(t["pos"][i - 1] as Vector2).lerp(t["pos"][i], k), (t["dir"][i - 1] as Vector2).slerp(t["dir"][i], k).normalized(), lerpf(t["lat"][i - 1], t["lat"][i], k), lerpf(t["s"][i - 1], t["s"][i], k)]


func _track_blocked(v: TrafficVeh, u: float) -> bool:
	var at := _on_track(v.track, u)
	for o in vehicles:
		if o != v and o.pos.distance_squared_to(v.pos) < 200.0 and obb_gap(at[0], at[1], v.hl + 0.1, v.hw + 0.05, o.pos, o.dir, o.hl, o.hw) < 0.0 \
				and obb_gap(v.pos, v.dir, v.hl, v.hw, o.pos, o.dir, o.hl, o.hw) > -0.02:
			return true
	for o: Dictionary in obstacles:
		if (o["pos"] as Vector2).distance_squared_to(v.pos) < 100.0 and obb_gap(at[0], at[1], v.hl + 0.15, v.hw + 0.1, o["pos"], o["dir"], o["hl"], o["hw"]) < 0.0:
			return true
	return false


func _make_vehicle(kind_name: String, exact := false) -> TrafficVeh:
	var v := TrafficVeh.new()
	v.id = _next_id
	_next_id += 1
	v.seed_value = rng.randi()
	v.kind = kind_name
	v.pace = rng.randf_range(B.PACE_MIN, B.PACE_MAX)
	v.react = B.DRIVER_REACTION_MIN + float(v.seed_value & 1023) / 1023.0 * (B.DRIVER_REACTION_MAX - B.DRIVER_REACTION_MIN)
	v.brake = B.BRAKE
	match kind_name:
		"police", "ambulance", "fire":
			v.model = String(B.EM_MODEL[kind_name])
			v.paint = B.EM_PAINT[kind_name]
			v.accel = B.EM_ACCEL
			v.comfort = B.EM_COMFORT
			v.pace = 1.0
			v.siren = true
			v.crew = int(B.EM_CREW[kind_name])
		"bus":
			v.model = "bus_solo"
			v.paint = B.BUS_PAINT
			v.accel = B.ACCEL_BUS
			v.comfort = B.BUS_COMFORT
			v.brake = B.BRAKE_BUS
			v.pace = 0.92
		"bike", "scooter", "motorbike":
			if kind_name == "bike" and not exact:
				if rng.randf() < 0.35:
					v.kind = "scooter"
				if int((v.seed_value >> 14) % 100) < B.MOTORBIKE_SHARE:          # fest aus dem Samen, kein Wurf aus dem Strom
					v.kind = "motorbike"
			v.model = v.kind
			v.paint = B.PAINTS[rng.randi() % B.PAINTS.size()]
			v.accel = B.ACCEL_BIKE
			v.comfort = 2.4
			v.brake = B.BRAKE_BIKE
			v.pace = rng.randf_range(0.9, 1.1)
			if v.kind == "motorbike":
				v.accel = B.ACCEL_MOTORBIKE
				v.comfort = 3.0
				v.brake = B.BRAKE
			if v.kind == "bike" and B.BIKE_GEARS_ON:
				# Auftrag 55 (riders3): fester Gang aus dem Samen (kein Wurf aus dem Strom), Tempo passend zum Gang
				v.gear = 2 + int((v.seed_value >> 10) % 3)
				v.pace = 1.0 + (v.pace - 1.0) * B.BIKE_PACE_SPREAD
		"service_home", "service_away", "service_errand":      # Anwohner (Auftrag 69): das Auto steht in `guest`
			v.kind = "car"
			v.service = kind_name.trim_prefix("service_")
			v.model = String(guest["model"])
			v.paint = guest["paint"]
			v.seed_value = int(guest["seed"])
			v.accel = B.ACCEL
			v.comfort = B.COMFORT
		"service_garbage", "service_parcel", "service_cargo", "service_sweeper", "service_tow":      # Stadtbetrieb (Auftrag 69), kein Wurf aus dem Strom
			v.kind = "car"
			v.service = kind_name.trim_prefix("service_")
			v.model = String(B.SERVICE_MODEL[v.service])
			v.paint = B.SERVICE_PAINT[v.service]
			v.accel = B.ACCEL * 0.6
			v.comfort = B.COMFORT * 0.8
			v.pace = 0.8
		_:
			v.model = _pick_model()
			v.paint = B.TAXI_PAINT if v.model == "taxi" else B.PAINTS[rng.randi() % B.PAINTS.size()]
			v.hail = HailBrand.pick(v.seed_value, v.model)      # Fahrdienst (Auftrag 66), fest aus dem Samen
			if v.hail != "":
				v.paint = HailBrand.paint_of(v.hail)
			v.accel = B.ACCEL
			v.comfort = B.COMFORT
	var dims: Array = B.DIMS[v.model]
	v.hl = float(dims[0])
	v.hw = float(dims[1])
	v.arm = v.hl * B.REAR_AXLE
	return v


## Der Streifenwagen wird zum Mannschaftswagen (Auftrag 56): größer, schwerer, mehr Beamte.
func _make_team(v: TrafficVeh) -> void:
	v.model = B.TEAM_MODEL
	v.crew = B.TEAM_CREW
	v.accel = B.EM_ACCEL * 0.75
	v.hl = float(B.DIMS[v.model][0])
	v.arm = v.hl * B.REAR_AXLE
	v.hw = float(B.DIMS[v.model][1])


## Setzt ein Fahrzeug der Art `kind_name` auf die Straßenspur, die `at` (x, z) am nächsten liegt und zur Richtung `dir` passt
## (Vector2.ZERO = egal). Für Prüfskripte und das Testmenü (Auftrag 55). Gibt null zurück, wenn dort kein Platz ist.
func spawn_at(kind_name: String, at: Vector2, dir := Vector2.ZERO, speed_now := -1.0) -> TrafficVeh:
	var cands: Array = []
	for lane in net.lanes_near(at, 60.0):
		var s := 3.0
		var best_s := -1.0
		var best_d := INF
		while s < net.length[lane] - 3.0:
			var d := net.pos_at(lane, s).distance_to(at)
			if d < best_d and (dir.length() < 0.1 or net.dir_at(lane, s).dot(dir.normalized()) > 0.5):
				best_d = d
				best_s = s
			s += 2.0
		if best_s >= 0.0:
			cands.append([best_d, lane, best_s])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(cands.size(), 6):
		var c: Array = cands[i]
		for off in [0.0, 2.5, -2.5, 5.0, -5.0, 8.0, -8.0]:
			var s2 := clampf(float(c[2]) + off, 2.0, maxf(2.5, net.length[int(c[1])] - 2.0))
			var v := _try_place(int(c[1]), s2, kind_name, true)
			if v != null:
				if speed_now >= 0.0:
					v.speed = speed_now
				return v
	return null


func _pick_model() -> String:
	var total := 0.0
	for e in B.CAR_WEIGHTS:
		total += float(e[1])
	var r := rng.randf() * total
	for e in B.CAR_WEIGHTS:
		r -= float(e[1])
		if r <= 0.0:
			return String(e[0])
	return "klein"


## Weg von `lane` zu einem Ausgang, mit Zwischenstation in einem Teil der Fälle (damit nicht alle geradeaus durchfahren).
func _plan_route(lane: int) -> Array[int]:
	var res := net._paths_from(lane)
	var dist: PackedFloat32Array = res["dist"]
	var sinks: Array[int] = []
	for k in net.sinks:
		if dist[k] < INF and k != lane:
			sinks.append(k)
	var out: Array[int] = []
	if sinks.is_empty():
		out.append(lane)
		return out
	var sink: int = sinks[rng.randi() % sinks.size()]
	if rng.randf() < B.DETOUR_CHANCE:
		# Auftrag 56: ein paar Würfe statt einer Liste aller Stationen mit ihren Wegen (das kostete im größeren Netz eine Sekunde)
		var to_sink := net.dist_to(sink)
		var wp := -1
		for _try in B.DETOUR_TRIES:
			var k: int = net.probe_lane[rng.randi() % net.probe_lane.size()]
			if dist[k] < INF and k != lane and k != sink and not net.is_exit[k] and to_sink[k] < INF:
				wp = k
				break
		if wp >= 0:
			var a := net.route(lane, wp)
			var b := net.route(wp, sink)
			if not a.is_empty() and not b.is_empty():
				out.append_array(a)
				b.remove_at(0)
				out.append_array(b)
				return _dedupe_loop(out)
	out = net.route(lane, sink)
	return out


## Ein Weg darf dieselbe Spur nicht zweimal enthalten (das Wegmaß wäre sonst mehrdeutig): bei einer Schleife kürzen.
func _dedupe_loop(r: Array[int]) -> Array[int]:
	var seen := {}
	var out: Array[int] = []
	for k in r:
		if seen.has(k):
			var cut: int = seen[k]
			out.resize(cut + 1)
			seen.clear()
			for i in out.size():
				seen[out[i]] = i
			continue
		seen[k] = out.size()
		out.append(k)
	return out


func _compute_rstart(v: TrafficVeh) -> void:
	v.rstart.clear()
	var acc := 0.0
	for k in v.route:
		v.rstart.append(acc)
		acc += net.length[k]


func route_end(v: TrafficVeh) -> float:
	var last := v.route.size() - 1
	return v.rstart[last] + net.length[v.route[last]]


## Setzt ein Fahrzeug in den Verkehr. Ragt seine Front schon über Haltelinien (kurze Spuren am Rand, lange Wagen), müssen
## diese Bögen jetzt regulär frei gegeben werden, sonst wird es nicht eingesetzt (false).
func _add(v: TrafficVeh) -> bool:
	vehicles.append(v)
	_near.clear()
	lane_veh[v.lane].append(v)
	var fr := v.front()
	var j := v.ri
	while j < v.route.size() and v.rstart[j] < fr + 14.0:
		var lane: int = v.route[j]
		if net.is_arc[lane]:
			var prev_lane: int = v.route[j - 1] if j > 0 else lane
			var line_pos: float = v.rstart[j] - (_hold_of(v, prev_lane) if j > 0 else 0.0)
			var dfa := line_pos - B.STOP_BEHIND_LINE - fr
			if dfa < v.speed * v.speed / (2.0 * minf(B.REQUEST_BRAKE, v.comfort * 1.4)) + 1.0 and not _try_grant(v, j):
				vehicles.erase(v)
				_near.clear()
				lane_veh[v.lane].erase(v)
				for g in v.granted:
					users[v.route[g]].erase(v)
				v.granted.clear()
				return false
		j += 1
	stats["spawned"] += 1
	return true


func _grant_direct(v: TrafficVeh, j: int) -> void:
	if v.granted.has(j):
		return
	v.granted.append(j)
	var arc: int = v.route[j]
	if not users.has(arc):
		users[arc] = []
	users[arc].append(v)


func remove_vehicle(v: TrafficVeh, reason := "") -> void:
	var idx := vehicles.find(v)
	if idx < 0:
		return
	vehicles.remove_at(idx)
	_near.clear()
	lane_veh[v.lane].erase(v)
	for j in v.granted:
		var arc: int = v.route[j]
		if users.has(arc):
			users[arc].erase(v)
	v.granted.clear()
	events.append({"type": "removed", "veh": v, "reason": reason})


# ====================================================================================================== Einsatzfahrzeuge (Auftrag 55)

## Vor jedem Schritt: Wer fährt vor einem Einsatzfahrzeug (Sirene an) auf derselben Route oder kommt ihm auf der Gegenspur entgegen, macht
## Platz (`em_yield`, `em_gap`): rechts heran, Tempo raus, weiterrollen (Rettungsgasse). In Kreuzungen regelt es die Vorfahrt (`_try_grant`).
func _em_prepass() -> void:
	var any := false
	for v in vehicles:
		v.em_yield = false
		v.em_pass = false
		v.em_gap = INF
		if v.siren and v.state == "drive":
			any = true
	if not player_siren.is_empty():
		_player_siren_prepass()
	if not any:
		return
	for e in vehicles:
		if not e.siren or e.state != "drive":
			continue
		for j in range(e.ri, e.route.size()):
			var lane: int = e.route[j]
			var base: float = e.rstart[j]
			if base > e.rs + B.EM_YIELD_AHEAD:
				break
			if net.is_arc[lane]:
				continue
			for o: TrafficVeh in lane_veh[lane]:
				if o != e and not o.siren:
					_yield_to(o, base + o.s - e.rs, e.hl)
			var opp := pursuit.opposite(lane)
			if opp >= 0:
				for o: TrafficVeh in lane_veh[opp]:
					if not o.siren:
						_yield_to(o, base + net.length[lane] - o.s - e.rs, e.hl)


## `o` macht Platz, wenn es zwischen Heck und `EM_YIELD_AHEAD` vor dem Einsatzfahrzeug liegt. `dc`: Mitte zu Mitte, positiv = liegt vorn.
func _yield_to(o: TrafficVeh, dc: float, ehl: float) -> void:
	var d := dc - o.hl - ehl                               # Lücke zwischen den Stoßfängern
	# wer Platz macht, bleibt rechts, bis das Einsatzfahrzeug ganz vorbei ist (sonst ruckelt es zurück in dessen Spur)
	if dc <= -(o.hl + ehl + 1.0) or d >= B.EM_YIELD_AHEAD:
		return
	o.em_yield = true
	o.em_gap = minf(o.em_gap, d)
	if not _yield_ids.has(o.id):
		_yield_ids[o.id] = true
		stats["yielded_cars"] = int(stats.get("yielded_cars", 0)) + 1


## Der Spieler fährt einen Einsatzwagen mit Blaulicht: Wer vor ihm auf der Straße ist (gleiche Richtung oder entgegen), macht Platz.
func _player_siren_prepass() -> void:
	var p: Vector2 = player_siren["pos"]
	var d: Vector2 = player_siren["dir"]
	for o in vehicles:
		if o.siren or o.pos.distance_squared_to(p) > 2500.0:
			continue
		var rel := o.pos - p
		if absf(rel.dot(TrafficNet.right_of(d))) < 7.0 and absf(o.dir.dot(d)) > 0.6:
			_yield_to(o, rel.dot(d), float(player_siren["hl"]))


## Ein Einsatzfahrzeug hält hier an und bleibt stehen (`arrived`), bis `release_emergency` oder `resume_emergency` es weiterschickt.
## `on_foot`: Es kam nicht weiter, die Beamten laufen den Rest.
func arrive(v: TrafficVeh, on_foot := false) -> void:
	v.arrived = true
	if OS.get_environment("TRAFFIC_DEBUG") != "":
		print("arrive t=%.1f veh %d lat=%.2f goal=%.2f lane=%d s=%.1f/%.1f rest=%.1f plan=%.1f still=%.1f foot=%s range=%s" % [time, v.id, v.lat, v.lat_goal, v.lane, v.s, net.length[v.lane], v.target_rs - v.rs, v.plan_free, v.still, on_foot, pursuit.lat_range(v, v.lane, B.EM_KERB, false)])
	v.on_foot = on_foot
	v.speed = 0.0
	v.rev_left = 0.0
	v.state = "dwell"
	v.dwell = 1.0e9
	# Es fährt vorerst nicht weiter: Kreuzungen hinter ihm und vor ihm wieder freigeben (wo es im Weg steht, sieht `_body_in_way`)
	for j in v.granted:
		if users.has(v.route[j]):
			users[v.route[j]].erase(v)
	v.granted.clear()
	stats["em_arrived"] = int(stats.get("em_arrived", 0)) + 1
	events.append({"type": "arrived", "veh": v})


## Neues Ziel für ein Einsatzfahrzeug, das unterwegs ist (der Gesuchte ist weitergefahren): anderer Weg, wo nötig wenden. Gibt false zurück,
## wenn es gerade nicht geht (mitten im Bogen, kein Weg); dann gilt das alte Ziel weiter.
func retarget_emergency(v: TrafficVeh, target: Vector2) -> bool:
	if v == null or v.state != "drive" or v.turn_t >= 0.0 or not vehicles.has(v):
		return false
	var from := v.lane
	if net.is_arc[from]:
		from = net.next[from][0]
	var spot := pursuit.place_near(target, from)
	if int(spot[0]) < 0:
		return false
	# Führt der Weg weit herum und geht es auf der Gegenspur deutlich kürzer, wendet es
	var opp := pursuit.opposite(v.lane)
	if opp >= 0:
		var spot2 := pursuit.place_near(target, opp)
		if int(spot2[0]) >= 0:
			var here: float = net._paths_from(from)["dist"][int(spot[0])]
			var there: float = net._paths_from(opp)["dist"][int(spot2[0])]
			if there + 60.0 < here and pursuit.begin_turn(v, int(spot2[0]), float(spot2[1])):
				v.goal = target
				return true
	if not pursuit.reroute(v, int(spot[0]), float(spot[1])):
		return false
	v.goal = target
	return true


## Ein angekommenes Einsatzfahrzeug fährt mit Blaulicht weiter zu einem neuen Ziel (die Beamten sind wieder eingestiegen).
func resume_emergency(v: TrafficVeh, target: Vector2) -> bool:
	if v == null or not v.arrived or not vehicles.has(v):
		return false
	v.state = "drive"
	v.dwell = 0.0
	v.siren = true
	v.jam = 0.0
	v.jam_stage = 0
	v.still = 0.0
	if not retarget_emergency(v, target):
		v.state = "dwell"
		v.dwell = 1.0e9
		return false
	v.arrived = false
	v.on_foot = false
	return true


## Schickt ein Einsatzfahrzeug (`police`, `ambulance`, `fire`) von einer Einfahrt am Kartenrand zum Punkt `target` (x, z): Es
## fährt mit Sonderrecht über das Spurnetz, hält mit der Mitte an der nächsten Straßenstelle und wartet dort (`arrived`), bis
## `release_emergency` es zurückschickt. Gibt null zurück, wenn es keinen Weg oder keinen Platz gibt. `opts`: `job` (Kennung),
## `stop` (false = nur durchfahren), `avoid`/`avoid_cost` (Richtungen, die Umweg kosten), `away` (Mindestabstand des Einstiegs vom Betrachter, Standard `SPAWN_AWAY`).
func spawn_emergency(kind_name: String, target: Vector2, opts := {}) -> TrafficVeh:
	var roads := net.road_lanes()
	if roads.is_empty() or net.sources.is_empty():
		return null
	# nächste Straßenstelle am Ziel (nach Möglichkeit eine, an der man neben dem stehenden Wagen noch vorbeikommt)
	var spot := pursuit.place_near(target)
	var tl: int = spot[0]
	var ts: float = spot[1]
	if tl < 0:
		return null
	var away := float(opts.get("away", B.SPAWN_AWAY))
	# Einfahrten mit kurzem Weg zuerst, sie dürfen nicht vor der Nase des Betrachters liegen
	var cands: Array = []                     # [Weglänge, Spur, Stelle auf der Spur]
	var to_target := net.dist_to(tl)
	for src in net.sources:
		if to_target[src] < INF and net.pos_at(src, 0.0).distance_to(viewer) >= away:
			cands.append([to_target[src], src, 0.5])
	if windowed():
		# Auftrag 56: Die Einfahrten am Kartenrand liegen oft einen Kilometer weit weg. Einsatzwagen kommen deshalb auch auf einer Straße
		# herein, die knapp außerhalb der Sicht liegt.
		for i in net.probes_in(viewer, maxf(away, B.EM_WINDOW_IN), B.EM_WINDOW_OUT):
			var pl: int = net.probe_lane[i]
			if to_target[pl] < INF and pl != tl and net.probe_s[i] < net.length[pl] - net.hold[pl] - 9.0:
				cands.append([to_target[pl] - net.probe_s[i], pl, net.probe_s[i]])
	# Auftrag 65: Wagen eines Einsatzes kommen aus verschiedenen Richtungen (`avoid`: Richtungen der letzten vom Ziel aus)
	for bearing: Vector2 in opts.get("avoid", []):
		for c in cands:
			if bearing.dot((net.pos_at(c[1], c[2]) - target).normalized()) > 0.7:
				c[0] = float(c[0]) + float(opts.get("avoid_cost", 0.0))
	cands.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	cands.resize(mini(cands.size(), 14))
	# Ausfahrt hinter dem Ziel
	var res := net._paths_from(tl)
	var sink_dist: PackedFloat32Array = res["dist"]
	var sinks: Array[int] = []
	for k in net.sinks:
		if sink_dist[k] < INF and k != tl:
			sinks.append(k)
	for ci in cands.size():
		var src: int = cands[ci][1]
		var route_in: Array[int] = []
		route_in.assign(net.route(src, tl))
		if route_in.is_empty():
			continue
		var out: Array[int] = []
		out.assign(route_in)
		if not sinks.is_empty():
			var sk: int = sinks[int(em_rng.randi() % sinks.size())]
			var b := net.route(tl, sk)
			if b.size() > 1:
				b.remove_at(0)
				out.append_array(b)
		out = _dedupe_loop(out)
		var v := _make_vehicle(kind_name)
		if bool(opts.get("team", false)):
			_make_team(v)
		v.route = out
		_compute_rstart(v)
		v.ri = 0
		v.rs = float(cands[ci][2])
		_locate(v)
		_pose(v)
		v.snap_pose()
		var blocked := false
		for o in lane_veh[v.lane]:
			if absf(o.s - v.s) - o.hl < B.SPAWN_CLEAR + v.hl * 2.0:
				blocked = true
		if blocked or not _is_free(v):
			continue
		var idx := v.route.find(tl)
		if idx < 0:
			continue
		v.job = int(opts.get("job", 0))
		if bool(opts.get("stop", true)):
			v.target_rs = v.rstart[idx] + ts
		v.goal = target
		v.speed = minf(net.speed[src] * 0.9, 10.0)
		v.from_edge = true
		if _add(v):
			stats["em_spawned"] = int(stats.get("em_spawned", 0)) + 1
			return v
	stats["em_failed"] = int(stats.get("em_failed", 0)) + 1
	return null


## Das Einsatzfahrzeug fährt weiter zur Ausfahrt (und ist dann weg).
func release_emergency(v: TrafficVeh, siren_off := true) -> void:
	if v == null or not vehicles.has(v):
		return
	v.target_rs = -1.0
	v.arrived = false
	v.on_foot = false
	v.jam = 0.0
	v.jam_stage = 0
	# Der Weg endet nach einer Umleitung am Einsatzort: bis zu einer Ausfahrt verlängern (es darf nicht mitten auf der Straße verschwinden)
	if v.turn_t < 0.0 and not net.sinks.has(v.route[v.route.size() - 1]):
		pursuit.reroute(v, -1, 0.0)
	if v.state == "dwell" or v.state == "wreck":
		v.state = "drive"
		v.dwell = 0.0
		v.hazard = false
	# Blaulicht bleibt an, bis er aus dem Pulk heraus ist (sonst steckte er im selben Stau, den sein Einsatz gemacht hat)
	v.siren = true
	v.leave_run = B.EM_LEAVE_RUN if siren_off else 0.0


## Ein Einsatzfahrzeug bleibt als Sperre stehen (Straßensperre): wie ein Unfallauto, aber ohne Warnblinker, mit Blaulicht.
func block_here(v: TrafficVeh) -> void:
	if v == null or not vehicles.has(v):
		return
	wreck(v)
	v.hazard = false
	v.siren = true


# ====================================================================================================== Lage und Pose

## Spur und Bogenlänge aus dem Wegmaß (ohne die Listen der Spuren anzufassen; für Fahrzeuge, die noch nicht im Verkehr sind).
func _locate(v: TrafficVeh) -> void:
	var last := v.route.size() - 1
	while v.ri < last and v.rs >= v.rstart[v.ri + 1]:
		v.ri += 1
	while v.ri > 0 and v.rs < v.rstart[v.ri]:
		v.ri -= 1
	v.lane = v.route[v.ri]
	v.s = v.rs - v.rstart[v.ri]


## Hingestellt (nicht gefahren): Mitte auf der Spur, Blick entlang der Spur. Im Fahren rechnet `_roll` die Richtung.
func _pose(v: TrafficVeh) -> void:
	v.dir = _center(v)
	if not v.kerbs.is_empty():
		var slope := _kerb(v).y
		if absf(slope) > 0.0005:
			v.dir = v.dir.rotated(atan(slope))              # der Bus lenkt zum Bordstein und zurück, statt zu rutschen


## Mitte des Fahrzeugs auf seinem Weg samt Seitenversatz; gibt die Richtung des Weges dort zurück. An der Naht zweier Wegstücke zählen
## beide, sonst spränge ein versetztes Fahrzeug dort zur Seite.
func _center(v: TrafficVeh) -> Vector2:
	var frame := net.frame_at(v.lane, v.s)
	v.pos = frame[0]
	var t := frame[1]
	if v.s < 0.7 and v.ri > 0:
		var pl: int = v.route[v.ri - 1]
		t = (net.pos_at(v.lane, v.s + 0.7) - net.pos_at(pl, net.length[pl] + v.s - 0.7)).normalized()
	elif v.s > net.length[v.lane] - 0.7 and v.ri < v.route.size() - 1:
		t = (net.pos_at(v.route[v.ri + 1], v.s + 0.7 - net.length[v.lane]) - net.pos_at(v.lane, v.s - 0.7)).normalized()
	if absf(v.lat) > 0.001:
		v.pos += TrafficNet.right_of(t) * v.lat
	return t


## Gefahren (Auftrag 63): Die Mitte folgt der Spur, die Hinterachse rollt ihr nach. Daraus ergibt sich die Richtung, auch beim Rücken zur
## Seite: Der Wagen lenkt hinüber, statt zu rutschen, und dreht sich nie auf der Stelle.
func _roll(v: TrafficVeh, from: Vector2, was: Vector2) -> void:
	var t := _center(v)
	var way := v.pos.distance_to(from)
	if way < 0.0001:
		v.dir = was
	elif v.speed < 0.0:
		var turn := was.angle_to(t)                       # rückwärts läuft die Hinterachse voraus: langsam zur Spur hin gerade stellen
		v.dir = was.rotated(clampf(turn, -way * 0.25, way * 0.25))
	else:
		v.dir = (v.pos - from + was * v.arm).normalized()


## Seitenversatz des Busses zum Bordstein an der jetzigen Stelle: (Versatz nach rechts, Steigung je Meter). Auftrag 56.
func _kerb(v: TrafficVeh) -> Vector2:
	for k in v.kerbs:
		var pull: float = k.get("pull", 0.0)
		if pull <= 0.0:
			continue
		var d: float = v.rs - float(k["c"])
		var span: float = k["in"] if d < 0.0 else k["out"]
		if absf(d) >= span:
			continue
		var t := 1.0 - absf(d) / span
		return Vector2(pull * t * t * (3.0 - 2.0 * t), pull * 6.0 * t * (1.0 - t) / span * (1.0 if d < 0.0 else -1.0))
	return Vector2.ZERO


## Steht jemand dort, wo der gezeichnete Wagen beim Bremsen noch hinkommt?
func _person_ahead(v: TrafficVeh) -> bool:
	var need := v.stopping_distance() * 0.5 + 0.4
	for o: Dictionary in obstacles:
		if String(o["kind"]) == "ped" and not o.has("wish") and v.pos.distance_squared_to(o["pos"]) < 400.0 \
				and obb_gap(v.pos + v.dir * need, v.dir, v.hl + need, v.hw + B.SQUEEZE_MARGIN, o["pos"], o["dir"], o["hl"], o["hw"]) < 0.0 \
				and ((o["pos"] as Vector2) - v.pos).dot(v.dir) > 0.0:
			v.block_at = o["pos"]
			return true
	return false


static func obb_gap(ap: Vector2, ad: Vector2, ahl: float, ahw: float, bp: Vector2, bd: Vector2, bhl: float, bhw: float) -> float:
	var d := bp - ap
	var an := Vector2(-ad.y, ad.x)
	var bn := Vector2(-bd.y, bd.x)
	var best := absf(d.dot(ad)) - (ahl + bhl * absf(bd.dot(ad)) + bhw * absf(bn.dot(ad)))
	var t := absf(d.dot(an)) - (ahw + bhl * absf(bd.dot(an)) + bhw * absf(bn.dot(an)))
	best = maxf(best, t)
	t = absf(d.dot(bd)) - (bhl + ahl * absf(ad.dot(bd)) + ahw * absf(an.dot(bd)))
	best = maxf(best, t)
	t = absf(d.dot(bn)) - (bhw + ahl * absf(ad.dot(bn)) + ahw * absf(an.dot(bn)))
	return maxf(best, t)


func _is_free(v: TrafficVeh, margin := 0.4) -> bool:
	for o in vehicles:
		if o == v:
			continue
		if o.pos.distance_squared_to(v.pos) > 400.0:
			continue
		if obb_gap(v.pos, v.dir, v.hl + margin, v.hw + margin * 0.5, o.pos, o.dir, o.hl, o.hw) < 0.0:
			return false
	return true


# ====================================================================================================== Schritt

func step(dt: float = B.STEP) -> void:
	if not _stepping:
		begin_step(dt)
	drive_some(_work.size())
	finish_step()


## Ein Schritt in Teilen (Leistung, Auftrag 56): `begin_step`, dann `drive_some`, bis alle gefahren sind, dann `finish_step`. So verteilt
## `TrafficSystem` die Rechnung auf die Bilder zwischen zwei Schritten, statt sie in jedem zweiten bis dritten Bild auf einmal zu machen.
## Das Bild zeigt nur fertige Schritte (`TrafficVeh.show_from`/`show_to`). Reihenfolge und Ergebnis sind dieselben wie in `step`.
var _stepping := false
var _work: Array[TrafficVeh] = []
var _work_i := 0
var _work_dt := 0.0


func begin_step(dt: float = B.STEP) -> void:
	_stepping = true
	_work_dt = dt
	time += dt
	_spawn_tick(dt)
	_prepass()
	pursuit.collect_intruders()
	_find_near()
	_work = vehicles.duplicate()
	_work_i = 0


## Wer in diesem Schritt überhaupt jemandem nahe kommen kann (`_hits` prüft 20 m, hier 26 m: Niemand fährt in einem Schritt weiter). Reihenfolge wie in
## `vehicles`. Kommt oder geht mitten im Schritt jemand, ist die Liste leer und `_hits` nimmt wieder alle.
var _near := {}


func _find_near() -> void:
	_near.clear()
	var n := vehicles.size()
	var at := PackedVector2Array()
	at.resize(n)
	var lists: Array = []
	for i in n:
		at[i] = vehicles[i].pos
		var l: Array[TrafficVeh] = []
		lists.append(l)
	for i in n:
		var p := at[i]
		var mine: Array = lists[i]
		for k in range(i + 1, n):
			if at[k].distance_squared_to(p) < 676.0:
				mine.append(vehicles[k])
				(lists[k] as Array).append(vehicles[i])
	for i in n:
		_near[vehicles[i]] = lists[i]


func is_stepping() -> bool:
	return _stepping


func work_left() -> int:
	return _work.size() - _work_i


func drive_some(n: int) -> void:
	_pack_obstacles()
	var end := mini(_work_i + n, _work.size())
	while _work_i < end:
		var v := _work[_work_i]
		_work_i += 1
		if vehicles.has(v):
			_drive(v, _work_dt)


func finish_step() -> void:
	_stepping = false
	_work.clear()
	_work_i = 0
	_update_ring_load()
	_cleanup()
	for v: TrafficVeh in vehicles:
		v.publish_pose()


## Fluchtpunkte für Straßensperren: Ausfahrten am Kartenrand (so weit davor: `back`) und, mit Fenster, Straßen, die vom Betrachter
## wegführen, in 90 bis 170 m Abstand (Auftrag 56).
func exit_points(back: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for lane in net.sinks:
		out.append(net.pos_at(lane, maxf(2.0, net.length[lane] - back)))
	if windowed():
		for i in net.probes_in(viewer, 90.0, 170.0):
			var away := (net.probe_pos[i] - viewer).normalized()
			if net.probe_dir[i].dot(away) > 0.75 and (net.cls[net.probe_lane[i]] == "primary" or net.cls[net.probe_lane[i]] == "secondary" or i % 3 == 0):
				out.append(net.probe_pos[i])
	return out


## Fenster um den Betrachter: Nach einem Sprung (Testmenü, Tod, Laden) gilt sofort der neue Ort, sonst verschwinden nur die, die zu weit
## weg sind. Busse bleiben (Fahrplan), Einsatzwagen, Wracks und Festgehaltene auch.
func _window_tick() -> void:
	if not windowed():
		return
	var jumped := viewer.distance_to(_window_at) > B.WINDOW_JUMP
	_window_at = viewer
	var i := vehicles.size() - 1
	while i >= 0:
		var v := vehicles[i]
		if v.state == "drive" and v.kind != "bus" and not v.is_emergency() and v.pos.distance_to(viewer) > (window if jumped else B.WINDOW_OUT):
			stats["left_window"] = int(stats.get("left_window", 0)) + 1
			remove_vehicle(v, "window")
		i -= 1
	if jumped:
		_fill(B.SPAWN_AWAY)


## Ein neues Fahrzeug am Rand des Fensters: Die Hälfte der Würfe bevorzugt Straßen, die zum Betrachter hinführen.
func _spawn_in_ring(kind_name: String) -> void:
	var spots := net.probes_in(viewer, B.WINDOW_IN, window)
	if spots.is_empty():
		return
	for _try in 6:
		var i := spots[rng.randi() % spots.size()]
		if net.probe_dir[i].dot((viewer - net.probe_pos[i]).normalized()) < -0.3 and rng.randf() < 0.75:
			continue
		if _try_place(net.probe_lane[i], net.probe_s[i], kind_name) != null:
			return
	stats["spawn_failed"] += 1


func _spawn_tick(dt: float) -> void:
	_window_tick()
	_spawn_timer -= dt
	if _spawn_timer > 0.0:
		return
	_spawn_timer = B.SPAWN_EVERY * rng.randf_range(0.6, 1.4)
	var want := density(hour)
	# Busse nach Fahrplan
	for bi in net.buses.size():
		if time >= _bus_next[bi]:
			var b: Dictionary = net.buses[bi]
			var hw: Array = b["headway"]
			var night := hour < 5.0 or hour > 23.0
			var gap: float = float(hw[1]) if night else float(hw[0])
			if _spawn_bus(bi, 0.0):
				_bus_next[bi] = time + gap * rng.randf_range(0.9, 1.1)
			else:
				_bus_next[bi] = time + 5.0
	var cars := count_kind(["car"])
	var bikes := count_kind(B.TWO_WHEELERS)
	var need_car := cars < int(want.x)
	var need_bike := bikes < int(want.y)
	if not need_car and not need_bike:
		return
	var kind_name := "car"
	if need_bike and (not need_car or rng.randf() < 0.3):
		kind_name = "bike"
	var lane: int = net.sources[rng.randi() % net.sources.size()]
	if windowed():
		# Einfahrten am Kartenrand, die im Fenster liegen, zählen mit; sonst kommt das Fahrzeug am Rand des Fensters dazu
		var near: Array[int] = []
		for k in net.sources:
			if net.pos_at(k, 0.0).distance_to(viewer) < window:
				near.append(k)
		if near.is_empty() or rng.randf() < 0.5:
			_spawn_in_ring(kind_name)
			return
		lane = near[rng.randi() % near.size()]
	var p0 := net.pos_at(lane, 0.0)
	if p0.distance_to(viewer) < B.SPAWN_AWAY:
		stats["spawn_failed"] += 1
		return
	var v := _make_vehicle(kind_name)
	v.route = _plan_route(lane)
	if v.route.is_empty():
		return
	_compute_rstart(v)
	v.ri = 0
	v.rs = 0.5
	_locate(v)
	_pose(v)
	v.snap_pose()
	# Platz: nichts in den ersten SPAWN_CLEAR Metern der Spur
	for o in lane_veh[lane]:
		if o.s - o.hl < B.SPAWN_CLEAR + v.hl * 2.0:
			stats["spawn_failed"] += 1
			return
	if not _is_free(v):
		stats["spawn_failed"] += 1
		return
	v.speed = minf(net.speed[lane] * 0.8, 9.0) if kind_name == "car" else 4.0
	v.from_edge = true
	if not _add(v):
		stats["spawn_failed"] += 1


func _spawn_bus(bi: int, start_rs: float) -> bool:
	var b: Dictionary = net.buses[bi]
	var v := _make_vehicle("bus")
	v.line_id = String(b["id"])
	v.pax_aboard = 3 + v.seed_value % 10           # der Bus kommt schon mit Leuten (Auftrag 56)
	for k in b["lanes"]:
		v.route.append(int(k))
	_compute_rstart(v)
	for st in b["stops"]:
		v.stops.append(float(st))
	v.kerbs = b.get_or_add("kerbs", [])
	v.rs = maxf(start_rs, 0.5)
	v.ri = 0
	_locate(v)
	v.lat = _kerb(v).x
	_pose(v)
	v.snap_pose()
	if net.is_arc[v.lane]:
		return false
	if start_rs < 1.0:
		if net.pos_at(v.lane, 0.0).distance_to(viewer) < B.SPAWN_AWAY:
			return false
		v.from_edge = true
	for o in lane_veh[v.lane]:
		if absf(o.s - v.s) < o.hl + v.hl + 6.0:
			return false
	if not _is_free(v, 0.8):
		return false
	# Haltestellen, die hinter dem Start liegen
	while v.next_stop < v.stops.size() and v.stops[v.next_stop] < v.front() + 1.0:
		v.next_stop += 1
	v.speed = 3.0
	return _add(v)


## Weg vom Bug des Busses bis zum Ende seiner Linie (Kartenrand).
func way_left(v: TrafficVeh) -> float:
	return route_end(v) - v.front()


## Der Bus wendet am Kartenrand (Auftrag 56, unter der Abblende von `TransitRide`): Er fährt auf der Linie weiter, die dort beginnt,
## wo seine endet. Was am Einlauf im Weg steht, verschwindet.
func turn_bus(v: TrafficVeh) -> bool:
	if v.kind != "bus" or net.buses.is_empty():
		return false
	var end := net.pos_at(v.route[v.route.size() - 1], net.length[v.route[v.route.size() - 1]])
	var best: Dictionary = {}
	var best_d := INF
	for b in net.buses:
		var d := net.pos_at(int(b["lanes"][0]), 0.0).distance_to(end)
		if d < best_d:
			best_d = d
			best = b
	lane_veh[v.lane].erase(v)
	for j in v.granted:
		if users.has(v.route[j]):
			users[v.route[j]].erase(v)
	v.granted.clear()
	v.route.clear()
	v.stops.clear()
	for k in best["lanes"]:
		v.route.append(int(k))
	for st in best["stops"]:
		v.stops.append(float(st))
	v.line_id = String(best["id"])
	v.kerbs = best.get_or_add("kerbs", [])
	_compute_rstart(v)
	v.ri = 0
	v.lane = v.route[0]
	v.rs = minf(B.BUS_TURN_IN, net.length[v.route[0]] - 1.0)
	_locate(v)
	v.lat = _kerb(v).x
	_pose(v)
	v.snap_pose()
	lane_veh[v.lane].append(v)
	v.state = "drive"
	v.speed = 4.0
	v.next_stop = 0
	while v.next_stop < v.stops.size() and v.stops[v.next_stop] < v.front() + 1.0:
		v.next_stop += 1
	v.pax_wait = -1
	v.pax_done = false
	v.next_j = -1
	v.next_df = INF
	v.stuck = 0.0
	v.still = 0.0
	v.wait = 0.0
	for o in vehicles.duplicate():
		if o != v and o.pos.distance_squared_to(v.pos) < 900.0 and obb_gap(v.pos, v.dir, v.hl + 5.0, v.hw + 0.4, o.pos, o.dir, o.hl, o.hw) < 0.0:
			remove_vehicle(o, "turn")
	return true


## Vor jedem Schritt: Wer braucht als Nächstes welchen Bogen (für den Vorrang), und die Reservierungen der Fahrzeuge, die
## ihren Bogen schon hinter sich haben, freigeben.
func _prepass() -> void:
	waiting.clear()
	_em_prepass()
	for v in vehicles:
		# Reservierungen freigeben, wenn das Heck den Bogen verlassen hat
		var i := 0
		while i < v.granted.size():
			var j: int = v.granted[i]
			var arc: int = v.route[j]
			var end_pos: float = v.rstart[j] + net.length[arc]
			if v.rear() > end_pos + 0.3 or v.ri > j + 1:
				v.granted.remove_at(i)
				if users.has(arc):
					users[arc].erase(v)
			else:
				i += 1
		v.next_j = -1
		v.next_df = INF
		var j2 := v.ri
		var fr := v.front()
		var far := fr + maxf(B.LOOK_AHEAD, v.stopping_distance() + B.OBSTACLE_PLAN_EXTRA)
		while j2 < v.route.size():
			var lane: int = v.route[j2]
			if net.is_arc[lane] and not v.granted.has(j2):
				var prev_lane: int = v.route[j2 - 1] if j2 > 0 else lane
				var line_pos: float = v.rstart[j2] - (_hold_of(v, prev_lane) if j2 > 0 else 0.0)
				v.next_j = j2
				v.next_df = line_pos - B.STOP_BEHIND_LINE - fr
				var arc: int = lane
				if not waiting.has(arc):
					waiting[arc] = []
				waiting[arc].append(v)
				break
			if v.rstart[j2] > far:
				break
			j2 += 1


func _cruise(v: TrafficVeh) -> float:
	match v.kind:
		"bike":
			if v.gear > 0:
				return float(B.BIKE_AI_KMH[clampi(v.gear - 2, 0, B.BIKE_AI_KMH.size() - 1)]) / 3.6 * v.pace * speed_scale
			return B.BIKE_SPEED * v.pace * speed_scale
		"scooter":
			return B.SCOOTER_SPEED * v.pace * speed_scale
		"police", "ambulance", "fire":
			return minf(net.speed[v.lane] * B.EM_SPEED_FACTOR, B.EM_SPEED_MAX) * minf(v.pace, 1.0)      # unter 1 nur mit plattem Reifen (Auftrag 67)
		_:
			return minf(minf(net.speed[v.lane] * v.pace, 13.0) * speed_scale, v.service_cap)


static func _krauss(gap: float, lead_v: float, comfort: float) -> float:
	var g := maxf(0.0, gap - B.MIN_GAP)
	var bt := comfort * B.REACTION
	return -bt + sqrt(bt * bt + lead_v * lead_v + 2.0 * comfort * g)


static func _stop_speed(dist: float, comfort: float) -> float:
	if dist < 0.12:
		return 0.0
	return sqrt(2.0 * comfort * dist)


func _drive(v: TrafficVeh, dt: float) -> void:
	v.prev_pos = v.pos
	v.prev_dir = v.dir
	v.age += dt
	v.honk_cd = maxf(0.0, v.honk_cd - dt)
	v.side_hold = false
	if v.horn_left > 0.0 or v.horn_wait >= 0.0:
		_react_to_horn(v, dt)
	if v.state == "wreck":
		v.speed = 0.0
		v.wreck_age += dt
		v.hail_stop = -1.0
		return
	if not v.track.is_empty():
		_follow_track(v, dt)
		return
	if v.limp and v.turn_t < 0.0:            # niemand lenkt mehr (Auftrag 67)
		_roll_out(v, dt)
		return
	if v.halt > 0.0:                         # jemanden angefahren: voll bremsen, dann stehen bleiben (Auftrag 66)
		v.braking = true
		v.speed = move_toward(v.speed, 0.0, v.halt * dt)
		if v.speed > 0.02:
			_move(v, dt)
			return
		v.halt = 0.0
		v.speed = 0.0
		if v.no_driver:                      # ausgerollt, niemand fährt ihn weiter (Auftrag 67)
			wreck(v)
			return
		if v.state == "drive":
			v.state = "dwell"
			v.dwell = v.halt_hold
			v.dwell_total = 0.0
			v.next_stop -= 1
		return
	if v.state == "dwell":
		v.speed = 0.0
		if (v.pax_hold or v.ride_hold) and v.dwell < B.BUS_HOLD_AT and v.pax_extra < B.BUS_HOLD_MAX:
			v.pax_extra += dt                # jemand steht noch an der Tür (Auftrag 56)
		else:
			v.dwell -= dt
		if v.dwell <= 0.0:
			v.state = "drive"
			if v.alarm:                          # die Angst ist vorbei, der Fahrer fährt weiter (Auftrag 67)
				v.alarm = false
				v.hazard = false
			if v.hail_stop >= 0.0:
				v.hail_stop = -1.0               # Fahrdienst: Gast ist drin oder draußen, weiter
				v.hazard = false
			elif v.extra_stop:
				v.extra_stop = false             # Polizeikontrolle (Auftrag 63): die Haltestelle kommt erst noch
			else:
				v.next_stop += 1
		return
	if v.turn_t >= 0.0:
		pursuit.tick_turn(v, dt)
		return
	if v.rev_left > 0.0:
		pursuit.reverse_step(v, dt)
		return
	var vt := _cruise(v) * (B.HORN_HASTE if v.horn_left > 0.0 else 1.0)
	var limit_kind := ""
	if v.siren:
		pursuit.steer_emergency(v, dt)
	# --- Kurventempo
	vt = minf(vt, _curve_limit(v))
	# --- Vordermann, Reservierung, Gleise: ein Lauf über den Weg
	var lead_gap := INF
	var lead_speed := 0.0
	var lead: TrafficVeh = null
	var stop_dist := INF
	var stop_kind := ""
	var fr := v.front()
	var j := v.ri
	var arc_blocked := false
	var side_speed := 99.0
	var far := fr + maxf(B.LOOK_AHEAD, v.stopping_distance() + B.OBSTACLE_PLAN_EXTRA)
	var aim := _lat_aim(v)                       # dorthin will es quer zur Spur
	while j < v.route.size():
		var lane: int = v.route[j]
		var base: float = v.rstart[j]
		for o: TrafficVeh in lane_veh[lane]:
			if o == v:
				continue
			var po: float = base + o.s
			if po <= v.rs:
				continue
			var gap := po - v.rs - v.hl - o.hl
			# Wer seitlich neben dem Weg steht oder fährt, ist kein Vordermann (Rettungsgasse, Vorbeifahren, Räder am Rand)
			var side := absf(o.lat - v.lat) - (B.BUS_SIDE if v.kind == "bus" else 0.0)      # der lange Bus schwenkt aus
			if (v.siren or v.passing) and gap > -1.0 and absf(o.speed) < 0.3 and absf(o.lat - aim) > v.hw + o.hw + 0.04:
				continue                     # steht: wie nah er heran darf, weiß der Seitenplan (`plan_free`)
			if side > v.hw + o.hw + 0.02:
				if absf(o.lat - aim) - (B.BUS_SIDE if v.kind == "bus" else 0.0) > v.hw + o.hw + 0.08:
					if v.siren and gap < 30.0:
						v.em_pass = true
					continue
				if gap < 0.3:
					v.side_hold = true       # schon Seite an Seite: den Versatz halten, bis er vorbei ist
					side_speed = o.speed
					continue
			if gap < lead_gap:
				lead_gap = gap
				lead_speed = o.speed
				lead = o
				if (o.arrived or o.state == "wreck") and not v.siren:
					lead_gap -= B.PASS_ROOM            # Platz lassen, um daran vorbeizuziehen
		if net.is_arc[lane]:
			for a2 in net.next[net.source[lane]]:
				if a2 == lane:
					continue
				for o: TrafficVeh in lane_veh[a2]:
					if base + o.s > v.rs and _tail_in_way(v, lane, o):
						var gap2 := base + o.s - v.rs - v.hl - o.hl
						if gap2 < lead_gap:
							lead_gap = gap2
							lead_speed = o.speed
			if not v.granted.has(j):
				var prev_lane: int = v.route[j - 1] if j > 0 else lane
				var line_pos: float = base - (_hold_of(v, prev_lane) if j > 0 else 0.0)
				var df := line_pos - B.STOP_BEHIND_LINE - fr
				var req := v.speed * v.speed / (2.0 * minf(B.REQUEST_BRAKE, v.comfort * 1.4)) + B.REQUEST_MIN
				if df < -0.5:
					_grant_direct(v, j)       # schon über der Haltelinie (Notfall): raus aus der Kreuzung
					stats["forced"] = int(stats.get("forced", 0)) + 1
					if OS.get_environment("TRAFFIC_DEBUG") != "":
						print("forced t=%.1f veh %d %s lane %d s=%.1f j=%d ri=%d df=%.2f arc %d speed %.1f age %.1f" % [time, v.id, v.kind, v.lane, v.s, j, v.ri, df, lane, v.speed, v.age])
				elif df < req and _try_grant(v, j):
					pass
				else:
					if df < stop_dist:
						stop_dist = maxf(df, 0.0)
						stop_kind = "line"
					arc_blocked = true
					# weiter hinten ist erst wichtig, wenn dieser Bogen frei ist
		if not arc_blocked:
			var zs: Array = net.zones[lane]
			for zi in zs.size():
				var z: Dictionary = zs[zi]
				var zs0: float = base + float(z["s0"])
				var zs1: float = base + float(z["s1"])
				if v.rear() > zs1 + 0.2:
					continue
				var dz := zs0 - B.RAIL_MARGIN - fr
				if fr > zs0 - 0.05:
					continue   # steckt schon drin oder hat die Zone erreicht: raus damit
				if v.in_zone and zs0 - fr < 5.0:
					continue   # steht schon im Gleis und die nächste Zone schließt sich gleich an: durch, nicht dazwischen halten
				var brake_dist := v.speed * v.speed / (2.0 * v.brake)
				var look := v.speed * v.speed / (2.0 * v.comfort) + 8.0
				if dz > look:
					continue
				if dz < brake_dist - 0.2 and v.speed > 1.0:
					continue   # kann nicht mehr halten: durch
				if _zone_closed(v, lane, zi, z, base, zs1):
					if dz < stop_dist:
						stop_dist = maxf(dz, 0.0)
						stop_kind = "rail"
					arc_blocked = true
					break
		if arc_blocked:
			break
		if base + net.length[lane] > far:
			break
		j += 1
	v.lead_gap = lead_gap
	v.lead = lead
	if v.side_hold and side_speed > 1.0:
		# neben einem anderen, aber über den Rand der Spur hinaus (parkende Autos): zurückfallen lassen
		var rg := pursuit.lat_range(v, v.route[mini(v.ri + (1 if net.is_arc[v.lane] else 0), v.route.size() - 1)], 0.0, false)
		if v.lat < rg.x - 0.1 or v.lat > rg.y + 0.1:
			vt = minf(vt, side_speed * 0.5)
			limit_kind = "vehicle"
	if lead_gap < INF:
		var vk := _krauss(lead_gap + (B.HORN_CLOSE_UP if v.horn_left > 0.0 else 0.0), lead_speed, v.comfort)
		if vk < vt:
			vt = vk
			limit_kind = "vehicle"
	# --- Einsatzfahrzeug: hält an der Zielmarke
	if v.target_rs >= 0.0 and not v.arrived:
		var td := v.target_rs - v.rs
		if td < stop_dist:
			stop_dist = maxf(td, 0.0)
			stop_kind = "target"
		if (td <= B.EM_ARRIVE_DIST and v.speed < 0.5) or (td <= 16.0 and v.still > 2.0):
			arrive(v)
			return
	if stop_dist < INF:
		var vs := _stop_speed(stop_dist, v.comfort)
		if vs < vt:
			vt = vs
			limit_kind = stop_kind
	# --- Platz machen (Rettungsgasse): rechts heran und langsam weiterrollen. Wo kein Platz zum Vorbeifahren ist (schmale Straße, Bogen,
	# Gleis), fährt es zügig weiter bis zur nächsten Lücke, statt mitten auf der Spur zu halten (Auftrag 56: daran stand der Bus)
	# Kommt der Wagen trotzdem nicht vorbei, schleicht es nicht ewig vor ihm her, sondern fährt ein Stück voraus und versucht es dort wieder.
	if not v.em_yield:
		v.em_crept = 0.0
	elif v.em_gap <= 9.0 or v.em_crept > B.EM_YIELD_PATIENCE:
		v.em_crept += dt
		if v.em_crept > B.EM_YIELD_PATIENCE + B.EM_YIELD_RUN:
			v.em_crept = 0.0
	if v.em_yield and v.em_crept <= B.EM_YIELD_PATIENCE and pursuit.can_be_passed(v, v.lane):
		var ys := B.EM_YIELD_SPEED if v.em_gap > 9.0 else B.EM_YIELD_CREEP
		if ys < vt:
			vt = ys
			limit_kind = "emergency"
	# --- Seitenplan: so weit ist der gewählte Versatz frei
	if v.siren or v.passing:
		var vp := _stop_speed(maxf(v.plan_free - 0.8, 0.0), v.comfort)
		if v.passing:
			vp = minf(vp, B.PASS_SPEED)
		if vp < vt:
			vt = vp
			limit_kind = "vehicle"
	if not pursuit.intruders.is_empty():
		var vi := pursuit.intruder_speed(v)
		if vi < vt:
			vt = vi
			limit_kind = "vehicle"
	# --- Die Polizei hält den Bus an (Auftrag 63): auf gerader Spur, nicht in einer Kreuzung
	if v.stop_order and v.kind == "bus" and not net.is_arc[v.lane] and v.s > v.hl + 1.0:
		vt = 0.0
		limit_kind = "stop"
		if v.speed < 0.3:
			v.stop_order = false
			v.extra_stop = true
			v.state = "dwell"
			v.dwell = B.BUS_ORDER_DWELL
			v.dwell_total = v.dwell
			v.pax_extra = 0.0
			v.speed = 0.0
			return
	# --- Haltestelle des Busses
	if v.kind == "bus" and v.next_stop < v.stops.size():
		var sd: float = float(v.stops[v.next_stop]) - fr
		if sd > -1.5:
			var vs2 := _stop_speed(maxf(sd, 0.0), v.comfort)
			if vs2 < vt:
				vt = vs2
				limit_kind = "stop"
			if sd < 0.5 and v.speed < 0.4:
				v.state = "dwell"
				v.dwell = rng.randf_range(B.BUS_DWELL_MIN, B.BUS_DWELL_MAX)
				v.dwell_total = v.dwell
				v.pax_extra = 0.0
				v.pax_done = false
				v.speed = 0.0
				var line := v.line_id
				var served: Dictionary = stats["stops_served"]
				var key := "%s:%d" % [line, v.next_stop]
				served[key] = int(served.get(key, 0)) + 1
				return
		else:
			v.next_stop += 1
	# --- Fahrdienst (Auftrag 66): rechts heranfahren und mit Warnblinker halten
	if v.hail_stop >= 0.0:
		var hd := v.hail_stop - fr
		if hd < -3.0:
			v.hail_stop = -1.0                       # abgedrängt und vorbeigefahren: dann eben beim nächsten Mal
		else:
			var vh := _stop_speed(maxf(hd, 0.0), v.comfort)
			if vh < vt:
				vt = vh
				limit_kind = "stop"
			if hd < B.HAIL_BLINK:
				v.hazard = true
			if hd < 0.6 and v.speed < 0.4:
				v.state = "dwell"
				v.dwell = B.HAIL_DWELL if v.service == "" else v.service_dwell
				v.dwell_total = v.dwell
				v.pax_extra = 0.0
				v.speed = 0.0
				stats["hail_stops"] = int(stats.get("hail_stops", 0)) + 1
				return
	# --- Hindernisse
	var ob_kind := 0.0
	if not obstacles.is_empty() and not v.siren and not v.passing:      # die anderen beiden sehen Hindernisse im Seitenplan
		var ob := _obstacle_speed(v)
		ob_kind = ob.y
		if ob.x < 98.0:
			if not v.obs_seen:
				v.obs_seen = true
				v.react_left = v.react
			if v.react_left > 0.0:
				v.react_left -= dt         # der Fahrer hat es noch nicht bemerkt: er fährt weiter wie bisher
			elif ob.x < vt:
				vt = ob.x
				limit_kind = "player" if ob.y > 0.5 else "ped"
		else:
			v.obs_seen = false
	else:
		v.obs_seen = false
	# Zuletzt zählt der gezeichnete Wagen, nicht die Spur: Beim Ausscheren und in engen Kurven (Bus) zeigt die Nase woandershin. Steht dort
	# jemand, hält er an
	if v.squeeze <= 0.0 and vt > 0.0 and _person_ahead(v):
		vt = 0.0
		limit_kind = "ped"
	v.block_kind = limit_kind
	if v.squeeze > 0.0:
		vt = minf(vt, B.SQUEEZE_SPEED)
		if v.speed > 0.5:
			v.squeeze -= dt
	var parked_car := limit_kind == "player" and ob_kind > 1.5        # ein abgestelltes Auto; um einen Menschen fährt niemand knapp herum
	# --- Hinter etwas, das nicht wegfährt (Einsatzwagen, Unfallauto, abgestelltes Auto): nach kurzem Warten daran vorbei
	if v.passing:
		v.held_up = v.held_up + dt if v.speed < 0.5 else maxf(v.held_up - dt, B.PASS_WAIT)
		pursuit.steer_civil(v, dt)
	elif not v.siren:
		var fixed := (parked_car and v.speed < 1.0) or (limit_kind == "vehicle" and lead != null and lead_gap < 12.0 \
				and (lead.state == "wreck" or lead.arrived or lead.passing or lead.state == "dwell" and lead.track.is_empty() and (lead.hail != "" or lead.service != "") or lead.held_up > B.PASS_WAIT and lead.speed < 0.3)) \
				or (v.blocked_by != 0 and v.still > 2.0)            # Körper an Körper (in der Kreuzung): seitlich daran vorbei
		if fixed and v.speed < 1.5 and v.state == "drive":
			v.held_up += dt
			if v.held_up > B.PASS_WAIT:
				pursuit.steer_civil(v, dt)
		elif v.speed > 1.5:
			v.held_up = 0.0
	# --- Tempo
	if vt >= v.speed:
		v.speed = minf(vt, v.speed + v.accel * dt)
	else:
		# Bequem bremsen, solange das Tempo nur knapp über dem Sollwert liegt; erst ein großer Rückstand ruft die volle Bremse
		var cap := v.brake if (v.speed - vt > B.URGENT_EXCESS + 0.15 * v.speed and v.speed > 2.0) else minf(v.brake, v.comfort * B.COMFORT_CAP)
		v.speed = maxf(vt, v.speed - cap * dt)
	v.braking = vt < v.speed - 0.2
	# --- Bewegen, wenn die neue Standfläche frei ist
	var moved := _move(v, dt)
	# --- Buchführung: stehen, festgefahren, Hupen
	var standing := v.speed < B.STUCK_SPEED
	if standing:
		v.still += dt
		if limit_kind == "" or limit_kind == "vehicle" or limit_kind == "line":
			v.stuck += dt
		else:
			v.stuck += dt * 0.5
		if limit_kind == "player" or limit_kind == "ped":
			v.block_time += dt
			if limit_kind == "ped" and v.block_time > B.SQUEEZE_AFTER:
				v.squeeze = B.SQUEEZE_TIME
		else:
			v.block_time = 0.0
	else:
		v.still = 0.0
		v.stuck = 0.0
		v.block_time = 0.0
	if v.siren:
		if v.state == "drive":
			pursuit.watch_emergency(v, dt)
	else:
		pursuit.watch_civil(v)
	if v.stuck > v.max_stuck:
		v.max_stuck = v.stuck
		if v.max_stuck > float(stats["max_stuck"]):
			stats["max_stuck"] = v.max_stuck
	if v.block_time > B.HORN_AFTER and v.honk_cd <= 0.0 and v.kind != "scooter":
		v.honk_cd = B.HORN_EVERY
		events.append({"type": "honk", "veh": v})
	if v.in_zone and standing:
		v.rail_still += dt
		if v.rail_still > v.max_rail_still:
			v.max_rail_still = v.rail_still
			if v.max_rail_still > float(stats["max_rail_still"]):
				stats["max_rail_still"] = v.max_rail_still
	elif not v.in_zone:
		v.rail_still = 0.0
	if v.next_df < 1.2 and v.next_j >= 0 and v.speed < 0.5:
		v.wait += dt
	elif v.next_j < 0 or v.speed >= 1.0:
		v.wait = 0.0
	if not moved:
		stats["blocked_by_check"] += 1


## Jemand hupt (Auftrag 63): `p`, `d` Mitte und Richtung des Hupenden, `id` seine Kennung im Verkehr. Autos vor ihm in seiner Richtung
## beeilen sich, rücken auf und halten sich rechts; wer ihm entgegen steht, setzt zurück. Gibt zurück, wie viele es betrifft.
func hear_horn(p: Vector2, d: Vector2, hl: float, hw: float, id := 0) -> int:
	var n := 0
	for o in vehicles:
		if o.id == id or o.siren or o.arrived or o.state == "wreck" or o.horn_wait >= 0.0:
			continue
		var rel := o.pos - p
		var gap := rel.dot(d) - hl - o.hl
		if gap < -1.0 or gap > B.HORN_CARS or absf(rel.cross(d)) > hw + o.hw + 0.5:
			continue
		var facing := o.dir.dot(d)
		if facing < -0.5:
			if o.speed > 0.4 or gap > 9.0 or o.kind == "bus" or o.state != "drive":
				continue
			o.horn_back = B.HORN_BACK
		elif facing < 0.3:
			continue
		o.horn_wait = 0.3 + 0.6 * fmod(absf(float(o.seed_value % 977)) * 0.137, 1.0)      # jeder Fahrer hat seine Reaktionszeit
		n += 1
	return n


func _react_to_horn(v: TrafficVeh, dt: float) -> void:
	v.horn_left = maxf(0.0, v.horn_left - dt)
	if v.horn_wait < 0.0:
		return
	v.horn_wait -= dt
	if v.horn_wait >= 0.0:
		return
	v.horn_wait = -1.0
	if v.horn_back > 0.0:
		if v.state == "drive" and v.turn_t < 0.0 and v.speed < 0.4 and not net.is_arc[v.lane]:
			v.rev_left = v.horn_back
		v.horn_back = 0.0
		return
	v.horn_left = B.HORN_ACTIVE
	if v.wait > 0.0:
		v.wait += B.YIELD_PATIENCE                # wartet an der Kreuzung: er traut sich früher
	if v.held_up > 0.0:
		v.held_up = maxf(v.held_up, B.PASS_WAIT)  # steht hinter etwas: gleich daran vorbei
	if v.state == "dwell" and v.dwell_total <= 0.0 and not v.alarm:
		v.dwell = minf(v.dwell, 0.5)              # steht nach einem Schreck (`hit_stop`), nicht an der Haltestelle


## Käme `v` mit der neuen Lage einem anderen näher, als es darf? (`old`: Lage vor dem Schritt; wer sich löst, darf immer)
func _hits(v: TrafficVeh, old: Dictionary) -> bool:
	_hit = null
	var around: Array[TrafficVeh] = _near.get(v, vehicles)
	for o in around:
		if o == v or o.pos.distance_squared_to(v.pos) > 400.0:
			continue
		var gn := obb_gap(v.pos, v.dir, v.hl, v.hw, o.pos, o.dir, o.hl, o.hw)
		if gn < 0.02 and gn < obb_gap(old["pos"], old["dir"], v.hl, v.hw, o.pos, o.dir, o.hl, o.hw) - 0.0005:
			v.blocked_by = o.id
			_hit = o
			return true
	return false


## Versatz ohne besonderen Grund: Räder halten sich rechts, alle anderen fahren in der Mitte.
func home_lat(v: TrafficVeh) -> float:
	if not v.kerbs.is_empty():
		return _kerb(v).x                                     # Bus an der Haltestelle: heran an den Bordstein
	return net.bike_side[v.lane] if v.kind == "bike" or v.kind == "scooter" else 0.0


## Gewünschter Versatz quer zur Spur: Seitenplan, Rettungsgasse, Räder rechts, sonst die Spurmitte.
func _lat_aim(v: TrafficVeh) -> float:
	if v.siren or v.passing or v.rev_left > 0.0:
		return v.lat_goal                                     # der Seitenplan (`TrafficPursuit`)
	if v.arrived:
		return v.lat
	if v.limp:
		return v.lat_goal
	var arc := net.is_arc[v.lane]
	var g := home_lat(v)
	if v.hail_stop >= 0.0 and v.hail_stop - v.front() < B.HAIL_PULL and not arc:
		g = minf(pursuit.lat_range(v, v.lane, B.HAIL_KERB, false).y, v.hail_lat)       # Fahrdienst: heran an den Rand
	if (v.em_yield or v.horn_left > 0.0 and v.kerbs.is_empty()) and not arc:
		g = maxf(g, pursuit.lat_range(v, v.lane, B.YIELD_KERB, false).y)      # Platz machen (nur auf geraden Spuren)
	return g


func _move(v: TrafficVeh, dt: float) -> bool:
	var end := route_end(v)
	var new_rs := v.rs + v.speed * dt
	if new_rs >= end:
		# am Ende des Weges angekommen
		if v.ride_lock:
			v.speed = 0.0                      # der Spieler ist an Bord: warten, bis er gewendet hat (`turn_bus`)
			return false
		if v.from_edge:
			stats["crossed"] += 1
		stats["left"] += 1
		remove_vehicle(v, "end")
		return true
	var old := {"rs": v.rs, "ri": v.ri, "s": v.s, "lane": v.lane, "pos": v.pos, "dir": v.dir, "lat": v.lat}
	v.rs = new_rs
	_locate_light(v)
	var lat_goal := v.lat if v.side_hold else _lat_aim(v)
	var lat_was := v.lat
	_shift(v, lat_goal, dt)
	_roll(v, old["pos"], old["dir"])
	# Gleiszone?
	v.in_zone = false
	for z in net.zones[v.lane]:
		if v.s + v.hl > float(z["s0"]) and v.s - v.hl < float(z["s1"]):
			v.in_zone = true
	# Prüfung: frei? Klemmt nur das Rücken zur Seite, geht es geradeaus weiter
	var blocked := _hits(v, old)
	if blocked and absf(v.lat - lat_was) > 0.0001:
		v.lat = lat_was
		v.lat_vel = 0.0
		_roll(v, old["pos"], old["dir"])
		blocked = _hits(v, old)
	if not blocked:
		v.blocked_by = 0
	if blocked:
		v.rs = old["rs"]
		v.ri = old["ri"]
		v.lat = old["lat"]
		_locate_light(v)
		v.pos = old["pos"]
		v.dir = old["dir"]
		v.lat_vel = 0.0
		if v.still > 0.6 and v.speed > 0.0 and _hit != null:
			_ease_off(v, old)
		v.speed = 0.0
		return false
	v.distance += v.speed * dt
	if v.leave_run > 0.0:
		v.leave_run -= v.speed * dt
		if v.leave_run <= 0.0:
			v.siren = false
	return true


## Seite an Seite verhakt (zwei in derselben Kurve): Zentimeter um Zentimeter vom anderen weg, bis es nach vorn wieder geht.
func _ease_off(v: TrafficVeh, old: Dictionary) -> void:
	var side := TrafficNet.right_of(v.dir)
	var away := -signf((_hit.pos - v.pos).dot(side))
	var rg := pursuit.lat_range(v, v.lane, B.EM_KERB, false)
	for way: float in [away, -away]:                              # über Kreuz kann auch die andere Seite die freie sein
		var to := clampf(v.lat + way * B.EASE_OFF, minf(rg.x, v.lat), maxf(rg.y, v.lat))
		v.pos = (old["pos"] as Vector2) + side * (to - v.lat)
		if to != v.lat and not _hits(v, old):
			v.lat = to
			return
	v.pos = old["pos"]


## Zur Seite rücken mit begrenzter Querbeschleunigung: weich an, weich aus, und nie schneller, als der Wagen dabei vorwärts kommt.
func _shift(v: TrafficVeh, goal: float, dt: float) -> void:
	var was := v.lat
	var going := absf(v.speed)
	if not v.kerbs.is_empty() and not v.em_yield and not v.passing and absf(goal - was) < 0.05 + going * dt * 0.3:
		v.lat = goal if going > 0.05 else was                  # Bus: Die Anfahrt an den Bordstein ist schon eine weiche Linie
		v.lat_vel = (v.lat - was) / dt
		return
	var hurry := v.siren or v.passing or v.rev_left > 0.0
	var rate := minf(going * TrafficPursuit.slope(v), B.LAT_RATE_EM if v.siren else B.LAT_RATE * 1.6) if hurry \
			else minf(going * B.LAT_SLOPE, B.LAT_RATE)
	var acc := B.LAT_ACCEL_EM if v.siren else (B.LAT_ACCEL * 1.6 if hurry else B.LAT_ACCEL)
	var left := goal - was
	var want := signf(left) * minf(rate, sqrt(2.0 * acc * 0.8 * absf(left)))
	v.lat_vel = clampf(move_toward(v.lat_vel, want, acc * dt), -rate, rate)
	if absf(left) <= absf(v.lat_vel) * dt + 0.001 and going > 0.05:
		v.lat = goal
		v.lat_vel = 0.0
	else:
		v.lat = was + v.lat_vel * dt


## Wie `_locate`, aber mit weniger Listenarbeit im Normalfall.
func _locate_light(v: TrafficVeh) -> void:
	var last := v.route.size() - 1
	var old_lane := v.lane
	while v.ri < last and v.rs >= v.rstart[v.ri + 1]:
		v.ri += 1
	while v.ri > 0 and v.rs < v.rstart[v.ri]:
		v.ri -= 1
	var lane: int = v.route[v.ri]
	v.s = v.rs - v.rstart[v.ri]
	if lane != old_lane:
		lane_veh[old_lane].erase(v)
		lane_veh[lane].append(v)
		v.lane = lane


## Tempo, mit dem alle Kurven voraus noch zu schaffen sind: Es bremst rechtzeitig, aber nicht früher als nötig (Auftrag 63).
func _curve_limit(v: TrafficVeh) -> float:
	var kind := 2 if v.siren else (0 if v.kind == "bus" else 1)
	var brake: float = TrafficNet.PROFILE_BRAKE[kind]
	var best := net.profile_at(kind, v.lane, v.s)
	var reach := v.speed * v.speed / (2.0 * brake) + 4.0
	for j in range(v.ri + 1, v.route.size()):
		var d: float = v.rstart[j] - v.rs
		if d > reach:
			break
		var lim := net.profile_at(kind, v.route[j], 0.0)
		best = minf(best, sqrt(lim * lim + 2.0 * brake * d))
	return best * (0.8 if v.kind == "bike" or v.kind == "scooter" else 1.0)         # am Rand ist ihr Bogen enger als die Spurmitte


# ====================================================================================================== Kreuzungen

## Abstand der Front zur Haltelinie: Busse halten weiter zurück, damit ihr langer Körper nicht in die Kreuzung ragt.
func _hold_of(v: TrafficVeh, lane: int) -> float:
	return net.hold[lane] + (net.bus_hold[lane] if v.kind == "bus" else 0.0)


func _try_grant(v: TrafficVeh, j: int, chained := false) -> bool:
	var arc: int = v.route[j]
	# Kreisel: Einfahrt nur, wenn der Ring nicht zu voll ist
	var ring_id := net.arc_ring[arc]
	var pushy := v.siren and v.wait > B.EM_PATIENCE        # Sonderrecht: an Stehenden vorbei in die Kreuzung (die Standfläche wird beim Fahren geprüft)
	if ring_id >= 0 and net.prio[arc] == 1 and not v.siren:
		if ring_load[ring_id] + 2.0 * v.hl + 1.0 > B.RING_FILL * float(net.ring_length[ring_id]):
			stats["refused"] += 1
			v.refuse = "ring"
			return false
	# Festgefahren: Nach langer Wartezeit zählt auch für andere nur noch, wer sich in der Kreuzung bewegt
	if v.wait > B.GRIDLOCK_PATIENCE:
		pushy = true
	# kreuzende Bögen belegt? (mit einem Bus beteiligt zählt die lange Standfläche)
	for c in net.conflicts[arc]:
		if users.has(c) and not users[c].is_empty() and not ((pushy or v.wait > 2.0) and _all_still(users[c], v, pushy)):
			stats["refused"] += 1
			v.refuse = "conflict %d" % c
			return false
	for c in net.conflicts_big[arc]:
		if users.has(c):
			for u: TrafficVeh in users[c]:
				if u != v and (u.kind == "bus" or v.kind == "bus") and not (pushy and absf(u.speed) < 0.3):
					# Wer auf einem Schwesterbogen (gleicher Anfang) hinter mir fährt, folgt mir und steht nicht im Weg
					if net.is_arc[v.lane]:
						var src_lane: int = net.source[v.lane]
						if u.lane == src_lane or (net.is_arc[u.lane] and net.source[u.lane] == src_lane and u.s < v.s):
							continue
					stats["refused"] += 1
					v.refuse = "conflict_bus %d" % c
					return false
	# Steht jemand mit seinem Körper im Weg (wartend an einer anderen Haltelinie), fährt man nicht hinein
	if not (pushy and v.siren) and _body_in_way(v, j):
		stats["refused"] += 1
		v.refuse = "body"
		return false
	# Sonderrecht (Auftrag 55): Ein Einsatzfahrzeug an der Haltelinie hat Vorrang vor jedem, dessen Bogen den seinen kreuzt
	if not v.siren:
		for c in net.conflicts[arc]:
			if not waiting.has(c):
				continue
			for u: TrafficVeh in waiting[c]:
				if u != v and u.siren and u.state == "drive" and u.next_df < B.EM_JUNCTION_HORIZON and u.still < B.EM_DEFER_STILL:
					stats["yielded_to_emergency"] = int(stats.get("yielded_to_emergency", 0)) + 1
					v.refuse = "emergency %d" % u.id
					return false
	# Vorrang: Wer vorfahrtberechtigt kommt, geht vor (solange man nicht schon lange wartet)
	if v.wait < B.YIELD_PATIENCE and not v.siren:
		for y in net.yield_to[arc]:
			if not waiting.has(y):
				continue
			for u: TrafficVeh in waiting[y]:
				if u == v or u.next_df > 40.0 or u.refuse == "body":
					continue
				var eta := maxf(u.next_df, 0.0) / maxf(u.speed, 2.0)
				if eta < B.YIELD_HORIZON:
					stats["refused"] += 1
					v.refuse = "yield %d" % u.id
					return false
	# Reihum (Auftrag 63): Wer an einer kreuzenden Haltelinie schon lange steht, kommt vor denen dran, die gerade erst ankommen
	if not v.siren and _someone_waits_longer(v, arc):
		stats["refused"] += 1
		v.refuse = "turn"
		return false
	# hinter der Kreuzung muss das ganze Fahrzeug Platz haben
	var room := _room_after(v, j)
	# im Kreisel genügt die halbe Wagenlänge (der Ring fließt weiter), sonst müsste jeder Wagen eine ganze Lücke finden
	var need := (v.hl + B.STORAGE_EXTRA + 0.6) if net.prio[arc] == 10 else (2.0 * v.hl + B.STORAGE_EXTRA)
	if v.wait > B.ROOM_PATIENCE:
		need = v.hl * 0.5     # wer lange wartet, darf in eine knappere Lücke (die Standfläche bleibt durch die Prüfung beim Fahren sicher)
	if v.siren:
		need = -INF           # es fährt an den Wartenden vorbei
	if room < need:
		stats["refused"] += 1
		v.refuse = "room %.1f" % room
		return false
	# Liegt hinter dem Bogen ein kurzes Stück Gleis bis zur nächsten Haltelinie, muss auch der folgende Bogen frei sein
	if not chained and j + 2 < v.route.size() and net.is_arc[v.route[j + 2]] and not net.is_arc[v.route[j + 1]] and not v.granted.has(j + 2):
		var mid_lane: int = v.route[j + 1]
		for z: Dictionary in net.zones[mid_lane]:
			if float(z["s1"]) > net.length[mid_lane] - _hold_of(v, mid_lane) - 1.0 and not _try_grant(v, j + 2, true):
				return false
	_grant_direct(v, j)
	v.wait = 0.0
	stats["grants"] += 1
	return true


## Ist das Heck von `o` (auf einem Schwesterbogen, der am selben Punkt beginnt) noch dort, wo `v` auf seinem Bogen `lane` durchwill?
func _tail_in_way(v: TrafficVeh, lane: int, o: TrafficVeh) -> bool:
	var s := o.s - o.hl
	if s < 2.0:
		return true
	if s > net.length[lane]:
		return false
	var mine := net.pos_at(lane, s)
	if absf(v.lat) > 0.1:
		mine += TrafficNet.right_of(net.dir_at(lane, s)) * v.lat
	return mine.distance_to(o.pos - o.dir * o.hl) < v.hw + o.hw + 0.35


func _someone_waits_longer(v: TrafficVeh, arc: int) -> bool:
	var after := B.TURN_PATIENCE * (1.7 if net.prio[arc] == 10 else 1.0)          # der Kreisel selbst lässt erst später jemanden vor
	for c in net.conflicts_big[arc]:
		if not waiting.has(c):
			continue
		for u: TrafficVeh in waiting[c]:
			if u != v and u.wait > after and u.wait < after + 12.0 and u.wait > v.wait + 2.0 and u.state == "drive" \
					and u.refuse.begins_with("conflict") and (u.kind == "bus" or v.kind == "bus" or net.conflicts[arc].has(c)):
				return true
	return false


## Stehen alle in `list`? Ohne `any` zählen nur die, die `v` selbst im Weg stehen (sie warten auf ihn: dann muss er fahren).
func _all_still(list: Array, v: TrafficVeh, any: bool) -> bool:
	for u: TrafficVeh in list:
		if absf(u.speed) > 0.3 or not (any or (u.blocked_by == v.id and u.still > 1.5)):
			return false
	return true


## Steht ein anderes Fahrzeug (wartend) dort, wo der Körper von `v` auf dem Bogen `j` entlangfährt?
func _body_in_way(v: TrafficVeh, j: int) -> bool:
	var arc: int = v.route[j]
	var mid := net.pos_at(arc, net.length[arc] * 0.5)
	var route_lanes := {}
	for k in range(maxi(v.ri, 0), mini(j + 2, v.route.size())):
		route_lanes[v.route[k]] = true
	for u in vehicles:
		if u == v or u.speed > 0.5 or route_lanes.has(u.lane):
			continue
		if u.pos.distance_squared_to(mid) > 900.0:
			continue
		var d := 0.0
		while d <= net.length[arc]:
			var pp := net.pos_at(arc, d)
			if obb_gap(pp, net.dir_at(arc, d), v.hl, v.hw + 0.1, u.pos, u.dir, u.hl, u.hw) < 0.0:
				return true
			d += 2.0
	return false


## Freie Länge hinter dem Ende des Bogens `j` bis zum ersten Hindernis (Fahrzeug, Haltelinie eines belegten Bogens).
func _room_after(v: TrafficVeh, j: int) -> float:
	var arc: int = v.route[j]
	var pe: float = v.rstart[j] + net.length[arc]
	var room := 40.0
	# Wer den Bogen schon hat und noch nicht dahinter ist, beansprucht Platz
	if users.has(arc):
		for u: TrafficVeh in users[arc]:
			if u != v and u.lane != net.next[arc][0]:
				room -= 2.0 * u.hl + 1.0
	var k := j + 1
	while k < v.route.size() and v.rstart[k] < pe + 40.0:
		var lane: int = v.route[k]
		var base: float = v.rstart[k]
		for o: TrafficVeh in lane_veh[lane]:
			if o == v:
				continue
			room = minf(room, base + o.s - o.hl - pe + o.speed * B.STORAGE_LOOKAHEAD)
		if net.is_arc[lane]:
			var users_here: Array = users.get(lane, [])
			var mine := false
			for u in users_here:
				if u == v:
					mine = true
			if not mine and not users_here.is_empty():
				var prev_hold: float = _hold_of(v, v.route[k - 1])
				room = minf(room, base - prev_hold - pe)
		k += 1
	return room


func _update_ring_load() -> void:
	for i in ring_load.size():
		ring_load[i] = 0.0
	for v in vehicles:
		var r := net.ring[v.lane]
		if r >= 0 and r < ring_load.size():
			ring_load[r] += 2.0 * v.hl


# ====================================================================================================== Gleise

func _zone_closed(v: TrafficVeh, lane: int, zi: int, z: Dictionary, _base: float, zs1: float) -> bool:
	# 1. Kommt oder steht ein Zug? Auch an Zonen, die sich unmittelbar anschließen (sonst bliebe man dazwischen im Gleis stehen)
	if _tram_blocks(v, lane, zi, z):
		return true
	var pos := zs1
	var moved_on := true
	while moved_on:
		moved_on = false
		for k in range(v.ri, v.route.size()):
			var base2: float = v.rstart[k]
			if base2 > pos + 4.0:
				break
			var zs: Array = net.zones[v.route[k]]
			for zi2 in zs.size():
				var z2: Dictionary = zs[zi2]
				if base2 + float(z2["s0"]) <= pos + 4.0 and base2 + float(z2["s1"]) > pos + 0.01:
					if _tram_blocks(v, v.route[k], zi2, z2):
						return true
					pos = base2 + float(z2["s1"])
					moved_on = true
	if v.siren:
		return false                       # Einsatzfahrzeuge fahren an den Wartenden vorbei
	# 2. Hinter der Zone muss das ganze Fahrzeug Platz haben (nie im Gleis stehen)
	var need := 2.0 * v.hl + B.STORAGE_EXTRA
	var room := _room_from(v, zs1)
	if room < need:
		return true
	# 3. Liegt gleich hinter der Zone eine Haltelinie, muss die Kreuzung schon frei gegeben sein: Sonst wartet das Fahrzeug an der
	# Linie und steht mit dem Heck im Gleis (Auftrag 56: bis 14,7 s an zwei Kreuzungen der großen Karte)
	for k in range(v.ri + 1, v.route.size()):
		if v.rstart[k] > pos + need:
			break
		if net.is_arc[v.route[k]] and v.rstart[k] > pos - 0.6 and not v.granted.has(k):
			if v.speed < 0.5:
				v.wait = maxf(v.wait, v.still)        # die Geduld an der Kreuzung zählt schon hier
			if not _try_grant(v, k):
				return true
			break
	return false


func _tram_blocks(v: TrafficVeh, lane: int, zi: int, z: Dictionary) -> bool:
	if not tram_probe.is_valid():
		return false
	var key := lane * 16 + zi
	var horizon := 9.5 if v.kind == "bus" else 6.5
	var ck := key * 2 + (1 if v.kind == "bus" else 0)
	var entry: Array = _rail_cache.get(ck, [-99.0, false])
	if time - float(entry[0]) >= B.RAIL_ASK_EVERY:
		var mid := net.pos_at(lane, (float(z["s0"]) + float(z["s1"])) * 0.5)
		var blocked: bool = tram_probe.call(Vector3(mid.x, 0.0, mid.y), B.RAIL_RADIUS, horizon + B.RAIL_EXTRA_HORIZON)
		entry = [time, blocked]
		_rail_cache[ck] = entry
	return bool(entry[1])


## Freie Länge ab Wegmaß `pos` bis zum ersten Fahrzeug oder zu einer Haltelinie vor einem belegten Bogen.
func _room_from(v: TrafficVeh, pos: float) -> float:
	var room := 40.0
	# Schließt sich gleich die nächste Gleiszone an, zählt der Platz erst dahinter
	var moved_on := true
	while moved_on:
		moved_on = false
		for k2 in range(v.ri, v.route.size()):
			var base2: float = v.rstart[k2]
			if base2 > pos + 4.0:
				break
			for z: Dictionary in net.zones[v.route[k2]]:
				if base2 + float(z["s0"]) <= pos + 4.0 and base2 + float(z["s1"]) > pos + 0.01:
					pos = base2 + float(z["s1"])
					moved_on = true
	var k := v.ri
	while k < v.route.size():
		var lane: int = v.route[k]
		var base: float = v.rstart[k]
		if base > pos + 40.0:
			break
		for o: TrafficVeh in lane_veh[lane]:
			if o == v:
				continue
			var rear_o: float = base + o.s - o.hl
			if rear_o >= pos - 0.5:
				room = minf(room, rear_o - pos)
		if net.is_arc[lane] and k > 0 and not v.granted.has(k):
			var line_pos: float = base - _hold_of(v, v.route[k - 1])
			if line_pos >= pos - 0.5:
				for c in net.conflicts[lane]:
					if users.has(c) and not users[c].is_empty():
						room = minf(room, line_pos - pos)
						break
		k += 1
	return room


# ====================================================================================================== Hindernisse

## Jemand steht am Übergang und will hinüber (Auftrag 56, `Crossings`): Es hält, wer noch bequem kann; wer schon zu nah ist, fährt durch.
func _yields(v: TrafficVeh, o: Dictionary) -> bool:
	var gap := obb_gap(v.pos, v.dir, v.hl, v.hw, o["pos"], o["dir"], float(o["hl"]), float(o["hw"]))
	return gap > 0.2 and (v.speed < 2.5 or gap > v.stopping_distance() + 1.5)


## (Tempo, Grund: 0 Passant, 1 Spieler zu Fuß, 2 ein Auto) für das nächste Hindernis im Korridor vor dem Fahrzeug.
## Ort und Größe der Hindernisse als flache Listen: Jeder Wagen siebt alle Leute ringsum, das kostete als Wörterbuch mehr als das Fahren selbst.
var _ob_at := PackedVector2Array()
var _ob_size := PackedFloat32Array()


func _pack_obstacles() -> void:
	var n := obstacles.size()
	_ob_at.resize(n)
	_ob_size.resize(n)
	for i in n:
		var o: Dictionary = obstacles[i]
		_ob_at[i] = o["pos"]
		_ob_size[i] = maxf(float(o["hl"]), float(o["hw"])) * 1.5


func _obstacle_speed(v: TrafficVeh) -> Vector2:
	var near: Array = []
	var look := maxf(B.OBSTACLE_REACH, v.stopping_distance() + B.OBSTACLE_PLAN_EXTRA)
	var reach := look + v.hl
	var reach_sq := reach * reach
	# Auftrag 56, Leistung: Bleibt das Fahrzeug auf seiner Spur, zählt nur, was davor liegt. Der Fächer (45 Grad und breiter) deckt jede
	# Krümmung einer Spur ab; die vielen Leute auf dem Gehweg neben und hinter dem Wagen fallen so vor der teuren Rechnung weg.
	var fan := not net.is_arc[v.lane] and net.length[v.lane] - v.s > look
	var side_room := v.hw + v.hl + B.OBSTACLE_MARGIN + v.speed * B.OBSTACLE_SPEED_MARGIN + absf(v.lat) + 1.0
	var me := v.pos
	var ahead := v.dir
	var back := v.hl + 1.0
	for i in _ob_at.size():
		var off := _ob_at[i] - me
		if off.length_squared() >= reach_sq:
			continue
		if fan:
			var fwd := off.dot(ahead)
			var size := _ob_size[i]
			if fwd < -(back + size) or absf(off.cross(ahead)) > maxf(fwd, 0.0) + side_room + size:
				continue
		near.append(obstacles[i])
	if near.is_empty():
		return Vector2(99.0, 0.0)
	var margin := B.OBSTACLE_MARGIN + v.speed * B.OBSTACLE_SPEED_MARGIN
	if v.kind == "bus" and v.lat > 0.5:
		margin = B.BUS_KERB_MARGIN                 # am Bordstein: wer auf dem Gehweg wartet, steht nicht im Weg (Auftrag 56)
	if v.squeeze > 0.0:
		margin = minf(margin, B.SQUEEZE_MARGIN)
	for i in range(near.size() - 1, -1, -1):
		if near[i].has("wish") and not _yields(v, near[i]):
			near.remove_at(i)
	var best_d := INF
	var best_player := 0.0
	var round_ := v.hl + v.hw + margin
	var d := B.OBSTACLE_SAMPLE
	while d <= look:
		var p := v.rs + d
		var j := v.ri
		var last := v.route.size() - 1
		while j < last and p >= v.rstart[j + 1]:
			j += 1
		var lane: int = v.route[j]
		var s: float = clampf(p - v.rstart[j], 0.0, net.length[lane])
		var frame := net.frame_at(lane, s)
		var pp := frame[0]
		var dd := frame[1]
		if absf(v.lat) > 0.01:
			pp += TrafficNet.right_of(dd) * v.lat
		for o: Dictionary in near:
			var apart := round_ + float(o["hl"]) + float(o["hw"])
			if pp.distance_squared_to(o["pos"]) > apart * apart:
				continue                                # Umkreise berühren sich nicht: Der genaue Abstand kann nicht unter null liegen
			var gap := obb_gap(pp, dd, v.hl, v.hw + margin, o["pos"], o["dir"], float(o["hl"]), float(o["hw"]))
			if gap < 0.0 and d < best_d:
				best_d = d
				v.block_at = o["pos"]
				best_player = 0.0 if String(o["kind"]) == "ped" else (2.0 if float(o["hl"]) > 1.0 else 1.0)
		if best_d < INF:
			break
		d += B.OBSTACLE_SAMPLE
	if best_d == INF:
		return Vector2(99.0, 0.0)
	return Vector2(_stop_speed(maxf(0.0, best_d - (B.PASS_ROOM + 1.3 if best_player > 1.5 else 1.3)), v.comfort), best_player)


# ====================================================================================================== Aufräumen

func _cleanup() -> void:
	var list := vehicles.duplicate()
	for v: TrafficVeh in list:
		var far := v.pos.distance_to(viewer) > B.VISIBLE_RADIUS and not (seen_fn.is_valid() and bool(seen_fn.call(v.pos)))
		if v.state == "wreck":
			if v.wreck_age > B.WRECK_REMOVE and far and not v.ride_lock and not v.ride_hold:      # der Spieler ist noch darin (Auftrag 67)
				stats["removed_wreck"] += 1
				remove_vehicle(v, "wreck")
			continue
		if v.ride_lock:
			continue                               # der Spieler sitzt drin (Auftrag 56)
		var limit := B.STUCK_REMOVE if far else B.STUCK_REMOVE_NEAR
		if v.stuck > limit:
			stats["removed_stuck"] += 1
			remove_vehicle(v, "stuck")


## Der Fahrer ist tot (Auftrag 67). `side` < 0: das Auto zieht nach links, > 0 nach rechts.
func let_roll(v: TrafficVeh, side: float) -> void:
	if v.limp:
		return
	v.limp = true
	v.limp_t = 0.0
	v.halt = 0.0
	v.rev_left = 0.0
	v.passing = false
	v.siren = false
	v.hail_stop = -1.0
	var room := pursuit.lat_range(v, v.lane, B.LIMP_KERB if side > 0.0 else 0.0, false)
	v.lat_goal = v.lat if net.is_arc[v.lane] else (room.y if side > 0.0 else room.x)


## Ausrollen: Fuß vom Gas, niemand bremst. Danach bleibt es liegen wie nach einem Unfall.
func _roll_out(v: TrafficVeh, dt: float) -> void:
	v.limp_t += dt
	v.braking = false
	if v.state == "drive":
		var least := B.LIMP_CREEP if (v.in_zone or net.is_arc[v.lane]) and v.limp_t < B.LIMP_CREEP_TIME else 0.0
		v.speed = maxf(v.speed - B.LIMP_DECEL * dt, minf(least, v.speed + B.LIMP_DECEL * dt))
		var was := v.speed
		if was > 0.05:
			_move(v, dt)
			if v.speed > 0.05:
				return
			if was > 2.0:
				events.append({"type": "bump", "veh": v, "speed": was})
	wreck(v)


## Das Fahrzeug bleibt liegen (Unfall): Warnblinker, steht und blockiert.
func wreck(v: TrafficVeh) -> void:
	v.state = "wreck"
	v.hazard = true
	v.speed = 0.0
	v.wreck_age = 0.0


## Prüfung: Zahl der überlappenden Paare mit mehr als `tolerance` Meter Eindringtiefe (für die Prüfskripte).
func overlaps(tolerance := 0.05) -> int:
	var n := 0
	for i in vehicles.size():
		for k in range(i + 1, vehicles.size()):
			var a: TrafficVeh = vehicles[i]
			var b: TrafficVeh = vehicles[k]
			if a.pos.distance_squared_to(b.pos) > 400.0:
				continue
			if obb_gap(a.pos, a.dir, a.hl, a.hw, b.pos, b.dir, b.hl, b.hw) < -tolerance:
				n += 1
	return n

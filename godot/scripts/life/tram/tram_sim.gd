extends RefCounted
## Simulation der Stadtbahn (Auftrag 54, Teil Bahn): Fahrplan, Fahrprofil, Halt, Abstand der Züge. Reine Daten in festen Schritten,
## ohne Szenenbaum, deshalb ohne Spiel prüfbar. Hindernisse im Gleis meldet das System von außen (`Train.obs_s`).
##
## Jeder Zug hat Strecke `s` (Zugspitze, Meter auf dem Gleis), Tempo `v` und Beschleunigung `a`. Der Regler folgt dem Soll-Tempo, das
## kleinste aus: Höchsttempo der Strecke (Kurven), Bremskurve zum nächsten Halt (Bahnsteig, Hindernis, Zug davor). Die Bremskurve
## ist die Geschwindigkeit, aus der eine Bremsung mit begrenztem Ruck gerade noch am Ziel endet; die Beschleunigung ändert sich
## nur um JERK je Sekunde. Nur wenn es damit nicht mehr reicht, gilt die Notbremsung (größere Grenzen, `Train.emergency`).

const B = preload("res://scripts/life/tram/tram_balance.gd")
const Track = preload("res://scripts/life/tram/tram_track.gd")


class Train extends RefCounted:
	var id := 0
	var track := 0
	var line := 0
	var s := 0.0                  # Zugspitze
	var prev_s := 0.0             # Stand vor dem letzten Schritt (die Darstellung blendet dazwischen über)
	var v := 0.0
	var a := 0.0
	var prev_v := 0.0
	var state := "run"            # "run" oder "dwell"
	var served := false           # Halt schon gehabt
	var dwell := 24.0             # Haltezeit dieses Zuges
	var dwell_t := 0.0
	var doors := 0.0              # 0 zu .. 1 offen
	var obs_s := INF              # Strecke, ab der etwas im Gleis steht (vom System gemeldet)
	var emergency := false
	var blocked := false          # steht oder bremst wegen Hindernis oder Zug davor
	var blocked_by := ""          # "obstacle", "train" oder ""
	var spawned_at := 0.0
	var arrived_at := -1.0
	var stop_error := 0.0         # bei der Ankunft: Zugspitze minus Haltepunkt
	var max_accel := 0.0          # größte Werte seit dem Start (Prüfung)
	var max_decel := 0.0
	var max_jerk := 0.0
	var max_decel_normal := 0.0   # nur ohne Notbremsung
	var max_jerk_normal := 0.0
	var emergency_time := 0.0
	var bell := false             # wird gesetzt, wenn die Klingel läuten soll (das System löscht es)
	var node: Node = null         # Darstellung (vom System gesetzt)

	func copy_state() -> Train:
		var t := Train.new()
		t.id = id
		t.track = track
		t.line = line
		t.s = s
		t.prev_s = prev_s
		t.v = v
		t.a = a
		t.state = state
		t.served = served
		t.dwell = dwell
		t.dwell_t = dwell_t
		t.emergency = emergency
		return t


var tracks: Array = []
var trains: Array = []
var time := 0.0
var length := 58.5                    # Länge des Zuges
var night := false
var events: Array = []                # [Name, Zug] seit dem letzten `take_events()`
var next_spawn: Array = []            # je Gleis
var nominal_arrive: Array = []        # je Gleis: Sekunden von der Einfahrt bis zum Stehen am Halt (Fahrt ohne Hindernis)
var nominal_leave: Array = []
var nominal_run: Array = []
var spawn_enabled := true
var _rng: Array = []
var _next_id := 1
var _counter: Array = []


func setup(track_list: Array, train_length: float) -> void:
	tracks = track_list
	length = train_length
	for i in tracks.size():
		var r := RandomNumberGenerator.new()
		r.seed = B.SEED + i * 7919
		_rng.append(r)
		_counter.append(0)
		next_spawn.append(0.0)
		nominal_arrive.append(0.0)
		nominal_leave.append(0.0)
		nominal_run.append(0.0)
	_calibrate()


func headway() -> float:
	return B.HEADWAY_NIGHT if night else B.HEADWAY_DAY


func take_events() -> Array:
	var e := events
	events = []
	return e


## Züge eines Gleises, vorderster zuerst.
func trains_on(track: int) -> Array:
	var out := []
	for t in trains:
		if t.track == track:
			out.append(t)
	out.sort_custom(func(x, y): return x.s > y.s)
	return out


func _leader(tr: Train) -> Train:
	var best: Train = null
	for t in trains:
		if t != tr and t.track == tr.track and t.s > tr.s and (best == null or t.s < best.s):
			best = t
	return best


# ------------------------------------------------------------------------------------------------ Schritt

func step(dt: float) -> void:
	time += dt
	if spawn_enabled:
		for i in tracks.size():
			if time >= next_spawn[i]:
				_try_spawn(i)
	var gone := []
	for tr in trains:
		_update(tr, dt, _leader(tr), true)
		var track = tracks[tr.track]
		if tr.s - length > track.length - track.ext + 6.0:
			gone.append(tr)
	for tr in gone:
		trains.erase(tr)
		events.append(["removed", tr])


func _try_spawn(i: int) -> bool:
	var track = tracks[i]
	var s0: float = track.ext - B.SPAWN_BEHIND
	var v0: float = minf(B.VMAX, track.cap_at(s0))
	# Platz am Einlauf: der letzte Zug muss weit genug weg sein
	var last: Train = null
	for t in trains:
		if t.track == i and (last == null or t.s < last.s):
			last = t
	if last != null:
		# Der Neue muss notfalls hinter dem Zug davor zum Stehen kommen können (Bremsweg mit Ruck, Planwert der Regelung)
		var b := B.BRAKE * 0.85
		var brake_dist := v0 * v0 / (2.0 * b) + v0 * b / (2.0 * B.JERK)
		var need := B.FOLLOW_GAP + B.ENTRY_GAP + maxf(0.0, brake_dist - 0.6 * last.v * last.v / (2.0 * B.BRAKE))
		if last.s - length - s0 < need:
			return false
	_spawn(i, s0, v0)
	var roll: float = _rng[i].randf()
	var gap: float = headway() * (1.0 + B.HEADWAY_JITTER * (roll * 2.0 - 1.0))
	next_spawn[i] = maxf(next_spawn[i], time) + maxf(B.HEADWAY_MIN, gap)
	return true


func _spawn(i: int, s0: float, v0: float) -> Train:
	var tr := Train.new()
	tr.id = _next_id
	_next_id += 1
	tr.track = i
	tr.line = (_counter[i] + i) % B.LINES.size()
	_counter[i] += 1
	tr.s = s0
	tr.prev_s = s0
	tr.v = v0
	tr.prev_v = v0
	tr.spawned_at = time
	var dr := RandomNumberGenerator.new()
	dr.seed = B.SEED * 31 + tr.id
	tr.dwell = lerpf(B.DWELL_MIN, B.DWELL_MAX, dr.randf())
	trains.append(tr)
	events.append(["spawned", tr])
	return tr


## Setzt einen Zug sofort an den Halt (Bild, Prüfung): steht am Bahnsteig, Haltezeit läuft.
func spawn_at_stop(i: int, dwell_elapsed := 3.0) -> Train:
	var track = tracks[i]
	var tr := _spawn(i, track.stop_s, 0.0)
	tr.state = "dwell"
	tr.served = false
	tr.arrived_at = time
	tr.dwell_t = dwell_elapsed
	tr.doors = _doors(tr)
	events.append(["arrived", tr])
	return tr


## Läuft vor dem Start eine Weile trocken, damit gleich Züge unterwegs sind (Fahrplan wie im Betrieb, ohne Hindernisse).
func pre_roll(seconds: float, dt := 0.05) -> void:
	var t := 0.0
	while t < seconds:
		step(dt)
		t += dt
	events.clear()
	for tr in trains:
		tr.prev_s = tr.s


# ------------------------------------------------------------------------------------------------ Regler

## Bremskurve: Geschwindigkeit, die der Zug `d` Meter vor dem Halt höchstens haben darf. Es ist das Anfahren aus dem Stand
## rückwärts: der Ruck baut die Verzögerung bis `b` auf (v = J/2 * t²), dann gleichmäßig. So endet jede Bremsung weich (Ruck
## begrenzt, am Ziel Verzögerung 0).
static func v_stop(d: float, b: float, j: float) -> float:
	if d <= 0.0:
		return 0.0
	var d1 := b * b * b / (6.0 * j * j)           # Weg, auf dem die Verzögerung von 0 auf b wächst
	if d <= d1:
		return 0.5 * j * pow(6.0 * d / j, 2.0 / 3.0)
	var v1 := b * b / (2.0 * j)
	return sqrt(v1 * v1 + 2.0 * b * (d - d1))


## Weg, den der Zug verliert, weil die Verzögerung nur mit begrenztem Ruck von ihrem jetzigen Wert auf `-b` wächst
## (aus dem Stand der Beschleunigung `a`): die Bremskurve gilt, als wäre sie schon da.
static func _ramp_cost_static(v: float, a: float, b: float, j: float) -> float:
	var k := maxf(0.0, b + a)
	return k * k * v / (2.0 * j * b)


func _ramp_cost(tr: Train, b: float, j: float) -> float:
	return _ramp_cost_static(tr.v, tr.a, b, j)


## Verzögerung, die zur Bremskurve bei Geschwindigkeit v gehört (Vorsteuerung).
static func a_stop(v: float, b: float, j: float) -> float:
	return minf(b, sqrt(2.0 * j * maxf(v, 0.0)))


func _doors(tr: Train) -> float:
	var open := smoothstep(0.0, 1.0, (tr.dwell_t - B.DOOR_OPEN_DELAY) / B.DOOR_TIME)
	var close := smoothstep(0.0, 1.0, (tr.dwell_t - (tr.dwell - B.DOOR_CLOSE_LEAD)) / B.DOOR_TIME)
	return maxf(0.0, open - close)


func _update(tr: Train, dt: float, leader: Train, emit: bool) -> void:
	var track = tracks[tr.track]
	tr.prev_s = tr.s
	tr.prev_v = tr.v
	if tr.state == "dwell":
		tr.v = 0.0
		tr.a = 0.0
		tr.dwell_t += dt
		tr.doors = _doors(tr)
		if tr.dwell_t >= tr.dwell:
			tr.state = "run"
			tr.served = true
			tr.doors = 0.0
			if emit:
				events.append(["departed", tr])
		return
	# --- Ziele, an denen der Zug stehen muss: kleinste Reststrecke
	var d := INF
	var by := ""
	if not tr.served:
		var d_station: float = track.stop_s - tr.s
		if d_station < -0.8:
			tr.served = true                  # Haltepunkt verpasst (Notbremsung davor): kein Halt mehr
		else:
			d = d_station
			by = "station"
	if tr.obs_s < INF:
		var d_obs: float = tr.obs_s - B.OBSTACLE_GAP - tr.s
		if d_obs < d:
			d = d_obs
			by = "obstacle"
	if leader != null:
		var tail: float = leader.s - length
		var d_lead: float = tail + 0.6 * leader.v * leader.v / (2.0 * B.BRAKE) - B.FOLLOW_GAP - tr.s
		if d_lead < d:
			d = d_lead
			by = "train"
	# --- Soll-Tempo und Beschleunigung: Bremskurve zum nächsten Halt, sonst Höchsttempo der Strecke
	var v_cap: float = minf(B.VMAX, track.cap_at(tr.s))
	var b_plan := B.BRAKE * 0.85              # Planwert, 15 % Reserve für den Regler
	var b_lim := B.BRAKE
	var j_lim := B.JERK
	var j_plan := B.JERK
	if d < INF:
		var v_plan := v_stop(d - _ramp_cost(tr, b_plan, B.JERK), b_plan, B.JERK)
		if tr.emergency:
			if tr.v <= v_plan + 0.3:
				tr.emergency = false
		elif tr.v > v_plan + 1.0 and d < 80.0:
			tr.emergency = true
	else:
		tr.emergency = false
	if tr.emergency:
		b_plan = B.BRAKE_EMERGENCY * 0.85
		b_lim = B.BRAKE_EMERGENCY
		j_lim = B.JERK_EMERGENCY
		j_plan = B.JERK_EMERGENCY
	var v_des := v_cap
	var a_ff := 0.0
	if d < INF:
		var v_ref := v_stop(d - _ramp_cost(tr, b_plan, j_plan), b_plan, j_plan)
		if v_ref < v_cap:
			v_des = v_ref
			a_ff = -a_stop(v_ref, b_plan, j_plan)
	var a_des := clampf(a_ff + B.SPEED_GAIN * (v_des - tr.v), -b_lim, B.ACCEL)
	var da := clampf(a_des - tr.a, -j_lim * dt, j_lim * dt)
	var a_new := tr.a + da
	var v_new := tr.v + a_new * dt
	if v_new <= 0.0:
		v_new = 0.0
		a_new = 0.0 if tr.a <= 0.0 else a_new
	tr.s += 0.5 * (tr.v + v_new) * dt
	tr.v = v_new
	tr.max_accel = maxf(tr.max_accel, a_new)
	tr.max_decel = maxf(tr.max_decel, -a_new)
	tr.max_jerk = maxf(tr.max_jerk, absf(da) / dt)
	if tr.emergency:
		tr.emergency_time += dt
	else:
		tr.max_decel_normal = maxf(tr.max_decel_normal, -a_new)
		tr.max_jerk_normal = maxf(tr.max_jerk_normal, absf(da) / dt)
	tr.a = a_new
	tr.blocked = tr.v < 0.5 and (by == "obstacle" or by == "train") and d < 3.0
	tr.blocked_by = by if (tr.blocked or (d < 40.0 and (by == "obstacle"))) else ""
	# --- Ankunft am Bahnsteig
	if not tr.served and by == "station" and tr.v < 0.06 and (track.stop_s - tr.s) < 0.4:
		tr.v = 0.0
		tr.a = 0.0
		tr.state = "dwell"
		tr.dwell_t = 0.0
		tr.doors = 0.0
		tr.arrived_at = time
		tr.stop_error = tr.s - track.stop_s
		if emit:
			events.append(["arrived", tr])


# ------------------------------------------------------------------------------------------------ Voraussage

## Rechnet einen Zug ohne Hindernisse und ohne Zug davor voraus: Strecke der Spitze alle `dt` Sekunden (`count + 1` Werte).
func predict_path(tr: Train, count: int, dt: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.append(tr.s)
	if tr.state == "dwell" and tr.dwell - tr.dwell_t > count * dt:
		out.resize(count + 1)
		out.fill(tr.s)
		return out
	var c := tr.copy_state()
	for i in count:
		_update(c, dt, null, false)
		out.append(c.s)
	return out


## Sekunden, bis der Zug am Bahnsteig steht (ohne Hindernisse): 0, wenn er dort steht, -1, wenn er nicht mehr dorthin kommt.
func predict_eta(tr: Train, dt: float, max_eta := 150.0) -> float:
	if tr.state == "dwell":
		return 0.0
	if tr.served:
		return -1.0
	var c := tr.copy_state()
	var t := 0.0
	while t < max_eta:
		_update(c, dt, null, false)
		t += dt
		if c.state == "dwell":
			return t
		if c.served:
			return -1.0
	return -1.0


## Einsame Fahrt eines Zuges über das Gleis: Zeiten von der Einfahrt bis zum Halt und zur Abfahrt (für die Tafel).
func _calibrate() -> void:
	for i in tracks.size():
		var track = tracks[i]
		var tr := Train.new()
		tr.track = i
		tr.s = track.ext - B.SPAWN_BEHIND
		tr.v = minf(B.VMAX, track.cap_at(tr.s))
		tr.dwell = (B.DWELL_MIN + B.DWELL_MAX) * 0.5
		var t := 0.0
		var dt := 0.05
		var arrive := -1.0
		var leave := -1.0
		var run := -1.0
		while t < 400.0:
			var was := tr.state
			_update(tr, dt, null, false)
			t += dt
			if arrive < 0.0 and tr.state == "dwell":
				arrive = t
			if leave < 0.0 and was == "dwell" and tr.state == "run":
				leave = t
			if tr.s - length > track.length - track.ext + 6.0:
				run = t
				break
		nominal_arrive[i] = arrive
		nominal_leave[i] = leave
		nominal_run[i] = run

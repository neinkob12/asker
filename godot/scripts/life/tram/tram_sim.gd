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
const NOMINAL_STEP := 4.0             # so fein (Meter) merkt sich `_calibrate` die einsame Fahrt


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
	var next_stop := 0            # nächster Halt (Index in `Track.stops`), am Bahnsteig der Halt, an dem der Zug steht
	var stops_n := 1              # Zahl der Halte des Gleises
	var served: bool:             # kein Halt mehr vor dem Zug
		get:
			return next_stop >= stops_n
		set(on):
			next_stop = stops_n if on else mini(next_stop, stops_n - 1)
	var hold_doors := false       # Türen bleiben offen, Abfahrt wartet (jemand steht in der Tür, Auftrag 56)
	var held := 0.0
	var ride_lock := false        # der Spieler fährt mit (Auftrag 56)
	var dwell := 24.0             # Haltezeit dieses Zuges
	var dwell_t := 0.0
	var doors := 0.0              # 0 zu .. 1 offen
	var obs_s := INF              # Strecke, ab der etwas im Gleis steht (vom System gemeldet)
	var emergency := false
	var crash_until := -1.0       # Auftrag 55: nach einem Treffer bis dahin Vollbremsung und Stillstand (Simulationszeit)
	var crash_brake := 4.0        # Verzögerung dieser Bremsung (m/s²)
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
	var halt := false             # Auftrag 67: Notbremse gezogen oder niemand am Steuer (Totmann): bremst voll und steht, bis es wieder geht
	var manual := false           # der Spieler sitzt am Steuer
	var throttle := 0.0           # sein Fahrhebel: −1 Bremse .. 1 Fahren
	var hard_brake := false       # und seine Notbremse
	var want_doors := false       # Türen auf (bei Notbremse und Spieler am Steuer)
	var door_move := 0.0          # Stand der Türen dabei, 0 zu .. 1 offen
	var guard := ""               # die Sicherung bremst: "obstacle", "train", "curve" oder ""
	var hand: bool:               # fährt nicht nach dem Regler
		get:
			return halt or manual or door_move > 0.0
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
		t.stops_n = stops_n
		t.next_stop = next_stop
		t.dwell = dwell
		t.dwell_t = dwell_t
		t.emergency = emergency
		t.halt = halt
		t.manual = manual
		t.throttle = throttle
		t.hard_brake = hard_brake
		t.want_doors = want_doors
		t.door_move = door_move
		return t


var tracks: Array = []
var trains: Array = []
var time := 0.0
var length := 58.5                    # Länge des Zuges
var night := false
var events: Array = []                # [Name, Zug] seit dem letzten `take_events()`
var next_spawn: Array = []            # je Gleis
var nominal_arrive: Array = []        # je Gleis: Sekunden von der Einfahrt bis zum Stehen am Halt (Fahrt ohne Hindernis)
var nominal_stops: Array = []         # je Gleis: dasselbe für jeden Halt (Array)
var nominal_time: Array = []          # je Gleis: Sekunden seit der Einfahrt an jeder Stelle (alle NOMINAL_STEP Meter), für `quick_eta`
var nominal_speed: Array = []         # je Gleis: Tempo an derselben Stelle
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
		nominal_stops.append([])
		nominal_time.append(PackedFloat32Array())
		nominal_speed.append(PackedFloat32Array())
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


func _leader(trn: Train) -> Train:
	var best: Train = null
	for t in trains:
		if t != trn and t.track == trn.track and t.s > trn.s and (best == null or t.s < best.s):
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
	for trn in trains:
		_update(trn, dt, _leader(trn), true)
		var track = tracks[trn.track]
		if trn.s - length > track.length - track.ext + 6.0:
			gone.append(trn)
	for trn in gone:
		trains.erase(trn)
		events.append(["removed", trn])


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
	var trn := Train.new()
	trn.id = _next_id
	_next_id += 1
	trn.track = i
	trn.line = (_counter[i] + i) % B.LINES.size()
	_counter[i] += 1
	trn.s = s0
	trn.prev_s = s0
	trn.v = v0
	trn.prev_v = v0
	trn.spawned_at = time
	trn.stops_n = tracks[i].stops.size()
	trn.next_stop = mini(tracks[i].next_stop_after(s0), trn.stops_n - 1)
	var dr := RandomNumberGenerator.new()
	dr.seed = B.SEED * 31 + trn.id
	trn.dwell = lerpf(B.DWELL_MIN, B.DWELL_MAX, dr.randf())
	trains.append(trn)
	events.append(["spawned", trn])
	return trn


## Setzt einen Zug sofort an den Halt (Bild, Prüfung): steht am Bahnsteig, Haltezeit läuft.
func spawn_at_stop(i: int, dwell_elapsed := 3.0, stop := -1) -> Train:
	var track = tracks[i]
	var k: int = stop if stop >= 0 else track.main_stop
	var trn := _spawn(i, float(track.stops[k]["s"]), 0.0)
	trn.state = "dwell"
	trn.next_stop = k
	trn.arrived_at = time
	trn.dwell_t = dwell_elapsed
	trn.doors = _doors(trn)
	events.append(["arrived", trn])
	return trn


## Läuft vor dem Start eine Weile trocken, damit gleich Züge unterwegs sind (Fahrplan wie im Betrieb, ohne Hindernisse).
func pre_roll(seconds: float, dt := 0.05) -> void:
	var t := 0.0
	while t < seconds:
		step(dt)
		t += dt
	events.clear()
	for trn in trains:
		trn.prev_s = trn.s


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


func _ramp_cost(trn: Train, b: float, j: float) -> float:
	return _ramp_cost_static(trn.v, trn.a, b, j)


## Verzögerung, die zur Bremskurve bei Geschwindigkeit v gehört (Vorsteuerung).
static func a_stop(v: float, b: float, j: float) -> float:
	return minf(b, sqrt(2.0 * j * maxf(v, 0.0)))


func _doors(trn: Train) -> float:
	var open := smoothstep(0.0, 1.0, (trn.dwell_t - B.DOOR_OPEN_DELAY) / B.DOOR_TIME)
	var close := smoothstep(0.0, 1.0, (trn.dwell_t - (trn.dwell - B.DOOR_CLOSE_LEAD)) / B.DOOR_TIME)
	return maxf(0.0, open - close)


func _update(trn: Train, dt: float, leader: Train, emit: bool) -> void:
	var track = tracks[trn.track]
	trn.prev_s = trn.s
	trn.prev_v = trn.v
	if trn.hand:
		_update_hand(trn, dt, leader, emit)
		return
	if trn.state == "dwell":
		trn.v = 0.0
		trn.a = 0.0
		# Jemand steht in der Tür: die Uhr hält kurz vor dem Schließen an (höchstens DOOR_HOLD_MAX)
		var next_t := trn.dwell_t + dt
		if trn.hold_doors and trn.held < B.DOOR_HOLD_MAX and trn.dwell_t <= trn.dwell - B.DOOR_CLOSE_LEAD and next_t > trn.dwell - B.DOOR_CLOSE_LEAD:
			trn.held += dt
			next_t = trn.dwell_t
		trn.dwell_t = next_t
		trn.doors = _doors(trn)
		if trn.dwell_t >= trn.dwell:
			trn.state = "run"
			trn.next_stop += 1
			trn.held = 0.0
			trn.doors = 0.0
			if emit:
				events.append(["departed", trn])
		return
	# --- Ziele, an denen der Zug stehen muss: kleinste Reststrecke
	var d := INF
	var by := ""
	if not trn.served:
		var d_station: float = float(track.stops[trn.next_stop]["s"]) - trn.s
		if d_station < -0.8:
			trn.next_stop += 1                 # Haltepunkt verpasst (Notbremsung davor): weiter zum nächsten
		else:
			d = d_station
			by = "station"
	if trn.obs_s < INF:
		var d_obs: float = trn.obs_s - B.OBSTACLE_GAP - trn.s
		if d_obs < d:
			d = d_obs
			by = "obstacle"
	if leader != null:
		var tail: float = leader.s - length
		var d_lead: float = tail + 0.6 * leader.v * leader.v / (2.0 * B.BRAKE) - B.FOLLOW_GAP - trn.s
		if d_lead < d:
			d = d_lead
			by = "train"
	if trn.crash_until > time:
		d = minf(d, 0.0)                   # Treffer: sofort stehen bleiben und stehen bleiben
		by = "obstacle"
	# --- Soll-Tempo und Beschleunigung: Bremskurve zum nächsten Halt, sonst Höchsttempo der Strecke
	var v_cap: float = minf(B.VMAX, track.cap_at(trn.s))
	var b_plan := B.BRAKE * 0.85              # Planwert, 15 % Reserve für den Regler
	var b_lim := B.BRAKE
	var j_lim := B.JERK
	var j_plan := B.JERK
	if d < INF:
		var v_plan := v_stop(d - _ramp_cost(trn, b_plan, B.JERK), b_plan, B.JERK)
		if trn.emergency:
			if trn.v <= v_plan + 0.3:
				trn.emergency = false
		elif trn.v > v_plan + 1.0 and d < 80.0:
			trn.emergency = true
	else:
		trn.emergency = false
	if trn.emergency:
		b_plan = B.BRAKE_EMERGENCY * 0.85
		b_lim = B.BRAKE_EMERGENCY
		j_lim = B.JERK_EMERGENCY
		j_plan = B.JERK_EMERGENCY
	var v_des := v_cap
	var a_ff := 0.0
	if d < INF:
		var v_ref := v_stop(d - _ramp_cost(trn, b_plan, j_plan), b_plan, j_plan)
		if v_ref < v_cap:
			v_des = v_ref
			a_ff = -a_stop(v_ref, b_plan, j_plan)
	if trn.crash_until > time:
		b_lim = maxf(b_lim, trn.crash_brake)
		j_lim = B.JERK_EMERGENCY
	var a_des := clampf(a_ff + B.SPEED_GAIN * (v_des - trn.v), -b_lim, B.ACCEL)
	var da := clampf(a_des - trn.a, -j_lim * dt, j_lim * dt)
	var a_new := trn.a + da
	var v_new := trn.v + a_new * dt
	if trn.crash_until > time and v_new < 0.4:
		v_new = 0.0                         # nach einem Treffer nicht auskriechen, sondern stehen
		a_new = 0.0
	if v_new <= 0.0:
		v_new = 0.0
		a_new = 0.0 if trn.a <= 0.0 else a_new
	trn.s += 0.5 * (trn.v + v_new) * dt
	trn.v = v_new
	trn.max_accel = maxf(trn.max_accel, a_new)
	trn.max_decel = maxf(trn.max_decel, -a_new)
	trn.max_jerk = maxf(trn.max_jerk, absf(da) / dt)
	if trn.emergency:
		trn.emergency_time += dt
	else:
		trn.max_decel_normal = maxf(trn.max_decel_normal, -a_new)
		trn.max_jerk_normal = maxf(trn.max_jerk_normal, absf(da) / dt)
	trn.a = a_new
	trn.blocked = trn.v < 0.5 and (by == "obstacle" or by == "train") and d < 3.0
	trn.blocked_by = by if (trn.blocked or (d < 40.0 and (by == "obstacle"))) else ""
	# --- Ankunft am Bahnsteig
	if not trn.served and by == "station" and trn.v < 0.06 and (float(track.stops[trn.next_stop]["s"]) - trn.s) < 0.4:
		trn.v = 0.0
		trn.a = 0.0
		trn.state = "dwell"
		trn.dwell_t = 0.0
		trn.doors = 0.0
		trn.arrived_at = time
		trn.stop_error = trn.s - float(track.stops[trn.next_stop]["s"])
		if emit:
			events.append(["arrived", trn])


## Ohne den Regler (Auftrag 67): Der Zug steht nach einer Notbremsung, oder der Spieler fährt. Er bleibt im Gleis, und die Sicherung der Strecke
## bremst für ihn vor engen Kurven, vor dem Zug davor und vor Fahrzeugen im Gleis (`obs_s`).
func _update_hand(trn: Train, dt: float, leader: Train, emit: bool) -> void:
	var track = tracks[trn.track]
	if trn.state == "dwell":                    # stand am Bahnsteig: die Türen bleiben, wie sie sind
		trn.state = "run"
		trn.door_move = trn.doors
		trn.held = 0.0
	# Türen: nur im Stand, und mit offenen Türen fährt niemand los
	var open := trn.want_doors and trn.v < 0.05 and (trn.halt or trn.manual)
	trn.door_move = move_toward(trn.door_move, 1.0 if open else 0.0, dt / B.DOOR_TIME)
	trn.doors = smoothstep(0.0, 1.0, trn.door_move)
	var stop := trn.halt or not trn.manual or trn.door_move > 0.0 or open
	# Sicherung: so schnell darf er hier höchstens sein
	var cap: float = minf(B.VMAX, track.cap_at(trn.s))
	trn.guard = "curve" if cap < B.VMAX - 0.5 and trn.v > cap - 0.3 else ""
	var d := INF
	var by := ""
	if trn.obs_s < INF:
		d = trn.obs_s - B.OBSTACLE_GAP - trn.s
		by = "obstacle"
	if leader != null and leader.s - length - B.FOLLOW_GAP - trn.s < d:
		d = leader.s - length - B.FOLLOW_GAP - trn.s
		by = "train"
	if d < INF:
		var v_ok := v_stop(d - _ramp_cost(trn, B.BRAKE_EMERGENCY * 0.7, B.JERK_EMERGENCY), B.BRAKE_EMERGENCY * 0.7, B.JERK_EMERGENCY)
		if v_ok < cap:
			cap = v_ok
			if trn.v > v_ok - 0.3 or d < 1.0:
				trn.guard = by
	var a_des := 0.0
	if stop or trn.hard_brake:
		a_des = -B.BRAKE_EMERGENCY
	elif trn.throttle > 0.05:
		a_des = B.HAND_ACCEL * trn.throttle
	elif trn.throttle < -0.05:
		a_des = B.HAND_BRAKE * trn.throttle
	else:
		a_des = -B.HAND_ROLL
	if trn.v > cap:
		a_des = minf(a_des, clampf(B.SPEED_GAIN * (cap - trn.v) * 2.0, -B.BRAKE_EMERGENCY, 0.0))
	elif a_des > 0.0:
		a_des = minf(a_des, B.SPEED_GAIN * (cap - trn.v))
	var jerk := B.JERK_EMERGENCY if a_des < trn.a and (stop or trn.hard_brake or trn.guard in ["obstacle", "train"]) else B.HAND_JERK
	trn.a += clampf(a_des - trn.a, -jerk * dt, jerk * dt)
	var v_new := trn.v + trn.a * dt
	if v_new <= 0.0 or (v_new < 0.05 and a_des <= 0.0):
		v_new = 0.0
		trn.a = 0.0
	trn.s += 0.5 * (trn.v + v_new) * dt
	trn.v = v_new
	trn.emergency = false
	trn.blocked = trn.v < 0.5
	trn.blocked_by = "hand"
	# Halt verpasst oder hinter sich gelassen: der nächste zählt (Anzeige, Türseite)
	while not trn.served and trn.s > float(track.stops[trn.next_stop]["s"]) + B.HAND_PASS:
		trn.next_stop += 1
		if emit:
			events.append(["passed", trn])


## Fährt wieder von selbst (Ablösung am Steuer, Schreck vorbei). Offene Türen gehen erst zu.
func resume(trn: Train) -> void:
	trn.halt = false
	trn.manual = false
	trn.throttle = 0.0
	trn.hard_brake = false
	trn.want_doors = false
	trn.guard = ""


# ------------------------------------------------------------------------------------------------ Voraussage

## Rechnet einen Zug ohne Hindernisse und ohne Zug davor voraus: Strecke der Spitze alle `dt` Sekunden (`count + 1` Werte).
func predict_path(trn: Train, count: int, dt: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.append(trn.s)
	if trn.halt and trn.v <= 0.0 or trn.manual and trn.v < 0.1 and trn.throttle <= 0.0:       # steht, bis jemand etwas tut
		out.resize(count + 1)
		out.fill(trn.s)
		return out
	if trn.state == "dwell" and trn.dwell - trn.dwell_t > count * dt:
		out.resize(count + 1)
		out.fill(trn.s)
		return out
	var c := trn.copy_state()
	if c.manual and not c.hard_brake:
		c.throttle = maxf(c.throttle, 0.6)            # niemand weiß, was er vorhat: Der Verkehr rechnet damit, dass er weiterfährt
	for i in count:
		_update(c, dt, null, false)
		out.append(c.s)
	return out


## Sekunden, bis der Zug am Bahnsteig steht (ohne Hindernisse): 0, wenn er dort steht, -1, wenn er nicht mehr dorthin kommt.
## `stop` ist der Halt (Index), ohne Angabe der Haupthalt des Gleises.
func predict_eta(trn: Train, dt: float, max_eta := 400.0, stop := -1) -> float:
	var k: int = stop if stop >= 0 else tracks[trn.track].main_stop
	if trn.next_stop > k:
		return -1.0
	if trn.state == "dwell" and trn.next_stop == k:
		return 0.0
	if trn.halt or trn.manual:
		return -1.0
	var c := trn.copy_state()
	var t := 0.0
	while t < max_eta:
		_update(c, dt, null, false)
		t += dt
		if c.state == "dwell" and c.next_stop == k:
			return t
		if c.next_stop > k:
			return -1.0
	return -1.0


## Wie `predict_eta`, aber abgelesen statt durchgerechnet (Auftrag 56, Leistung): `_calibrate` merkt sich von der einsamen Fahrt, wann
## der Zug wo ist. Die Zeit bis zum Halt ist der Unterschied zweier Einträge, dazu die eigene Haltezeit an den Halten dazwischen und
## die Zeit, die ein gerade langsamerer Zug zum Beschleunigen braucht. Die Tafeln rechneten vorher jede Sekunde 6 000 Schritte in einem Bild.
func quick_eta(trn: Train, stop := -1) -> float:
	var track = tracks[trn.track]
	var k: int = stop if stop >= 0 else track.main_stop
	if trn.next_stop > k:
		return -1.0
	if trn.state == "dwell" and trn.next_stop == k:
		return 0.0
	var mean := (B.DWELL_MIN + B.DWELL_MAX) * 0.5
	var stops: Array = nominal_stops[trn.track]
	var arrive: float = stops[k]
	if arrive < 0.0:
		return -1.0
	if trn.state == "dwell":
		return arrive - float(stops[trn.next_stop]) - mean + trn.dwell - trn.dwell_t + (trn.dwell - mean) * (k - trn.next_stop - 1)
	var times: PackedFloat32Array = nominal_time[trn.track]
	var x := clampf((trn.s - (track.ext - B.SPAWN_BEHIND)) / NOMINAL_STEP, 0.0, times.size() - 1.001)
	var i := int(x)
	var here := lerpf(times[i], times[i + 1], x - i)
	# Rund um einen Halt springt die Zeit um die Haltezeit: an der richtigen Seite des Sprungs bleiben
	here = minf(here, float(stops[trn.next_stop]))
	if trn.next_stop > 0:
		here = maxf(here, float(stops[trn.next_stop - 1]) + mean)
	var speeds: PackedFloat32Array = nominal_speed[trn.track]
	var slower := maxf(0.0, lerpf(speeds[i], speeds[i + 1], x - i) - trn.v)
	var lost := 0.0
	if slower > 0.5:
		lost = slower * slower / (2.0 * B.ACCEL * maxf(speeds[i], 1.0)) + 0.5 * B.ACCEL / B.JERK
	return maxf(0.0, arrive - here + lost + (trn.dwell - mean) * (k - trn.next_stop))


## Einsame Fahrt eines Zuges über das Gleis: Zeiten von der Einfahrt bis zum Halt und zur Abfahrt (für die Tafel).
func _calibrate() -> void:
	for i in tracks.size():
		var track = tracks[i]
		var trn := Train.new()
		trn.track = i
		trn.stops_n = track.stops.size()
		trn.s = track.ext - B.SPAWN_BEHIND
		trn.v = minf(B.VMAX, track.cap_at(trn.s))
		trn.dwell = (B.DWELL_MIN + B.DWELL_MAX) * 0.5
		var t := 0.0
		var dt := 0.05
		var arrive := -1.0
		var leave := -1.0
		var run := -1.0
		var times := PackedFloat32Array([0.0])
		var speeds := PackedFloat32Array([trn.v])
		var s0 := trn.s
		var per_stop := []
		per_stop.resize(track.stops.size())
		per_stop.fill(-1.0)
		while t < 1200.0:
			var was := trn.state
			_update(trn, dt, null, false)
			t += dt
			while trn.s >= s0 + times.size() * NOMINAL_STEP:
				times.append(t)
				speeds.append(trn.v)
			if was == "run" and trn.state == "dwell":
				per_stop[trn.next_stop] = t
				if trn.next_stop == track.main_stop:
					arrive = t
			if leave < 0.0 and was == "dwell" and trn.state == "run" and trn.next_stop == track.main_stop + 1:
				leave = t
			if trn.s - length > track.length - track.ext + 6.0:
				run = t
				break
		times.append(t)
		speeds.append(trn.v)
		nominal_time[i] = times
		nominal_speed[i] = speeds
		nominal_arrive[i] = arrive
		nominal_stops[i] = per_stop
		nominal_leave[i] = leave
		nominal_run[i] = run

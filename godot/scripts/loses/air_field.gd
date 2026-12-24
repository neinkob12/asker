class_name AirField
extends Node
## Die Luft über der Straße (Auftrag 69, docs/loses.md, „Luft“): Wind des Wetters, Böen, die über den Platz wandern, der Sog hinter Autos, Bussen,
## Bahnen und Läufern, Druckwellen und kleine Windhosen. `flow(p)` sagt, wie schnell und wohin die Luft an einer Stelle weht (m/s).
## Alles, was leicht ist, fragt hier, damit Papier, Laub und Ballons dasselbe tun wie das Gras.

const B := preload("res://scripts/loses/loses_balance.gd")

var wind := 0.12                         # Stärke des Wetters 0..1
var rain := 0.0
var wet := 0.0
var dir := Vector3(0.93, 0, 0.37).normalized()
var clock := 0.0
var sources: Array = []                  # [Ort, Richtung, Tempo, halbe Länge, halbe Breite, Stärke]
var blasts: Array = []                   # [Ort, Rest 0..1, Stärke]
var twirl := {}                          # {at, left, turn}
var twirls := 0                          # gezählt für Prüfungen
var _sys: Node
var _scan := 0.0
var _next_twirl := 20.0
var _last := {}                          # Kennung → letzter Ort (für Tempo ohne eigenes Feld)
var _rng := RandomNumberGenerator.new()


static var current: AirField


func setup(sys: Node) -> void:
	current = self
	_sys = sys
	_rng.seed = 6901
	var ev := get_node("/root/Events")
	ev.call("on", "weather_changed", _on_weather)
	ev.call("on", "vehicle_exploded", _on_blast)
	ev.call("on", "vehicle_blast", _on_blast)


func _exit_tree() -> void:
	if current == self:
		current = null
	var ev := get_node_or_null("/root/Events")
	if ev != null and _sys != null:
		ev.call("off", "weather_changed", _on_weather)
		ev.call("off", "vehicle_exploded", _on_blast)
		ev.call("off", "vehicle_blast", _on_blast)


func _on_weather(d: Dictionary) -> void:
	wind = float(d.get("wind", 0.12))
	rain = float(d.get("rain", 0.0))
	wet = float(d.get("wet", 0.0))


func _on_blast(d: Dictionary) -> void:
	if d.get("pos") is Vector3:
		blast(d["pos"], float(d.get("blast", 1.0)))


func blast(at: Vector3, strength := 1.0) -> void:
	if blasts.size() >= 4:
		blasts.pop_front()
	blasts.append([at, 1.0, clampf(strength, 0.3, 1.6)])


func clear() -> void:
	sources.clear()
	blasts.clear()
	twirl = {}
	_last.clear()


func step(delta: float) -> void:
	clock += delta
	var a := 0.32 * sin(clock * 0.021) + 0.22 * sin(clock * 0.057 + 1.3)      # der Wind dreht ein wenig um die Richtung, in die auch das Gras weht
	dir = Vector3(0.93, 0, 0.37).normalized().rotated(Vector3.UP, a)
	for i in range(blasts.size() - 1, -1, -1):
		blasts[i][1] -= delta / B.BLAST_TIME
		if blasts[i][1] <= 0.0:
			blasts.remove_at(i)
	for s: Array in sources:
		s[0] += (s[1] as Vector3) * float(s[2]) * delta
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.1
		_collect()
	_twirl(delta)


## Grundwind am Ort: Böen sind Wellen, die mit dem Wind laufen; ihr Kamm ist quer zur Richtung verbogen.
func base(p: Vector3) -> float:
	var full := B.WIND_BASE + B.WIND_FULL * wind
	var s := (p.x * dir.x + p.z * dir.z - clock * (3.0 + full * 0.8)) / B.GUST_LEN * TAU
	var q := (p.z * dir.x - p.x * dir.z) * 0.12
	var g := 0.5 + 0.32 * sin(s + 1.6 * sin(q + clock * 0.13)) + 0.18 * sin(s * 2.7 + q * 2.0 + 0.9)
	return full * lerpf(B.GUST_LOW, B.GUST_HIGH, clampf(g, 0.0, 1.0) * clampf(g, 0.0, 1.0))


## Luft an der Stelle `p` in m/s. `low`: dicht am Boden (Papier, das liegt).
func flow(p: Vector3, low := false) -> Vector3:
	var v := dir * (base(p) * (B.GROUND_DRAG if low else 1.0))
	for s: Array in sources:
		var o: Vector3 = s[0]
		var rx := p.x - o.x
		var rz := p.z - o.z
		var hl: float = s[3]
		var reach := hl + B.WAKE_LEN
		if rx * rx + rz * rz > reach * reach:
			continue
		var h := p.y - o.y
		if h < -1.0 or h > 5.0:
			continue
		v += _wake(s, rx, rz, h)
	for b: Array in blasts:
		var r := p - (b[0] as Vector3)
		var ln := r.length()
		if ln < B.BLAST_REACH:
			var f := 1.0 - ln / B.BLAST_REACH
			r.y = maxf(r.y, 0.25 * ln)
			v += r.normalized() * (B.BLAST_SPEED * f * f * float(b[1]) * float(b[2]))
	if not twirl.is_empty():
		var c: Vector3 = twirl["at"]
		var r := Vector3(p.x - c.x, 0, p.z - c.z)
		var ln := r.length()
		if ln < B.TWIRL_R * 3.0 and ln > 0.05 and absf(p.y - c.y) < 5.0:
			var f := ln / B.TWIRL_R
			var ring := f * exp(0.5 * (1.0 - f * f)) * float(twirl["power"])      # innen still, am Kern am schnellsten
			r /= ln
			v = v.lerp(Vector3.ZERO, 0.75 * clampf(ring, 0.0, 1.0))
			v += Vector3(-r.z, 0, r.x) * (B.TWIRL_SPEED * ring * float(twirl["turn"])) - r * (1.9 * ring)
			v.y += 1.75 * ring * clampf(1.0 - (p.y - c.y) / 3.6, -0.4, 1.0)
	return v


func _wake(s: Array, rx: float, rz: float, h: float) -> Vector3:
	var d: Vector3 = s[1]
	var speed: float = float(s[2]) * float(s[5])
	var hw: float = s[4]
	var along := rx * d.x + rz * d.z
	var side := rz * d.x - rx * d.z                   # rechts positiv
	var right := Vector3(-d.z, 0, d.x)
	var up := exp(-maxf(h, 0.0) / 1.5)
	if along < -float(s[3]):                          # hinter dem Heck: Sog nach vorn, nach innen und nach oben
		var back := -along - float(s[3])
		var f := exp(-back / (B.WAKE_LEN * 0.42)) * exp(-(side * side) / (hw * hw * 2.9)) * up
		return d * (speed * B.WAKE_TAKE * f) + right * (-signf(side) * minf(absf(side), 1.0) * speed * 0.22 * f) + Vector3(0, speed * B.WAKE_LIFT * f, 0)
	if along < float(s[3]) + 1.6:
		var gap := absf(side) - hw
		if gap < 0.0:
			return d * (speed * 0.5 * up)
		if gap < 1.7:                                 # neben dem Wagen: Bugwelle nach außen
			var f := (1.0 - gap / 1.7) * up
			return right * (signf(side) * speed * B.WAKE_SIDE * f) + d * (speed * 0.18 * f) + Vector3(0, speed * 0.05 * f, 0)
	return Vector3.ZERO


func _add(at_: Vector3, d: Vector3, speed: float, kind: String) -> void:
	var z: Array = B.WAKE_SIZE[kind]
	sources.append([at_, d, speed, z[0], z[1], z[2]])


## Alles, was sich in der Nähe schnell bewegt, zehnmal je Sekunde.
func _collect() -> void:
	sources.clear()
	var me: Vector3 = _sys.call("player_pos")
	var game: Node = _sys.get("game")
	var own: Variant = game.get("current_vehicle")
	if own != null and is_instance_valid(own):
		_own(own as Node3D)
	else:
		var pl: Variant = game.get("player")
		if pl is CharacterBody3D and Vector2((pl as CharacterBody3D).velocity.x, (pl as CharacterBody3D).velocity.z).length() > B.RUN_WAKE_MIN:
			var v := (pl as CharacterBody3D).velocity
			v.y = 0.0
			_add((pl as Node3D).global_position, v.normalized(), v.length(), "foot")
	var found: Array = []
	for n in get_tree().get_nodes_in_group("traffic_vehicles"):
		var b := n as Node3D
		if b == null or b == own or not b.is_inside_tree():
			continue
		var d2 := b.global_position.distance_squared_to(me)
		if d2 > B.WAKE_RANGE * B.WAKE_RANGE:
			continue
		var veh: Variant = b.get("veh")
		var speed := float(b.get("speed")) if b.get("speed") != null else 0.0
		if speed < B.WAKE_MIN or veh == null:
			continue
		found.append([d2, b, speed, String(veh.kind)])
	for n in get_tree().get_nodes_in_group("trams"):
		var t: Variant = n
		if absf(float(t.speed)) < B.WAKE_MIN:
			continue
		for part: Dictionary in t.parts:
			var body := part["body"] as Node3D
			var d2 := body.global_position.distance_squared_to(me)
			if d2 < B.WAKE_RANGE * B.WAKE_RANGE:
				found.append([d2, body, float(t.speed), "train"])
	found.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for f: Array in found.slice(0, B.WAKE_MAX - 1):
		var b: Node3D = f[1]
		var d := -b.global_transform.basis.z
		var id := b.get_instance_id()
		if _last.has(id):                              # die Nase zeigt nicht bei jedem Modell nach −Z: der gefahrene Weg entscheidet
			var way: Vector3 = b.global_position - (_last[id] as Vector3)
			way.y = 0.0
			if way.length() > 0.05:
				d = way
		_last[id] = b.global_position
		d.y = 0.0
		var kind := String(f[3])
		_add(b.global_position, d.normalized(), absf(f[2]), "bus" if kind == "bus" else ("train" if kind == "train" else
				("bike" if kind in ["bike", "scooter", "ebike", "moped", "motorbike"] else ("truck" if kind in ["van", "truck", "firetruck"] else "car"))))
		if kind == "train":
			sources[-1][3] = 4.5                       # je Teil des Zuges ein Stück
	if _last.size() > 80:
		_last.clear()


func _own(v: Node3D) -> void:
	var vel := Vector3.ZERO
	if v is RigidBody3D:
		vel = (v as RigidBody3D).linear_velocity
	elif v is CharacterBody3D:
		vel = (v as CharacterBody3D).velocity
	vel.y = 0.0
	if vel.length() > B.WAKE_MIN:
		_add(v.global_position, vel.normalized(), vel.length(), "car" if v is RigidBody3D else "bike")


## Windhose: Ab und zu dreht sich die Luft über dem Pflaster, Papier und Laub laufen im Kreis und steigen auf.
func _twirl(delta: float) -> void:
	if not twirl.is_empty():
		twirl["left"] -= delta
		twirl["age"] += delta
		twirl["power"] = clampf(minf(float(twirl["age"]) / 0.9, float(twirl["left"]) / 1.4), 0.0, 1.0)
		twirl["at"] += dir * (0.55 + 1.1 * wind) * delta
		if twirl["left"] <= 0.0:
			twirl = {}
		return
	if wind < B.TWIRL_WIND or rain > 0.25:
		return
	_next_twirl -= delta
	if _next_twirl <= 0.0:
		_next_twirl = _rng.randf_range(B.TWIRL_EVERY.x, B.TWIRL_EVERY.y)
		var a := _rng.randf() * TAU
		start_twirl((_sys.call("player_pos") as Vector3) + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(6.0, 15.0))


func start_twirl(at_: Vector3) -> void:
	twirl = {"at": at_, "left": _rng.randf_range(B.TWIRL_TIME.x, B.TWIRL_TIME.y), "age": 0.0, "power": 0.0, "turn": 1.0 if _rng.randf() < 0.5 else -1.0}
	twirls += 1


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Lose Dinge", "Windhose vor dir", func() -> String:
		var pl := _sys.get("game").get("player") as Node3D
		start_twirl(pl.global_position - pl.global_transform.basis.z * 5.0)
		return "Vor dir dreht sich die Luft")

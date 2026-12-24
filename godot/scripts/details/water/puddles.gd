extends Node3D
## Pfützen, durch die man fährt und läuft (Auftrag 67, docs/wasser.md): Teil `puddles` des Systems `details`. Wo eine Pfütze liegt, sagt dieselbe
## Rechnung wie im Bodenshader (`ground.gdshaderinc`), nicht der Zufall. Ein Rad darin spritzt nach außen, macht Leute daneben nass und zieht
## danach eine nasse Spur. Alles nur bis `PUDDLE_FAR` um den Spieler.

const B := preload("res://scripts/details/water/water_balance.gd")
const TREAD := 0.55                              # Anteil Asphalt am `tief` des Shaders: dunkler Boden steht zuerst voll
const PIECE := 0.55                              # m je Stück Spur
const DRY_GROUND := ["grass"]

var sys: Node
var game: Node
var level := 0.0                                 # Stand der Pfützen (0 trocken .. 1)
var stats := {"wheels": 0, "wet": 0, "steps": 0}
var cost_us := 0.0
var _wheels := {}                                # Schlüssel -> {at, in, wet, t}
var _peds: Array = []
var _look := 0.0
var _bob := 0
var _tracks: MultiMesh
var _life := PackedFloat32Array()
var _next := 0
var _fade := 0.0
var _fx: SplashFx


func setup(s: Node) -> void:
	sys = s
	game = s.game
	if SplashFx.current == null:
		_fx = SplashFx.new()
		add_child(_fx)
	_tracks = MultiMesh.new()
	_tracks.transform_format = MultiMesh.TRANSFORM_3D
	_tracks.use_custom_data = true
	var quad := PlaneMesh.new()
	quad.size = Vector2(1, 1)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/wet_track.gdshader")
	quad.material = mat
	_tracks.mesh = quad
	_tracks.instance_count = B.TRACKS_MAX
	_tracks.visible_instance_count = 0
	_life.resize(B.TRACKS_MAX)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "NasseSpuren"
	mmi.multimesh = _tracks
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-900, -10, -900), Vector3(1800, 20, 1800))
	add_child(mmi)


static func _hash(x: float, y: float) -> float:
	var a := fposmod(x * 0.1031, 1.0)
	var b := fposmod(y * 0.1031, 1.0)
	var d := a * (b + 33.33) + b * (a + 33.33) + a * (a + 33.33)
	return fposmod((a + d + b + d) * (a + d), 1.0)


static func noise(x: float, y: float) -> float:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	return lerpf(lerpf(_hash(ix, iy), _hash(ix + 1.0, iy), fx), lerpf(_hash(ix, iy + 1.0), _hash(ix + 1.0, iy + 1.0), fx), fy)


## Wie tief steht das Wasser an dieser Stelle (0 .. 1)? `amount` ist der Stand der Pfützen.
static func depth_at(x: float, z: float, amount: float) -> float:
	if amount <= 0.001:
		return 0.0
	var n := noise(x * 0.42 + 3.0, z * 0.42 + 3.0) * 0.62
	if n + 0.38 + 0.06 < 1.0 - amount * 0.47:
		return 0.0
	n += noise(x * 1.7 + 9.0, z * 1.7 + 9.0) * 0.38 + TREAD * 0.06
	var edge := 1.0 - amount * 0.47
	return smoothstep(edge, edge + 0.045, n)


func _physics_process(delta: float) -> void:
	if game == null or game.get("player") == null:
		return
	level = maxf(Mats._puddles_set.x, 0.0)
	if level < 0.04:
		if not _wheels.is_empty():
			_wheels.clear()
		return
	var t0 := Time.get_ticks_usec()
	var me: Vector3 = game.player_pos()
	if WorldDepth.is_below(me):
		return
	var left := B.PUDDLE_WHEELS
	var car := game.get("current_vehicle") as Node3D
	if car != null:
		_car(car, car.linear_velocity)
		left -= 4
	var riding: Variant = game.get("riding")
	if riding != null and riding.mounted != null:
		_two(riding.mounted, riding.mounted.velocity)
		left -= 2
	if Engine.get_physics_frames() % 2 == 0:
		for body: Node3D in get_tree().get_nodes_in_group("traffic_vehicles"):
			if left <= 0:
				break
			var v: Variant = body.get("veh")
			if v == null or float(v.speed) < B.PUDDLE_MIN or absf(body.global_position.x - me.x) > B.PUDDLE_FAR or absf(body.global_position.z - me.z) > B.PUDDLE_FAR:
				continue
			_traffic(body, v)
			left -= 4
	if car == null and (riding == null or riding.mounted == null):
		_feet(game.player)
	_look -= delta
	if _look <= 0.0:
		_look = 0.5
		_peds = []
		for p: Node3D in get_tree().get_nodes_in_group("pedestrians"):
			if p.global_position.distance_squared_to(me) < B.PUDDLE_FAR * B.PUDDLE_FAR:
				_peds.append(p.get_instance_id())
		for k: Variant in _wheels.keys():
			if float(_wheels[k]["t"]) < Time.get_ticks_msec() - 4000.0:
				_wheels.erase(k)
	cost_us = lerpf(cost_us, float(Time.get_ticks_usec() - t0), 0.02)


func _car(v: Node3D, vel: Vector3) -> void:
	var i := 0
	for w: VehicleWheel3D in v.wheels:
		if w.is_in_contact():
			var side := signf(w.position.x)
			_wheel(v.get_instance_id() * 8 + i, w.global_position - v.global_basis.y * w.wheel_radius, v.global_basis.x * side, vel, 0.2, w.position.z < 0.0)
		i += 1


func _two(w: Node3D, vel: Vector3) -> void:
	for i in 2:
		var z := (-0.55 if i == 0 else 0.55)
		var right := w.global_basis.x
		_wheel(w.get_instance_id() * 8 + i, w.global_position + w.global_basis.z * z, right * (1.0 if (Engine.get_physics_frames() / 8) % 2 == 0 else -1.0), vel, 0.06, i == 0)


func _traffic(body: Node3D, v: Object) -> void:
	var d: Vector2 = v.dir
	var fwd := Vector3(d.x, 0, d.y)
	var right := Vector3(-d.y, 0, d.x)
	var thin: bool = String(v.kind) in ["bike", "scooter", "motorbike"]
	var hl := maxf(float(v.hl) - (0.8 if not thin else 0.4), 0.3)
	for i in 4:
		var side := 1.0 if i & 1 else -1.0
		if thin and side < 0.0:
			continue
		var at := body.global_position + fwd * hl * (1.0 if i < 2 else -1.0) + (Vector3.ZERO if thin else right * side * (float(v.hw) - 0.14))
		_wheel(body.get_instance_id() * 8 + i, at, right * side, fwd * float(v.speed), 0.06 if thin else 0.2, i < 2)


## Ein Rad am Boden: Spritzer, solange es im Wasser rollt, danach die nasse Spur.
func _wheel(key: int, at: Vector3, out: Vector3, vel: Vector3, width: float, front: bool) -> void:
	var speed := Vector2(vel.x, vel.z).length()
	if not _wheels.has(key):
		_wheels[key] = {"at": at, "wet": 0.0, "go": 0.0, "t": 0.0, "track": at}
	var w: Dictionary = _wheels[key]
	var was: Vector3 = w["at"]
	var run := Vector2(at.x - was.x, at.z - was.z).length()
	if run < 0.2:
		return
	w["at"] = at
	w["t"] = float(Time.get_ticks_msec())
	if run > 4.0:
		w["wet"] = 0.0
		w["track"] = at
		return
	w["go"] = float(w["go"]) - run
	var deep := depth_at(at.x, at.z, level)
	if deep > 0.35 and at.y > -0.6 and at.y < 1.0:
		w["wet"] = 1.0
		w["track"] = at
		if speed >= B.PUDDLE_MIN and float(w["go"]) <= 0.0:
			var gap := clampf(speed * 0.06, 0.4, 0.95) * (1.0 if front else 1.8)
			w["go"] = gap
			stats["wheels"] += 1
			var k := (1.0 if width > 0.1 else 0.55) * (1.0 if front else 0.7)
			SplashFx.side(at + out * width * 0.5, out, speed * k, vel, gap)
			if front:
				SplashFx.sound(&"drive", at, clampf(-17.0 + speed * 1.1 * k, -16.0, 1.0))
				if speed * k >= B.WET_SPEED:
					_wet_people(at, out, vel, k)
		return
	if float(w["wet"]) <= 0.0:
		return
	var from: Vector3 = w["track"]
	var d := Vector3(at.x - from.x, 0, at.z - from.z)
	if d.length() < PIECE:
		return
	w["track"] = at
	w["wet"] = float(w["wet"]) - d.length() / B.TRACK_LEN
	if front and width > 0.1:
		return                                      # die Hinterräder laufen in derselben Spur
	_add_track((from + at) * 0.5, d, width, float(w["wet"]))


func _add_track(mid: Vector3, d: Vector3, width: float, wet: float) -> void:
	if wet <= 0.02 or DetailsSystem.level() == 3:
		return
	var z := d.normalized()
	var x := Vector3(z.z, 0, -z.x)
	var len := d.length()
	_tracks.set_instance_transform(_next, Transform3D(Basis(x * width, Vector3.UP, z * (len + 0.02)), Vector3(mid.x, mid.y + 0.024, mid.z)))
	_life[_next] = wet
	_tracks.set_instance_custom_data(_next, Color(wet, 0, 0, 0))
	_next = (_next + 1) % B.TRACKS_MAX
	_tracks.visible_instance_count = maxi(_tracks.visible_instance_count, _next if _next > 0 else B.TRACKS_MAX)


## Wer neben dem Rad steht, wird nass: dunkle Kleidung, ein Schreck, ein Schritt zur Seite.
func _wet_people(at: Vector3, out: Vector3, vel: Vector3, k: float) -> void:
	var reach := B.WET_REACH * clampf(Vector2(vel.x, vel.z).length() / 11.0, 0.55, 1.25) * k
	var along := Vector3(vel.x, 0, vel.z).normalized()
	for id: int in _peds:
		var p := instance_from_id(id) as Pedestrian
		if p == null or p.is_queued_for_deletion():
			continue
		var d := p.global_position - at
		if absf(d.y) > 1.2 or d.dot(out) < 0.1 or d.dot(out) > reach or absf(d.dot(along) - 0.4) > 1.5:
			continue
		if float(p.get_meta("splashed_at", -99999)) > Time.get_ticks_msec() - 2500:
			continue
		p.set_meta("splashed_at", Time.get_ticks_msec())
		stats["wet"] += 1
		PersonModel.soak(p.model, 0.85)
		if p.figure_life != null and p.on_feet():
			p.figure_life.startle_now(at)
			if p.role == "civil":
				p._cry("hit")
		Events.send("person_splashed", {"ped": p, "pos": at})


## Schritte des Spielers im Takt seiner Phase (`Player.bob_t`): ein kleiner Platscher.
func _feet(p: CharacterBody3D) -> void:
	var step := floori(float(p.bob_t) / TAU - 0.75)
	if step == _bob:
		return
	_bob = step
	if p.ride != null or not p.is_on_floor():
		return
	var at: Vector3 = p.global_position + p.global_basis.x * (0.12 if step & 1 else -0.12) - p.global_basis.z * 0.25
	if depth_at(at.x, at.z, level) < 0.4 or Sfx.surface_at(at) in DRY_GROUND or at.y > 1.0:
		return
	stats["steps"] += 1
	var speed := Vector2(p.velocity.x, p.velocity.z).length()
	SplashFx.drops(at + Vector3(0, 0.04, 0), clampf(speed / 6.0, 0.2, 1.0))
	SplashFx.ring(at + Vector3(0, 0.03, 0), 0.9, 0.35, 0.9)
	SplashFx.sound(&"step", at, -13.0 + speed)


func tick(delta: float) -> void:
	if _tracks == null or _tracks.visible_instance_count == 0:
		return
	_fade += delta
	if _fade < 0.4:
		return
	var any := false
	for i in _tracks.visible_instance_count:
		if _life[i] > 0.0:
			_life[i] = maxf(_life[i] - _fade / B.TRACK_TIME, 0.0)
			_tracks.set_instance_custom_data(i, Color(_life[i], 0, 0, 0))
			any = true
	_fade = 0.0
	if not any:
		_tracks.visible_instance_count = 0
		_next = 0


func clear() -> void:
	_wheels.clear()
	if _tracks != null:
		_life.fill(0.0)
		_tracks.visible_instance_count = 0
		_next = 0


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Details", "Nächste Pfütze", func() -> String:
		var p: Vector3 = game.player_pos()
		var amount := maxf(level, 0.0)
		if amount < 0.04:
			return "Es ist trocken, erst Regen einschalten"
		for r in range(1, 30):
			for a in 16:
				var at := p + Vector3(cos(a * TAU / 16.0), 0, sin(a * TAU / 16.0)) * r
				if depth_at(at.x, at.z, amount) > 0.8 and Sfx.surface_at(at) == "asphalt":
					return "%d m in Richtung %d Uhr" % [r, wrapi(roundi((atan2(at.x - p.x, p.z - at.z) + game.player.rotation.y) / TAU * 12.0) - 1, 0, 12) + 1]
		return "Keine im Umkreis von 30 m")

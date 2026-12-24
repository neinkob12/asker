extends Node3D
## Der Spieler wird angefahren oder stürzt vom Zweirad (Auftrag 66): Er fliegt wirklich. Dafür bekommt er für die Dauer des Sturzes einen
## Körper wie jeder Passant (dieselbe Figur, dieselbe Ragdoll, derselbe Stoß aus `ImpactSystem._fling`). Die Kamera löst sich weich aus dem
## Kopf, folgt dem Körper und kehrt beim Aufstehen in die Augen zurück. Beschrieben in docs/impact.md, „Der Spieler fliegt“.
##
## Der echte Spieler ist so lange abgeschaltet und wandert unter dem Körper mit, damit Spielstand, Polizei und Verkehr wissen, wo er ist.
## Setzt ihn jemand anders woanders hin (Laden, neues Spiel, Aufwachen, Festnahme), endet der Sturz sofort von selbst.

const B = preload("res://scripts/impact/impact_balance.gd")

enum Phase { NONE, FLY, UP, BACK, DEAD }

var game: Node
var player: Node3D
var phase := Phase.NONE
var body: Pedestrian                    # der Körper des Spielers, vorbereitet und versteckt, solange nichts passiert
var time := 0.0                         # seit dem Stoß
var lain := 0.0                         # so lange liegt er schon ruhig
var lie_time := 0.0                     # so lange soll er liegen (aus der Wucht)
var stats := {"falls": 0, "cancelled": 0}
var last := {}                          # Messwerte des letzten Sturzes für Prüfungen: {from, to, top, time}

var cam: Camera3D
var _eye_from := Transform3D.IDENTITY
var _blend := 0.0
var _center := Vector3.ZERO             # geglättete Mitte des Körpers
var _dir := Vector3.BACK                # waagerecht, vom Körper zur Kamera
var _dist := 3.0
var _orbit := Vector2.ZERO
var _spot := Vector3.ZERO               # dort steht er wieder auf
var _home := Vector3.ZERO               # letzter Platz, an dem er sicher stand
var _set_to := Vector3.ZERO             # Lage, die dieses Skript dem Spieler zuletzt gegeben hat
var _ego := false                       # zurück in die Augen eines Liegenden (Joint)
var _quiet := 0.0
var _was_vy := 0.0


func setup(g: Node) -> void:
	game = g
	name = "Sturz"
	player = g.get("player") as Node3D
	process_physics_priority = 101          # nach `ImpactSystem`
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.06
	cam.far = 900.0
	cam.top_level = true
	add_child(cam)


func active() -> bool:
	return phase != Phase.NONE


## Kann der Spieler jetzt umgeworfen werden? (zu Fuß oder auf dem Zweirad, nicht im Auto, nicht an Bord)
func can_start() -> bool:
	return B.PLAYER_FALL_ENABLED and phase == Phase.NONE and player != null and is_instance_valid(player) and player.has_method("set_active") \
			and player.get("camera") != null and game.get("current_vehicle") == null and player.get("ride") == null and game.get("peds") != null


## Wo der Körper gerade ist (Hüfte).
func hips() -> Vector3:
	if body == null or phase == Phase.NONE:
		return player.global_position + Vector3(0, 0.95, 0)
	return body.call("_hips_world") if body.state != Pedestrian.State.GETUP else body.global_position + Vector3(0, 0.6, 0)


## Liegt er am Boden (nicht mehr in der Luft, noch nicht wieder auf den Beinen)?
func is_low() -> bool:
	return active() and hips().y - player.global_position.y < 0.55


# ====================================================================================================== Anfang

## Ersetzt den Spieler durch seinen Körper. `pose`: Haltung vom Zweirad (`SeatPose.take`) oder leer. Danach ruft `ImpactSystem` den Stoß.
func begin(pose: Array[Transform3D], eye: Transform3D, vel: Vector3, lie: float) -> Pedestrian:
	_build()
	time = 0.0
	lain = 0.0
	lie_time = lie
	_ego = false
	_blend = 0.0
	_orbit = Vector2.ZERO
	_eye_from = eye
	_was_vy = 0.0
	stats["falls"] += 1
	var at := player.global_position
	_home = at
	_reset_body()
	body.global_position = at
	body.rotation.y = player.rotation.y + PI           # Personen schauen nach +Z, der Spieler nach −Z
	body.velocity = vel
	body.visible = true
	body.process_mode = Node.PROCESS_MODE_INHERIT
	if not pose.is_empty():
		SeatPose.give(body, pose)
	player.set("blocking", false)
	player.call("set_active", false)
	_place_player(at)
	phase = Phase.FLY
	_center = at + Vector3(0, 0.95, 0)
	_dir = _pick_dir(eye, vel)
	_dist = 0.6
	cam.global_transform = eye
	cam.make_current()
	last = {"from": at, "to": at, "top": 0.0, "time": 0.0}
	return body


## Noch ein Stoß, während er schon liegt oder aufsteht: `begin` nicht noch einmal, nur die Uhr von vorn.
func again(lie: float) -> void:
	time = 0.0
	lain = 0.0
	lie_time = maxf(lie_time, lie)
	if phase in [Phase.UP, Phase.BACK]:
		phase = Phase.FLY
		_blend = 1.0


func _build() -> void:
	if body != null and is_instance_valid(body):
		return
	var riding: Object = game.get("riding")
	var look: Dictionary = riding.get("rider_look") if riding != null and riding.get("rider_look") is Dictionary else {}
	body = Pedestrian.new()
	body.name = "SpielerKoerper"
	(game.get("peds") as Node).add_child(body)
	body.setup(4711, {"look": look} if not look.is_empty() else {})
	body.remove_from_group(BodyHit.BODIES)
	body.remove_from_group("pedestrians")              # kein Passant: niemand spricht ihn an, zählt ihn oder räumt ihn weg
	body.set_meta("player_body", true)
	body.can_get_up_always = true
	body.temper = "gawk"
	_hide()


func _reset_body() -> void:
	Ragdoll.stop(body.ragdoll)
	body.dead = false
	body.stay_down = false
	body.wounded = false
	body.shot_down = false
	body.knocked_out = false
	body.beaten = false
	body.tripped = false
	body.health = Balance.PED_HEALTH
	body.blend.snapshot.clear()
	body.blend.amount = 0.0
	body.blend.seq = []
	body.blend.seq_time = -1.0
	body.set("lay_since", -1.0)
	body.state = Pedestrian.State.STAND
	body.state_time = 0.0
	body.collision_layer = 0


func _hide() -> void:
	if body != null and is_instance_valid(body):
		Ragdoll.stop(body.ragdoll)
		body.collision_layer = 0
		body.visible = false
		body.velocity = Vector3.ZERO
		body.process_mode = Node.PROCESS_MODE_DISABLED


## Die Seite, von der die Kamera zusieht: möglichst aus der bisherigen Blickrichtung, mit freier Sicht und nicht dort, woher der Wagen kommt.
func _pick_dir(eye: Transform3D, vel: Vector3) -> Vector3:
	var back := eye.basis.z
	back.y = 0.0
	back = back.normalized() if back.length() > 0.05 else Vector3.BACK
	var fly := Vector3(vel.x, 0, vel.z)
	fly = fly.normalized() if fly.length() > 0.5 else Vector3.ZERO
	var best := back
	var best_s := -INF
	for i in 16:
		var d := back.rotated(Vector3.UP, TAU * i / 16.0)
		var s := _free(_center, d, B.CAM_DIST) / B.CAM_DIST + 0.55 * d.dot(back) - 0.7 * absf(d.dot(fly))
		if s > best_s:
			best_s = s
			best = d
	return best


func _free(from: Vector3, d: Vector3, far: float, mask := 1 | 4) -> float:
	var to := from + d * far + Vector3(0, B.CAM_RISE, 0)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))
	return far if hit.is_empty() else maxf((hit["position"] as Vector3).distance_to(from) - 0.25, 0.4)


# ====================================================================================================== Takt

func _physics_process(delta: float) -> void:
	if phase == Phase.NONE:
		# In einem ruhigen Moment vorbereiten, damit der erste Sturz nicht ruckelt
		if body == null and can_start() and bool(player.get("active")) and is_equal_approx(player.global_position.y, _home.y):
			_quiet += delta
			if _quiet > 2.5:
				_build()
		else:
			_quiet = 0.0
		_home = player.global_position if player != null and is_instance_valid(player) else _home
		return
	if _interrupted():
		return
	time += delta
	body.collision_layer = 0
	var h := hips()
	if phase == Phase.FLY:
		last["top"] = maxf(float(last["top"]), h.y - (last["from"] as Vector3).y)
		last["to"] = h
		_hear_landing()
	_follow_player(h)
	match phase:
		Phase.FLY:
			_step_fly(delta)
		Phase.UP:
			_step_up()
		Phase.DEAD:
			_step_dead(delta)
	if phase == Phase.NONE:
		return
	if phase == Phase.BACK:
		_step_back(delta)
	else:
		_step_cam(delta, h)


## Hat jemand anders den Spieler übernommen? Dann räumt der Sturz auf und mischt sich nicht mehr ein.
func _interrupted() -> bool:
	if not is_instance_valid(body) or not is_instance_valid(player):
		phase = Phase.NONE
		return true
	var riding: Object = game.get("riding")
	var taken: bool = game.get("current_vehicle") != null or (riding != null and riding.get("mounted") != null) or player.get("ride") != null
	if taken or bool(player.get("active")):
		cancel(false)
		return true
	if player.global_position.distance_to(_set_to) > 0.6:
		cancel(true)
		return true
	if bool(game.get("busy_scene")) and not GameState.down:       # Festnahme mitten im Sturz: gleich wieder auf den Füßen
		_place_player(_find_spot(body.global_position))
		cancel(true)
		return true
	return false


## Beendet den Sturz sofort. `wake`: der Spieler wird wieder eingeschaltet, wo er gerade ist.
func cancel(wake: bool) -> void:
	if phase == Phase.NONE:
		return
	phase = Phase.NONE
	stats["cancelled"] += 1
	_hide()
	if wake:
		player.call("set_active", true)


func _step_fly(delta: float) -> void:
	if GameState.down and not body.dead:
		body.dead = true
	if body.state == Pedestrian.State.RAGDOLL:
		var still := body.state_time > 0.6 and Ragdoll.at_rest(body.ragdoll)
		lain = lain + delta if still else lain
		if not body.dead and lain < lie_time and time < B.LIE_MAX:
			body.ragdoll_rest_time = 0.0
			body.state_time = minf(body.state_time, PhysicsBalance.FLUNG_MAX_TIME - 0.2)
	elif body.state == Pedestrian.State.GETUP:
		phase = Phase.UP
		last["time"] = time
	elif body.state in [Pedestrian.State.DEAD, Pedestrian.State.KO]:
		phase = Phase.DEAD
	if body.dead and time > 1.2:
		_fade_down(delta)


func _step_up() -> void:
	var length: float = body.blend.seq[body.blend.seq.size() - 1][0] if not body.blend.seq.is_empty() else 0.0
	if body.state != Pedestrian.State.GETUP or body.state_time > length - B.BACK_TIME:
		_begin_back(false)


func _step_dead(delta: float) -> void:
	body.state_time = minf(body.state_time, 1.0)              # ein Toter verschwindet sonst nach einer Weile
	_fade_down(delta)
	if not GameState.down:
		_begin_back(true)                                         # der Joint hilft: liegend in die Augen zurück, `Player` steht selbst auf


## Grauer Bildschirm und die Wahl (Joint, Aufgeben) hängen an `Player.down_t`, der abgeschaltete Spieler zählt es nicht selbst weiter.
func _fade_down(delta: float) -> void:
	player.set("down_t", move_toward(float(player.get("down_t")), 1.0, delta / 0.9))


func _begin_back(ego: bool) -> void:
	phase = Phase.BACK
	_ego = ego
	_blend = 0.0
	_eye_from = cam.global_transform
	_spot = _find_spot(body.global_position if not ego else Vector3(hips().x, player.global_position.y, hips().z))
	last["time"] = maxf(float(last["time"]), time)


func _step_back(delta: float) -> void:
	_blend = minf(_blend + delta / B.BACK_TIME, 1.0)
	var k := smoothstep(0.0, 1.0, _blend)
	var goal := _eye_goal()
	cam.global_transform = Transform3D(Basis(_eye_from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), k)), _eye_from.origin.lerp(goal.origin, k))
	if cam.global_position.distance_to(goal.origin) < 0.75 or _blend > 0.7:
		body.visible = false                                       # sonst säße die Kamera im Hinterkopf
	if _blend >= 1.0:
		_finish(goal)


## Augen des Spielers an seinem Platz; er schaut dorthin, wohin die Kamera zuletzt sah (keine Drehung am Schluss).
func _eye_goal() -> Transform3D:
	var look := -_eye_from.basis.z
	var yaw := atan2(-look.x, -look.z)
	var b := Basis(Vector3.UP, yaw)
	if _ego:
		return Transform3D(b * Basis(Vector3.BACK, deg_to_rad(68.0)), _spot + Vector3(0, 0.32, 0))
	return Transform3D(b, _spot + Vector3(0, 1.68, 0))


func _finish(goal: Transform3D) -> void:
	phase = Phase.NONE
	_hide()
	var look := -goal.basis.z
	player.global_position = _spot + Vector3(0, 0.02, 0)
	player.rotation.y = atan2(-look.x, -look.z)
	player.set("pitch", 0.0)
	if not _ego:
		player.set("down_t", 0.0)
	player.set("was_on_floor", true)
	player.set("last_fall_speed", 0.0)
	player.set("landing_dip", 0.0)
	player.set("landing_vel", 0.0)
	player.call("set_active", true)
	Events.send("player_got_up", {"pos": player.global_position, "after": time})


# ====================================================================================================== Ort

func _place_player(p: Vector3) -> void:
	player.global_position = p
	player.set("velocity", Vector3.ZERO)
	_set_to = p


## Der abgeschaltete Spieler wandert unter dem Körper auf dem Boden mit.
func _follow_player(h: Vector3) -> void:
	var y := _ground(h + Vector3(0, 0.25, 0), 6.0)
	if y == -INF:
		if h.y < _home.y - 12.0:                                    # aus der Welt gefallen
			_place_player(_home)
			cancel(true)
		return
	_place_player(Vector3(h.x, y + 0.02, h.z))


func _ground(from: Vector3, deep: float) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0, deep, 0), 1))
	return -INF if hit.is_empty() else (hit["position"] as Vector3).y


## Ein freier Platz zum Stehen, so nah wie möglich beim Körper und nie hinter einer Wand.
func _find_spot(near: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.76
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1 | 4 | 8 | 32
	q.exclude = [(player as CollisionObject3D).get_rid(), body.get_rid()]
	var from := near + Vector3(0, 0.6, 0)
	for r: float in [0.0, 0.45, 0.8, 1.2, 1.8, 2.5, 3.4]:
		for i in (1 if r == 0.0 else 12):
			var p := near + Vector3(sin(TAU * i / 12.0), 0, cos(TAU * i / 12.0)) * r
			var y := _ground(p + Vector3(0, 0.9, 0), 2.4)
			if y == -INF:
				continue
			p.y = y
			q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.95, 0))
			if not space.intersect_shape(q, 1).is_empty():
				continue
			if r > 0.0 and not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, p + Vector3(0, 0.6, 0), 1)).is_empty():
				continue
			return p
	return _home


## Aufschlag nach dem Flug: der Körper wird unten plötzlich langsamer.
func _hear_landing() -> void:
	if body.state != Pedestrian.State.RAGDOLL:
		return
	var b := Ragdoll.body(body.ragdoll, "DEF-hips")
	if b == null:
		return
	var vy := b.linear_velocity.y
	if vy - _was_vy > 1.6 and _was_vy < -1.4 and time > 0.12:
		Sfx.play_at("thud", b.global_position, clampf(-8.0 - _was_vy * 1.6, -8.0, 2.0))
	_was_vy = vy


# ====================================================================================================== Kamera

func _unhandled_input(event: InputEvent) -> void:
	if phase == Phase.NONE or phase == Phase.BACK or not (event is InputEventMouseMotion) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	_orbit.x -= event.screen_relative.x * 0.004
	_orbit.y = clampf(_orbit.y + event.screen_relative.y * 0.003, -0.35, 0.8)


## Ruhig hinterher: Die Kamera folgt der geglätteten Mitte zwischen Hüfte und Kopf, dreht nie mit dem Körper und wackelt nicht. Wer die
## Kamerabewegung im Pausenmenü verringert hat, sieht aus etwas mehr Abstand und noch ruhiger zu.
func _step_cam(delta: float, h: Vector3) -> void:
	var calm := 1.0 - clampf(HandMotion.amount(), 0.0, 1.0)
	var head := Ragdoll.bone_world(body.ragdoll, body.skeleton, "DEF-head").origin if body.state == Pedestrian.State.RAGDOLL else h
	var want := h.lerp(head, 0.45)
	_center = _center.lerp(want, 1.0 - exp(-lerpf(9.0, 6.0, calm) * delta))
	if _center.distance_to(want) > 2.2:
		_center = want + (_center - want).limit_length(2.2)          # bei hohem Tempo nie abhängen lassen
	var d := _dir.rotated(Vector3.UP, _orbit.x)
	var far := B.CAM_DIST + 0.7 * calm
	var free := _free(_center, d, far)
	# Wände schieben die Kamera sofort heran, Autos nur weich: Eines, das zwischen beiden durchfährt, risse sie sonst in einem Bild nach vorn
	_dist = minf(lerpf(_dist, free, 1.0 - exp(-(5.0 if free > _dist else 11.0) * delta)), _free(_center, d, far, 1))
	var pos := _center + d * _dist + Vector3(0, (B.CAM_RISE + _orbit.y * 2.0) * _dist / far, 0)
	var floor_y := player.global_position.y + 0.25
	pos.y = maxf(pos.y, floor_y)
	var goal := Transform3D(Basis.looking_at((_center - pos).normalized(), Vector3.UP), pos)
	if _blend < 1.0:
		_blend = minf(_blend + delta / B.OUT_TIME, 1.0)
		var k := smoothstep(0.0, 1.0, _blend)
		cam.global_transform = Transform3D(Basis(_eye_from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), k)), _eye_from.origin.lerp(goal.origin, k))
		body.visible = cam.global_position.distance_to(head) > 0.3
	else:
		cam.global_transform = goal
		body.visible = true

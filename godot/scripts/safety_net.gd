class_name SafetyNet
extends Node
## Sicherheitsnetz gegen Festhängen: Steckt der Spieler länger als `STUCK_TIME` Sekunden trotz Eingabe in allen Richtungen fest
## (eingeklemmt, Splitter im Boden, Lücke am Rand) oder fällt er unter den Boden, setzt ihn das Netz mit kurzer Blende an den
## letzten sicheren Punkt. Taste R (zurück zum Start) bleibt unverändert. Wer nur gegen eine Wand läuft, ist nicht „fest“: Dann ist
## mindestens eine Richtung frei und nichts passiert.

signal rescued(reason: String)

const STUCK_TIME := 1.5
const FALL_Y := WorldDepth.FALL
const SAFE_EVERY := 0.5            # alle 0,5 s prüfen, ob der Platz rundum frei ist
const SAFE_KEEP := 40              # so viele sichere Punkte merken (20 s)
const SAFE_MIN_DIST := 3.0         # beim Zurücksetzen mindestens so weit weg vom Festhängeort
const GHOST_TIME := 0.2             # so lange stehen trotz freiem Weg, dann Schritt
const MAX_FREE := 2                # höchstens so viele freie Richtungen gelten als eingeklemmt (Keil zwischen zwei Wänden)
const NUDGE_TIME := 0.25           # nach so langem Festhängen erst ein kleiner Hub (5 cm), dann erst das Zurücksetzen
const NUDGE_LIFT := 0.05
const PROBE := 0.3                 # so weit muss ein Schritt frei sein, damit die Richtung zählt
const MOVE_EPS := 0.4              # unter dieser Geschwindigkeit (m/s) zählt es als „bewegt sich nicht“

var player: Node3D
var hud: Node
var fallback := Vector3.ZERO       # Platz, wenn noch kein sicherer Punkt gemerkt ist (Startpunkt)
var fallback_yaw := 0.0
var enabled := true
var allow_rescue := true           # Prüfskripte schalten das Zurücksetzen ab, um echte Fallen zu zählen
var nudges := 0
var unghosts := 0
var ghost_time := 0.0
var _nudged := false
var safe_points: Array[Vector3] = []
var stuck_time := 0.0
var rescues := 0
var _safe_t := 0.0
var _shape: CollisionShape3D
var _last_pos := Vector3.ZERO
var _busy := false


func _physics_process(delta: float) -> void:
	if not enabled or player == null or _busy or not player.active or not player.input_enabled or GameState.down:
		stuck_time = 0.0
		if player != null:
			_last_pos = player.global_position
		return
	var pos: Vector3 = player.global_position
	# Unter den Boden gefallen
	if pos.y < WorldDepth.fall_limit(pos):            # in der U-Bahn liegt der Boden tiefer (Auftrag 62)
		rescue("fall")
		return
	# Sichere Punkte merken
	_safe_t += delta
	if _safe_t >= SAFE_EVERY and player.is_on_floor() and free_directions() >= 6:
		_safe_t = 0.0
		safe_points.append(pos)
		if safe_points.size() > SAFE_KEEP:
			safe_points.pop_front()
	# Festhängen: Eingabe, aber keine Bewegung, und rundum blockiert
	var wish := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var speed := Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length() / maxf(delta, 0.0001)
	_last_pos = pos
	if wish.length() > 0.5 and speed < MOVE_EPS and free_directions() <= MAX_FREE:
		stuck_time += delta
	else:
		stuck_time = maxf(stuck_time - delta * 2.0, 0.0)
		if stuck_time <= 0.0:
			_nudged = false
	# Geisterkontakt: Der Körper steht trotz Eingabe, obwohl der Weg frei ist (er hängt an einer Dreieckskante oder einer Berührung
	# von 0,5 mm im Boden). Ein Schritt in Wunschrichtung mit 3 cm Hub löst es.
	if wish.length() > 0.5 and speed < MOVE_EPS and not (player as CharacterBody3D).is_on_wall() and _path_free(wish):
		ghost_time += delta
		if ghost_time >= GHOST_TIME:
			ghost_time = 0.0
			unghost(wish)
	else:
		ghost_time = 0.0
	if stuck_time >= NUDGE_TIME and not _nudged:
		_nudged = true
		nudge()
	if stuck_time >= STUCK_TIME and allow_rescue:
		rescue("stuck")


## Ist der Weg in Wunschrichtung (relativ zum Blick) 15 cm weit frei?
func _path_free(wish: Vector2) -> bool:
	var body := player as CharacterBody3D
	var dir: Vector3 = body.global_transform.basis * Vector3(wish.x, 0.0, wish.y)
	dir.y = 0.0
	if dir.length() < 0.1:
		return false
	return not _blocked(body.global_transform, dir.normalized() * 0.15)


## Setzt den Körper 12 cm in Wunschrichtung und 3 cm hoch (Geisterkontakt).
func unghost(wish: Vector2) -> void:
	var body := player as CharacterBody3D
	var dir: Vector3 = (body.global_transform.basis * Vector3(wish.x, 0.0, wish.y)).normalized()
	var t := body.global_transform.translated(Vector3(0, 0.03, 0))
	if body.test_move(body.global_transform, Vector3(0, 0.03, 0)):
		t = body.global_transform
	if _blocked(t, dir * 0.12):
		return
	unghosts += 1
	player.global_transform = t.translated(dir * 0.12)


## Kleiner Schubs aus dem Keil: Zwischen zwei schrägen Wänden (Bank und Bahn) bleibt der Körper sonst an den Kanten hängen. Der Körper
## wird 5 cm angehoben und 25 cm in die freieste Richtung gesetzt (die Richtung, in die ein Schritt am weitesten ohne Wand geht).
func nudge() -> void:
	var body := player as CharacterBody3D
	var up := body.global_transform.translated(Vector3(0, NUDGE_LIFT, 0))
	if body.test_move(body.global_transform, Vector3(0, NUDGE_LIFT, 0)):
		up = body.global_transform
	var best := Vector3.ZERO
	var best_dist := 0.0
	for i in 16:
		var a := TAU * float(i) / 16.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var lo := 0.0
		var hi := 1.0
		if not _blocked(up, dir * hi):
			lo = hi
		else:
			for k in 5:
				var mid := (lo + hi) * 0.5
				if _blocked(up, dir * mid):
					hi = mid
				else:
					lo = mid
		if lo > best_dist:
			best_dist = lo
			best = dir
	if best_dist < 0.3:
		return
	nudges += 1
	player.global_transform = up.translated(best * minf(best_dist * 0.5, 0.25))
	player.velocity = Vector3.ZERO


## Ist ein Schritt von `from` aus versperrt? Jolt übergeht bei `test_move` einen Körper, den die Kapsel am Start schon berührt, ganz
## (auch seine übrigen Formen: drei Wände eines Käfigs aus einem Körper galten so als frei). Deshalb prüft zusätzlich ein
## Überlappungstest der Kapsel am Ziel, 4 cm angehoben, damit Boden und Nähte im Boden nicht zählen.
func _blocked(from: Transform3D, motion: Vector3) -> bool:
	var body := player as CharacterBody3D
	if body.test_move(from, motion):
		return true
	if _shape == null:
		for c in body.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape != null:
				_shape = c
				break
		if _shape == null:
			return false
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape.shape
	q.transform = from.translated(motion + Vector3(0, 0.04, 0)) * _shape.transform
	q.collision_mask = body.collision_mask
	q.exclude = [body.get_rid()]
	return not body.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Wie viele der acht Richtungen sind einen Schritt weit frei (ohne Sprung, ohne Stufe)?
func free_directions() -> int:
	var free := 0
	var body := player as CharacterBody3D
	for i in 8:
		var a := TAU * float(i) / 8.0
		var m := Vector3(cos(a), 0.0, sin(a)) * PROBE
		if not _blocked(body.global_transform, m):
			free += 1
		else:
			# Eine niedrige Kante (Bordstein) ist keine Wand: eine Stufe hoch und dann frei?
			var up := body.global_transform.translated(Vector3(0, 0.38, 0))
			if not body.test_move(body.global_transform, Vector3(0, 0.38, 0)) and not _blocked(up, m):
				free += 1
	return free


## Zielpunkt: der jüngste sichere Punkt, der weit genug vom Festhängeort liegt, sonst der Startpunkt.
func pick_target() -> Vector3:
	var here: Vector3 = player.global_position
	for i in range(safe_points.size() - 1, -1, -1):
		if Vector2(safe_points[i].x - here.x, safe_points[i].z - here.z).length() >= SAFE_MIN_DIST and safe_points[i].y > WorldDepth.fall_limit(safe_points[i]) + 1.0:
			return safe_points[i]
	return fallback


func rescue(reason: String) -> void:
	if _busy:
		return
	_busy = true
	rescues += 1
	var target := pick_target()
	if hud != null and hud.has_method("fade_to"):
		await hud.fade_to(0.85, 0.18).finished
	player.global_position = target + Vector3(0, 0.15, 0)
	player.velocity = Vector3.ZERO
	stuck_time = 0.0
	_last_pos = player.global_position
	await get_tree().physics_frame
	if hud != null and hud.has_method("fade_to"):
		hud.fade_to(0.0, 0.4)
		hud.toast("Du hingst fest und stehst wieder frei.", "warn")
	_busy = false
	rescued.emit(reason)

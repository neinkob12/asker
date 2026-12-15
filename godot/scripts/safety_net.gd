class_name SafetyNet
extends Node
## Sicherheitsnetz gegen Festhängen: Steckt der Spieler länger als `STUCK_TIME` Sekunden trotz Eingabe in allen Richtungen fest
## (eingeklemmt, Splitter im Boden, Lücke am Rand) oder fällt er unter den Boden, setzt ihn das Netz mit kurzer Blende an den
## letzten sicheren Punkt. Taste R (zurück zum Start) bleibt unverändert. Wer nur gegen eine Wand läuft, ist nicht „fest“: Dann ist
## mindestens eine Richtung frei und nichts passiert.

signal rescued(reason: String)

const STUCK_TIME := 1.5
const FALL_Y := -3.0
const SAFE_EVERY := 0.5            # alle 0,5 s prüfen, ob der Platz rundum frei ist
const SAFE_KEEP := 40              # so viele sichere Punkte merken (20 s)
const SAFE_MIN_DIST := 3.0         # beim Zurücksetzen mindestens so weit weg vom Festhängeort
const PROBE := 0.3                 # so weit muss ein Schritt frei sein, damit die Richtung zählt
const MOVE_EPS := 0.4              # unter dieser Geschwindigkeit (m/s) zählt es als „bewegt sich nicht“

var player: Node3D
var hud: Node
var fallback := Vector3.ZERO       # Platz, wenn noch kein sicherer Punkt gemerkt ist (Startpunkt)
var fallback_yaw := 0.0
var enabled := true
var safe_points: Array[Vector3] = []
var stuck_time := 0.0
var rescues := 0
var _safe_t := 0.0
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
	if pos.y < FALL_Y:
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
	if wish.length() > 0.5 and speed < MOVE_EPS and player.is_on_floor() and free_directions() == 0:
		stuck_time += delta
	else:
		stuck_time = maxf(stuck_time - delta * 2.0, 0.0)
	if stuck_time >= STUCK_TIME:
		rescue("stuck")


## Wie viele der acht Richtungen sind einen Schritt weit frei (ohne Sprung, ohne Stufe)?
func free_directions() -> int:
	var free := 0
	var body := player as CharacterBody3D
	for i in 8:
		var a := TAU * float(i) / 8.0
		var m := Vector3(cos(a), 0.0, sin(a)) * PROBE
		if not body.test_move(body.global_transform, m):
			free += 1
		else:
			# Eine niedrige Kante (Bordstein) ist keine Wand: eine Stufe hoch und dann frei?
			var up := body.global_transform.translated(Vector3(0, 0.38, 0))
			if not body.test_move(body.global_transform, Vector3(0, 0.38, 0)) and not body.test_move(up, m):
				free += 1
	return free


## Zielpunkt: der jüngste sichere Punkt, der weit genug vom Festhängeort liegt, sonst der Startpunkt.
func pick_target() -> Vector3:
	var here: Vector3 = player.global_position
	for i in range(safe_points.size() - 1, -1, -1):
		if Vector2(safe_points[i].x - here.x, safe_points[i].z - here.z).length() >= SAFE_MIN_DIST and safe_points[i].y > FALL_Y + 1.0:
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

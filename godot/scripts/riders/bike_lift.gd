class_name BikeLift
extends Node
## Ein liegendes Zweirad aufheben (Auftrag 66): Der Spieler tritt an die Seite, auf der Lenker und Sattel liegen, geht in die Hocke, greift
## beides und drückt die Maschine hoch; danach steigt er auf. Je schwerer, desto länger, und das Motorrad sackt einmal nach. S oder ein
## Treffer bricht ab, dann fällt es zurück. Solange es läuft, führt dieses Skript den Spieler (`Player.lifting`), die Hände heften an Griff
## und Sitzbank (`Hands.pin`).

signal done(w: TwoWheeler)

## `time` vom Zupacken bis es steht (s), `crouch` so tief gehen die Augen (m), `slip` Anteil, um den es unterwegs nachsackt
const KINDS := {
	"bike": {"time": 0.95, "crouch": 0.62, "slip": 0.0},
	"scooter": {"time": 0.9, "crouch": 0.62, "slip": 0.0},
	"moped": {"time": 1.6, "crouch": 0.72, "slip": 0.05},
	"motorbike": {"time": 2.4, "crouch": 0.78, "slip": 0.1},
}
const REACH := 0.34                      # Hinhocken und Zufassen (s)
const LEAVE := 0.16                      # sie steht, er hält sie noch kurz, dann steigt er auf (s)
const WALK := 3.2                        # so schnell tritt er an die Maschine (m/s)
const FAR := 0.52                        # liegend: Abstand der Füße vom Lenker (m)
const SHOULDER := 0.17                   # E-Roller: so weit neben der Körpermitte zieht die Hand (m)
const BESIDE := Vector2(0.2, 0.46)       # E-Roller, am Ende: so weit neben dem Trittbrett und hinter dem Lenker steht er (m)
const NEAR := 0.62                       # stehend: Abstand der Füße von der Mitte der Maschine (m)

var player: Node3D
var armory := Callable()                 # liefert die Waffenkammer (oder null), damit eine gezogene Waffe wegkommt
var wheeler: TwoWheeler = null
var t := 0.0                             # läuft ab dem Moment, in dem er dort steht
var side := 1.0                          # Vorzeichen der Neigung, mit der es liegt
var stats := {"started": 0, "done": 0, "aborted": 0}
var _spot := Vector3.ZERO
var _from := Vector3.ZERO
var _walk_t := 0.0
var _feet := 0.0                         # Höhe des Bodens unter seinen Füßen (Gehweg oder Fahrbahn)
var _walk_len := 0.0
var _hands_on := true
var _health := 0.0
var _grabbed := false


func active() -> bool:
	return wheeler != null


## Legt los. false: Es liegt nicht, oder der Spieler hat gerade zu tun (dann steigt er auf wie früher).
func start(w: TwoWheeler, who: Node3D) -> bool:
	if active() or w == null or w.fallen <= 0.0 or not who.call("can_act") or who.get("ride") != null:
		return false
	player = who
	wheeler = w
	side = 1.0 if w.model.rotation.z >= 0.0 else -1.0
	w.skid_velocity = Vector3.ZERO
	t = 0.0
	_walk_t = 0.0
	_grabbed = false
	_health = GameState.health
	_from = player.global_position
	# Lenker und Sattel liegen auf der Seite −side; ist dort kein Platz, hebt er von da, wo er steht
	var lane := w.global_transform.basis.x * -side
	_spot = _stand_at(0.0)
	_hands_on = _free(_spot) and (w.kind != "scooter" or _free(_stand_at(1.0)))
	if not _hands_on:
		_spot = _from
	else:
		_spot.y = _ground(_spot)
	_feet = _spot.y
	var straight := Vector3(_spot.x - _from.x, 0.0, _spot.z - _from.z).length()
	var other := (_from - w.global_position).dot(lane) < 0.0
	_walk_len = maxf((straight * (1.35 if other else 1.0)) / WALK, 0.12) if _hands_on else 0.0
	player.set("lifting", self)
	if armory.is_valid():
		var a: Variant = armory.call()
		if a is Object and is_instance_valid(a) and a.armed():
			a.holster()                                          # beide Hände frei; auf dem Zweirad ist die Waffe ohnehin weg
	stats["started"] += 1
	return true


## Wo seine Füße stehen, wenn die Maschine zu `k` (0 liegt, 1 steht) aufgerichtet ist.
func _stand_at(k: float) -> Vector3:
	var w := wheeler
	var out := w.global_transform.basis.x * -side
	var bar := sin(TwoWheeler.LAY_ANGLE * (1.0 - k)) * float((w.spec["grip"] as Vector3).y)
	var p := w.global_position + out * (bar + lerpf(FAR, NEAR, k)) - w.global_transform.basis.z * _middle()
	if w.kind == "scooter":
		# Er dreht sich beim Hochziehen mit und steht am Ende neben dem Trittbrett hinter dem Lenker, bereit zum Aufsteigen
		p = p.lerp(w.global_transform * Vector3(-side * BESIDE.x, 0.0, (w.spec["grip"] as Vector3).z + BESIDE.y), _turned(k))
	p.y = w.global_position.y if t <= 0.0 else _feet
	return p


## E-Roller: wie weit er sich vom Blick auf die Seite nach vorn gedreht hat (0 .. 1)
func _turned(k: float) -> float:
	return k if wheeler.kind == "scooter" else 0.0


## Mitte zwischen Lenker und Sattel, nach vorn gemessen
func _middle() -> float:
	if wheeler.kind == "scooter":
		return -(wheeler.spec["grip"] as Vector3).z + SHOULDER    # der Griff liegt vor der Schulter der Hand, die ihn nimmt
	return -((wheeler.spec["grip"] as Vector3).z + (wheeler.spec["seat"] as Vector3).z) * 0.5


func _free(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.26
	cap.height = 1.5
	q.shape = cap
	q.transform.origin = at + Vector3(0, 1.0, 0)
	q.collision_mask = 1 | 4 | 32
	q.exclude = [wheeler.get_rid(), player.call("get_rid")]
	var space := player.get_world_3d().direct_space_state
	if not space.intersect_shape(q, 1).is_empty():
		return false
	# auch nichts dazwischen: hinter einer Wand wäre der Platz wohl frei, aber nicht seiner
	var up := Vector3(0, 0.7, 0)
	var sight := PhysicsRayQueryParameters3D.create(wheeler.global_position + up, at + up, q.collision_mask, q.exclude)
	return space.intersect_ray(sight).is_empty() and absf(_ground(at) - at.y) < 0.35


func _ground(at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.8, 0), at + Vector3(0, -1.2, 0), 1, [wheeler.get_rid(), player.call("get_rid")])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	return (hit["position"] as Vector3).y if not hit.is_empty() else -INF


func total() -> float:
	return REACH + float(KINDS[wheeler.kind]["time"]) + LEAVE


## Wie weit sie steht (0 .. 1) zur Zeit `at` seit dem Hinhocken: Der Anfang ist schwer, oben geht es leicht.
func raised(at: float) -> float:
	var d: Dictionary = KINDS[wheeler.kind]
	var x := clampf((at - REACH) / float(d["time"]), 0.0, 1.0)
	var k := x * x * (3.0 - 2.0 * x)
	return clampf(k - float(d["slip"]) * sin(PI * clampf((x - 0.3) / 0.28, 0.0, 1.0)), 0.0, 1.0)


## Ein Physikschritt, gerufen vom Spieler statt seines Laufens.
func move(delta: float) -> void:
	if not is_instance_valid(wheeler) or not wheeler.is_inside_tree() or wheeler.fallen <= 0.0 or wheeler.mounted:
		stop("weg")
		return
	if GameState.down or GameState.health < _health - 0.5:
		stop("getroffen")
		return
	if t + _walk_t > 0.25 and Input.is_action_pressed("move_back"):
		stop("abgebrochen")
		return
	_health = GameState.health
	player.set("velocity", Vector3.ZERO)
	if _walk_t < _walk_len:
		_walk_t += delta
		var u := smoothstep(0.0, 1.0, clampf(_walk_t / _walk_len, 0.0, 1.0))
		var p := _from.lerp(_spot, u)
		# von der falschen Seite: um das Ende herum, nicht hindurch
		var lane := wheeler.global_transform.basis.x * -side
		if (_from - wheeler.global_position).dot(lane) < 0.0:
			var along := wheeler.global_transform.basis.z
			var end := 1.0 if (_from - wheeler.global_position).dot(along) >= 0.0 else -1.0
			p += along * end * sin(u * PI) * 1.15
		p.y = _from.y if absf(_from.y - _spot.y) < 0.02 else lerpf(_from.y, _spot.y, u)
		player.global_position = p
		_look(delta, 0.0)
		return
	t += delta
	var k := raised(t)
	wheeler.model.rotation.z = side * TwoWheeler.LAY_ANGLE * (1.0 - k)
	wheeler.model.position.y = 0.12 * (1.0 - k)
	if _hands_on:
		player.global_position = _stand_at(k)
	_look(delta, k)
	if not _grabbed and t >= REACH * 0.8:
		_grabbed = true
		Sfx.play("hand_metal", -8.0)
	if t >= total():
		_finish()


## Augen: hinunter in die Hocke, der Blick liegt auf der Maschine und kommt mit ihr hoch.
func _look(delta: float, k: float) -> void:
	var crouch := float(KINDS[wheeler.kind]["crouch"]) * smoothstep(0.0, REACH, t) * (1.0 - smoothstep(0.15, 0.95, k))
	player.set("sit_drop", crouch)
	var goal: Vector3 = wheeler.model.global_transform * Vector3(0.0, 0.92 if wheeler.kind == "scooter" else 0.72, -_middle())
	var to := goal - player.global_position
	var yaw := lerp_angle(atan2(-to.x, -to.z), wheeler.global_rotation.y, _turned(k))
	var ease := 1.0 - exp(-delta * 9.0)
	player.rotation.y = lerp_angle(player.rotation.y, yaw, ease)
	var eye := 1.68 - crouch
	var pitch := lerpf(clampf(atan2(to.y - eye, Vector2(to.x, to.z).length()), -1.15, 0.1), -0.62, _turned(k))
	player.set("pitch", lerpf(float(player.get("pitch")), pitch, ease))


## Hände am Ende des Bildes: Der Griff wandert mit der Maschine.
func _process(_delta: float) -> void:
	if not active() or not _hands_on or not is_instance_valid(wheeler) or t <= 0.0:
		return
	var hands: Node = player.get("hands")
	if hands == null:
		return
	var weight := smoothstep(0.05, REACH, t)                   # losgelassen wird erst, wenn er aufsitzt
	for i in _hands():
		hands.call("pin", i, _grip_pose(i), weight)


## Welche Hände zupacken: den leichten E-Roller zieht man mit einer am Lenker hoch (der, die ihn danach auch fährt), alles andere braucht beide.
func _hands() -> Array:
	return [1 if side > 0.0 else 0] if wheeler.kind == "scooter" else [0, 1]


## Der E-Roller liegt auf einem Lenkerende, das andere ragt nach oben: Dort fasst die Hand zu und bleibt fest daran, bis er steht. Die Finger
## liegen immer um dieselbe Stange; der Unterarm kommt immer von hinten, wo die Schulter ist.
func _one_hand() -> Dictionary:
	var w := wheeler
	var m := w.model.global_transform
	var g: Vector3 = w.spec["grip"]
	var axis := m.basis.x.normalized()
	var forward := -w.global_transform.basis.z
	var k := raised(t)
	var fingers := (-m.basis.y.normalized() * lerpf(0.75, 0.35, k) + forward).normalized()
	fingers = (fingers - axis * fingers.dot(axis)).normalized()
	var back := fingers.cross(axis)
	if back.dot(m.basis.y) < 0.0:                              # Handrücken: oben, wenn er steht; zum Spieler, solange er liegt
		back = -back
	return {"at": m * Vector3((g.x - 0.05) * side, g.y, g.z), "basis": HandFight.hand_basis(fingers, back), "palm": Vector3(0.0, -0.042, -0.082),
			"j": HandGrip.from_curl(PackedFloat32Array([0.78, 0.8, 0.82, 0.84, 0.6]))}


## Haltung der Hand `i` (0 links): die vordere am Lenkergriff, die hintere an der Kante der Sitzbank.
func _grip_pose(i: int) -> Dictionary:
	if wheeler.kind == "scooter":
		return _one_hand()
	var w := wheeler
	var m := w.model.global_transform
	var away := w.global_transform.basis.x * side             # vom Spieler zur Maschine
	var forward := -w.global_transform.basis.z
	var left_is_front := away.cross(Vector3.UP).dot(forward) < 0.0
	var front := (i == 0) == left_is_front
	var near := -side                                          # die Seite der Maschine, an der er steht
	var g: Vector3 = w.spec["grip"]
	var at: Vector3
	var axis: Vector3
	if front:
		at = m * Vector3((g.x - 0.035) * near, g.y, g.z)
		axis = (m.basis.x).normalized()
	else:
		var s: Vector3 = w.spec["seat"]
		at = m * Vector3(0.09 * near, s.y - 0.05, s.z + (0.02 if w.kind == "bike" else 0.12))
		axis = (m.basis.z).normalized()
	# Handrücken zum Spieler und nach oben, Finger quer zur Stange von ihm weg
	var back := (Vector3.UP * 0.75 - away * 0.55).normalized()
	back = (back - axis * back.dot(axis)).normalized()
	var fingers := axis.cross(back)
	var inward := away.cross(Vector3.UP) * (1.0 if i == 0 else -1.0)      # das Handgelenk kommt immer von der eigenen Seite
	if fingers.dot(away + Vector3.DOWN * 0.3 + inward * 0.6) < 0.0:
		fingers = -fingers
	return {"at": at, "basis": HandFight.hand_basis(fingers, back), "palm": Vector3(0.0, -0.042, -0.082),
			"j": HandGrip.from_curl(PackedFloat32Array([0.72, 0.74, 0.76, 0.78, 0.5]))}


func _release() -> void:
	var hands: Node = player.get("hands") if is_instance_valid(player) else null
	if hands != null:
		hands.call("unpin", 0)
		hands.call("unpin", 1)
	if is_instance_valid(player):
		player.set("sit_drop", 0.0)
		player.set("lifting", null)


func _finish() -> void:
	var w := wheeler
	w.model.rotation.z = 0.0
	w.model.position.y = 0.0
	w.set_upright()
	_release()
	wheeler = null
	stats["done"] += 1
	done.emit(w)


## Abbruch: Die Hände lassen los, die Maschine fällt dorthin zurück, wo sie lag.
func stop(why := "") -> void:
	if not active():
		return
	var w := wheeler
	_release()
	wheeler = null
	stats["aborted"] += 1
	stats["why"] = why
	if is_instance_valid(w) and w.is_inside_tree() and w.fallen > 0.0 and not w.mounted:
		if absf(w.model.rotation.z) < TwoWheeler.LAY_ANGLE - 0.05:
			Sfx.play("thud", -8.0)
		w.tip_over(side)

class_name HoldupAct
extends SkeletonModifier3D
## Gemeinsames Handwerk für Überfallene (docs/ueberfaelle.md, „Wer die Waffe sieht“): Hände laufen auf Bahnen zu Zielen, die sie wirklich
## treffen, der Rumpf beugt sich nur so weit, wie die Arme es brauchen, dazu Zittern, Atem und Ducken. `TillAct` (Verkäufer) und `PurseAct`
## (Passant) sagen, was der Reihe nach geschieht (`beat`), der Rest steht hier.
##
## Darunter liegt die aufgenommene Angst (`PanicPose` in `HandsUp`): Das Ziel "under" gibt eine Hand an sie zurück.
## Schicht am Skelett nach `HandsUp`, vor `PedFeet`. Solange `ped.holdup` gesetzt ist und die Figur bedroht ist, führt `drive` sie auch
## (Schritte, Drehen). Verlässt sie den Zustand (Treffer, Tod, Flucht), endet alles von selbst (`step`).
## Achsen des Skeletts: Y oben, die Figur schaut nach +Z, ihre linke Seite liegt bei +X. Griffpunkte in Metern.

const SIDES := ["R", "L"]
const LEAN_MAX := 0.85                 # rad: weiter beugt sich niemand über die Theke
const STOOP_MAX := 0.12                # rad: so krumm darf er von sich aus stehen
const LEAN_RATE := 4.2                 # rad/s
const SPINE := [["DEF-spine.001", 0.45], ["DEF-spine.002", 0.35], ["DEF-spine.003", 0.20]]
const SIDE_STEP := 0.80                # m/s seitwärts: dabei setzen die Füße hastiger nach (`PedFeet.hurry`)
const HURRY := 1.7
const LAYER_IN := 6.0                  # 1/s: so schnell übernimmt die Schicht
const LAYER_OUT := 3.0

const LOOSE := ["head", "under"]     # Ziele, für die er sich nicht beugt

var ped: Pedestrian
var fear := 1.0                        # 0 ruhig .. 1 außer sich: Zittern und Atem
var pace := 1.0                        # Tempo der ganzen Handlung, 0 = erstarrt
var weight := 0.0
var on := false                        # führt gerade
var done := false                      # alles erledigt
var crouch := 0.0
var crouch_want := 0.0
var misses := {}                       # letzte Abweichung der Hand vom Ziel in m je Seite (Prüfung)
var _t := 0.0
var _beats: Array = []                 # [Dauer, Callable]
var _left := 0.0
var _hand := {"R": {}, "L": {}}
var _ids := {}
var _curls := {}
var _off := {}                         # "tips"/"palm" + Griff + Seite -> Punkt im Raum der Hand
var _shown := {}                       # Seite -> gezeigte Lage der Hand im Skelettraum
var _lean := 0.0
var _twist := 0.0
var _fresh := true
var jerk := 0.0                        # Schreck: Rumpf zuckt zurück, Schultern hoch (klingt von selbst ab)
var nod_want := 0.0                    # Blick nach unten (rad)
var _nod := 0.0
var _turn_dt := 0.0
var _turn_frame := -1


static func hire(act: HoldupAct, p: Pedestrian) -> void:
	act.ped = p
	act.name = "Ueberfallen"
	p.holdup = act
	p.skeleton.add_child(act)
	if p.foot_lock != null:
		p.skeleton.move_child(act, p.foot_lock.get_index())
	act._curls = ClerkWork.finger_table(p.skeleton)
	act.on = true


# --- Ablauf ----------------------------------------------------------------------------------------------------------------------

## Nächster Handgriff: `what` läuft einmal am Anfang, danach `time` Sekunden (bei Tempo 1) bis zum nächsten.
func beat(time: float, what := Callable()) -> void:
	_beats.append([time, what])


func _run_beats(dt: float) -> void:
	_left -= dt
	while _left <= 0.0 and not _beats.is_empty():
		var b: Array = _beats.pop_front()
		_left = maxf(_left, -0.1) + float(b[0])
		if (b[1] as Callable).is_valid():
			(b[1] as Callable).call()


## Jeder Physikschritt, solange die Figur bedroht ist (aus `Pedestrian._do_threat`).
func drive(_delta: float) -> void:
	pass


## Einmal je Bild aus der Figur: Gewichte. `live` = sie steht auf den Beinen und lebt.
func step(delta: float, live: bool) -> void:
	if on and (not live or ped.state != Pedestrian.State.THREAT):
		cancel()
	if not live:
		weight = 0.0
	weight = move_toward(weight, 1.0 if on else 0.0, delta * (LAYER_IN if on else LAYER_OUT))
	crouch = move_toward(crouch, crouch_want if on else 0.0, delta * 2.6)
	active = weight > 0.002 or crouch > 0.002
	if not on and not active:
		if ped.holdup == self:
			ped.holdup = null
		queue_free()


## Sofort aufhören; Unterklassen lassen fallen, was sie in der Hand haben.
func cancel() -> void:
	on = false
	if ped != null and ped.foot_lock != null:
		ped.foot_lock.hurry = 1.0
	_beats.clear()


# --- Stehen und gehen ------------------------------------------------------------------------------------------------------------

func _stand(delta: float, yaw: float) -> void:
	ped.steps.halt(6.0, delta, 0.5)
	ped._apply_gravity(delta)
	ped._slide()
	ped.speed_now = Vector2(ped.velocity.x, ped.velocity.z).length()
	ped._set_move_anim(ped.speed_now)
	if ped.steps.kind == "turn":
		ped.steps.cancel()                     # keine ruhige Drehung aus der Aufnahme, hastige kleine Schritte (`PedFeet`)
	if ped.foot_lock != null:
		ped.foot_lock.hurry = HURRY if absf(wrapf(yaw - ped.look_yaw, -PI, PI)) > 0.2 else 1.0
	_turn(yaw, delta, 3.0)


## Drehen einmal je gezeichnetem Bild: Holt die Engine mehrere Physikschritte nach, steht die Haltung schon fest, und die Füße würden mitgedreht.
func _turn(yaw: float, delta: float, rate: float) -> void:
	_turn_dt += delta
	var f := Engine.get_process_frames()
	if f == _turn_frame:
		return
	_turn_frame = f
	ped._turn_to(yaw, _turn_dt, rate)
	_turn_dt = 0.0


## Kleine Schritte zu `to`, ohne die Blickrichtung `yaw` aufzugeben (die Füße setzt `PedFeet` nach). true = genau dort.
func _shuffle(to: Vector3, yaw: float, delta: float, speed: float) -> bool:
	var d := Vector2(to.x - ped.global_position.x, to.z - ped.global_position.z)
	var far := d.length()
	if ped.foot_lock != null:
		ped.foot_lock.hurry = HURRY if far > 0.03 else 1.0
	var v := d / maxf(far, 0.001) * minf(speed, maxf(far * 4.0, 0.1)) if far > 0.012 else Vector2.ZERO
	if ped.steps.kind != "" and ped.steps.kind != "turn":
		ped.steps.cancel()
	ped.velocity.x = move_toward(ped.velocity.x, v.x, 5.0 * delta)
	ped.velocity.z = move_toward(ped.velocity.z, v.y, 5.0 * delta)
	ped._apply_gravity(delta)
	ped._slide()
	ped.speed_now = 0.0
	ped._set_move_anim(0.0)
	_turn(yaw, delta, 5.0)
	return far <= 0.012


## Gehen zum nächsten Punkt, in die Richtung des Weges schauend.
func _walk(next: Vector3, delta: float, speed: float) -> void:
	var to := next - ped.global_position
	to.y = 0.0
	ped._steer(to.normalized() * speed, 6.0, delta, true)
	ped._apply_gravity(delta)
	ped._slide()
	ped.speed_now = Vector2(ped.velocity.x, ped.velocity.z).length()
	if ped.speed_now > 0.2 and not ped.steps.on:
		ped._turn_to(atan2(ped.velocity.x, ped.velocity.z), delta)
	ped._set_move_anim(ped.speed_now)


## Anhalten wie im Gehen, `room` m Platz. true = steht.
func _brake(delta: float, room: float) -> bool:
	ped.steps.halt(4.5, delta, room)
	ped._apply_gravity(delta)
	ped._slide()
	ped.speed_now = Vector2(ped.velocity.x, ped.velocity.z).length()
	ped._set_move_anim(ped.speed_now)
	return ped.speed_now < 0.12 and ped.steps.kind != "stop"


# --- Hände -----------------------------------------------------------------------------------------------------------------------

## Hand `s` in `time` Sekunden zu einem Ziel bringen. goal: at, y (Finger), palm (Handfläche), ref ("tips", "palm" oder "" = Handgelenk),
## space ("world" oder "body": Skelett, "head": Skelett ab dem Kopf), grip, shake (0..1). `arc` = Bogen nach oben unterwegs (m).
func reach(s: String, goal: Dictionary, time: float, arc := 0.0) -> void:
	var h: Dictionary = _hand[s]
	h["from"] = h.get("now", null)
	h["goal"] = goal
	h["t"] = 0.0
	h["time"] = maxf(time, 0.01)
	h["arc"] = arc
	h["grip"] = String(goal.get("grip", h.get("grip", "flat")))


## Nur die Finger ändern (zugreifen, loslassen).
func fingers(s: String, grip: String) -> void:
	(_hand[s] as Dictionary)["grip"] = grip


## Die Hand gehört wieder der Angst: schützend vor Brust und Gesicht.
func cower(s: String, time: float) -> void:
	reach(s, {"space": "under", "at": Vector3.ZERO, "y": Vector3.UP, "palm": Vector3.BACK, "grip": "flat"}, time)


func panic() -> PanicPose:
	return ped.hands_layer.panic


static func _sg(s: String) -> float:
	return -1.0 if s == "R" else 1.0


static func _frame(y: Vector3, palm: Vector3, s: String) -> Basis:
	var yy := y.normalized()
	var x := (palm - yy * palm.dot(yy)).normalized() * _sg(s)
	return Basis(x, yy, x.cross(yy)).orthonormalized()


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


## Punkt zwischen Daumen und Zeigefinger ("tips"), Spitze des Zeigefingers ("tip") oder in der Handfläche ("palm") im Raum der Hand, aus den Knochen gerechnet.
func _offset(sk: Skeleton3D, ref: String, grip: String, s: String) -> Vector3:
	if ref == "":
		return Vector3.ZERO
	if ref == "palm":
		return Vector3(_sg(s) * 0.022, 0.075, 0.0)
	var key := grip + s
	if not _off.has(ref + key):
		var ends: Array[Vector3] = []
		for f: String in ["f_index", "thumb"]:
			var chain: Array[int] = [_bone(sk, "DEF-%s.03.%s" % [f, s])]
			while chain[0] != _bone(sk, "DEF-hand." + s):
				chain.push_front(sk.get_bone_parent(chain[0]))
			var xf := Transform3D.IDENTITY
			for b in chain.slice(1):
				var rest := sk.get_bone_rest(b)
				xf *= Transform3D(Basis((_curls[key] as Dictionary)[b] as Quaternion) if (_curls[key] as Dictionary).has(b) else rest.basis, rest.origin)
			ends.append(xf * Vector3(0, 0.022, 0))
		_off["tips" + key] = (ends[0] + ends[1]) * 0.5
		_off["tip" + key] = ends[0]
	return _off[ref + key]


## Wo die Hand hin soll: Handgelenk als Lage im Skelettraum.
func _goal_xf(sk: Skeleton3D, s: String, goal: Dictionary) -> Transform3D:
	var at: Vector3 = goal["at"]
	var y: Vector3 = goal["y"]
	var palm: Vector3 = goal["palm"]
	match String(goal.get("space", "body")):
		"world":
			var inv := sk.global_transform.affine_inverse()
			at = inv * at
			y = inv.basis * y
			palm = inv.basis * palm
		"under":
			return sk.get_bone_global_pose(_bone(sk, "DEF-hand." + s)).orthonormalized()
		"head":
			at += sk.get_bone_global_pose(_bone(sk, "DEF-head")).origin
	var b := _frame(y, palm, s)
	return Transform3D(b, at - b * _offset(sk, String(goal.get("ref", "")), String(goal.get("grip", "flat")), s))


## Weltlage der Hand, wie sie gerade zu sehen ist.
func hand_world(s: String) -> Transform3D:
	var sk := ped.skeleton
	# Außerhalb der Rechnung liefert das Skelett die Pose ohne Aufsätze, deshalb die zuletzt gezeigte Lage
	var local: Transform3D = _shown.get(s, Transform3D.IDENTITY) if _shown.has(s) else sk.get_bone_global_pose(_bone(sk, "DEF-hand." + s))
	return (sk.global_transform * local).orthonormalized()


## Griffpunkt der Hand in der Welt (Prüfung, Übergabe).
func tips_world(s: String) -> Vector3:
	var h: Dictionary = _hand[s]
	return hand_world(s) * (_offset(ped.skeleton, "tips", String(h.get("grip", "flat")), s) * ped.skeleton.global_transform.basis.get_scale().x)


func arrived(s: String) -> bool:
	var h: Dictionary = _hand[s]
	return float(h.get("t", 1.0)) >= float(h.get("time", 0.0))


# --- Rechnen ---------------------------------------------------------------------------------------------------------------------

func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or ped == null or ped.detail > 0:
		return
	_t += delta
	if crouch > 0.002:
		ped.hands_layer._crouch(sk, PoseLib.smooth01(crouch))
	if weight <= 0.002:
		return
	var goals := {}
	for s: String in SIDES:
		if (_hand[s] as Dictionary).has("goal"):
			goals[s] = _goal_xf(sk, s, _hand[s]["goal"])
	_bend(sk, goals, delta)
	for s: String in SIDES:
		var h: Dictionary = _hand[s]
		if not h.has("goal"):
			continue
		if String((h["goal"] as Dictionary).get("space", "")) in LOOSE:
			goals[s] = _goal_xf(sk, s, h["goal"])         # der Kopf ist mit dem Rumpf gewandert
		_arm(sk, s, h, goals[s], delta)
	_fresh = false
	_props(sk)


## Rumpf: so weit vor und zur Seite, dass die Arme ihre Ziele erreichen; dazu schneller Atem und Zittern in den Schultern.
func _bend(sk: Skeleton3D, goals: Dictionary, delta: float) -> void:
	var low := _bone(sk, SPINE[0][0])
	var pivot := sk.get_bone_global_pose(low).origin
	# Wer von sich aus gebeugt steht (Alte, Müde), richtet sich vor der Waffe auf
	var line := sk.get_bone_global_pose(_bone(sk, "DEF-neck")).origin - pivot
	var stoop := atan2(line.z, line.y) - STOOP_MAX - maxf(panic().lean, 0.0)
	if stoop > 0.0:
		var g0 := sk.get_bone_global_pose(low)
		g0.basis = Basis(Vector3.RIGHT, -stoop * weight) * g0.basis
		sk.set_bone_global_pose(low, g0)
	var need := 0.0
	var turn := 0.0
	var both := 0.0
	var arms: Array = []                             # [Schulter, Ziel, Armlänge]
	for s: String in goals:
		if String((_hand[s]["goal"] as Dictionary).get("space", "")) in LOOSE:
			continue
		var sh := sk.get_bone_global_pose(_bone(sk, "DEF-upper_arm." + s)).origin
		var el := sk.get_bone_global_pose(_bone(sk, "DEF-forearm." + s)).origin
		var wr := sk.get_bone_global_pose(_bone(sk, "DEF-hand." + s)).origin
		var most := sh.distance_to(el) + el.distance_to(wr) - 0.02
		var at: Vector3 = (goals[s] as Transform3D).origin
		var flat := atan2(at.x - pivot.x, maxf(at.z - pivot.z, 0.15))
		both += flat
		arms.append([sh, at, most])
		turn = clampf((flat - _sg(s) * 0.25) * 0.5 - _sg(s) * 0.35 * smoothstep(most * 0.9, most * 1.35, sh.distance_to(at)), -0.55, 0.55)      # weit weg: Schulter vor
	if arms.size() == 2:                             # beide Hände am selben Ding: gerade davor
		turn = clampf(both * 0.35, -0.55, 0.55)
	for e: Array in arms:
		var a := 0.0
		while a < LEAN_MAX and (pivot + Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, a * 0.85) * ((e[0] as Vector3) - pivot)).distance_to(e[1]) > float(e[2]):
			a += 0.04
		need = maxf(need, a)
	if _fresh:
		_lean = 0.0
	_lean = move_toward(_lean, need, LEAN_RATE * delta * maxf(pace, 0.3))
	jerk = move_toward(jerk, 0.0, delta * 2.4)
	_nod = lerpf(_nod, nod_want, 1.0 - exp(-delta * 7.0))
	_twist = lerpf(_twist, turn, 1.0 - exp(-delta * 9.0))
	var breath := sin(_t * TAU * lerpf(0.45, 1.15, fear)) * lerpf(0.004, 0.016, fear)
	var shiver := (sin(_t * 61.0) + sin(_t * 47.0 + 1.3)) * 0.0035 * fear
	for pair: Array in SPINE:
		var i := _bone(sk, pair[0])
		var g := sk.get_bone_global_pose(i)
		var share: float = float(pair[1]) * weight
		g.basis = Basis(Vector3.UP, (_twist + shiver) * share) * Basis(Vector3.RIGHT, (_lean - breath - 0.30 * PoseLib.smooth01(jerk)) * share) * g.basis
		sk.set_bone_global_pose(i, g)
	if _lean + _nod > 0.02:                         # das Gesicht bleibt oben, außer er schaut auf seine Hände
		var n := _bone(sk, "DEF-neck")
		var g := sk.get_bone_global_pose(n)
		g.basis = Basis(Vector3.RIGHT, (_nod - _lean * 0.45) * weight) * g.basis
		sk.set_bone_global_pose(n, g)


func _arm(sk: Skeleton3D, s: String, h: Dictionary, goal: Transform3D, delta: float) -> void:
	var hand := _bone(sk, "DEF-hand." + s)
	if h.get("from") == null:
		h["from"] = sk.get_bone_global_pose(hand).orthonormalized()
	h["t"] = minf(float(h["t"]) + delta * pace, float(h["time"]))
	var u := float(h["t"]) / float(h["time"])
	var k := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)            # weich los, weich an, genau am Ziel
	var from: Transform3D = h["from"]
	var at := from.origin.lerp(goal.origin, k) + Vector3.UP * float(h["arc"]) * 4.0 * k * (1.0 - k)
	var q := from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), k)
	h["now"] = Transform3D(Basis(q), at)
	var amp := 0.0075 * fear * lerpf(1.0, float((h["goal"] as Dictionary).get("shake", 1.0)), k)
	var ph := _t * 52.0 + (0.0 if s == "R" else 2.1)
	at += Vector3(sin(ph) + 0.5 * sin(ph * 0.61), sin(ph * 0.83 + 1.0) * 0.8, sin(ph * 1.13)) * amp
	q = Quaternion(Vector3(0.3, 0.2, 1.0).normalized(), sin(ph * 0.9 + 0.7) * amp * 7.0) * q
	var pole := Vector3(_sg(s) * 0.85, -0.9, -0.35)
	if String((h["goal"] as Dictionary).get("space", "")) == "under":
		if u >= 1.0 and weight >= 1.0:                             # ganz bei der Angst: nichts zu rechnen
			misses[s] = 0.0
			_shown[s] = sk.get_bone_global_pose(hand)
			_curl(sk, s, h, delta)
			return
		var sh := sk.get_bone_global_pose(_bone(sk, "DEF-upper_arm." + s)).origin
		pole = pole.lerp((sk.get_bone_global_pose(_bone(sk, "DEF-forearm." + s)).origin - sh).normalized(), k)
	var end := LimbIK.reach(sk, _bone(sk, "DEF-upper_arm." + s), _bone(sk, "DEF-forearm." + s), hand, at, pole, weight)
	misses[s] = end.distance_to(at)
	var g := sk.get_bone_global_pose(hand)
	var sc := g.basis.get_scale()
	g.basis = Basis(g.basis.orthonormalized().get_rotation_quaternion().slerp(q, weight)).scaled_local(sc)
	sk.set_bone_global_pose(hand, g)
	_shown[s] = g
	_curl(sk, s, h, delta)


func _curl(sk: Skeleton3D, s: String, h: Dictionary, delta: float) -> void:
	var want: Dictionary = _curls[String(h["grip"]) + s]
	if not h.has("q"):
		h["q"] = want.duplicate()
	var f := 1.0 - exp(-delta * 22.0 * maxf(pace, 0.2))
	var cur: Dictionary = h["q"]
	for b: int in want:
		cur[b] = (cur[b] as Quaternion).slerp(want[b], f)
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(cur[b], weight))


## Dinge in den Händen nachführen (nach dem Rechnen, in der Welt).
func _props(_sk: Skeleton3D) -> void:
	pass


# --- Dinge -----------------------------------------------------------------------------------------------------------------------

## Ein Netz aus der Sammlung der Gegenstände als eigener Knoten unter `parent`, sichtbar auch für Lampen der Läden.
static func thing(key: String, size: Vector3, col: Color, parent: Node) -> ItemView:
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	var v := ItemView.create(key, box, mat)
	v.name = "Ding"
	parent.add_child(v)
	light_up(v)
	return v


static func light_up(v: VisualInstance3D) -> void:
	v.layers |= RoomKit.LAYER
	for c in v.get_children():
		if c is VisualInstance3D:
			(c as VisualInstance3D).layers |= RoomKit.LAYER


## Fallen lassen: aus dem Ding wird ein loser Körper, der nach `keep` Sekunden verschwindet.
static func let_fall(v: Node3D, size: Vector3, push: Vector3, keep := 25.0) -> RigidBody3D:
	var parent := v.get_parent()
	if parent == null or not v.is_inside_tree():
		return null
	var at := v.global_transform.orthonormalized()
	var b := RigidBody3D.new()
	b.name = "Gefallen"
	b.collision_layer = 0
	b.collision_mask = 1
	b.mass = 0.15
	b.angular_damp = 2.5
	b.linear_damp = 0.3
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	parent.add_child(b)
	b.global_transform = at
	v.reparent(b)
	b.linear_velocity = push
	b.angular_velocity = Vector3(push.z, 1.3, -push.x) * 2.0
	var id := b.get_instance_id()
	b.get_tree().create_timer(keep).timeout.connect(func() -> void:
		var q := instance_from_id(id) as Node
		if q != null:
			q.queue_free())
	return b

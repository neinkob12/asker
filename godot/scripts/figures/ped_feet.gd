class_name PedFeet
extends SkeletonModifier3D
## Füße am Boden (Auftrag 59, „Körper“), nur nah an der Kamera und als letzte Schicht am Skelett: Trägt ein Fuß, bleibt sein Ballen in der
## Welt stehen, bis die Animation ihn hebt. Zieht die Haltung zu weit weg (die Figur dreht sich im Stand), setzt er mit einem kleinen
## Schritt nach. Dazu die Neigung in der Kurve (`PedSteps.lean`) und das Zusammensacken beim Schreck: beides dreht oder senkt die
## Hüfte, die Füße bleiben, wo sie sind.


const SIDES := ["L", "R"]

var ped: Pedestrian
var weight := 0.0
var flinch := 0.0                        # 0 .. 1, gesetzt von `PersonLife`
var hurry := 1.0                         # > 1: setzt schneller und in größeren Schritten nach (hastige Seitschritte beim Überfall)
var measure := false                     # eine andere Haltung führt die Beine (`RescuePose`): selbst messen, welcher Fuß trägt, statt die Schrittaufnahme zu fragen
var time := 0.0                          # läuft in `Pedestrian._physics_process` mit
var locks := 0                           # Zähler für Prüfskripte
var resteps := 0
var _last_time := 0.0
var _hips := -1
var _head := -1
var _spine: Array[int] = []
var _still := 0.0                        # s, so lange steht er schon ruhig
var _still_yaw := INF
var _eased := false
## Je Fuß: held (Ballen steht), at (Welt, Ballen), yaw (Welt), off (Versatz in der Welt), turn (Versatz der Drehung), step (0..1 oder -1)
var _foot := {"L": {}, "R": {}}


func _ready() -> void:
	_forget()


func _forget() -> void:
	for s in SIDES:
		(_foot[s] as Dictionary).merge({"held": false, "done": false, "at": Vector3.ZERO, "yaw": 0.0, "off": Vector3.ZERO, "turn": 0.0, "step": -1.0, "from": Vector3.ZERO, "from_turn": 0.0, "vel": Vector3.ZERO,
				"last": Vector3.INF}, true)


## Knochennummern und Ruhehöhen einmal nachschlagen (die Suche nach dem Namen kostet bei vierzig Leuten spürbar Zeit)
func _look_up(sk: Skeleton3D) -> void:
	_hips = sk.find_bone("DEF-hips")
	_head = sk.find_bone("DEF-head")
	for n in ["DEF-spine.001", "DEF-spine.002", "DEF-spine.003"]:
		_spine.append(sk.find_bone(n))
	for s in SIDES:
		var f: Dictionary = _foot[s]
		for part in ["thigh", "shin", "foot", "toe"]:
			f[part] = sk.find_bone("DEF-%s.%s" % [part, s])
		f["foot_y"] = sk.get_bone_global_rest(f["foot"]).origin.y
		f["toe_y"] = sk.get_bone_global_rest(f["toe"]).origin.y
		f["front"] = sk.get_bone_global_rest(f["thigh"]).basis.orthonormalized().inverse() * Vector3(0, 0, 1)


## Steht er einfach nur da, mit beiden Füßen an ihrem Platz? Dann ist nichts zu rechnen.
func _at_ease(lean: Vector2, drop: float) -> bool:
	if ped.gait_cur > 0.02 or ped.steps == null or ped.steps.kind != "" or ped.steps.weight > 0.0 or drop > 0.002 or lean.length_squared() > 0.00004:
		_still = 0.0
		return false
	if absf(ped.look_yaw - _still_yaw) > 0.002:
		_still_yaw = ped.look_yaw
		_still = 0.0
		return false
	if _still < 0.4:
		_still += 0.017
		return false
	for s in SIDES:
		if float(_foot[s]["step"]) >= 0.0 or (_foot[s]["off"] as Vector3).length_squared() > 0.0001 or absf(float(_foot[s]["turn"])) > 0.03:
			return false
	return true


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or ped == null:
		return
	if _hips < 0:
		_look_up(sk)
	var dt := clampf(time - _last_time, 0.0, 0.1)
	_last_time = time
	var on := ped.on_feet() and ped.state != Pedestrian.State.SIT and ped.detail == 0 and ped.lean_amt <= 0.01
	weight = clampf((FiguresBalance.FEET_RANGE - ped.cam_dist) / FiguresBalance.FEET_FADE, 0.0, 1.0) if on else 0.0
	var lean: Vector2 = ped.steps.lean if on and ped.steps != null else Vector2.ZERO
	if on and ped.steps != null and ped.steps.weight > 0.0 and ped.steps.clip.begins_with("Start_Jog180"):
		lean = _upright(sk, lean)
	var drop := FiguresBalance.FLINCH_DROP * flinch if on else 0.0
	if weight <= 0.0:
		if bool(_foot["L"]["held"]) or bool(_foot["R"]["held"]):
			_forget()
		if lean.length() > 0.01:
			_tilt(sk, lean, 0.0)
		return
	if _at_ease(lean, drop):
		_eased = true
		return
	if _eased:                                # war ausgesetzt: Die Füße stehen jetzt dort, wo die Haltung sie hinstellt
		_eased = false
		for s in SIDES:
			_foot[s]["held"] = false
			_foot[s]["off"] = Vector3.ZERO
			_foot[s]["vel"] = Vector3.ZERO
			_foot[s]["turn"] = 0.0
	var bent := lean.length() > 0.006 or drop > 0.002
	var xf := sk.global_transform
	var inv := xf.affine_inverse()
	var body := Vector2(ped.velocity.x, ped.velocity.z).length()
	var goals := {}
	for s in SIDES:
		goals[s] = _plan(sk, xf, s, dt, body)
	if bent:
		_tilt(sk, lean, drop)
	for s in SIDES:
		var f: Dictionary = _foot[s]
		var g: Dictionary = goals[s]
		var off: Vector3 = (f["off"] as Vector3) * weight
		var turn: float = float(f["turn"]) * weight
		if not bent and off.length_squared() < 0.000009 and absf(turn) < 0.01:
			continue
		var foot: Transform3D = g["foot"]
		var ball: Vector3 = g["ball"]
		var rot := Basis(Vector3.UP, turn)
		var at := ball + rot * (foot.origin - ball) + inv.basis * off
		var i_foot: int = f["foot"]
		var i_leg: int = f["thigh"]
		var i_shin: int = f["shin"]
		# Das Knie zeigt weiter dorthin, wohin der Oberschenkel schaut. Aus der Lage des Knies gerechnet springt es bei fast gestrecktem Bein.
		var leg := sk.get_bone_global_pose(i_leg)
		var pole := Basis(Vector3.UP, turn * 0.5) * (leg.basis.orthonormalized() * (f["front"] as Vector3))
		# nicht ganz durchstrecken: Kurz vor der vollen Länge schnellt das Knie sonst nach vorn
		var hip := leg.origin
		var knee := sk.get_bone_global_pose(i_shin).origin
		var most := maxf((hip.distance_to(knee) + knee.distance_to(foot.origin)) * FiguresBalance.LEG_REACH, hip.distance_to(foot.origin))
		at = hip + (at - hip).limit_length(most)
		var p := LimbIK.reach(sk, i_leg, i_shin, i_foot, at, pole, 1.0)
		sk.set_bone_global_pose(i_foot, Transform3D(rot * foot.basis, p))


## Die Aufnahme der Kehrtwende stammt aus vollem Lauf, der Körper liegt darin fast flach. Wer aus dem Stand flieht, richtet sich mehr auf.
func _upright(sk: Skeleton3D, lean: Vector2) -> Vector2:
	var head := sk.get_bone_global_pose(_head).origin
	var low := (sk.get_bone_global_pose(_foot["L"]["toe"]).origin + sk.get_bone_global_pose(_foot["R"]["toe"]).origin) * 0.5
	var line := Vector2(head.x - low.x, head.z - low.z)
	var angle := atan2(line.length(), head.y - low.y)
	var over := maxf(angle - FiguresBalance.LEAN_MOST, 0.0)
	var w := PoseLib.smooth01(ped.steps.weight)
	return lean * (1.0 - w) - line.normalized() * over * w             # die Aufnahme legt sich schon selbst in die Kurve


## Hüfte um den Punkt zwischen den Füßen neigen und absenken.
func _tilt(sk: Skeleton3D, lean: Vector2, drop: float) -> void:
	var i := _hips
	var h := sk.get_bone_global_pose(i)
	var b := Basis(Vector3(0, 0, 1), -lean.x) * Basis(Vector3.RIGHT, lean.y)
	h = Transform3D(b * h.basis, b * h.origin - Vector3(0.0, drop, drop * 0.25))
	sk.set_bone_global_pose(i, h)
	if drop > 0.002:
		for j in 3:
			var k := _spine[j]
			var g := sk.get_bone_global_pose(k)
			g.basis = Basis(Vector3.RIGHT, FiguresBalance.FLINCH_CURL * flinch * (0.4 - 0.075 * j)) * g.basis
			sk.set_bone_global_pose(k, g)


## Einen Fuß weiterrechnen: Wo will die Animation ihn haben, wo steht er wirklich?
func _plan(sk: Skeleton3D, xf: Transform3D, s: String, dt: float, body: float) -> Dictionary:
	var f: Dictionary = _foot[s]
	var foot := sk.get_bone_global_pose(f["foot"])
	var toe := sk.get_bone_global_pose(f["toe"])
	var want := xf * toe.origin
	var ahead := xf.basis * (toe.origin - foot.origin)
	var yaw := atan2(ahead.x, ahead.z)
	var last: Vector3 = f["last"]
	f["last"] = want
	var moved := 9.0
	if last != Vector3.INF and dt > 0.0001:
		moved = Vector2(want.x - last.x, want.z - last.z).length() / dt
	if last == Vector3.INF or want.distance_to(last) > 0.6:            # versetzt worden
		f["held"] = false
		f["off"] = Vector3.ZERO
		f["vel"] = Vector3.ZERO
		f["turn"] = 0.0
		f["step"] = -1.0
	var low := toe.origin.y < float(f["toe_y"]) + FiguresBalance.FOOT_LOW and foot.origin.y < float(f["foot_y"]) + 0.14
	var stands := ped.steps.planted(s == "R") if ped.steps != null and not measure else -1
	if bool(f["done"]):                                               # hat losgelassen: erst der nächste Auftritt zählt wieder
		if stands == 1 or stands < 0 and low:
			stands = 0
		else:
			f["done"] = false
	if stands == 0 or (not low if stands < 0 else toe.origin.y > float(f["toe_y"]) + FiguresBalance.FOOT_HIGH):
		f["held"] = false
	elif not bool(f["held"]) and (stands == 1 or moved < maxf(0.45, body * 0.4)):
		f["held"] = true
		f["step"] = -1.0
		f["at"] = want + (f["off"] as Vector3) * Vector3(1, 0, 1)      # dort, wo er gerade zu sehen ist
		f["yaw"] = yaw + float(f["turn"])
		locks += 1
	var was: Vector3 = f["off"]
	if bool(f["held"]):
		var off := (f["at"] as Vector3) - want
		off.y = 0.0
		var turn := wrapf(float(f["yaw"]) - yaw, -PI, PI)
		if float(f["step"]) >= 0.0:                                    # setzt gerade nach
			f["step"] = float(f["step"]) + dt * hurry / FiguresBalance.FOOT_STEP_TIME
			var k := PoseLib.smooth01(minf(float(f["step"]), 1.0))
			f["off"] = (f["from"] as Vector3).lerp(Vector3.ZERO, k) + Vector3.UP * FiguresBalance.FOOT_STEP_LIFT * sin(PI * k)
			f["turn"] = lerpf(float(f["from_turn"]), 0.0, k)
			if float(f["step"]) >= 1.0:
				f["step"] = -1.0
				f["at"] = want
				f["yaw"] = yaw
				f["off"] = Vector3.ZERO
				f["turn"] = 0.0
		else:
			f["off"] = off
			f["turn"] = turn
			var other: Dictionary = _foot["R" if s == "L" else "L"]
			var far := off.length() / (FiguresBalance.FOOT_DRIFT * sqrt(hurry)) + absf(turn) / FiguresBalance.FOOT_TWIST
			if body > FiguresBalance.JOG_FROM:                                          # in Bewegung wird nicht nachgesetzt: er lässt los und läuft mit
				if far > 1.9:
					f["held"] = false
					f["done"] = true
			elif far > 1.0 and (float(other["step"]) < 0.0 and bool(other["held"]) or far > 1.8):
				f["step"] = 0.0
				f["from"] = off
				f["from_turn"] = turn
				resteps += 1
		if dt > 0.0001:
			f["vel"] = (((f["off"] as Vector3) - was) / dt).limit_length(3.0)
	else:
		# Der Fuß hebt ab: Er nimmt Fahrt auf, statt loszuspringen (gedämpfte Feder, Lage und Tempo bleiben stetig)
		var w := FiguresBalance.FOOT_RELEASE
		var x: Vector3 = f["off"]
		var c: Vector3 = (f["vel"] as Vector3) + x * w
		var fall := exp(-w * dt)
		f["off"] = (x + c * dt) * fall
		f["vel"] = ((f["vel"] as Vector3) - c * w * dt) * fall
		f["turn"] = float(f["turn"]) * exp(-dt * 11.0)
	return {"foot": foot, "ball": toe.origin}

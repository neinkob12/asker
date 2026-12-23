class_name ClimbHands
extends RefCounted
## Wo die Hände beim Klettern liegen: fest in der Welt, auf den gemessenen Punkten der Kante. Zwei Haltungen: „hängen“ (Finger von oben über die
## Kante, Handfläche an der Wand, Unterarm nach unten) und „drücken“ (Handfläche flach auf der Oberseite, Finger nach vorn). `Hands.pins`
## nimmt das Ergebnis und rechnet daraus Handgelenk und Arm, jedes Bild neu aus der Lage der Kamera.

const PRESS_PALM := Vector3(0.0, -0.026, -0.05)      # Ballen: dieser Punkt der Hand liegt auf der Fläche
const HANG_PALM := Vector3(0.0, -0.03, -0.098)       # Fingerwurzeln: dieser Punkt sitzt an der Kante
const TURN_IN := 0.32                                # so weit drehen sich die Finger beim Drücken nach innen (rad)
const HEEL := 0.2                                    # so weit kippt die Hand auf den Ballen (rad)
const OPEN: Array[float] = [0.05, 0.03, 0.05, 0.09, 0.0]


## Finger hängend: Grundgelenke fast gerade, die beiden vorderen Glieder biegen über die Kante auf die Oberseite
static func _hang_fingers() -> PackedFloat32Array:
	var a := HandGrip.from_curl(PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0]))
	for f in 4:
		a[f * 3] = 58.0
		a[f * 3 + 1] = 28.0
		a[f * 3 + 2] = 8.0
	return a


static func _press_fingers() -> PackedFloat32Array:
	var a := HandGrip.from_curl(PackedFloat32Array(OPEN), 0.55)
	for f in 4:
		a[f * 3] = -4.0
		a[f * 3 + 1] = 5.0
		a[f * 3 + 2] = 4.0
	return a


## Haltung der Hand `i` bei `press` 0..1. `grip` aus der Messung: {at, up}; `into` waagerecht zum Hindernis hin.
static func pose(i: int, grip: Dictionary, into: Vector3, press: float, inside := 0.055) -> Dictionary:
	var up: Vector3 = grip["up"]
	var at: Vector3 = grip["at"]
	var sx := -1.0 if i == 0 else 1.0
	var flat := (into - up * into.dot(up)).normalized()
	var fingers := flat.rotated(up, TURN_IN * sx)
	var axis := fingers.cross(up).normalized()
	var down := HandFight.hand_basis(fingers.rotated(axis, -HEEL * 0.0), up)
	# hängend: Finger nach oben, Handrücken zum Kletternden
	var hang := HandFight.hand_basis((up + flat * 0.12).normalized(), -flat)
	var q := hang.get_rotation_quaternion().slerp(down.get_rotation_quaternion(), press)
	var edge := at - flat * inside
	var point := edge.lerp(at, press)
	var ja := _hang_fingers()
	var jb := _press_fingers()
	var j := ja.duplicate()
	for k in j.size():
		j[k] = lerpf(ja[k], jb[k], press)
	return {"at": point, "basis": Basis(q), "palm": HANG_PALM.lerp(PRESS_PALM, press), "j": j}

class_name RollPoses
extends RefCounted
## Wälzen am Boden: Aufnahme aus `roll.res` (tools/build_roll.py), Bild für Bild als Knochenlage für `PoseBlend.seq`. Die Aufnahme liegt mit
## dem Kopf nach −Z des Modells und geht in `Animation.length` Sekunden einmal hin und her.

const LIB := preload("res://assets/characters/people/roll.res")


static func clip() -> Animation:
	return LIB.get_animation("Roll")


## Lage zur Zeit `t` nach dem Beginn; `t0` = Stelle der Aufnahme, an der die Person zu wälzen beginnt.
static func at(ped: Pedestrian, t: float) -> Array:
	return [[0.0, PoseLib.sample(ped.skeleton, clip(), fposmod(t, clip().length))]]


## Wer auf dem Rücken liegt, beginnt in der Mitte der Drehung, wer auf dem Bauch liegt, am Rand.
static func begin_at(face_up: bool) -> float:
	return clip().length * (0.25 if face_up else 0.0)


## Seitlicher Weg (m, Modellraum) zur Zeit `t`.
static func travel(t: float) -> Vector3:
	var list: PackedVector3Array = (LIB.get_meta("travel") as Dictionary)["Roll"]
	var f := fposmod(t, clip().length) / clip().length * list.size()
	var i := int(f) % list.size()
	var p := list[i].lerp(list[(i + 1) % list.size()], f - floorf(f))
	return Vector3(p.x, 0.0, p.y)

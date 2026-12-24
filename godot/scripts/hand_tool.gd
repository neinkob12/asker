class_name HandTool
extends RefCounted
## Hiebe aus Aufnahmen (Auftrag 67): Baseballschlag für den Schläger, Holzhacken für Latte und Eisen
## (`data/hiebe.bin`, gebaut von `tools/build_swings.py`). Schließt an `HandSwing` an: gleiche Zeiten, gleiche Ruhehaltung und derselbe Trefferpunkt;
## was dazwischen passiert, kommt aus der Aufnahme. Läuft nur, wenn `HandBox.enabled()`. Beschreibung: docs/haende.md, „Hiebe aus Aufnahmen“.

const FILE := "res://data/hiebe"
const FRAME := 15                        # Griff 3, Richtung zur Spitze 3, Richtung der Finger 3, Kopf 6
const REACH := Vector3(0.36, 0.34, 0.2)   # so weit wandert der Griff höchstens vom Trefferpunkt weg (rechts, hoch, vor und zurück; m)
const PULL := 0.09                       # so lange (s) vor dem Treffer dreht die Waffe auf ihren Trefferpunkt ein
const THROUGH := ["plank", "crowbar"]      # hier kommt auch der Nachschwung aus der Aufnahme (beim Baseballschlag wandert er hinter den Kopf)
const HOME := 0.45                       # ab diesem Anteil des Nachschwungs geht es in die Ruhe zurück

static var _head := {}
static var _data := PackedFloat32Array()
static var _kinds := {}
static var pick := 0                     # welche Aufnahme der laufende Hieb nimmt


static func _load() -> void:
	if not _head.is_empty():
		return
	_head = JSON.parse_string(FileAccess.get_file_as_string(FILE + ".json"))
	_data = FileAccess.get_file_as_bytes(FILE + ".bin").to_float32_array()
	for i in (_head["clips"] as Array).size():
		var k := String(_head["clips"][i]["kind"])
		if not _kinds.has(k):
			_kinds[k] = []
		(_kinds[k] as Array).append(i)


static func has(kind: String) -> bool:
	if not HandBox.enabled():
		return false
	_load()
	return _kinds.has(kind)


## Aufnahme `t` Sekunden nach Beginn: [Griff, Drehung]
static func _sample(kind: String, t: float) -> Array:
	var list: Array = _kinds[kind]
	var info: Dictionary = _head["clips"][list[pick % list.size()]]
	var f := clampf(t * float(_head["fps"]), 0.0, float(info["n"]) - 1.001)
	var i := int(f)
	var a := int(info["off"]) + i * FRAME
	var v: Array = []
	for j in 3:
		var o := a + j * 3
		var x := Vector3(_data[o], _data[o + 1], _data[o + 2]).lerp(Vector3(_data[o + FRAME], _data[o + FRAME + 1], _data[o + FRAME + 2]), f - i)
		v.append(x)
	return [v[0], Hands._melee_basis(v[1], v[2]).get_rotation_quaternion()]


static func _soft(v: Vector3) -> Vector3:
	return Vector3(REACH.x * tanh(v.x / REACH.x), REACH.y * tanh(v.y / REACH.y), REACH.z * tanh(v.z / REACH.z))


## Lage der Waffe (Raum der Hände) wie `HandSwing.frame`. `old(t)` gibt die gesetzte Bahn: Von ihr kommen Trefferpunkt und Rückprall.
static func frame(kind: String, t: float, landed: bool, hit: float, dur: float, wind: float, old: Callable) -> Transform3D:
	var home: Transform3D = old.call(0.0)
	var strike: Transform3D = old.call(hit)
	var at := _sample(kind, hit)
	var qs := strike.basis.get_rotation_quaternion()
	var u := t if kind in THROUGH and not landed else minf(t, hit)
	var s := _sample(kind, u)
	# Blick der Aufnahme und Blick des Spielers sind nicht ganz gleich: Die Waffe dreht um die Hochachse mit, der Rest kommt erst im Treffer dazu
	var d0: Vector3 = (at[1] as Quaternion) * Vector3.UP
	var d1: Vector3 = qs * Vector3.UP
	var yaw := Quaternion(Vector3.UP, clampf(wrapf(atan2(-d1.x, -d1.z) - atan2(-d0.x, -d0.z), -PI, PI), -0.6, 0.6))
	var rest_turn := HandSwing._turn(yaw * (at[1] as Quaternion), qs)
	var w := smoothstep(hit - PULL, hit, u) * (1.0 - smoothstep(hit, hit + PULL * 1.6, u))
	var q := HandBox._exp(rest_turn * w) * yaw * (s[1] as Quaternion)
	var p := strike.origin + Hands.from_cam(_soft(yaw * ((s[0] as Vector3) - (at[0] as Vector3)))) - Hands.from_cam(Vector3.ZERO)
	var out := Transform3D(Basis(q), p)
	var given := landed or not kind in THROUGH
	if given and t > hit:                                # der Körper hält die Waffe auf, sie federt auf der gesetzten Bahn zurück
		out = _mix(out, old.call(t), smoothstep(0.0, 0.05, t - hit))
	var r := 1.0 - smoothstep(0.0, wind, t)
	if not given:
		r = maxf(r, smoothstep(HOME, 1.0, (t - hit) / (dur - hit)))
	return _mix(out, home, r) if r > 0.0 else out


static func _mix(a: Transform3D, b: Transform3D, u: float) -> Transform3D:
	return Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), u)), a.origin.lerp(b.origin, u))

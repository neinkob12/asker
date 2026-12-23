class_name PanicPose
extends RefCounted
## Angst vor der Waffe (docs/ueberfaelle.md, „Wer die Waffe sieht“): aufgenommene Bewegungen von Menschen, die Angst spielen
## (`data/angst.json`, gebaut mit `tools/build_panic.py`, Emotional body motion data, CC BY 4.0). Zusammenzucken, Hände schützend vor das
## Gesicht, Schultern hoch, wegducken, nachzittern. `HandsUp` legt das über jeden Bedrohten; wer dabei etwas tun muss (`HoldupAct`), dreht
## mit `amount` den Körper ruhiger und führt die Hände selbst.
## Je Bild 22 Werte (Reihenfolge in `build_panic.py`), Raum des Skeletts: Y oben, Blick +Z, links +X.

const PATH := "res://data/angst.json"
const FPS := 30.0
const N := 22
const LIFT := 0.10                     # Hände etwas höher als in der Aufnahme (Anteil der Armlänge): leer und gut zu sehen
const EASE := 0.16                     # s: so lange geht der Übergang nach einem neuen Schreck

static var _clips := {}

var amount := 1.0                      # wie stark der Körper mitgeht
var amount_want := 1.0
var avert := 0.0                       # Kopf wegdrehen (rad), läuft weich zu `avert_want`
var avert_want := 0.0
var fear := 1.0
var lean := 0.0                        # so weit beugt ihn die Angst gerade (rad)
var _clip := {}
var _mirror := false
var _low := 0.12                       # tiefer als so weit über der Schulter (Anteil der Armlänge) sinken die Hände kaum
var _t := 0.0
var _life := 0.0
var _from := PackedFloat32Array()
var _ease := 1.0
var _now := PackedFloat32Array()
var _ids := {}


static func clips(mode: String) -> Array:
	if _clips.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		var d: Dictionary = JSON.parse_string(f.get_as_text()) if f != null else {}
		for m: String in d.get("clips", {}):
			_clips[m] = []
			for k: String in d["clips"][m]:
				var c: Dictionary = d["clips"][m][k]
				var v := PackedFloat32Array(c["v"] as Array)
				(_clips[m] as Array).append({"name": k, "loop": int(c["loop"]), "rows": int(c["rows"]), "v": v})
	return _clips.get(mode, [])


## Neuer Schreck in der Art dieser Person (`seed_value`); aus einer laufenden Haltung geht es weich hinüber.
func start(mode: String, seed_value: int, fresh: bool) -> void:
	var all := clips(mode)
	if all.is_empty():
		return
	var h := absi(hash("%d|angst" % seed_value))
	_clip = all[h % all.size()]
	_low = 0.12 if mode == "up" else -0.3
	_mirror = (h >> 6) % 2 == 1
	_life = float(h % 97) * 0.13
	_t = 0.0
	amount = 1.0
	amount_want = 1.0
	_from = PackedFloat32Array() if fresh else _now.duplicate()
	_ease = 0.0


func flinch() -> void:
	if not _clip.is_empty():
		_from = _now.duplicate()
		_ease = 0.0
		_t = 0.0


func _sample(delta: float) -> void:
	_t += delta
	_life += delta
	_ease = minf(_ease + delta / EASE, 1.0)
	amount = move_toward(amount, amount_want, delta * 3.5)
	avert = move_toward(avert, avert_want, delta * 4.5)
	var rows: int = _clip["rows"]
	var loop: int = _clip["loop"]
	var x := _t * FPS
	if x >= rows - 1:
		x = loop + fmod(x - loop, float(rows - 1 - loop))
	var i := int(x)
	var u := x - i
	var j := i + 1 if i + 1 < rows else loop
	var v: PackedFloat32Array = _clip["v"]
	_now.resize(N)
	var soft := PoseLib.smooth01(_ease)
	for k in N:
		var q := lerpf(v[i * N + k], v[j * N + k], u) * 0.001
		_now[k] = lerpf(_from[k], q, soft) if _from.size() == N else q


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


## Die Haltung auf das Skelett legen, `w` = Gewicht. `legs` beugt die Knie (`HandsUp._crouch`).
func apply(sk: Skeleton3D, w: float, delta: float, legs: Callable) -> void:
	if _clip.is_empty():
		return
	_sample(delta)
	var v := _now
	var m := -1.0 if _mirror else 1.0
	var a := w * amount
	var hip := sk.get_bone_global_pose(_bone(sk, "DEF-thigh.L")).origin.y - 0.08
	legs.call(sk, clampf(v[0] * hip * a / HandsUp.DUCK_DROP, 0.0, 1.3))
	lean = v[1] * a
	_turn(sk, "DEF-spine.001", v[1] * 0.5 * a, v[2] * 0.5 * m * a, v[7] * 0.4 * m * a)
	_turn(sk, "DEF-spine.002", v[1] * 0.5 * a, v[2] * 0.5 * m * a, v[7] * 0.4 * m * a)
	_turn(sk, "DEF-spine.003", (v[3] - v[1]) * a, (v[4] - v[2]) * m * a, v[7] * 0.2 * m * a)
	# Der Blick bleibt an der Waffe, huscht aber immer wieder kurz weg
	var glance := maxf(sin(_life * 1.9) * sin(_life * 0.83 + 1.0) - 0.45, 0.0) * 1.1 * signf(sin(_life * 0.41)) * fear
	var look := (glance - v[7] * 0.7 * m) * a + avert * w
	_turn(sk, "DEF-neck", (v[5] - v[3]) * 0.4 * a, (v[6] - v[4]) * 0.4 * m * a, look * 0.45)
	_turn(sk, "DEF-head", (v[5] - v[3]) * 0.4 * a, (v[6] - v[4]) * 0.4 * m * a, look * 0.55)
	for s: String in ["L", "R"]:
		var sg := 1.0 if s == "L" else -1.0
		var left := (s == "L") != _mirror
		var at := 10 if left else 16
		var up := _bone(sk, "DEF-upper_arm." + s)
		var fore := _bone(sk, "DEF-forearm." + s)
		var hand := _bone(sk, "DEF-hand." + s)
		_turn(sk, "DEF-shoulder." + s, 0.0, clampf(v[8 if left else 9] * 3.2, -0.05, 0.38) * sg * w, 0.0)
		var sh := sk.get_bone_global_pose(up).origin
		var el := sk.get_bone_global_pose(fore).origin
		var long := sh.distance_to(el) + el.distance_to(sk.get_bone_global_pose(hand).origin)
		var wrist := Vector3(v[at] * m, v[at + 1] + LIFT, v[at + 2])
		wrist.y = maxf(wrist.y, _low + 0.10 * (wrist.y - _low))     # leere Hände, gut zu sehen
		wrist.z = maxf(wrist.z, 0.17)                        # schützt nach vorn, nie hinter dem Kopf
		var elbow := Vector3(v[at + 3] * m, v[at + 4], v[at + 5])
		var ph := _life * 49.0 + sg
		var shake := Vector3(sin(ph) + 0.5 * sin(ph * 0.61), sin(ph * 0.83 + 1.0), sin(ph * 1.13)) * 0.0055 * fear
		LimbIK.reach(sk, up, fore, hand, sh + wrist * long + shake, elbow, w)
		# Handflächen zur Waffe, Finger aufgestellt
		var g := sk.get_bone_global_pose(hand)
		var along := (wrist - elbow).normalized()
		var q := HoldupAct._frame(along * 0.55 + Vector3(-sg * 0.1, 0.75, 0.12), Vector3(-sg * 0.28, -0.12, 1.0), s).get_rotation_quaternion()
		q = Quaternion(Vector3(0.3, 0.2, 1.0).normalized(), sin(ph * 0.9 + 0.7) * 0.045 * fear) * q
		g.basis = Basis(g.basis.orthonormalized().get_rotation_quaternion().slerp(q, w)).scaled_local(g.basis.get_scale())
		sk.set_bone_global_pose(hand, g)


func _turn(sk: Skeleton3D, n: String, pitch: float, roll: float, yaw: float) -> void:
	var i := _bone(sk, n)
	if i < 0:
		return
	var g := sk.get_bone_global_pose(i)
	g.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3(0, 0, 1), roll) * g.basis
	sk.set_bone_global_pose(i, g)

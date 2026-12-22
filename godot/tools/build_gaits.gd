extends SceneTree
## Baut die eigenen Bewegungen der Figuren (Auftrag 56, Strang figuren): entspannter Stand, Gehen, Joggen, Rennen und Flucht.
## Aufruf: godot --headless --path godot --script res://tools/build_gaits.gd   ->  assets/characters/people/gaits.res
##
## Die Clips der Bibliothek (Quaternius) gehen geduckt mit hohen Knien, und „Idle“ ist eine Kampfstellung mit einem Fuß vor dem
## anderen. Hier entsteht jede Phase aus wenigen Zahlen, und die Füße kommen aus Zielpunkten: Solange ein Fuß steht, wandert er
## genau mit dem Lauftempo nach hinten (erst um die Ferse, dann um den Ballen abgerollt), er kann also nicht rutschen.
## Alle Gangarten dauern genau eine Sekunde je Doppelschritt und beginnen mit dem Auftritt links: So bleiben sie beim Mischen im
## Takt, und das Tempo ist nur noch „Doppelschritte je Sekunde“ = Tempo / Schrittlänge (`stride`, als Metadatum an der Bibliothek).
## Achsen: Figur schaut nach +Z, +X ist ihre linke Seite. Drehung um +X: positiv = nach vorn kippen, Zehen nach unten.

const OUT := "res://assets/characters/people/gaits.res"
const N := 32
const SIDES := {"L": 1.0, "R": -1.0}
const REACH := 0.992               # so weit darf sich ein Bein höchstens strecken (Anteil der Länge)

## stride m je Doppelschritt; duty Anteil, den ein Fuß steht; start Fuß beim Auftritt vor der Hüfte; hip Höhe, bob halbe Schwingung,
## (bei `run` ist die Hüfte in der Standmitte unten, sonst oben); strike/toe Fußwinkel beim Auftritt und Abstoß (Grad);
## swing: Stützpunkte der Schwungphase [Anteil, z, Höhe des Knöchels, Fußwinkel]; lean Vorlage; yaw Beckendrehung; chest Gegendrehung;
## drop Becken sinkt auf der Schwungseite; sway seitlich über das Standbein; width halber Spurabstand
## arm: [Mitte, Ausschlag, Beugung, Ausschlag der Beugung, abgespreizt, nach innen gedreht] (Grad; positiv = nach vorn)
const GAITS := {
	"Walk": {"stride": 1.32, "duty": 0.62, "start": 0.300, "hip": 0.903, "bob": 0.016, "strike": -20.0, "toe": 52.0, "width": 0.072,
		"swing": [[0.30, -0.22, 0.222, 40.0], [0.58, 0.10, 0.162, 0.0], [0.82, 0.33, 0.150, -20.0]],
		"lean": 2.0, "yaw": 6.0, "chest": 7.0, "drop": 3.5, "sway": 0.018, "arm": [-1.0, 21.0, 13.0, 8.0, 5.0, 14.0], "head": 1.0},
	"Walk_Old": {"stride": 0.86, "duty": 0.68, "start": 0.200, "hip": 0.886, "bob": 0.008, "strike": -9.0, "toe": 30.0, "width": 0.088,
		"swing": [[0.35, -0.12, 0.156, 16.0], [0.65, 0.10, 0.132, -3.0], [0.85, 0.20, 0.126, -8.0]],
		"lean": 11.0, "yaw": 3.0, "chest": 4.0, "drop": 2.0, "sway": 0.028, "arm": [4.0, 11.0, 26.0, 5.0, 7.0, 22.0], "head": 0.55},
	"Jog": {"stride": 2.05, "duty": 0.38, "start": 0.250, "hip": 0.882, "bob": 0.026, "run": true, "strike": -8.0, "toe": 52.0, "width": 0.055,
		"swing": [[0.22, -0.42, 0.340, 78.0], [0.48, -0.08, 0.330, 48.0], [0.72, 0.28, 0.240, 6.0], [0.90, 0.36, 0.170, -8.0]],
		"lean": 8.0, "yaw": 7.0, "chest": 11.0, "drop": 4.0, "sway": 0.012, "arm": [-8.0, 30.0, 82.0, 10.0, 9.0, 24.0], "head": 0.9},
	"Run": {"stride": 2.95, "duty": 0.285, "start": 0.270, "hip": 0.875, "bob": 0.034, "run": true, "strike": 4.0, "toe": 58.0, "width": 0.045,
		"swing": [[0.20, -0.50, 0.460, 98.0], [0.42, -0.20, 0.545, 84.0], [0.64, 0.26, 0.440, 30.0], [0.84, 0.46, 0.260, -4.0]],
		"lean": 19.0, "yaw": 9.0, "chest": 15.0, "drop": 5.0, "sway": 0.008, "arm": [-4.0, 47.0, 92.0, 14.0, 10.0, 22.0], "head": 0.85},
	# Flucht geduckt, Hände über dem Kopf
	"Run_Cover": {"stride": 2.55, "duty": 0.31, "start": 0.270, "hip": 0.815, "bob": 0.024, "run": true, "strike": 2.0, "toe": 52.0, "width": 0.060,
		"swing": [[0.20, -0.46, 0.360, 88.0], [0.45, -0.14, 0.420, 62.0], [0.68, 0.26, 0.330, 18.0], [0.87, 0.42, 0.205, -4.0]],
		"lean": 34.0, "yaw": 6.0, "chest": 7.0, "drop": 4.0, "sway": 0.012, "cover": 1.0, "head": 0.30, "shrug": 14.0},
	# Flucht mit hochgerissenen, rudernden Armen
	"Run_Flail": {"stride": 2.75, "duty": 0.29, "start": 0.270, "hip": 0.868, "bob": 0.036, "run": true, "strike": 2.0, "toe": 56.0, "width": 0.070,
		"swing": [[0.20, -0.48, 0.430, 94.0], [0.43, -0.18, 0.510, 76.0], [0.66, 0.26, 0.410, 24.0], [0.86, 0.44, 0.240, -4.0]],
		"lean": 7.0, "yaw": 10.0, "chest": 12.0, "drop": 6.0, "sway": 0.018, "arm": [58.0, 26.0, 88.0, 22.0, 38.0, 6.0], "head": 1.05, "shrug": 10.0},
	# Alte und Schwere: kurze, flache Schritte, kaum Flug
	"Run_Old": {"stride": 1.75, "duty": 0.42, "start": 0.235, "hip": 0.868, "bob": 0.016, "run": true, "strike": -4.0, "toe": 42.0, "width": 0.080,
		"swing": [[0.24, -0.34, 0.250, 58.0], [0.50, -0.02, 0.230, 28.0], [0.74, 0.24, 0.175, 2.0], [0.90, 0.30, 0.140, -5.0]],
		"lean": 17.0, "yaw": 5.0, "chest": 8.0, "drop": 4.0, "sway": 0.026, "arm": [2.0, 18.0, 78.0, 8.0, 16.0, 30.0], "head": 0.6, "shrug": 5.0},
}

var sk: Skeleton3D
var ap: AnimationPlayer
var ids := {}
var rest := {}                     # Ruhelage (Skelettraum)
var hang := {}                     # Arme hängend, relativ zum Brustkorb: Basis je Knochen
const LOOSE := {"DEF-f_index": 0.2, "DEF-f_middle": 0.26, "DEF-f_ring": 0.32, "DEF-f_pinky": 0.36, "DEF-thumb": 0.25}
const THUMB_GAP := 0.3                # Winkel zwischen Daumen und Zeigefinger bei lockerer Hand (Bogenmaß)
var fingers := {}                  # lokale Drehung der Finger: "loose" und "fist"
var paths := {}
var worst := 0.0


func _initialize() -> void:
	var r := (load("res://assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf") as PackedScene).instantiate()
	root.add_child(r)
	sk = r.find_child("Skeleton3D", true, false) as Skeleton3D
	ap = r.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for i in sk.get_bone_count():
		ids[sk.get_bone_name(i)] = i
		rest[sk.get_bone_name(i)] = sk.get_bone_global_rest(i)
	var src := ap.get_animation("Walk_Formal")
	for k in src.get_track_count():
		paths[String(src.track_get_path(k)).get_slice(":", 1)] = src.track_get_path(k)
	_load_hang(src)
	fingers["fist"] = _finger_pose(ap.get_animation("Sprint"), 0.0)
	# Lockere Hand: Im Clip der Bibliothek stehen Daumen und Zeigefinger gegeneinander (sieht aus wie „OK“). Deshalb aus der Ruhelage
	# (gestreckt) ein Stück Richtung Faust, zum kleinen Finger hin mehr, der Daumen legt sich seitlich an.
	fingers["loose"] = {}
	for n: String in fingers["fist"]:
		var t := 0.0
		for f: String in LOOSE:
			if n.begins_with(f):
				t = float(LOOSE[f])
		fingers["loose"][n] = sk.get_bone_rest(ids[n]).basis.get_rotation_quaternion().slerp(fingers["fist"][n], t)
	sk.reset_bone_poses()
	for side: String in ["L", "R"]:       # Daumen Richtung Zeigefinger drehen, bis nur ein kleiner Winkel bleibt
		var base := "DEF-thumb.01." + side
		if not ids.has(base):
			continue
		var g := _gp(_id(base))
		var tip := (_gp(_id("DEF-thumb.03." + side)).origin - g.origin).normalized()
		var along := (_gp(_id("DEF-f_index.02." + side)).origin - _gp(_id("DEF-hand." + side)).origin).normalized()
		g.basis = Basis(tip.cross(along).normalized(), maxf(tip.angle_to(along) - THUMB_GAP, 0.0)) * g.basis
		_sp(_id(base), g)
		fingers["loose"][base] = sk.get_bone_pose_rotation(ids[base])
	var lib := AnimationLibrary.new()
	var strides := {}
	for n in GAITS:
		worst = 0.0
		var g: Dictionary = GAITS[n]
		lib.add_animation(n, _bake(1.0, N, func(t: float) -> void: _gait(g, t), "fist" if g.has("run") and not g.has("cover") else "loose"))
		strides[n] = g["stride"]
		print("%-10s Schritt %.2f m, Bein höchstens %.1f %% überstreckt" % [n, g["stride"], maxf(worst - 1.0, 0.0) * 100.0])
	lib.add_animation("Stand", _bake(6.0, 24, func(t: float) -> void: _stand(t, 1.0, 1.0), "loose"))
	lib.add_animation("Stand_R", _bake(6.0, 24, func(t: float) -> void: _stand(t, -1.0, 1.0), "loose"))
	lib.add_animation("Stand_Even", _bake(6.0, 24, func(t: float) -> void: _stand(t, 0.30, 1.0), "loose"))      # Gewicht fast auf beiden Beinen
	# Schwere halten die Arme weiter vom Bauch
	lib.add_animation("Stand_Heavy", _bake(6.0, 24, func(t: float) -> void: _stand(t, -0.7, 1.0, true, 7.0), "loose"))
	lib.add_animation("Stand_Old", _bake(6.0, 24, func(t: float) -> void: _stand(t, 0.35, 0.0), "loose"))
	lib.add_animation("Talk", _talk())
	lib.add_animation("Stumble", _stumble())
	lib.set_meta("stride", strides)
	print("gespeichert: ", ResourceSaver.save(lib, OUT, ResourceSaver.FLAG_COMPRESS), " Clips ", lib.get_animation_list())
	quit()


# --- Grundlagen ----------------------------------------------------------------------------------------------------------

func _id(n: String) -> int:
	return ids[n]


## Lage eines Knochens im Skelettraum, frisch aus den lokalen Posen gerechnet. (Außerhalb des Bildtakts liefert `get_bone_global_pose`
## nach `set_bone_global_pose` am Elternknochen noch den alten Stand; Kinder wären dann doppelt gedreht.)
func _gp(i: int) -> Transform3D:
	var t := sk.get_bone_pose(i)
	var p := sk.get_bone_parent(i)
	while p >= 0:
		t = sk.get_bone_pose(p) * t
		p = sk.get_bone_parent(p)
	return t


func _sp(i: int, g: Transform3D) -> void:
	var p := sk.get_bone_parent(i)
	var l := (_gp(p).affine_inverse() * g) if p >= 0 else g
	sk.set_bone_pose_rotation(i, l.basis.get_rotation_quaternion())
	sk.set_bone_pose_position(i, l.origin)


## Zwei-Knochen-Rechnung wie `LimbIK.reach`, aber über `_gp`/`_sp`.
func _reach(root: int, mid: int, end: int, target: Vector3, pole: Vector3) -> void:
	var gr := _gp(root)
	var s := gr.origin
	var pm := _gp(mid).origin
	var l1 := pm.distance_to(s)
	var l2 := _gp(end).origin.distance_to(pm)
	var d := target - s
	var dist := clampf(d.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.001)
	var dir := d.normalized()
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var knee := s + dir * a + perp * sqrt(maxf(l1 * l1 - a * a, 0.0))
	gr.basis = Basis(Quaternion((pm - s).normalized(), (knee - s).normalized())) * gr.basis
	_sp(root, gr)
	var gm := _gp(mid)
	gm.basis = Basis(Quaternion((_gp(end).origin - gm.origin).normalized(), (s + dir * dist - gm.origin).normalized())) * gm.basis
	_sp(mid, gm)


## Mittel der Armhaltung aus dem ruhigen Gang der Bibliothek, relativ zum Brustkorb (dieselbe Haltung, in der das Netz gebaut ist).
func _load_hang(src: Animation) -> void:
	for s in SIDES:
		for b in ["shoulder", "upper_arm", "forearm", "hand"]:
			var n := "DEF-%s.%s" % [b, s]
			var q0 := Quaternion.IDENTITY
			var acc := Vector4.ZERO
			for k in 16:
				var g := PoseLib.to_globals(sk, PoseLib.sample(sk, src, src.length * k / 16.0))
				var q := ((g[_id("DEF-spine.003")].basis.orthonormalized().inverse()) * g[_id(n)].basis.orthonormalized()).get_rotation_quaternion()
				if k == 0:
					q0 = q
				if q.dot(q0) < 0.0:
					q = -q
				acc += Vector4(q.x, q.y, q.z, q.w)
			acc = acc.normalized()
			hang[n] = Basis(Quaternion(acc.x, acc.y, acc.z, acc.w))


func _finger_pose(a: Animation, t: float) -> Dictionary:
	var out := {}
	var p := PoseLib.sample(sk, a, t)
	for n in ids:
		if n.begins_with("DEF-f_") or n.begins_with("DEF-thumb") or n.begins_with("DEF-palm"):
			out[n] = p[ids[n]].basis.get_rotation_quaternion()
	return out


func _bake(length: float, frames: int, fn: Callable, hand_pose: String) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR
	a.step = length / frames
	var tracks := {}
	for n in paths:
		if not ids.has(n):
			continue
		var k := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(k, paths[n])
		a.track_set_interpolation_loop_wrap(k, true)
		tracks[n] = k
	var ph := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(ph, paths["DEF-hips"])
	a.track_set_interpolation_loop_wrap(ph, true)
	var last := {}
	for f in frames + 1:
		sk.reset_bone_poses()
		var fp: Dictionary = fingers[hand_pose]
		for n in fp:
			sk.set_bone_pose_rotation(ids[n], fp[n])
		fn.call(float(f % frames) / frames)
		for n in tracks:
			var q := sk.get_bone_pose_rotation(ids[n]).normalized()
			if last.has(n) and q.dot(last[n]) < 0.0:
				q = -q
			last[n] = q
			a.rotation_track_insert_key(tracks[n], length * f / frames, q)
		a.position_track_insert_key(ph, length * f / frames, sk.get_bone_pose_position(_id("DEF-hips")))
	for n in tracks:
		_thin(a, tracks[n])
	return a


## Spuren, die sich nicht bewegen (Finger, Schultern), auf einen Schlüssel kürzen.
func _thin(a: Animation, k: int) -> void:
	var q0: Quaternion = a.track_get_key_value(k, 0)
	for i in a.track_get_key_count(k):
		if absf(q0.dot(a.track_get_key_value(k, i))) < 0.999999:
			return
	while a.track_get_key_count(k) > 1:
		a.track_remove_key(k, a.track_get_key_count(k) - 1)


## Knochen im Skelettraum ausrichten: `rot` dreht gegenüber der Ruhelage (der Ort kommt vom Elternknochen).
func _set_rot(n: String, rot: Basis) -> void:
	var g := _gp(_id(n))
	g.basis = rot * (rest[n] as Transform3D).basis.orthonormalized()
	_sp(_id(n), g)


static func _deg(pitch: float, yaw := 0.0, roll := 0.0) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.BACK, deg_to_rad(roll))


static func _hermite(pts: Array, u: float, c: int, m0: float, m1: float) -> float:
	# Kubisch durch die Stützpunkte [u, …], Steigungen aus den Nachbarn, an den Enden vorgegeben
	var i := 0
	while i < pts.size() - 2 and u > float(pts[i + 1][0]):
		i += 1
	var a: Array = pts[i]
	var b: Array = pts[i + 1]
	var h := float(b[0]) - float(a[0])
	var s0 := m0 if i == 0 else (float(b[c]) - float(pts[i - 1][c])) / (float(b[0]) - float(pts[i - 1][0]))
	var s1 := m1 if i == pts.size() - 2 else (float(pts[i + 2][c]) - float(a[c])) / (float(pts[i + 2][0]) - float(a[0]))
	var t := (u - float(a[0])) / h
	var t2 := t * t
	var t3 := t2 * t
	return (2 * t3 - 3 * t2 + 1) * float(a[c]) + (t3 - 2 * t2 + t) * h * s0 + (-2 * t3 + 3 * t2) * float(b[c]) + (t3 - t2) * h * s1


# --- Gangart -------------------------------------------------------------------------------------------------------------

## Fuß in der Standphase (s = 0 Auftritt .. 1 Abstoß): [z des Knöchels, y, Fußwinkel]. Drehpunkt ist die Ferse, dann der Ballen.
func _stance(g: Dictionary, s: float) -> Array:
	var ankle: Vector3 = (rest["DEF-foot.L"] as Transform3D).origin
	var ball: Vector3 = (rest["DEF-toe.L"] as Transform3D).origin - ankle
	ball.y = -ankle.y
	var heel := Vector3(0, -ankle.y, -0.045)
	var strike: float = g["strike"]
	var ang := 0.0
	if s < 0.16:
		ang = strike * (1.0 - smoothstep(0.0, 0.16, s))
	var rise := 0.52 if not g.has("run") else 0.45
	if s > rise:
		ang = float(g["toe"]) * pow((s - rise) / (1.0 - rise), 1.6)
	var piv := heel if ang < 0.0 else ball
	var z := float(g["start"]) - float(g["stride"]) * float(g["duty"]) * s
	var off := piv + Basis(Vector3.RIGHT, deg_to_rad(ang)) * -piv
	return [z + off.z, ankle.y + off.y, ang]


func _foot(g: Dictionary, phase: float) -> Array:
	var d: float = g["duty"]
	var p := fposmod(phase, 1.0)
	if p < d:
		var st := _stance(g, p / d)
		return [st[0], st[1], st[2], minf(st[2], 0.0) + maxf(st[2], 0.0) * 0.12, true]
	var u := (p - d) / (1.0 - d)
	var a := _stance(g, 1.0)
	var b := _stance(g, 0.0)
	var pts: Array = [[0.0, a[0], a[1], a[2]]]
	pts.append_array(g["swing"])
	pts.append([1.0, b[0], b[1], b[2]])
	var e := 0.002
	var a2 := _stance(g, 1.0 - e)
	var b2 := _stance(g, e)
	var k := (1.0 - d) / (e * d)
	var out := []
	for c in 3:
		out.append(_hermite(pts, u, c + 1, (a[c] - a2[c]) * k * (0.6 if c else 1.0), (b2[c] - b[c]) * k * (0.7 if c == 0 else 0.0)))
	out.append(lerpf(float(a[2]) * 0.12, out[2] * 1.0, smoothstep(0.0, 0.25, u)))
	out.append(false)
	return out


func _gait(g: Dictionary, t: float) -> void:
	var d: float = g["duty"]
	var run: bool = g.has("run")
	var mid := cos(2.0 * TAU * (t - d * 0.5))              # 1 = Standmitte (links oder rechts)
	var hy := float(g["hip"]) + float(g["bob"]) * (-mid if run else mid)
	var side_w := cos(TAU * (t - d * 0.5))                 # 1 = Gewicht links, -1 rechts
	var lead := cos(TAU * t)                               # 1 = linkes Bein vorn
	var lean: float = g["lean"]
	var hips := Transform3D(_deg(lean * 0.35, -float(g["yaw"]) * lead, float(g["drop"]) * side_w), Vector3(float(g["sway"]) * side_w, hy, 0.0))
	var hr: Transform3D = rest["DEF-hips"]
	var feet := {}
	for s in SIDES:
		feet[s] = _foot(g, t if s == "L" else t + 0.5)
	# Hüfte nur so hoch, wie das stehende Bein reicht
	for tries in 3:
		_sp(_id("DEF-hips"), Transform3D(hips.basis * hr.basis.orthonormalized(), hips.origin + Vector3(0, 0, hr.origin.z)))
		var over := 0.0
		for s in SIDES:
			over = maxf(over, _over(s, _ankle(g, s, feet[s])))
		if tries == 0:
			worst = maxf(worst, 1.0 + over)
		if over <= 0.0:
			break
		hips.origin.y -= over * 1.1
	var chest_yaw := float(g["chest"]) * lead
	_set_rot("DEF-spine.001", _deg(lean * 0.6, -float(g["yaw"]) * lead * 0.4, float(g["drop"]) * side_w * 0.2))
	_set_rot("DEF-spine.002", _deg(lean * 0.85, chest_yaw * 0.45, -float(g["drop"]) * side_w * 0.4))
	_set_rot("DEF-spine.003", _deg(lean, chest_yaw, -float(g["drop"]) * side_w * 0.7))
	var hl: float = lean * (1.0 - float(g["head"]))
	_set_rot("DEF-neck", _deg(lerpf(lean, hl, 0.5) + 6.0, chest_yaw * 0.4, 0.0))
	_set_rot("DEF-head", _deg(hl, 0.0, 0.0))
	for s in SIDES:
		var f: Array = feet[s]
		_leg(s, _ankle(g, s, f), f[2], f[3], SIDES[s] * (5.0 if run else 8.0))
		if g.has("cover"):
			_arm_cover(s, t)
			continue
		var a: Array = g["arm"]
		var sw := cos(TAU * (t + (0.5 if s == "L" else 0.0)) - (0.12 if run else 0.25))       # 1 = Arm vorn (Gegenbein vorn)
		_arm(s, float(a[0]) + float(a[1]) * sw, float(a[4]), float(a[2]) + float(a[3]) * sw, float(a[5]), float(g.get("shrug", 0.0)))


func _ankle(g: Dictionary, s: String, f: Array) -> Vector3:
	return Vector3(SIDES[s] * float(g["width"]), f[1], f[0])


func _over(s: String, target: Vector3) -> float:
	var th := _gp(_id("DEF-thigh." + s)).origin
	var l := _leg_len()
	return maxf(th.distance_to(target) / (l * REACH) - 1.0, 0.0)


func _leg_len() -> float:
	var a: Vector3 = (rest["DEF-thigh.L"] as Transform3D).origin
	var b: Vector3 = (rest["DEF-shin.L"] as Transform3D).origin
	var c: Vector3 = (rest["DEF-foot.L"] as Transform3D).origin
	return a.distance_to(b) + b.distance_to(c)


func _leg(s: String, target: Vector3, pitch: float, toe: float, out_deg: float) -> void:
	var th: Transform3D = rest["DEF-thigh." + s]
	var g := _gp(_id("DEF-thigh." + s))
	g.basis = _deg(0.0, out_deg * 0.6) * th.basis.orthonormalized()
	_sp(_id("DEF-thigh." + s), g)
	sk.set_bone_pose_rotation(_id("DEF-shin." + s), sk.get_bone_rest(_id("DEF-shin." + s)).basis.get_rotation_quaternion())
	var pole := Vector3(sin(deg_to_rad(out_deg)), 0.12, 1.0)
	_reach(_id("DEF-thigh." + s), _id("DEF-shin." + s), _id("DEF-foot." + s), target, pole)
	_set_rot("DEF-foot." + s, _deg(pitch, out_deg))
	_set_rot("DEF-toe." + s, _deg(toe, out_deg))


## Arm aus Winkeln im Brustkorb: `swing` nach vorn, `abd` zur Seite, `flex` Beugung im Ellbogen, `inward` Unterarm zur Mitte.
func _arm(s: String, swing: float, abd: float, flex: float, inward: float, shrug := 0.0) -> void:
	var sg: float = SIDES[s]
	var u := Basis(Vector3.RIGHT, deg_to_rad(-swing)) * (Basis(Vector3.BACK, deg_to_rad(sg * abd)) * Vector3.DOWN)
	var h := (Basis(Vector3.RIGHT, deg_to_rad(-swing)) * Vector3.LEFT)
	h = (h - u * h.dot(u)).normalized()
	h = Basis(u, deg_to_rad(sg * inward)) * h
	var f := Basis(h, deg_to_rad(flex)) * u
	_arm_dirs(s, u, f, h, shrug)


func _arm_dirs(s: String, u: Vector3, f: Vector3, h: Vector3, shrug := 0.0) -> void:
	var sg: float = SIDES[s]
	var chest := _gp(_id("DEF-spine.003")).basis.orthonormalized() * (rest["DEF-spine.003"] as Transform3D).basis.orthonormalized().inverse()
	var hb := func(n: String) -> Basis: return (rest["DEF-spine.003"] as Transform3D).basis.orthonormalized() * (hang["DEF-%s.%s" % [n, s]] as Basis)
	var put := func(n: String, b: Basis) -> void:
		var i := _id("DEF-%s.%s" % [n, s])
		var g := _gp(i)
		g.basis = chest * b
		_sp(i, g)
	put.call("shoulder", Basis(Vector3.BACK, deg_to_rad(sg * shrug)) * (hb.call("shoulder") as Basis))
	# Bezug: Richtungen in der hängenden Haltung (Knochenachse Y)
	var ub: Basis = hb.call("upper_arm")
	var fb: Basis = hb.call("forearm")
	var u0 := ub.y.normalized()
	var f0 := fb.y.normalized()
	var h0 := u0.cross(f0).normalized()
	var from_u := Basis(u0, h0, u0.cross(h0))
	var from_f := Basis(f0, h0, f0.cross(h0))
	var ru := Basis(u, h, u.cross(h)) * from_u.inverse()
	var rf := Basis(f, h, f.cross(h)) * from_f.inverse()
	put.call("upper_arm", ru * ub)
	put.call("forearm", rf * fb)
	# Hand fast in der Linie des Unterarms (die hängende Haltung knickt sie leicht nach innen)
	put.call("hand", rf * fb.slerp(hb.call("hand"), 0.6))


## Hände über dem Hinterkopf, Ellbogen vor dem Gesicht (geduckte Flucht)
func _arm_cover(s: String, t: float) -> void:
	var sg: float = SIDES[s]
	var chest := _gp(_id("DEF-spine.003")).basis.orthonormalized() * (rest["DEF-spine.003"] as Transform3D).basis.orthonormalized().inverse()
	var head := _gp(_id("DEF-head"))
	var hb := head.basis.orthonormalized() * (rest["DEF-head"] as Transform3D).basis.orthonormalized().inverse()
	_arm(s, 120.0, 20.0, 100.0, 40.0, 16.0)          # Schulter heben, dann erst den Ansatz des Oberarms lesen
	var from := _gp(_id("DEF-upper_arm." + s)).origin
	# Handgelenk seitlich hinten am Kopf, die Finger greifen über den Scheitel
	var to := head.origin + hb * Vector3(sg * (0.105 + 0.006 * sin(2.0 * TAU * t)), 0.135, -0.045)
	var l1 := (rest["DEF-upper_arm.L"] as Transform3D).origin.distance_to((rest["DEF-forearm.L"] as Transform3D).origin)
	var l2 := (rest["DEF-forearm.L"] as Transform3D).origin.distance_to((rest["DEF-hand.L"] as Transform3D).origin)
	var d := to - from
	var dist := clampf(d.length(), 0.05, l1 + l2 - 0.01)
	var dir := d.normalized()
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var pole := hb * Vector3(sg * 0.75, -0.1, 1.0)
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var u := (dir * a + perp * sqrt(maxf(l1 * l1 - a * a, 0.0))).normalized()
	var f := (dir * dist - u * l1).normalized()
	var inv := chest.inverse()
	_arm_dirs(s, inv * u, inv * f, (inv * u.cross(f)).normalized(), 16.0)
	# Handfläche auf den Kopf: Fingerrichtung über den Scheitel zur anderen Seite
	var fingers_to := (hb * Vector3(-sg * 0.55, 0.65, -0.35)).normalized()
	var hand := _gp(_id("DEF-hand." + s))
	hand.basis = Basis(Quaternion(hand.basis.y.normalized(), fingers_to)) * hand.basis
	_sp(_id("DEF-hand." + s), hand)


# --- Stand ---------------------------------------------------------------------------------------------------------------

## Gewicht auf einem Bein (`lean` 1 = links, -1 = rechts, 0 = beide), Arme locker. Die Füße stehen in allen Ständen an derselben Stelle,
## darum lässt sich zwischen ihnen mischen: Das Gewicht wandert, die Füße nicht.
func _stand(t: float, lean: float, loose: float, arms := true, wide := 0.0) -> void:
	var w := sin(TAU * t)
	var x := lean * 0.044 + w * 0.005
	var old := 1.0 - loose
	var fwd := old * 9.0
	var hy := 0.9110 - absf(lean) * 0.002 - old * 0.013
	var hr: Transform3D = rest["DEF-hips"]
	# Becken sinkt auf der entlasteten Seite, Brust und Schultern gleichen aus
	_sp(_id("DEF-hips"), Transform3D(_deg(-1.5 + fwd * 0.3, lean * 4.0, lean * 4.5) * hr.basis.orthonormalized(), Vector3(x, hy, hr.origin.z + 0.004)))
	_set_rot("DEF-spine.001", _deg(-1.0 + fwd * 0.6, lean * 3.0, lean * 1.0))
	_set_rot("DEF-spine.002", _deg(1.0 + fwd, lean * 1.0, -lean * 2.0 - w * 0.3))
	_set_rot("DEF-spine.003", _deg(2.0 + fwd * 1.2, -lean * 1.5, -lean * 3.0 - w * 0.5))
	_set_rot("DEF-neck", _deg(9.0 + fwd * 1.5, -lean * 1.0, -lean * 1.0))
	_set_rot("DEF-head", _deg(1.0 + fwd * 0.3, w * 1.5, lean * 1.0))
	var foot: Vector3 = (rest["DEF-foot.L"] as Transform3D).origin
	for s in SIDES:
		var sg: float = SIDES[s]
		# Das entlastete Bein steht etwas weiter vorn und dreht nach außen, das Standbein steht fast gerade unter der Hüfte
		var free := clampf(0.5 - 0.5 * sg * lean, 0.0, 1.0)
		_leg(s, Vector3(sg * (0.082 + 0.010 * free), foot.y, foot.z - 0.010 + 0.052 * free), 0.0, 0.0, sg * (8.0 + 8.0 * free))
		if arms:
			_arm(s, 1.0 + fwd * 1.1 + w * 0.8 + free * 2.0, 6.5 + wide + old * 3.0 + sg * lean * 1.5, 16.0 + old * 14.0 + free * 5.0, 10.0, -1.5)


## Reden: Stand mit Gewicht rechts, Arme und Hände aus dem Clip der Bibliothek.
func _talk() -> Animation:
	var src := ap.get_animation("Idle_Talking")
	var arm_bones := []
	for n in ids:
		for pre in ["DEF-shoulder.", "DEF-upper_arm.", "DEF-forearm.", "DEF-hand.", "DEF-f_", "DEF-thumb", "DEF-palm"]:
			if n.begins_with(pre):
				arm_bones.append(n)
	var frames := int(round(src.length * 15.0))
	return _bake(src.length, frames, func(t: float) -> void:
		_stand(t, -1.0, 1.0, false)
		var p := PoseLib.sample(sk, src, t * src.length)
		for n in arm_bones:
			sk.set_bone_pose_rotation(ids[n], p[ids[n]].basis.get_rotation_quaternion()), "loose")


# --- Stolpern ------------------------------------------------------------------------------------------------------------

## Ein Doppelschritt im Rennen, bei dem die Fußspitze hängen bleibt: Der Oberkörper schießt nach vorn, die Arme rudern, dann fängt er sich.
func _stumble() -> Animation:
	var g: Dictionary = (GAITS["Run"] as Dictionary).duplicate(true)
	var a := _bake(1.0, N, func(t: float) -> void:
		var k := sin(PI * clampf(t / 0.95, 0.0, 1.0))
		k = k * k * (3.0 - 2.0 * k)
		var b := g.duplicate(true)
		b["lean"] = lerpf(19.0, 48.0, k)
		b["hip"] = lerpf(0.875, 0.740, k)
		b["bob"] = lerpf(0.034, 0.012, k)
		b["arm"] = [lerpf(-4.0, 62.0, k), lerpf(47.0, 34.0, k), lerpf(92.0, 38.0, k), 14.0, lerpf(10.0, 46.0, k), lerpf(22.0, 0.0, k)]
		b["head"] = lerpf(0.85, 0.75, k)
		for q in b["swing"]:
			q[2] = lerpf(float(q[2]), minf(float(q[2]), 0.24), k)
		_gait(b, t), "loose")
	a.loop_mode = Animation.LOOP_NONE
	return a

class_name PoseLib
extends RefCounted
## Posen des UAL-Skeletts als Daten: Auslesen aus den Animationen und Schlüsselposen fürs Liegen und Aufstehen.
## Alle Posen sind lokale Knochenposen (Array[Transform3D], Reihenfolge wie im Skelett); Rechnung im Skelettraum
## (Y nach oben, Figur schaut nach +Z).

const LYING_HIPS_BACK := 0.12
const LYING_HIPS_BELLY := 0.13
const SIT_HIPS := 0.11


## Lokale Posen einer Animation zum Zeitpunkt t (Knochen ohne Spur bleiben in Ruhe).
static func sample(skeleton: Skeleton3D, anim: Animation, t: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		out.append(skeleton.get_bone_rest(i))
	for k in anim.get_track_count():
		var bone := String(anim.track_get_path(k)).get_slice(":", 1)
		var i := skeleton.find_bone(bone)
		if i < 0:
			continue
		match anim.track_get_type(k):
			Animation.TYPE_ROTATION_3D:
				out[i].basis = Basis(anim.rotation_track_interpolate(k, t))
			Animation.TYPE_POSITION_3D:
				out[i].origin = anim.position_track_interpolate(k, t)
	return out


static func to_globals(skeleton: Skeleton3D, locals: Array[Transform3D]) -> Array[Transform3D]:
	var g: Array[Transform3D] = []
	g.resize(locals.size())
	var done: Array[bool] = []
	done.resize(locals.size())
	for i in locals.size():
		_global(skeleton, locals, g, done, i)
	return g


static func _global(skeleton: Skeleton3D, locals: Array[Transform3D], g: Array[Transform3D], done: Array[bool], i: int) -> void:
	if done[i]:
		return
	var p := skeleton.get_bone_parent(i)
	if p < 0:
		g[i] = locals[i]
	else:
		_global(skeleton, locals, g, done, p)
		g[i] = g[p] * locals[i]
	done[i] = true


static func to_locals(skeleton: Skeleton3D, globals: Array[Transform3D]) -> Array[Transform3D]:
	var l: Array[Transform3D] = []
	l.resize(globals.size())
	for i in globals.size():
		var p := skeleton.get_bone_parent(i)
		l[i] = globals[i] if p < 0 else globals[p].affine_inverse() * globals[i]
	return l


## Alle Knochen starr mit `m` bewegen.
static func rigid(globals: Array[Transform3D], m: Transform3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for g in globals:
		out.append(m * g)
	return out


## Den Teilbaum unter `bone` um eine Achse durch den Knochenursprung drehen.
static func rotate_subtree(skeleton: Skeleton3D, globals: Array[Transform3D], bone: String, axis: Vector3, angle: float) -> void:
	var root := skeleton.find_bone(bone)
	if root < 0:
		return
	var pivot := globals[root].origin
	var m := Transform3D(Basis(axis, angle), Vector3.ZERO)
	for i in globals.size():
		var j := i
		var inside := false
		while j >= 0:
			if j == root:
				inside = true
				break
			j = skeleton.get_bone_parent(j)
		if inside:
			var g := globals[i]
			g.origin = pivot + m.basis * (g.origin - pivot)
			g.basis = m.basis * g.basis
			globals[i] = g


## Hüfte auf (0, y, 0) schieben (Figur dreht sich um die Hüfte, kein Rutschen beim Aufstehen).
static func pin_hips(skeleton: Skeleton3D, globals: Array[Transform3D], y: float) -> Array[Transform3D]:
	var h := globals[skeleton.find_bone("DEF-hips")].origin
	return rigid(globals, Transform3D(Basis.IDENTITY, Vector3(-h.x, y - h.y, -h.z)))


static var _key_cache: Dictionary = {}


## Schlüsselposen (lokale Posen) einer Person aus ihren Animationen. Liegen: Idle, flach gedreht.
## Leistung (20.12.2026): Alle Figuren teilen Skelett und Animationen, die Posen sind darum je Skelett und Bibliothek nur einmal
## gerechnet (vorher bei jedem Sturz neu, mit Zehntausenden Abfragen der Elternknochen: Ruckler beim Schießen in eine Menge).
## Die Posen werden nur gelesen (PoseBlend, CrawlPose rechnen auf Kopien).
static func key_poses(skeleton: Skeleton3D, player: AnimationPlayer) -> Dictionary:
	var idle_anim := player.get_animation("Idle")
	var hips := skeleton.find_bone("DEF-hips")
	var key := "%d:%d:%d:%s" % [skeleton.get_bone_count(), idle_anim.get_instance_id(),
			player.get_animation("Crouch_Idle").get_instance_id(), str(skeleton.get_bone_rest(maxi(hips, 0)).origin)]
	if _key_cache.has(key):
		return _key_cache[key]
	var keys := _build_key_poses(skeleton, player)
	_key_cache[key] = keys
	return keys


static func _build_key_poses(skeleton: Skeleton3D, player: AnimationPlayer) -> Dictionary:
	var idle_l := sample(skeleton, player.get_animation("Idle"), 0.0)
	var crouch_l := sample(skeleton, player.get_animation("Crouch_Idle"), 0.0)
	var idle := to_globals(skeleton, idle_l)
	# Für Liegen und Sitzen: Beine gestreckt wie in der Ruhelage (die Idle-Pose hat einen Fuß vor dem anderen)
	var straight := idle_l.duplicate()
	for i in straight.size():
		var n := skeleton.get_bone_name(i)
		if n.begins_with("DEF-thigh") or n.begins_with("DEF-shin") or n.begins_with("DEF-foot") or n.begins_with("DEF-toe"):
			straight[i].basis = skeleton.get_bone_rest(i).basis
	var base := to_globals(skeleton, straight)
	var crouch := to_globals(skeleton, crouch_l)
	var keys := {}
	# Auf dem Rücken: Kopf nach -Z, Gesicht nach oben; Arme leicht vom Körper
	var back := rigid(base, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-90.0)), Vector3.ZERO))
	rotate_subtree(skeleton, back, "DEF-upper_arm.L", Vector3.UP, deg_to_rad(-12.0))
	rotate_subtree(skeleton, back, "DEF-upper_arm.R", Vector3.UP, deg_to_rad(12.0))
	keys["back"] = to_locals(skeleton, pin_hips(skeleton, back, LYING_HIPS_BACK))
	# Auf dem Bauch: Kopf nach +Z, Gesicht nach unten, Arme neben dem Kopf leicht angewinkelt
	var belly := rigid(base, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3.ZERO))
	rotate_subtree(skeleton, belly, "DEF-upper_arm.L", Vector3.UP, deg_to_rad(14.0))
	rotate_subtree(skeleton, belly, "DEF-upper_arm.R", Vector3.UP, deg_to_rad(-14.0))
	for foot in ["DEF-foot.L", "DEF-foot.R"]:
		rotate_subtree(skeleton, belly, foot, Vector3.RIGHT, deg_to_rad(66.0))      # Fußrücken auf dem Boden, sonst stecken die Spitzen darin
	keys["belly"] = to_locals(skeleton, pin_hips(skeleton, belly, LYING_HIPS_BELLY))
	# Sitzen: Beine nach vorn gestreckt, Oberkörper aufrecht
	var sit := base.duplicate()
	rotate_subtree(skeleton, sit, "DEF-thigh.L", Vector3.RIGHT, deg_to_rad(-90.0))
	rotate_subtree(skeleton, sit, "DEF-thigh.R", Vector3.RIGHT, deg_to_rad(-90.0))
	keys["sit"] = to_locals(skeleton, pin_hips(skeleton, sit, SIT_HIPS))
	# Hocke
	var cr := pin_hips(skeleton, crouch, crouch[skeleton.find_bone("DEF-hips")].origin.y)
	keys["crouch"] = to_locals(skeleton, cr)
	# Hocke nach vorn gebeugt, Arme hängen (vom Bauch her aufstehen)
	var lean := cr.duplicate()
	rotate_subtree(skeleton, lean, "DEF-spine.001", Vector3.RIGHT, deg_to_rad(62.0))
	rotate_subtree(skeleton, lean, "DEF-upper_arm.L", Vector3.RIGHT, deg_to_rad(-62.0))
	rotate_subtree(skeleton, lean, "DEF-upper_arm.R", Vector3.RIGHT, deg_to_rad(-62.0))
	keys["lean"] = to_locals(skeleton, lean)
	keys["stand"] = to_locals(skeleton, pin_hips(skeleton, idle, idle[skeleton.find_bone("DEF-hips")].origin.y))
	return keys


## Abfolge fürs Aufstehen: Liste von [Zeit, Pose]; `face_up` = vom Rücken, sonst vom Bauch.
static func get_up_sequence(keys: Dictionary, face_up: bool) -> Array:
	if face_up:
		return [[0.0, keys["back"]], [0.55, keys["sit"]], [0.7, keys["sit"]], [1.25, keys["crouch"]], [1.8, keys["stand"]]]
	return [[0.0, keys["belly"]], [0.6, keys["lean"]], [0.75, keys["lean"]], [1.2, keys["crouch"]], [1.75, keys["stand"]]]


static func smooth01(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## Pose der Abfolge zum Zeitpunkt t (Drehungen: slerp, Orte: lerp).
static func eval(seq: Array, t: float) -> Array[Transform3D]:
	var n := seq.size()
	if t <= float(seq[0][0]):
		return seq[0][1]
	if t >= float(seq[n - 1][0]):
		return seq[n - 1][1]
	var i := 0
	while i < n - 2 and t > float(seq[i + 1][0]):
		i += 1
	var a: Array = seq[i][1]
	var b: Array = seq[i + 1][1]
	var k := smooth01((t - float(seq[i][0])) / (float(seq[i + 1][0]) - float(seq[i][0])))
	var out: Array[Transform3D] = []
	out.resize(a.size())
	for j in a.size():
		var ta: Transform3D = a[j]
		var tb: Transform3D = b[j]
		out[j] = Transform3D(Basis(ta.basis.get_rotation_quaternion().slerp(tb.basis.get_rotation_quaternion(), k)), ta.origin.lerp(tb.origin, k))
	return out

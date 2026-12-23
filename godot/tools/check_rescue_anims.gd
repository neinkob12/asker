extends SceneTree
## Prüfung der Bewegungen für Rettungsdienst und Feuerwehr (assets/characters/people/rescue.res, gebaut mit tools/build_rescue_anims.py):
## Standfuß rutscht nicht, nichts unter dem Boden (Knie dürfen aufliegen), Schleifen ohne Sprung, kein Ruck, Knie und Ellbogen in menschlichen
## Grenzen, Knien und Heben passen aneinander, jede Quelle steht unter „Mitwirkende“ und in der Lizenzliste.
## godot --headless --path godot --script res://tools/check_rescue_anims.gd   (`-- --tabelle` zeigt Momente und Höhen je Clip)

const PATH := "res://assets/characters/people/rescue.res"
const SLIDE_MAX := 0.05
const SLIDE_SMALL := 0.04                # m/s
const ON_FLOOR := 0.02
const SOURCES := {"andy": "https://zenodo.org/records/3254403", "shoes": "https://zenodo.org/records/1472122", "": "https://zenodo.org/records/8127870"}
const KNEE_MAX := 160.0
const ELBOW_MAX := 155.0

var checks := 0
var errors := 0
var table := false
var sk: Skeleton3D
var ids := {}
var root_y := 0


func ok(cond: bool, what: String, detail := "") -> void:
	checks += 1
	if not cond:
		errors += 1
		print("  FEHLER %s %s" % [what, detail])


func _initialize() -> void:
	table = "--tabelle" in OS.get_cmdline_user_args()
	await process_frame
	var lib: AnimationLibrary = load(PATH)
	var look := PersonLook.roll(104, "civil")
	look["scale"] = 1.0
	var p := PersonModel.instance(look)
	root.add_child(p)
	sk = p.find_child("Skeleton3D", true, false)
	for b in ["thigh", "shin", "foot", "toe", "upper_arm", "forearm", "hand"]:
		for s in ["L", "R"]:
			ids[b + s] = sk.find_bone("DEF-%s.%s" % [b, s])
	root_y = sk.find_bone("DEF-hips")
	for n in lib.get_animation_list():
		_clip(lib, n)
	_fits(lib)
	_credits(lib)
	p.free()
	print("%d Prüfungen, %d Fehler" % [checks, errors])
	quit(1 if errors > 0 else 0)


func _pose(a: Animation, t: float) -> Array[Transform3D]:
	return PoseLib.to_globals(sk, PoseLib.sample(sk, a, t))


## Ballen und Ferse (Skelettraum)
func _sole(g: Array[Transform3D], s: String) -> Array:
	var rest := sk.get_bone_global_rest(ids["foot" + s])
	return [g[ids["toe" + s]].origin, g[ids["foot" + s]] * (rest.affine_inverse() * Vector3(rest.origin.x, 0.015, rest.origin.z - 0.045))]


func _bend(g: Array[Transform3D], a: String, b: String, c: String, s: String) -> float:
	return rad_to_deg((g[ids[b + s]].origin - g[ids[a + s]].origin).angle_to(g[ids[c + s]].origin - g[ids[b + s]].origin))


func _gap(a: Array[Transform3D], b: Array[Transform3D]) -> float:
	var m := 0.0
	for i in a.size():
		m = maxf(m, rad_to_deg(a[i].basis.get_rotation_quaternion().angle_to(b[i].basis.get_rotation_quaternion())))
	return m


func _clip(lib: AnimationLibrary, n: String) -> void:
	var a := lib.get_animation(n)
	var stride := float((lib.get_meta("stride") as Dictionary).get(n, 0.0))
	var travel: PackedVector3Array = (lib.get_meta("travel") as Dictionary).get(n, PackedVector3Array())
	var looped := a.loop_mode == Animation.LOOP_LINEAR
	var dir := Vector3(0, 0, -1 if n == "Pull_Walk" else 1)
	var frames := int(round(a.length * 30.0))                     # an den gebackenen Bildern messen: dazwischen kürzt die gerade Verbindung ab
	var last := {}
	var low := 9.0
	var low_bone := ""
	var knee := 0.0
	var elbow := 0.0
	var jump := 0.0
	var slide := 0.0
	var count := 0
	var worst := 0.0
	var prev: Array[Transform3D] = []
	var hips := Vector2(9, 0)
	var hand_low := [9.0, 0.0, ""]
	var hand_high := [0.0, 0.0, ""]
	var knee_down := -1.0
	var knee_up := -1.0
	for i in frames + (1 if looped else 0):
		var t := i / 30.0
		var g := _pose(a, fposmod(t, a.length) if looped else t)
		var m := Transform3D.IDENTITY
		if stride > 0.0:
			m.origin = dir * stride * t
		elif not travel.is_empty():
			var w: Vector3 = travel[mini(i, travel.size() - 1)]
			m = Transform3D(Basis(Vector3.UP, w.z), Vector3(w.x, 0, w.y))
		for k in g.size():
			if g[k].origin.y < low:
				low = g[k].origin.y
				low_bone = sk.get_bone_name(k)
		hips = Vector2(minf(hips.x, g[root_y].origin.y), maxf(hips.y, g[root_y].origin.y))
		var least := 9.0
		var down_knee := false
		for s in ["L", "R"]:
			var pts := _sole(g, s)
			var w := 0 if (pts[0] as Vector3).y < (pts[1] as Vector3).y else 1
			var q: Vector3 = m * (pts[w] as Vector3)
			low = minf(low, q.y)
			var down := q.y < ON_FLOOR
			if down and last.has(s) and last[s][1] == w and last[s][2]:
				least = minf(least, Vector2(q.x - last[s][0].x, q.z - last[s][0].z).length() * 30.0)
			last[s] = [q, w, down]
			knee = maxf(knee, _bend(g, "thigh", "shin", "foot", s))
			elbow = maxf(elbow, _bend(g, "upper_arm", "forearm", "hand", s))
			down_knee = down_knee or g[ids["shin" + s]].origin.y < 0.10
			var h := g[ids["hand" + s]].origin.y
			if h < hand_low[0]:
				hand_low = [h, t, s]
			if h > hand_high[0]:
				hand_high = [h, t, s]
		if down_knee:
			knee_down = t if knee_down < 0.0 else knee_down
			knee_up = t
		if least < 9.0:
			slide += least
			worst = maxf(worst, least)
			count += 1
		if not prev.is_empty():
			var d := _gap(prev, g)
			if looped and i == frames:
				ok(d < maxf(jump * 1.15, 3.0), n + ": Schleife ohne Sprung", "(%.1f°, sonst höchstens %.1f°)" % [d, jump])
			else:
				jump = maxf(jump, d)
		prev = g
	var v := slide / maxf(count, 1)
	ok(count > 0, n + ": ein Fuß steht am Boden")
	ok(v < SLIDE_SMALL or (stride > 0.0 and v <= stride * SLIDE_MAX), n + ": Standfuß rutscht nicht", "(%.0f mm/s)" % (v * 1000))
	ok(low > -0.012, n + ": nichts unter dem Boden", "(%s %.1f cm)" % [low_bone, low * 100])
	ok(knee < KNEE_MAX, n + ": Knie", "(%.0f°)" % knee)
	ok(elbow < ELBOW_MAX, n + ": Ellbogen", "(%.0f°)" % elbow)
	ok(jump < 30.0, n + ": kein Ruck", "(%.1f° in einem Bild)" % jump)
	if stride > 0.0:
		ok(looped and absf(a.length - roundf(a.length)) < 0.001, n + ": ganze Sekunden, Schleife")
	if not travel.is_empty():
		ok(absi(travel.size() - frames) <= 1, n + ": Weg hat ein Bild je 1/30 s")
	if table:
		print("  %-13s %.2f s %s  Hüfte %.2f–%.2f  rutscht %2.0f mm/s  Knie %3.0f° Ellbogen %3.0f° Ruck %4.1f°  Hand tief %.2f m bei %.2f s (%s), hoch %.2f m bei %.2f s (%s)%s%s%s" % [
			n, a.length, "Schleife" if looped else "einmal  ", hips.x, hips.y, v * 1000, knee, elbow, jump, hand_low[0], hand_low[1], hand_low[2], hand_high[0], hand_high[1], hand_high[2],
			"  stride %.2f" % stride if stride > 0.0 else "", "  Weg %.2f/%.2f m" % [travel[-1].x, travel[-1].y] if not travel.is_empty() else "",
			"  Knie am Boden %.2f–%.2f s" % [knee_down, knee_up] if knee_down >= 0.0 else ""])


## Übergänge: Hüfthöhe und Haltung am Ende des einen und am Anfang des nächsten Clips
func _fits(lib: AnimationLibrary) -> void:
	for pair in [["Kneel_Down", "Kneel_Idle"], ["Kneel_Idle", "Kneel_Up"], ["Kneel_Idle", "Kneel_Work"], ["Lift_Down", "Lift_Up"]]:
		var a := lib.get_animation(pair[0])
		var g := _pose(a, a.length)
		var h := _pose(lib.get_animation(pair[1]), 0.0)
		var d := g[root_y].origin - h[root_y].origin
		var foot := 0.0
		for s in ["L", "R"]:
			foot = maxf(foot, (g[ids["foot" + s]].origin - h[ids["foot" + s]].origin).length())
		ok(d.length() < 0.12 and foot < 0.16, "%s → %s passen aneinander" % pair, "(Hüfte %.1f cm, Fuß %.1f cm)" % [d.length() * 100, foot * 100])
		if table:
			print("  %s → %s: Hüfte %.1f cm, Fuß %.1f cm, größter Winkel %.0f°" % [pair[0], pair[1], d.length() * 100, foot * 100, _gap(g, h)])


func _credits(lib: AnimationLibrary) -> void:
	var page := Credits.build()
	var links := []
	for b in page.find_children("*", "LinkButton", true, false):
		links.append((b as LinkButton).uri)
	page.free()
	var list := FileAccess.get_file_as_string("res://assets/LIZENZ.md")
	ok("rescue.res" in list, "LIZENZ.md nennt rescue.res")
	var src: Dictionary = lib.get_meta("source")
	for n in lib.get_animation_list():
		var kind := String(src.get(n, "")).get_slice("_", 0)
		var url: String = SOURCES[kind if SOURCES.has(kind) else ""]
		ok(src.has(n) and url in links and url.trim_prefix("https://") in list, "%s: Quelle genannt (%s)" % [n, src.get(n, "")])

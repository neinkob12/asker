extends SceneTree
## Prüfung der aufgenommenen Bewegungen (Auftrag 59, assets/characters/people/mocap.res) und ihres Schalters `--anim=alt`:
## 1. Gangarten: Standfuß rutscht höchstens 5 % des Tempos, kein Sprung an der Schleife, Füße auf dem Boden, Beginn mit dem Auftritt
##    links, ganze Sekunden je Doppelschritt, Knie und Handgelenke in menschlichen Grenzen.
## 2. Stände und einmalige Bewegungen: Naht, Füße fest, Weg passt.
## 3. Stilwahl und Schalter: aus = alles wie bisher; an = Passanten gehen mit den neuen Clips, Füße rutschen im Betrieb nicht.
## godot --headless --path godot --script res://tools/check_mocap.gd   (mit `-- --tabelle` alle Messwerte je Clip)

const SLIDE_MAX := 0.05
const SLIDE_SMALL := 0.04                # m/s: darunter sieht es auch bei winzigen Schritten (alte Leute) niemand
const ON_FLOOR := 0.02                   # die Messpunkte liegen bei aufgesetzter Sohle 15 mm hoch: bis 5 mm darüber steht der Fuß
const DIRS := {"Back": Vector3(0, 0, -1), "Side": Vector3(1, 0, 0)}

var checks := 0
var errors := 0
var table := false
var sk: Skeleton3D
var ap: AnimationPlayer
var ids := {}


func ok(cond: bool, what: String, detail := "") -> void:
	checks += 1
	if not cond:
		errors += 1
	if not cond or table or detail != "":
		print("  %s %s %s" % ["ok  " if cond else "FEHLER", what, detail])


func _initialize() -> void:
	table = "--tabelle" in OS.get_cmdline_user_args()
	await process_frame
	var lib: AnimationLibrary = load(MocapStyle.PATH)
	var look := PersonLook.roll(104, "civil")
	look["scale"] = 1.0
	var p := PersonModel.instance(look)
	root.add_child(p)
	sk = p.find_child("Skeleton3D", true, false)
	ap = p.find_child("AnimationPlayer", true, false)
	for b in ["thigh", "shin", "foot", "toe", "upper_arm", "forearm", "hand"]:
		for s in ["L", "R"]:
			ids[b + s] = sk.find_bone("DEF-%s.%s" % [b, s])
	_gaits(lib)
	_others(lib)
	p.free()
	_styles(lib)
	_credits(lib)
	await _in_game()
	print("%d Prüfungen, %d Fehler" % [checks, errors])
	quit(1 if errors > 0 else 0)


func _pose(a: Animation, t: float) -> Array[Transform3D]:
	return PoseLib.to_globals(sk, PoseLib.sample(sk, a, t))


## Jede Quelle, die eine Nennung verlangt, steht unter „Mitwirkende“ und in der Lizenzliste
func _credits(lib: AnimationLibrary) -> void:
	print("== Mitwirkende")
	var page := Credits.build()
	var shown := ""
	for l in page.find_children("*", "Label", true, false):
		shown += (l as Label).text + "\n"
	var links := []
	for b in page.find_children("*", "LinkButton", true, false):
		links.append((b as LinkButton).uri)
	page.free()
	var list := FileAccess.get_file_as_string("res://assets/LIZENZ.md")
	for g in Credits.GROUPS:
		for e in g[1]:
			if e["must"]:
				ok(e["what"] in shown and e["by"] in shown and e["src"] in links and e["lic"][1] in links, "%s: Name, Quelle und Lizenz stehen auf der Seite" % e["what"])
	for t in ["100STYLE Dataset, Ian Mason, CC BY 4.0", "Environment-aware Motion Matching", "Constructing predictive models of human running", "OpenStreetMap", "Barlow", "Bearbeitet"]:
		ok(t in list, "LIZENZ.md nennt „%s“" % t)
	ok("angepasst" in shown, "die Seite sagt, dass die Bewegungen angepasst wurden")
	for n in lib.get_animation_list():
		var src := String((lib.get_meta("source") as Dictionary).get(n, ""))
		ok(src.begins_with("emm_") or src.begins_with("run_") or src.begins_with("UAL2/") or src.get_slice("_", 1) in ["FW", "FR", "BW", "SW", "SR", "ID"], "%s: Quelle bekannt (%s)" % [n, src])


## Ballen und Ferse (Skelettraum)
func _sole(g: Array[Transform3D], s: String) -> Array:
	var rest := sk.get_bone_global_rest(ids["foot" + s])
	return [g[ids["toe" + s]].origin, g[ids["foot" + s]] * (rest.affine_inverse() * Vector3(rest.origin.x, 0.015, rest.origin.z - 0.045))]


## Größter Winkel zwischen zwei Posen (Grad) über alle Knochen
func _gap(a: Array[Transform3D], b: Array[Transform3D]) -> float:
	var m := 0.0
	for i in a.size():
		m = maxf(m, rad_to_deg(a[i].basis.get_rotation_quaternion().angle_to(b[i].basis.get_rotation_quaternion())))
	return m


func _gaits(lib: AnimationLibrary) -> void:
	print("== Gangarten")
	var strides: Dictionary = lib.get_meta("stride")
	var worst := 0.0
	var worst_name := ""
	for n in strides:
		var a := lib.get_animation(n)
		var stride := float(strides[n])
		var dir: Vector3 = DIRS.get(String(n).get_slice("_", 0).trim_suffix("Run"), Vector3(0, 0, 1))
		if String(n).ends_with("_R") and dir.x != 0.0:
			dir = -dir
		var steps := int(round(a.length * 60.0))
		var last := {}
		var slide := 0.0
		var count := 0
		var low := 9.0
		var knee := 0.0
		var wrist := 0.0
		var jump := 0.0
		var prev: Array[Transform3D] = []
		for i in steps + 1:
			var g := _pose(a, fposmod(i / 60.0, a.length))
			var least := 9.0
			for s in ["L", "R"]:
				var pts := _sole(g, s)
				var w := 0 if (pts[0] as Vector3).y < (pts[1] as Vector3).y else 1
				var q: Vector3 = pts[w] + dir * stride * (i / 60.0)
				low = minf(low, (pts[w] as Vector3).y)
				var down := (pts[w] as Vector3).y < ON_FLOOR
				if down and last.has(s) and last[s][1] == w and last[s][2]:
					var d: Vector3 = q - last[s][0]
					d.y = 0.0
					least = minf(least, d.length() * 60.0)
				last[s] = [q, w, down]
				var th := g[ids["shin" + s]].origin - g[ids["thigh" + s]].origin
				var sh := g[ids["foot" + s]].origin - g[ids["shin" + s]].origin
				knee = maxf(knee, rad_to_deg(th.angle_to(sh)))
				wrist = maxf(wrist, rad_to_deg((g[ids["forearm" + s]].basis.orthonormalized() * Vector3.UP).angle_to(g[ids["hand" + s]].basis.orthonormalized() * Vector3.UP)))
			if least < 9.0:
				slide += least
				count += 1
			if not prev.is_empty():
				var d := _gap(prev, g)
				if i == steps:
					ok(d < maxf(jump * 1.15, 6.0), n + ": kein Sprung an der Schleife", "" if d < maxf(jump * 1.15, 6.0) else "(%.1f°, sonst höchstens %.1f°)" % [d, jump])
				else:
					jump = maxf(jump, d)
			prev = g
		var part := slide / maxf(count, 1) / stride
		if part > worst:
			worst = part
			worst_name = n
		var g0 := _pose(a, 0.0)
		var lead := (_sole(g0, "L")[1] as Vector3).dot(dir) - (_sole(g0, "R")[1] as Vector3).dot(dir)
		ok(part <= SLIDE_MAX or part * stride < SLIDE_SMALL, n + ": Standfuß rutscht nicht", "(%.1f %%)" % (part * 100) if table or (part > SLIDE_MAX and part * stride >= SLIDE_SMALL) else "")
		ok(low > -0.012 and low < 0.03, n + ": Füße auf dem Boden", "(%.1f cm)" % (low * 100) if low <= -0.012 or low >= 0.03 or table else "")
		ok(absf(a.length - roundf(a.length)) < 0.001 and a.loop_mode == Animation.LOOP_LINEAR, n + ": ganze Sekunden, Schleife")
		ok(lead > 0.0 or dir.x < 0.0, n + ": beginnt mit dem Auftritt links")
		ok(knee < 135.0, n + ": Knie", "" if knee < 135.0 else "(%.0f°)" % knee)
		ok(wrist < 80.0, n + ": Handgelenk", "" if wrist < 80.0 else "(%.0f°)" % wrist)
	print("  %d Gangarten, größtes Rutschen %.1f %% (%s)" % [strides.size(), worst * 100, worst_name])


func _others(lib: AnimationLibrary) -> void:
	print("== Stehen und Einmaliges")
	var travel: Dictionary = lib.get_meta("travel")
	var strides: Dictionary = lib.get_meta("stride")
	for n in lib.get_animation_list():
		if strides.has(n):
			continue
		var a := lib.get_animation(n)
		var low := 9.0
		for i in 25:
			var g := _pose(a, a.length * i / 24.0)
			for t in g:
				low = minf(low, t.origin.y)
		ok(low > (-0.08 if n == "Hit_Knockback" else -0.06), String(n) + ": nichts unter dem Boden", "" if low > -0.06 else "(%.1f cm)" % (low * 100))
		if a.loop_mode == Animation.LOOP_LINEAR:
			var d := _gap(_pose(a, a.length - 1.0 / 60.0), _pose(a, 0.0))
			ok(d < 6.0, String(n) + ": Schleife schließt", "" if d < 6.0 else "(%.1f°)" % d)
		if travel.has(n):
			var tr: PackedVector3Array = travel[n]
			ok(absi(tr.size() - int(round(a.length * 30.0))) <= 1, String(n) + ": Weg hat ein Bild je 1/30 s")
			# Standfuß in der Welt: mit dem Weg zusammen darf er nicht rutschen
			var slide := 0.0
			var c := 0
			var last := {}
			for i in tr.size():
				var m := Transform3D(Basis(Vector3.UP, tr[i].z), Vector3(tr[i].x, 0, tr[i].y))
				var g := _pose(a, minf(i / 30.0, a.length))
				var least := 9.0
				for s in ["L", "R"]:
					var pts := _sole(g, s)
					var w := 0 if (pts[0] as Vector3).y < (pts[1] as Vector3).y else 1
					var q: Vector3 = m * (pts[w] as Vector3)
					var down := q.y < ON_FLOOR
					if down and last.has(s) and last[s][1] == w and last[s][2]:
						least = minf(least, Vector2(q.x - last[s][0].x, q.z - last[s][0].z).length() * 30.0)
					last[s] = [q, w, down]
				if least < 9.0:
					slide += least
					c += 1
			var v := slide / maxf(c, 1)
			ok(v < 0.06, String(n) + ": Standfuß bleibt stehen", "(%.0f mm/s)" % (v * 1000) if v >= 0.06 or table else "")


func _styles(lib: AnimationLibrary) -> void:
	print("== Stilwahl")
	var strides: Dictionary = lib.get_meta("stride")
	for k in MocapStyle.WALKS:
		ok(strides.has(k) and lib.has_animation(MocapStyle.WALKS[k][3]), k + ": Clip und Stand vorhanden")
	for k in MocapStyle.JOGS + MocapStyle.RUNS + [MocapStyle.HEAVY, "Jog_Heavyset"]:
		ok(strides.has(k), k + ": vorhanden")
	var seen := {}
	var bad := 0
	for i in 400:
		var look := PersonLook.roll(i, "civil")
		var m := MocapStyle.of(look)
		seen[m["clips"]["walk"]] = int(seen.get(m["clips"]["walk"], 0)) + 1
		if String(look.get("carry", "")) != "" and String(m["clips"]["walk"]).get_slice("/", 1) in MocapStyle.HANDS_FREE:
			bad += 1
		if m["clips"].hash() != (MocapStyle.of(look)["clips"] as Dictionary).hash():
			bad += 1
	ok(seen.size() >= 15, "viele Gangstile auf der Straße", "(%d unter 400 Leuten)" % seen.size())
	ok(bad == 0, "fest aus dem Aussehen, Hände frei nur ohne Tüte", "(%d Fehler)" % bad)


func _ped(seed_value: int, at: Vector3) -> Node:
	var p = (load("res://scripts/pedestrian.gd") as GDScript).new()
	p.setup(seed_value)
	p.position = at
	root.add_child(p)
	p.curious = false
	return p


func _in_game() -> void:
	print("== Im Betrieb")
	ok(MocapStyle.enabled() != ("--anim=alt" in OS.get_cmdline_user_args()), "Schalter: neu ist Standard, --anim=alt schaltet zurück")
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(400, 1, 400)
	cs.shape = bs
	cs.position.y = -0.5
	body.add_child(cs)
	root.add_child(body)
	var reg := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-190, 0, -190), Vector3(-190, 0, 190), Vector3(190, 0, 190), Vector3(190, 0, -190)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	reg.navigation_mesh = nm
	root.add_child(reg)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 6, -40)
	root.add_child(cam)
	cam.rotation.y = PI
	cam.current = true
	MocapStyle.force(false)
	var before = _ped(104, Vector3(-30, 0.02, 0))
	ok(before.motion.clips["walk"] == "Walk" and before.motion.mocap_speed == 0.0 and not before.anim_player.has_animation_library("mocap"), "aus: Clips aus gaits.res")
	MocapStyle.force(true)
	var speeds := [1.2, 1.2, 1.2, 2.6, 2.6, 4.6, 4.6, 4.6]
	var peds := []
	for i in speeds.size():
		peds.append(_ped(200 + i, Vector3(i * 2.0, 0.02, -60)))
	for i in 3:
		await physics_frame
	for i in peds.size():
		ok(String(peds[i].motion.clips["walk"]).begins_with("mocap/"), "an: Person %d geht mit %s" % [200 + i, peds[i].motion.clips["walk"]])
		peds[i].walk_path(PackedVector3Array([Vector3(i * 2.0, 0, 160)]), speeds[i] if not peds[i].motion.old else MocapStyle.WALK * float(peds[i].walk_factor))
	for i in 100:
		await physics_frame
		await process_frame
	# Läufer und Geher getrennt: Neben den Gehern wäre der Läufer bald so fern, dass er absichtlich gröber gerechnet wird
	var quick := peds.filter(func(p: Node3D) -> bool: return Vector2(p.velocity.x, p.velocity.z).length() > 3.0)
	var calm := peds.filter(func(p: Node3D) -> bool: return not quick.has(p))
	var parts := []
	parts.resize(peds.size())
	for group: Array in [quick, calm]:
		var got: Array = await _slide(group, cam, 120) if not group.is_empty() else []
		for i in got.size():
			parts[peds.find(group[i])] = got[i]
	for i in peds.size():
		var v: float = Vector2(peds[i].velocity.x, peds[i].velocity.z).length()
		var part: float = parts[i]
		# Zwischen den Gangarten wird gemischt: 9 % gelten hier (die gebauten Clips liegen in check_body bei derselben Grenze)
		ok(part < 0.09, "Person %d bei %.1f m/s: Füße rutschen kaum" % [200 + i, v], "(%.1f %%, Takt %.2f)" % [part * 100, peds[i].motion.cadence])
	# Übergänge: dieselben Leute werden schneller, vom Gehen bis zum Rennen, und bleiben auf Zwischentempi
	for sp in [2.1, 3.5, 4.4]:
		for i in peds.size():
			peds[i].walk_path(PackedVector3Array([Vector3(i * 2.0, 0, 185)]), sp)
		var change: Array = await _slide(peds, cam, 45)
		var steady: Array = await _slide(peds, cam, 45)
		print("  Wechsel auf %.1f m/s: beim Wechsel %s %%, danach %s %%" % [sp, _pct(change), _pct(steady)])
	# Flucht
	for p in peds:
		p.panic(p.global_position - Vector3(0, 0, 3))
	for i in 60:
		await physics_frame
		await process_frame
	var fl: Array = await _slide(peds, cam, 60)
	for i in peds.size():
		print("  Flucht %d: %.1f m/s, Takt %.2f, Haltung %s %.1f, rutscht %.0f %%" % [200 + i, peds[i].speed_now, peds[i].motion.cadence, peds[i].motion.panic_kind, peds[i].motion.panic, fl[i] * 100])
	MocapStyle.force(false)


## Kommt in jedem Bild als Letzter dran, nach Physik, Animation und allen Schichten am Skelett.
class Late extends Node:
	signal done

	func _init() -> void:
		process_priority = 100000

	func _process(_delta: float) -> void:
		done.emit()


## Kamera hinter allen: wer nicht im Bild ist, rechnet seltener
func _follow(peds: Array, cam: Camera3D) -> void:
	var back := 999.0
	for p in peds:
		back = minf(back, p.global_position.z)
	cam.global_position = Vector3(peds[0].global_position.x + 8, 2, back - 3.0)


## Misst über `frames` Physikschritte, wie schnell der tragende Fuß jeder Person über den Boden wandert: Anteil am Tempo
func _slide(peds: Array, cam: Camera3D, frames: int) -> Array:
	var way := []
	for p in peds:
		way.append(0.0)
	var steps := []
	var was := []
	for p in peds:
		was.append(p.global_position)
		steps.append(0)
	var last := []
	var sum := []
	var cnt := []
	var late := Late.new()                       # misst am Ende jedes Bildes, was wirklich gezeigt wird
	root.add_child(late)
	var seen := []                               # Fuß und Zehen, wie man sie sieht: nach allen Schichten (`PedFeet`), die Pose des Skeletts ist davor
	for i in peds.size():
		seen.append({})
		for n in ["DEF-foot.L", "DEF-foot.R", "DEF-toe.L", "DEF-toe.R"]:
			var h := BoneAttachment3D.new()
			h.bone_name = n
			peds[i].skeleton.add_child(h)
			seen[i][n] = h
		last.append({})
		sum.append(0.0)
		cnt.append(0)
	var warm := Engine.get_physics_frames() + 45
	while Engine.get_physics_frames() < warm:                # Kamera schon hinstellen: Die Füße hält erst fest, wer nah ist (Abstand wird alle 0,5 s gemessen)
		_follow(peds, cam)
		await late.done
	for i in peds.size():
		was[i] = peds[i].global_position if is_instance_valid(peds[i]) else was[i]
	var from := Engine.get_physics_frames()
	while Engine.get_physics_frames() < from + frames:       # Physikschritte zählen, nicht Bilder: ohne Bild laufen mehrere hundert je Sekunde
		_follow(peds, cam)
		await late.done
		for i in peds.size():
			var p = peds[i]
			if not is_instance_valid(p) or not is_instance_valid(p.skeleton):
				continue                              # gestürzt oder ausgetauscht
			var gone := Vector2(p.global_position.x - was[i].x, p.global_position.z - was[i].z).length()
			was[i] = p.global_position
			way[i] += gone
			steps[i] += 1 if gone > 0.0001 else 0      # ohne Kopfbremse zeichnet Godot auch Bilder ohne Physikschritt
			var k: Skeleton3D = p.skeleton
			var least := 9.0
			for s in ["L", "R"]:
				var fo := k.find_bone("DEF-foot." + s)
				var rest := k.get_bone_global_rest(fo)
				var pts := [(seen[i]["DEF-toe." + s] as Node3D).global_position,
						(seen[i]["DEF-foot." + s] as Node3D).global_transform * ((rest.affine_inverse() * Vector3(rest.origin.x, 0.015, rest.origin.z - 0.045)))]
				var w := 0 if pts[0].y < pts[1].y else 1
				var down: bool = pts[w].y < ON_FLOOR + 0.004
				if down and last[i].has(s) and last[i][s][1] == w and last[i][s][2]:
					least = minf(least, Vector2(pts[w].x - last[i][s][0].x, pts[w].z - last[i][s][0].z).length())
				last[i][s] = [pts[w], w, down]
			if least < 9.0 and gone > 0.0001:
				sum[i] += least
				cnt[i] += 1
	late.queue_free()
	var out := []
	for i in peds.size():
		out.append(sum[i] / maxf(cnt[i], 1) / maxf(way[i] / maxi(steps[i], 1), 0.001))
	return out


func _pct(a: Array) -> String:
	return ", ".join(a.map(func(x: float) -> String: return "%.0f" % (x * 100.0)))

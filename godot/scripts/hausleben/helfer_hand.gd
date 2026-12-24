class_name HelferHand
extends SkeletonModifier3D
## Die Hände der Leute, die vor den Läden arbeiten (Auftrag 69, docs/hausleben.md): Jede Arbeit legt zuerst das Ding in den Raum (Besen, Stange, Kiste),
## dann greifen die Hände danach (`LimbIK`), und der Oberkörper beugt und dreht sich mit. Alles im Raum der Figur: Ursprung am Boden, +Z nach vorn, +X zur linken Hand.
## Eine Arbeit ist ein Eintrag in `ACTS` und ein Zweig in `_plan`. Weiter als `RANGE` von der Kamera rechnet nichts.

const RANGE := 34.0
const FIG_RANGE := 60.0                  # wer am Fenster lehnt, muss auch von der anderen Straßenseite lehnen
## tool: Netz aus `HelferDing`, lean: Neigung (rad), feet: arbeitet auch im Gehen
const ACTS := {
	"sweep": {"tool": "besen", "lean": 0.24, "rate": 0.62},
	"wipe": {"tool": "", "lean": 0.05, "rate": 1.0},
	"crank": {"tool": "", "lean": 0.04, "rate": 1.0},
	"lift": {"tool": "", "lean": -0.05, "rate": 1.0},
	"push": {"tool": "", "lean": 0.22, "rate": 1.0},
	"water": {"tool": "kanne", "lean": 0.14, "rate": 1.0},
	"sign": {"tool": "", "lean": 0.06, "rate": 1.0},
	"point": {"tool": "", "lean": -0.03, "rate": 1.0},
	"wave": {"tool": "", "lean": 0.0, "rate": 1.0},
	"broom_walk": {"tool": "besen", "lean": 0.0, "rate": 1.0},
	# am Fenster und auf dem Balkon (`bewohner.gd`); `info`: "sill" Höhe der Bank oder des Geländers, "out" wie weit davor (m)
	"sill": {"tool": "", "lean": 0.42, "rate": 1.0},
	"sill_smoke": {"tool": "", "lean": 0.34, "rate": 1.0, "hold": "zigarette"},
	"sill_phone": {"tool": "", "lean": 0.24, "rate": 1.0, "hold": "telefon"},
	"sill_drink": {"tool": "", "lean": 0.22, "rate": 1.0, "hold": "tasse"},
	"sill_scold": {"tool": "", "lean": 0.40, "rate": 1.0},
	"sill_wave": {"tool": "", "lean": 0.32, "rate": 1.0},
	"shake": {"tool": "decke", "lean": 0.34, "rate": 1.0},
	"pour": {"tool": "eimer", "lean": 0.30, "rate": 1.0},
	"sill_water": {"tool": "kanne", "lean": 0.30, "rate": 1.0},
	"hang": {"tool": "", "lean": 1.25, "rate": 1.0},
}

var ped: Pedestrian                      # Leute vor dem Laden …
var fig: Node3D                          # … oder eine Figur ohne eigenen Körper (Bewohner)
var dist := 0.0                          # m bis zur Kamera (nur für `fig`)
var hold_thing: MeshInstance3D           # was die rechte Hand hält (Zigarette, Telefon, Tasse)
var act := ""
var t := 0.0
var weight := 0.0
var info := {}                           # je Arbeit: "wall" (m bis zur Scheibe), "grip" (Callable -> Welt), "size", "bottle"
var tool: MeshInstance3D
var cloth: MeshInstance3D
var bottle: MeshInstance3D
var strokes := 0                         # volle Züge (Besen, Tuch): der Takt für Staub und Klang
var err := 0.0                           # m: größter Abstand Hand–Ziel im letzten Bild (Prüfung)
var _shown_act := ""
var _lean := 0.0
var _twist := 0.0
var _h := {"L": {}, "R": {}}
var _curls := {}
var _ids := {}
var _want := {}
var _last_phase := 0.0


static func attach(p: Pedestrian) -> HelferHand:
	var h := HelferHand.new()
	h.name = "HelferHand"
	h.ped = p
	var sk := p.skeleton
	sk.add_child(h)
	var before := p.look_pose.get_index()
	if p.figure_life != null and p.figure_life.pose != null:
		before = maxi(before, (p.figure_life.pose as Node).get_index() + 1)
	sk.move_child(h, before)
	h._build(sk)
	return h


## Für eine bloße Figur (`PersonModel.instance`), die nur am Fenster oder auf dem Balkon steht.
static func attach_figure(figure: Node3D) -> HelferHand:
	var h := HelferHand.new()
	h.name = "HelferHand"
	h.fig = figure
	var sk := figure.find_child("Skeleton3D", true, false) as Skeleton3D
	sk.add_child(h)
	h._build(sk)
	return h


func _build(sk: Skeleton3D) -> void:
	var h := self
	h._curls = ClerkWork.finger_table(sk)
	h.tool = MeshInstance3D.new()
	h.tool.top_level = true
	h.tool.visible = false
	h.tool.visibility_range_end = 60.0
	h.add_child(h.tool)
	for side: String in ["R", "L"]:
		var hold := BoneAttachment3D.new()
		hold.bone_name = "DEF-hand." + side
		sk.add_child(hold)
		var mi := MeshInstance3D.new()
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hold.add_child(mi)
		if side == "R":
			mi.mesh = ClerkProps.mesh("cloth")
			mi.transform = ClerkProps.hold("cloth", -1.0)
			h.cloth = mi
			h.hold_thing = MeshInstance3D.new()
			h.hold_thing.visible = false
			h.hold_thing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hold.add_child(h.hold_thing)
		else:
			mi.mesh = HelferDing.mesh("flasche")
			mi.transform = Transform3D(Basis(Vector3(1, 0, 0), deg_to_rad(-90.0)), Vector3(0.036, 0.085, 0.0))
			h.bottle = mi


func begin(name_: String, with := {}) -> void:
	if act == name_:
		info = with
		return
	act = name_
	info = with
	t = 0.0
	strokes = 0
	_last_phase = 0.0
	if name_ != "":
		_shown_act = name_
		var kind := String(ACTS[name_]["tool"])
		tool.visible = kind != ""
		if kind != "":
			tool.mesh = HelferDing.mesh(kind)
		var thing := String(ACTS[name_].get("hold", ""))
		hold_thing.visible = thing != ""
		if thing != "":
			hold_thing.mesh = HelferDing.mesh(thing)
			hold_thing.transform = HelferDing.HOLD[thing]
		cloth.visible = name_ == "wipe"
		bottle.visible = name_ == "wipe"


## Alles aus der Hand: erschrocken, getroffen, fertig.
func drop() -> void:
	act = ""
	info = {}
	weight = 0.0
	tool.visible = false
	cloth.visible = false
	bottle.visible = false
	hold_thing.visible = false
	_h = {"L": {}, "R": {}}
	_lean = 0.0
	_twist = 0.0


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if (ped == null and fig == null) or sk == null or (act == "" and weight <= 0.0):
		return
	delta = minf(delta, 0.1)
	t += delta
	weight = move_toward(weight, 1.0 if act != "" else 0.0, delta * 3.2)
	if weight <= 0.0:
		tool.visible = false
		cloth.visible = false
		bottle.visible = false
		hold_thing.visible = false
		_h = {"L": {}, "R": {}}
		return
	if (ped.cam_dist if ped != null else dist) > (RANGE if ped != null else FIG_RANGE):
		return
	var body: Transform3D
	if ped != null:
		ped.idle_var_target = 0.0
		ped.idle_var_timer = 2.0
		body = Transform3D(Basis(Vector3.UP, ped.look_yaw), ped.global_position)
	else:
		body = Transform3D(fig.global_basis.orthonormalized(), fig.global_position)
	_want = {}
	var twist := 0.0
	var tool_xf := _plan(_shown_act, body)
	if info.has("twist"):
		twist = info["twist"]
	var k := 1.0 - exp(-delta * 6.0)
	_lean = lerpf(_lean, float(ACTS[_shown_act]["lean"]) if act != "" else 0.0, k)
	_twist = lerpf(_twist, twist if act != "" else 0.0, k)
	for pair: Array in [["DEF-spine.001", 0.45], ["DEF-spine.002", 0.35], ["DEF-spine.003", 0.20]]:
		var i := _bone(sk, pair[0])
		var g := sk.get_bone_global_pose(i)
		g.basis = Basis(Vector3.UP, _twist * weight * float(pair[1])) * Basis(Vector3.RIGHT, _lean * weight * float(pair[1])) * g.basis
		sk.set_bone_global_pose(i, g)
	if fig != null:
		_gaze(sk, body, delta)
		if info.get("cut", false):                             # am Fenster steckten die Beine sonst in der Hauswand
			for leg: String in ["DEF-thigh.L", "DEF-thigh.R"]:
				sk.set_bone_pose_scale(_bone(sk, leg), Vector3.ONE * 0.01)
	if tool.visible:
		tool.global_transform = body * tool_xf
	var to_sk := sk.global_transform.affine_inverse() * body
	err = 0.0
	for s: String in _want:
		_arm(sk, s, to_sk, delta)


## Kopf zu `info["look"]` (Welt), höchstens so weit, wie ein Hals reicht. Ohne Ziel geradeaus.
var _yaw := 0.0
var _pitch := 0.0

func _gaze(sk: Skeleton3D, body: Transform3D, delta: float) -> void:
	var yaw := 0.0
	var pitch := 0.0
	var head := _bone(sk, "DEF-head")
	var eye := body.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(head).origin)
	if info.get("look") is Vector3 and act != "hang":
		var to := body.affine_inverse() * (info["look"] as Vector3) - eye
		yaw = clampf(atan2(to.x, maxf(to.z, 0.01)), -1.15, 1.15)
		pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.95, 0.5)
	var k := 1.0 - exp(-delta * 5.0)
	_yaw = lerpf(_yaw, yaw, k)
	_pitch = lerpf(_pitch, pitch + _lean, k)              # der Oberkörper ist schon vorgebeugt
	for pair: Array in [["DEF-neck", 0.4], ["DEF-head", 0.6]]:
		var i := _bone(sk, pair[0])
		var g := sk.get_bone_global_pose(i)
		var sh := float(pair[1]) * weight
		g.basis = Basis(Vector3.UP, _yaw * sh) * Basis(Vector3.RIGHT, -_pitch * sh) * g.basis
		sk.set_bone_global_pose(i, g)


func _arm(sk: Skeleton3D, s: String, to_sk: Transform3D, delta: float) -> void:
	var goal: Dictionary = _want[s]
	var sg := -1.0 if s == "R" else 1.0
	var h: Dictionary = _h[s]
	var at: Vector3 = to_sk * (goal["at"] as Vector3)
	var y := (to_sk.basis * (goal["y"] as Vector3)).normalized()
	var palm := (to_sk.basis * (goal["palm"] as Vector3)).normalized()
	if h.is_empty():
		h["y"] = y
		h["palm"] = palm
	var k := 1.0 - exp(-delta * 14.0)
	h["y"] = (h["y"] as Vector3).slerp(y, k).normalized()
	h["palm"] = (h["palm"] as Vector3).lerp(palm, k).normalized()
	var yy: Vector3 = h["y"]
	var px: Vector3 = h["palm"]
	var x := (px - yy * px.dot(yy)).normalized() * sg
	var turn := Basis(x, yy, x.cross(yy)).orthonormalized().get_rotation_quaternion()
	var hand := _bone(sk, "DEF-hand." + s)
	var w := weight * float(goal.get("w", 1.0))
	var got := LimbIK.reach(sk, _bone(sk, "DEF-upper_arm." + s), _bone(sk, "DEF-forearm." + s), hand, at, Vector3(sg * 0.8, -1.0, -0.3), w)
	if w > 0.99:
		err = maxf(err, got.distance_to(at))
	var g := sk.get_bone_global_pose(hand)
	var sc := g.basis.get_scale()
	g.basis = Basis(g.basis.orthonormalized().get_rotation_quaternion().slerp(turn, w)).scaled_local(sc)
	sk.set_bone_global_pose(hand, g)
	var fingers: Dictionary = _curls[String(goal["grip"]) + s]
	for b: int in fingers:
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(fingers[b], w))


## Faust um eine Stange: `p` Punkt auf der Achse, `axis` ihre Richtung, `fwd` wohin die Knöchel ungefähr zeigen.
func _fist(s: String, p: Vector3, axis: Vector3, fwd: Vector3) -> void:
	var y := (fwd - axis * fwd.dot(axis)).normalized()
	var palm := axis.cross(y) * (1.0 if s == "R" else -1.0)
	_want[s] = {"at": p - y * 0.088 - palm * 0.034, "y": y, "palm": palm, "grip": "fist"}


func _flat(s: String, at: Vector3, y: Vector3, palm: Vector3, grip := "flat", w := 1.0) -> void:
	_want[s] = {"at": at, "y": y, "palm": palm, "grip": grip, "w": w}


## Legt für diesen Augenblick das Werkzeug und beide Hände fest. Rückgabe: Lage des Werkzeugs im Raum der Figur.
func _plan(name_: String, body: Transform3D) -> Transform3D:
	info.erase("twist")
	match name_:
		"sweep":
			var p := t * TAU * float(ACTS["sweep"]["rate"])
			if p - _last_phase >= TAU:
				_last_phase += TAU
				strokes += 1
			var s := -cos(p)                              # −1 rechts … 1 links
			var up := maxf(0.0, -sin(p))                  # auf dem Rückweg hebt er den Besen an
			var foot := Vector3(0.40 * s + 0.05, 0.012 + 0.06 * up, 0.70 + 0.05 * sin(p))
			var dir := Vector3(-0.12 - 0.30 * s, 1.25, -0.44).normalized()
			info["twist"] = 0.22 * s
			var top := foot + dir * 1.42
			_fist("L", top - dir * 0.07, dir, Vector3(-0.5, 0.0, 1.0))
			_fist("R", top - dir * 0.40, dir, Vector3(0.35, 0.0, 1.0))
			return _along(foot, dir)
		"broom_walk":
			var dir2 := Vector3(-0.10, 1.0, 0.16).normalized()
			var foot2 := Vector3(-0.30, 0.20, 0.10)
			_fist("R", foot2 + dir2 * 0.62, dir2, Vector3(0.0, 0.0, 1.0))
			return _along(foot2, dir2)
		"wipe":
			var z := float(info.get("wall", 0.6))
			var spray := fmod(t, 9.0) < 1.5
			var u := t * 2.7
			if u - _last_phase >= TAU:
				_last_phase += TAU
				strokes += 1
			# in Bahnen von oben nach unten
			var at := Vector3(-0.10 + 0.34 * sin(u), 1.62 - 0.42 * pingpong(t * 0.10, 1.0) + 0.04 * cos(u * 2.0), z - 0.035)
			if spray:
				_flat("R", Vector3(-0.30, 1.12, 0.30), Vector3(0.2, 0.5, 1.0), Vector3(0.6, -0.6, 0.2), "soft")
				_fist("L", Vector3(0.10, 1.40, z - 0.26), Vector3.UP, Vector3(-0.1, 0.0, 1.0))
			else:
				_flat("R", at, Vector3(0.15 * cos(u), 1.0, 0.05), Vector3(0, 0, 1))
				_fist("L", Vector3(0.26, 1.02, 0.24), Vector3(0.1, 1.0, 0.1).normalized(), Vector3(-0.3, 0.0, 1.0))
			info["spray"] = spray
			info["at"] = at
			info["twist"] = 0.10 * sin(u)
		"crank":
			var grip: Callable = info.get("grip", Callable())
			if grip.is_valid():
				var inv := body.affine_inverse()
				var points: Array = grip.call()
				if points.size() == 2:
					_fist("R", inv * (points[0] as Vector3), Vector3.UP, Vector3(0.4, 0, 1))
					_fist("L", inv * (points[1] as Vector3), Vector3.UP, Vector3(-0.4, 0, 1))
		"lift":
			var size: Vector3 = info.get("size", Vector3(0.5, 0.5, 0.4))
			var half := minf(size.x * 0.5, 0.40)
			var y := float(info.get("y", 0.72)) + minf(size.y * 0.45, 0.36)
			for s2: String in ["L", "R"]:
				var sg := 1.0 if s2 == "L" else -1.0
				_flat(s2, Vector3(sg * (half + 0.035), y, float(info.get("z", 0.34)) - 0.08), Vector3(-sg * 0.15, 0.05, 1.0), Vector3(-sg, 0.25, 0.0), "claw")
		"push":
			var high := clampf(float((info.get("size", Vector3.ONE) as Vector3).y) + 0.02, 0.78, 1.12)
			for s3: String in ["L", "R"]:
				var sg3 := 1.0 if s3 == "L" else -1.0
				_flat(s3, Vector3(sg3 * 0.20, high, 0.40), Vector3(-sg3 * 0.1, 0.45, 1.0), Vector3(0, -0.8, 0.6), "claw")
		"water":
			var tip := smoothstep(0.3, 1.1, t) * (0.55 + 0.05 * sin(t * 1.7))
			var hold := Vector3(-0.12 + 0.12 * sin(t * 0.8), 1.00, 0.35)
			var turn := Basis(Vector3.RIGHT, tip)
			_fist("R", hold, turn * Vector3(0, 0, 1), Vector3(0.7, -0.6, 0.0))
			_flat("L", Vector3(0.18, 0.95, 0.26), Vector3(-0.6, 0.1, 0.8), Vector3(-0.5, 0.5, 0.0), "soft", 0.6)
			info["tip"] = tip
			return Transform3D(turn, hold)
		"sign":
			var z2 := float(info.get("wall", 0.6))
			_flat("R", Vector3(-0.05 + 0.05 * sin(t * 4.0), 1.46, z2 - 0.10), Vector3(0.1, 0.55, 1.0), Vector3(0.4, -0.5, 0.4), "pinch")
		"point":
			var wag := 0.10 * sin(t * 9.0) * smoothstep(0.4, 0.8, t)
			_flat("R", Vector3(-0.20 + wag, 1.42, 0.46), Vector3(0.1 + wag, 0.35, 1.0), Vector3(0.6, -0.6, 0.0), "point")
		"wave":
			_flat("R", Vector3(-0.34 + 0.07 * sin(t * 8.0), 1.62, 0.26), Vector3(0.35 * sin(t * 8.0), 1.0, 0.1), Vector3(0, 0, 1), "flat")
		_:
			return _plan_sill(name_)
	return Transform3D.IDENTITY


## Am Fenster: Bank oder Geländer in Höhe `sill`, `out` m vor der Figur.
func _plan_sill(name_: String) -> Transform3D:
	var y := float(info.get("sill", 0.94)) + 0.03
	var z := float(info.get("out", 0.32))
	var rest := func(s: String, dx := 0.0) -> void:         # Unterarm liegt auf, die Hand hängt locker nach innen
		var sg := 1.0 if s == "L" else -1.0
		_flat(s, Vector3(sg * (0.13 + dx), y + 0.015, z + 0.02), Vector3(-sg * 0.85, -0.05, 0.5), Vector3(0, -1, 0), "soft")
	match name_:
		"sill":
			rest.call("L")
			rest.call("R", 0.06 + 0.02 * sin(t * 0.4))
		"sill_smoke":
			rest.call("L")
			var u := fmod(t, 7.5)
			var up := smoothstep(0.6, 1.3, u) * (1.0 - smoothstep(2.6, 3.4, u))
			info["drag"] = u > 1.4 and u < 2.5
			info["blow"] = u > 3.2 and u < 4.3
			var mouth: Vector3 = _mouth()
			var low := Vector3(-0.24, y + 0.10, z + 0.10)
			var at := low.lerp(mouth + Vector3(-0.045, -0.10, 0.055), up)
			_flat("R", at, Vector3(0.35, 0.4 + 0.5 * up, 0.8 - 0.6 * up), Vector3(0.5, -0.4 + 0.2 * up, -0.7 * up), "pinch")
		"sill_phone":
			rest.call("L")
			_flat("R", _mouth() + Vector3(-0.115, -0.03, -0.055), Vector3(0.05, 0.95, 0.30), Vector3(1.0, 0.0, 0.1), "claw")
		"sill_drink":
			rest.call("L")
			var v := fmod(t, 9.0)
			var sip := smoothstep(1.0, 1.8, v) * (1.0 - smoothstep(3.0, 3.9, v))
			_fist("R", Vector3(-0.20, y + 0.07, z).lerp(_mouth() + Vector3(-0.02, -0.03, 0.10), sip), Vector3(0, 1, 0.25 - 0.9 * sip).normalized(), Vector3(0.75, 0.0, 0.6))
		"sill_scold":
			rest.call("L")
			var beat := absf(sin(t * 5.5)) * smoothstep(0.2, 0.6, t)
			_fist("R", Vector3(-0.27, y + 0.42 + 0.13 * beat, z + 0.12), Vector3(0.9, 0.1, 0.1).normalized(), Vector3(0.0, 0.9, 0.4))
		"sill_wave":
			rest.call("L")
			_flat("R", Vector3(-0.32 + 0.09 * sin(t * 8.0), y + 0.52, z + 0.08), Vector3(0.4 * sin(t * 8.0), 1.0, 0.1), Vector3(0, 0, 1), "flat")
		"shake":
			var beat2 := sin(t * 8.0)
			info["beat"] = beat2
			var h := y + 0.20 + 0.11 * beat2
			for s2: String in ["L", "R"]:
				var sg2 := 1.0 if s2 == "L" else -1.0
				_fist(s2, Vector3(sg2 * 0.27, h, z + 0.12), Vector3(1, 0, 0), Vector3(0, 0.1, 1.0))
			return Transform3D(Basis(Vector3.RIGHT, 0.35 * cos(t * 8.0)), Vector3(0, h, z + 0.12))
		"pour":
			var tip := smoothstep(0.7, 1.25, t) * 2.0
			info["tip"] = tip
			var at2 := Vector3(0, y + 0.16 + 0.10 * minf(tip, 1.0), z + 0.16)
			var turn := Basis(Vector3.RIGHT, tip)
			for s3: String in ["L", "R"]:
				var sg3 := 1.0 if s3 == "L" else -1.0
				_flat(s3, at2 + turn * Vector3(sg3 * 0.165, 0.10, -0.06), turn * Vector3(-sg3 * 0.1, 0.2, 1.0), Vector3(-sg3, 0, 0), "claw")
			return Transform3D(turn, at2 - turn * Vector3(0, 0.02, 0))
		"sill_water":
			rest.call("L")
			var tip2 := smoothstep(0.3, 1.1, t) * (0.6 + 0.06 * sin(t * 1.7))
			info["tip"] = tip2
			var hold := Vector3(-0.16 + 0.16 * sin(t * 0.8), y + 0.26, z + 0.02)
			var turn2 := Basis(Vector3.RIGHT, tip2)
			_fist("R", hold, turn2 * Vector3(0, 0, 1), Vector3(0.7, -0.6, 0.0))
			return Transform3D(turn2, hold)
		"hang":
			for s4: String in ["L", "R"]:
				var sg4 := 1.0 if s4 == "L" else -1.0
				_flat(s4, Vector3(sg4 * 0.20, y - 0.52, z + 0.14), Vector3(0, -1, 0.05), Vector3(0, 0, -1), "soft")
	return Transform3D.IDENTITY


## Der Mund im Raum der Figur (aus dem Bild davor).
func _mouth() -> Vector3:
	var sk := get_skeleton()
	var g := sk.get_bone_global_pose(_bone(sk, "DEF-head"))
	return Transform3D(fig.global_basis.orthonormalized(), fig.global_position).affine_inverse() * (sk.global_transform * (g * Vector3(0, 0.045, 0.105)))


func _along(foot: Vector3, dir: Vector3) -> Transform3D:
	var z := (Vector3(0, 0, 1) - dir * dir.z).normalized()
	return Transform3D(Basis(dir.cross(z), dir, z), foot)

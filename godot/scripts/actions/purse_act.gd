class_name PurseAct
extends HoldupAct
## Ausgeraubt auf der Straße (docs/aktionen.md, „Ausrauben“): Hände hoch, eine Hand langsam zur Tasche, Geldbörse heraus, aufklappen, Scheine
## herausziehen und hinhalten. Wie jemand reagiert (`plan`), steht je Person fest:
##   notes  zieht die Scheine heraus und reicht sie dir      whole  reicht dir gleich die ganze Börse (auch, wer eine Hand voll hat)
##   throw  wirft sie dir vor die Füße                       fight  greift nach der Tasche und geht dann auf dich los
## Danach steckt er die Börse wieder ein oder lässt sie fallen. `ActionRob` gibt den Takt und nimmt, was hingehalten wird (`offered`).

const LEATHER := Color(0.32, 0.2, 0.12)
const SPOTS := {                                       # Handgelenk nahe: Ort (Seite der Hand positiv), Finger, Handfläche
	"hose": [Vector3(0.185, 0.93, 0.055), Vector3(-0.15, -0.95, 0.10), Vector3(-0.95, 0.1, -0.1)],
	"jacke": [Vector3(-0.03, 1.21, 0.135), Vector3(-0.92, -0.12, -0.15), Vector3(0.0, 0.0, -1.0)],
	"tasche": [Vector3(0.245, 0.95, 0.06), Vector3(-0.05, -0.9, -0.25), Vector3(-0.9, 0.0, -0.2)],
}

signal offered                                         # hält etwas hin (oder hat geworfen)
signal pulled(what: String)                            # Ton: "wallet", "notes"

var plan := "notes"
var force_plan := ""                                   # für Film und Prüfung
var force_from := ""
var from := "hose"
var drops := false                                     # lässt die Börse danach fallen
var thing_out: Node3D = null                           # was hingehalten wird
var length := 1.0                                      # s bei Tempo 1
var hold_gap := {}                                     # Abstand Griff–Ding je Seite in m (Prüfung)
var _t_hand := "R"
var _o_hand := "L"
var _in_hand := {}                                     # Seite -> [Ding, Lage in der Hand]
var _wallet: Node3D = null
var _boost := 0.0
var _base := 1.0
static var _open_mesh: ArrayMesh
static var _notes_mesh: ArrayMesh


static func plan_of(seed_value: int, resists: bool, full_hand: bool) -> String:
	if resists:
		return "fight"
	var u := _roll(seed_value, "boerse_art")
	if u < 0.18:
		return "throw"
	return "whole" if full_hand or u < 0.34 else "notes"


static func _roll(seed_value: int, what: String) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d|%s" % [seed_value, what])
	return r.randf()


## `seconds`: so lange dauert es bei Tempo 1 bis zum Hinhalten.
func begin(p: Pedestrian, resists: bool, seconds: float) -> void:
	hire(self, p)
	var s := int(p.rng.seed)
	var carry := String(p.look.get("carry", ""))
	plan = plan_of(s, resists, carry != "")
	drops = _roll(s, "boerse_fallen") < 0.5
	fear = lerpf(0.45, 1.0, _roll(s, "boerse_angst"))
	p.threat_mode = "up"
	from = "jacke" if String(p.look.get("top", "")) in PersonLook.COVERING and _roll(s, "boerse_ort") < 0.7 else "hose"
	_t_hand = "R" if p.main_right else "L"
	if String(p.look.get("bag", "")) == "satchel":
		from = "tasche"
		_t_hand = "L"
	if force_plan != "":
		plan = force_plan
	if force_from != "":
		from = force_from
	_o_hand = "L" if _t_hand == "R" else "R"
	_write()
	length = 0.0
	for b: Array in _beats:
		length += float(b[0])
	_base = length / maxf(seconds, 0.5)
	pace = _base


func set_rate(rate: float) -> void:
	pace = clampf(rate * _base * (1.0 + _boost), 0.0, 2.2)


func warn_shot() -> void:
	jerk = 1.0
	crouch = maxf(crouch, 0.25)
	fear = 1.0
	_boost = 0.4


func _write() -> void:
	var g := _sg(_t_hand)
	var o := _sg(_o_hand)
	var spot: Array = SPOTS[from]
	beat(0.34, func() -> void:
		jerk = 0.8
		hands_up(_t_hand, 0.3)
		hands_up(_o_hand, 0.3))
	beat(0.62, func() -> void:
		nod_want = 0.12
		hands_up(_o_hand, 0.5, 0.35)
		reach(_t_hand, _body(spot[0], spot[1], spot[2], "soft", "palm"), 0.60))
	beat(0.16, func() -> void: reach(_t_hand, _body((spot[0] as Vector3) + Vector3(0, -0.03, 0.0), spot[1], spot[2], "claw", "palm"), 0.14))
	if plan == "fight":
		beat(0.30, func() -> void:
			fear = 0.2
			nod_want = 0.0
			crouch_want = 0.3)
		beat(0.0, _finish)
		return
	var show := Vector3(0.09, 1.235, 0.33)
	beat(0.46, func() -> void:
		_wallet = _give(_t_hand, _make_wallet(), _wallet_in_hand(_t_hand))
		pulled.emit("wallet")
		reach(_t_hand, _body(show, Vector3(-0.30, 0.45, 0.85), Vector3(-0.95, 0.10, -0.25), "pinch", "tips"), 0.44, 0.03))
	match plan:
		"throw":
			beat(0.22, func() -> void: reach(_t_hand, _body(Vector3(0.17, 1.25, 0.20), Vector3(-0.1, 0.6, 0.8), Vector3(-0.9, 0.2, -0.2), "pinch", "tips"), 0.20))
			beat(0.13, func() -> void: reach(_t_hand, _body(Vector3(0.12, 1.02, 0.52), Vector3(-0.05, -0.1, 1.0), Vector3(-0.7, -0.7, 0.0), "pinch", "tips"), 0.13))
			beat(0.05, _throw)
		"whole":
			beat(0.40, func() -> void:
				nod_want = -0.12
				reach(_t_hand, _body(Vector3(0.06, 1.32, 0.60), Vector3(-0.12, 0.80, 0.62), Vector3(-0.42, 0.50, -0.72), "pinch", "tips"), 0.38))
			beat(0.14, func() -> void: thing_out = _wallet)
		_:
			beat(0.34, func() -> void:
				nod_want = 0.26
				reach(_o_hand, _body(show * Vector3(g * o, 1, 1) + Vector3(0, 0.055, 0.045), Vector3(-0.72, -0.40, 0.45), Vector3(-0.35, -0.85, -0.25), "claw", "tips"), 0.33))
			beat(0.10, func() -> void:
				_open_wallet()
				fingers(_o_hand, "pinch"))
			beat(0.30, func() -> void:
				thing_out = _give(_o_hand, _make_notes(), _notes_in_hand(_o_hand))
				pulled.emit("notes")
				reach(_o_hand, _body(Vector3(0.09, 1.37, 0.38), Vector3(-0.35, 0.35, 0.85), Vector3(-0.85, -0.3, -0.2), "pinch", "tips"), 0.29))
			beat(0.40, func() -> void:
				nod_want = -0.12
				reach(_o_hand, _body(Vector3(0.05, 1.33, 0.60), Vector3(-0.12, 0.80, 0.62), Vector3(-0.42, 0.50, -0.72), "pinch", "tips"), 0.38)
				reach(_t_hand, _body(Vector3(0.17, 1.17, 0.26), Vector3(-0.30, 0.55, 0.8), Vector3(-0.95, 0.10, -0.25), "pinch", "tips"), 0.38))
			beat(0.14)
	beat(0.0, _finish)


func _finish() -> void:
	done = true
	offered.emit()


## Ort und Richtungen gelten für die linke Hand (+X), `reach` spiegelt sie für die rechte.
func _body(at: Vector3, y: Vector3, palm: Vector3, grip: String, ref: String) -> Dictionary:
	return {"space": "body", "at": at, "y": y, "palm": palm, "grip": grip, "ref": ref, "shake": 0.6}


func reach(s: String, goal: Dictionary, time: float, arc := 0.0) -> void:
	if String(goal.get("space", "")) == "body":
		var m := Vector3(_sg(s), 1, 1)
		goal["at"] = (goal["at"] as Vector3) * m
		goal["y"] = (goal["y"] as Vector3) * m
		goal["palm"] = (goal["palm"] as Vector3) * m
	super(s, goal, time, arc)


func drive(delta: float) -> void:
	_run_beats(delta * pace)
	_stand(delta, ped.yaw_to(ped.threat_from))


func progress() -> float:
	var rest := maxf(_left, 0.0)
	for b: Array in _beats:
		rest += float(b[0])
	return clampf(1.0 - rest / maxf(length, 0.1), 0.0, 1.0)


# --- Dinge in der Hand -----------------------------------------------------------------------------------------------------------

func _give(s: String, v: Node3D, at: Transform3D) -> Node3D:
	_in_hand[s] = [v, at]
	return v


func _parent() -> Node:
	return ped.get_parent()


func _make_wallet() -> Node3D:
	return thing("boerse", Vector3(0.12, 0.02, 0.085), LEATHER, _parent())


## Rücken der Börse in der Hand, Öffnung zu den Fingerspitzen; die Seiten liegen an Daumen und Fingern.
func _wallet_in_hand(s: String) -> Transform3D:
	var tip := _offset(ped.skeleton, "tips", "pinch", s) * ped.skeleton.global_transform.basis.get_scale().x
	var b := Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0))
	return Transform3D(b, tip + Vector3(0, 0.022, 0))


func _notes_in_hand(s: String) -> Transform3D:
	var tip := _offset(ped.skeleton, "tips", "pinch", s) * ped.skeleton.global_transform.basis.get_scale().x
	var b := Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0))
	return Transform3D(b, tip + Vector3(0, 0.040, 0))


func _open_wallet() -> void:
	if not is_instance_valid(_wallet) or not _in_hand.has(_t_hand):
		return
	var m := MeshInstance3D.new()
	m.name = "Boerse"
	m.mesh = open_mesh()
	_parent().add_child(m)
	light_up(m)
	m.global_transform = _wallet.global_transform
	_wallet.queue_free()
	_wallet = _give(_t_hand, m, _wallet_in_hand(_t_hand))


func _make_notes() -> Node3D:
	var m := MeshInstance3D.new()
	m.name = "Scheine"
	m.mesh = notes_mesh()
	_parent().add_child(m)
	light_up(m)
	return m


func _throw() -> void:
	_in_hand.erase(_t_hand)
	fingers(_t_hand, "flat")
	if not is_instance_valid(_wallet):
		return
	var to := ped.threat_from - _wallet.global_position
	to.y = 0.0
	var far := clampf(to.length() - 0.7, 0.4, 3.0)
	thing_out = let_fall(_wallet, Vector3(0.12, 0.021, 0.094), to.normalized() * far / 0.62 + Vector3(0, 1.4, 0), 20.0)
	_wallet = null


## Der Spieler nimmt, was hingehalten wird: Es gehört dann ihm.
func hand_over() -> Node3D:
	var v := thing_out
	thing_out = null
	for s: String in _in_hand.keys():
		if (_in_hand[s] as Array)[0] == v:
			_in_hand.erase(s)
			fingers(s, "soft")
	if v == _wallet:
		_wallet = null
	return v if is_instance_valid(v) else null


func _props(_sk: Skeleton3D) -> void:
	for s: String in _in_hand:
		var q: Array = _in_hand[s]
		if is_instance_valid(q[0]):
			(q[0] as Node3D).global_transform = hand_world(s) * (q[1] as Transform3D)
			hold_gap[s] = (q[0] as Node3D).global_position.distance_to(tips_world(s))


func cancel() -> void:
	if not on:
		return
	super()
	for s: String in _in_hand.keys():
		var v: Variant = (_in_hand[s] as Array)[0]
		if not is_instance_valid(v):
			_in_hand.erase(s)
		elif drops or not done or not (ped.state in [Pedestrian.State.FLEE, Pedestrian.State.PAUSE]) or v != _wallet:
			_in_hand.erase(s)
			if (v as Node3D).is_inside_tree() and _shown.has(s):
				let_fall(v, Vector3(0.12, 0.021, 0.09), ped.velocity * 0.5 + Vector3(0, 0.3, 0))
			else:
				(v as Node3D).queue_free()
	_wallet = null


func _exit_tree() -> void:
	for s: String in _in_hand:                            # beim Weglaufen eingesteckt
		if is_instance_valid((_in_hand[s] as Array)[0]):
			((_in_hand[s] as Array)[0] as Node).queue_free()
	_in_hand.clear()


static func open_mesh() -> ArrayMesh:
	if _open_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for s: float in [1.0, -1.0]:
			var turn := Basis(Vector3.RIGHT, s * 0.36)
			ClerkProps._box(st, Vector3(0.120, 0.0055, 0.088), Vector3(0, 0, 0.040) + turn * Vector3(0, s * 0.002, -0.044), LEATHER * (1.0 if s > 0.0 else 0.9), turn)
			ClerkProps._box(st, Vector3(0.112, 0.0012, 0.070), Vector3(0, 0, 0.040) + turn * Vector3(0, -s * 0.0022, -0.040), LEATHER.lightened(0.12), turn)
		ClerkProps._box(st, Vector3(0.120, 0.012, 0.007), Vector3(0, 0, 0.0405), LEATHER.darkened(0.15))
		for i in 2:
			ClerkProps._box(st, Vector3(0.104, 0.0007, 0.060), Vector3(0.002, 0.004 - i * 0.004, -0.030), NOTE_COLORS[i], Basis(Vector3.RIGHT, 0.10 - 0.2 * i))
		st.generate_normals()
		st.set_material(ClerkProps._material(false))
		_open_mesh = st.commit()
	return _open_mesh


const NOTE_COLORS := [Color(0.80, 0.55, 0.36), Color(0.45, 0.57, 0.70), Color(0.74, 0.46, 0.42)]


## Drei Scheine, leicht aufgefächert, lange Seite entlang Z.
static func notes_mesh() -> ArrayMesh:
	if _notes_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 3:
			var turn := Basis(Vector3.UP, (i - 1) * 0.16)
			var at := Vector3(0, 0, 0.055) + turn * Vector3(0, (i - 1) * 0.0016, -0.062)
			var col: Color = NOTE_COLORS[i]
			ClerkProps._box(st, Vector3(0.068, 0.0008, 0.130), at, col.lightened(0.12), turn)
			for s: float in [1.0, -1.0]:                      # helles Feld, Bild und Zahlenfeld wie auf einem Schein
				var up := at + turn * Vector3(0, s * 0.00055, 0)
				ClerkProps._box(st, Vector3(0.056, 0.0003, 0.040), up + turn * Vector3(0, 0, 0.040), col.lightened(0.55), turn)
				ClerkProps._box(st, Vector3(0.050, 0.0003, 0.050), up + turn * Vector3(0, 0, -0.016), col.lightened(0.22), turn)
				ClerkProps._box(st, Vector3(0.020, 0.0003, 0.012), up + turn * Vector3(-0.018, 0, -0.055), col.darkened(0.45), turn)
		st.generate_normals()
		st.set_material(ClerkProps._material(false))
		_notes_mesh = st.commit()
	return _notes_mesh

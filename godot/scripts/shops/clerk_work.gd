class_name ClerkWork
extends SkeletonModifier3D
## Was Mitarbeiter hinter der Theke tun (Auftrag 64, docs/laeden-mitarbeiter.md): wischen, schneiden, polieren, tippen, schreiben, blättern,
## sich aufstützen … Eine Schicht am Skelett vor dem Blick (`LookPose`): Oberkörper neigen, beide Hände über `LimbIK` an Ziele in Metern
## vor der Theke, Handgelenk und Finger dazu. Kopf und Blick wandern zwischen Arbeit, Spieler und Kundschaft; wer hereinkommt, bekommt ein Nicken.
##
## Ablauf je Handgriff: Hände heben sich vor dem Bauch (`READY`), gehen auf die Theke, arbeiten, kommen zurück und sinken. So streift
## keine Hand die Thekenkante, und das Werkzeug wechselt unten, hinter der Theke.
## Bedroht, getroffen, unterwegs, verfolgend: `_may_work` ist falsch, die Schicht ist in rund einer Zehntelsekunde weg und das Werkzeug auch.
## Weiter als `RANGE` von der Kamera rechnet sie nichts.
##
## Alle Ziele stehen im Raum des Arbeitsplatzes: Ursprung am Boden unter dem Mitarbeiter, +Z zur Theke, +X zu seiner linken Hand.
## Rein bis auf `Pedestrian`: kein Autoload, den Spieler liest sie aus `ped.player_ref`.

enum Phase { REST, RAISE, WORK, LOWER }

const RANGE := 12.0                     # m bis zur Kamera
const RANGE_BACK := 11.0                # näher muss sie sein, damit er wieder anfängt
const COUNTER_TOP := 1.07               # Oberkante der Theke
const COUNTER_HALF := 0.425             # halbe Tiefe der Platte
const STAND_OFF := 0.75                 # so weit hinter der Thekenmitte steht er
const RAISE_TIME := 0.5
const LOWER_TIME := 0.5
const BACK_TIME := 0.55                 # erst von der Platte vor den Bauch, dann sinken
const DROP_TIME := 0.12                 # Hände frei, wenn es ernst wird
const NOD_COOL := 25.0
const HAND_SPEED := 1.5                 # m/s, schneller greift er nicht hinüber
const SIDES := ["R", "L"]
const READY := Vector3(0.23, 1.13, 0.13)          # außen, oben, vorn: vor dem Bauch, vor der Thekenkante

## Handgriffe: Dauer, Neigung nach vorn (rad), Dinge in der Hand, Anteil des Blicks auf die Arbeit
const ACTS := {
	"wipe": {"t": Vector2(6.0, 11.0), "lean": 0.17, "R": "cloth", "L": "", "eyes": 0.6},
	"lean": {"t": Vector2(8.0, 16.0), "lean": 0.13, "R": "", "L": "", "eyes": 0.0},
	"cross": {"t": Vector2(8.0, 15.0), "lean": -0.06, "R": "", "L": "", "eyes": 0.0},
	"cut": {"t": Vector2(9.0, 16.0), "lean": 0.16, "R": "knife", "L": "", "eyes": 0.85},
	"polish": {"t": Vector2(9.0, 15.0), "lean": 0.0, "R": "cloth", "L": "glass", "eyes": 0.5},
	"specs": {"t": Vector2(8.0, 13.0), "lean": 0.02, "R": "cloth", "L": "specs", "eyes": 0.7},
	"type": {"t": Vector2(6.0, 10.0), "lean": 0.03, "R": "", "L": "terminal", "eyes": 0.75},
	"count": {"t": Vector2(6.0, 11.0), "lean": 0.03, "R": "", "L": "bills", "eyes": 0.8},
	"write": {"t": Vector2(8.0, 14.0), "lean": 0.17, "R": "pen", "L": "", "eyes": 0.8},
	"read": {"t": Vector2(9.0, 16.0), "lean": 0.15, "R": "", "L": "", "eyes": 0.85},
	"fold": {"t": Vector2(7.0, 12.0), "lean": 0.16, "R": "", "L": "", "eyes": 0.7},
	"flowers": {"t": Vector2(9.0, 15.0), "lean": 0.02, "R": "", "L": "flowers", "eyes": 0.75},
	"wrench": {"t": Vector2(9.0, 16.0), "lean": 0.17, "R": "wrench", "L": "", "eyes": 0.85},
	"snip": {"t": Vector2(9.0, 16.0), "lean": 0.12, "R": "scissors", "L": "", "eyes": 0.85},
	"scan": {"t": Vector2(8.0, 13.0), "lean": 0.05, "R": "scanner", "L": "pack", "eyes": 0.7},
	"stock": {"t": Vector2(99.0, 99.0), "lean": 0.03, "R": "box", "L": "", "eyes": 1.0},
}

## Je Raum: Handgriffe mit Gewicht, was auf der Theke liegt (`bench`) und wo (Versatz nach links/rechts), Ersatz für einzelne Dinge
const ROOMS := {
	"imbiss": {"acts": {"cut": 4.0, "wipe": 2.0, "lean": 1.5, "type": 1.0, "cross": 0.7}, "bench": "board_bread"},
	"nudel": {"acts": {"cut": 4.0, "wipe": 2.0, "lean": 1.0, "cross": 1.0}, "bench": "board_greens"},
	"doener": {"acts": {"cut": 4.0, "wipe": 1.5, "type": 1.0, "cross": 1.0, "lean": 1.0}, "bench": "board_meat", "knife": "doener_knife"},
	"kiosk": {"acts": {"count": 2.0, "lean": 3.0, "wipe": 1.0, "type": 1.0, "cross": 1.0}, "bench": ""},
	"spaeti": {"acts": {"lean": 3.0, "cross": 2.0, "count": 1.5, "type": 1.0}, "bench": ""},
	"baeckerei": {"acts": {"cut": 3.0, "wipe": 2.5, "lean": 1.5, "type": 1.5}, "bench": "board_bread"},
	"baeckerei_cafe": {"acts": {"polish": 2.5, "wipe": 2.5, "lean": 1.5, "type": 1.5}, "bench": "", "glass": "cup"},
	"cafe": {"acts": {"polish": 3.0, "wipe": 2.5, "lean": 1.5, "type": 1.0}, "bench": "", "glass": "cup"},
	"kneipe": {"acts": {"polish": 4.0, "wipe": 2.0, "lean": 2.0, "cross": 1.0}, "bench": ""},
	"supermarkt": {"acts": {"scan": 4.0, "type": 1.5, "lean": 1.0, "cross": 0.6}, "bench": ""},
	"drogerie": {"acts": {"scan": 3.0, "type": 1.5, "write": 1.0, "lean": 1.5}, "bench": "form"},
	"waschsalon": {"acts": {"fold": 4.0, "wipe": 1.5, "lean": 1.5}, "bench": "shirt"},
	"apotheke": {"acts": {"write": 3.0, "scan": 2.0, "type": 1.5, "lean": 1.5}, "bench": "form"},
	"friseur": {"acts": {"snip": 4.0, "wipe": 1.0, "lean": 1.5, "cross": 1.5}, "bench": "wig"},
	"elektro": {"acts": {"scan": 2.0, "type": 2.0, "cross": 1.5, "lean": 2.0}, "bench": ""},
	"kleidung": {"acts": {"fold": 4.0, "type": 1.0, "lean": 1.5, "cross": 1.0}, "bench": "shirt"},
	"blumen": {"acts": {"flowers": 4.0, "wipe": 1.5, "lean": 1.5}, "bench": ""},
	"buecher": {"acts": {"read": 4.0, "type": 1.0, "lean": 1.5, "cross": 0.6}, "bench": "book"},
	"fahrrad": {"acts": {"wrench": 4.0, "wipe": 1.0, "lean": 1.5, "cross": 1.5}, "bench": "hub"},
	"optiker": {"acts": {"specs": 3.0, "write": 2.0, "type": 1.0, "lean": 1.5}, "bench": "form"},
	"bank": {"acts": {"write": 3.0, "count": 1.5, "type": 1.0, "lean": 1.5}, "bench": "form"},
	"restaurant": {"acts": {"polish": 3.0, "wipe": 2.0, "write": 1.5, "lean": 1.5}, "bench": ""},
	"bar": {"acts": {"polish": 4.0, "wipe": 2.0, "lean": 2.0, "cross": 1.0}, "bench": ""},
	"club": {"acts": {"polish": 3.0, "wipe": 1.5, "cross": 2.0, "lean": 2.0}, "bench": ""},
	"eis": {"acts": {"wipe": 3.0, "lean": 2.0, "type": 1.5, "cross": 0.6}, "bench": ""},
	"feinkost": {"acts": {"cut": 3.0, "wipe": 2.0, "type": 1.0, "lean": 1.5}, "bench": "board_greens"},
	"metzger": {"acts": {"cut": 4.0, "wipe": 2.0, "type": 1.0, "lean": 1.0}, "bench": "board_meat"},
	"wein": {"acts": {"polish": 3.0, "write": 1.5, "lean": 2.0}, "bench": ""},
	"tee": {"acts": {"wipe": 2.0, "write": 1.5, "lean": 2.0, "type": 1.0}, "bench": "form"},
	"shisha": {"acts": {"wipe": 2.0, "polish": 2.0, "cross": 1.5, "lean": 2.0}, "bench": ""},
	"schmuck": {"acts": {"wipe": 2.0, "write": 2.0, "lean": 2.0, "type": 1.0}, "bench": "form"},
	"reisebuero": {"acts": {"write": 3.0, "type": 2.5, "lean": 1.5}, "bench": "form"},
	"kosmetik": {"acts": {"fold": 2.0, "write": 2.0, "type": 1.0, "lean": 1.5}, "bench": "form"},
	"foto": {"acts": {"wipe": 2.0, "type": 2.0, "lean": 2.0, "cross": 1.0}, "bench": ""},
	"schuhe": {"acts": {"wipe": 2.0, "type": 1.5, "lean": 2.0, "cross": 1.0}, "bench": ""},
	"spielwaren": {"acts": {"scan": 2.5, "type": 1.0, "lean": 2.0, "wipe": 1.0}, "bench": ""},
	"hoerakustik": {"acts": {"write": 3.0, "type": 2.0, "lean": 1.5}, "bench": "form"},
	"schluesseldienst": {"acts": {"wrench": 4.0, "wipe": 1.0, "lean": 1.5}, "bench": "hub"},
	"hotel": {"acts": {"write": 3.0, "type": 2.5, "lean": 1.5}, "bench": "form"},
	"kino": {"acts": {"type": 2.0, "wipe": 2.0, "count": 1.0, "lean": 2.0}, "bench": ""},
	"pfandhaus": {"acts": {"count": 3.0, "write": 2.0, "cross": 1.0, "lean": 1.5}, "bench": "form"},
	"post": {"acts": {"scan": 4.0, "write": 1.5, "type": 1.5, "lean": 1.0}, "bench": "form"},
	"laden": {"acts": {"wipe": 2.0, "type": 1.0, "lean": 2.0, "cross": 1.0}, "bench": ""},
	"reformhaus": {"acts": {"scan": 2.5, "write": 1.0, "wipe": 1.0, "lean": 1.5}, "bench": ""},
	"sonnenstudio": {"acts": {"fold": 3.0, "type": 1.5, "lean": 2.0}, "bench": "shirt"},
	"haushalt": {"acts": {"wipe": 2.0, "scan": 2.0, "type": 1.0, "cross": 1.0, "lean": 2.0}, "bench": ""},
}

## Finger je Griff: Beugung der drei Glieder (Grad), dann eigene Werte für den Zeigefinger
const GRIPS := {
	"flat": [[3.0, 5.0, 4.0], [2.0, 4.0, 3.0]],
	"soft": [[20.0, 24.0, 14.0], [16.0, 20.0, 12.0]],
	"claw": [[34.0, 42.0, 24.0], [30.0, 40.0, 22.0]],
	"fist": [[62.0, 76.0, 44.0], [56.0, 70.0, 40.0]],
	"glass": [[34.0, 36.0, 24.0], [32.0, 34.0, 22.0]],
	"point": [[58.0, 72.0, 40.0], [10.0, 12.0, 6.0]],
	"pinch": [[52.0, 52.0, 28.0], [46.0, 44.0, 18.0]],
}

## Daumen je Griff: Richtung seiner drei Glieder in der Hand (zur Handfläche, zu den Fingern, vom kleinen Finger weg); fehlt = Ruhelage
const THUMBS := {
	"flat": [Vector3(0.10, 0.72, 0.69), Vector3(0.02, 0.84, 0.54), Vector3(-0.02, 0.90, 0.43)],
	"claw": [Vector3(0.35, 0.72, 0.60), Vector3(0.45, 0.85, 0.28), Vector3(0.45, 0.88, 0.10)],
	"fist": [Vector3(0.62, 0.66, 0.30), Vector3(0.62, 0.52, -0.58), Vector3(0.18, 0.30, -0.93)],
	"glass": [Vector3(0.62, 0.60, 0.50), Vector3(0.78, 0.60, 0.18), Vector3(0.62, 0.78, 0.0)],
	"point": [Vector3(0.60, 0.70, 0.36), Vector3(0.62, 0.62, -0.48), Vector3(0.30, 0.45, -0.84)],
	"pinch": [Vector3(0.55, 0.74, 0.36), Vector3(0.52, 0.85, -0.06), Vector3(0.28, 0.95, -0.15)],
}

## Knochen, deren Spitze nicht in die Platte darf, und ihre Länge (m)
const TIPS := {"DEF-hand.": 0.0, "DEF-f_index.03.": 0.02, "DEF-f_middle.03.": 0.02, "DEF-f_ring.03.": 0.02, "DEF-f_pinky.03.": 0.018, "DEF-thumb.03.": 0.022}

var ped: Pedestrian
var interior := ""
var force := ""                          # nur Prüfskripte und Bilder: immer dieser Handgriff
var act := ""
var phase := Phase.REST
var weight := 0.0
var acts_done := 0                       # Zähler für Prüfskripte
var nods := 0
var place := Transform3D.IDENTITY        # Arbeitsplatz im Raum (lokal zu `_room`)
var edge := 0.325                        # m bis zur Thekenkante
var till := Vector3.INF                  # Kasse, wenn sie in Reichweite steht (Arbeitsplatz)
var bench: MeshInstance3D = null
var last_ms := 0.0                       # Rechenzeit der Arme im letzten Bild (Prüfskript)
var runs := 0                            # wie oft die Arme gerechnet wurden (Prüfskript)
var _room: Node3D
var _half := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _phase_t := 0.0
var _act_t := 0.0
var _top := COUNTER_TOP                  # Oberkante der Theke in diesem Raum
var _rest := 1.0
var _near := false
var _turned := false
var _lean := 0.0
var _twist := 0.0
var _crossed := false
var _small := false                      # verschränkte Arme lägen bei ihm auf Höhe der Platte
var _tool := {}                          # Seite -> MeshInstance3D
var _tool_kind := {"R": "", "L": ""}
var _hand := {}                          # Seite -> {at, y, palm, grip, q: {Knochen: Quaternion}}
var _want := {"R": {}, "L": {}}
var _ids := {}
var _curls := {}
var _gaze := Vector2.ZERO
var _gaze_w := 0.0
var _gaze_at := Vector3.INF
var _gaze_t := 0.0
var _gaze_mode := "work"
var _seen_player := false
var _nod_in := -1.0
var _nod_cool := 0.0


## Hängt die Handgriffe an einen fertig eingerichteten Verkäufer. `info` ist das Verzeichnis des Raums (`Rooms.build`).
static func attach(clerk: Pedestrian, room_kind: String, info: Dictionary) -> ClerkWork:
	ClerkLook.add_name(clerk.model, clerk.look)
	var w := ClerkWork.new()
	w.name = "ClerkWork"
	w.ped = clerk
	w.interior = room_kind
	w._setup(info)
	return w


func _setup(info: Dictionary) -> void:
	_room = ped.get_parent() as Node3D
	_rng.seed = hash("handgriff|" + interior) + int(ped.look.get("seed", 1)) * 31
	_half = Vector2(float(info.get("w", 6.0)), float(info.get("d", 8.0))) * 0.5
	var at: Vector3 = info["clerk"]
	var reg: Vector3 = info["counter"]
	# Manche Räume stellen ihn weiter weg: an die Theke heran, sonst reichen die Arme nicht auf die Platte
	var turn := Basis(Vector3.UP, float(info.get("counter_yaw", 0.0)))      # Auftrag 67: Theken stehen auch quer im Raum
	var rel := turn.inverse() * (reg - at)
	if rel.z > STAND_OFF + 0.03:
		at += turn.z * (rel.z - STAND_OFF)
		rel.z = STAND_OFF
		info["clerk"] = at
		ped.position = Vector3(at.x, ped.position.y, at.z)
	place = Transform3D(turn, at)
	if reg.y > 0.85 and reg.y < 1.2:
		_top = reg.y                                # der Kassenplatz liegt auf der Platte
	edge = rel.z - COUNTER_HALF
	var side := rel.x
	if absf(side) < 0.34:
		till = Vector3(side, reg.y + 0.14, rel.z - 0.128)
	var sk := ped.skeleton
	sk.add_child(self)
	# Reihenfolge: Haltung und Atmung zuerst (sonst schieben sie die Hände in die Theke), dann die Arbeit, dann Blick und Hände hoch
	var before := ped.look_pose.get_index()
	if ped.figure_life != null and ped.figure_life.pose != null:
		sk.move_child(ped.figure_life.pose, before)
		before += 1
	sk.move_child(self, before)
	for s: String in SIDES:
		var hold := BoneAttachment3D.new()
		hold.name = "Arbeit" + s
		hold.bone_name = "DEF-hand." + s
		sk.add_child(hold)
		var mi := MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		hold.add_child(mi)
		_tool[s] = mi
		_hand[s] = {}
	var kind: String = _spec().get("bench", "")
	if kind != "":
		bench = MeshInstance3D.new()
		bench.name = "Arbeitsplatz"
		bench.mesh = ClerkProps.mesh(kind)
		bench.transform = place * Transform3D(Basis.IDENTITY, Vector3(float(_spec().get("bench_x", 0.0)), _top, edge + 0.20))
		bench.visibility_range_end = 16.0
		_room.add_child(bench)
	_prepare_fingers(sk)
	_small = (sk.global_transform * sk.get_bone_global_rest(sk.find_bone("DEF-upper_arm.L"))).origin.y - ped.global_position.y < 1.41
	_rest = _rng.randf_range(0.3, 1.6)


func _spec() -> Dictionary:
	return ROOMS.get(interior, ROOMS["kiosk"])


# --- Darf er arbeiten? -----------------------------------------------------------------------------------------------------------

## Steht er ruhig an seinem Platz? Falsch bei Überfall, Verfolgung, Schlag, Sturz, Tod und solange er unterwegs ist.
func _may_work() -> bool:
	if ped.state != Pedestrian.State.STAND or ped.dead or ped.detail > 0 or ped.phone_mode:
		return false
	if ped.hands_layer != null and ped.hands_layer.active and ped.hands_layer.influence > 0.01 and ped.state == Pedestrian.State.THREAT:
		return false
	var off := place.basis.inverse() * (ped.position - place.origin)
	return absf(off.x) < 0.22 and absf(off.z) < 0.16


## Winkel zwischen Körper und Theke (0 = schaut zur Theke).
func _away() -> float:
	return absf(wrapf(ped.look_yaw - _room.global_rotation.y - place.basis.get_euler().y, -PI, PI))


# --- Takt ------------------------------------------------------------------------------------------------------------------------

func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or ped == null or not is_instance_valid(_room):
		return
	var near := ped.cam_dist < (RANGE if _near else RANGE_BACK)
	if not near and weight <= 0.0:
		if _near:
			_near = false
			_drop()
		return
	_near = near
	delta = minf(delta, 0.1)
	_t += delta
	if not _may_work():
		_stop_now(delta)
		if weight > 0.0:
			_arms(sk, delta)
		return
	ped.idle_var_target = 0.0          # die redende Standanimation wedelt vor dem Bauch und träfe die Theke
	ped.idle_var_timer = 3.0
	_watch_door(delta)
	_step(delta, near)
	if weight > 0.0 or act != "" or absf(_lean) > 0.001:
		_body(sk, delta)
		_arms(sk, delta)
	_look(sk, delta)


## Alles aus der Hand, Arme verschränkt lösen, nichts mehr vorhaben.
func _drop() -> void:
	for s: String in SIDES:
		_set_tool(s, "")
		_hand[s] = {}
	_uncross()
	act = ""
	phase = Phase.REST
	weight = 0.0
	_lean = 0.0
	_twist = 0.0
	_gaze_w = 0.0


func _stop_now(delta: float) -> void:
	if phase != Phase.REST or weight > 0.0 or _crossed:
		for s: String in SIDES:
			_set_tool(s, "")
		_uncross()
		phase = Phase.REST
		act = ""
	weight = move_toward(weight, 0.0, delta / DROP_TIME)
	_lean = 0.0
	_gaze_w = 0.0
	_rest = 1.2
	if weight <= 0.0:
		_hand["R"] = {}
		_hand["L"] = {}


func _uncross() -> void:
	if _crossed:
		_crossed = false
		for which: String in ["main", "off"]:
			if String(ped.layers.arm_want[which]).begins_with("cross_"):
				ped.layers.set_arm(which, "")


func _step(delta: float, near: bool) -> void:
	_phase_t += delta
	var away := _away()
	var turned := away > deg_to_rad(110.0)
	var facing := away < deg_to_rad(38.0)
	var fits := (turned if act == "stock" else facing) and near
	match phase:
		Phase.REST:
			weight = 0.0
			_lean = move_toward(_lean, 0.0, delta * 0.4)
			_rest -= delta
			if near and (turned and _rest < 1.2 or facing and _rest <= 0.0):
				_begin("stock" if turned else _choose())
		Phase.RAISE:
			weight = smoothstep(0.0, 1.0, _phase_t / RAISE_TIME)
			if not fits:
				_end()
			elif _phase_t >= RAISE_TIME:
				_enter(Phase.WORK)
		Phase.WORK:
			weight = 1.0
			_act_t -= delta
			if act == "cross":
				weight = 0.0
			if not fits or (_act_t <= 0.0 and (force == "" or force != act)):
				_end()
		Phase.LOWER:
			if act != "cross":
				# erst zurück vor den Bauch, dann sinken
				weight = 1.0 - smoothstep(0.0, 1.0, (_phase_t - BACK_TIME) / LOWER_TIME)
			if _phase_t >= BACK_TIME + LOWER_TIME:
				acts_done += 1
				_rest = _rng.randf_range(0.5, 2.6)
				act = ""
				for s: String in SIDES:
					_set_tool(s, "")
					_hand[s] = {}
				_enter(Phase.REST)


func _enter(p: Phase) -> void:
	phase = p
	_phase_t = 0.0


func _choose() -> String:
	if force != "":
		return "lean" if force == "cross" and _small else force
	var table: Dictionary = _spec()["acts"]
	var talk := _player_dist() < 2.4
	var total := 0.0
	var ws := {}
	for a: String in table:
		var w: float = table[a]
		if talk:
			w *= 3.0 if a == "lean" or a == "type" else (0.2 if a == "cross" else 0.7)
		if a == "cross" and _small:
			w = 0.0
		ws[a] = w
		total += w
	var r := _rng.randf() * total
	for a: String in ws:
		r -= float(ws[a])
		if r <= 0.0:
			return a
	return "lean"


func _begin(name_: String) -> void:
	act = name_
	var t: Vector2 = ACTS[act]["t"]
	_act_t = _rng.randf_range(t.x, t.y)
	for s: String in SIDES:
		var kind: String = ACTS[act][s]
		_set_tool(s, _spec().get(kind, kind) if kind != "" else "")
	if act == "cross":
		_crossed = true
		ped.layers.set_arm("main", "cross_main")
		ped.layers.set_arm("off", "cross_off")
		_enter(Phase.WORK)
	else:
		_enter(Phase.RAISE)


func _end() -> void:
	_uncross()
	if phase != Phase.LOWER:
		_enter(Phase.LOWER)


func _set_tool(side: String, kind: String) -> void:
	if _tool_kind[side] == kind:
		return
	_tool_kind[side] = kind
	var mi: MeshInstance3D = _tool[side]
	if not is_instance_valid(mi):
		return
	mi.visible = kind != ""
	if kind == "":
		return
	mi.mesh = ClerkProps.mesh(kind)
	mi.transform = ClerkProps.hold(kind, -1.0 if side == "R" else 1.0)
	# im Laden scheinen nur die Lampen des Raums: dieselbe Sichtebene wie der Körper
	var body := ped.model.find_child("Body", true, false) as VisualInstance3D
	if body != null:
		mi.layers = body.layers
		if bench != null and is_instance_valid(bench):
			bench.layers = body.layers


## Welche Dinge gerade zu sehen sind (Prüfskript).
func tools() -> Array:
	var out := []
	for s: String in SIDES:
		if _tool_kind[s] != "":
			out.append(_tool_kind[s])
	return out


# --- Ziele der Hände -------------------------------------------------------------------------------------------------------------

## Setzt den Wunsch einer Hand: Handgelenk, Richtung der Finger, Richtung der Handfläche, Griff.
func _aim(side: String, at: Vector3, fingers: Vector3, palm: Vector3, grip: String) -> void:
	_want[side] = {"at": at, "y": fingers, "palm": palm, "grip": grip}


## Faust um ein stabförmiges Werkzeug (Messer, Schlüssel): `tip` ist der Punkt `far` Meter vor der Faust, `dir` zeigt dorthin,
## `up` ungefähr zum Handrücken. Passt zu `ClerkProps.hold` (Griff quer durch die Faust, 32 Grad nach vorn gekippt).
func _wield(side: String, tip: Vector3, dir: Vector3, far: float, up: Vector3) -> void:
	dir = dir.normalized()
	var n := (up - dir * up.dot(dir)).normalized()
	var y := dir * 0.530 - n * 0.848
	var z := dir * 0.848 + n * 0.530
	var palm := y.cross(z) * (-1.0 if side == "R" else 1.0)
	_aim(side, tip - dir * far - y * 0.088 - palm * 0.034, y, palm, "fist")


## Beide Hände flach auf der Platte.
func _rest_hand(side: String, x: float, z := 0.03) -> void:
	var s := -1.0 if side == "R" else 1.0
	_aim(side, Vector3(s * x, _top + 0.052, edge + z), Vector3(s * 0.14, -0.10, 1.0), Vector3(0, -1, 0.0), "flat")


func _targets(t: float) -> void:
	var top := _top
	var e := edge
	_twist = 0.0
	match act:
		"wipe":
			# große Achten, ab und zu ein Nachreiben auf der Stelle
			var slow := 0.5 + 0.5 * sin(t * 0.55)
			var x := -0.08 + 0.17 * sin(t * 2.1) * (0.45 + 0.55 * slow)
			var z := e + 0.05 + 0.028 * sin(t * 4.2 + 0.7)
			if bench != null:          # neben dem Brett oder Formular, nicht hindurch
				x = -0.36 + 0.055 * sin(t * 2.1)
				z += 0.03 * sin(t * 1.05)
			_aim("R", Vector3(x, top + 0.056, z), Vector3(0.16 - x * 0.5, -0.12, 1.0), Vector3(0, -1, 0), "flat")
			_rest_hand("L", 0.25 if bench == null else 0.31, 0.01)
			_twist = x * 0.35
		"cut":
			var burst := smoothstep(-0.25, 0.15, sin(t * 1.05))
			var chop := absf(sin(t * 6.3)) * burst
			var drift := 0.035 * sin(t * 0.5)
			_wield("R", Vector3(-0.030 + drift, top + 0.034 + 0.034 * chop, e + 0.235), Vector3(0.20, -0.16 - 0.10 * chop, 0.96), 0.225, Vector3(-0.25, 1.0, -0.15))
			_aim("L", Vector3(0.150 + drift * 0.5, top + 0.115, e + 0.035), Vector3(-0.52, -0.38, 0.76), Vector3(-0.25, -0.95, -0.2), "claw")
		"polish", "specs":
			var y := 0.05 if act == "specs" else 0.0
			var turn := t * 3.4
			var pause := smoothstep(-0.75, -0.35, sin(t * 0.45))         # hin und wieder gegen das Licht halten
			var lift := (1.0 - pause) * 0.12
			_aim("L", Vector3(0.150, 1.150 + y + lift, 0.225), Vector3(-0.78, 0.10 + lift, 0.62), Vector3(-0.62, -0.10, -0.78), "glass" if act == "polish" else "pinch")
			_aim("R", Vector3(-0.115 + 0.018 * cos(turn) * pause - (1.0 - pause) * 0.05, 1.195 + y + 0.022 * sin(turn) * pause, 0.235), Vector3(0.80, 0.10, 0.58), Vector3(0.42, -0.42, -0.80), "soft")
		"type":
			if till != Vector3.INF:
				var s := "L" if till.x > 0.05 else "R"
				var sg := 1.0 if s == "L" else -1.0
				var tap := pow(maxf(sin(t * 5.2), 0.0), 3.0) * smoothstep(-0.4, 0.0, sin(t * 0.8))
				var p := till + Vector3(0.05 * sin(floorf(t * 0.83) * 2.7), 0.045 * sin(floorf(t * 0.83) * 4.1), 0.0)
				_aim(s, p + Vector3(sg * 0.035, -0.035, -0.205 + 0.022 * tap), Vector3(-sg * 0.16, 0.16, 1.0), Vector3(-sg * 0.35, -0.95, 0.1), "point")
				_rest_hand("R" if s == "L" else "L", 0.25, 0.01)
				return
			var tick := pow(maxf(sin(t * 6.0), 0.0), 3.0) * smoothstep(-0.5, -0.1, sin(t * 0.9))
			_aim("L", Vector3(0.135, 1.125, 0.215), Vector3(-0.42, 0.20, 0.88), Vector3(-0.10, 0.93, -0.34), "soft")
			_aim("R", Vector3(-0.075 + 0.012 * sin(floorf(t * 0.95) * 3.3), 1.262 - 0.016 * tick, 0.215 + 0.010 * sin(floorf(t * 0.95) * 5.1)), Vector3(0.52, -0.52, 0.68), Vector3(0.30, -0.80, -0.50), "point")
		"count":
			var flick := sin(t * 7.0)
			_aim("L", Vector3(0.130, 1.130, 0.215), Vector3(-0.50, 0.16, 0.85), Vector3(-0.12, 0.92, -0.36), "soft")
			_aim("R", Vector3(-0.085 - 0.020 * maxf(flick, 0.0), 1.225 + 0.012 * absf(flick), 0.225 + 0.012 * flick), Vector3(0.68, -0.26, 0.68), Vector3(0.24, -0.92, -0.28), "pinch")
		"write":
			var line := fposmod(t * 0.42, 1.0)
			var back := smoothstep(0.88, 1.0, line)
			var x := lerpf(-0.135, -0.035, minf(line / 0.88, 1.0)) * (1.0 - back) - 0.135 * back
			var stop := smoothstep(-0.8, -0.5, sin(t * 0.37))
			_aim("R", Vector3(x, top + 0.062 + 0.012 * back + 0.004 * absf(sin(t * 9.0)) * stop, e + 0.035 + 0.006 * sin(t * 11.0) * stop), Vector3(0.36, -0.20, 0.92), Vector3(0.62, -0.78, 0.05), "pinch")
			_aim("L", Vector3(0.200, top + 0.054, e + 0.03), Vector3(-0.35, -0.12, 0.88), Vector3(0, -1, 0), "flat")
		"read":
			# Hand liegt am Rand; alle paar Sekunden wandert die rechte mit der Seite nach links hinüber
			var turn := fposmod(t, 5.6)
			var k := smoothstep(0.0, 0.85, turn) * (1.0 - smoothstep(1.05, 1.9, turn))
			_aim("R", Vector3(-0.165 + 0.20 * k, top + 0.075 + 0.085 * sin(PI * k), e + 0.045), Vector3(0.18, -0.16, 0.95), Vector3(0.10 * k, -1, 0), "soft")
			_aim("L", Vector3(0.175, top + 0.070, e + 0.045), Vector3(-0.16, -0.12, 0.97), Vector3(0, -1, 0), "flat")
		"fold":
			# glatt streichen: beide Hände von der Mitte nach außen, dann anheben und zurück
			var k := fposmod(t * 0.55, 1.0)
			var out := smoothstep(0.05, 0.60, k) * (1.0 - smoothstep(0.72, 0.98, k))
			var up := smoothstep(0.62, 0.78, k) * (1.0 - smoothstep(0.88, 1.0, k))
			var zz := e + 0.045 + 0.02 * sin(t * 0.7)
			for s: String in SIDES:
				var sg := -1.0 if s == "R" else 1.0
				_aim(s, Vector3(sg * (0.070 + 0.085 * out), top + 0.112 + 0.035 * up, zz), Vector3(-sg * 0.12, -0.12, 0.98), Vector3(0, -1, 0), "flat")
		"flowers":
			var pick := fposmod(t * 0.5, 1.0)
			var reach := sin(PI * pick)
			var spot := floorf(t * 0.5)
			_aim("L", Vector3(0.150, 1.085, 0.215), Vector3(-0.74, 0.05, 0.66), Vector3(-0.66, 0.0, -0.75), "fist")
			_aim("R", Vector3(-0.115 + 0.055 * reach + 0.02 * sin(spot * 2.1), 1.265 + 0.055 * reach + 0.03 * sin(spot * 3.7), 0.245), Vector3(0.80, 0.16, 0.55), Vector3(0.40, -0.60, -0.68), "pinch")
		"wrench":
			var pull := fposmod(t * 0.75, 1.0)
			var a := lerpf(-0.42, 0.42, smoothstep(0.0, 0.62, pull) * (1.0 - smoothstep(0.70, 1.0, pull)))
			var lift := 0.018 * smoothstep(0.66, 0.76, pull) * (1.0 - smoothstep(0.90, 1.0, pull))
			_wield("R", Vector3(0.015, top + 0.056 + lift, e + 0.205), Vector3(0.75, -0.20, 0.62).rotated(Vector3.UP, a), 0.150, Vector3(0.0, 0.85, -0.50))
			_aim("L", Vector3(0.185, top + 0.095, e + 0.045), Vector3(-0.55, -0.26, 0.80), Vector3(-0.15, -0.98, -0.1), "claw")
		"snip":
			var bite := smoothstep(-0.2, 0.25, sin(t * 0.9))
			var cut := sin(t * 8.0) * bite
			_aim("L", Vector3(0.140, top + 0.300, e + 0.020), Vector3(-0.62, -0.16, 0.77), Vector3(-0.30, -0.94, -0.1), "claw")
			_aim("R", Vector3(-0.215 + 0.010 * cut, top + 0.215 + 0.045 * sin(t * 0.6), e + 0.095 + 0.02 * sin(t * 0.43)), Vector3(0.66, 0.10, 0.74), Vector3(0.60, -0.62, -0.50), "pinch")
		"scan":
			var c := fposmod(t * 0.36, 1.0)
			var shot := smoothstep(0.30, 0.45, c) * (1.0 - smoothstep(0.60, 0.78, c))
			_aim("L", Vector3(0.160, 1.140 + 0.030 * shot, 0.230), Vector3(-0.72, 0.05, 0.68), Vector3(-0.68, 0.0 - 0.25 * shot, -0.72), "glass")
			_aim("R", Vector3(-0.185 + 0.045 * shot, 1.165 + 0.055 * shot, 0.205), Vector3(0.30, -0.70, 0.62), Vector3(0.86, 0.16, -0.42), "fist")
		"stock":
			# umgedreht am Regal: Karton hochnehmen, hineinstellen, nachrücken
			var c := fposmod(t * 0.30, 1.0)
			var up := smoothstep(0.10, 0.42, c) * (1.0 - smoothstep(0.72, 0.98, c))
			var row := 1.0 if int(floorf(t * 0.30)) % 2 == 0 else 0.0
			var y := lerpf(1.08, 1.30 + 0.12 * row, up)
			_aim("R", Vector3(-0.125, y, lerpf(0.225, 0.385, up)), Vector3(0.16, 0.12, 0.96), Vector3(0.95, 0.0, -0.15), "glass")
			_aim("L", Vector3(0.105, y - 0.02, lerpf(0.215, 0.375, up)), Vector3(-0.16, 0.12, 0.96), Vector3(-0.95, 0.0, -0.15), "soft")
			(_tool["R"] as MeshInstance3D).visible = c < 0.68
		_:
			# aufgestützt: das Gewicht wandert langsam von einer Hand auf die andere
			var sway := 0.012 * sin(t * 0.5)
			_rest_hand("R", 0.235, 0.025 + sway)
			_rest_hand("L", 0.245, 0.025 - sway)
			_twist = sway * 1.5


# --- Körper und Arme -------------------------------------------------------------------------------------------------------------

func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


func _body(sk: Skeleton3D, delta: float) -> void:
	var want: float = float(ACTS[act]["lean"]) if act != "" and phase == Phase.WORK else 0.0
	_lean = lerpf(_lean, want, 1.0 - exp(-delta * 4.5))
	for pair: Array in [["DEF-spine.001", 0.45], ["DEF-spine.002", 0.35], ["DEF-spine.003", 0.20]]:
		var i := _bone(sk, pair[0])
		var g := sk.get_bone_global_pose(i)
		g.basis = Basis(Vector3.UP, _twist * weight * float(pair[1])) * Basis(Vector3.RIGHT, _lean * float(pair[1])) * g.basis
		sk.set_bone_global_pose(i, g)


func _arms(sk: Skeleton3D, delta: float) -> void:
	if weight <= 0.0:
		return
	var began := Time.get_ticks_usec()
	runs += 1
	# Arbeitsplatz -> Skelett; am Regal gilt die Richtung des Körpers
	var frame := place if act != "stock" else Transform3D(Basis(Vector3.UP, ped.look_yaw - _room.global_rotation.y), place.origin)
	var world := _room.global_transform * frame
	world.origin.y = ped.global_position.y
	var to_sk := sk.global_transform.affine_inverse() * world
	if phase == Phase.WORK:
		_targets(_t)
	for s: String in SIDES:
		var sg := -1.0 if s == "R" else 1.0
		var h: Dictionary = _hand[s]
		var goal: Dictionary = _want[s]
		var at: Vector3
		var y: Vector3
		var palm: Vector3
		if phase == Phase.WORK and not goal.is_empty():
			# von oben auf die Platte, nicht durch die Kante
			var over := 0.07 * (1.0 - smoothstep(0.25, 0.9, _phase_t)) if act != "stock" else 0.0
			at = to_sk * ((goal["at"] as Vector3) + Vector3(0, over, 0))
			y = (to_sk.basis * (goal["y"] as Vector3)).normalized()
			palm = (to_sk.basis * (goal["palm"] as Vector3)).normalized()
		else:
			# vor dem Bauch, im Raum des Körpers (er kann sich gerade drehen)
			at = Vector3(sg * READY.x, READY.y, READY.z)
			if phase == Phase.LOWER:          # dicht am Körper sinken, sonst schwingt der Unterarm in die Kante
				at.z -= 0.12 * smoothstep(0.0, BACK_TIME * 0.7, _phase_t)
			y = Vector3(-sg * 0.45, 0.10, 0.88).normalized()
			palm = Vector3(-sg * 0.45, -0.85, -0.2).normalized()
		if h.is_empty():
			h["at"] = at
			h["y"] = y
			h["palm"] = palm
			h["grip"] = "soft"
		# weich hinterher: beim Wechsel langsam, in der Arbeit straff
		var rate := lerpf(5.0, 16.0, smoothstep(0.2, 1.0, _phase_t)) if phase == Phase.WORK else 9.0
		var k := 1.0 - exp(-delta * rate)
		h["at"] = (h["at"] as Vector3) + ((at - (h["at"] as Vector3)) * k).limit_length(HAND_SPEED * delta)
		h["y"] = (h["y"] as Vector3).slerp(y, k).normalized()
		h["palm"] = (h["palm"] as Vector3).lerp(palm, k).normalized()
		if phase == Phase.WORK and goal.has("grip"):
			h["grip"] = goal["grip"]
		var hand := _bone(sk, "DEF-hand." + s)
		var yy: Vector3 = h["y"]
		var px: Vector3 = h["palm"]
		var x := (px - yy * px.dot(yy)).normalized() * sg           # Handfläche: −X rechts, +X links
		var want := Basis(x, yy, x.cross(yy)).orthonormalized().get_rotation_quaternion()
		# flache Hände liegen auf der Platte auf (sie sinken, bis eine Fingerspitze anliegt), die übrigen weichen ihr nur aus
		var flat: bool = phase == Phase.WORK and act != "stock" and h["grip"] == "flat" and float((goal["at"] as Vector3).y) < _top + 0.06 and _phase_t > 0.7
		h["lift"] = move_toward(float(h.get("lift", 0.0)), 0.0, 0.0 if flat else delta * 0.1)
		_place(sk, s, hand, want)
		_fingers(sk, s, h, k)
		# Kleine Leute reichen nicht ganz hin, große drücken durch: Sinkt eine Fingerspitze in die Platte, kommt die ganze Hand hoch
		if act != "stock" and weight >= 0.99:
			var pen := _sunk(sk, s, to_sk.affine_inverse())
			if pen > 0.0 or flat:
				h["lift"] = maxf(float(h["lift"]) + clampf(pen, -0.12 * delta, 1.55 * delta), -0.05)
				_place(sk, s, hand, want)
	last_ms = (Time.get_ticks_usec() - began) * 0.001


## Arm zum Ziel, Hand in ihre Richtung.
func _place(sk: Skeleton3D, s: String, hand: int, want: Quaternion) -> void:
	var h: Dictionary = _hand[s]
	var at: Vector3 = h["at"]
	at.y += float(h["lift"])
	LimbIK.reach(sk, _bone(sk, "DEF-upper_arm." + s), _bone(sk, "DEF-forearm." + s), hand, at, Vector3((-1.0 if s == "R" else 1.0) * 0.75, -1.0, -0.35), weight)
	var g := sk.get_bone_global_pose(hand)
	var sc := g.basis.get_scale()
	g.basis = Basis(g.basis.orthonormalized().get_rotation_quaternion().slerp(want, weight)).scaled_local(sc)
	sk.set_bone_global_pose(hand, g)


## Wie tief steckt die Hand in der Platte (m)? Gemessen an Handgelenk und Fingerspitzen, nur was über der Theke liegt. Negativ: so weit ist sie weg.
func _sunk(sk: Skeleton3D, s: String, back: Transform3D) -> float:
	var deep := -0.10
	for f: String in TIPS:
		var g := sk.get_bone_global_pose(_bone(sk, f + s))
		var p: Vector3 = back * (g.origin + g.basis.y.normalized() * float(TIPS[f]))
		# vor der Kante steigt die Grenze schräg an, sonst springt die Hand beim Hinübergreifen
		deep = maxf(deep, _top + 0.007 - maxf(0.0, edge - 0.01 - p.z) * 2.5 - p.y)
	return minf(deep, 0.12)


## Rechnet je Griff die Drehung jedes Fingerglieds einmal vor (lokal, gegen die Ruhelage).
func _prepare_fingers(sk: Skeleton3D) -> void:
	_curls = finger_table(sk)


## Griff + Seite -> {Fingerknochen: Drehung}, für dieses Skelett gerechnet (auch für den Überfall, `HoldupAct`).
static func finger_table(sk: Skeleton3D) -> Dictionary:
	var table := {}
	for s: String in SIDES:
		var sg := 1.0 if s == "R" else -1.0
		var hand := sk.get_bone_global_rest(sk.find_bone("DEF-hand." + s)).basis.orthonormalized()
		for g: String in GRIPS:
			var out := {}
			for f: String in ["f_index", "f_middle", "f_ring", "f_pinky"]:
				for i in 3:
					var b := sk.find_bone("DEF-%s.%02d.%s" % [f, i + 1, s])
					var up := sk.get_bone_global_rest(sk.get_bone_parent(b)).basis.orthonormalized()
					var deg: float = GRIPS[g][1 if f == "f_index" else 0][i]
					out[b] = Quaternion((up.inverse() * hand.z).normalized(), sg * deg_to_rad(deg)) * sk.get_bone_rest(b).basis.get_rotation_quaternion()
			var above := hand.get_rotation_quaternion()          # Drehung des Knochens darüber, schon gebeugt
			for i in 3:
				var b := sk.find_bone("DEF-thumb.%02d.%s" % [i + 1, s])
				var rest := sk.get_bone_global_rest(b).basis.orthonormalized()
				var now := above * sk.get_bone_rest(b).basis.get_rotation_quaternion()
				if THUMBS.has(g):
					var d: Vector3 = THUMBS[g][i]
					var goal := (hand * Vector3(-sg * d.x, d.y, d.z)).normalized()
					now = Quaternion(rest.y.normalized(), goal) * rest.get_rotation_quaternion()
				out[b] = above.inverse() * now
				above = now
			table[g + s] = out
	return table


func _fingers(sk: Skeleton3D, s: String, h: Dictionary, k: float) -> void:
	var goal: Dictionary = _curls[String(h["grip"]) + s]
	if not h.has("q"):
		h["q"] = goal.duplicate()
	var cur: Dictionary = h["q"]
	for b: int in goal:
		var q: Quaternion = (cur[b] as Quaternion).slerp(goal[b], k)
		cur[b] = q
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(q, weight))


# --- Blick -----------------------------------------------------------------------------------------------------------------------

func _player_dist() -> float:
	if ped.player_ref == null or not is_instance_valid(ped.player_ref):
		return INF
	return (ped.player_ref as Node3D).global_position.distance_to(ped.global_position)


## Kommt der Spieler in den Raum: kurz hinsehen und nicken (höchstens alle `NOD_COOL` Sekunden, nie mit dem Rücken zu ihm).
func _watch_door(delta: float) -> void:
	_nod_cool -= delta
	var inside := false
	if ped.player_ref != null and is_instance_valid(ped.player_ref):
		var p := _room.global_transform.affine_inverse() * (ped.player_ref as Node3D).global_position
		inside = absf(p.x) < _half.x and absf(p.z) < _half.y and absf(p.y) < 2.5
	if inside and not _seen_player and _nod_cool <= 0.0:
		_nod_in = 0.7
		_gaze_mode = "player"
		_gaze_t = 3.0
	_seen_player = inside
	if _nod_in > 0.0:
		_nod_in -= delta
		if _nod_in <= 0.0 and ped.figure_life != null and _away() < deg_to_rad(80.0):
			ped.figure_life.nod_t = 0.0
			_nod_cool = NOD_COOL
			nods += 1


func _look(sk: Skeleton3D, delta: float) -> void:
	_gaze_t -= delta
	if _gaze_t <= 0.0:
		_gaze_t = _rng.randf_range(1.6, 4.2)
		var work: float = float(ACTS[act]["eyes"]) if act != "" else 0.0
		var close := _player_dist()
		if _rng.randf() < work * (0.45 if close < 2.6 else 0.85):
			_gaze_mode = "work"
		elif close < 6.0 and _rng.randf() < 0.75:
			_gaze_mode = "player"
		else:
			_gaze_mode = "guest"
			_gaze_at = _guest()
	var target := Vector3.INF
	var down := deg_to_rad(-26.0)
	match _gaze_mode:
		"work":
			if act != "" and phase == Phase.WORK and float(ACTS[act]["eyes"]) > 0.0 and not (_hand["R"] as Dictionary).is_empty():
				target = ((_hand["R"]["at"] as Vector3) + (_hand["L"]["at"] as Vector3)) * 0.5 + Vector3(0, 0.05, 0.12)
				down = deg_to_rad(-44.0)
		"player":
			if _player_dist() < 8.0:
				target = sk.global_transform.affine_inverse() * ((ped.player_ref as Node3D).global_position + Vector3(0, 1.6, 0))
		"guest":
			if _gaze_at != Vector3.INF:
				target = sk.global_transform.affine_inverse() * _gaze_at
	var want_w := 0.0
	var want := Vector2.ZERO
	if target != Vector3.INF:
		var d := target - Vector3(0, 1.62, 0.05)
		var yaw := atan2(d.x, d.z)
		if absf(yaw) < deg_to_rad(105.0):
			want_w = 1.0
			want = Vector2(clampf(yaw, -1.2, 1.2), clampf(atan2(d.y, Vector2(d.x, d.z).length()), down, 0.35))
	_gaze_w = move_toward(_gaze_w, want_w, delta * 2.2)
	if _gaze_w <= 0.0:
		_gaze = Vector2(ped.look_pose.yaw, ped.look_pose.pitch)
		return
	if want_w > 0.0:
		_gaze = _gaze.lerp(want, 1.0 - exp(-delta * 5.5))
	# über den Blick der Figur legen (sie setzt ihn jeden Schritt neu); die Neigung des Rumpfs hebt der Kopf auf
	var lp := ped.look_pose
	var f := smoothstep(0.0, 1.0, _gaze_w)
	lp.yaw = lerpf(lp.yaw * lp.weight, _gaze.x - _twist, f)
	lp.pitch = lerpf(lp.pitch * lp.weight, _gaze.y + _lean, f)
	lp.weight = 1.0


## Augenhöhe des nächsten Kunden im Raum (seine Figuren sind Geschwister des Mitarbeiters), sonst irgendwo in den Laden.
func _guest() -> Vector3:
	var best := INF
	var out := Vector3.INF
	for n: Node in _room.get_children():
		if n == ped or not n is Pedestrian:
			continue
		var d := (n as Pedestrian).global_position.distance_to(ped.global_position)
		if d < best and d < 7.0:
			best = d
			out = (n as Pedestrian).global_position + Vector3(0, 1.55, 0)
	if out == Vector3.INF:
		out = _room.global_transform * (place * Vector3(_rng.randf_range(-1.6, 1.6), 1.45, 3.0))
	return out

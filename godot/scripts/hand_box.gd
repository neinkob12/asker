class_name HandBox
extends RefCounted
## Faustkampf aus Aufnahmen echter Boxer (Auftrag 67). Beide Arme und der Kopf kommen aus `data/schlaege.bin` (`tools/build_punches.py`, CMU):
## Schulter, Oberarm, Unterarm, Handgelenk, Gegenhand. Dieses Skript spielt sie ab und tut nur dreierlei dazu:
##   Ziel       Zum Treffer hin wird der Arm sanft dorthin gezogen, wo der Schlag treffen soll (Fadenkreuz in der Tiefe `depth`).
##   Übergang   Beginnt eine neue Bewegung, klingt der Abstand zur alten samt Tempo ab (`_off`, `_vel`): Eine Serie fließt, nichts kehrt erst zurück.
##   Körper     Trifft die Faust, bremst sie, statt durch den Gegner zu fahren (`landed`).
## Alles im Raum der Hände (m). Beschreibung: docs/haende.md, „Schläge aus Aufnahmen“.

const FILE := "res://data/schlaege"
const FRAME := 32                     # Zahlen je Bild: 2 Arme × (Schulter 3, Oberarm 3, Unterarm 3, Hand 4), Kopf 6
## Echte Fäuste stehen am Kinn und wären aus den Augen kaum zu sehen. Die Hände rücken darum von `CHIN` (Deckung der Aufnahmen) nach `HOME` (im Bild),
## und wie weit sie von dort zur Seite und nach hinten ausholen, ist weich begrenzt (`REACH_OUT`). Rechts, links gespiegelt.
const CHIN := Vector3(0.14, -0.29, -0.1)
const HOME := Vector3(0.165, -0.19, -0.45)
const REACH_OUT := 0.3
const REACH_BACK := 0.17              # nach dem Treffer enger: Die Faust fährt nicht durch die Gegenhand
const WRIST := 0.3                    # so viel vom Knick des Handgelenks bleibt (die Aufnahmen kennen keine Faust)
const BODY_LOW := 0.2                 # Körperschlag: so weit unter dem Fadenkreuz kommt er an (m)
const GUARD_ROLL := 0.75              # in der Deckung zeigen die Daumen nach oben und zueinander (rad, die Aufnahmen drehen sie nach unten)
## Geballte Faust der echten Hand: Gelenkwinkel wie `HandGrip.pose`. Gerechnet: Kuppen in der Handfläche, Daumen quer über Zeige- und Mittelfinger.
const FIST_REAL := [71.0, 112.0, 80.0, 67.0, 112.0, 80.0, 71.0, 105.0, 68.0, 80.0, 97.0, 56.0, 3.0, 1.0, -1.5, -4.5, 29.0, 2.0, 71.0, 8.5, -12.0, -7.0, 77.5]
const OFF_HAND := 0.55                # so viel ihrer Bewegung zeigt die Gegenhand, der Rest ist Deckung
const OFF_TURN := 0.25                # und so viel davon zeigen ihr Unterarm und ihre Faust (sonst schwenkt der Ellbogen durchs Bild)
const OFF_REACH := 0.11
const BACK := [0.05, 0.38]             # so lange nach dem Treffer (s) geht es in die Deckung über
const UPPER := [0.27, 0.5]            # Länge des Oberarms (m); passt sie nicht, kommt die Schulter mit. Bewusst länger als echt: Mit 0,36 m ragt er dick ins Bild
const BEND_MAX := 34.0                # so weit knickt das Handgelenk höchstens (Grad)
const APART := 0.105                  # so weit bleibt die Gegenhand von Schlagfaust und Unterarm weg (m)
const TUCK := [0.4, 0.42]              # gerade Schläge: Unterarm höchstens so weit quer, mindestens so weit steigend (abstehende Ellbogen füllen das Bild)
const SWAY := 0.5                     # so viel vom Pendeln der Boxer zeigt die Deckung
## Block (rechte Maustaste): dieselbe Deckung aus der Aufnahme, nur hoch und eng. Handgelenke vor den Schläfen, Unterarme fast senkrecht, Handrücken nach vorn.
const BLOCK_AT := Vector3(0.095, -0.115, -0.36)
const BLOCK_FORE := Vector3(-0.1, 1.0, -0.16)
const BLOCK_GIVE := Vector3(-0.012, -0.03, 0.085)      # so weit drückt ein Schlag die Unterarme zu dir (m)
const AIM_FROM := 0.25                # ab diesem Anteil des Wegs zum Treffer zieht das Ziel
const AIM_BACK := 0.32                # so lange danach (s) lässt es wieder los
const BRAKE := 0.3                    # so viel vom weiteren Weg bleibt der Faust gleich nach einem Treffer
const HEAD_TURN := 0.26               # Anteil der gemessenen Kopfbewegung, den die Kamera mitmacht
const HEAD_MOVE := 0.35

const PATH := "user://schlaege.cfg"
static var on := -1                   # −1 = aus den Startangaben (`-- --schlag=neu|alt`)
static var _head := {}
static var _data := PackedFloat32Array()
static var _kinds := {}
static var _chin := []                # mittlerer Ort beider Hände in der Deckungsschleife

var hands: Hands
var kind := "guard"
var clip := 0
var flip := false
var time := 0.0
var cam_rot := Vector3.ZERO
var cam_pos := Vector3.ZERO
var out: Array = [{}, {}]             # je Arm {sh, e, w, q} dieses Bildes
var _clock := 0.0
var _seen: Array = [{}, {}]           # zuletzt gezeigte Lage je Arm, für das Tempo beim Übergang
var _speed: Array = [{}, {}]
var _off: Array = [{}, {}]
var _bump := true
var _closed := false                  # Block oben
var _active := false
var _last := {}                       # Art → zuletzt gezeigte Aufnahme
var _rate := 12.0
var _give := Vector3.ZERO             # abgefangener Schlag: Feder der Unterarme (Weg, Tempo)


static func enabled() -> bool:
	if on < 0:
		on = maxi(_asked(), 0)
	return on == 1


## Startangabe `-- --schlag=neu|alt`: 1, 0 oder −1 (nichts gesagt)
static func _asked() -> int:
	var args := OS.get_cmdline_user_args()
	return 1 if args.has("--schlag=neu") else (0 if args.has("--schlag=alt") else -1)


static func force(yes: bool) -> void:
	on = 1 if yes else 0


## Schalter im Pausenmenü (Vorschlag, aus bis zum Ja des Spielers). Wirkt sofort und wird auf dem Gerät gemerkt; eine Startangabe geht vor.
static func setup(main: Node) -> void:
	var tool_run := main.get_tree().get_script() != null
	if not tool_run and _asked() < 0:
		force(remembered())
	main.player.hands.set_boxing(enabled())
	main.menus.add_pause_toggle("Neue Schläge", func() -> int: return 1 if enabled() else 0, func(v: int) -> void:
		force(v == 1)
		main.player.hands.set_boxing(v == 1)
		if not tool_run:
			remember(v == 1), ["aus", "an"])
	main.menus.pause_toggles.push_front(main.menus.pause_toggles.pop_back())       # oben in der Liste, zum Vergleichen


static func remember(yes: bool, path := PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("kampf", "neue_schlaege", yes)
	cfg.save(path)


static func remembered(path := PATH) -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(path) == OK and bool(cfg.get_value("kampf", "neue_schlaege", false))


func _init(h: Hands) -> void:
	hands = h
	if _head.is_empty():
		_head = JSON.parse_string(FileAccess.get_file_as_string(FILE + ".json"))
		_data = FileAccess.get_file_as_bytes(FILE + ".bin").to_float32_array()
		for i in (_head["clips"] as Array).size():
			var k := String(_head["clips"][i]["kind"])
			if not _kinds.has(k):
				_kinds[k] = []
			(_kinds[k] as Array).append(i)
		var info: Dictionary = _head["clips"][_kinds["guard"][0]]
		for i in 2:
			var sum := Vector3.ZERO
			for n in int(info["n"]):
				sum += _wrist(_data.slice(int(info["off"]) + n * FRAME, int(info["off"]) + (n + 1) * FRAME), i)
			_chin.append(sum / float(info["n"]))
	clip = _kinds["guard"][0]


static func _wrist(x: PackedFloat32Array, i: int) -> Vector3:
	var o := i * 13
	return Vector3(x[o], x[o + 1], x[o + 2]) + Vector3(x[o + 3], x[o + 4], x[o + 5]).normalized() * HandFight.UPPER_ARM \
		+ Vector3(x[o + 6], x[o + 7], x[o + 8]).normalized() * HandMesh.elbow_z()


static func has(k: String) -> bool:
	return _kinds.has(k)


static func count(k: String) -> int:
	return (_kinds[k] as Array).size() if _kinds.has(k) else 0


## Führt diese Bewegung gerade die Hände? (leere Hände in der Deckung oder in einem Faustschlag)
func drives() -> bool:
	return hands.mode == Hands.Mode.BLOCK or (hands.mode == Hands.Mode.GUARD and (hands.punch_t < 0.0 or has(hands.punch_kind)))


## Ein Schlag landet auf der Deckung.
func block_hit(s: float) -> void:
	_give.y = maxf(_give.y, 0.0) + 24.0 * s


## Deckung zu: aus der ruhigen Deckung heraus gerechnet, das leichte Pendeln bleibt.
func _block(x: PackedFloat32Array, i: int) -> Dictionary:
	var a := _guard(x, i)
	var mir := Vector3(-1.0 if i == 0 else 1.0, 1, 1)
	var give := BLOCK_GIVE * _give.x * (1.0 if i == 0 else 0.8)
	var w := (a["w"] as Vector3) * 0.4 + (HOME * 0.6 + BLOCK_AT - HOME + give) * mir
	var fore := (BLOCK_FORE * mir).normalized().slerp(((a["w"] as Vector3) - (a["e"] as Vector3)).normalized(), 0.12)
	fore = Quaternion(Vector3.RIGHT, 0.22 * _give.x) * fore
	a["w"] = w
	a["e"] = w - fore * HandMesh.elbow_z()
	a["q"] = HandFight.hand_basis(fore, Vector3(0.55, 0.0, -0.85) * mir).get_rotation_quaternion()
	return a


## Neuer Schlag: `pick` ≥ 0 nimmt genau diese Aufnahme (Prüfungen und Filme), sonst eine andere als beim letzten Mal.
func strike(k: String, side: int, rng: RandomNumberGenerator, pick := -1) -> void:
	var list: Array = _kinds[k]
	var n := pick
	if n < 0:
		n = 0
		if rng != null and list.size() > 1:
			n = rng.randi_range(0, list.size() - 2)
			if n >= int(_last.get(k, list.size())):
				n += 1
	_last[k] = n
	kind = k
	clip = list[n % list.size()]
	flip = int(_head["clips"][clip]["side"]) != side
	_bump = true


func _sample(t: float, c: int, mirrored: bool) -> PackedFloat32Array:
	var info: Dictionary = _head["clips"][c]
	var n := int(info["n"])
	var f := t * float(_head["fps"])
	if String(info["kind"]) == "guard":
		f = fposmod(f, float(n))
	else:
		f = clampf(f + float(_head["pre"]) * float(_head["fps"]), 0.0, n - 1.0)
	var i := mini(int(f), n - 1)
	var u := f - i
	var a := int(info["off"]) + i * FRAME
	var b := int(info["off"]) + (((i + 1) % n) if String(info["kind"]) == "guard" else mini(i + 1, n - 1)) * FRAME
	var x := PackedFloat32Array()
	x.resize(FRAME)
	for j in FRAME:
		x[j] = lerpf(_data[a + j], _data[b + j], u)
	if mirrored:
		var y := x.duplicate()
		for s in 2:
			var from := (1 - s) * 13
			var to := s * 13
			for j in 13:
				y[to + j] = x[from + j] * (-1.0 if j in [0, 3, 6, 10, 11] else 1.0)
		for j in [27, 28, 29]:
			y[j] = -x[j]
		return y
	return x


## Arm `i` der Aufnahme in unseren Längen und an unserem Platz im Bild: {sh, e, w, q}
func _arm(x: PackedFloat32Array, i: int, reach := REACH_OUT, guard := false) -> Dictionary:
	var o := i * 13
	var mir := Vector3(-1.0 if i == 0 else 1.0, 1, 1)
	var sh := Vector3(x[o], x[o + 1], x[o + 2])
	var fore := Vector3(x[o + 6], x[o + 7], x[o + 8]).normalized()
	var dev := _wrist(x, i) - ((_chin[i] as Vector3) if guard else CHIN * mir)
	var front := minf(dev.z, 0.0)                       # nach vorn ist frei, sonst wird es zum Rand hin zäh
	if reach > OFF_REACH:
		dev.z = maxf(dev.z, 0.0)
	else:
		front = 0.0
	if reach < REACH_OUT:                              # auf dem Rückweg nicht dicht am Auge vorbei
		dev.z *= 0.35
	if guard:
		dev *= SWAY
	var l := dev.length()
	dev = dev * (reach * tanh(l / reach) / maxf(l, 0.0001)) + Vector3(0, 0, front)
	var w := (HOME if HandStyle.flag("real") else HOME + Vector3(0, 0, -0.03)) * mir + dev      # die älteren Hände sind größer
	var q := Quaternion(x[o + 9], x[o + 10], x[o + 11], x[o + 12]).normalized()
	q = Quaternion.IDENTITY.slerp(Quaternion(q * Vector3(0, 0, -1), fore), 1.0 - WRIST) * q      # Faust und Unterarm in eine Linie
	return {"sh": sh, "e": w - fore * HandMesh.elbow_z(), "w": w, "q": q}


func _guard(x: PackedFloat32Array, i: int) -> Dictionary:
	var a := _arm(x, i, REACH_OUT, true)
	_roll(a, i, 1.0)
	return a


static func _roll(a: Dictionary, i: int, u: float) -> void:
	a["q"] = (a["q"] as Quaternion) * Quaternion(Vector3.FORWARD, GUARD_ROLL * u * (-1.0 if i == 0 else 1.0))


## Finger der Faust im gewählten Stil
static func fist() -> PackedFloat32Array:
	return PackedFloat32Array(FIST_REAL) if HandStyle.flag("real") else HandGrip.from_curl(PackedFloat32Array([1, 1, 1, 1, 1]))


static func _between(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	return {"sh": (a["sh"] as Vector3).lerp(b["sh"], u), "e": (a["e"] as Vector3).lerp(b["e"], u), "w": (a["w"] as Vector3).lerp(b["w"], u),
		"q": (a["q"] as Quaternion).slerp(b["q"], u)}


static func _knuckle(a: Dictionary) -> Vector3:
	return (a["w"] as Vector3) + (a["q"] as Quaternion) * Hands.knuckle()


## Arm verschieben: die Faust ganz, Ellbogen und Schulter nur zum Teil (der Rumpf geht mit)
static func _shift(a: Dictionary, by: Vector3, body := 0.6) -> void:
	a["w"] = (a["w"] as Vector3) + by
	a["e"] = (a["e"] as Vector3) + by * lerpf(body, 1.0, 0.5)
	a["sh"] = (a["sh"] as Vector3) + by * body


## Längen wieder herstellen: Die Hand und die Richtung des Unterarms bleiben; die Schulter bleibt unter dem Bild und kommt mit, wenn der Arm zu lang würde
static func _fit(a: Dictionary) -> void:
	var w: Vector3 = a["w"]
	var e := w + ((a["e"] as Vector3) - w).normalized() * HandMesh.elbow_z()
	var sh: Vector3 = a["sh"]
	sh = Vector3(sh.x, minf(sh.y, -0.2) - 0.07, maxf(sh.z, -0.02) + 0.05)
	var up := sh - e
	if up.length() < UPPER[0] or up.length() > UPPER[1]:
		sh = e + up.normalized() * clampf(up.length(), UPPER[0], UPPER[1])
	var q: Quaternion = a["q"]
	var turn := Quaternion(q * Vector3(0, 0, -1), (w - e).normalized())
	var bend := turn.get_angle()
	if bend > deg_to_rad(BEND_MAX):
		a["q"] = Quaternion(turn.get_axis().normalized(), bend - deg_to_rad(BEND_MAX)) * q
	a["e"] = e
	a["sh"] = sh


## Ellbogen an den Körper: Hand und Faustrichtung bleiben, der Unterarm kommt mehr von unten
static func _tuck(a: Dictionary, u: float) -> void:
	var fore := ((a["w"] as Vector3) - (a["e"] as Vector3)).normalized()
	var want := Vector3(clampf(fore.x, -TUCK[0], TUCK[0]), maxf(fore.y, TUCK[1]), minf(fore.z, -0.5)).normalized()
	a["e"] = (a["w"] as Vector3) - fore.slerp(want, u) * HandMesh.elbow_z()


## Die Gegenhand weicht aus, wenn Schlagfaust oder Unterarm ihr zu nah kommen
static func _part(a: Dictionary, b: Dictionary) -> void:
	var mid := Hands.knuckle() * 0.55
	var other := (b["w"] as Vector3) + (b["q"] as Quaternion) * mid
	var mine := (a["w"] as Vector3) + (a["q"] as Quaternion) * mid
	var c := Geometry3D.get_closest_point_to_segment(other, a["w"], a["e"])
	if mine.distance_to(other) < c.distance_to(other):
		c = mine
	var d := other - c
	if d.length() < APART and d.length() > 0.001:
		var by := d.normalized() * (APART - d.length())
		for k in ["w", "e", "sh"]:
			b[k] = (b[k] as Vector3) + by


## Ort vor dem Kopf → Raum der Hände. Der Blick dreht im Schlag mit (`cam_rot`): Ohne das träfe die Faust die Bildmitte und damit neben den Gegner.
func _aim(v: Vector3) -> Vector3:
	var turn := Basis.from_euler(hands.cam_rot * (PI / 180.0))
	return Hands.from_cam(turn.inverse() * (v - hands.cam_pos))


## Lage beider Arme zur Zeit `t` des Schlags (ohne Übergang).
func _pose(t: float) -> Array:
	var x := _sample(t, clip, flip)
	var side := hands.punch_side if hands.punch_t >= 0.0 else 1
	if kind == "guard":
		if hands.mode == Hands.Mode.BLOCK:
			return [_block(x, 0), _block(x, 1)]
		return [_guard(x, 0), _guard(x, 1)]
	var hit := HandFight.hit_time(kind)
	var reach := lerpf(REACH_OUT, REACH_BACK, smoothstep(0.0, 0.1, t - hit))
	var both := [_arm(x, 0, reach), _arm(x, 1, reach)]
	if kind == "jab" or kind == "over":
		_tuck(both[side], smoothstep(0.1, 0.8, t / hit))
	cam_rot = Vector3(x[26], x[27], x[28]) * HEAD_TURN
	cam_pos = Vector3(x[29], x[30], x[31]) * HEAD_MOVE
	var g := _sample(_clock, _kinds["guard"][0], false)
	var off := 1 - side
	var calm := _guard(g, off)
	var moved := _arm(x, off, OFF_REACH)
	_roll(moved, off, 1.0)
	var o := _between(calm, moved, OFF_TURN)
	var at := (calm["w"] as Vector3).lerp(moved["w"], OFF_HAND)
	o["e"] = (o["e"] as Vector3) + at - (o["w"] as Vector3)
	o["w"] = at
	both[off] = o
	var a: Dictionary = both[side]
	if hands._strike_landed and t > hit:              # der Körper hält die Faust auf, sie kommt auf ihrer Bahn erst danach wieder frei
		var h := _arm(_sample(hit, clip, flip), side)
		var way := _knuckle(a) - _knuckle(h)
		_shift(a, way * (lerpf(BRAKE, 1.0, smoothstep(0.06, 0.26, t - hit)) - 1.0), 0.3)
	var low := kind == "body"                         # tief: Der Arm sinkt früh, damit die Faust am Ende nach vorn geht und nicht nach unten
	var w := smoothstep(0.0 if low else AIM_FROM, 0.75 if low else 1.0, t / hit) if t < hit else 1.0 - smoothstep(0.02, AIM_BACK, t - hit)
	if w > 0.0:
		var goal := _aim(Vector3(0.0, -BODY_LOW if low else 0.0, -hands.punch_depth))
		_shift(a, (goal - _knuckle(_arm(_sample(hit, clip, flip), side))) * w)
	var home := smoothstep(BACK[0], BACK[1], t - hit)
	for i in 2:
		if i == side:
			_roll(both[i], i, 1.0 - smoothstep(0.0, 0.9, t / hit))
		both[i] = _between(both[i], _guard(g, i), home)
	cam_rot *= 1.0 - home
	cam_pos *= 1.0 - home
	return both


## Ein Bild weiter. Danach stehen beide Arme in `out`.
func step(dt: float) -> void:
	_clock += dt
	var g := HandFight.spring(Vector3(_give.x, 0, 0), Vector3(_give.y, 0, 0), Vector3.ZERO, 24.0, 0.45, dt)
	_give = Vector3((g[0] as Vector3).x, (g[1] as Vector3).x, 0)
	var closed := hands.mode == Hands.Mode.BLOCK
	if closed != _closed:
		_closed = closed
		_bump = true
	var striking := hands.punch_t >= 0.0
	if not _active or (not striking and kind != "guard" and hands.charge <= 0.0):
		_active = true
		_bump = true
		if not striking:
			kind = "guard"
			clip = _kinds["guard"][0]
			flip = false
	if not striking and hands.charge > 0.0 and kind != "heavy":
		strike("heavy", 1, null)
	if striking:
		time = hands.punch_t * HandFight.length(kind, false)
	elif kind == "heavy":
		time = lerpf(-0.24, 0.0, smoothstep(0.0, 1.0, hands._charge_cur))      # Ausholen: die Aufnahme vor dem Schlag, so weit wie gehalten
	else:
		time = _clock
	var now := _pose(time)
	if _bump:
		_bump = false
		var was := _pose(time - 1.0 / 60.0)
		now = _pose(time)
		_rate = 4.8 / HandFight.hit_time(kind) if striking else (20.0 if closed else 11.0)
		for i in 2:
			var c := _shown(i)
			var off := {}
			for k in ["sh", "e", "w"]:
				var v: Vector3 = _speed[i].get(k, Vector3.ZERO)
				off[k] = [(c[k] as Vector3) - now[i][k], v - ((now[i][k] as Vector3) - was[i][k]) * 60.0]
			var q := (c["q"] as Quaternion) * (now[i]["q"] as Quaternion).inverse()
			off["q"] = [_log(q), Vector3.ZERO]
			_off[i] = off
	else:
		for i in 2:
			for k in _off[i]:
				_off[i][k] = _decay(_off[i][k][0], _off[i][k][1], _rate, dt)
	for i in 2:
		var a: Dictionary = now[i]
		var left := 1.0
		if striking and i == hands.punch_side:       # im Treffer ist vom Übergang nichts mehr da
			left = 1.0 - smoothstep(0.45, 1.0, time / HandFight.hit_time(kind))
		if not (_off[i] as Dictionary).is_empty():
			for k in ["sh", "e", "w"]:
				a[k] = (a[k] as Vector3) + (_off[i][k][0] as Vector3) * left
			a["q"] = _exp((_off[i]["q"][0] as Vector3) * left) * (a["q"] as Quaternion)
		_fit(a)
		out[i] = a
	if striking:
		_part(out[hands.punch_side], out[1 - hands.punch_side])
	_watch(dt)


## Auch wenn etwas anderes die Hände führt: Tempo merken, damit der nächste Übergang mit Schwung beginnt.
func idle(dt: float) -> void:
	if _active or not striking_kind():
		kind = "guard"
		clip = _kinds["guard"][0]
		flip = false
	_active = false
	_watch(dt)


func striking_kind() -> bool:
	return hands.punch_t >= 0.0 and kind == hands.punch_kind


func _watch(dt: float) -> void:
	for i in 2:
		var c: Dictionary = out[i] if _active else _shown(i)
		if dt > 0.0001 and not (_seen[i] as Dictionary).is_empty():
			for k in ["sh", "e", "w"]:
				_speed[i][k] = (((c[k] as Vector3) - _seen[i][k]) / dt).limit_length(12.0)
		_seen[i] = c.duplicate()


func _shown(i: int) -> Dictionary:
	return {"sh": hands.cur_sh[i], "e": hands.arm_joints(i)[1], "w": hands.cur_p[i], "q": Hands._arm_basis(hands.cur_r[i]).get_rotation_quaternion()}


static func _decay(x: Vector3, v: Vector3, w: float, dt: float) -> Array:
	var b := v + x * w
	var e := exp(-w * dt)
	return [(x + b * dt) * e, (v - b * w * dt) * e]


static func _log(q: Quaternion) -> Vector3:
	var p := q if q.w >= 0.0 else -q
	var a := p.get_angle()
	return Vector3.ZERO if a < 0.00001 else p.get_axis() * a


static func _exp(v: Vector3) -> Quaternion:
	var a := v.length()
	return Quaternion.IDENTITY if a < 0.00001 else Quaternion(v / a, a)

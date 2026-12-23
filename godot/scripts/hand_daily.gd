class_name HandDaily
extends RefCounted
## Alltagsgriffe der Ego-Hände, neue Bewegung (Auftrag 59, `--anim=neu`): Handy, Übergabe, Geld nehmen, Joint und der Griff nach Dingen
## (Tür, Aufheben, Schalter). Reine Bildsache: Die Tasten wirken sofort, nichts hier hält den Spieler auf.
##
## Der Gegenstand läuft auf einer Bahn aus Abständen zu seiner Ruhelage (`HandsBalance.PROPS`): [Sekunde, Ort (m, Kamerabild), Drehung (Grad)].
## Er kommt aus der Tasche und geht dorthin zurück, sichtbar ist er nur, solange die Hand ihn wirklich hält.
const POCKET_P := Vector3(0.24, -0.56, 0.1)
const POCKET_R := Vector3(-42.0, 24.0, -34.0)
const SEEN := 0.13                       # ab hier (s) liegt der Gegenstand in der Hand, vorher ist sie noch in der Tasche
const AWAY := 0.26                       # so lange geht er zurück in die Tasche
const AWAY_SEEN := 0.17
const HOLD := 20.0                       # längere Dauern gelten als „bleibt so“ (Bilder, Prüfungen)
const REACH := {"out": 0.15, "grip": 0.21, "back": 0.46}
## Hand am Ziel: flach nach vorn gestreckt, danach zugegriffen
const REACH_POSE := {"k": Vector3(0.085, -0.15, -0.68), "h": Vector3(-0.12, 0.12, -1.0), "b": Vector3(0.45, 0.85, 0.15), "e": Vector3(0.3, -0.46, -0.3), "c": 0.2}

var hands: Node
var kind := ""                           # "phone", "goods", "cash", "joint" oder leer
var glow := 0.0                          # Zug am Joint 0..1
var _t := 0.0
var _dur := 0.0
var _out := -1.0                         # Sekunden seit dem Wegstecken, −1 = noch in Gebrauch
var _keys: Array = []
var _show: Array = []                    # [[von, bis, Gegenstand]] sichtbar in dieser Zeit
var _reach := -1.0
var _reach_side := 1
var _body: Node


func _init(h: Node) -> void:
	hands = h


## `dur` 0 = bleibt, bis `leave` kommt.
func start(what: String, dur: float) -> void:
	kind = what
	_t = 0.0
	_out = -1.0
	_dur = dur
	_reach = -1.0
	glow = 0.0
	hands.motion.bump()
	var hold := dur <= 0.0 or dur >= HOLD
	if hold:
		_keys = _raise(0.42, Vector3.ZERO)
		_show = [[SEEN, INF, what]]
		_show_props("")
		return
	match what:
		"phone":
			_keys = _raise(minf(0.42, dur * 0.6), Vector3.ZERO)
			_show = [[SEEN, INF, what]]
		"joint":
			var a := minf(dur * 0.24, 0.5)
			var low := Vector3(0.07, -0.1, -0.07)
			_keys = _raise(a, low)
			_keys.append([a + 0.22 * minf(dur, 1.0), Vector3(-0.008, 0.008, -0.02), Vector3(4, 0, 0)])
			_keys.append([dur - 0.3 * minf(dur, 1.0), Vector3(-0.004, 0.004, -0.025), Vector3(2, 0, 0)])
			_keys.append([dur, low, Vector3(-8, 6, -6)])
			_show = [[SEEN, INF, what]]
		"goods":
			if dur >= 1.2:                   # Handel: Ware hin, Geld zurück
				var s := dur / 1.5
				_keys = _raise(0.34 * s, Vector3(0.02, -0.05, 0.1))
				_keys += [[0.56 * s, Vector3(-0.03, 0.03, -0.1), Vector3(6, 0, 4)], [0.68 * s, Vector3(-0.025, 0.025, -0.1), Vector3(4, 0, 2)],
					[0.86 * s, Vector3(0.015, -0.035, -0.01), Vector3(-6, 4, -8)], [1.04 * s, Vector3(-0.03, 0.02, -0.1), Vector3(4, 0, 6)],
					[1.14 * s, Vector3(-0.026, 0.016, -0.095), Vector3(2, 0, 4)], [dur, Vector3(0.02, -0.06, 0.08), Vector3(-10, 6, -8)]]
				_show = [[SEEN, 0.64 * s, "goods"], [1.08 * s, INF, "cash"]]
			else:
				_take(what, dur)             # kurz: Ware aufnehmen und einstecken
		_:
			_take(what, dur)
	_show_props("")                       # erst sichtbar, wenn die Hand ihn hat


## Aus der Tasche (oder von unten) bis `at`.
func _raise(t: float, at: Vector3) -> Array:
	return [[0.0, POCKET_P, POCKET_R], [minf(SEEN, t * 0.4), POCKET_P + Vector3(0, -0.02, 0), POCKET_R], [t, at, Vector3.ZERO]]


func _take(what: String, dur: float) -> void:
	var g := dur * 0.45
	_keys = [[0.0, Vector3(0.09, -0.24, 0.1), Vector3(-14, 8, -12)], [g, Vector3(-0.025, 0.02, -0.11), Vector3(4, 0, 6)],
		[g + dur * 0.14, Vector3(-0.022, 0.016, -0.105), Vector3(2, 0, 4)], [dur, Vector3(0.05, -0.12, 0.06), Vector3(-12, 8, -12)]]
	_show = [[g + dur * 0.06, INF, what]]


## Wegstecken: Der Gegenstand geht von dort, wo er ist, in die Tasche.
func leave() -> void:
	if kind == "" or _out >= 0.0:
		return
	var now := _at(_keys, _t)
	var last := _held()
	if last == "":
		stop()
		return
	kind = last
	_out = 0.0
	_show_props(last)
	_keys = [[0.0, now[0], now[1]], [AWAY, POCKET_P, POCKET_R]]
	glow = 0.0


## Sofort Schluss (Waffe gezogen, zugeschlagen, etwas anderes genommen).
func stop() -> void:
	if kind != "":
		_show_props("")
	kind = ""
	_out = -1.0
	glow = 0.0
	_reach = -1.0


func _held() -> String:
	for s in _show:
		if _t >= float(s[0]) and _t < float(s[1]):
			return s[2]
	return ""


## Steckt die rechte Hand gerade in einem Alltagsgriff?
func active() -> bool:
	return kind != "" and (hands.is_busy() or (_out >= 0.0 and hands.mode == Hands.Mode.REST and hands.punch_t < 0.0))


func step(dt: float) -> void:
	_listen()
	if kind != "":
		if _out >= 0.0:
			_out += dt
			if _out >= AWAY or not active():
				stop()
				_show_props("")
				return
			_show_props(kind if _out < AWAY_SEEN else "")
		elif not hands.is_busy():
			stop()
		else:
			_t += dt
			_show_props(_held())
			if kind == "joint":
				var a := float(_keys[2][0])
				glow = 1.0 if _keys.size() < 5 else smoothstep(a, float(_keys[3][0]) + 0.1, _t) * (1.0 - smoothstep(_dur - 0.35, _dur - 0.1, _t))
	if _reach >= 0.0:
		_reach += dt
		if _reach >= float(REACH["back"]):
			_reach = -1.0


func _show_props(what: String) -> void:
	var all := {"phone": hands.prop_phone, "goods": hands.prop_goods, "cash": hands.prop_cash, "joint": hands.prop_joint}
	for k in all:
		if all[k] != null:
			(all[k] as Node3D).visible = k == what


## Haltung der rechten Hand.
func pose() -> Dictionary:
	var item := kind
	for s in _show:
		if _out < 0.0 and _t >= float(s[0]) - 0.1:
			item = s[2]
	var o := _at(_keys, _t if _out < 0.0 else _out)
	var ps: Dictionary = HandsBalance.PROPS[item]
	var b: Basis = Hands._melee_basis(ps["d"], ps["e"]) if ps.has("d") else Hands._angles_basis(ps["a"])
	b = Basis.from_euler((o[1] as Vector3) * (PI / 180.0)) * b
	var h: Transform3D = Transform3D(b, Hands.from_cam((ps["p"] as Vector3) + (o[0] as Vector3))) * (hands._hand_in_item(item, 1.0) as Transform3D)
	var j: PackedFloat32Array = hands._grip_of(item, 1)
	if _out < 0.0 and _held() == "" and _t > SEEN:                 # leere Hand: Die Finger gehen auf
		j = j.duplicate()
		for q in j.size():
			j[q] *= 0.55
	return {"p": h.origin, "r": Hands._euler_deg(h.basis), "f": PackedFloat32Array([0.5, 0.5, 0.5, 0.5, 0.5]), "s": 0.0, "j": j, "ik": 1.0, "g": item}


## Abstand [Ort, Drehung] zur Zeit `t`, glatt durch alle Punkte.
static func _at(keys: Array, t: float) -> Array:
	var i := 0
	while i < keys.size() - 2 and t > float(keys[i + 1][0]):
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var span := maxf(float(b[0]) - float(a[0]), 0.001)
	var u := clampf((t - float(a[0])) / span, 0.0, 1.0)
	var out: Array = []
	for c in [1, 2]:
		var va := Vector3.ZERO
		var vb := Vector3.ZERO
		if i > 0:
			va = ((b[c] as Vector3) - (keys[i - 1][c] as Vector3)) / maxf(float(b[0]) - float(keys[i - 1][0]), 0.001)
		if i + 2 < keys.size():
			vb = ((keys[i + 2][c] as Vector3) - (a[c] as Vector3)) / maxf(float(keys[i + 2][0]) - float(a[0]), 0.001)
		out.append(HandFight.arc(a[c], va, b[c], vb, span, u))
	return out


# --- Griff nach Dingen ---

## Der Spieler hat etwas benutzt: Eine freie Hand greift kurz danach. Läuft nebenher und wartet auf nichts.
func reach() -> void:
	if hands.is_busy() or hands.smoke.active() or hands.punch_t >= 0.0 or hands.swing_t >= 0.0 or hands.blocking or hands.reload_progress >= 0.0 or hands.carry_key != "":
		return
	if hands.gun_drawn and not (hands._one_handed() or hands.weapon_hold == "pistol") or hands.aim_amount > 0.1:
		return
	_reach_side = 0 if hands.gun_drawn else 1
	_reach = 0.0


func reaching(i: int) -> bool:
	return _reach >= 0.0 and i == _reach_side and hands.punch_t < 0.0 and hands.swing_t < 0.0 and hands.reload_progress < 0.0 \
		and (hands.mode == Hands.Mode.REST or hands.mode == Hands.Mode.GUN)


func reach_pose(i: int, from: Dictionary) -> Dictionary:
	var w := smoothstep(0.0, float(REACH["out"]), _reach) * (1.0 - smoothstep(float(REACH["grip"]), float(REACH["back"]), _reach))
	var r := REACH_POSE.duplicate()
	r["c"] = lerpf(0.2, 0.75, smoothstep(float(REACH["out"]) * 0.8, float(REACH["grip"]) + 0.03, _reach))
	var to: Dictionary = hands._fist_pose(HandFight.resolve(r, i))
	var out: Dictionary = Hands._mix(from, to, w)
	out["e"] = (from.get("e", to["e"]) as Vector3).lerp(to["e"], w)
	out["fist"] = true
	return out


## Meldet sich beim Spieler an: Jede Benutzung (Tür, Aufheben, Schalter) löst den Griff aus, Leute anzusprechen nicht.
func _listen() -> void:
	var b: Node = hands._player_body
	if b == null or b == _body or not is_instance_valid(b):
		return
	_body = b
	if b.has_signal("interact") and not b.is_connected("interact", hands._on_used):
		b.connect("interact", hands._on_used)

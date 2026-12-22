class_name PedSteps
extends RefCounted
## Übergänge einer Figur (Auftrag 59, „Körper“): Loslaufen, Anhalten, Umdrehen und Drehen im Stand aus Aufnahmen (`mocap.res`,
## Meta `travel` = Weg je Bild, `phase` = Stelle im Doppelschritt). Dazu Kurven: Der Körper dreht mit Schwung und lehnt sich hinein.
##
## Wer ruhig geht, bewegt sich genau so, wie die Aufnahme es vorgibt (kein Rutschen). Wer es eilig hat (Flucht, Verfolgung), behält Tempo
## und Beschleunigung der Spielregeln; die Aufnahme läuft dann so schnell mit, dass die Schritte passen.
## `Pedestrian` ruft `move`, `halt` und `face`; alles andere (andere Zustände, ferne Figuren, `--anim=alt`) bricht den Übergang weich ab.

static var _info := {}                   # Name -> {len, end_yaw, speed: PackedFloat32Array, rest: PackedFloat32Array, travel, phase, top}

var ped: Pedestrian
var on := false                          # aufgenommene Bewegungen an
var kind := ""                           # "", "start", "stop", "turn"
var clip := ""
var t := 0.0
var rate := 1.0
var weight := 0.0                        # Anteil des Übergangs über dem Gehen
var lean := Vector2.ZERO                 # rad: zur Seite (x) und nach vorn (y), für `PedFeet`
var counts := {}                         # wie oft welcher Clip lief (Prüfskripte)
var rng := RandomNumberGenerator.new()    # eigener Zufall: verschiebt keinen anderen Wurf der Figur
var _want_w := 0.0
var _shown := 0.0                        # Anteil, der wirklich im Baum steht
var _slot := 0                           # welcher der beiden Clips gerade gilt
var _mix := 0.0
var _calm := true
var _yaw0 := 0.0
var _yaw_by := 0.0                       # so weit dreht der Übergang
var _way := Vector3.ZERO                 # Laufrichtung beim Anhalten
var _omega := 0.0                        # rad/s, Drehung mit Schwung
var _touched := 0                        # Physikschritt des letzten Aufrufs
var _slot_t := [0.0, 0.0]
var _last_v := Vector3.ZERO


func setup(p: Pedestrian) -> void:
	ped = p
	rng.seed = int(p.look.get("seed", 1)) * 32452843 + 59
	on = p.motion.mocap_speed > 0.0 and MocapStyle.library().has_meta("contact")


static func info(name: String) -> Dictionary:
	if _info.has(name):
		return _info[name]
	var lib := MocapStyle.library()
	var way: PackedVector3Array = (lib.get_meta("travel") as Dictionary)[name]
	var n := way.size()
	var sp := PackedFloat32Array()
	var rest := PackedFloat32Array()
	sp.resize(n)
	rest.resize(n)
	var top := 0.0
	for i in n:
		var a := way[maxi(i - 1, 0)]
		var b := way[mini(i + 1, n - 1)]
		sp[i] = Vector2(b.x - a.x, b.y - a.y).length() * 30.0 / float(mini(i + 1, n - 1) - maxi(i - 1, 0))
		top = maxf(top, sp[i])
	for i in range(n - 2, -1, -1):
		rest[i] = rest[i + 1] + Vector2(way[i + 1].x - way[i].x, way[i + 1].y - way[i].y).length()
	_info[name] = {"len": lib.get_animation(name).length, "yaw": way[n - 1].z, "speed": sp, "rest": rest, "travel": way, "top": top,
			"phase": (lib.get_meta("phase") as Dictionary).get(name, PackedFloat32Array())}
	return _info[name]


static func _at(a: PackedFloat32Array, time: float) -> float:
	var f := clampf(time * 30.0, 0.0, a.size() - 1.001)
	var i := int(f)
	return lerpf(a[i], a[i + 1], f - i)


static func _yaw_at(d: Dictionary, time: float) -> float:
	var way: PackedVector3Array = d["travel"]
	var f := clampf(time * 30.0, 0.0, way.size() - 1.001)
	var i := int(f)
	return lerpf(way[i].z, way[i + 1].z, f - i)


## Darf diese Figur gerade Übergänge spielen? Nur nah (sonst sieht man sie nicht und sie kosten Rechenzeit).
func able() -> bool:
	return on and ped.detail == 0 and ped.cam_dist < FiguresBalance.STEPS_RANGE and ped.limp <= 0.0 and ped.lean_amt <= 0.01


func _touch() -> void:
	_touched = Engine.get_physics_frames()


# --- Bewegen -------------------------------------------------------------------------------------------------------------

## Mit `target` (Wunschgeschwindigkeit) gehen oder rennen; setzt `velocity` und Blickrichtung. `accel` = Beschleunigung der Spielregeln.
func move(target: Vector3, accel: float, delta: float, calm: bool) -> void:
	_touch()
	var v := Vector3(ped.velocity.x, 0.0, ped.velocity.z)
	var s := v.length()
	var want := Vector2(target.x, target.z).length()
	if want < 0.12:
		_plain(target, accel, delta)
		return
	var yaw_want := atan2(target.x, target.z)
	var err := wrapf(yaw_want - ped.look_yaw, -PI, PI)
	if not able():
		_drop(0.2)
		_plain(target, accel, delta)
		return
	_calm = calm
	if kind == "turn":
		if absf(wrapf(_yaw0 + _yaw_by - yaw_want, -PI, PI)) > 1.0 and t < 0.3:
			_drop(0.15)                              # das Ziel liegt inzwischen woanders
		elif _turn(delta, 0.78):
			return
		err = wrapf(yaw_want - ped.look_yaw, -PI, PI)
	if kind == "stop":
		if s > 0.5:                                  # schon wieder weiter: das Gehen lief darunter mit
			_drop(0.25)
		else:
			kind = ""
	if kind == "" and s < 0.35:
		if calm and absf(err) > FiguresBalance.TURN_FROM:
			begin_turn(err)
			_turn(delta, 0.78)
			return
		_begin_start(want, err, calm)
	if kind == "start":
		_start(target, want, err, accel, delta)
		return
	if not calm:
		_plain(target, accel, delta)
		return
	_curve(target, want, err, accel, delta)


## Wie bisher: Geschwindigkeit direkt zum Ziel, Körper dreht hinterher.
func _plain(target: Vector3, accel: float, delta: float) -> void:
	ped.velocity.x = move_toward(ped.velocity.x, target.x, accel * delta)
	ped.velocity.z = move_toward(ped.velocity.z, target.z, accel * delta)
	if Vector2(ped.velocity.x, ped.velocity.z).length() > 0.2:
		ped._turn_to(atan2(ped.velocity.x, ped.velocity.z), delta)


## Ruhiges Gehen: Der Körper dreht mit Schwung in die neue Richtung und geht, wohin er schaut; in engen Kurven wird er langsamer.
func _curve(target: Vector3, want: float, err: float, accel: float, delta: float) -> void:
	_steer(err, delta, FiguresBalance.CURVE_RATE)
	err = wrapf(atan2(target.x, target.z) - ped.look_yaw, -PI, PI)
	var off := clampf(err, -FiguresBalance.CURVE_CRAB, FiguresBalance.CURVE_CRAB)
	var dir := Vector3(sin(ped.look_yaw + off), 0.0, cos(ped.look_yaw + off))
	var goal := want * clampf(1.15 - absf(err) * 0.75, 0.25, 1.0)
	var s := Vector2(ped.velocity.x, ped.velocity.z).length()
	s = move_toward(s, goal, (FiguresBalance.WALK_ACCEL if goal > s else accel * 0.6) * delta)
	ped.velocity.x = dir.x * s
	ped.velocity.z = dir.z * s


## Drehen mit Schwung: Die Drehgeschwindigkeit wächst und fällt, statt zu springen.
func _steer(err: float, delta: float, top: float) -> void:
	var goal := clampf(err * 4.0, -top, top)
	_omega = move_toward(_omega, goal, FiguresBalance.CURVE_SPIN * delta)
	var step := _omega * delta
	if absf(step) > absf(err) and signf(step) == signf(err):
		step = err
	_set_yaw(ped.look_yaw + step)


func _set_yaw(yaw: float) -> void:
	ped.look_yaw = yaw
	ped.model.rotation.y = yaw - ped.rotation.y


# --- Loslaufen -----------------------------------------------------------------------------------------------------------

func _begin_start(want: float, err: float, calm: bool) -> void:
	var run := want > FiguresBalance.JOG_FROM
	var name := "Start_Jog" if run else "Start_Walk"
	_yaw0 = ped.look_yaw
	_yaw_by = 0.0
	if absf(err) > 2.0 and not calm:
		name += "180"
		_yaw_by = err
		if err > 0.0:                                # die Aufnahme dreht nach rechts (minus)
			name += "_M"
	elif rng.randf() < 0.5:
		name += "_M"
	var d := info(name)
	_play("start", name, 0.0, 0.14 if calm else 0.09)
	var top: float = d["top"] * ped.motion.body_scale
	rate = clampf(want / top, 0.75, 1.7) if calm else 1.3
	if calm:
		t = 0.1                                      # die ersten Bilder steht er nur


func _start(target: Vector3, want: float, err: float, accel: float, delta: float) -> void:
	var d := info(clip)
	var sc := ped.motion.body_scale
	var cv := maxf(_at(d["speed"], t), 0.02) * sc
	var length: float = d["len"]
	if _calm:
		_steer(err, delta, FiguresBalance.CURVE_RATE)
		var s := minf(cv * rate, want)
		var off := clampf(wrapf(atan2(target.x, target.z) - ped.look_yaw, -PI, PI), -FiguresBalance.CURVE_CRAB, FiguresBalance.CURVE_CRAB)
		ped.velocity.x = sin(ped.look_yaw + off) * s
		ped.velocity.z = cos(ped.look_yaw + off) * s
	else:
		ped.velocity.x = move_toward(ped.velocity.x, target.x, accel * delta)
		ped.velocity.z = move_toward(ped.velocity.z, target.z, accel * delta)
		var s := Vector2(ped.velocity.x, ped.velocity.z).length()
		var goal := clampf(s / maxf(cv, 0.25), 1.2, 2.4)
		rate = lerpf(rate, goal, clampf(delta * 14.0, 0.0, 1.0))
		if absf(_yaw_by) > 0.0:
			var share := clampf(_yaw_at(d, t) / float(d["yaw"]), 0.0, 1.0)
			_set_yaw(_yaw0 + _yaw_by * share)
			if share > 0.9:
				_yaw_by = 0.0
		else:
			ped._turn_to(atan2(target.x, target.z), delta)
	t += rate * delta
	var s_now := Vector2(ped.velocity.x, ped.velocity.z).length()
	var full: float = float(d["top"]) * sc * rate
	if t >= length - 0.3 * rate or (_yaw_by == 0.0 and t > 0.35 and s_now > maxf(full, 0.6) * 1.04):
		_hand_over(0.24)


## Zurück ins Gehen: Das läuft schon darunter, es bekommt nur die passende Fußstellung.
func _hand_over(fade: float) -> void:
	var ph: PackedFloat32Array = info(clip)["phase"]
	if ph.size() > 0:
		ped.anim_tree.set(PedAnim.P_GAIT_SEEK, 0.001 + ph[clampi(int(t * 30.0), 0, ph.size() - 1)])
	_drop(fade)


# --- Anhalten ------------------------------------------------------------------------------------------------------------

## Stehen bleiben. `decel` = Bremsen der Spielregeln, `room` = so viele Meter Platz zum Ausrollen sind da.
func halt(decel: float, delta: float, room := 1.1) -> void:
	if not on:
		ped.velocity.x = move_toward(ped.velocity.x, 0.0, decel * delta)
		ped.velocity.z = move_toward(ped.velocity.z, 0.0, decel * delta)
		return
	_touch()
	var v := Vector3(ped.velocity.x, 0.0, ped.velocity.z)
	var s := v.length()
	if kind == "start":
		_drop(0.2)
	if kind == "stop":
		var d := info(clip)
		var sp := _at(d["speed"], t) * ped.motion.body_scale * rate
		if t >= float(d["len"]) - 0.25 or not able():
			_drop(0.3)
			sp = 0.0
		ped.velocity.x = _way.x * sp
		ped.velocity.z = _way.z * sp
		t += rate * delta
		return
	if kind == "turn":
		return                                       # `face` dreht gerade
	if able() and s > 0.45 and _begin_stop(s, room):
		_way = v / s
		return
	# schneller als ein Schritt: erst abbremsen (die Richtung bleibt), dann die Aufnahme
	var k := maxf(s - decel * delta, 0.0) / maxf(s, 0.001)
	ped.velocity.x = v.x * k
	ped.velocity.z = v.z * k


func _begin_stop(s: float, room: float) -> bool:
	var sc := ped.motion.body_scale
	var ph := fposmod(float(ped.anim_tree.get(PedAnim.P_WALK_POS)) if ped.gait_cur < 1.5 else float(ped.anim_tree.get(PedAnim.P_JOG_POS)), 1.0)
	var best := 1.0e9
	var name := ""
	var from := 0.0
	var best_rate := 1.0
	for c in (["Stop_Walk", "Stop_Walk_M"] if s < FiguresBalance.JOG_FROM else ["Stop_Jog", "Stop_Jog_M"]):
		var d := info(c)
		var sp: PackedFloat32Array = d["speed"]
		var phase: PackedFloat32Array = d["phase"]
		for i in range(1, sp.size() - 12):
			var r := s / maxf(sp[i] * sc, 0.01)
			if r < 0.7 or r > 1.75:
				continue
			var left: float = d["rest"][i] * sc
			var cost := absf(wrapf(phase[i] - ph, -0.5, 0.5)) * 9.0 + maxf(left - room, 0.0) * 6.0 + absf(r - 1.15) * 0.8
			if cost < best:
				best = cost
				name = c
				from = i / 30.0
				best_rate = r
	if name == "" or best > 2.2:
		return false
	_play("stop", name, from, 0.16)
	rate = best_rate
	return true


# --- Drehen im Stand -----------------------------------------------------------------------------------------------------

## Zu `yaw` drehen, solange die Figur steht. Kleine Winkel dreht sie wie bisher (die Füße setzt `PedFeet` nach), große mit Schritten.
func face(yaw: float, delta: float, speed: float) -> bool:
	_touch()
	if not able():
		return false
	if kind == "turn":
		_turn(delta, 0.97)
		return true
	if kind != "":
		return kind == "stop"                        # erst zum Stehen kommen
	var err := wrapf(yaw - ped.look_yaw, -PI, PI)
	if absf(err) > FiguresBalance.TURN_FROM and speed < 0.2:
		begin_turn(err)
		return true
	return false


func begin_turn(err: float) -> void:
	var a := absf(err)
	var size := "60" if a < 1.35 else ("90" if a < 2.5 else "180")
	_play("turn", "Turn_" + ("L" if err > 0.0 else "R") + size, 0.05, 0.16)
	_yaw0 = ped.look_yaw
	_yaw_by = err
	rate = FiguresBalance.TURN_PACE


## Ein Schritt der Drehung. false = fertig (bei `until` des Winkels), die Figur kann weiter.
func _turn(delta: float, until: float) -> bool:
	var d := info(clip)
	t += rate * delta
	var share := clampf(_yaw_at(d, t) / float(d["yaw"]), -0.05, 1.0)
	_set_yaw(_yaw0 + _yaw_by * share)
	ped.velocity.x = move_toward(ped.velocity.x, 0.0, 6.0 * delta)
	ped.velocity.z = move_toward(ped.velocity.z, 0.0, 6.0 * delta)
	if share >= until or t >= float(d["len"]) - 0.1:
		_omega = 0.0
		_drop(0.35)
		return false
	return true


## Trägt dieser Fuß gerade? 1 ja, 0 nein, -1 weiß nur die Haltung (Kampf, Zielen). Beim Überblenden gilt schon die Aufnahme, die kommt:
## Der Standfuß bleibt dann stehen, statt unter der Mischung wegzurutschen.
func planted(right: bool) -> int:
	var bit := 2 if right else 1
	if kind != "":
		var c := _contact(clip)
		return -1 if c.is_empty() else int(c[clampi(int(t * 30.0), 0, c.size() - 1)] & bit > 0)
	if ped.motion.ready > 0.3 or ped.motion.panic > 0.3:
		return -1
	var g := ped.gait_cur
	if g < 0.3:
		return 1
	var name: String = ped.motion.clips["walk" if g < 1.5 else ("jog" if g < 2.5 else "run")]
	var con := _contact(name.trim_prefix("mocap/"))
	if con.is_empty():
		return -1
	var pos := float(ped.anim_tree.get(PedAnim.P_WALK_POS if g < 1.5 else (PedAnim.P_JOG_POS if g < 2.5 else PedAnim.P_RUN_POS)))
	var length := maxf(MocapStyle.library().get_animation(name.trim_prefix("mocap/")).length, 0.01)
	return int(con[int(fposmod(pos / length, 1.0) * con.size()) % con.size()] & bit > 0)


static func _contact(name: String) -> PackedByteArray:
	return (MocapStyle.library().get_meta("contact") as Dictionary).get(name, PackedByteArray())


# --- Mischen -------------------------------------------------------------------------------------------------------------

func _play(k: String, name: String, from: float, fade: float) -> void:
	kind = k
	clip = name
	t = from
	counts[name] = int(counts.get(name, 0)) + 1
	if _shown < 0.05:
		_mix = float(1 - _slot)
	_slot = 1 - _slot                                # der andere Clip blendet aus, dieser ein
	(ped.anim_nodes["step%d" % _slot] as AnimationNodeAnimation).animation = StringName("mocap/" + name)
	_want_w = 1.0
	_fade = fade


var _fade := 0.2


func _drop(fade: float) -> void:
	if kind == "" and _want_w == 0.0:
		return
	kind = ""
	_want_w = 0.0
	_fade = fade


func cancel() -> void:
	_drop(0.12)


## Nach jedem Physikschritt der Figur (aus `_set_move_anim`): Gewichte und Zeiten in den Baum, Neigung nachführen.
func tick(delta: float) -> void:
	if not on:
		return
	if kind != "" and Engine.get_physics_frames() > _touched + 1:
		cancel()                                     # niemand führt den Übergang weiter (anderer Zustand)
	if weight != _want_w or _want_w > 0.0 or _shown > 0.0:
		weight = move_toward(weight, _want_w, delta / _fade)
		_mix = move_toward(_mix, float(_slot), delta / _fade)
		var tree := ped.anim_tree
		# leicht nachgezogen: Wird ein Ausblenden unterbrochen, kehrt die Haltung weich um statt mit einem Ruck
		_shown = lerpf(_shown, PoseLib.smooth01(weight), 1.0 - exp(-delta * 28.0))
		if weight == 0.0 and _shown < 0.004:
			_shown = 0.0
		tree.set(PedAnim.P_STEP, _shown)
		tree.set(PedAnim.P_STEP_MIX, PoseLib.smooth01(_mix))
		if kind == "" or _mix != float(_slot):
			_slot_t[1 - _slot] = float(_slot_t[1 - _slot]) + rate * delta
		_slot_t[_slot] = t if kind != "" else float(_slot_t[_slot]) + rate * delta
		for i in 2:
			tree.set(PedAnim.P_STEP_SEEK[i], maxf(float(_slot_t[i]), 0.001))
	_tick_lean(delta)


## Neigung aus der wirklichen Beschleunigung: in Kurven nach innen, beim Losrennen nach vorn, beim Bremsen zurück.
func _tick_lean(delta: float) -> void:
	var v := Vector3(ped.velocity.x, 0.0, ped.velocity.z)
	var want := Vector2.ZERO
	if able() and v.length() > 0.4 and delta > 0.0:
		var acc := ((v - _last_v) / delta).limit_length(9.0)
		var f := Vector3(sin(ped.look_yaw), 0.0, cos(ped.look_yaw))
		want.x = clampf(acc.dot(Vector3(f.z, 0.0, -f.x)) / 9.8 * FiguresBalance.LEAN_SIDE, -FiguresBalance.LEAN_MAX, FiguresBalance.LEAN_MAX)
		if kind != "" and not _calm:                 # beim Losrennen mit Kehrtwende legt sich schon die Aufnahme in die Kurve
			want.x *= FiguresBalance.LEAN_REST
		if kind == "":                               # die Aufnahmen bringen das Vor- und Zurücklehnen schon mit
			want.y = clampf(acc.dot(f) / 9.8 * FiguresBalance.LEAN_FRONT, -FiguresBalance.LEAN_MAX, FiguresBalance.LEAN_MAX * 0.7)
	_last_v = v
	lean = lean.lerp(want, 1.0 - exp(-delta * 7.0))

class_name RescueActor
extends RefCounted
## Eine Einsatzkraft arbeitet ihre Schritte ab (Daten aus `rescue_tasks.gd`). Sie führt die Figur selbst (`Pedestrian.climber`): hingehen, Haltung
## wechseln, greifen, mitgehen. Alles andere an der Figur (Blick, Wunden, Treffer) läuft weiter; wer getroffen wird oder flieht, ist `lost`.

const B := preload("res://scripts/rescue/rescue_balance.gd")

var job                                   # RescueJob (ohne Typ: sonst laden sich beide gegenseitig)
var ped: Pedestrian
var role := "a"
var pose: RescuePose
var steps: Array = []
var i := 0
var t := 0.0                              # Zeit im Schritt
var phase := 0                            # im Schritt: 0 Haltung wechseln, 1 arbeiten
var stance := "stand"
var goal := {}                            # {"at", "yaw"} oder leer
var pace := B.PACE_WALK
var record: Array = []                       # für Prüfungen: [Schritt, Dauer, Rest]
var stuck := 0.0
var slip := 0.0                           # größter Abstand Hand zu Griff, während sie fest zugriff (Prüfung)
var _way := PackedVector3Array()
var _way_i := 0
var _last_goal := Vector3.INF
var _last_pos := Vector3.ZERO
var _done_work := 0.0
var _sides := {}                          # Hand -> Griffname dieses Schritts
var _lost := false
var _near := INF                          # so nah war sie dem nächsten Wegpunkt schon, und seit wann nicht näher (pendelt sonst in einer Ecke)
var _near_i := -1
var _near_t := 0.0
var _shoved := 0.0                       # s, die sie sich in diesem Schritt durch etwas schieben musste
var _dodge := 0.0                        # s, die er noch zur Seite ausweicht
var _dodge_dir := Vector3.ZERO
var _dodge_side := -1.0
var _ghost := 0.0                        # s, die er noch ohne Berührung weitergeht
var blocker := ""                        # woran er zuletzt hing (für die Prüfung)
var _due := 0.0                          # s, die der Schritt von sich aus dauert
var _back := false                        # geht rückwärts
var _walk := ""                          # Geh-Aufnahme für diesen Schritt
var _walk_speed := 0.0


func setup(owner_job, p: Pedestrian, r: String) -> void:
	job = owner_job
	ped = p
	role = r
	ped.stand_still(false)
	ped.act = ""
	ped.climber = self
	ped.set_meta("keep_live", true)
	pose = ped.skeleton.get_node_or_null("RescuePose") as RescuePose
	if pose == null:
		pose = RescuePose.new()
		pose.name = "RescuePose"
		pose.ped = ped
		ped.skeleton.add_child(pose)
		if ped.foot_lock != null:
			ped.skeleton.move_child(ped.foot_lock, -1)          # die Füße setzt weiter `PedFeet` zuletzt


func ok() -> bool:
	return not _lost and is_instance_valid(ped) and not ped.is_queued_for_deletion() and ped.climber == self and ped.state == Pedestrian.State.STAND


## Wohin er in diesem Schritt wirklich will (`WalkDetour`); `other`, wenn er gerade nirgends hingeht.
func walk_end(other: Vector3) -> Vector3:
	return goal["at"] if goal.has("at") else other


func release() -> void:
	if is_instance_valid(ped):
		if ped.climber == self:
			ped.climber = null
		ped.remove_meta("keep_live")
		pose.free_hands()
		pose.play("", false)
		pose.squat = 0.0
		pose.heading = 0.0
	_lost = true


func begin(list: Array) -> void:
	steps = list
	i = -1
	_next()


func idle() -> bool:
	return i >= steps.size()


func step() -> Dictionary:
	return steps[i] if i >= 0 and i < steps.size() else {}


func _next() -> void:
	if i >= 0 and i < steps.size():
		record.append([steps[i], t])
	i += 1
	t = 0.0
	phase = 0
	_done_work = 0.0
	_sides = {}
	stuck = 0.0
	_shoved = 0.0
	if idle():
		pose.free_hands()
		if stance == "stand":
			pose.play("", false)
		goal = {}
		return
	var s := step()
	if s["do"] == "take" and not s.has("walked"):              # liegt das Gerät weiter weg, als der Arm reicht: erst hingehen
		var it: Node3D = job.prop(String(s["prop"]))
		if it != null and it.global_position.y - ped.global_position.y < 0.4 and job.flat(it.global_position, ped.global_position) > B.ARM:
			var s2: Dictionary = s.duplicate()
			s2["walked"] = true
			steps = steps.duplicate()
			steps[i] = s2
			steps.insert(i, {"do": "go", "near": s["prop"]})
			s = steps[i]
	_due = job.way_time() if s.get("thing", "") == "way" else 0.0
	if s["do"] == "go":
		goal = job.spot(s["at"]) if s.has("at") else _beside(job.prop(String(s["near"])))
		pace = {"run": B.PACE_RUN, "pull": 1.9}.get(s.get("pace", "walk"), B.PACE_WALK)
		if job.flat(ped.global_position, goal["at"]) < 0.3 and stance != "stand":
			_next()                                             # kniet schon dort
			return
		_plan_way()
		var far := 0.0
		for k in _way.size():
			far += job.flat(ped.global_position if k == 0 else _way[k - 1], _way[k])
		if far > B.FAR and pace == B.PACE_WALK:
			pace = B.PACE_FAR
		_due = far / pace * 1.3


## Figur führen. true = dieser Schritt ist erledigt (`Pedestrian._physics_process`).
func drive(o: Object, delta: float) -> bool:
	if o != ped or not ok():
		_lost = _lost or o == ped
		return false
	pose.time += delta
	for which: String in ["main", "off"]:                         # aus dem Vorrat kommt mancher mit angefangener Geste (kratzen, telefonieren), und Schreck höbe die Arme
		if String(ped.layers.arm_want[which]) != "":
			ped.layers.set_arm(which, "")
	if ped.foot_lock != null:
		ped.foot_lock.set("_still", 0.0)                       # die Füße bleiben bewacht, auch wenn sonst nichts läuft
	t += delta
	if idle():
		pose.heading = 0.0
		_stand(delta)
		return true
	var s := step()
	if _stance(String(s.get("stance", "stand"))):
		_stand(delta)
		t = 0.0
		return true
	if s.has("follow"):
		goal = job.spot(s["follow"])
	var there := _move(delta, s.has("follow"))
	_gait((s.has("follow") or s["do"] == "go") and stance == "stand" and not s.has("scrub") and not s.has("clip"))
	match String(s["do"]):
		"go":
			if s.get("pass", false) and job.flat(ped.global_position, goal["at"]) < 0.4:
				there = true
			var far_off: bool = job.flat(ped.global_position, goal["at"]) > B.LOST     # noch weit weg: länger durchdrängeln, statt den Einsatz abzubrechen
			if there or t > B.GO_TIMEOUT + _due or _shoved > (B.STUCK_FAR if far_off else B.STUCK_GIVE_UP):
				if not there:
					job.missed(self)
					if far_off:                                          # von hier aus kann er nichts tun, was richtig aussähe
						job.abort("weg")
						return true
				_next()
			elif _back:
				pose.walk(_walk, _walk_speed)                      # die letzten Schritte rückwärts an den Platz
			else:
				pose.play("", false)
		"move", "hold":
			_work(s, delta)
		"act", "press":
			_grip(s)
			_clip(s)
			if s["do"] == "press":
				pose.squat = 0.03 * job.press_wave()
			if _hands_on() or t > B.REACH_TIME * 3.0:
				_done_work += delta
				job.pressing = s["do"] == "press"
			if _done_work >= float(s["time"]):
				pose.squat = 0.0
				job.pressing = false
				_next()
		"take", "put":
			_carry(s)
		"douse", "help":
			_grip(s)
			_clip(s)
			var over: bool = t > 3.0 and job.value("fire") >= 1.0
			if s["do"] == "douse":
				over = job.fire.spray(self, String(s["tool"]), delta)
			elif _hands_on():
				job.fire.help(self)
			if over or t > B.DOUSE_TIMEOUT:
				_next()
		"call":
			job.call_event(String(s["what"]), self)
			_next()
	if s == step() and t > B.STEP_TIMEOUT + _due + float(s.get("time", 0.0)) and not s["do"] in ["go", "hold", "douse", "help"] and s.get("thing", "") != "roll":
		job.missed(self)
		if s["do"] == "move":
			job.force(String(s["thing"]), float(s["to"]))
		_next()
	return true


# --- Haltung --------------------------------------------------------------------------------------------------------------

## Wechselt die Haltung; true, solange der Wechsel läuft.
func _stance(to: String) -> bool:
	if stance == to:
		return false
	if to == "kneel":
		pose.play("Kneel_Down", false)
	else:
		pose.free_hands()
		pose.play("Kneel_Up", false)
	if pose.finished() or t > 3.0:
		stance = to
		if to == "kneel":
			pose.play("Kneel_Idle", true)
		else:
			pose.play("", false)
		return false
	return true


func _clip(s: Dictionary) -> void:
	if s.has("clip"):
		pose.play(String(s["clip"]), stance == "kneel" or bool(s.get("loop", false)), 0.0 if stance == "kneel" else float(s.get("time", 0.0)))
	elif s.has("scrub"):
		for n: String in s["scrub"]:
			var v: float = job.value(String(s["scrub"][n]))
			if v > 0.02:
				pose.play(n, false)
				pose.clip_rate = 0.0
				pose.clip_t = v * RescuePose.length_of(n)
			else:
				pose.play("", false)
	elif stance == "kneel":
		pose.play("Kneel_Idle", true)
	elif _walk != "":
		pose.walk(_walk, _walk_speed)
	else:
		pose.play("", false)


# --- Hände ----------------------------------------------------------------------------------------------------------------

func _grip(s: Dictionary) -> void:
	if _sides.is_empty():
		var hands: Dictionary = s.get("hands", {})
		for h: String in hands:
			var g: String = hands[h]
			if h == "both":
				_sides["L"] = g + "_l"
				_sides["R"] = g + "_r"
			elif h == "near":
				var at: Vector3 = job.grip(g, self)["at"]
				_sides["L" if (at - ped.global_position).dot(Basis(Vector3.UP, ped.look_yaw).x) > 0.0 else "R"] = g
			else:
				_sides[h] = g
		if _sides.is_empty():
			_sides["-"] = ""
	for h: String in ["L", "R"]:
		if not _sides.has(h) or (pose.carry.has(h) and not String(_sides[h]).begins_with("own_")):
			pose.free_hand(h)
			continue
		var g: Dictionary = job.grip(_sides[h], self)
		var f := Basis(Vector3.UP, ped.look_yaw)
		var out := f.x * (1.0 if h == "L" else -1.0)
		var way: Vector3 = f.z
		var palm := Vector3.DOWN
		var fingers := way
		var curl := 0.25
		match String(g["style"]):
			"under":
				palm = Vector3.UP
				fingers = (way - out * 0.35).normalized()
				curl = 0.45
			"handle":
				palm = -out
				fingers = (Vector3.DOWN + way * 0.25).normalized()
				curl = 1.0
			"pole":                                            # Holm in Laufrichtung: Faust von außen herum
				palm = (-out * 0.85 + Vector3.DOWN * 0.5).normalized()
				fingers = (way * 0.75 + Vector3.DOWN * 0.65).normalized()
				curl = 1.0
			"grip":                                            # senkrechter Griff vor der Figur
				palm = (way - out * 0.4).normalized()
				fingers = (-out * 0.8 + way * 0.4).normalized()
				curl = 0.95
			"fist":
				palm = -out
				fingers = (way + Vector3.DOWN * 0.3).normalized()
				curl = 1.0
			"push":
				palm = way
				fingers = Vector3.UP
				curl = 0.1
			"side", "cup":
				palm = (-out * 0.9 + way * 0.3).normalized()
				fingers = (way + Vector3.DOWN * 0.35).normalized()
				curl = 0.35
			"flat":
				fingers = (way - out * 0.45).normalized()
		pose.hold(h, _sides[h], g["at"], palm, fingers, curl)
		if pose.settled(h) and pose.error_of(h) < 5.0:
			slip = maxf(slip, pose.error_of(h))
			job.note_grip(role, _sides[h], pose.error_of(h))


func _hands_on() -> bool:
	for h: String in ["L", "R"]:
		if _sides.has(h) and not pose.settled(h) and not pose.carry.has(h):
			return false
	return true


# --- Arbeit an einem Ding -------------------------------------------------------------------------------------------------

func at_goal() -> bool:
	return goal.is_empty() or job.flat(ped.global_position, goal["at"]) < 0.3


func ready_for(thing: String) -> bool:
	var s := step()
	return s.get("thing", "") == thing and (s["do"] == "hold" or s["do"] == "move") and at_goal() and phase == 1


func _work(s: Dictionary, delta: float) -> void:
	_grip(s)
	_clip(s)
	if at_goal() and _hands_on():
		phase = 1
	var thing := String(s["thing"])
	var to := float(s["to"])
	if s["do"] == "move" and phase == 1 and job.partner_ready(self, thing, t):
		job.advance(thing, to, float(s.get("time", 0.0)), delta)
	if is_equal_approx(job.value(thing), to) and not job.moving(thing):
		_next()
	elif s["do"] == "hold" and t > B.SYNC_TIMEOUT * 2.0 + _due:
		job.missed(self)
		_next()


func _carry(s: Dictionary) -> void:
	var prop: Node3D = job.prop(String(s["prop"]))
	if prop == null:
		_next()
		return
	if s["do"] == "take":
		var hand := String(s["slot"]) if s["slot"] != "back" else "R"
		_sides = {hand: "prop:" + String(s["prop"])}
		_grip_prop(hand, prop.global_transform * job.prop_grip(String(s["prop"])))
		_clip(s)
		if pose.touching(hand) or t > 1.6:
			if not pose.touching(hand):
				job.missed(self)
			job.lifted(String(s["prop"]))
			pose.attach(String(s["slot"]), prop, job.prop_grip(String(s["prop"])), job.prop_turn(String(s["prop"])))
			pose.free_hand(hand)
			_next()
		return
	var slot := ""
	for k: String in pose.carry:
		if pose.carry[k]["node"] == prop:
			slot = k
	if slot == "":
		_next()
		return
	var place: Transform3D = job.place(String(s["at"]))
	var with := slot if slot != "back" else "R"
	_grip_prop(with, place * job.prop_grip(String(s["prop"])))
	_clip(s)
	if pose.touching(with) or t > 1.8:
		pose.detach(slot)
		job.settle_prop(String(s["prop"]), place)
		pose.free_hand(with)
		_next()


func _grip_prop(hand: String, at: Vector3) -> void:
	var f := Basis(Vector3.UP, ped.look_yaw)
	var out := f.x * (1.0 if hand == "L" else -1.0)
	pose.hold(hand, "carry", at, -out, (Vector3.DOWN + f.z * 0.25).normalized(), 1.0)


# --- Gehen ----------------------------------------------------------------------------------------------------------------

## Platz vor einem Gerät am Boden, von dieser Seite aus
func _beside(it: Node3D) -> Dictionary:
	var to := it.global_position - ped.global_position
	to.y = 0.0
	return {"at": it.global_position - to.normalized() * B.BESIDE, "yaw": atan2(to.x, to.z)}


func _plan_way() -> void:
	_way = job.route(ped.global_position, goal["at"])
	_way_i = 0
	_near_i = -1


## Wer einem Gerät folgt, schaut es an, geht aber oft schräg oder rückwärts: Die Beine drehen sich in die Gehrichtung, rückwärts gibt es eine
## eigene Aufnahme. Mit beiden Händen am Holm: `Push_Walk`.
func _gait(follows: bool) -> void:
	_walk = ""
	var v := Vector2(ped.velocity.x, ped.velocity.z)
	if not follows or v.length() < 0.12:
		pose.heading = move_toward(pose.heading, 0.0, 0.05)
		return
	var a := wrapf(atan2(v.x, v.y) - ped.look_yaw, -PI, PI)
	_back = absf(a) > (1.75 if _back else 2.0)
	if _back:
		a = wrapf(a + PI, -PI, PI)
	pose.heading = clampf(a, -1.5, 1.5)
	_walk = "Pull_Walk" if _back else ("Push_Walk" if step().has("follow") and _sides.size() == 2 else "")
	_walk_speed = v.length()


func _stand(delta: float) -> void:
	ped.steps.halt(6.0, delta, 0.5)
	_slide(delta, Vector3(ped.velocity.x, 0, ped.velocity.z))


## Zum Platz `goal`. true = steht dort und schaut richtig.
func _move(delta: float, follow: bool) -> bool:
	if goal.is_empty() or stance != "stand":
		_stand(delta)
		return true
	var at: Vector3 = goal["at"]
	var yaw: float = goal["yaw"]
	var to := at - ped.global_position
	to.y = 0.0
	var d := to.length()
	if follow:
		var lead := Vector3.ZERO
		if _last_goal != Vector3.INF and _last_goal.distance_to(at) < 0.4:
			lead = (at - _last_goal) / maxf(delta, 0.001)
		_last_goal = at
		lead.y = 0.0
		var after := (lead + to * 5.0).limit_length(B.PACE_FOLLOW)
		if d < 0.03 and lead.length() < 0.05:
			after = Vector3.ZERO
		ped._turn_to(yaw, delta, B.TURN)
		_watch(delta, after.length())
		_slide(delta, Vector3(ped.velocity.x, 0, ped.velocity.z).move_toward(after, 12.0 * delta))
		return d < 0.12
	_last_goal = Vector3.INF
	var err := absf(wrapf(yaw - ped.look_yaw, -PI, PI))
	if d < B.ARRIVE or (d < 0.14 and stuck > 0.4):
		_slide(delta, Vector3.ZERO)
		ped._turn_to(yaw, delta, B.TURN)
		return err < B.ARRIVE_YAW
	var next := at
	while _way_i < _way.size() - 1 and job.flat(ped.global_position, _way[_way_i]) < 0.45:
		_way_i += 1
	if _way_i < _way.size() - 1:
		next = _way[_way_i]
	var dir := next - ped.global_position
	dir.y = 0.0
	dir = dir.normalized()
	var last := next == at
	if not last or d > 1.4:
		if t < _due + B.STEER_PATIENCE:                    # danach zwängt er sich auf dem geraden Weg durch: Zwischen parkenden Autos und Tonnen gibt es nicht immer einen Bogen
			dir = WalkBlocks.steer(ped, dir, next)
		elif ped.has_meta("detour"):
			WalkDetour.drop(ped)
		_progress(delta, next)
		if stuck > 0.4 and _dodge <= 0.0 and _ghost <= 0.0:                         # etwas steht im Weg: daran entlang, erst zur näheren Seite, dann zur anderen
			_dodge_dir = _along(dir)
			_dodge = 0.6 if _dodge_dir != Vector3.ZERO else 0.0
		if _dodge > 0.0:
			_dodge -= delta
			dir = _dodge_dir
		ped._steer(dir * pace, B.ACCEL, delta, pace < FiguresBalance.JOG_FROM)
		_watch(delta, pace)
		_slide(delta, Vector3(ped.velocity.x, 0, ped.velocity.z), dir * pace)
		return false
	var v := dir * minf(pace, sqrt(2.0 * 2.2 * maxf(d - 0.02, 0.0)) + 0.08)
	var cur := Vector3(ped.velocity.x, 0, ped.velocity.z).move_toward(v, 9.0 * delta)
	ped._turn_to(yaw if d < 0.75 else atan2(dir.x, dir.z), delta, B.TURN)
	_watch(delta, v.length())
	_slide(delta, cur)
	return false


## Richtung an dem entlang, was die Figur gerade berührt (null: sie berührt nichts)
func _along(dir: Vector3) -> Vector3:
	for n: Vector3 in _wall_normals():
		if n.y > 0.7:
			continue
		n = Vector3(n.x, 0, n.z).normalized()
		var side := n.cross(Vector3.UP)
		_dodge_side = -_dodge_side
		return (side * (signf(side.dot(dir)) if absf(side.dot(dir)) > 0.05 else 1.0) * _dodge_side + n * 0.3).normalized()
	return Vector3.ZERO


## Woran sie gerade stößt: Richtung weg davon. Die Liste der Berührungen nennt nach dem Stehenbleiben oft nur noch den Boden.
func _wall_normals() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for h in ped.get_slide_collision_count():
		out.append(ped.get_slide_collision(h).get_normal())
	if ped.is_on_wall():
		out.append(ped.get_wall_normal())
	return out


## Kommt sie dem nächsten Wegpunkt eine Weile nicht näher, geht sie geradewegs durch, was dort steht.
func _progress(delta: float, next: Vector3) -> void:
	var d: float = job.flat(ped.global_position, next)
	if _near_i != _way_i or d < _near - 0.3:
		_near_i = _way_i
		_near = d
		_near_t = 0.0
		return
	_near_t += delta
	if _near_t > B.NO_PROGRESS:
		_near_t = 0.0
		_near = d
		_dodge = 0.0
		_ghost = 0.9


func _watch(delta: float, wanted: float) -> void:
	var moved: float = job.flat(ped.global_position, _last_pos)
	_last_pos = ped.global_position
	if wanted > 0.3 and moved < wanted * delta * 0.25:
		stuck += delta
	else:
		stuck = maxf(stuck - delta * 2.0, 0.0)


## `wanted`: wohin und wie schnell sie will. Nach einem Anstoß ist `v` fast null; die Bordsteinhilfe braucht das gewollte Tempo,
## sonst bleibt die Figur vor jedem Bordstein stehen.
func _slide(delta: float, v: Vector3, wanted := Vector3.ZERO) -> void:
	ped.velocity.x = v.x
	ped.velocity.z = v.z
	if stuck > B.STUCK_TIME and _ghost <= 0.0:
		_ghost = 0.45
		for h in ped.get_slide_collision_count():
			if ped.get_slide_collision(h).get_normal().y < 0.7:
				blocker = str(ped.get_slide_collision(h).get_collider())
	if _ghost > 0.0 and v.length() < 0.8 and not _way.is_empty():   # er steht: weiter in Richtung des nächsten Wegpunkts
		var on := _way[mini(_way_i, _way.size() - 1)] - ped.global_position
		on.y = 0.0
		if on.length() > 0.3:
			v = on.normalized() * 0.8
	if _ghost > 0.0 and v.length() > 0.1:                          # hängt fest: ein Stück durch, statt für immer davorzustehen
		_ghost -= delta
		if _ghost <= 0.0 and _shoved < B.STUCK_FAR and not job.stand_free(ped.global_position):
			_ghost = 0.15                                          # noch mittendrin
		var p := ped.global_position + v * delta
		var floor_y: float = ped._ground_y(p)
		if absf(floor_y - p.y) < 0.3:                              # nicht auf die Bank oder den Müllkasten steigen
			p.y = floor_y
		ped.global_position = p
		job.pushed += delta
		_shoved += delta
	else:
		if stuck <= 0.0:
			_shoved = maxf(_shoved - delta * 0.5, 0.0)            # es geht wieder voran
		ped._apply_gravity(delta)
		var was := ped.global_position
		ped._slide()
		ped._curb_help(was, wanted if wanted != Vector3.ZERO else v, delta)
	ped.speed_now = Vector2(ped.velocity.x, ped.velocity.z).length()
	ped._set_move_anim(ped.speed_now)

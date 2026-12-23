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
var log: Array = []                       # für Prüfungen: [Schritt, Dauer, Rest]
var stuck := 0.0
var slip := 0.0                           # größter Abstand Hand zu Griff, während sie fest zugriff (Prüfung)
var _way := PackedVector3Array()
var _way_i := 0
var _last_goal := Vector3.INF
var _last_pos := Vector3.ZERO
var _done_work := 0.0
var _sides := {}                          # Hand -> Griffname dieses Schritts
var _lost := false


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


func release() -> void:
	if is_instance_valid(ped):
		if ped.climber == self:
			ped.climber = null
		ped.remove_meta("keep_live")
		pose.free_hands()
		pose.play("", false)
		pose.squat = 0.0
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
		log.append([steps[i], t])
	i += 1
	t = 0.0
	phase = 0
	_done_work = 0.0
	_sides = {}
	stuck = 0.0
	if idle():
		pose.free_hands()
		if stance == "stand":
			pose.play("", false)
		goal = {}
		return
	var s := step()
	if s["do"] == "go":
		goal = job.spot(s["at"])
		pace = {"run": B.PACE_RUN, "pull": 1.9}.get(s.get("pace", "walk"), B.PACE_WALK)
		if job.flat(ped.global_position, goal["at"]) < 0.3 and stance != "stand":
			_next()                                             # kniet schon dort
			return
		_plan_way()


## Figur führen. true = dieser Schritt ist erledigt (`Pedestrian._physics_process`).
func drive(o: Object, delta: float) -> bool:
	if o != ped or not ok():
		_lost = _lost or o == ped
		return false
	pose.time += delta
	if ped.foot_lock != null:
		ped.foot_lock.set("_still", 0.0)                       # die Füße bleiben bewacht, auch wenn sonst nichts läuft
	t += delta
	if idle():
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
	match String(s["do"]):
		"go":
			if s.get("pass", false) and job.flat(ped.global_position, goal["at"]) < 0.4:
				there = true
			if there or t > B.GO_TIMEOUT:
				if not there:
					job.misses += 1
				_next()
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
	if s == step() and t > B.STEP_TIMEOUT + float(s.get("time", 0.0)) and not s["do"] in ["go", "hold", "douse", "help"] and s.get("thing", "") != "roll":
		job.misses += 1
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
	elif s["do"] == "hold" and t > B.SYNC_TIMEOUT * 2.0:
		job.misses += 1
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
				job.misses += 1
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
	var hand := slot if slot != "back" else "R"
	_grip_prop(hand, place * job.prop_grip(String(s["prop"])))
	_clip(s)
	if pose.touching(hand) or t > 1.8:
		pose.detach(slot)
		job.settle_prop(String(s["prop"]), place)
		pose.free_hand(hand)
		_next()


func _grip_prop(hand: String, at: Vector3) -> void:
	var f := Basis(Vector3.UP, ped.look_yaw)
	var out := f.x * (1.0 if hand == "L" else -1.0)
	pose.hold(hand, "carry", at, -out, (Vector3.DOWN + f.z * 0.25).normalized(), 1.0)


# --- Gehen ----------------------------------------------------------------------------------------------------------------

func _plan_way() -> void:
	_way = job.route(ped.global_position, goal["at"])
	_way_i = 0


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
		var v := (lead + to * 5.0).limit_length(B.PACE_FOLLOW)
		if d < 0.03 and lead.length() < 0.05:
			v = Vector3.ZERO
		var cur := Vector3(ped.velocity.x, 0, ped.velocity.z).move_toward(v, 12.0 * delta)
		ped._turn_to(yaw, delta, B.TURN)
		_watch(delta, v.length())
		_slide(delta, cur)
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
		dir = WalkBlocks.steer(ped, dir, next)
		ped._steer(dir * pace, B.ACCEL, delta, pace < FiguresBalance.JOG_FROM)
		_watch(delta, pace)
		_slide(delta, Vector3(ped.velocity.x, 0, ped.velocity.z))
		return false
	var v := dir * minf(pace, sqrt(2.0 * 2.2 * maxf(d - 0.02, 0.0)) + 0.08)
	var cur := Vector3(ped.velocity.x, 0, ped.velocity.z).move_toward(v, 9.0 * delta)
	ped._turn_to(yaw if d < 0.75 else atan2(dir.x, dir.z), delta, B.TURN)
	_watch(delta, v.length())
	_slide(delta, cur)
	return false


func _watch(delta: float, wanted: float) -> void:
	var moved: float = job.flat(ped.global_position, _last_pos)
	_last_pos = ped.global_position
	if wanted > 0.3 and moved < wanted * delta * 0.25:
		stuck += delta
	else:
		stuck = maxf(stuck - delta * 2.0, 0.0)


func _slide(delta: float, v: Vector3) -> void:
	ped.velocity.x = v.x
	ped.velocity.z = v.z
	if stuck > B.STUCK_TIME and v.length() > 0.1:                  # hängt fest: ein Stück durch, statt für immer davorzustehen
		var p := ped.global_position + v * delta
		p.y = ped._ground_y(p)
		ped.global_position = p
		job.pushed += delta
	else:
		ped._apply_gravity(delta)
		var was := ped.global_position
		ped._slide()
		ped._curb_help(was, v, delta)
	ped.speed_now = Vector2(ped.velocity.x, ped.velocity.z).length()
	ped._set_move_anim(ped.speed_now)

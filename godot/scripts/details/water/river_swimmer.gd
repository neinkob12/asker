class_name RiverSwimmer
extends RefCounted
## Eine Person im Rhein (Auftrag 67, docs/wasser.md). Hängt als `Pedestrian.climber` an der Figur und führt sie Schritt für Schritt: Erst treibt der
## Körper (Ragdoll mit Auftrieb), dann schwimmt sie zur nächsten Leiter oder zum nächsten Reifen, klettert hinaus und läuft davon. Tote treiben mit
## der Strömung. Kennt keine anderen Systeme; `RiverWater` legt sie an und räumt auf.

const B := preload("res://scripts/details/water/water_balance.gd")
const FORWARD := &"Swim_Fwd"
const TREAD := &"Swim_Idle"
const LADDER_TIME := 1.9
const OVER_LAND := 1.05

static var _depth := {}                       # Clip -> Höhe des Kopfes über den Füßen der Figur

var id := 0
var phase := "float"                          # float, swim, ladder, over, dead, done
var t := 0.0
var age := 0.0
var exit := {}
var seen := true                              # setzt `RiverWater`: Sieht der Spieler hin?
var quick := false                            # wollte oben sofort weiterlaufen
var _clip_t := 0.0
var _yaw := 0.0
var _pick := 0.0
var _splash := 0.0
var _from := Vector3.ZERO
var _pose: SkeletonModifier3D
var _speed := 0.0


static func take(ped: Pedestrian) -> RiverSwimmer:
	var s := RiverSwimmer.new()
	s.id = ped.get_instance_id()
	if ped.climber is RiverSwimmer:
		return ped.climber
	var v := ped.velocity
	ped.climber = null
	if ped.state != Pedestrian.State.RAGDOLL and not ped.wake_body():
		ped.start_ragdoll(v)
	ped.climber = s
	ped.set_meta("keep_live", true)
	if ped.dead:
		s.phase = "dead"
	return s


func drive(ped: Pedestrian, delta: float) -> bool:
	t += delta
	age += delta
	if ped.dead and phase != "dead":
		_drop_pose(ped)
		phase = "dead"
	if ped.state == Pedestrian.State.RAGDOLL:
		if phase in ["swim", "ladder", "over"]:                 # unterwegs getroffen
			_drop_pose(ped)
			phase = "float"
			t = 0.0
		Ragdoll.update(ped.ragdoll, delta)
		float_body(ped, delta, phase == "dead")
		ped.global_position = _follow(ped)
		if phase == "float" and t > B.PED_FLOAT and Ragdoll.max_speed(ped.ragdoll) < 5.0:
			_begin_swim(ped)
		return true
	match phase:
		"swim":
			_swim(ped, delta)
			return true
		"ladder":
			_ladder(ped, delta)
			return true
		"over":
			_over(ped, delta)
			return true
		"dead":
			if ped.wake_body():
				return true
	return false


## Der Knoten der Figur wandert mit der Hüfte mit (Abstand, Treffer, Aufräumen fragen ihn).
func _follow(ped: Pedestrian) -> Vector3:
	var h := ped._hips_world()
	return Vector3(h.x, minf(h.y, B.LEVEL) - 0.1, h.z)


## Auftrieb und Bremsen je Körperteil. Ein Toter liegt tiefer im Wasser.
static func float_body(ped: Pedestrian, delta: float, dead: bool) -> void:
	var stream := WaterArea.flow(ped.global_position)
	for pb in Ragdoll.bodies(ped.ragdoll):
		var deep: float = B.LEVEL - pb.global_position.y
		if deep <= -0.05:
			continue
		var name := String(pb.bone_name)
		var rest := 0.06 if dead else 0.02
		if name.begins_with("DEF-thigh") or name.begins_with("DEF-shin"):
			rest = 0.2 if dead else 0.45
		elif name == "DEF-head" and not dead:
			rest = -0.05
		var v := pb.linear_velocity
		v.y += (9.8 + clampf((deep - rest) * 14.0, -9.8, 8.0)) * delta
		v.y *= exp(-3.2 * delta)
		var flat := Vector3(v.x, 0, v.z).lerp(Vector3(stream.x, 0, stream.z), 1.0 - exp(-1.8 * delta))
		pb.linear_velocity = Vector3(flat.x, v.y, flat.z)
		pb.angular_velocity *= exp(-2.4 * delta)


func _begin_swim(ped: Pedestrian) -> void:
	var hips := ped._hips_world()
	ped._begin_getup()                                   # Momentaufnahme des Körpers; nur die Abfolge ist unsere
	ped.collision_layer = 8
	phase = "swim"
	t = 0.0
	_clip_t = randf() * 2.0
	_yaw = ped.look_yaw
	_pick = 0.0
	_speed = 0.0
	var at := Vector3(hips.x, B.LEVEL - depth_of(ped, TREAD), hips.z)
	var shift := at - ped.global_position
	ped.global_position = at
	for i in ped.blend.snapshot.size():                  # der Körper bleibt, wo er war, nur der Knoten rückt
		var g := ped.blend.snapshot[i]
		g.origin -= ped.skeleton.global_basis.inverse() * shift
		ped.blend.snapshot[i] = g
	ped.blend.seq = _seq(ped, TREAD)
	ped.blend.seq_time = 0.0
	ped._cry("help")


static func depth_of(ped: Pedestrian, clip: StringName) -> float:
	if not _depth.has(clip):
		var anim := ped.anim_player.get_animation(clip)
		var g := PoseLib.to_globals(ped.skeleton, PoseLib.sample(ped.skeleton, anim, 0.3))
		_depth[clip] = g[ped.skeleton.find_bone("DEF-head")].origin.y
	return float(_depth[clip]) * ped.skeleton.global_basis.get_scale().y - 0.02


func _seq(ped: Pedestrian, clip: StringName) -> Array:
	var anim := ped.anim_player.get_animation(clip)
	return [[0.0, PoseLib.sample(ped.skeleton, anim, fposmod(_clip_t, anim.length))]]


func _swim(ped: Pedestrian, delta: float) -> void:
	var here := ped.global_position
	_pick -= delta
	if _pick <= 0.0:
		_pick = 1.2
		# Die Strömung trägt ihn mit: das Ziel liegt stromab
		var sh := WaterArea.shore(here)
		var lead := WaterArea.flow(here) * (float(sh.get("d", 0.0)) / B.PED_SPEED)
		exit = WaterArea.exit_near(here + lead, ["ladder", "tyre"])
	var to := WaterArea.exit_water(exit) - here if not exit.is_empty() else Vector3.ZERO
	to.y = 0.0
	var close := to.length()
	var stream := WaterArea.flow(here)
	_speed = move_toward(_speed, B.PED_SPEED if close > 0.3 else 0.3, delta * 0.8)
	var pull := 0.75 + 0.5 * maxf(sin(_clip_t * TAU / 1.1), 0.0)
	var v := to.normalized() * _speed * pull + stream
	if close < 2.5:
		v -= stream * (1.0 - close / 2.5)                 # an der Mauer hält er sich
	_clip_t += delta * 1.05
	var k := smoothstep(0.35, 0.8, _speed)
	var clip := FORWARD if k > 0.5 else TREAD
	var y: float = B.LEVEL - depth_of(ped, clip) + 0.03 * sin(_clip_t * 2.2)
	ped.velocity = Vector3(v.x, (y - here.y) * 4.0, v.z)
	ped.collision_mask = 1 | 4
	ped.move_and_slide()
	if v.length() > 0.2:
		_yaw = lerp_angle(_yaw, atan2(to.x, to.z), 1.0 - exp(-delta * 2.2))
	ped.look_yaw = _yaw
	ped.face(_yaw)
	ped.speed_now = _speed
	ped.blend.seq = _seq(ped, clip)
	ped.blend.seq_time = 0.0
	ped.blend.amount = 1.0 - PoseLib.smooth01(t / 0.9)
	_splash -= delta
	if _splash <= 0.0:
		_splash = 0.9
		SplashFx.ring(Vector3(here.x, B.LEVEL + 0.02, here.z), 2.2, 0.55)
		if clip == FORWARD:
			SplashFx.drops(Vector3(here.x, B.LEVEL + 0.05, here.z) + ped.model.global_basis.z * 0.4, 0.5)
		SplashFx.sound(&"swim", here + Vector3(0, 1, 0), -14.0)
	if close < 0.45 or (close < 1.2 and ped.is_on_wall()):
		_begin_ladder(ped)
	elif t > 70.0 and not seen:
		put_ashore(ped)


## Nicht im Bild: gleich oben am Kai stehen.
func put_ashore(ped: Pedestrian) -> void:
	var sh := WaterArea.shore(ped.global_position)
	_drop_pose(ped)
	ped.global_position = (sh["at"] as Vector3) + (sh["land"] as Vector3) * 1.6 + Vector3(0, 0.2, 0)
	_finish(ped)


func _begin_ladder(ped: Pedestrian) -> void:
	phase = "ladder"
	t = 0.0
	_from = ped.global_position
	ped.collision_mask = 0
	if ped.foot_lock != null:
		ped.foot_lock.active = false
	var pose := LadderPose.new()
	pose.name = "LeiterHaltung"
	pose.at = exit["at"]
	pose.land = exit["land"]
	ped.skeleton.add_child(pose)
	_pose = pose
	ped.anim_tree.active = true
	ped.blend.amount = 0.0
	SplashFx.sound(&"out", ped.global_position + Vector3(0, 1.4, 0), -7.0)


## Sprosse für Sprosse, bis die Hände das Geländer erreichen.
func _ladder(ped: Pedestrian, delta: float) -> void:
	var at: Vector3 = exit["at"]
	var land: Vector3 = exit["land"]
	var u := clampf(t / LADDER_TIME, 0.0, 1.0)
	var top := -0.42
	var foot: float = B.LEVEL - 1.45
	var y := lerpf(foot, top, clampf((u - 0.12) / 0.88, 0.0, 1.0))
	var go := smoothstep(0.0, 0.2, u)
	var goal := Vector3(at.x, y, at.z) - land * 0.42
	ped.velocity = Vector3.ZERO
	ped.global_position = _from.lerp(goal, go)
	_yaw = lerp_angle(_yaw, atan2(land.x, land.z), 1.0 - exp(-delta * 9.0))
	ped.look_yaw = _yaw
	ped.face(_yaw)
	ped.speed_now = 0.0
	ped._set_move_anim(0.0)
	(_pose as LadderPose).w = go
	var idle := ped.anim_player.get_animation(&"Idle")
	if go < 1.0:                                         # aus dem Schwimmen aufrichten
		var a := PoseLib.sample(ped.skeleton, ped.anim_player.get_animation(FORWARD), fposmod(_clip_t, 1.0))
		var b := PoseLib.sample(ped.skeleton, idle, 0.2)
		for i in a.size():
			a[i] = a[i].interpolate_with(b[i], go)
		ped.blend.seq = [[0.0, a]]
	else:
		ped.blend.seq = [[0.0, PoseLib.sample(ped.skeleton, idle, 0.2)]]
	ped.blend.seq_time = 0.0
	if u >= 1.0:
		_begin_over(ped)


## Das letzte Stück übers Geländer mit der gezeichneten Haltung des Kletterns (`ClimbPose`), nach selbst gerechneten Maßen.
func _begin_over(ped: Pedestrian) -> void:
	_drop_pose(ped)
	phase = "over"
	t = 0.0
	ped.blend.seq = []
	ped.blend.seq_time = -1.0
	var at: Vector3 = exit["at"]
	var land: Vector3 = exit["land"]
	var right := land.cross(Vector3.UP)
	var edge := at + land * (B.RAIL_OFF - 0.03) + Vector3(0, B.RAIL_TOP, 0)
	var feet := ped.global_position
	var goal := at + land * OVER_LAND + Vector3(0, 0.14, 0)
	var plan := {"kind": "mantle", "over": true, "edge": edge, "front": edge, "n": -land, "way": land, "height": edge.y - feet.y, "depth": 0.06,
		"start": feet, "stand": feet, "land": goal, "drop": feet.y - goal.y, "up": Vector3.UP,
		"hands": [{"at": edge + land * 0.03 - right * 0.21, "up": Vector3.UP}, {"at": edge + land * 0.03 + right * 0.21, "up": Vector3.UP}]}
	var path := ClimbPath.new(plan, feet, Vector3.ZERO)
	var pose := ClimbPose.new()
	ped.skeleton.add_child(pose)
	pose.start(path, id >> 5 & 1)
	_pose = pose


func _over(ped: Pedestrian, delta: float) -> void:
	var pose := _pose as ClimbPose
	var u := minf(t / pose.path.time, 1.0)
	pose.u = u
	var next := pose.path.feet_at(u)
	ped.velocity = Vector3.ZERO
	ped.global_position = next
	ped._turn_to(_yaw, delta, 12.0)
	ped.speed_now = 0.6 * smoothstep(0.7, 1.0, u)
	ped._set_move_anim(ped.speed_now)
	if u >= 1.0:
		_drop_pose(ped)
		ped.global_position.y = 0.2
		_finish(ped)


func _drop_pose(ped: Pedestrian) -> void:
	if _pose != null and is_instance_valid(_pose):
		_pose.queue_free()
	_pose = null
	if ped.foot_lock != null:
		ped.foot_lock._forget()
		ped.foot_lock.active = true


## Wieder an Land: tropfnass und bedient. Beamte bleiben stehen, alle anderen laufen weg.
func _finish(ped: Pedestrian) -> void:
	phase = "done"
	ped.climber = null
	ped.blend.amount = 0.0
	ped.blend.seq = []
	ped.blend.seq_time = -1.0
	ped.blend.snapshot.clear()
	ped.anim_tree.active = true
	PedAnim.playback(ped.anim_tree).start(&"Stand")
	ped.collision_layer = 8
	ped.collision_mask = 1 | 2 | 4 | 8
	ped.velocity = Vector3.ZERO
	ped.knocked_out = false
	ped.stay_down = false
	ped.state = Pedestrian.State.PAUSE
	ped.pause_time = 1.2
	ped.remove_meta("keep_live")
	if ped.role == "officer":
		ped.stand_still()


## Arme und Beine an der Leiter: Hände und Füße gehen abwechselnd eine Sprosse höher, während der Körper steigt.
class LadderPose extends SkeletonModifier3D:
	const STEP := 0.6
	var at := Vector3.ZERO
	var land := Vector3.FORWARD
	var w := 0.0

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null or w <= 0.001:
			return
		var inv := sk.global_transform.affine_inverse()
		var turn := inv.basis.orthonormalized()
		var right := land.cross(Vector3.UP)
		var feet := sk.global_transform.origin.y
		var fwd := turn * land
		for i in 2:
			var s: String = "LR"[i]
			var sx := -1.0 if i == 0 else 1.0
			# Hand: greift, bleibt auf ihrer Sprosse, bis der Körper eine Doppelsprosse höher ist, dann rasch nach oben
			var hand := _rung(feet + 1.66, float(i) * 0.5)
			var foot := _rung(feet + 0.16, float(1 - i) * 0.5)
			var ha := at - land * 0.1 + right * sx * 0.17
			ha.y = hand
			var fa := at - land * 0.16 + right * sx * 0.11
			fa.y = foot
			LimbIK.reach(sk, sk.find_bone("DEF-thigh." + s), sk.find_bone("DEF-shin." + s), sk.find_bone("DEF-foot." + s), inv * fa, fwd + turn * right * sx * 0.35, w)
			LimbIK.reach(sk, sk.find_bone("DEF-upper_arm." + s), sk.find_bone("DEF-forearm." + s), sk.find_bone("DEF-hand." + s), inv * ha,
					turn * (right * sx * 0.7 - Vector3.UP - land * 0.2), w)

	func _rung(y: float, off: float) -> float:
		var q := y / STEP + off
		var f := q - floorf(q)
		return (floorf(q) + smoothstep(0.62, 1.0, f) - off) * STEP

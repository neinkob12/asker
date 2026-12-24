class_name Rolling
extends Node3D
## Treten und Rollen (Auftrag 69): Was der Spieler im Gehen mit dem Fuß erwischt, schießt weg; Bälle, Dosen und Flaschen rollen mit Klang, auf Wiese
## kurz, auf Asphalt weit, bergab von selbst. Autos drücken Dosen platt. Rollt ein Ball zu jemandem hin, spielt er ihn oft zurück.

const B := preload("res://scripts/loses/loses_balance.gd")
const TICK := 0.1

var kicked := 0
var returned := 0
var crushed := 0
var _sys: Node
var _voices: Array[AudioStreamPlayer3D] = []
var _follow: Array = []                  # Kennung je Stimme
var _cd := {}                            # Kennung → Zeit, bis der Fuß wieder trifft
var _t := 0.0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


func setup(sys: Node) -> void:
	_sys = sys
	_rng.seed = 6921
	for key: String in ["roll_can", "roll_glass", "roll_ball"]:
		LosesAudio.current.looped(key)                # beim Laden, sonst ruckelt der erste Ball
	for i in B.ROLL_VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		p.unit_size = 3.0
		p.max_distance = 28.0
		add_child(p)
		_voices.append(p)
		_follow.append(0)


func clear() -> void:
	_cd.clear()
	for i in _voices.size():
		_voices[i].stop()
		_follow[i] = 0


## Welche Rollschleife gehört zu dem Körper?
static func loop_of(kind: String) -> String:
	return String({"can": "roll_can", "beer": "roll_can", "tin": "roll_can", "paint": "roll_can", "paint_empty": "roll_can", "bottle": "roll_glass", "limo": "roll_glass", "pickles": "roll_glass",
			"ball": "roll_ball", "tennis": "roll_ball", "orange": "roll_ball", "apple": "roll_ball", "onion": "roll_ball"}.get(kind, ""))


func step(delta: float) -> void:
	_clock += delta
	var player: Node3D = _sys.get("game").get("player")
	var foot: bool = _sys.get("game").get("current_vehicle") == null and player != null and bool(player.get("active"))
	var me := _sys.call("player_pos") as Vector3
	if foot:
		var v: Vector3 = player.get("velocity")
		v.y = 0.0
		if v.length() > 0.8:
			_kick(me, v)
	_t += delta
	if _t < TICK:
		return
	_t = 0.0
	var rollers: Array = []
	for n in get_tree().get_nodes_in_group("throwables"):
		var t := n as Throwable
		if t == null or t.sleeping or t.freeze or t.global_position.distance_squared_to(me) > 1600.0:
			continue
		var speed := Vector2(t.linear_velocity.x, t.linear_velocity.z).length()
		if speed < 0.25:
			continue
		var grass := _grass(t.global_position)
		var slow := float(t.spec["roll"]) * (B.GRASS_SLOWS if grass and t.get_contact_count() > 0 else 1.0)
		if not ActionsBalance.THROW_KINDS.has(t.kind) or grass:
			t.angular_damp = maxf(slow, 0.05)
		t.linear_damp = 1.4 if grass and t.get_contact_count() > 0 else 0.12
		if speed > B.ROLL_MIN and t.get_contact_count() > 0:
			rollers.append([t.global_position.distance_squared_to(me), t, t.kind, speed, grass])
		if t.kind in ["ball", "tennis"] and speed > 0.9 and float(t.get_meta("gemeldet", 0.0)) < _clock:
			t.set_meta("gemeldet", _clock + B.DOG_BALL)
			get_node("/root/Events").call("send", "ball_rolls", {"ball": t, "kind": t.kind, "pos": t.global_position, "speed": speed})
		if t.kind == "ball" and speed > 1.2 and speed < 9.0:
			_maybe_return(t, me)
		if t.kind in ["can", "cup_empty", "cup"] and not t.has_meta("platt"):
			_maybe_crush(t)
	for n in get_tree().get_nodes_in_group("physprops"):
		var b := n as RigidBody3D
		if b == null or b.sleeping or not (String(b.get("kind")) in ["can", "bottle"]) or b.linear_velocity.length() < B.ROLL_MIN or b.get_contact_count() == 0:
			continue
		rollers.append([b.global_position.distance_squared_to(me), b, String(b.get("kind")), b.linear_velocity.length(), _grass(b.global_position)])
	_sound(rollers)


func _grass(p: Vector3) -> bool:
	return String(get_node("/root/Sfx").call("surface_at", p)) == "grass"


func _sound(rollers: Array) -> void:
	rollers.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	rollers = rollers.filter(func(r: Array) -> bool: return loop_of(r[2]) != "" and float(r[0]) < 500.0).slice(0, _voices.size())
	for i in _voices.size():
		var p := _voices[i]
		if i >= rollers.size():
			if p.playing:
				p.volume_db -= 9.0
				if p.volume_db < -50.0:
					p.stop()
			_follow[i] = 0
			continue
		var r: Array = rollers[i]
		var body := r[1] as Node3D
		var key := loop_of(r[2])
		p.global_position = body.global_position
		if _follow[i] != body.get_instance_id() or not p.playing:
			_follow[i] = body.get_instance_id()
			p.stream = LosesAudio.current.looped(key) if LosesAudio.current != null else null
			if p.stream != null and bool(get_node("/root/Sfx").get("enabled")):
				p.play(_rng.randf() * 1.2)
		p.volume_db = float(B.SOUNDS[key][1]) + clampf(-14.0 + float(r[3]) * 4.0, -14.0, 4.0) - (12.0 if r[4] else 0.0)
		p.pitch_scale = clampf(0.6 + float(r[3]) * 0.13, 0.6, 1.7)


## Der Fuß trifft, was vor ihm liegt (Dosen des Kleinlebens tritt `FindsBodies` selbst).
func _kick(me: Vector3, v: Vector3) -> void:
	for n in get_tree().get_nodes_in_group("throwables"):
		var t := n as Throwable
		if t == null or t.freeze or t.broken:
			continue
		var to := t.global_position - me
		var r := B.KICK_REACH + (0.12 if t.kind == "ball" else 0.0)
		if absf(to.x) > r or absf(to.z) > r or to.y > 0.5 or to.y < -0.5 or float(_cd.get(t.get_instance_id(), 0.0)) > _clock:
			continue
		to.y = 0.0
		if to.length() > r or to.dot(v) < -0.02:
			continue
		var id := t.get_instance_id()
		_cd[id] = _clock + 0.4
		if _cd.size() > 60:
			_cd.clear()
		var light := clampf(0.45 / maxf(t.mass, 0.05), 0.25, 1.0)
		var dir := (v.normalized() + to.normalized() * 0.45).normalized()
		if t.kind != "ball":
			dir = dir.rotated(Vector3.UP, _rng.randf_range(-0.25, 0.25))
		var speed := maxf(v.length() * (B.KICK_BALL if t.kind == "ball" else 1.25), B.KICK_BALL_MIN if t.kind == "ball" else 1.0) * light
		if t.mass > 0.85:
			speed *= 0.4                                    # ein Ziegel rutscht nur ein Stück
		t.sleeping = false
		t.linear_velocity = dir * speed + Vector3(0, speed * (B.KICK_LIFT if v.length() < 4.0 else B.KICK_LIFT * 2.0), 0)
		t.angular_velocity = Vector3(dir.z, 0, -dir.x) * speed * 4.0
		kicked += 1
		LosesAudio.current.impact(String(t.spec["sound"]), t.global_position, 3.0 + speed * 0.6, "earth" if _grass(t.global_position) else "")
		get_node("/root/Events").call("send", "thing_kicked", {"kind": t.kind, "pos": t.global_position, "speed": speed})
		if t.would_break(speed * 1.2) and t.kind in ["egg", "tomato", "cup"]:
			t.thrown = true
			t.shatter({"pos": t.global_position, "normal": Vector3.UP}, speed)


## Ein Passant, dem der Ball vor die Füße rollt, spielt ihn zurück (Wurf fest je Ball und Person, damit er nicht bei jedem Schritt neu würfelt).
func _maybe_return(t: Throwable, me: Vector3) -> void:
	if float(t.get_meta("pass", 0.0)) > _clock or t.global_position.distance_to(me) < 3.0:
		return
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var p := n as Pedestrian
		if p == null or p.dead or absf(p.global_position.x - t.global_position.x) > B.RETURN_REACH or absf(p.global_position.z - t.global_position.z) > B.RETURN_REACH:
			continue
		if absf(p.global_position.y - t.global_position.y) > 0.6 or not (p.state in [Pedestrian.State.WANDER, Pedestrian.State.STAND, Pedestrian.State.PAUSE]) or p.is_protected() or p.role == "officer":
			continue
		t.set_meta("pass", _clock + 2.5)
		if _rng.randf() > B.RETURN_CHANCE:
			return
		var to := me - t.global_position
		to.y = 0.0
		var far := to.length()
		var speed := clampf(far * 0.75, 4.0, B.RETURN_SPEED + 3.0)
		p.face(atan2(to.x, to.z))
		p.play_action(&"Kick")
		t.thrown = false
		t.linear_velocity = to.normalized().rotated(Vector3.UP, _rng.randf_range(-0.09, 0.09)) * speed + Vector3(0, 1.6, 0)
		t.angular_velocity = Vector3(to.z, 0, -to.x).normalized() * speed * 5.0
		returned += 1
		LosesAudio.current.impact("ball", t.global_position, 8.0)
		get_node("/root/Events").call("send", "ball_returned", {"ped": p, "pos": t.global_position})
		return


## Ein Reifen rollt darüber: platt. Danach rollt da nichts mehr.
func _maybe_crush(t: Throwable) -> void:
	for group: String in ["vehicles", "traffic_vehicles"]:
		for n in get_tree().get_nodes_in_group(group):
			var v := n as Node3D
			if v == null or v.global_position.distance_squared_to(t.global_position) > 9.0:
				continue
			var lp := v.to_local(t.global_position)
			if absf(lp.x) > 0.95 or absf(lp.x) < 0.5 or absf(lp.z) > 2.2 or lp.y > 0.35:
				continue
			squash(t)
			return


func squash(t: Throwable) -> void:
	t.set_meta("platt", true)
	crushed += 1
	for c in t.get_children():
		if c is MeshInstance3D:
			(c as Node3D).scale = Vector3(1.25, 0.22, 1.1)
			(c as Node3D).position.y *= 0.3
		elif c is CollisionShape3D:
			var box := BoxShape3D.new()
			box.size = Vector3(0.09, 0.022, 0.09)
			(c as CollisionShape3D).shape = box
			(c as CollisionShape3D).position.y = 0.013
	t.angular_damp = 3.0
	LosesAudio.current.play_at("crush", t.global_position)


func cheats(add: Callable, _place: Callable) -> void:
	for row: Array in [["Fußball vor dir", ["ball"]], ["Obst und Eier in die Hand", ["apple", "orange", "tomato", "egg", "egg", "egg"]], ["Farbdosen in die Hand", ["paint", "paint", "paint"]],
			["Getränke in die Hand", ["cup", "limo", "beer", "beer", "milk"]], ["Topf, Tasse, Gurkenglas, Konserve", ["pot", "cup_ceramic", "pickles", "tin"]], ["Papierflieger", ["plane", "plane", "plane"]]]:
		add.call("Lose Dinge", row[0], func() -> String:
			var th: Node = _sys.call("throwing")
			if th == null:
				return "Das System `actions` läuft nicht"
			if row[1][0] == "ball":
				var p: Node3D = _sys.get("game").get("player")
				th.call("spawn", "ball", p.global_position - p.global_transform.basis.z * 1.6 + Vector3(0, 0.3, 0), Vector3.ZERO)
				return "Lauf dagegen, oder heb ihn mit E auf"
			for i in (row[1] as Array).size():
				(th.get("carried") as Array).append(row[1][i])
				(th.call("_look_stack", row[1][i]) as Array).append(i)
			th.call("_refresh_held")
			return "Linke Maustaste halten und loslassen wirft")

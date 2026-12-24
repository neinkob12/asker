extends Node3D
## Parkende Autos (docs/anprall.md): Wer eins anstößt, weckt die Alarmanlage: Hupe oder Sirene, Warnblinker. Der Besitzer kommt aus der nächsten Haustür
## gelaufen, schimpft, schaltet ab (zweimal Piep) und meldet es, wenn du noch danebenstehst. Hart getroffen rutscht der Wagen weg. Explosionen und
## Schüsse in der Nähe wecken die ganze Straße.

const B := preload("res://scripts/anprall/anprall_balance.gd")
const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
const TICK := 0.72                       # s je Blinktakt

var alarms: Array = []                   # {node, model, left, t, kind, player, lamps, light, case}
var owner_of := {}                       # der Besitzer unterwegs: {ped, alarm, phase, t, door}
var stats := {"alarms": 0, "owners": 0, "shoved": 0, "chirps": 0, "reported": 0}
var shoved: Array = []
var _sys: AnprallSystem
var _streams: Array = []
var _meshes: Dictionary = {}             # Modell → Netz der vier Blinker
var _seed := 69000


func setup(sys: AnprallSystem) -> void:
	_sys = sys
	for i in 3:
		var s := (load("res://assets/audio/anprall/alarm_%d.wav" % i) as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
		_streams.append(s)
	FigureReserve.register(sys.game, "besitzer", self, 1, 69100)
	Events.on("parked_car_hit", _on_hit)
	Events.on("vehicle_shot", _on_shot)
	Events.on("vehicle_exploded", _on_blast)
	Events.on("vehicle_blast", _on_blast)


func _exit_tree() -> void:
	Events.off("parked_car_hit", _on_hit)
	Events.off("vehicle_shot", _on_shot)
	Events.off("vehicle_exploded", _on_blast)
	Events.off("vehicle_blast", _on_blast)


## Fest je Stellplatz: Hat dieses Auto eine Anlage, und wie klingt sie?
static func _dice(p: Vector3, salt: int) -> float:
	return float(absi(hash(Vector3i(roundi(p.x * 4.0), roundi(p.z * 4.0), salt))) % 1000) / 1000.0


func _on_hit(d: Dictionary) -> void:
	var raw: Variant = d.get("body")
	if raw == null or not is_instance_valid(raw) or (raw as Node).is_queued_for_deletion() or not (raw as Node).has_meta("parked_car"):
		return
	var body := raw as StaticBody3D
	var speed := float(d.get("impact", 0.0))
	var model := String((body.get_meta("parked_car") as Dictionary)["model"])
	var home := body.global_position
	var node: Node3D = body
	if speed >= B.SHOVE_FROM:
		node = shove(body, d.get("dir", Vector3.FORWARD), speed, d.get("pos", home))
	if speed >= B.ALARM_HIT and _dice(home, 1) < B.ALARM_SHARE:
		ring(node, model, home, true)
	_sys.tell("parked_car", home, d.get("dir", Vector3.ZERO), speed, "car")


## Aus der Kulisse wird ein echtes Auto, das unter dem Stoß wegrutscht. Die ältesten umgeschobenen verschwinden, wenn niemand hinsieht.
func shove(body: StaticBody3D, dir: Vector3, speed: float, at: Vector3) -> Node3D:
	var rid := body.get_rid()
	var info: Dictionary = _sys.game.world.take_parked(body)
	var push := Vector3(dir.x, 0, dir.z).normalized()
	var v: Vehicle = _sys.game.spawn_vehicle(info["model"], info["paint"], info["transform"], Vector3.ZERO, [rid] as Array[RID])
	v.linear_velocity = push * speed * 0.42
	var arm := at - v.global_position
	v.angular_velocity.y = clampf(arm.z * push.x - arm.x * push.z, -1.2, 1.2) * speed * 0.09
	v.take_hit(speed * 0.8, at, null)
	v.set_meta("stolen_from", "parked")
	stats["shoved"] += 1
	shoved.append(v)
	return v


func _on_shot(d: Dictionary) -> void:
	var n: Variant = d.get("node")
	if n != null and is_instance_valid(n) and (n as Node).has_meta("parked_car"):
		var body := n as Node3D
		if _dice(body.global_position, 1) < B.ALARM_SHARE:
			ring(body, String((body.get_meta("parked_car") as Dictionary)["model"]), body.global_position, true)


func _on_blast(d: Dictionary) -> void:
	var at: Vector3 = d["pos"]
	var list: Array = _sys.game.world.parked.filter(func(b: Node3D) -> bool: return is_instance_valid(b) and b.global_position.distance_to(at) < B.ALARM_BLAST and _dice(b.global_position, 1) < B.ALARM_SHARE)
	list.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(at) < b.global_position.distance_to(at))
	for b: Node3D in list.slice(0, B.ALARMS_MAX):
		ring(b, String((b.get_meta("parked_car") as Dictionary)["model"]), b.global_position, false)


func ring(node: Node3D, model: String, home: Vector3, by_player: bool) -> void:
	for a: Dictionary in alarms:
		if a["node"] == node:
			a["left"] = B.ALARM_TIME
			return
	if alarms.size() >= B.ALARMS_MAX or not _sys.near(home, 130.0):
		return
	stats["alarms"] += 1
	var hold := Node3D.new()
	add_child(hold)
	hold.global_transform = node.global_transform
	var size := CarOutline.size_of(model)
	var lamps := MeshInstance3D.new()
	lamps.mesh = _lamp_mesh(model)
	lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamps.visible = false
	hold.add_child(lamps)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.12)
	light.omni_range = 6.5
	light.light_energy = 1.4
	light.position.y = 0.9
	light.visible = false
	hold.add_child(light)
	var voice := AudioStreamPlayer3D.new()
	voice.stream = _streams[int(_dice(home, 2) * 2.999)]
	voice.pitch_scale = lerpf(0.94, 1.07, _dice(home, 3))
	voice.volume_db = -5.0
	voice.unit_size = 9.0
	voice.max_distance = 130.0
	voice.position.y = 0.8
	voice.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	hold.add_child(voice)
	if Sfx.enabled:
		voice.play()
	var a := {"node": node, "id": node.get_instance_id(), "hold": hold, "lamps": lamps, "light": light, "voice": voice, "left": B.ALARM_TIME, "t": 0.0, "home": home, "half": size, "called": not by_player or _dice(home, 4) > B.OWNER_CHANCE}
	alarms.append(a)


## Vier Blinker an den Ecken der Karosserie, einmal je Modell gebaut
func _lamp_mesh(model: String) -> ArrayMesh:
	if _meshes.has(model):
		return _meshes[model]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	box.size = Vector3(0.17, 0.085, 0.12)
	for c: Vector3 in CarModels.corners(model):
		st.append_from(box, 0, Transform3D(Basis.IDENTITY, Vector3(c.x - signf(c.x) * 0.055, c.y, c.z - signf(c.z) * 0.035)))
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(2.4, 1.1, 0.15)
	mesh.surface_set_material(0, m)
	_meshes[model] = mesh
	return mesh


func tick(delta: float) -> void:
	for k in range(alarms.size() - 1, -1, -1):
		var a: Dictionary = alarms[k]
		var node := instance_from_id(a["id"]) as Node3D
		a["left"] = float(a["left"]) - delta
		a["t"] = float(a["t"]) + delta
		if node == null or node.is_queued_for_deletion() or float(a["left"]) <= 0.0 or not _sys.near(a["home"], 180.0) or node == _sys.game.current_vehicle:
			stop(a)
			continue
		(a["hold"] as Node3D).global_transform = node.global_transform
		var on := fmod(float(a["t"]), TICK) < TICK * 0.5
		(a["lamps"] as Node3D).visible = on
		(a["light"] as Node3D).visible = on and k < 3
		if not a["called"] and float(a["t"]) > B.OWNER_AFTER:
			a["called"] = true
			_call_owner(a)
	_tick_owner(delta)
	for k in range(shoved.size() - 1, -1, -1):
		var v: Variant = shoved[k]
		if not is_instance_valid(v):
			shoved.remove_at(k)
		elif v == _sys.game.current_vehicle:                # jetzt gehört er dir
			shoved.remove_at(k)
		elif shoved.size() > B.SHOVE_MAX and not _sys.in_view((v as Node3D).global_position) and not _sys.near((v as Node3D).global_position, 40.0):
			(v as Node).queue_free()
			shoved.remove_at(k)


func stop(a: Dictionary) -> void:
	alarms.erase(a)
	if is_instance_valid(a["hold"]):
		(a["hold"] as Node).queue_free()


# ------------------------------------------------------------------------------------------------------ Der Besitzer

func _call_owner(a: Dictionary) -> void:
	if not owner_of.is_empty() or _sys.other("wanted") != null and _sys.other("wanted").get("stars") is int and int(_sys.other("wanted").get("stars")) >= 3:
		return
	var home: Vector3 = a["home"]
	var best := Vector3.INF
	for d: Array in _sys.game.world.placement["doors"]:
		var p := Vector3(float(d[0]) + float(d[2]) * 0.7, WorldBuilder.CURB, -(float(d[1]) + float(d[3]) * 0.7))
		var l := p.distance_to(home)
		if l < B.OWNER_DOOR and l > 5.0 and l < best.distance_to(home) and not (_sys.near(p, 25.0) and _sys.in_view(p)):
			best = p
	if best == Vector3.INF:
		return
	var map := get_viewport().world_3d.navigation_map
	_seed += 1
	var ped: Pedestrian = FigureReserve.civilian(_sys.game, "besitzer", self, _seed, NavPoints.closest(map, best))
	if ped == null:
		return
	stats["owners"] += 1
	ped.set_meta("keep_live", true)
	owner_of = {"ped": ped.get_instance_id(), "alarm": a, "phase": "run", "t": 0.0, "door": best}
	ped.go_to(_beside(a, best), 3.4)


static func _beside(a: Dictionary, from: Vector3) -> Vector3:
	var to: Vector3 = from - a["home"]
	to.y = 0.0
	return (a["home"] as Vector3) + to.normalized() * ((a["half"] as Vector3).x * 0.5 + 0.9)


func _tick_owner(delta: float) -> void:
	if owner_of.is_empty():
		return
	var ped := instance_from_id(owner_of["ped"]) as Pedestrian
	owner_of["t"] = float(owner_of["t"]) + delta
	if ped == null or ped.is_queued_for_deletion() or ped.dead or not _sys.near(ped.global_position, 160.0):
		_free_owner()
		return
	if ped.state in [Pedestrian.State.FLEE, Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.FIGHT, Pedestrian.State.STAGGER]:
		if float(owner_of["t"]) > 30.0:
			_free_owner()
		return
	var a: Dictionary = owner_of["alarm"]
	var there := Vector2(ped.global_position.x - a["home"].x, ped.global_position.z - a["home"].z).length()
	match String(owner_of["phase"]):
		"run":
			if there < 5.5 or float(owner_of["t"]) > B.OWNER_GIVE_UP:
				owner_of["phase"] = "look"
				owner_of["t"] = 0.0
				_sys.fx.play("piep", ped.global_position + Vector3(0, 1.0, 0), -6.0)
				stats["chirps"] += 1
				if alarms.has(a):
					stop(a)
				ped.begin_act("hips")
				ped.face(ped.yaw_to(a["home"]))
		"look":
			if float(owner_of["t"]) > 1.6:
				owner_of["phase"] = "talk"
				owner_of["t"] = 0.0
				var close := _sys.near(ped.global_position, 16.0)
				ped.begin_act("phone" if not close else "talk")
				if close:
					ped.face(ped.yaw_to(_sys.eye()))
					stats["reported"] += 1
					Events.send("crime", {"kind": "vandalism", "pos": a["home"], "severity": 100.0})
				_sys.say("Besitzer", B.LINES, ped)
		"talk":
			if float(owner_of["t"]) > 14.0:
				owner_of["phase"] = "home"
				owner_of["t"] = 0.0
				ped.go_to(owner_of["door"], 1.4)
		"home":
			if ped.global_position.distance_to(owner_of["door"]) < 1.6 or float(owner_of["t"]) > 60.0:
				_free_owner()


func _free_owner() -> void:
	var ped := instance_from_id(owner_of["ped"]) as Pedestrian if not owner_of.is_empty() else null
	if ped != null:
		ped.remove_meta("keep_live")
		if not ped.dead and not _sys.in_view(ped.global_position):
			ped.queue_free()
		elif not ped.dead:
			var id := ped.get_instance_id()                       # noch im Bild: Er geht spazieren und verschwindet später
			ped.go_to(NavPoints.random_point_near(get_viewport().world_3d.navigation_map, ped.global_position, 25.0, 50.0), 1.3)
			get_tree().create_timer(25.0).timeout.connect(func() -> void:
				var p := instance_from_id(id) as Pedestrian
				if p != null and not p.dead:
					p.queue_free())
	owner_of = {}


func clear() -> void:
	for a: Dictionary in alarms.duplicate():
		stop(a)
	if not owner_of.is_empty():
		var ped := instance_from_id(owner_of["ped"]) as Node
		if ped != null:
			ped.queue_free()
	owner_of = {}
	shoved.clear()


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Gegenfahren", "Alarm am nächsten parkenden Auto", func() -> String:
		var best: Node3D = null
		for b: Node3D in _sys.game.world.parked:
			if is_instance_valid(b) and (best == null or b.global_position.distance_to(_sys.eye()) < best.global_position.distance_to(_sys.eye())):
				best = b
		if best == null or not _sys.near(best.global_position, 120.0):
			return "Kein Auto in der Nähe"
		ring(best, String((best.get_meta("parked_car") as Dictionary)["model"]), best.global_position, true)
		if not alarms.is_empty():
			alarms[-1]["called"] = false
		return "Alarm! Der Besitzer kommt gleich")

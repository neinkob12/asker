extends Node3D
## Platte Reifen (Auftrag 67, docs/details-autos.md): Ein Schuss oder Stich ins Rad lässt jeden Reifen platzen, am eigenen Auto, an geparkten, im
## Verkehr und an der Streife. Knall oder Zischen, die Ecke sackt ab, beim Fahren schlägt die Felge Funken. Fahrbare Autos ziehen zur Seite und
## werden langsamer (`Vehicle`); im Verkehr rollt der Fahrer aus und schleicht weiter, die Streife fällt zurück.

const SHARP := ["Messer", "Scherbe"]     # Waffen ohne Kugel, die einen Reifen aufstechen
const GROW := 0.05                       # m um den Reifen, die noch als Treffer zählen
const PACE := {"car": 0.42, "bus": 0.7, "police": 0.5, "ambulance": 0.6, "fire": 0.7}      # Tempo mit einem platten Reifen, jeder weitere noch einmal × 0,7
const ROLL_OUT := 3.2                    # m/s², mit denen ein Fahrer im Verkehr ausrollt ...
const HOLD := 5.0                        # ... und so lange steht er mit Warnblinker
const SPARK_SPEED := 4.0                 # m/s, darunter keine Funken
const REACH := 60.0
const SPARKS := 4                        # Funkenquellen
const SOUNDS := "res://assets/audio/cardetails/"

var sys: Node
var flats := {}                          # Kennung des Knotens -> {node, kind, wheels: Array, pos} (nur geparkte und Verkehr; das eigene Auto weiß es selbst)
var stats := {"shot": 0, "cut": 0}
var sparking := 0
var _emitters: Array[CPUParticles3D] = []
var _rim: AudioStreamPlayer3D
var _cut := false


func setup(s: Node) -> void:
	sys = s
	top_level = true
	for i in SPARKS:
		_emitters.append(_make_sparks())
	_rim = AudioStreamPlayer3D.new()
	_rim.unit_size = 9.0
	_rim.max_distance = 80.0
	_rim.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	if ResourceLoader.exists(SOUNDS + "rim_loop.wav"):
		var l := (load(SOUNDS + "rim_loop.wav") as AudioStreamWAV).duplicate() as AudioStreamWAV
		l.loop_mode = AudioStreamWAV.LOOP_FORWARD
		l.loop_begin = 0
		l.loop_end = int(l.get_length() * l.mix_rate)
		_rim.stream = l
	add_child(_rim)
	Events.on("vehicle_shot", _on_shot)
	Events.on("tire_burst", _on_burst)
	Events.on("vehicle_entered", _on_entered)


func _exit_tree() -> void:
	Events.off("vehicle_shot", _on_shot)
	Events.off("tire_burst", _on_burst)
	Events.off("vehicle_entered", _on_entered)


# ------------------------------------------------------------------------------------------------------ Treffer

## Nummer des Rades, das an `local` (Raum des Wagens) getroffen ist, sonst -1. `wheels` wie in `CarModels.parts`.
static func wheel_at(wheels: Array, local: Vector3) -> int:
	for i in wheels.size():
		var p: Vector3 = wheels[i]["pos"]
		if Vector2(local.y - p.y, local.z - p.z).length() < float(wheels[i]["radius"]) + GROW and absf(local.x) > absf(p.x) - 0.3 and signf(local.x) == signf(p.x):
			return i
	return -1


static func model_of(node: Node) -> String:
	if node is Vehicle:
		return (node as Vehicle).model_name
	if node.has_meta("parked_car"):
		return String((node.get_meta("parked_car") as Dictionary)["model"])
	var veh: Variant = node.get("veh")
	return String(veh.model) if veh != null else ""


func _on_shot(d: Dictionary) -> void:
	var node := d["node"] as Node3D
	var sharp := SHARP.has(String(d.get("weapon", "")))
	if node == null or not (bool(d.get("holes", true)) or sharp):
		return
	var model := model_of(node)
	if not CarModels.SPECS.has(model):
		return                                       # Busse haben Zwillingsreifen, Zweiräder rechnet `riders`
	var i := wheel_at(CarModels.parts(model)["wheels"], node.to_local(d["pos"]))
	if i < 0:
		return
	burst(node, i, sharp)


## Rad `i` von `node` verliert die Luft. `cut`: gestochen (zischt) statt geplatzt (knallt).
func burst(node: Node3D, i: int, cut := false) -> bool:
	_cut = cut
	stats["cut" if cut else "shot"] += 1
	if node is Vehicle:
		var before: bool = (node as Vehicle).wheel_flat[i]
		CarFx.burst_tire(node as Vehicle, i)
		_cut = false
		return not before
	var id := node.get_instance_id()
	var rec: Dictionary = flats.get(id, {"node": node, "kind": "parked" if node.has_meta("parked_car") else "traffic", "wheels": [], "pos": node.global_position})
	if (rec["wheels"] as Array).has(i):
		return false
	(rec["wheels"] as Array).append(i)
	flats[id] = rec
	var parts: Array = CarModels.parts(model_of(node))["wheels"]
	_on_burst({"vehicle": node, "wheel": i, "pos": node.to_global(parts[i]["pos"])})
	_cut = false
	if rec["kind"] == "parked":
		_lean_parked(node, parts, rec["wheels"])
	else:
		_lean_traffic(node, parts, rec["wheels"])
		_slow_down(node, (rec["wheels"] as Array).size())
	return true


## Geparkte Autos stehen in einem Sammelbild: Der Wagen sackt über dem Rad ab, der platte Reifen verschwindet dabei ein Stück im Asphalt.
func _lean_parked(node: Node3D, parts: Array, wheels: Array) -> void:
	var info: Dictionary = node.get_meta("parked_car")
	var xf := node.global_transform * CarSag.pose(CarSag.tilt(parts, wheels))
	node.set_meta("sag", CarSag.tilt(parts, wheels))
	for mmi: MultiMeshInstance3D in info["mmis"]:
		mmi.multimesh.set_instance_transform(int(info["mm_index"]), xf)


func _lean_traffic(body: Node3D, parts: Array, wheels: Array) -> void:
	var xf := CarSag.pose(CarSag.tilt(parts, wheels))
	for n in body.get_children():
		if n is Node3D and not n is CollisionShape3D:
			(n as Node3D).transform = xf
	var shown: Array = body.get("_wheels")
	for i: int in wheels:
		if i < shown.size():
			(shown[i]["node"] as CarWheel).squash(PhysicsBalance.TIRE_FLAT_SQUASH, PhysicsBalance.TIRE_FLAT_WIDE)


func _slow_down(body: Node3D, count: int) -> void:
	var v: TrafficVeh = body.get("veh")
	var traffic: Node = sys.game.systems.get("traffic")
	v.pace *= float(PACE.get(v.kind, 0.5)) if count == 1 else 0.7
	v.accel *= 0.6
	if traffic != null and not v.is_emergency() and v.state == "drive":
		traffic.brake_hit(v, HOLD, false, ROLL_OUT)


## Der Spieler nimmt ein Auto mit plattem Reifen: Es bleibt platt.
func _on_entered(d: Dictionary) -> void:
	var v := d.get("vehicle") as Vehicle
	if v == null or String(d.get("source", "own")) == "own":
		return
	for id: int in flats.keys():
		var rec: Dictionary = flats[id]
		var gone := not is_instance_valid(rec["node"]) or (rec["node"] as Node).is_queued_for_deletion()
		if gone and (rec["pos"] as Vector3).distance_to(v.global_position) < 1.5:
			for i: int in rec["wheels"]:
				v.set_flat(i)
			flats.erase(id)
			return


# ------------------------------------------------------------------------------------------------------ Bild und Ton

func _on_burst(d: Dictionary) -> void:
	var pos: Vector3 = d["pos"]
	if pos.distance_squared_to(sys.player_pos()) > REACH * REACH:
		return
	if not _cut:
		CarSounds.play(self, "tire_bang_%d" % (randi() % 2), pos, 2.0, 70.0)
		_dust(pos)
	CarSounds.play(self, "tire_hiss_0", pos, -6.0 if _cut else -14.0, 25.0, 1.0 if _cut else 1.35)


## Staub und Gummifetzen, ein Stoß.
func _dust(pos: Vector3) -> void:
	for e: Array in [["chunk", 9, 0.32, Vector2(1.5, 5.0), 0.9, Color(0.5, 0.5, 0.5)], ["veil", 7, 0.5, Vector2(0.3, 1.2), 0.9, Color(0.62, 0.6, 0.57, 0.3)]]:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 0.95
		p.local_coords = false
		p.amount = e[1]
		p.lifetime = e[4]
		p.mesh = CarFx.fx_mesh("chunk") if e[0] == "chunk" else load("res://scripts/details/car_marks.gd")._smoke_mesh()
		p.scale_amount_min = float(e[2]) * 0.4
		p.scale_amount_max = float(e[2])
		p.direction = Vector3.UP
		p.spread = 75.0
		p.initial_velocity_min = (e[3] as Vector2).x
		p.initial_velocity_max = (e[3] as Vector2).y
		p.gravity = Vector3(0, -9.8, 0) if e[0] == "chunk" else Vector3(0, 0.3, 0)
		p.angular_velocity_max = 400.0
		p.particle_flag_rotate_y = e[0] == "chunk"
		p.color = e[5]
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		p.global_position = pos
		p.emitting = true
		get_tree().create_timer(float(e[4]) + 0.3).timeout.connect(p.queue_free)


static var _streak: BoxMesh
func _make_sparks() -> CPUParticles3D:
	if _streak == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		_streak = BoxMesh.new()
		_streak.size = Vector3(0.004, 0.07, 0.004)
		_streak.material = mat
	var p := CPUParticles3D.new()
	p.amount = 90
	p.lifetime = 0.42
	p.local_coords = false
	p.mesh = _streak
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.particle_flag_align_y = true
	p.spread = 32.0
	p.gravity = Vector3(0, -7.0, 0)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(2.6, 2.1, 1.2))
	ramp.set_color(1, Color(0.55, 0.12, 0.02))
	ramp.add_point(0.5, Color(2.0, 0.9, 0.2))
	p.color_ramp = ramp
	p.emitting = false
	add_child(p)
	return p


func tick(delta: float) -> void:
	var center: Vector3 = sys.player_pos()
	var hot: Array = []                          # [Tempo, Ort, Bewegung]
	for v: Node in sys.game.vehicles.get_children():
		if not v is Vehicle or not (v as Vehicle).wheel_flat.has(true) or (v as Vehicle).has_exploded:
			continue
		var car := v as Vehicle
		var speed := car.linear_velocity.length()
		if speed < SPARK_SPEED or car.global_position.distance_squared_to(center) > REACH * REACH:
			continue
		for i in car.wheels.size():
			if car.wheel_flat[i] and car.wheels[i].is_in_contact():
				hot.append([speed, car.wheels[i].get_contact_point(), car.linear_velocity])
	for id: int in flats.keys():
		var rec: Dictionary = flats[id]
		if not is_instance_valid(rec["node"]) or (rec["node"] as Node).is_queued_for_deletion():
			if not rec.has("gone"):
				rec["gone"] = 2.0
			rec["gone"] -= delta
			if float(rec["gone"]) < 0.0:
				flats.erase(id)
			continue
		if rec["kind"] == "parked":
			continue
		var body: Node3D = rec["node"]
		rec["pos"] = body.global_position
		var veh: TrafficVeh = body.get("veh")
		if veh.speed < SPARK_SPEED or body.global_position.distance_squared_to(center) > REACH * REACH:
			continue
		for i: int in rec["wheels"]:
			var at: Vector3 = CarModels.parts(veh.model)["wheels"][i]["pos"]
			hot.append([veh.speed, body.global_transform * Vector3(at.x, 0.0, at.z), Vector3(veh.dir.x, 0, veh.dir.y) * veh.speed])
	sparking = mini(hot.size(), SPARKS)
	for k in SPARKS:
		var p := _emitters[k]
		var on := k < hot.size()
		if on:
			var vel: Vector3 = hot[k][2]
			p.global_position = (hot[k][1] as Vector3) + Vector3(0, 0.03, 0)
			p.direction = (-vel.normalized() + Vector3(0, 0.35, 0)).normalized()
			p.initial_velocity_min = vel.length() * 0.10 + 0.5
			p.initial_velocity_max = vel.length() * 0.38 + 1.5
		if p.emitting != on:
			p.emitting = on
	if hot.is_empty():
		if _rim.playing:
			_rim.stop()
		return
	var fast: float = hot[0][0]
	_rim.global_position = hot[0][1]
	_rim.volume_db = lerpf(-20.0, -7.0, clampf(fast / 18.0, 0.0, 1.0))
	_rim.pitch_scale = clampf(0.55 + fast * 0.035, 0.6, 1.5)
	if not _rim.playing and _rim.stream != null:
		_rim.play()


func clear() -> void:
	for id: int in flats.keys():
		var node: Variant = flats[id]["node"]
		if is_instance_valid(node) and flats[id]["kind"] == "parked":
			_lean_parked(node, CarModels.parts(model_of(node))["wheels"], [])
	flats.clear()


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Details", "Reifen am nächsten Auto zerschießen", func() -> String:
		var at: Vector3 = sys.player_pos()
		var best: Node3D = null
		for list: Array in [sys.game.vehicles.get_children(), sys.game.world.parked, get_tree().get_nodes_in_group("traffic_vehicles")]:
			for n: Node in list:
				if n is Node3D and CarModels.SPECS.has(model_of(n)) and (best == null or (n as Node3D).global_position.distance_to(at) < best.global_position.distance_to(at)):
					best = n
		if best == null:
			return "Kein Auto in der Nähe"
		var side := 1.0 if best.to_local(at).x > 0.0 else -1.0
		var parts: Array = CarModels.parts(model_of(best))["wheels"]
		for i in parts.size():
			if signf((parts[i]["pos"] as Vector3).x) == side and burst(best, i):
				return "Reifen platt"
		return "Auf dieser Seite sind schon alle platt")

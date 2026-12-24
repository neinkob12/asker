class_name HydrantFountain
extends Node3D
## Fontäne eines abgerissenen Hydranten (Auftrag 67): Wassersäule und Tropfen rechnet `shaders/fontaene.gdshader`, dazu eine Lache, die wächst
## und wieder trocknet. Der Strahl hebt Autos an, wirft Leichtes hoch, löscht Feuer und wäscht, wer darin steht.

const B := preload("res://scripts/details/street_balance.gd")

static var _meshes := {}

var t := 0.0
var pressure := 0.0
var pool := 0.0
var done := false
var _mat: ShaderMaterial
var _pool_mat: ShaderMaterial
var _jet: MeshInstance3D
var _sound: AudioStreamPlayer3D
var _wash := 0.0


func setup(pos: Vector3, seed_value: int) -> void:
	global_position = pos
	_jet = MeshInstance3D.new()
	_jet.mesh = _drops(int(B.DROPS * float(B.DROPS_BY_LEVEL[DetailsSystem.level()])))
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/fontaene.gdshader")
	_mat.set_shader_parameter("hoehe", B.FOUNTAIN_HEIGHT)
	_jet.material_override = _mat
	_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_jet.custom_aabb = AABB(Vector3(-6, -0.5, -6), Vector3(12, 9, 12))
	_jet.visibility_range_end = 160.0
	add_child(_jet)
	var water := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(B.POOL_SIZE, B.POOL_SIZE)
	water.mesh = q
	_pool_mat = ShaderMaterial.new()
	_pool_mat.shader = preload("res://shaders/lache.gdshader")
	_pool_mat.set_shader_parameter("zufall", float(seed_value % 97))
	water.material_override = _pool_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.visibility_range_end = 70.0
	add_child(water)
	water.position = Vector3(0, 0.018, 0)
	_sound = AudioStreamPlayer3D.new()
	_sound.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	var wav: AudioStreamWAV = preload("res://assets/audio/details/fontaene.wav")
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_sound.stream = wav
	_sound.unit_size = 9.0
	_sound.max_distance = 90.0
	add_child(_sound)


func stop() -> void:
	t = maxf(t, B.FOUNTAIN_FULL)


func tick(delta: float, wind: Vector2) -> void:
	t += delta
	var want := clampf(t / 0.35, 0.0, 1.0) * (1.0 - smoothstep(0.0, B.FOUNTAIN_FADE, t - B.FOUNTAIN_FULL))
	want *= 0.94 + 0.06 * sin(t * 7.3) * sin(t * 3.1)
	pressure = want
	var over := t - B.FOUNTAIN_FULL - B.FOUNTAIN_FADE
	pool = clampf(0.25 + t / B.POOL_GROW, 0.0, 1.0)
	_mat.set_shader_parameter("druck", pressure)
	_mat.set_shader_parameter("wind", wind)
	_pool_mat.set_shader_parameter("gr", pool)
	_pool_mat.set_shader_parameter("tropfen", pressure)
	_pool_mat.set_shader_parameter("nass", clampf(t * 0.8, 0.0, 1.0) * (1.0 - clampf(over / B.POOL_DRY, 0.0, 1.0)))
	var on := pressure > 0.01
	if _jet.visible != on:
		_jet.visible = on
	if Sfx.enabled:
		_sound.volume_db = linear_to_db(maxf(pressure, 0.001)) + 1.0
		if on and not _sound.playing:
			_sound.play()
		elif not on and _sound.playing:
			_sound.stop()
	done = over > B.POOL_DRY


## Alle Physikschritte: der Druck von unten. Gibt zurück, wie viele Körper er gerade trifft.
func push(space: PhysicsDirectSpaceState3D) -> int:
	if pressure < 0.1:
		return 0
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CylinderShape3D.new()
	s.radius = B.PUSH_RADIUS
	s.height = 2.4
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0, 1.3, 0))
	q.collision_mask = 2 | 4 | 16 | 32 | 64
	var n := 0
	for r: Dictionary in space.intersect_shape(q, 12):
		var body := r["collider"] as RigidBody3D
		if body == null or body.freeze:
			continue
		n += 1
		body.sleeping = false
		var up := (B.PUSH_CAR if body.mass > 300.0 else B.PUSH_LIGHT) * pressure
		if body.linear_velocity.y > 4.0:
			continue
		var at := Vector3(global_position.x, body.global_position.y, global_position.z) - body.global_position
		body.apply_force(Vector3(0, body.mass * up, 0), at.limit_length(1.6))
	return n


## Zweimal je Sekunde: nass machen und löschen. `player` ist der Ort des Spielers.
func wash(delta: float, player: Vector3) -> void:
	_wash -= delta
	if _wash > 0.0 or pressure < 0.15:
		return
	_wash = 0.5
	Events.send("fire_douse", {"pos": global_position + Vector3(0, 0.6, 0), "radius": B.WET_RADIUS, "amount": 0.6 * pressure, "kind": "water", "by": null})
	if player.distance_to(global_position) < B.WET_RADIUS:
		Events.send("player_washed", {})
		Events.send("got_wet", {"pos": player, "amount": 0.5, "player": true})
	for p in get_tree().get_nodes_in_group("pedestrians"):
		var ped := p as Pedestrian
		if ped != null and not ped.dead and ped.global_position.distance_to(global_position) < B.WET_RADIUS + 0.6:
			ped.panic(global_position)


static func _drops(n: int) -> ArrayMesh:
	if _meshes.has(n):
		return _meshes[n]
	var rng := RandomNumberGenerator.new()
	rng.seed = 6712
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var u := float(i) / n
		var kind := 0.0 if u < 0.09 else (0.5 if u < 0.98 else 1.0)
		var c := Color(rng.randf(), rng.randf(), kind)
		var z := Vector2(rng.randf(), rng.randf())
		for uv: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_color(c)
			st.set_uv(uv)
			st.set_uv2(z)
			st.add_vertex(Vector3.ZERO)
	_meshes[n] = st.commit()
	return _meshes[n]

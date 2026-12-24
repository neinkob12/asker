extends ServiceRound
## Kehrmaschine (Auftrag 69): fährt früh am Morgen langsam am Rand entlang, die Besen drehen, Wasser sprüht, hinter ihr bleibt ein nasser Streifen, und was an
## losem Müll im Weg liegt, ist weg. Kommt jemand von hinten, hebt sie die Besen und fährt normal weiter.

const Kit := preload("res://scripts/betrieb/betrieb_kit.gd")
const WORK_SPEED := 2.6                  # m/s
const TRAIL := 46                        # Stücke nasser Straße
const TRAIL_STEP := 1.3
const TRAIL_TIME := 55.0                 # s, bis ein Stück trocken ist

var sweeping := true
var brooms: Array[Node3D] = []
var _beacon: Node3D
var _spray: GPUParticles3D
var _trail: MultiMesh
var _trail_node: MultiMeshInstance3D
var _born: PackedFloat32Array
var _i := 0
var _last := Vector3.INF
var _sound: AudioStreamPlayer3D
var _hurry := 0.0
var _turn := 0.0


func begin() -> void:
	var at := Kit.points("kehrmaschine", "KM_Besen/orte")
	for i in 2:
		brooms.append(attach("broom%d" % i, Kit.make("KM_Besen"), Transform3D(Basis.IDENTITY, at[i] if at.size() == 2 else Vector3(-0.5 + i, 0, -1.7))))
	_beacon = attach("beacon", Kit.beacon("kehrmaschine"))
	_spray = GPUParticles3D.new()
	_spray.amount = 40
	_spray.lifetime = 0.55
	_spray.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 3, 4))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.75, 0.02, 0.05)
	pm.direction = Vector3(0, -0.4, -1)
	pm.spread = 28.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0, -5, 0)
	pm.scale_min = 0.5
	_spray.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.9, 0.95, 0.35)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	_spray.draw_pass_1 = q
	attach("spray", _spray, Transform3D(Basis.IDENTITY, Vector3(0, 0.3, -1.95)))
	_build_trail()
	v.lat_goal = 0.0
	set_phase("roam")                                    # sie hat kein Ziel, sie kehrt ihren Weg entlang


func _build_trail() -> void:
	_trail = MultiMesh.new()
	_trail.transform_format = MultiMesh.TRANSFORM_3D
	_trail.use_custom_data = true
	var p := PlaneMesh.new()
	p.size = Vector2(1.75, TRAIL_STEP + 0.05)
	p.material = load("res://scripts/betrieb/wet_trail.tres") if ResourceLoader.exists("res://scripts/betrieb/wet_trail.tres") else _wet()
	_trail.mesh = p
	_trail.instance_count = TRAIL
	_born.resize(TRAIL)
	for i in TRAIL:
		_born[i] = -INF
		_trail.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
	_trail_node = MultiMeshInstance3D.new()
	_trail_node.multimesh = _trail
	_trail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_node.custom_aabb = AABB(Vector3(-600, -5, -600), Vector3(1200, 20, 1200))
	service.add_child(_trail_node)


static func _wet() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
varying flat float wet;
void vertex() { wet = INSTANCE_CUSTOM.x; }
void fragment() {
	float edge = smoothstep(0.0, 0.14, UV.x) * smoothstep(1.0, 0.86, UV.x);
	float streak = 0.75 + 0.25 * sin(UV.x * 61.0) * sin(UV.x * 23.0 + 1.3);
	ALBEDO = vec3(0.012, 0.013, 0.015);
	ROUGHNESS = 0.18;
	SPECULAR = 0.6;
	ALPHA = 0.42 * edge * streak * wet;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func find_target(from: Vector2) -> Dictionary:
	var net := traffic.sim.net
	for l: Array in lanes_at(net, from, 90.0):
		if net.length[l[1]] > 25.0 and net.ring[l[1]] < 0 and l[0] > 4.0:
			return {"lane": l[1], "s": minf(float(l[2]) + 20.0, net.length[l[1]] - 6.0)}
	return {}


func cruise(delta: float) -> void:
	_hurry = maxf(_hurry - delta, 0.0)
	if phase == "roam" and phase_t > 150.0:
		set_phase("leave")
	if fmod(phase_t, 0.5) < delta:
		for o: TrafficVeh in traffic.sim.vehicles:             # jemand hinter ihr: Platz machen heißt weiterfahren
			if o != v and o.lead == v and o.pos.distance_to(v.pos) < 22.0 and o.dir.dot(v.dir) > 0.5:
				_hurry = 9.0
	sweeping = _hurry <= 0.0 and v.speed > 0.2 and v.state == "drive" and not traffic.sim.net.is_arc[v.lane]
	v.service_cap = WORK_SPEED if _hurry <= 0.0 else INF
	if not near():
		return
	_turn += delta * (7.5 if sweeping else 0.0)
	for i in brooms.size():
		var side := -1.0 if i == 0 else 1.0
		var b := brooms[i]
		b.rotation.y = _turn * side
		b.position.y = move_toward(b.position.y, 0.0 if sweeping else 0.1, delta * 0.2)
	_spray.emitting = sweeping
	Kit.spin(_beacon, time, true)
	if _sound == null and _on != null:
		_sound = sys.loop("kehren", brooms[0], -40.0, 60.0)
	if _sound != null:
		_sound.volume_db = move_toward(_sound.volume_db, -3.0 if sweeping else -26.0, delta * 30.0)
	_mark(delta)


func _mark(_delta: float) -> void:
	var at := car_xf * Vector3(0, 0, 0.6)
	if sweeping and (_last == Vector3.INF or at.distance_to(_last) >= TRAIL_STEP):
		_last = at
		_born[_i] = time
		_trail.set_instance_transform(_i, Transform3D(Basis(Vector3.UP, car_xf.basis.get_euler().y), Vector3(at.x, ground(at) + 0.02, at.z)))
		_trail.set_instance_custom_data(_i, Color(1, 0, 0, 0))
		_i = (_i + 1) % TRAIL
		_suck(car_xf * Vector3(0, 0, -1.2))
	var k := Engine.get_process_frames() % TRAIL              # je Bild ein Stück nachtrocknen
	_trail.set_instance_custom_data(k, Color(clampf(1.0 - (time - _born[k]) / TRAIL_TIME, 0.0, 1.0), 0, 0, 0))


## Loser Kleinkram unter ihr ist danach weg.
func _suck(at: Vector3) -> void:
	var ch: FindsChunks = service._chunks()
	if ch == null:
		return
	var c := FindsGround.cell_of(at)
	if not ch.cells.has(c):
		return
	for m: Dictionary in ch.cells[c]["movable"]:
		if not m["gone"] and not String(m["key"]).begins_with("sack_") and flat(m["xf"].origin, at) < 1.1:
			ch.hide_item(c, m)
			service.stats["swept"] = int(service.stats.get("swept", 0)) + 1


func over() -> void:
	if _trail_node != null and is_instance_valid(_trail_node):
		_trail_node.queue_free()
		_trail_node = null

class_name RescueJet
extends Node3D
## Strahl aus Strahlrohr oder Feuerlöscher: ein Wurfbogen von der Mündung zum Ziel. Wasser ist ein heller, nach vorn breiter Strahl mit Tropfen am
## Ende, Pulver eine Wolke. Den Dampf am Feuer zeichnet das Feuer selbst (`docs/autobrand.md`).

const B := preload("res://scripts/rescue/rescue_balance.gd")
const N := 18
const CODE := """shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, shadows_disabled;
uniform float power = 1.0;
void fragment(){
	float flow = fract(UV.y * 7.0 - TIME * 9.0 + sin(UV.x * 6.283) * 0.15);
	float streak = 0.55 + 0.45 * smoothstep(0.15, 0.6, flow) * (1.0 - smoothstep(0.75, 1.0, flow));
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	vec3 day = mix(vec3(0.62, 0.72, 0.80), vec3(0.95, 0.98, 1.0), streak);
	ALBEDO = day;
	EMISSION = day * 0.22;
	ROUGHNESS = 0.12;
	SPECULAR = 0.7;
	ALPHA = clamp(power * streak * mix(0.95, 0.45, UV.y) * (0.65 + 0.35 * rim), 0.0, 1.0);
}"""

var kind := "water"
var power := 0.0                           # 0..1, fährt weich hoch und runter
var on := false
var hit := Vector3.ZERO                    # wo der Strahl gerade auftrifft
var _tube: MeshInstance3D
var _drops: GPUParticles3D
var _mat: ShaderMaterial


func _init(what := "water") -> void:
	kind = what
	name = "Strahl"
	top_level = true
	if kind == "water":
		_tube = MeshInstance3D.new()
		_tube.mesh = ArrayMesh.new()
		_tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mat = ShaderMaterial.new()
		_mat.shader = Shader.new()
		_mat.shader.code = CODE
		_tube.material_override = _mat
		add_child(_tube)
	_drops = GPUParticles3D.new()
	_drops.amount = 160 if kind == "water" else 200
	_drops.lifetime = 0.55 if kind == "water" else 1.1
	_drops.local_coords = false
	_drops.emitting = false
	_drops.visibility_aabb = AABB(Vector3(-6, -4, -6), Vector3(12, 8, 12))
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 1, 0) if kind == "water" else Vector3(0, 0, -1)
	m.spread = 65.0 if kind == "water" else 9.0
	m.initial_velocity_min = 1.0 if kind == "water" else 3.2
	m.initial_velocity_max = 3.2 if kind == "water" else 5.0
	m.gravity = Vector3(0, -9.8, 0) if kind == "water" else Vector3(0, -0.4, 0)
	m.damping_min = 0.0 if kind == "water" else 2.0
	m.damping_max = m.damping_min
	m.scale_min = 0.5
	m.scale_max = 1.2
	if kind != "water":
		var c := CurveTexture.new()
		c.curve = Curve.new()
		c.curve.max_value = 6.0
		c.curve.add_point(Vector2(0, 0.6))
		c.curve.add_point(Vector2(1, 6.0))
		m.scale_curve = c
	else:
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = 0.3
	_drops.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09) if kind == "water" else Vector2(0.17, 0.17)
	var s := StandardMaterial3D.new()
	s.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.albedo_color = Color(0.85, 0.92, 0.97, 0.75) if kind == "water" else Color(0.95, 0.95, 0.92, 0.42)
	s.albedo_texture = _dot()
	q.material = s
	_drops.draw_pass_1 = q
	add_child(_drops)


static func _dot() -> GradientTexture2D:
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.width = 32
	g.height = 32
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	return g


## Richtung, in die die Mündung zeigen muss, damit der Bogen `to` trifft (flacher Wurf)
static func aim(from: Vector3, to: Vector3, speed := B.JET_SPEED) -> Vector3:
	var f := Vector3(to.x - from.x, 0, to.z - from.z)
	var x := maxf(f.length(), 0.1)
	var y := to.y - from.y
	var g := 9.8
	var root := pow(speed, 4.0) - g * (g * x * x + 2.0 * y * speed * speed)
	var a := atan2(speed * speed - sqrt(maxf(root, 0.0)), g * x)
	return (f / x * cos(a) + Vector3.UP * sin(a)).normalized()


## `from` Mündung, `dir` wohin sie wirklich zeigt, `to` angepeilter Punkt
func update(from: Vector3, dir: Vector3, to: Vector3, delta: float) -> void:
	power = move_toward(power, 1.0 if on else 0.0, delta * 2.2)
	visible = power > 0.01
	_drops.emitting = on and power > 0.3
	if not visible:
		return
	if kind != "water":
		_drops.global_position = from
		_drops.look_at(from + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		hit = from + dir * minf(from.distance_to(to), 3.0)
		return
	var speed := B.JET_SPEED * lerpf(0.35, 1.0, power)
	var flat := Vector2(dir.x, dir.z).length()
	var far := Vector2(to.x - from.x, to.z - from.z).length()
	var tt := minf(far / maxf(speed * flat, 0.5), 1.6)
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var side := dir.cross(Vector3.UP).normalized()
	for k in N:
		var s := float(k) / (N - 1)
		var t := tt * s
		var p := from + dir * speed * t + Vector3(0, -4.9 * t * t, 0)
		var d := (dir * speed + Vector3(0, -9.8 * t, 0)).normalized()
		var u := side.cross(d).normalized()
		var r := lerpf(0.016, 0.16, pow(s, 1.3)) * lerpf(0.6, 1.0, power)
		for j in 7:
			var w := TAU * j / 6.0
			var o := side * cos(w) + u * sin(w)
			v.append(p + o * r)
			nm.append(o)
			uv.append(Vector2(j / 6.0, s))
		if k > 0:
			var i := k * 7
			for j in 6:
				ix.append_array([i + j - 7, i + j + 1, i + j, i + j - 7, i + j - 6, i + j + 1])
		hit = p
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := _tube.mesh as ArrayMesh
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mat.set_shader_parameter("power", power)
	_drops.global_position = hit

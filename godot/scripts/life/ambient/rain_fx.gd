extends Node3D
## Regen als GPU-Teilchen um die Kamera (Auftrag 55, Strang `life`). Eine einzige Teilchenquelle folgt der Kamera, die Tropfen sind
## gestreckte Striche und fallen in der Welt (nicht mit der Kamera mit). Die Zahl der Teilchen hängt an der Regenstärke
## (`amount_ratio`) und ist nach oben gedeckelt (`LifeBalance.RAIN_MAX_PARTICLES`). Drinnen (Laden) und ohne Regen ist alles aus.
## Tropfen auf der Kamera gibt es nicht (nicht gebaut: kein Platz im Zeitplan, siehe docs/leben.md, Grenzen).

const B := preload("res://scripts/life/ambient/life_balance.gd")

var particles: GPUParticles3D
var process_mat: ParticleProcessMaterial
var shown := 0.0                          # zuletzt gesetzte Regenstärke
var active := false
var _wind_x := 0.0
var _wind_z := 0.0


func setup() -> void:
	name = "Regen"
	particles = GPUParticles3D.new()
	particles.name = "Tropfen"
	particles.amount = B.RAIN_MAX_PARTICLES
	particles.lifetime = B.RAIN_LIFETIME
	particles.preprocess = B.RAIN_LIFETIME
	particles.local_coords = false
	particles.draw_order = GPUParticles3D.DRAW_ORDER_INDEX
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.fixed_fps = 0
	# Sichtbereich in Koordinaten der Quelle (sie schwebt RAIN_HEIGHT über der Kamera, die Tropfen fallen bis unter die Füße)
	particles.visibility_aabb = AABB(Vector3(-B.RAIN_AREA * 0.6, -B.RAIN_HEIGHT - 4.0, -B.RAIN_AREA * 0.6),
			Vector3(B.RAIN_AREA * 1.2, B.RAIN_HEIGHT + 6.0, B.RAIN_AREA * 1.2))
	process_mat = ParticleProcessMaterial.new()
	process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process_mat.emission_box_extents = Vector3(B.RAIN_AREA * 0.5, 0.2, B.RAIN_AREA * 0.5)
	process_mat.direction = Vector3(0, -1, 0)
	process_mat.spread = 1.5
	process_mat.initial_velocity_min = B.RAIN_SPEED * 0.92
	process_mat.initial_velocity_max = B.RAIN_SPEED * 1.08
	process_mat.gravity = Vector3.ZERO
	process_mat.particle_flag_align_y = true
	particles.process_material = process_mat
	var quad := QuadMesh.new()
	quad.size = Vector2(B.RAIN_DROP_WIDTH, B.RAIN_DROP_LENGTH)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.78, 0.84, 0.95, B.RAIN_ALPHA)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	quad.material = mat
	particles.draw_pass_1 = quad
	particles.emitting = false
	particles.top_level = true
	add_child(particles)


## Jedes Bild: `rain` 0 bis 1, `wind` 0 bis 1, `cam` Kameraposition, `indoor` true im Laden.
func update(rain: float, wind: float, cam: Vector3, indoor: bool) -> void:
	if particles == null:
		return
	var on := rain >= B.RAIN_MIN_SHOWN and not indoor
	if on != active:
		active = on
		particles.emitting = on
		particles.visible = on
	if not on:
		return
	particles.global_position = cam + Vector3(0, B.RAIN_HEIGHT, 0)
	# Stärke: Zahl der Tropfen, dazu etwas Wind in die Fallrichtung (nur neu setzen, wenn er sich merklich ändert)
	particles.amount_ratio = clampf(rain, 0.05, 1.0)
	var wx := wind * 0.22
	if absf(wx - _wind_x) > 0.01:
		_wind_x = wx
		_wind_z = wx * 0.4
		process_mat.direction = Vector3(_wind_x, -1.0, _wind_z).normalized()
	shown = rain


func visible_particles() -> int:
	if particles == null or not active:
		return 0
	return int(round(float(particles.amount) * particles.amount_ratio))

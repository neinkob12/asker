extends Node3D
## Papier im Wind (Auftrag 55, Strang `life`): Bei Böen ab `LITTER_WIND_MIN` wehen ein paar Zettel und Tüten tief über Gehweg und
## Straße um den Spieler. Eine einzige CPU-Teilchenquelle (höchstens `LITTER_MAX` Stück), keine Szenenknoten je Stück, nichts im
## Laden und nicht bei starkem Regen (nasses Papier fliegt nicht). Die Windrichtung dreht langsam mit dem Tag.

const B := preload("res://scripts/life/ambient/life_balance.gd")

var system: Node
var game: Node
var particles: CPUParticles3D
var active := false
var strength := 0.0                       # zuletzt gesetzte Böenstärke
var _dir := Vector3(1, 0, 0)


func setup(sys: Node) -> void:
	system = sys
	game = sys.game
	name = "Papier"
	particles = CPUParticles3D.new()
	particles.name = "Zettel"
	particles.amount = B.LITTER_MAX
	particles.lifetime = B.LITTER_LIFETIME
	particles.preprocess = B.LITTER_LIFETIME
	particles.local_coords = false
	particles.emitting = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(B.LITTER_RANGE, 0.5, B.LITTER_RANGE)
	particles.direction = Vector3(1, 0.1, 0)
	particles.spread = 25.0
	particles.initial_velocity_min = 0.6
	particles.initial_velocity_max = 1.6
	particles.gravity = Vector3(1.5, -0.25, 0.4)
	particles.damping_min = 0.1
	particles.damping_max = 0.4
	particles.angle_min = 0.0
	particles.angle_max = 360.0
	particles.angular_velocity_min = -260.0
	particles.angular_velocity_max = 260.0
	particles.particle_flag_rotate_y = true
	particles.scale_amount_min = 0.7
	particles.scale_amount_max = 1.3
	var fade := Curve.new()                           # wachsen schnell auf, schrumpfen am Ende (damit nichts im Boden verschwindet)
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.12, 1.0))
	fade.add_point(Vector2(0.72, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.22)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.8, 0.74)
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	quad.material = mat
	particles.mesh = quad
	particles.top_level = true
	add_child(particles)


func _process(_delta: float) -> void:
	if game == null or not game.game_ready or particles == null:
		return
	var wind: float = system.wind_amount() if system.has_method("wind_amount") else 0.0
	var rain: float = system.rain_amount() if system.has_method("rain_amount") else 0.0
	# Auftrag 69: Läuft das System `loses`, fliegen echte Bögen (Gruppe `loose_papers`), diese Teilchen bleiben aus
	var on: bool = get_tree().get_first_node_in_group("loose_papers") == null and wind >= B.LITTER_WIND_MIN and rain < B.LITTER_RAIN_MAX and not bool(system.get("indoor"))
	if on != active:
		active = on
		particles.emitting = on
		particles.visible = on
	if not on:
		return
	strength = wind
	# Richtung dreht langsam (ein Umlauf je Spieltag), der Wind trägt die Zettel
	var a := GameState.hour / 24.0 * TAU * 0.5 + float(GameState.day) * 1.3
	_dir = Vector3(cos(a), 0.0, sin(a))
	var pp: Vector3 = game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO
	particles.global_position = Vector3(pp.x, pp.y + 0.9, pp.z)
	particles.gravity = Vector3(_dir.x, 0.0, _dir.z) * B.LITTER_SPEED * wind + Vector3(0.0, -0.25, 0.0)
	particles.direction = Vector3(_dir.x, 0.12, _dir.z)


func visible_pieces() -> int:
	return particles.amount if particles != null and active else 0


func _exit_tree() -> void:
	if particles != null and is_instance_valid(particles):
		particles.emitting = false

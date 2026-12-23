class_name SmokeFx
extends Node3D
## Bild und Ton zum Rauchen (Auftrag 66, `HandSmoke`): Flamme mit Schein, Funken, Asche, die weggeschnippte Kippe und die drei Klänge.

const CUT := 9.0                         # m/s²
const STUB_GLOW := 5.0                   # s: so lange glimmt sie am Boden nach
const STUB_LIFE := 25.0
const STUBS_MAX := 6

static var _stubs: Array = []

var breath := 0.0
var _flame: MeshInstance3D
var _flame_mat: StandardMaterial3D
var _light: OmniLight3D
var _bits: Array = []                    # Funken und Asche: {n, v, left}
var _voice: AudioStreamPlayer
var _time := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 6607
	_flame = MeshInstance3D.new()
	_flame.mesh = _drop_mesh()
	_flame_mat = StandardMaterial3D.new()
	_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_mat.vertex_color_use_as_albedo = true
	_flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flame.material_override = _flame_mat
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.top_level = true
	_flame.visible = false
	add_child(_flame)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.28)
	_light.omni_range = 1.1
	_light.omni_attenuation = 1.4
	_light.top_level = true
	_light.light_cull_mask = ~GunFx.PUFF_LAYER      # Rauch bleibt grau
	_light.visible = false
	add_child(_light)
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Effects"
	add_child(_voice)


## Flamme: ein Tropfen, unten bläulich, in der Mitte hell, oben orange (25 mm hoch).
static func _drop_mesh() -> ArrayMesh:
	var rings := [[0.0, 0.0012, Color(0.1, 0.2, 0.9, 0.35)], [0.004, 0.0034, Color(0.5, 0.4, 0.6, 0.55)], [0.010, 0.0042, Color(1.0, 0.86, 0.5, 0.95)], [0.017, 0.0027, Color(1.0, 0.62, 0.15, 0.85)], [0.026, 0.0002, Color(1.0, 0.35, 0.05, 0.2)]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings.size() - 1:
		for k in 8:
			var q: Array = []
			for c in [[r, k], [r + 1, k], [r + 1, k + 1], [r, k + 1]]:
				var ring: Array = rings[c[0]]
				var a := TAU * float(c[1]) / 8.0
				q.append([Vector3(cos(a) * float(ring[1]), ring[0], sin(a) * float(ring[1])), ring[2]])
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_color(q[i][1])
				st.add_vertex(q[i][0])
	return st.commit()


## `size` 0 = aus. `ember` 0..1: Auch die Glut wirft beim Zug einen schwachen Schein.
func set_flame(at: Vector3, size: float, ember: float) -> void:
	var on := size > 0.01
	_flame.visible = on
	_light.visible = on or ember > 0.4
	if on:
		var flick := 1.0 + 0.12 * sin(_time * 31.0) + 0.07 * sin(_time * 53.0)
		_flame.global_transform = Transform3D(Basis(Vector3.BACK, 0.09 * sin(_time * 17.0)).scaled(Vector3(1, flick, 1) * size), at)
		_light.global_position = at + Vector3(0, 0.05, 0)
		_light.light_energy = 0.16 * size * flick
	elif ember > 0.4 and get_parent() is Hands:
		_light.global_position = (get_parent() as Hands).smoke.ember() + (get_parent() as Hands).global_basis.orthonormalized() * Vector3(-0.07, -0.02, 0.06)      # neben der Glut: Der Rauchfaden darüber bleibt grau
		_light.light_energy = 0.07 * ember


func _bit(at: Vector3, v: Vector3, size: float, col: Color, left: float, bright: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if bright:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)
	mi.global_position = at
	_bits.append({"n": mi, "v": v, "left": left})


func spark(at: Vector3) -> void:
	for i in 7:
		_bit(at, Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(0.2, 0.9), _rng.randf_range(-0.35, 0.35)), 0.0014, Color(1.0, 0.85, 0.5), _rng.randf_range(0.05, 0.13), true)


func ash(at: Vector3, n: int) -> void:
	for i in n:
		_bit(at, Vector3(_rng.randf_range(-0.08, 0.08), _rng.randf_range(-0.1, 0.05), _rng.randf_range(-0.08, 0.08)), _rng.randf_range(0.0016, 0.0034), Color(0.5, 0.49, 0.47), 0.7, false)


func sound(path: String, db: float) -> void:
	if not is_inside_tree() or not ResourceLoader.exists(path):
		return
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and not bool(sfx.get("enabled")):
		return
	_voice.stream = load(path)
	_voice.volume_db = db
	_voice.play()


func hush() -> void:
	_voice.stop()


func _process(delta: float) -> void:
	_time += delta
	for i in range(_bits.size() - 1, -1, -1):
		var b: Dictionary = _bits[i]
		b["left"] = float(b["left"]) - delta
		var n: Node3D = b["n"]
		if float(b["left"]) <= 0.0:
			n.queue_free()
			_bits.remove_at(i)
			continue
		b["v"] = (b["v"] as Vector3) + Vector3.DOWN * CUT * 0.5 * delta
		n.global_position += (b["v"] as Vector3) * delta


## Die weggeworfene Kippe fliegt, landet und glimmt kurz nach.
func stub(xf: Transform3D, v: Vector3, length: float) -> void:
	var root := get_tree().current_scene if get_tree().current_scene != null else get_tree().root as Node
	var s := Stub.new()
	s.speed = v
	s.share = length
	root.add_child(s)
	s.global_transform = xf.orthonormalized()
	_stubs = _stubs.filter(func(o: Variant) -> bool: return is_instance_valid(o))
	_stubs.append(s)
	if _stubs.size() > STUBS_MAX:
		(_stubs.pop_front() as Node).queue_free()


class Stub:
	extends Node3D
	var speed := Vector3.ZERO
	var share := 0.5
	var age := 0.0
	var landed := false
	var _mat: StandardMaterial3D

	func _ready() -> void:
		_part(0.0058, 0.095 * share, Vector3.ZERO, Color(0.86, 0.83, 0.76))
		_mat = _part(0.0062, 0.006, Vector3(0, 0, -0.0475 * share), Color(0.25, 0.1, 0.05))
		_mat.emission_enabled = true
		_mat.emission = Color(1.0, 0.36, 0.08)

	func _part(r: float, l: float, at: Vector3, col: Color) -> StandardMaterial3D:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r
		cm.bottom_radius = r
		cm.height = l
		cm.radial_segments = 6
		cm.rings = 1
		mi.mesh = cm
		mi.rotation.x = PI * 0.5
		mi.position = at
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		return m

	func _physics_process(delta: float) -> void:
		age += delta
		_mat.emission_energy_multiplier = 2.4 * clampf(1.0 - age / STUB_GLOW, 0.0, 1.0)
		if age > STUB_LIFE:
			queue_free()
			return
		if landed:
			return
		speed.y -= CUT * delta
		var to := global_position + speed * delta
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, to, 1))
		if hit.is_empty():
			global_position = to
			rotate_x(-14.0 * delta)
			if age > 4.0:
				queue_free()
			return
		var n: Vector3 = hit["normal"]
		global_position = (hit["position"] as Vector3) + n * 0.007
		if speed.length() > 1.2:
			speed = speed.bounce(n) * 0.28
			return
		landed = n.y > 0.5
		speed = Vector3.ZERO if landed else n * 0.2
		if landed:
			rotation = Vector3(0, rotation.y, 0)

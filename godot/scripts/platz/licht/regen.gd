extends Node3D
## Regen am Vorzeige-Platz (Auftrag 68): tauscht am Netz von `life` nur den Shader (feine Tropfen statt Striche) und lässt Tropfen auf dem
## Boden zerspringen. Die Flecken liegen in einem Raster um die Kamera; ein Strahl je Fleck findet den Boden, höchstens `RAYS` je Bild.

const GRID := 22                         # Flecken je Seite
const HALF := 11
const CELL := 0.8                        # Abstand (m)
const RAYS := 24
const DROPS := 9000                      # Tropfen im Netz (das alte hat 2200 Striche)

var life: Node
var licht := 1.0
var _mat: ShaderMaterial
var _mm: MultiMesh
var _node: MultiMeshInstance3D
var _cells: Array[Vector2i] = []
var _next := 0
var _old_shader: Shader
var _old_mesh: Mesh
var _new_mesh: Mesh
var _new_shader: Shader = preload("res://shaders/platz/regen.gdshader")
var _shown_light := -1.0


func setup(l: Node) -> void:
	life = l
	name = "Regen"
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/platz/spritzer.gdshader")
	var q := QuadMesh.new()
	q.material = _mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = q
	_mm.instance_count = GRID * GRID
	_cells.resize(GRID * GRID)
	_cells.fill(Vector2i(1 << 20, 0))
	for i in _mm.instance_count:
		_mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	_node = MultiMeshInstance3D.new()
	_node.multimesh = _mm
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_node.custom_aabb = AABB(Vector3(-4000, -400, -4000), Vector3(8000, 800, 8000))
	_node.top_level = true
	_node.visible = false
	add_child(_node)


func _rain() -> Node3D:
	return life.rain_fx if life != null and is_instance_valid(life) else null


func apply(on: bool) -> void:
	var fx := _rain()
	if fx == null:
		return
	if on and fx.mat.shader != _new_shader:
		_old_shader = fx.mat.shader
		_old_mesh = fx.drops.mesh
		if _new_mesh == null:
			_new_mesh = fx._build_mesh(DROPS)
		fx.drops.mesh = _new_mesh
		fx.mat.shader = _new_shader
	elif not on and _old_shader != null:
		fx.mat.shader = _old_shader
		fx.drops.mesh = _old_mesh
	if not on:
		_node.visible = false


func tick(_delta: float) -> void:
	var fx := _rain()
	if fx == null:
		return
	var on: bool = fx.active and float(fx.shown) > 0.08
	if _node.visible != on:
		_node.visible = on
	if not on:
		return
	if absf(licht - _shown_light) > 0.004:
		_shown_light = licht
		fx.mat.set_shader_parameter("licht", licht)
		_mat.set_shader_parameter("licht", licht)
	_mat.set_shader_parameter("regen", fx.shown)
	_mat.set_shader_parameter("lampen", fx._lamp_last)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c := cam.global_position
	var base := Vector2i(floori(c.x / CELL), floori(c.z / CELL))
	var space := get_world_3d().direct_space_state
	var rays := 0
	for k in GRID * GRID:
		if rays >= RAYS:
			break
		_next = (_next + 1) % (GRID * GRID)
		var slot := Vector2i(_next % GRID, floori(float(_next) / GRID))
		# Feld, das auf diesem Platz des umlaufenden Rasters gerade dran ist
		var cell := Vector2i(base.x + posmod(slot.x - base.x + HALF, GRID) - HALF, base.y + posmod(slot.y - base.y + HALF, GRID) - HALF)
		if _cells[_next] == cell:
			continue
		_cells[_next] = cell
		rays += 1
		var p := Vector3((cell.x + 0.5) * CELL, c.y + 12.0, (cell.y + 0.5) * CELL)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 20.0, 1))
		var open := not hit.is_empty() and (hit["position"] as Vector3).y < c.y + 0.5 and (hit["normal"] as Vector3).y > 0.8
		if open:
			_mm.set_instance_transform(_next, Transform3D(Basis.IDENTITY, (hit["position"] as Vector3) + Vector3(0.0, 0.012, 0.0)))
		_mm.set_instance_custom_data(_next, Color(fposmod(sin(_next * 12.9898) * 43758.5453, 1.0), fposmod(sin(_next * 78.233) * 9631.77, 1.0), 0.0, 1.0 if open else 0.0))

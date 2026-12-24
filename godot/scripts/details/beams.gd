extends Node3D
## Lichtkegel vor den Scheinwerfern fahrender Autos (Auftrag 67, docs/details.md, „Luft“). Nachts immer ein Hauch, in Regen, Nebel und Dunst
## deutlich. Ein MultiMesh für alle, höchstens `MAX` Autos in der Nähe; je Bild wandern nur die Lagen mit.

const MAX := {1: 16, 2: 9, 3: 0}
const RANGE := 60.0
const LENGTH := 7.5
const WIDE := 1.25                       # m Halbmesser am Ende
const TILT := 0.045                      # nach unten (rad)

var stats := {"beams": 0}
var _sys: DetailsSystem
var _mm: MultiMesh
var _mat: ShaderMaterial
var _inst: MultiMeshInstance3D
var _cars: Array = []                    # [Auto, Lampen im Auto (Vector3 …), nach vorn −1 oder 1]
var _lamps := {}                         # Modell → Lampen
var _scan := 0.0


func setup(sys: DetailsSystem) -> void:
	_sys = sys
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = cone()
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/scheinwerfer.gdshader")
	_inst = MultiMeshInstance3D.new()
	_inst.multimesh = _mm
	_inst.material_override = _mat
	_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_inst.custom_aabb = AABB(Vector3(-3000, -60, -3000), Vector3(6000, 200, 6000))
	_inst.visible = false
	add_child(_inst)
	Events.on("weather_changed", _on_weather)


func _exit_tree() -> void:
	Events.off("weather_changed", _on_weather)


func _on_weather(d: Dictionary) -> void:
	_mat.set_shader_parameter("dunst", clampf(maxf(float(d.get("fog", 0.0)) * 1.3, float(d.get("rain", 0.0)) * 0.8), 0.0, 1.0))


## Offener Kegel von der Lampe nach −z, UV.y läuft von der Lampe (0) zum Ende (1).
static func cone() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 16
	for i in n + 1:
		var a := TAU * i / n
		var out := Vector3(cos(a), sin(a) * 0.6, 0)
		var nrm := Vector3(cos(a), sin(a), -WIDE / LENGTH).normalized()
		for e in 2:
			st.set_normal(nrm)
			st.set_uv(Vector2(float(i) / n, e))
			st.add_vertex(out * (0.07 if e == 0 else WIDE) + Vector3(0, 0, -LENGTH * e))
	for i in n:
		var o := i * 2
		for k: int in [o, o + 1, o + 3, o, o + 3, o + 2]:
			st.add_index(k)
	return st.commit()


func tick(delta: float) -> void:
	var dn: DayNight = _sys.game.get("day_night")
	var night := dn.night if dn != null else 0.0
	if night < 0.05 or int(MAX[DetailsSystem.level()]) == 0:
		if _inst.visible:
			_inst.visible = false
			stats["beams"] = 0
		return
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.3
		_look()
	var i := 0
	for c: Array in _cars:
		if not is_instance_valid(c[0]):
			continue
		var car: Node3D = c[0]
		for l: Vector3 in c[1]:
			var xf := car.global_transform.orthonormalized() * Transform3D(Basis(Vector3.UP, 0.0 if c[2] < 0.0 else PI) * Basis(Vector3.RIGHT, -TILT), l)
			_mm.set_instance_transform(i, xf)
			i += 1
	for k in range(i, _mm.instance_count):
		_mm.set_instance_custom_data(k, Color(0, 0, 0, 0))


func _look() -> void:
	_cars.clear()
	var me := _sys.player_pos()
	var dn: DayNight = _sys.game.get("day_night")
	for car: Node3D in _sys.cars():
		if car.global_position.distance_to(me) > RANGE:
			continue
		var v: Variant = car.get("veh")
		var model := ""
		if v != null:
			model = v.model if v.state != "wreck" else ""
		elif bool(car.get("driven")) and not (car.get("headlights") as Array).is_empty() and (car.get("headlights")[0] as SpotLight3D).light_energy > 0.05:
			model = String(car.get("model_name"))
		if model in CarModels.NAMES:
			_cars.append([car, _lamps_of(model), -1.0 if v == null or car.global_basis.z.dot(Vector3(v.dir.x, 0, v.dir.y)) < 0.0 else 1.0])
	_cars.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Node3D).global_position.distance_squared_to(me) < (b[0] as Node3D).global_position.distance_squared_to(me))
	_cars.resize(mini(_cars.size(), MAX[DetailsSystem.level()]))
	if _mm.instance_count != _cars.size() * 2:
		_mm.instance_count = _cars.size() * 2
	for i in _mm.instance_count:
		_mm.set_instance_custom_data(i, Color(dn.night, 0, 0, 0))
	stats["beams"] = _mm.instance_count
	_inst.visible = not _cars.is_empty()


## Mitte der linken und rechten Lampe, gemessen am Leuchtglas des Modells.
func _lamps_of(model: String) -> Array:
	if _lamps.has(model):
		return _lamps[model]
	var sum := [Vector3.ZERO, Vector3.ZERO]
	var n := [0, 0]
	var body: ArrayMesh = CarModels.parts(model)["body"]
	for s in body.get_surface_count():
		if body.surface_get_name(s) != "light_front":
			continue
		for p: Vector3 in body.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			if p.y > 0.4 and p.y < 1.3 and p.z < 0.0 and absf(p.x) > 0.3:
				var k := 0 if p.x < 0.0 else 1
				sum[k] += p
				n[k] += 1
	var out: Array = []
	for k in 2:
		out.append(sum[k] / n[k] if n[k] > 0 else Vector3(-0.65 + 1.3 * k, 0.65, body.get_aabb().position.z + 0.1))
	_lamps[model] = out
	return out


func clear() -> void:
	_cars.clear()
	_scan = 0.0

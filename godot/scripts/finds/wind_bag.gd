class_name WindBag
extends MeshInstance3D
## Die gestreifte Büdchentüte im Wind (Auftrag 66): zwei dünne Folien, die der Shader `wind_bag.gdshader` aufbläst und flattern lässt.
## Bewegt wird sie von `FindsBodies._fly`; hier stehen Netz, Haltung und die Regel, wann überhaupt eine unterwegs ist (`Turn`).

const NX := 8
const NY := 12

static var _mesh: ArrayMesh

var luft := 0.0
var clock := 0.0
var _mat: ShaderMaterial


func _init() -> void:
	mesh = sheet()
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/wind_bag.gdshader")
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	custom_aabb = AABB(Vector3(-0.3, -0.35, -0.3), Vector3(0.6, 0.8, 0.6))
	visibility_range_end = 60.0
	visible = false


static func sheet() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 2:
		for j in NY + 1:
			for i in NX + 1:
				var uv := Vector2(float(i) / NX, float(j) / NY)
				st.set_uv(uv)
				st.set_color(Color(side, 0, 0))
				st.set_normal(Vector3(0, 0, side * 2 - 1))
				st.add_vertex(Vector3((uv.x - 0.5) * 0.3, (uv.y - 0.42) * 0.52, 0.0))
		var at := side * (NX + 1) * (NY + 1)
		for j in NY:
			for i in NX:
				var a := at + j * (NX + 1) + i
				var b := a + NX + 1
				for k: int in ([a, b, a + 1, a + 1, b, b + 1] if side == 1 else [a, a + 1, b, a + 1, b + 1, b]):
					st.add_index(k)
	_mesh = st.commit()
	return _mesh


## Ein Bild: `air` = Wind an der Tüte (m/s), `height` über dem Boden, `vel` ihre Geschwindigkeit.
func flutter(delta: float, air: float, height: float, vel: Vector3) -> void:
	var fly := smoothstep(0.03, 0.35, height)
	luft = lerpf(luft, clampf(air * 0.45, 0.04, 1.0) * lerpf(0.35, 1.0, fly), 1.0 - exp(-3.5 * delta))
	clock += delta * (0.35 + air * 0.55)
	_mat.set_shader_parameter("luft", luft)
	_mat.set_shader_parameter("flattern", clampf(air * 0.4, 0.05, 1.0))
	_mat.set_shader_parameter("takt", clock)
	# Haltung: am Boden liegt sie flach, in der Luft trudelt sie mit der Öffnung gegen den Wind
	var yaw := atan2(vel.x, vel.z) if Vector2(vel.x, vel.z).length() > 0.15 else rotation.y
	var tumble := Vector3(-PI * 0.5 + sin(clock * 0.9) * 0.05, yaw, 0.0).lerp(
			Vector3(-0.9 + sin(clock * 1.3) * 0.8, yaw + sin(clock * 0.8) * 0.7, sin(clock * 1.05 + 1.0) * 0.75), fly)
	quaternion = quaternion.slerp(Quaternion.from_euler(tumble), 1.0 - exp(-4.0 * delta))


## Wann eine Tüte unterwegs ist: nur bei spürbarem Wind und Trockenheit, eine zur Zeit, mit langer Pause dazwischen.
class Turn:
	extends RefCounted
	const WIND_MIN := 0.28                  # „klar" hat 0,12, „bewölkt" 0,3, Schauer 0,45, Sturm 0,85
	const WET_MAX := 0.4                    # nass klebt sie am Boden
	const PAUSE := Vector2(150.0, 420.0)    # s ohne Tüte, bei Sturm ein Drittel davon
	const STAY := Vector2(25.0, 45.0)       # s unterwegs, dann verschwindet sie, sobald niemand hinsieht
	var active := false
	var left := 60.0

	func step(delta: float, wind: float, wet: float, rng: RandomNumberGenerator) -> void:
		if not active and (wind < WIND_MIN or wet > WET_MAX):
			return                                # Windstille zählt nicht zur Pause
		left -= delta * (1.0 if active else lerpf(1.0, 3.0, clampf((wind - WIND_MIN) / 0.55, 0.0, 1.0)))
		if left <= 0.0 and not active:
			active = true
			left = rng.randf_range(STAY.x, STAY.y)

	func finish(rng: RandomNumberGenerator) -> void:
		active = false
		left = rng.randf_range(PAUSE.x, PAUSE.y)

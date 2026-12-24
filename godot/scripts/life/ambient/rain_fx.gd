extends Node3D
## Regen um die Kamera (Auftrag 55, Strang `life`; seit Auftrag 56 ohne Teilchensystem). Ein einziges festes Netz aus
## `RAIN_MAX_PARTICLES` Strichen, das ganz im Vertex-Shader fällt (`shaders/rain.gdshader`): ein Zeichenaufruf, keine Simulation, keine
## Rechnung je Tropfen in GDScript, keine Schatten. Hier werden nur Stärke, Wind, Helligkeit und die nächsten Laternen gesetzt, und zwar
## nur, wenn sie sich merklich ändern. Im Laden und ohne Regen ist das Netz unsichtbar (dann kostet es nichts).
## Tropfen auf der Kamera gibt es nicht (siehe docs/leben.md, Grenzen).

const B := preload("res://scripts/life/ambient/life_balance.gd")
const LAMPS := 6                          # so viele Laternen hellen den Regen auf (Feld `lamps` im Shader)

var drops: MeshInstance3D
var mat: ShaderMaterial
var shown := 0.0                          # zuletzt gesetzte Regenstärke
var active := false
var roofs: Array = []                     # Dächer draußen: [{xf, half, back, front, top, dist}], siehe `rain_roofs`
var sheltered := false                    # von außen (Ereignis `rain_shelter`): Kamera steht unter einem Dach (Bahn, Bus)
var param_sets := 0                       # Zahl der gesetzten Shader-Werte (Prüfung: im Dauerregen fast keine)
var _slant := Vector2(99.0, 0.0)
var _bright := -1.0
var _lamp_t := 0.0
var _lamp_last := PackedVector4Array()
var _rooms_last := PackedVector4Array()


func setup() -> void:
	name = "Regen"
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/rain.gdshader")
	mat.set_shader_parameter("area", B.RAIN_AREA)
	mat.set_shader_parameter("height", B.RAIN_HEIGHT)
	mat.set_shader_parameter("below", B.RAIN_BELOW)
	mat.set_shader_parameter("speed", B.RAIN_SPEED)
	mat.set_shader_parameter("drop_len", B.RAIN_DROP_LENGTH)
	mat.set_shader_parameter("drop_width", B.RAIN_DROP_WIDTH)
	mat.set_shader_parameter("opacity", B.RAIN_ALPHA)
	mat.set_shader_parameter("lamp_range", B.RAIN_LAMP_RANGE)
	_lamp_last.resize(LAMPS)
	mat.set_shader_parameter("lamps", _lamp_last)
	drops = MeshInstance3D.new()
	drops.name = "Tropfen"
	drops.mesh = _build_mesh(B.RAIN_MAX_PARTICLES)
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	drops.custom_aabb = AABB(Vector3(-4000, -400, -4000), Vector3(8000, 800, 8000))     # der Shader legt ihn um die Kamera: nie aussortieren
	drops.top_level = true
	drops.visible = false                 # versteckt: `StreamWarmup` zeichnet ihn beim Laden einmal vor, der erste Regen ruckelt nicht
	add_child(drops)


func _build_mesh(n: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = B.WEATHER_SEED
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	pos.resize(n * 4)
	uv.resize(n * 4)
	uv2.resize(n * 4)
	idx.resize(n * 6)
	var corners := [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]
	var tri := [0, 1, 2, 0, 2, 3]
	for i in n:
		var r := Vector3(rng.randf(), rng.randf(), rng.randf())
		var extra := Vector2(rng.randf(), (float(i) + 0.5) / float(n))     # Reihenfolge: bei Stärke 0,5 fällt die erste Hälfte
		for k in 4:
			pos[i * 4 + k] = r
			uv[i * 4 + k] = corners[k]
			uv2[i * 4 + k] = extra
		for k in 6:
			idx[i * 6 + k] = i * 4 + tri[k]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, mat)
	return m


func _param(key: String, value: Variant) -> void:
	mat.set_shader_parameter(key, value)
	param_sets += 1


## Jedes Bild: `rain` 0 bis 1, `wind` 0 bis 1, `cam` Kameraposition, `indoor` true im Laden; `night` 0 Tag bis 1 Nacht und `lights`
## (Laternen als OmniLight3D) färben den Regen: nachts dunkel, unter Laternen warm und hell.
func update(rain: float, wind: float, cam: Vector3, indoor: bool, night := 0.0, lights: Array = [], delta := 0.0) -> void:
	if drops == null:
		return
	var on := rain >= B.RAIN_MIN_SHOWN and not indoor and not sheltered
	if on != active:
		active = on
		drops.visible = on
		_lamp_t = 0.0
	if not on:
		return
	var amount := clampf(rain, 0.05, 1.0)
	if absf(amount - shown) > 0.004:
		shown = amount
		_param("amount", amount)
	var sl := Vector2(wind * 0.22, wind * 0.088)
	if absf(sl.x - _slant.x) > 0.004:
		_slant = sl
		_param("slant", sl)
	var br := lerpf(1.0, B.RAIN_NIGHT_BRIGHTNESS, night)
	if absf(br - _bright) > 0.01:
		_bright = br
		_param("brightness", br)
	_lamp_t -= delta
	if _lamp_t <= 0.0:
		_lamp_t = B.RAIN_LAMP_TICK
		_update_lamps(cam, night, lights)
		_update_rooms(cam)


## Die nächsten Läden, deren Raum im Haus steht, und Dächer aus dem Ereignis `rain_roofs` (Markisen, Auftrag 69): Dort fällt kein Regen, davor schon.
func _update_rooms(cam: Vector3) -> void:
	var near: Array = []
	if RoomPlan.on():
		for id: String in RoomPlan.all():
			var plan := RoomPlan.of(id)
			var o := RoomPlan.xf(plan).origin
			if o.distance_to(cam) < B.RAIN_AREA + 10.0:
				near.append([o.distance_to(cam), Vector4(o.x, o.y, o.z, float(plan["yaw"])),
						Vector4(float(plan["w"]) * 0.5 + 0.1, -float(plan["d"]) * 0.5 - 0.3, float(plan["d"]) * 0.5 + RoomPlan.wall + 0.24, float(plan["h"]))])
	for r: Dictionary in roofs:
		var o: Vector3 = (r["xf"] as Transform3D).origin
		near.append([float(r["dist"]), Vector4(o.x, o.y, o.z, (r["xf"] as Transform3D).basis.get_euler().y),
				Vector4(float(r["half"]), float(r["back"]), float(r["front"]), float(r["top"]) - 0.4)])
	near.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	a.resize(6)
	b.resize(6)
	for i in mini(near.size(), 6):
		a[i] = near[i][1]
		b[i] = near[i][2]
	if a != _rooms_last or not roofs.is_empty():
		_rooms_last = a
		_param("room_a", a)
		_param("room_b", b)


## Die nächsten Laternen, die wirklich brennen (alle `RAIN_LAMP_TICK` Sekunden).
func _update_lamps(cam: Vector3, night: float, lights: Array) -> void:
	var out := PackedVector4Array()
	out.resize(LAMPS)
	if night > 0.02:
		var near: Array = []
		var reach := B.RAIN_AREA * 0.5 + B.RAIN_LAMP_RANGE
		for l in lights:
			var o := l as OmniLight3D
			if o == null or not o.visible or o.light_energy < 0.05:
				continue
			var d := o.global_position.distance_to(cam)
			if d < reach:
				near.append([d, o])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for i in mini(near.size(), LAMPS):
			var o: OmniLight3D = near[i][1]
			var p := o.global_position
			out[i] = Vector4(p.x, p.y, p.z, clampf(o.light_energy / 3.0, 0.0, 1.0) * B.RAIN_LAMP_GLOW)
	if out != _lamp_last:
		_lamp_last = out
		_param("lamps", out)


## Zahl der fallenden Striche (0, wenn es nicht regnet oder man drinnen ist).
func visible_particles() -> int:
	if drops == null or not active:
		return 0
	return int(round(float(B.RAIN_MAX_PARTICLES) * shown))

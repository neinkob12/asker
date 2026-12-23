class_name HailBrand
extends RefCounted
## Die Fahrdienste „Rüber“ und „Flitz“ (Auftrag 66, erfunden, Beschreibung `godot/docs/fahrdienste.md`): gewöhnliche Autos in eigenem Lack
## mit Folie auf Türen und Haube und einem Leuchtschild in der Frontscheibe. Hier stehen Daten und Aussehen; wann ein Wagen am Rand
## hält und wer ein- und aussteigt, rechnet `ride_hail.gd`. Ein neuer Fahrdienst ist ein Eintrag in `BRANDS` und ein Bild aus
## `tools/build_hail.py`. Ohne Autoloads: Verkehr und Spielerauto benutzen es, auch in Prüfskripten.

const BRANDS := {
	"rueber": {"name": "Rüber", "paint": Color(0.022, 0.023, 0.026), "folie": "res://assets/vehicles/folie_rueber.png", "share": 7, "glow": 1.0},
	"flitz": {"name": "Flitz", "paint": Color(0.36, 0.72, 0.24), "folie": "res://assets/vehicles/folie_flitz.png", "share": 6, "glow": 0.8},
}                                          # share: so viele von 100 passenden Autos im Verkehr
const MODELS := ["klein", "kombi", "limousine", "kompakt", "minivan"]      # mit vier Türen und Platz auf der Rückbank
const FIELD := {                           # Schriftzug auf den Türen: Mitte z, Mitte y, halbe Länge (die Höhe folgt: 4:1)
	"klein": [0.02, 0.64, 0.82], "kombi": [0.05, 0.66, 0.92], "limousine": [0.05, 0.66, 0.92], "kompakt": [0.03, 0.65, 0.84],
	"minivan": [0.0, 0.74, 1.0],
}
const SIGN_HALF := Vector2(0.17, 0.057)    # halbes Leuchtschild (m)
const SIGN_X := 0.42                       # auf der Beifahrerseite
const SIGN_UP := 0.13                      # so weit über der Unterkante der Frontscheibe
const HOOD_HALF := 0.2

static var _paints: Dictionary = {}
static var _sign_mats: Dictionary = {}
static var _signs: Dictionary = {}
static var _hoods: Dictionary = {}


## Gehört dieses Auto zu einem Fahrdienst? Fest aus seinem Samen (kein Wurf aus dem Strom der Rechnung), "" = nein.
static func pick(seed_value: int, model: String) -> String:
	if not MODELS.has(model):
		return ""
	var r := (hash([seed_value, "fahrdienst"]) & 0x7fffffff) % 100
	for key: String in BRANDS:
		r -= int(BRANDS[key]["share"])
		if r < 0:
			return key
	return ""


static func paint_of(brand: String) -> Color:
	return BRANDS[brand]["paint"]


## Lack mit Folie (ein Material je Fahrdienst und Modell, geteilt).
static func material(brand: String, model: String) -> ShaderMaterial:
	var key := brand + ":" + model
	if not _paints.has(key):
		var m := Mats.paint(paint_of(brand))
		dress(m, brand, model)
		_paints[key] = m
	return _paints[key]


## Klebt die Folie auf einen vorhandenen Lack (eigenes Material des Spielerautos).
static func dress(m: ShaderMaterial, brand: String, model: String) -> void:
	var f: Array = FIELD.get(model, FIELD["limousine"])
	var hood := _hood(model)
	m.set_shader_parameter("folie", load(String(BRANDS[brand]["folie"])))
	m.set_shader_parameter("folie_feld", Vector4(f[0], f[1], f[2], float(f[2]) * 0.25))
	m.set_shader_parameter("folie_haube", Vector3(hood.x, HOOD_HALF, 0.55))


## Das Leuchtschild: eine Tafel dicht vor der Frontscheibe, in ihrer Neigung (die Scheibe ist im Spiel deckend, siehe `CarGlass`).
static func sign_node(brand: String, model: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Fahrdienstschild"
	mi.mesh = _sign_mesh(model)
	mi.material_override = _sign_material(brand)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60.0
	return mi


## Das Auto des Spielers (`Vehicle`, bewusst ohne Typ) bleibt nach dem Klauen, was es war: Folie im eigenen Lack, Schild am Aufbau.
static func apply_to(vehicle: Node3D, brand: String) -> void:
	if not BRANDS.has(brand) or vehicle.has_meta("hail"):
		return
	var model := String(vehicle.get("model_name"))
	for m: ShaderMaterial in vehicle.get("car_damage").paints():
		dress(m, brand, model)
	var plate := sign_node(brand, model)
	(vehicle.get("body_mi") as Node3D).add_child(plate)
	vehicle.connect("exploded", func(_v: Variant) -> void: plate.visible = false)      # ausgebrannt: auch das Schild ist hin
	vehicle.set_meta("hail", brand)


static func _sign_material(brand: String) -> StandardMaterial3D:
	if not _sign_mats.has(brand):
		var m := StandardMaterial3D.new()
		var tex: Texture2D = load(String(BRANDS[brand]["folie"]))
		m.albedo_texture = tex
		m.albedo_color = Color(0.35, 0.35, 0.35)
		m.emission_enabled = true
		m.emission = Color.WHITE
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission_texture = tex
		m.emission_energy_multiplier = float(BRANDS[brand]["glow"])
		m.roughness = 0.4
		_sign_mats[brand] = m
	return _sign_mats[brand]


## Unterkante der Frontscheibe (Höhe, Lage) und Mitte der Haube, gemessen an der Karosserie.
static func _hood(model: String) -> Vector2:
	if not _hoods.has(model):
		var body: ArrayMesh = CarModels.parts(model)["body"]
		var glass_z := 1e9
		var front := 1e9
		for s in body.get_surface_count():
			var vs: PackedVector3Array = body.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v in vs:
				front = minf(front, v.z)
				if body.surface_get_name(s) == "glass":
					glass_z = minf(glass_z, v.z)
		var y := 0.6                            # Höhe des Blechs dort, wo die Scheibe anfängt
		for s in body.get_surface_count():
			if body.surface_get_name(s) != "glass":
				continue
			var vs: PackedVector3Array = body.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var low := 1e9
			for v in vs:
				if v.z < glass_z + 0.12:
					low = minf(low, v.y)
			y = low
		_hoods[model] = Vector2(lerpf(front, glass_z, 0.56), y)
	return _hoods[model]


static func _sign_mesh(model: String) -> ArrayMesh:
	if _signs.has(model):
		return _signs[model]
	var y := _hood(model).y + SIGN_UP
	var pts: Array[Vector2] = []                # vier Ecken auf der Scheibe messen: folgt ihrer Neigung und Wölbung
	for c: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		pts.append(Vector2(SIGN_X + c.x * SIGN_HALF.x, y + c.y * SIGN_HALF.y))
	var d := CarModels.nose(model, pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v: Array[Vector3] = []
	for i in 4:
		v.append(Vector3(pts[i].x, pts[i].y, -d[i] - 0.012))
	var uv := [Vector2(1, 0.5), Vector2(0.25, 0.5), Vector2(0.25, 1), Vector2(1, 1)]      # von vorn gesehen liegt +x links
	var n := (v[1] - v[0]).cross(v[3] - v[0]).normalized()
	if n.z > 0.0:
		n = -n
	for i: int in [0, 2, 1, 0, 3, 2]:            # von vorn im Uhrzeigersinn
		st.set_normal(n)
		st.set_uv(uv[i])
		st.add_vertex(v[i])
	_signs[model] = st.commit()
	return _signs[model]

class_name MuzzleFx
extends Node3D
## Mündungsfeuer (Auftrag 65): hängt an der Mündung der Waffe. Stern von hinten, Zunge von der Seite und Licht, bei jedem Schuss ein anderes
## Bild, Größe und Drehung. Es steht nur einen Augenblick (`TIME`), aber immer mindestens ein Bild lang, auch bei 30 Bildern je Sekunde.
## Den Rauch an der Mündung übernimmt `GunFx`, falls es da ist: je Schuss ein Ballen, nach langem Feuer steigt er aus dem Lauf.

## Je Waffe: `star`, `tongue` (m), `light` (Stärke), `time` (s), `smoke` (Deckkraft), `heat` je Schuss (ab 0,5 raucht der Lauf nach)
const DATA := {
	"pistol": {"star": 0.32, "tongue": 0.42, "light": 5.5, "time": 0.034, "smoke": 0.3, "heat": 0.17},
	"revolver": {"star": 0.52, "tongue": 0.62, "light": 9.0, "time": 0.045, "smoke": 0.45, "heat": 0.7},
	"smg": {"star": 0.44, "tongue": 0.6, "light": 6.0, "time": 0.026, "smoke": 0.24, "heat": 0.09},
	"shotgun": {"star": 1.0, "tongue": 1.25, "light": 11.0, "time": 0.05, "smoke": 0.55, "heat": 0.9},
}
const HEAT_LOSS := 0.42                  # so schnell (je Sekunde) kühlt der Lauf ab
const WISP := 0.055                      # Abstand (s) der Ballen beim Nachrauchen

var heat := 0.0
var _d: Dictionary
var _left := 0.0
var _fresh := false
var _cool := 0.0
var _wisp := 0.0
var _star: MeshInstance3D
var _tongues: Array[MeshInstance3D] = []
var _star_mat: StandardMaterial3D
var _tongue_mat: StandardMaterial3D
var _light: OmniLight3D
var _rng := RandomNumberGenerator.new()
var _last := -1


static func create(id: String) -> MuzzleFx:
	if not DATA.has(id):
		return null
	var f := MuzzleFx.new()
	f.name = "Flash"
	f._d = DATA[id]
	f._build()
	f.visible = false
	return f


static func _fire_mat(glow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX       # addiert verschwände das Orange vor hellem Himmel
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = preload("res://assets/fx/feuer.png")
	m.albedo_color = Color(glow, glow, glow)
	m.uv1_scale = Vector3(0.25, 0.5, 1.0)
	m.disable_receive_shadows = true
	return m


func _build() -> void:
	_rng.randomize()
	_star_mat = _fire_mat(1.5)
	_tongue_mat = _fire_mat(1.5)
	var quad := QuadMesh.new()
	_star = _add(quad, _star_mat)
	for i in 2:
		_tongues.append(_add(quad, _tongue_mat))
	if HandsBalance.MUZZLE_LIGHT:
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.76, 0.46)
		_light.omni_range = 11.0
		_light.omni_attenuation = 1.4
		_light.shadow_enabled = false
		_light.light_cull_mask = 0xFFFFF & ~GunFx.PUFF_LAYER       # der eigene Rauch würde sonst zum weißen Punkt
		_light.position = Vector3(0, 0.03, -0.12)
		add_child(_light)


func _add(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m


func fire() -> void:
	var k := _rng.randi() % 4
	if k == _last:
		k = (k + 1 + _rng.randi() % 3) % 4
	_last = k
	_star_mat.uv1_offset = Vector3(0.25 * k, 0.0, 0)
	_tongue_mat.uv1_offset = Vector3(0.25 * (_rng.randi() % 4), 0.5, 0)
	var size := _rng.randf_range(0.65, 1.3)
	_star.transform = Transform3D(Basis(Vector3.BACK, _rng.randf() * TAU).scaled_local(Vector3.ONE * float(_d["star"]) * size), Vector3(0, 0, -0.02))
	var ln := float(_d["tongue"]) * _rng.randf_range(0.7, 1.3)
	var turn := _rng.randf() * PI
	for i in 2:                              # zwei gekreuzte Flächen längs des Laufs, das Bild beginnt an der Mündung
		var along := Basis(Vector3.BACK, turn + i * PI * 0.5) * Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))
		_tongues[i].transform = Transform3D(along.scaled_local(Vector3(ln, ln * 0.62, 1.0)), Vector3(0, 0, -ln * 0.48))
	if _light != null:
		_light.light_energy = float(_d["light"]) * _rng.randf_range(0.75, 1.25)
	_left = _d["time"]
	_fresh = true
	visible = true
	heat = minf(heat + float(_d["heat"]), 1.6)
	_cool = 0.0
	_wisp = 0.16
	var fx := GunFx.current
	if fx != null and is_inside_tree():
		var ahead := -global_basis.z.normalized()
		var tone := Color(0.5, 0.49, 0.48, float(_d["smoke"]) * _rng.randf_range(0.8, 1.2))
		fx.puff(global_position + ahead * (0.06 + float(_d["tongue"]) * 0.3), ahead * _rng.randf_range(1.2, 2.6) + Vector3(0, 0.25, 0), 0.13, 0.32 + float(_d["star"]) * 0.7, _rng.randf_range(0.5, 0.9), tone)


## Leuchtet es gerade?
func lit() -> bool:
	return visible


func step(delta: float) -> void:
	if visible:
		_left -= delta
		if _left <= 0.0 and not _fresh:
			visible = false
		_fresh = false
	if heat <= 0.0:
		return
	_cool += delta
	if _cool > 0.14 and heat > 0.5 and GunFx.current != null and is_inside_tree():
		_wisp += delta
		while _wisp >= WISP:
			_wisp -= WISP
			GunFx.current.puff(global_position, Vector3(_rng.randf_range(-0.06, 0.06), _rng.randf_range(0.22, 0.4), _rng.randf_range(-0.06, 0.06)), 0.03, 0.17, 0.9,
				Color(0.55, 0.55, 0.55, 0.2 * clampf(heat, 0.0, 1.0)))
	heat = maxf(heat - HEAT_LOSS * delta, 0.0)

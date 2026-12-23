class_name MuzzleFx
extends Node3D
## Mündungsfeuer (Auftrag 65): hängt an der Mündung der Waffe. Echt dauert es ein bis zwei Tausendstel Sekunden, also höchstens ein Bild:
## ein kleiner, unregelmäßiger Gasball und ein kurzer Strahl, jedes Mal anders hell, oft kaum zu sehen. Das Licht wird addiert: Vor hellem
## Tag bleibt fast nichts übrig, in der Nacht leuchtet es. Dazu dünner Rauch (`GunFx`), nach vielen Schüssen steigt er aus dem Lauf.

## Je Waffe: `ball`, `jet` (m), `light` (Stärke), `time` (s), `smoke` (Deckkraft), `cloud` (m), `heat` je Schuss (ab 0,5 raucht der Lauf nach)
const DATA := {
	"pistol": {"ball": 0.075, "jet": 0.13, "light": 0.8, "time": 0.01, "smoke": 0.13, "cloud": 0.2, "heat": 0.13},
	"revolver": {"ball": 0.12, "jet": 0.22, "light": 1.4, "time": 0.012, "smoke": 0.24, "cloud": 0.32, "heat": 0.4},
	"smg": {"ball": 0.085, "jet": 0.17, "light": 0.7, "time": 0.01, "smoke": 0.06, "cloud": 0.18, "heat": 0.05},
	"shotgun": {"ball": 0.17, "jet": 0.38, "light": 2.2, "time": 0.016, "smoke": 0.36, "cloud": 0.5, "heat": 0.6},
}
const HEAT_LOSS := 0.42                  # so schnell (je Sekunde) kühlt der Lauf ab
const WISP := 0.055                      # Abstand (s) der Ballen beim Nachrauchen

var heat := 0.0
var _d: Dictionary
var _left := 0.0
var _fresh := false
var _frame := 0                          # Bild, in dem geschossen wurde
var _cool := 0.0
var _wisp := 0.0
var _ball: MeshInstance3D
var _jets: Array[MeshInstance3D] = []
var _ball_mat: StandardMaterial3D
var _jet_mat: StandardMaterial3D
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
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD       # wie echtes Licht: vor hellem Himmel fast weg, nachts kräftig
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = preload("res://assets/fx/feuer.png")
	m.albedo_color = Color(glow, glow, glow)
	m.uv1_scale = Vector3(0.25, 0.5, 1.0)
	m.disable_receive_shadows = true
	return m


func _build() -> void:
	_rng.randomize()
	_ball_mat = _fire_mat(1.0)
	_jet_mat = _fire_mat(1.0)
	var quad := QuadMesh.new()
	_ball = _add(quad, _ball_mat)
	for i in 2:
		_jets.append(_add(quad, _jet_mat))
	if HandsBalance.MUZZLE_LIGHT:
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.76, 0.46)
		_light.omni_range = 6.0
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
	_ball_mat.uv1_offset = Vector3(0.25 * k, 0.0, 0)
	_jet_mat.uv1_offset = Vector3(0.25 * (_rng.randi() % 4), 0.5, 0)
	var power := _rng.randf_range(0.3, 1.0)                # das Pulver brennt nie gleich ab
	var size := _rng.randf_range(0.7, 1.15) * lerpf(0.75, 1.0, power)
	_ball_mat.albedo_color = Color(1, 1, 1) * lerpf(0.5, 1.5, power)
	_jet_mat.albedo_color = Color(1, 1, 1) * lerpf(0.3, 1.2, power)
	_ball.transform = Transform3D(Basis(Vector3.BACK, _rng.randf() * TAU).scaled_local(Vector3.ONE * float(_d["ball"]) * size), Vector3(0, 0, -0.02))
	var ln := float(_d["jet"]) * _rng.randf_range(0.6, 1.2)
	var turn := _rng.randf() * PI
	for i in 2:                              # zwei gekreuzte Flächen längs des Laufs, das Bild beginnt an der Mündung
		var along := Basis(Vector3.BACK, turn + i * PI * 0.5) * Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))
		_jets[i].transform = Transform3D(along.scaled_local(Vector3(ln, ln * 0.62, 1.0)), Vector3(0, 0, -ln * 0.48))
	if _light != null:
		_light.light_energy = float(_d["light"]) * power
	_left = _d["time"]
	_fresh = true
	_frame = Engine.get_process_frames()
	visible = true
	heat = minf(heat + float(_d["heat"]), 1.6)
	_cool = 0.0
	_wisp = 0.16
	var fx := GunFx.current
	if fx != null and is_inside_tree():
		var ahead := -global_basis.z.normalized()
		var tone := Color(0.5, 0.49, 0.48, float(_d["smoke"]) * _rng.randf_range(0.8, 1.2))
		fx.puff(global_position + ahead * (0.05 + float(_d["jet"]) * 0.4), ahead * _rng.randf_range(1.2, 2.6) + Vector3(0, 0.25, 0), 0.05, float(_d["cloud"]), _rng.randf_range(0.45, 0.8), tone)


## Leuchtet es gerade?
func lit() -> bool:
	return visible


func step(delta: float) -> void:
	if visible:
		_left -= delta
		if _left <= 0.0 and (not _fresh or Engine.get_process_frames() != _frame):      # ein Bild war es zu sehen, das reicht
			visible = false
		_fresh = false
	if heat <= 0.0:
		return
	_cool += delta
	if _cool > 0.14 and heat > 0.5 and GunFx.current != null and is_inside_tree():
		_wisp += delta
		while _wisp >= WISP:
			_wisp -= WISP
			GunFx.current.puff(global_position, Vector3(_rng.randf_range(-0.06, 0.06), _rng.randf_range(0.22, 0.4), _rng.randf_range(-0.06, 0.06)), 0.02, 0.13, 0.9,
				Color(0.55, 0.55, 0.55, 0.12 * clampf(heat, 0.0, 1.0)))
	heat = maxf(heat - HEAT_LOSS * delta, 0.0)

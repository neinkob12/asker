class_name RescueCar
extends Node3D
## Bewegliche Teile eines Einsatzwagens (Hecktüren, Rollläden, Innenraum). Hängt sich an den Körper des Wagens, solange gearbeitet wird: Die geschlossene
## Klappe der Karosserie (Fläche `hatch…`) wird ausgeblendet, dahinter liegen der echte Raum und die Türen am Scharnier. Ohne Einsatz kostet das nichts.

const B := preload("res://scripts/rescue/rescue_balance.gd")
const Kit := preload("res://scripts/rescue/rescue_kit.gd")
## Wagen -> Szene der beweglichen Teile, Teile je Ding, Name der Klappe in der Karosserie
const RIGS := {
	"rettungswagen": {"file": "res://assets/vehicles/rettungswagen_innen.glb", "hatch": ["hatch"]},
	"firetruck": {"file": "res://assets/vehicles/firetruck_innen.glb", "hatch": ["hatch_rear", "hatch_side"]},
}
const HIDE := "shader_type spatial;\nrender_mode shadows_disabled;\nvoid fragment(){ discard; }"
const ROLL := """shader_type spatial;
uniform float cut = 99.0;
varying float y;
void vertex(){ y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment(){ if (y > cut) discard; ALBEDO = COLOR.rgb; METALLIC = 0.55; ROUGHNESS = 0.42; }"""

static var _hide: ShaderMaterial

var model := ""
var hl := 3.0
var scene: Node3D
var doors := {}                            # "door_l" / "door_r" / "shutter_rear" / "shutter_side" -> Knoten
var open := {}                             # Ding -> 0..1
var _rest := {}
var _hidden := {}                          # MeshInstance3D-ID -> [Flächen]
var _body: Node3D
var _light: OmniLight3D


static func known(m: String) -> bool:
	return RIGS.has(m) and ResourceLoader.exists(RIGS[m]["file"])


func setup(m: String, half_length: float) -> void:
	name = "RettungTeile"
	model = m
	hl = half_length
	if known(m):
		scene = Kit.scene(RIGS[m]["file"])
	if scene == null:
		return
	add_child(scene)
	var names := {"TuerL": "door_l", "TuerR": "door_r", "RolloHeck": "shutter_rear", "RolloSeite": "shutter_side"}
	for n in names:
		var node := scene.find_child(n, true, false) as Node3D
		if node != null:
			doors[names[n]] = node
			_rest[names[n]] = node.position
			open[names[n]] = 0.0
			if n.begins_with("Rollo"):
				var mat := ShaderMaterial.new()
				mat.shader = Shader.new()
				mat.shader.code = ROLL
				(node as MeshInstance3D).material_override = mat
				node.set_meta("top", _top_of(node as MeshInstance3D))
	if model == "rettungswagen":
		_light = OmniLight3D.new()
		_light.position = Vector3(0, 2.2, hl - 1.3)
		_light.omni_range = 3.4
		_light.light_energy = 0.0
		_light.light_color = Color(1.0, 0.95, 0.86)
		add_child(_light)
	visible = false


static func _top_of(mi: MeshInstance3D) -> float:
	return mi.position.y + mi.get_aabb().end.y


func attach(body: Node3D) -> void:
	if body == _body and get_parent() == body:
		return
	_close_hatch()
	_body = body
	if get_parent() == null:
		body.add_child(self)
	else:
		reparent(body, false)
	transform = Transform3D.IDENTITY
	_show()


func detach() -> void:
	_close_hatch()
	queue_free()


## Ding öffnen oder schließen (0 zu, 1 offen)
func set_open(thing: String, v: float) -> void:
	if not doors.has(thing):
		return
	open[thing] = v
	var n: Node3D = doors[thing]
	if thing.begins_with("door"):
		n.rotation.y = B.DOOR_ANGLE * v * (-1.0 if thing == "door_l" else 1.0)
	else:
		var h: float = (n as MeshInstance3D).get_aabb().size.y
		n.position = (_rest[thing] as Vector3) + Vector3(0, h * v * 0.93, 0)
		((n as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("cut", global_position.y + float(n.get_meta("top")))
	if _light != null:
		_light.light_energy = 1.3 * maxf(float(open.get("door_l", 0.0)), float(open.get("door_r", 0.0)))
	_show()


func any_open() -> bool:
	for k in open:
		if float(open[k]) > 0.001:
			return true
	return false


func _show() -> void:
	var want := scene != null and any_open()
	if want == visible and (not want or not _hidden.is_empty()):
		return
	visible = want
	if want:
		_open_hatch()
	else:
		_close_hatch()


func _open_hatch() -> void:
	if _body == null or not is_instance_valid(_body):
		return
	if _hide == null:
		_hide = ShaderMaterial.new()
		_hide.shader = Shader.new()
		_hide.shader.code = HIDE
	for n in _body.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or is_ancestor_of(mi):
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			var tag := mat.resource_name if mat != null else ""
			if tag in RIGS[model]["hatch"] or String(mi.mesh.get_meta("hatch_%d" % s, "")) != "":
				_hidden[mi.get_instance_id()] = (_hidden.get(mi.get_instance_id(), []) as Array) + [[s, mi.get_surface_override_material(s)]]
				mi.set_surface_override_material(s, _hide)


func _close_hatch() -> void:
	for id in _hidden:
		var mi := instance_from_id(id) as MeshInstance3D
		if mi != null:
			for e: Array in _hidden[id]:
				mi.set_surface_override_material(e[0], e[1])
	_hidden.clear()


## Türblatt als Bezug: Ursprung am Scharnier (Boden), x entlang des Wagens quer, dreht mit der Tür
func hinge(thing: String) -> Transform3D:
	var at := Vector3(-0.85 if thing == "door_l" else 0.85, 0, hl)
	if _rest.has(thing):
		at = _rest[thing]
	var v := float(open.get(thing, 0.0))
	return Transform3D(Basis(Vector3.UP, B.DOOR_ANGLE * v * (-1.0 if thing == "door_l" else 1.0)), at)

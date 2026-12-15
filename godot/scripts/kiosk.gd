class_name Kiosk
extends Node3D
## Das Büdchen: kleiner Kiosk aus Quadern mit Tresen, Vordach und leuchtender Schrift. Hein steht davor.
## Nachts leuchtet es warm (echtes Licht). Kollision nur am Gehäuse, damit man drumherum laufen kann.

var light: OmniLight3D
var sign_mat: StandardMaterial3D
var win_mat: StandardMaterial3D


func _mat(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Mats.shader("flat")
	m.set_shader_parameter("albedo", c)
	m.set_shader_parameter("use_vertex_color", 0.0)
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, collide := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = pos
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		add_child(sb)
	return mi


## Vorderseite (Tresen) zeigt nach −Z des Knotens; `rotation.y` dreht das ganze Büdchen.
func build() -> void:
	var wall := _mat(Color(0.16, 0.3, 0.3))
	var dark := _mat(Color(0.09, 0.1, 0.11))
	var trim := _mat(Color(0.82, 0.62, 0.22))
	_box(Vector3(3.0, 2.5, 2.0), Vector3(0, 1.25, 0), wall, true)
	# Schaufenster (leuchtet) und Tresen vorne
	win_mat = StandardMaterial3D.new()
	win_mat.albedo_color = Color(0.95, 0.8, 0.5)
	win_mat.emission_enabled = true
	win_mat.emission = Color(1.0, 0.78, 0.42)
	win_mat.emission_energy_multiplier = 0.6
	_box(Vector3(2.0, 0.9, 0.06), Vector3(0, 1.55, -1.02), win_mat)
	_box(Vector3(2.4, 0.12, 0.55), Vector3(0, 1.02, -1.25), trim)
	_box(Vector3(2.4, 1.0, 0.1), Vector3(0, 0.5, -1.06), dark)
	# Vordach
	_box(Vector3(3.3, 0.12, 1.1), Vector3(0, 2.55, -1.25), trim)
	_box(Vector3(3.1, 0.1, 2.2), Vector3(0, 2.56, 0.0), dark)
	# Schrift
	sign_mat = StandardMaterial3D.new()
	var lbl := Label3D.new()
	lbl.text = "BÜDCHEN"
	lbl.font_size = 96
	lbl.pixel_size = 0.0045
	lbl.modulate = Color(1.0, 0.62, 0.2)
	lbl.outline_modulate = Color(0.2, 0.08, 0.0)
	lbl.outline_size = 12
	lbl.shaded = false
	lbl.double_sided = false
	lbl.position = Vector3(0, 2.12, -1.08)
	lbl.rotation.y = PI
	add_child(lbl)
	# Kisten und Zeitungsständer
	_box(Vector3(0.5, 0.4, 0.4), Vector3(-1.9, 0.2, -1.0), _mat(Color(0.5, 0.35, 0.2)))
	_box(Vector3(0.5, 0.4, 0.4), Vector3(-1.9, 0.6, -1.0), _mat(Color(0.35, 0.5, 0.3)))
	_box(Vector3(0.55, 1.1, 0.12), Vector3(1.95, 0.55, -1.0), _mat(Color(0.7, 0.2, 0.2)))
	light = OmniLight3D.new()
	light.position = Vector3(0, 2.1, -2.2)
	light.omni_range = 9.0
	light.light_color = Color(1.0, 0.72, 0.4)
	light.light_energy = 0.0
	add_child(light)


func set_night(amount: float) -> void:
	if light:
		light.light_energy = amount * 3.0
		win_mat.emission_energy_multiplier = lerpf(0.6, 2.4, amount)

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
	win_mat.albedo_color = Color(0.5, 0.36, 0.2)        # dunkel: Sonst überstrahlt das eigene Licht davor das Fenster
	win_mat.emission_enabled = true
	win_mat.emission = Color(1.0, 0.78, 0.42)
	win_mat.emission_energy_multiplier = 0.3
	_box(Vector3(2.0, 0.9, 0.06), Vector3(0, 1.55, -1.02), win_mat)
	_goods()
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


## Ware im Schaufenster: zwei Regalbretter mit bunten Schachteln, Dosen und Flaschen, ein Zeichenaufruf.
func _goods() -> void:
	const COLORS := [Color(0.75, 0.16, 0.14), Color(0.92, 0.86, 0.72), Color(0.16, 0.36, 0.6), Color(0.2, 0.48, 0.26), Color(0.85, 0.55, 0.12), Color(0.35, 0.2, 0.12)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var items := []                       # [Größe, Mitte, Farbe]
	for y: float in [1.12, 1.52]:
		items.append([Vector3(1.94, 0.03, 0.09), Vector3(0, y, -1.09), Color(0.3, 0.2, 0.12)])
		var x := -0.94
		while x < 0.9:
			var w := rng.randf_range(0.07, 0.15)
			var h := rng.randf_range(0.14, 0.31)
			if rng.randf() < 0.85:
				items.append([Vector3(w, h, 0.06), Vector3(x + w * 0.5, y + 0.015 + h * 0.5, -1.085), COLORS[rng.randi() % COLORS.size()]])
			x += w + rng.randf_range(0.012, 0.05)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.7
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(items[i][0]), items[i][1]))
		mm.set_instance_color(i, items[i][2])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 45.0
	add_child(mi)


func set_night(amount: float) -> void:
	if light:
		light.light_energy = amount * 1.5
		win_mat.emission_energy_multiplier = lerpf(0.25, 0.6, amount)

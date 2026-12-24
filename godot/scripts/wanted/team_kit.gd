extends RefCounted
## Ausrüstung des Einsatzzugs aus dem Mannschaftswagen (Auftrag 56): Helm mit Visier am Kopf, Weste mit Schrift am Oberkörper,
## Schulterschutz und, für jeden zweiten, ein durchsichtiger Schild am linken Unterarm. Alles Grundformen, an die Knochen gehängt,
## Meshes und Materialien geteilt. Kein Wappen.

static var _shared := {}                 # Meshes
static var _mats := {}


static func _mat(key: String, color: Color, rough := 0.7, alpha := false) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		if alpha:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]


static func _add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 70.0
	parent.add_child(mi)


static func _sphere(key: String, r: float, half := false) -> SphereMesh:
	if not _shared.has(key):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r if half else r * 2.0
		m.is_hemisphere = half
		m.radial_segments = 14
		m.rings = 5
		_shared[key] = m
	return _shared[key]


static func _box(key: String, size: Vector3) -> BoxMesh:
	if not _shared.has(key):
		var m := BoxMesh.new()
		m.size = size
		_shared[key] = m
	return _shared[key]


## Ausschnitt einer Kugelschale um den Kopf (vorn ist +Z). Der Helm lässt vorn ein Fenster frei, das Visier füllt nur dieses Fenster.
static func _shell(key: String, r: float, visor: bool) -> ArrayMesh:
	if _shared.has(key):
		return _shared[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(i: int, j: int) -> Vector3:
		var lon := TAU * float(i) / 18.0
		var lat := lerpf(-0.95, PI * 0.5, float(j) / 9.0)
		return Vector3(sin(lon) * cos(lat), sin(lat), cos(lon) * cos(lat)) * r
	for i in 18:
		for j in 9:
			var window := (i <= 3 or i >= 14) and j <= 5
			if window != visor or (visor and j < 1):
				continue
			var q: Array = [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_smooth_group(0)
				st.set_normal((q[k] as Vector3).normalized())
				st.add_vertex(q[k])
	_shared[key] = st.commit()
	return _shared[key]


## Weste: achteckiger Rumpf, flach vorn und hinten.
static func _vest_mesh() -> CylinderMesh:
	if not _shared.has("weste"):
		var m := CylinderMesh.new()
		m.top_radius = 0.92
		m.bottom_radius = 1.0
		m.height = 1.0
		m.radial_segments = 8
		m.rings = 0
		_shared["weste"] = m
	return _shared["weste"]


## Ein gebogener Schild: sieben Streifen auf einem Bogen.
static func _shield_mesh() -> ArrayMesh:
	if _shared.has("schild"):
		return _shared["schild"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 7
	for i in n:
		var a0 := lerpf(-0.62, 0.62, float(i) / n)
		var a1 := lerpf(-0.62, 0.62, float(i + 1) / n)
		var p0 := Vector3(sin(a0) * 0.45, 0.0, cos(a0) * 0.45 - 0.45)
		var p1 := Vector3(sin(a1) * 0.45, 0.0, cos(a1) * 0.45 - 0.45)
		var up := Vector3(0, 0.5, 0)
		for v in [p0 - up, p1 - up, p1 + up, p0 - up, p1 + up, p0 + up]:
			st.add_vertex(v)
	st.generate_normals()
	_shared["schild"] = st.commit()
	return _shared["schild"]


## Knoten an einem Knochen, dessen Achsen in der Ruhelage wie die des Modells liegen (vorn +Z, oben +Y).
static func _at_bone(skeleton: Skeleton3D, bone: String) -> Node3D:
	var idx := skeleton.find_bone(bone)
	if idx < 0:
		return null
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	skeleton.add_child(att)
	var holder := Node3D.new()
	holder.transform.basis = skeleton.get_bone_global_rest(idx).basis.orthonormalized().inverse()
	att.add_child(holder)
	return holder


## Schrift für Rettung und Feuerwehr vorn und hinten auf der Warnweste. Die Weste selbst gehört zum Körper (`PersonLook`, `crew_ems` und
## `crew_fire`); die Schrift hängt am Brustknochen und geht beim Bücken, Knien und Fallen mit.
static func dress_crew(o: Node3D, ems: bool) -> void:
	var skeleton: Skeleton3D = o.get("skeleton")
	if skeleton == null:
		return
	var chest := _at_bone(skeleton, "DEF-spine.003")
	if chest == null:
		return
	chest.set_meta(LeuteModell.COVERED, true)          # Auftrag 68: Jacke und Weste der realistischen Leute tragen die Schrift selbst
	for side in [1.0, -1.0]:
		var l := Label3D.new()
		l.text = "RETTUNG" if ems else "FEUERWEHR"
		l.font_size = 36
		l.pixel_size = 0.0019 if ems else 0.0016
		l.outline_size = 0
		l.shaded = false
		l.double_sided = false
		l.position = Vector3(0, 0.03, -0.022 + 0.182 * side)
		l.rotation.y = 0.0 if side > 0 else PI
		l.visibility_range_end = 45.0
		chest.add_child(l)
	LeuteModell.cover(o.get("model"))


static func dress(o: Node3D, shield: bool) -> void:
	var skeleton: Skeleton3D = o.get("skeleton")
	if skeleton == null:
		return
	var navy := _mat("weste", Color(0.05, 0.065, 0.11), 0.85)
	var shell := _mat("helm", Color(0.09, 0.11, 0.17), 0.35)
	var head := _at_bone(skeleton, "DEF-head")
	if head != null:
		var fit := Vector3(0.93, 1.02, 1.08)
		_add(head, _shell("helm", 0.158, false), shell, Vector3(0, 0.115, 0.0), Vector3.ZERO, fit)
		# Visier: leicht getönt vor dem Gesicht, der Rand des Helms darüber
		_add(head, _shell("visier", 0.166, true), _mat("visier", Color(0.42, 0.52, 0.66, 0.26), 0.1, true), Vector3(0, 0.115, 0.004), Vector3.ZERO, fit)
		for part in head.get_children():
			LeuteModell.snug(part, Vector3(0, -0.030, 0.026), Vector3(0.78, 0.84, 0.80))
	var chest := _at_bone(skeleton, "DEF-spine.003")
	if chest != null:
		chest.set_meta(LeuteModell.COVERED, true)
		var vest := Node3D.new()
		vest.position = Vector3(0, -0.02, 0.005)
		vest.scale = Vector3(0.205, 0.4, 0.15)           # erst drehen (flache Seite nach vorn), dann strecken
		chest.add_child(vest)
		_add(vest, _vest_mesh(), navy, Vector3.ZERO, Vector3(0, PI / 8.0, 0))
		_add(chest, _box("tasche", Vector3(0.09, 0.1, 0.05)), shell, Vector3(-0.1, -0.13, 0.15))
		_add(chest, _box("tasche", Vector3(0.09, 0.1, 0.05)), shell, Vector3(0.1, -0.13, 0.15))
		for side in [1.0, -1.0]:
			var l := Label3D.new()
			l.text = "POLIZEI"
			l.font_size = 40
			l.pixel_size = 0.0027
			l.modulate = Color(0.92, 0.95, 1.0)
			l.outline_size = 0
			l.shaded = false
			l.double_sided = false
			l.position = Vector3(0, 0.08, 0.005 + 0.139 * side)
			l.rotation.y = 0.0 if side > 0 else PI
			l.visibility_range_end = 45.0
			chest.add_child(l)
	for side in [".L", ".R"]:
		var arm := _at_bone(skeleton, "DEF-upper_arm" + side)
		if arm != null:
			_add(arm, _sphere("schulter", 0.085), shell, Vector3(0, 0, 0), Vector3.ZERO, Vector3(1.0, 0.8, 1.0))
			LeuteModell.snug(arm.get_child(0), Vector3(0.012 if side == ".L" else -0.012, -0.03, 0.022), Vector3(0.86, 0.9, 0.80))
	LeuteModell.cover(o.get("model"))
	if shield:
		var root: Node3D = o.get("model")
		var hold := Node3D.new()
		hold.name = "Schild"
		hold.position = Vector3(0.12, 0.98, 0.42)
		root.add_child(hold)
		_add(hold, _shield_mesh(), _mat("schild", Color(0.7, 0.82, 0.95, 0.26), 0.08, true), Vector3.ZERO)
		_add(hold, _box("schildband", Vector3(0.44, 0.1, 0.012)), _mat("band", Color(0.06, 0.16, 0.55), 0.5), Vector3(0, 0.22, -0.03))
		var t := Label3D.new()
		t.text = "POLIZEI"
		t.font_size = 40
		t.pixel_size = 0.0024
		t.outline_size = 0
		t.shaded = false
		t.position = Vector3(0, 0.22, 0.006)
		t.double_sided = false
		t.visibility_range_end = 45.0
		hold.add_child(t)

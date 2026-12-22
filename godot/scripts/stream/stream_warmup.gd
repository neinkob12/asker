class_name StreamWarmup
extends RefCounted
## Aufwärmen (Auftrag 55, Strang `stream`): Die Grafikkarte baut jede Kombination aus Mesh-Format und Material erst beim ersten
## Zeichnen. Was beim Start versteckt ist (Waffen, Mützen, Funken, Blut, Fahrzeuge in Reserve), ruckelt sonst beim ersten Schuss.
## `run` stellt für jedes verschiedene Mesh versteckter Dinge einen winzigen Stellvertreter (1 mm, 50 cm vor der Kamera) für
## `StreamBalance.WARMUP_FRAMES` Bilder auf, dann verschwindet er. Der Stellvertreter nutzt dasselbe Mesh mit seinen Materialien,
## wirft Schatten (der Schattenpfad wird mitgebaut) und ist so klein, dass er auf dem Bild nicht auffällt.
## Auftrag 56 (`tempo`): Der Stellvertreter übernimmt auch `material_override`, eigene Materialien je Fläche und das Skelett (gehäutete
## Meshes nutzen eine andere Pipeline), sonst baute die Karte sie doch erst beim ersten Beamten oder beim ersten Regentropfen.
## Andere Systeme können Meshes (`add_mesh`) oder Materialien (`add_material`) anmelden, die erst später gebraucht werden
## (Blutspritzer, Mündungsfeuer): vor dem Aufruf von `run`, am besten in ihrem `setup`.

static var _extra_meshes: Array = []
static var _extra_materials: Array = []
static var last_count := 0               # Zahl der Stellvertreter beim letzten Lauf (Prüfungen)


static func add_mesh(m: Mesh) -> void:
	if m != null and not _extra_meshes.has(m):
		_extra_meshes.append(m)


static func add_material(m: Material) -> void:
	if m != null and not _extra_materials.has(m):
		_extra_materials.append(m)


## Sammelt die Meshes versteckter Knoten und der Partikel, stellt Stellvertreter auf, wartet und räumt auf. Gibt die Zahl zurück.
static func run(tree: SceneTree, root: Node) -> int:
	if not StreamBalance.WARMUP_ENABLED:
		return 0
	var cam := root.get_viewport().get_camera_3d()
	if cam == null:
		return 0
	var meshes: Array = []
	var seen := {}
	_collect(root, meshes, seen)
	for m in _extra_meshes:
		if not seen.has(_key(m, null)):
			seen[_key(m, null)] = true
			meshes.append([m, null])
	var holder := Node3D.new()
	holder.name = "Aufwaermen"
	cam.add_child(holder)
	holder.position = Vector3(0, 0, -0.5)
	for pair in meshes:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0]
		var from := pair[1] as GeometryInstance3D
		if from != null:
			mi.material_override = from.material_override
		var skinned := pair[1] as MeshInstance3D
		if skinned != null:
			for i in skinned.get_surface_override_material_count():
				mi.set_surface_override_material(i, skinned.get_surface_override_material(i))
		mi.scale = Vector3.ONE * 0.001
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		holder.add_child(mi)
		if skinned != null and skinned.skin != null:
			var skel := skinned.get_node_or_null(skinned.skeleton)
			if skel is Skeleton3D:
				mi.skin = skinned.skin
				mi.skeleton = mi.get_path_to(skel)
	# Reservematerialien auf einem Würfel
	if not _extra_materials.is_empty():
		var box := BoxMesh.new()
		for mat in _extra_materials:
			var mi := MeshInstance3D.new()
			mi.mesh = box
			mi.material_override = mat
			mi.scale = Vector3.ONE * 0.001
			holder.add_child(mi)
	last_count = holder.get_child_count()
	for i in StreamBalance.WARMUP_FRAMES:
		await tree.process_frame
	if is_instance_valid(holder):            # die Kamera kann in der Zwischenzeit gewechselt haben (Szene gewechselt, Spielende)
		holder.queue_free()
	return last_count


## Meshes von Knoten, die jetzt nicht gezeichnet werden (versteckt oder ohne Sichtbarkeit im Baum), und von Partikeln.
static func _collect(n: Node, out: Array, seen: Dictionary) -> void:
	var mesh: Mesh = null
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if not mi.is_visible_in_tree():
			mesh = mi.mesh
	elif n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		if not mmi.is_visible_in_tree() and mmi.multimesh != null:
			mesh = mmi.multimesh.mesh
	elif n is CPUParticles3D:
		mesh = (n as CPUParticles3D).mesh
	elif n is GPUParticles3D:
		mesh = (n as GPUParticles3D).draw_pass_1
	if mesh != null and not seen.has(_key(mesh, n as GeometryInstance3D)):
		seen[_key(mesh, n as GeometryInstance3D)] = true
		out.append([mesh, n])
	for c in n.get_children():
		_collect(c, out, seen)


## Ein Stellvertreter je Mesh und übergestülptem Material.
static func _key(mesh: Mesh, n: GeometryInstance3D) -> String:
	var mat := n.material_override if n != null else null
	return "%d:%d" % [mesh.get_instance_id(), mat.get_instance_id() if mat != null else 0]

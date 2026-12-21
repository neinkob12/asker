class_name ThrowArc
extends MultiMeshInstance3D
## Angedeutete Flugbahn beim Ausholen (Auftrag 56): kleine Punkte, die nach vorn kleiner werden, bis zum ersten Hindernis.

const DOT := 0.022


func _init() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ball := SphereMesh.new()
	ball.radius = DOT
	ball.height = DOT * 2.0
	ball.radial_segments = 6
	ball.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.97, 0.88, 0.5)
	ball.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ball
	mm.instance_count = CarryBalance.ARC_STEPS
	mm.visible_instance_count = 0
	multimesh = mm
	visible = false


## Bahn ab `from` mit dem Tempo `vel`; gibt die Punkte zurück (der letzte ist der Aufschlag, wenn es einen gibt).
func show_path(from: Vector3, vel: Vector3, space: PhysicsDirectSpaceState3D, skip: Array[RID]) -> PackedVector3Array:
	var out := PackedVector3Array()
	var g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var prev := from
	global_transform = Transform3D.IDENTITY
	for i in CarryBalance.ARC_STEPS:
		var t := CarryBalance.ARC_TIME * float(i + 1)
		var at := from + vel * t + Vector3(0, -0.5 * g * t * t, 0)
		var q := PhysicsRayQueryParameters3D.create(prev, at, 1 | 4 | 8)
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			at = hit["position"]
		var size := lerpf(1.0, 0.45, float(i) / float(CarryBalance.ARC_STEPS)) if hit.is_empty() else 2.2
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
		out.append(at)
		prev = at
		if not hit.is_empty():
			break
	multimesh.visible_instance_count = out.size()
	custom_aabb = AABB(from - Vector3.ONE * 30.0, Vector3.ONE * 60.0)
	visible = true
	return out


func hide_path() -> void:
	visible = false

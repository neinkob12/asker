class_name UndergroundMoves
extends Node3D
## Was sich in der Station bewegt: Rolltreppen (tragen jeden, der darauf steht) und der Aufzug (ohne Taste: Er kommt dorthin, wo jemand
## wartet, und fährt weiter, solange jemand drin steht: Straße, Halle, Bahnsteig, wieder hinauf).

const SPEED := 0.65                       # Rolltreppe, Meter je Sekunde entlang der Schräge
const TREAD := 0.4
const LIFT_SPEED := 1.9
const DOOR_TIME := 0.9
const STAY := 2.2                         # so lange bleiben die Türen mindestens offen
const RIDE_AFTER := 1.4                   # so lange steht jemand drin, bis es losgeht
const STEP_SHADER := preload("res://shaders/underground_step.gdshader")

var station: UndergroundStation
var near := true                          # nur dann laufen Bild und Aufzug
var escalators: Array = []                # {top, bottom, down, body}
var lift := {}
var cabin: AnimatableBody3D
var lift_y := 0.0
var lift_at := 0                          # Halt 0 Straße, 1 Halle, 2 Bahnsteig
var lift_to := 0
var lift_dir := 1
var door := 0.0                           # 0 zu, 1 offen (am Halt `lift_at`)
var rides := 0
var _steps: Array[ShaderMaterial] = []
var _run := 0.0
var _stay := 0.0
var _inside := 0.0
var _doors: Array = []                    # je Halt [linker Flügel, rechter Flügel, Körper]
var _slide := Vector3.ZERO


func build(st: UndergroundStation) -> void:
	station = st
	for e: Dictionary in st.data["escalators"]:
		_escalator(e)
	_lift(st.data["lift"])


# ------------------------------------------------------------------------------------------------ Rolltreppen

func _escalator(e: Dictionary) -> void:
	var top := UndergroundStation.vec(e["top"])
	var bottom := UndergroundStation.vec(e["bottom"])
	var dir := UndergroundStation.vec(e["dir"])
	var down: bool = e["down"]
	var slope := (bottom - top).normalized()
	var flat := float(e["flat"])
	for part in 3:
		var body := StaticBody3D.new()
		body.name = "Rolltreppe"
		body.collision_layer = 1
		body.collision_mask = 0
		body.constant_linear_velocity = (slope if part == 0 else dir * (absf(slope.dot(dir)))) * SPEED * (1.0 if down else -1.0)
		body.add_to_group("escalator")
		var pts := PackedVector3Array()
		for p: Array in (e["ramp"] if part == 0 else e["flats"][part - 1]):
			# die ebenen Enden liegen 12 mm über dem Boden, sonst trägt der feste Boden und das Band endet zu früh
			pts.append(UndergroundStation.vec(p) + Vector3(0, 0.012 if part > 0 else 0.0, 0))
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		sh.points = pts
		cs.shape = sh
		body.add_child(cs)
		add_child(body)
	var run := Vector2(bottom.x - top.x, bottom.z - top.z).length()
	var total := run + 2.0 * flat
	var count := int(round(total / TREAD))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var box := BoxMesh.new()
	box.size = Vector3(total / float(count), 0.3, float(e["width"]))
	mm.mesh = box
	mm.instance_count = count
	var turn := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
	for i in count:
		mm.set_instance_transform(i, Transform3D(turn, top + Vector3(0, -0.15 + 0.005, 0)))
		mm.set_instance_custom_data(i, Color(float(i) / float(count), 1.0 if down else -1.0, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = STEP_SHADER
	mat.set_shader_parameter("laenge", total)
	mat.set_shader_parameter("flach", flat)
	mat.set_shader_parameter("hoehe", top.y - bottom.y)
	_steps.append(mat)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.layers = UndergroundLook.LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(top, Vector3.ZERO).expand(bottom).grow(2.0)
	add_child(mi)
	escalators.append({"top": top, "bottom": bottom, "down": down, "mesh": mi, "dir": dir, "flat": flat})


# ------------------------------------------------------------------------------------------------ Aufzug

func _lift(d: Dictionary) -> void:
	lift = d
	var c := UndergroundStation.vec(d["center"])
	cabin = AnimatableBody3D.new()
	cabin.name = "Aufzug"
	cabin.collision_layer = 1
	cabin.collision_mask = 0
	cabin.sync_to_physics = true
	var b := Basis(Vector3.UP, float(d["yaw"]))
	lift_y = float(d["stops"][0])
	cabin.transform = Transform3D(b, Vector3(c.x, lift_y, c.z))
	var l := float(d["len"]) - 0.12
	var w := float(d["width"]) - 0.12
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(l, 0.24, w)
	cs.shape = sh
	cs.position.y = -0.12
	cabin.add_child(cs)
	add_child(cabin)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0, -0.02, 0), Vector3(l, 0.05, w), Color(0.05, 0.052, 0.056), 6)
	_box(st, Vector3(0, 2.36, 0), Vector3(l, 0.08, w), Color(0.35, 0.37, 0.38), 6)
	_box(st, Vector3(0, 2.31, 0), Vector3(0.9, 0.02, 0.5), Color(0.86, 0.96, 1.0), 5)
	for z: float in [-w * 0.5 + 0.05, w * 0.5 - 0.05]:
		_box(st, Vector3(0, 0.95, z), Vector3(l - 0.2, 0.04, 0.04), Color(0.5, 0.52, 0.54), 6)
		_box(st, Vector3(0, 0.12, z), Vector3(l, 0.2, 0.03), Color(0.4, 0.42, 0.44), 6)
		for x: float in [-l * 0.5 + 0.04, l * 0.5 - 0.04]:
			_box(st, Vector3(x, 1.17, z), Vector3(0.06, 2.34, 0.06), Color(0.3, 0.32, 0.34), 6)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = station.look.solid
	mi.layers = UndergroundLook.LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cabin.add_child(mi)
	# Türen: je Halt zwei Flügel im Schacht, zu ist zu (auch für die Physik)
	var out := UndergroundStation.vec(d["door_dir"])
	_slide = out.cross(Vector3.UP)
	for y: float in d["stops"]:
		var row: Array = []
		var at := Vector3(c.x, y, c.z) + out * (float(d["len"]) * 0.5 + 0.02)
		for side: float in [-1.0, 1.0]:
			var ds := SurfaceTool.new()
			ds.begin(Mesh.PRIMITIVE_TRIANGLES)
			_box(ds, Vector3(0, 1.12, 0), Vector3(0.05, 2.2, 0.6), Color(0.42, 0.45, 0.47), 6)
			_box(ds, Vector3(0, 1.3, -side * 0.24), Vector3(0.06, 1.3, 0.05), Color(0.62, 0.42, 0.05), 6)
			var leaf := MeshInstance3D.new()
			leaf.mesh = ds.commit()
			leaf.material_override = station.look.solid
			leaf.layers = UndergroundLook.LAYER
			leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			leaf.basis = b
			leaf.position = at + _slide * side * 0.3
			leaf.set_meta("shut", leaf.position)
			leaf.set_meta("side", side)
			add_child(leaf)
			row.append(leaf)
		var body := StaticBody3D.new()
		body.name = "Aufzugtuer"
		body.collision_layer = 1
		body.collision_mask = 0
		var dcs := CollisionShape3D.new()
		var dsh := BoxShape3D.new()
		dsh.size = Vector3(0.12, 2.3, 1.24)
		dcs.shape = dsh
		body.transform = Transform3D(b, at + Vector3(0, 1.15, 0))
		body.add_child(dcs)
		add_child(body)
		row.append(dcs)
		_doors.append(row)


## Kasten mit Farbe und Art im Material der Station; das Licht kommt aus dem gleichmäßigen Feld oben links im Lichtbild.
static func _box(st: SurfaceTool, mid: Vector3, size: Vector3, color: Color, kind: int) -> void:
	color.a = (float(kind) + 0.5) / 16.0
	var h := size * 0.5
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var a := Vector3.ZERO
			a[(axis + 1) % 3] = h[(axis + 1) % 3]
			var b := Vector3.ZERO
			b[(axis + 2) % 3] = h[(axis + 2) % 3] * s
			var c := mid + n * h[axis]
			var quad := [c - a - b, c + a - b, c + a + b, c - a + b]
			for i: int in [0, 2, 1, 0, 3, 2]:
				st.set_normal(n)
				st.set_color(color)
				st.set_uv(Vector2((quad[i] as Vector3)[(axis + 1) % 3], (quad[i] as Vector3)[(axis + 2) % 3]))
				st.set_uv2(Vector2(0.0012, 0.0018))
				st.add_vertex(quad[i])


func stop_pos(i: int) -> Vector3:
	return UndergroundStation.vec(lift["wait"][i])


func _people() -> Array:
	var out: Array = []
	for g: String in ["player", "pedestrians"]:
		for n in get_tree().get_nodes_in_group(g):
			var p := n as Node3D
			if p != null and p.visible:
				var c := p.global_position - cabin.global_position
				if absf(c.x) < 6.0 and absf(c.z) < 6.0:
					out.append(p.global_position)
	return out


func _physics_process(delta: float) -> void:
	if not near or cabin == null:
		return
	_run = fposmod(_run + SPEED * 0.857 * delta, 1000.0)
	for m in _steps:
		m.set_shader_parameter("lauf", _run)
	var stops: Array = lift["stops"]
	var here := false                      # steht jemand drin?
	var calls := [false, false, false]
	var half := Vector2(float(lift["len"]), float(lift["width"])) * 0.5
	for p: Vector3 in _people():
		var q := cabin.global_transform.affine_inverse() * p
		if absf(q.x) < half.x and absf(q.z) < half.y and q.y > -0.4 and q.y < 1.2:
			here = true
			continue
		for i in 3:
			var w := stop_pos(i)
			if absf(p.y - w.y) < 1.0 and Vector2(p.x - w.x, p.z - w.z).length() < 1.35:
				calls[i] = true
	var goal := float(stops[lift_to])
	if absf(lift_y - goal) > 0.001:
		# unterwegs: weich anfahren und bremsen
		var ease_ := clampf(minf(absf(lift_y - goal), absf(lift_y - float(stops[lift_at]))) * 1.6 + 0.12, 0.12, 1.0)
		lift_y = move_toward(lift_y, goal, LIFT_SPEED * ease_ * delta)
		if absf(lift_y - goal) <= 0.001:
			lift_y = goal
			lift_at = lift_to
			_stay = STAY
			_inside = 0.0
			rides += 1
			Sfx.play_at("click", cabin.global_position + Vector3(0, 1.5, 0), -4.0)
	else:
		lift_at = lift_to
		_stay -= delta
		_inside = _inside + delta if here else 0.0
		var next := lift_at
		if here and _inside > RIDE_AFTER and _stay <= 0.0:
			if lift_at + lift_dir < 0 or lift_at + lift_dir > 2:
				lift_dir = -lift_dir
			next = lift_at + lift_dir
		elif not here and not calls[lift_at]:
			for i in 3:
				if calls[i]:
					next = i
		var open_: bool = next == lift_at and (here or calls[lift_at] or _stay > 0.0)
		door = move_toward(door, 1.0 if open_ else 0.0, delta / DOOR_TIME)
		if next != lift_at and door <= 0.0:
			lift_dir = signi(next - lift_at)
			lift_to = next
	cabin.global_position.y = lift_y
	for i in _doors.size():
		var k := smoothstep(0.0, 1.0, door) if i == lift_at and lift_at == lift_to else 0.0
		for j in 2:
			var leaf: MeshInstance3D = _doors[i][j]
			leaf.position = (leaf.get_meta("shut") as Vector3) + _slide * float(leaf.get_meta("side")) * 0.54 * k
		(_doors[i][2] as CollisionShape3D).disabled = k > 0.6

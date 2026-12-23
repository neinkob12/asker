class_name CarWheel
extends Node3D
## Ein Rad, wie es gezeichnet wird (Auftrag 63): Nabe → Lenken → Drehen, jede Stufe ein eigener Knoten. Die Nabe sitzt fest am Auto, gedreht
## wird nur um die Achse des Rades. (Vorher hing das Netz am drehenden Physik-Rad und war darin um den Federweg nach oben geschoben:
## Diese Verschiebung drehte sich mit, die Räder liefen im Kreis um ihre Nabe.)
##
## Ab etwa 40 km/h springen Speichen je Bild so weit, dass sie zu stehen oder rückwärts zu laufen scheinen. Deshalb legt sich mit dem Tempo eine
## Scheibe davor, die die Farben der Felge im Umlauf mittelt (`blur_info`, aus dem Netz gerechnet, je Modell einmal), und die Speichen dahinter
## drehen nie schneller, als es der Bildabstand erlaubt. Für Autos des Spielers (`Vehicle`) und des Verkehrs (`TrafficBody`).

const BLUR_FROM := 11.0           # rad/s, ab hier verwischt die Felge (etwa 13 km/h)
const BLUR_FULL := 30.0           # ... und ist ganz verwischt (etwa 37 km/h)
const STEP_FROM := 0.20           # dasselbe nach dem Sprung je Bild, als Anteil des Abstands zweier Speichen
const STEP_FULL := 0.40
const STEP_MAX := 0.42            # so weit springen die Speichen höchstens (ab 0,5 sähe es rückwärts aus)
const RINGS := 24
const SPOKES := 90                # Winkelschritte beim Mitteln
const DISC_SEG := 28

static var _blur := {}

var radius := 0.3
var angle := 0.0                  # Drehwinkel im Bild (rad)
var blur := 0.0                   # 0 = Speichen, 1 = verwischt
var steer_node: Node3D
var spin_node: MeshInstance3D
var disc: MeshInstance3D
var _period := TAU / 5.0


## `w` = ein Eintrag aus `CarModels.parts(name)["wheels"]`.
func setup(w: Dictionary) -> void:
	radius = maxf(float(w["radius"]), 0.1)
	steer_node = Node3D.new()
	add_child(steer_node)
	spin_node = MeshInstance3D.new()
	spin_node.mesh = w["mesh"]
	steer_node.add_child(spin_node)
	var info := blur_info(w["mesh"], bool(w["left"]))
	_period = TAU / float(info["spokes"])
	disc = MeshInstance3D.new()
	disc.mesh = info["mesh"]
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.visible = false
	steer_node.add_child(disc)


## Verwischte Felgen aller Modelle beim Laden rechnen (rund 5 ms je Rad), nicht erst, wenn das erste Auto der Sorte auftaucht.
static func warm() -> void:
	for model: String in CarModels.NAMES:
		for w: Dictionary in CarModels.parts(model)["wheels"]:
			blur_info(w["mesh"], bool(w["left"]))


## Je Bild: `rate` = Drehtempo (rad/s, positiv = vorwärts), `steer` = Lenkwinkel (rad, positiv = links).
func turn(rate: float, delta: float, steer := 0.0) -> void:
	if steer_node.rotation.y != steer:
		steer_node.rotation.y = steer
	var fast := absf(rate)
	if fast > 0.0001:
		var step := minf(fast * delta, _period * STEP_MAX)
		angle = fposmod(angle + step * signf(rate), TAU)
		spin_node.basis = Basis(Vector3.RIGHT, -angle)
	var want := maxf(smoothstep(BLUR_FROM, BLUR_FULL, fast), smoothstep(STEP_FROM, STEP_FULL, fast * delta / _period))
	if want == blur:
		return
	blur = move_toward(blur, want, delta * 6.0)
	disc.visible = blur > 0.01
	if disc.visible:
		disc.set_instance_shader_parameter("amount", blur)


## Platter Reifen: das Rad wird flacher und steht weiter auf dem Boden (`flat` 1 = rund). Das Stauchen dreht sich nicht mit.
func squash(flat: float, wide := 1.0) -> void:
	steer_node.scale = Vector3(wide, flat, wide)
	steer_node.position.y = -radius * (1.0 - flat)


## Scheibe zum Netz eines Rades: mittlere Farbe je Ring (aus den nach außen zeigenden Flächen) und die Zahl der Speichen. {mesh, spokes}
static func blur_info(mesh: ArrayMesh, left: bool) -> Dictionary:
	var key := mesh.get_instance_id()
	if _blur.has(key):
		return _blur[key]
	var side := -1.0 if left else 1.0
	var r_max := 0.0
	var tris: Array = []                 # [a, b, c (Vector2: Ebene des Rades), tiefe a, b, c, Farbe]
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var cols := PackedColorArray()
		if arr[Mesh.ARRAY_COLOR] != null:
			cols = arr[Mesh.ARRAY_COLOR]
		var mat := mesh.surface_get_material(s) as BaseMaterial3D
		var base := mat.albedo_color if mat != null else Color.WHITE
		var linear := mat == null or not mat.vertex_color_is_srgb
		for k in range(0, idx.size(), 3):
			var a := vs[idx[k]]
			var b := vs[idx[k + 1]]
			var c := vs[idx[k + 2]]
			r_max = maxf(r_max, a.y)
			if (b - a).cross(c - a).x * side > 0.0:              # Godot: Vorderseite im Uhrzeigersinn, die Fläche zeigt also nach innen
				continue
			var col := cols[idx[k]] if not cols.is_empty() else Color.WHITE
			var lin := base.srgb_to_linear() * (col if linear else col.srgb_to_linear())
			tris.append([Vector2(a.z, a.y), Vector2(b.z, b.y), Vector2(c.z, c.y), a.x * side, b.x * side, c.x * side, lin])
	# Raster aus Ringen und Winkeln: je Punkt die äußerste Fläche
	var pts := PackedVector2Array()
	var depth := PackedFloat32Array()
	var seen := PackedColorArray()
	pts.resize(RINGS * SPOKES)
	depth.resize(pts.size())
	depth.fill(-INF)
	seen.resize(pts.size())
	seen.fill(Color(0.01, 0.01, 0.01))
	var rings := PackedFloat32Array()
	for i in RINGS:
		rings.append(r_max * (float(i) + 0.5) / RINGS)
		for k in SPOKES:
			pts[i * SPOKES + k] = Vector2.from_angle(TAU * k / SPOKES) * rings[i]
	for t: Array in tris:
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		var c: Vector2 = t[2]
		var area := (b - a).cross(c - a)
		if absf(area) < 1e-8:
			continue
		var far := sqrt(maxf(a.length_squared(), maxf(b.length_squared(), c.length_squared())))
		var near := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).length()
		near = minf(near, Geometry2D.get_closest_point_to_segment(Vector2.ZERO, b, c).length())
		near = minf(near, Geometry2D.get_closest_point_to_segment(Vector2.ZERO, c, a).length())
		var mid := (a + b + c).angle()
		var whole := Geometry2D.point_is_inside_triangle(Vector2.ZERO, a, b, c)
		if whole:
			near = 0.0
		var spread := maxf(absf(angle_difference(mid, a.angle())), maxf(absf(angle_difference(mid, b.angle())), absf(angle_difference(mid, c.angle()))))
		var k0 := floori((mid - spread) / TAU * SPOKES) if not whole else 0
		var k1 := ceili((mid + spread) / TAU * SPOKES) if not whole else SPOKES - 1
		for i in range(maxi(floori(near / r_max * RINGS - 0.5), 0), mini(ceili(far / r_max * RINGS), RINGS)):
			for k in range(k0, k1 + 1):
				var n := i * SPOKES + posmod(k, SPOKES)
				var p := pts[n]
				var u := (b - p).cross(c - p) / area
				var v := (c - p).cross(a - p) / area
				if u < -0.001 or v < -0.001 or u + v > 1.001:
					continue
				var d: float = t[3] * u + t[4] * v + t[5] * (1.0 - u - v)
				if d > depth[n]:
					depth[n] = d
					seen[n] = t[6]
	# Mittel je Ring; die Zahl der Speichen steckt im stärksten Umlaufmuster auf halber Höhe der Felge
	var avg := PackedColorArray()
	var rim_i := 0                       # letzter Ring der Felge: außen kommt nur noch dunkler Gummi
	var face := 0.0
	for i in RINGS:
		var sum := Color(0, 0, 0)
		for k in SPOKES:
			sum += seen[i * SPOKES + k]
		sum = sum / float(SPOKES)
		avg.append(Color(sum.r, sum.g, sum.b))
		if sum.get_luminance() > 0.05:
			rim_i = i
	for i in rim_i + 1:
		for k in SPOKES:
			face = maxf(face, depth[i * SPOKES + k])
	var best := 5
	var best_p := 0.0
	for n in range(4, 16):
		var power := 0.0
		for i in range(int(rim_i * 0.4), int(rim_i * 0.8)):
			var f := Vector2.ZERO
			for k in SPOKES:
				f += Vector2.from_angle(TAU * k * n / SPOKES) * seen[i * SPOKES + k].get_luminance()
			power += f.length()
		if power > best_p * 1.05:
			best_p = power
			best = n
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := (face + 0.003) * side
	var rows := rim_i + 1
	for i in rows + 1:                   # Ringe von der Mitte bis zum Felgenhorn
		var rad := r_max * float(i) / RINGS
		var c := avg[clampi(i, 0, rows - 1)] if i == 0 or i == rows else avg[i - 1].lerp(avg[i], 0.5)
		c.a = 1.0 if i < rows else 0.0
		for k in DISC_SEG + 1:
			var dir := Vector2.from_angle(TAU * k / DISC_SEG)
			st.set_color(c)
			st.set_normal(Vector3(side, 0, 0))
			st.set_uv(Vector2(float(k) / DISC_SEG, float(i) / rows))
			st.add_vertex(Vector3(x, dir.y * rad, dir.x * rad))
	for i in rows:
		for k in DISC_SEG:
			var q := i * (DISC_SEG + 1) + k
			var e := q + DISC_SEG + 1
			var order := [q, e, q + 1, q + 1, e, e + 1] if side > 0.0 else [q, q + 1, e, q + 1, e + 1, e]
			for o: int in order:
				st.add_index(o)
	st.set_material(blur_material())
	var out := {"mesh": st.commit(), "spokes": best}
	_blur[key] = out
	return out


static var _mat: ShaderMaterial
static func blur_material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = Mats.shader("felge")
	return _mat

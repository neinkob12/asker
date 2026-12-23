class_name TillDrawer
extends Node3D
## Die Geldlade der Ladenkasse beim Überfall: springt zur Bedienseite (−Z) auf, darin liegen die Bündel, die der Verkäufer herausholt.
## Die Kasse selbst ist mit dem Raum verschweißt; die Lade steht vor ihrer festen Front, dahinter eine dunkle Öffnung.
## Ursprung wie beim Modell `kasse` (Unterkante auf der Platte).

const OUT := 0.235                     # so weit springt sie auf
const FRONT := -0.2295                 # davor steht das Schloss der Kasse nicht mehr heraus
const FLOOR := 0.026
const LANES := [-0.120, -0.040, 0.040, 0.120]

var tray := Node3D.new()
var open_t := -1.0
static var _mesh: ArrayMesh
static var _hole: ArrayMesh


static func create(kind: String) -> TillDrawer:
	var d := TillDrawer.new()
	d.name = "Geldlade"
	if _mesh == null:
		_build()
	var hole := MeshInstance3D.new()
	hole.mesh = _hole
	d.add_child(hole)
	d.add_child(d.tray)
	var m := MeshInstance3D.new()
	m.mesh = _mesh
	d.tray.add_child(m)
	if kind == "kasse_alt":
		d.scale.x = 0.98
	for v: MeshInstance3D in [hole, m]:
		v.layers |= RoomKit.LAYER
	d.visible = false
	return d


func open() -> void:
	if open_t < 0.0:
		open_t = 0.0
		visible = true


func shut() -> void:
	visible = false
	open_t = -1.0


## Platz des Scheins `i` in der Lade (liegend, lange Seite nach hinten), im Raum der Lade.
static func slot(i: int) -> Transform3D:
	var lane := [1, 2, 0, 3][i % 4] as int
	return Transform3D(Basis.IDENTITY, Vector3(LANES[lane], FLOOR + 0.006 + 0.0035 * floorf(i / 4.0), FRONT + 0.090))


func _process(delta: float) -> void:
	if open_t < 0.0:
		return
	open_t = minf(open_t + delta, 0.6)
	# springt auf und federt am Anschlag einmal nach
	var x := 1.0 - exp(-open_t * 16.0) * cos(open_t * 19.0)
	tray.position.z = -OUT * minf(x, 1.012)


static func _build() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grey := Color(0.44, 0.46, 0.48)
	var dark := Color(0.13, 0.135, 0.145)
	var box := func(size: Vector3, at: Vector3, col: Color) -> void: ClerkProps._box(st, size, at, col)
	box.call(Vector3(0.388, 0.080, 0.010), Vector3(0, 0.055, FRONT - 0.005), grey)
	box.call(Vector3(0.16, 0.012, 0.010), Vector3(0, 0.082, FRONT - 0.014), Color(0.3, 0.31, 0.33))
	box.call(Vector3(0.366, 0.006, OUT + 0.02), Vector3(0, FLOOR - 0.003, FRONT + (OUT + 0.02) * 0.5), dark)
	for x: float in [-0.180, -0.080, 0.0, 0.080, 0.180]:
		var wall := absf(x) > 0.15
		box.call(Vector3(0.006, 0.050 if wall else 0.034, OUT + 0.02), Vector3(x, FLOOR + (0.025 if wall else 0.017), FRONT + (OUT + 0.02) * 0.5), dark)
	box.call(Vector3(0.360, 0.034, 0.005), Vector3(0, FLOOR + 0.017, FRONT + 0.170), dark)
	for i in 4:                                              # Münzfächer dahinter
		var col := [Color(0.80, 0.68, 0.36), Color(0.72, 0.72, 0.70), Color(0.62, 0.38, 0.24), Color(0.78, 0.66, 0.34)][i] as Color
		box.call(Vector3(0.066, 0.016, 0.05), Vector3(LANES[i], FLOOR + 0.008, FRONT + 0.205), col.darkened(0.12))
	st.generate_normals()
	st.set_material(ClerkProps._material(false))
	_mesh = st.commit()
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ClerkProps._box(st, Vector3(0.372, 0.066, 0.0006), Vector3(0, 0.055, FRONT + 0.0004), Color(0.02, 0.02, 0.022))
	st.generate_normals()
	st.set_material(ClerkProps._material(false))
	_hole = st.commit()

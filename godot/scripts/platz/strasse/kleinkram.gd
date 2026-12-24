class_name PlatzKleinkram
extends Node3D
## Laub, Unkraut, Kippen, Aufkleber und Plakate am Vorzeige-Platz (Auftrag 68, tools/platz/build_kleinkram.py): nur Bild, keine Kollision.

const DATA := "res://data/platz_kleinkram.bin"
const REACH := {"laub": 62.0, "klein": 34.0, "kleb": 80.0, "seil": 130.0}       # m: Sichtweite je Art, bei Stufe „mittel“ die Hälfte
const HALF_CELL := 14.2                                             # m: von der Mitte einer Zelle bis zur Ecke

var game: Node
var mats := {}
var _task := -1
var _meshes: Array = []
var _built := false
var _quality := -1


func setup(g: Node) -> void:
	game = g


func apply(on: bool) -> void:
	visible = on
	if on and not _built and _task == -1:
		_task = PoolWait.add(PlatzFronten._build.bind(DATA, _meshes), "Platz: Kleinkram")
	if on and _quality != PlatzLook.quality:
		_quality = PlatzLook.quality
		_ranges()


func finish() -> void:
	if _task != -1:
		PoolWait.done(_task)
		_task = -1
		PlatzFronten.step(_meshes, INF)
		_place()


func _place() -> void:
	var picture: Texture2D = load("res://assets/platz/strasse/kleinkram.webp")
	for kind: String in REACH:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/platz/kleinkram.gdshader")
		m.set_shader_parameter("bild", picture)
		mats[kind] = m
	for d: Array in _meshes:
		var mi := MeshInstance3D.new()
		mi.name = d[0]
		mi.mesh = d[2]
		mi.position = d[1]
		mi.material_override = mats[String(d[0]).split("_")[0]]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_meshes.clear()
	_built = true
	_ranges()


## Der Shader lässt alles weich auslaufen, die Sichtweite des Netzes liegt dahinter: So springt nichts.
func _ranges() -> void:
	var k := 1.0 if PlatzLook.quality > 1 else 0.5
	for kind: String in mats:
		(mats[kind] as ShaderMaterial).set_shader_parameter("weit", float(REACH[kind]) * k)
	for n in get_children():
		(n as MeshInstance3D).visibility_range_end = float(REACH[String(n.name).split("_")[0]]) * k + HALF_CELL


func tick(_delta: float) -> void:
	if _task != -1 and WorkerThreadPool.is_task_completed(_task) and PlatzFronten.step(_meshes):
		finish()


func check() -> Array[String]:
	finish()
	var out: Array[String] = []
	if get_child_count() < 100:
		out.append("Kleinkram: nur %d Netze" % get_child_count())
	return out


func _exit_tree() -> void:
	if _task != -1:
		PoolWait.done(_task)
		_task = -1

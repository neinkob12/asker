class_name PlatzWaende
extends Node3D
## Was an den kahlen Wänden am Vorzeige-Platz hängt (Auftrag 68, tools/platz/build_waende.py): verblasste Werbung, Efeu, Rohre, Kabel, Lüfter,
## Klimageräte. Nur Bild, keine Kollision (alles hängt höchstens 25 cm vor der Wand oder über Kopf).

const DATA := "res://data/platz_waende"
const ART := "res://assets/platz/strasse/"
const SEE := {"rohr": 80.0, "bild": 170.0, "efeu": 110.0}       # m Sichtweite je Art

var _task := -1
var _fresh: Array = []
var _built := false


func setup(_g: Node) -> void:
	pass


func apply(on: bool) -> void:
	visible = on
	if on and not _built and _task == -1:
		_task = PoolWait.add(PlatzMoebel._read.bind(_fresh, DATA + ".bin"), "Platz: Wände")


func finish() -> void:
	if _task != -1:
		PoolWait.done(_task)
		_task = -1
		PlatzFronten.step(_fresh, INF)
		_place()


func _place() -> void:
	_built = true
	var small: Texture2D = load(ART + "waende.webp")
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/platz/wandbild.gdshader")
	paint.set_shader_parameter("werbung", load(ART + "waende_bild.webp"))
	paint.set_shader_parameter("klein", small)
	var leaf := ShaderMaterial.new()
	leaf.shader = load("res://shaders/platz/kleinkram.gdshader")
	leaf.set_shader_parameter("bild", small)
	leaf.set_shader_parameter("weit", float(SEE["efeu"]))
	var mats := {"rohr": PlatzMoebel.material(), "bild": paint, "efeu": leaf}
	for d: Array in _fresh:
		var kind := String(d[0]).split("_")[0]
		var mi := MeshInstance3D.new()
		mi.name = d[0]
		mi.mesh = d[2]
		mi.position = d[1]
		mi.material_override = mats[kind]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind == "efeu" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # Rohre und Kabel sind zu dünn, um den Preis wert zu sein
		mi.visibility_range_end = SEE[kind]
		add_child(mi)
	_fresh.clear()


## Die Geräte stehen als Netz in platz_moebel.bin; das lädt `PlatzMoebel`.
func _hang() -> void:
	for e: Array in JSON.parse_string(FileAccess.get_file_as_string(DATA + ".json")):
		var mi := MeshInstance3D.new()
		mi.name = "Geraet"
		mi.mesh = PlatzMoebel.meshes[e[0]]
		mi.material_override = PlatzMoebel.material()
		mi.position = Vector3(e[1], e[2], e[3])
		mi.rotation.y = e[4]
		mi.visibility_range_end = SEE["rohr"]
		add_child(mi)


func tick(_delta: float) -> void:
	if _task != -1 and WorkerThreadPool.is_task_completed(_task) and PlatzFronten.step(_fresh):
		finish()
	if _built and not PlatzMoebel.meshes.is_empty() and get_node_or_null("Geraet") == null:
		_hang()


func check() -> Array[String]:
	finish()
	tick(0.0)
	var out: Array[String] = []
	if get_child_count() < 40:
		out.append("Wände: nur %d Stücke" % get_child_count())
	return out


func _exit_tree() -> void:
	if _task != -1:
		PoolWait.done(_task)
		_task = -1

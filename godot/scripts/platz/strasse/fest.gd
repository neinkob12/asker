class_name PlatzFest
extends Node
## Poller, Anlehnbügel, Bänke und Leitkegel am Vorzeige-Platz mit neuer Form (Auftrag 68, tools/platz/build_moebel.py, Netze `fest_*`).
## Getauscht wird nur das Netz in den MultiMeshes der Welt (`Props/<Art>_<Zelle>`) und in `PhysProps`: Kollision, Knick und Abriss
## (`ObstaclePoles`) lesen das Netz dort und zerschneiden damit von selbst das neue. Das Feld der Karte steckt dafür im Alpha der Eckfarbe
## (`moebel.gdshader`), die Maße sind die alten. Beim Ausschalten kommen die alten Netze zurück.

const KINDS := {"bollard": "fest_bollard", "bikestand": "fest_bikestand", "bench": "fest_bench"}
const NEAR_PROPS := 0.5                    # s zwischen zwei Blicken auf neue Zellen

var game: Node
var stats := {"cells": 0, "pieces": 0, "cones": 0}
var _on := false
var _ready := false
var _swapped := {}                         # MultiMesh -> altes Netz
var _cone_old: Mesh
var _benches: MeshInstance3D
var _bench_nodes: Array[MeshInstance3D] = []
var _poles: ObstaclePoles
var _task := -1
var _cuts := {}
var _t := 0.0


func setup(g: Node) -> void:
	game = g


func apply(on: bool) -> void:
	_on = on
	_t = 0.0
	if not on:
		_undo()
	elif _ready:
		_dress()                               # gleich, nicht erst im nächsten Bild: Sonst springt es beim Umschalten


func tick(delta: float) -> void:
	if not _on or not PlatzMoebel.meshes.has("fest_bollard"):
		return
	if not _ready:
		_ready = true
		for k: String in PlatzMoebel.meshes:
			if k.begins_with("fest_"):
				var m := PlatzMoebel.meshes[k] as ArrayMesh
				m.surface_set_material(0, PlatzMoebel.material())
				m.set_meta("platz", true)
		_warm()
	if _task != -1 and WorkerThreadPool.is_task_completed(_task):
		_collect()
	_t -= delta
	if _t > 0.0:
		return
	_t = NEAR_PROPS
	_dress()


func _dress() -> void:
	var world: Node = game.get("world")
	_dress_cells(world.get_node_or_null("Props"))
	_dress_benches(world.get_node_or_null("Platz/benches") as MeshInstance3D)
	_dress_cones(game.get("physprops") as PhysProps)


## Die Bruchstücke gleich im Hintergrund rechnen: Erst beim Aufprall wären es je Art bis zu 0,2 s in einem Bild.
func _warm() -> void:
	var sys: Node = (game.get("systems") as Dictionary).get("obstacles")
	_poles = sys.get("masts") as ObstaclePoles if sys != null else null
	if _poles == null:
		return
	WreckMesh.torn_material()                  # entsteht beim ersten Zugriff, der soll nicht im Hilfsfaden liegen
	var jobs := {}
	for k: String in KINDS:
		jobs[k] = PlatzMoebel.meshes[KINDS[k]]
	_task = PoolWait.add(_cut_all.bind(jobs, _cuts), "Platz: Bruchstücke")


static func _cut_all(jobs: Dictionary, out: Dictionary) -> void:
	for k: String in jobs:
		out[k + "|platz"] = ObstaclePoles._cut(k, jobs[k])


func _collect() -> void:
	PoolWait.done(_task)
	_task = -1
	if is_instance_valid(_poles):
		_poles._parts.merge(_cuts)             # was ein früher Aufprall schon gerechnet hat, bleibt


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task != -1:
		PoolWait.on_delete(_task)


func _dress_cells(props: Node) -> void:
	if props == null:
		return
	for n in props.get_children():
		var mmi := n as MultiMeshInstance3D
		if mmi == null or _swapped.has(mmi.multimesh):
			continue
		var bits := String(mmi.name).split("_")
		if bits.size() != 3 or not KINDS.has(bits[0]):
			continue
		var mm := mmi.multimesh
		var count := 0
		for i in mm.instance_count:
			count += int(PlatzMoebel._flat(mm.get_instance_transform(i).origin) < PlatzMoebel.REACH)
		if count == 0:
			continue
		_swapped[mm] = mm.mesh
		mm.mesh = PlatzMoebel.meshes[KINDS[bits[0]]]
		stats["cells"] += 1
		stats["pieces"] += mm.instance_count


func _dress_benches(old: MeshInstance3D) -> void:
	if old == null or _benches != null:
		return
	_benches = old
	old.layers = 0
	if not _bench_nodes.is_empty():
		for n in _bench_nodes:
			n.visible = true
		return
	for i in 10:
		var m: Mesh = PlatzMoebel.meshes["fest_platzbank%d" % i]
		var mi := MeshInstance3D.new()
		mi.name = "Platzbank%d" % i
		mi.mesh = m
		mi.position = m.get_meta("at")
		mi.visibility_range_end = old.visibility_range_end
		add_child(mi)
		_bench_nodes.append(mi)


func _dress_cones(props: PhysProps) -> void:
	if props == null or not props.has_model("cone"):
		return
	var fresh: Mesh = PlatzMoebel.meshes["fest_cone"]
	if _cone_old == null:
		_cone_old = props._meshes["cone"]["mesh"]
		props._meshes["cone"]["mesh"] = fresh
	for b in props.get_children():
		if b is PhysProps.PropBody and (b as PhysProps.PropBody).kind == "cone":
			for c in b.get_children():
				var mi := c as MeshInstance3D
				if mi != null and mi.mesh == _cone_old:
					mi.mesh = fresh
					stats["cones"] += 1


func _undo() -> void:
	for mm: MultiMesh in _swapped:
		mm.mesh = _swapped[mm]
	_swapped.clear()
	for n in _bench_nodes:
		n.visible = false
	if _benches != null and is_instance_valid(_benches):
		_benches.layers = 1
	_benches = null
	var props := game.get("physprops") as PhysProps
	if _cone_old != null and props != null:
		var fresh: Mesh = props._meshes["cone"]["mesh"]
		props._meshes["cone"]["mesh"] = _cone_old
		for b in props.get_children():
			if b is PhysProps.PropBody and (b as PhysProps.PropBody).kind == "cone":
				for c in b.get_children():
					if c is MeshInstance3D and (c as MeshInstance3D).mesh == fresh:
						(c as MeshInstance3D).mesh = _cone_old
	_cone_old = null
	stats["cells"] = 0
	stats["pieces"] = 0


func check() -> Array[String]:
	var out: Array[String] = []
	if not _on:
		return out
	_t = 0.0
	tick(0.0)
	if not _ready:
		return ["Fest: neue Netze fehlen (build_moebel.py)"] as Array[String]
	if _task != -1:
		_collect()
	if _poles != null and _cuts.size() != KINDS.size():
		out.append("Fest: Bruchstücke fehlen (%s)" % [_cuts.keys()])
	if int(stats["cells"]) == 0 or _bench_nodes.size() != 10:
		out.append("Fest: nichts getauscht (%s)" % stats)
	for mm: MultiMesh in _swapped:
		var a := (_swapped[mm] as Mesh).get_aabb()
		var b := mm.mesh.get_aabb()
		if (a.position - b.position).length() > 0.02 or (a.size - b.size).length() > 0.02:
			out.append("Fest: Maße weichen ab, alt %s neu %s" % [a, b])
	return out

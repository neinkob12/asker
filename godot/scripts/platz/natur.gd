extends Node3D
## Vorzeige-Platz, Teil „Natur und Fahrzeuge“ (Auftrag 68, docs/platz/natur.md): neue Bäume, Hecken, Autos, Zweiräder. Schaltet nur die Anzeige um;
## Kollision, Hindernisse und Wegenetz bleiben die alten.

const Transit := preload("res://scripts/life/transit/transit_models.gd")
const FINE_RANGE := {2: 15.0, 1: 7.0}       # bis hier steht das feine Auto, dazu kommt der Radius der Zelle

var trees: Node3D
var bikes: RadPark
var moving: AutoFein
var cars: Array[Dictionary] = []            # {fine, near: MultiMeshInstance3D, reach}


func setup(sys: Node) -> void:
	var world: Node = sys.game.world
	trees = Node3D.new()
	trees.name = "Baeume"
	add_child(trees)
	var n := 0
	for t: Dictionary in world.placement["trees"]:
		if not BaumLook.replaces(t):
			continue
		var kinds: Array = BaumLook.KINDS[int(t["variant"])]
		var node := BaumLook.tree(kinds[n % kinds.size()], float(t["height"]))
		node.position = Vector3(t["x"], WorldBuilder.CURB, -float(t["y"]))
		node.rotation.y = float(t["yaw"])
		trees.add_child(node)
		n += 1
	for model: String in CarModels.NAMES:
		AutoLook.furnish(model)
	_park(world)
	moving = AutoFein.new()
	moving.name = "Fahrende"
	add_child(moving)
	var finds: Node = (sys.game.systems as Dictionary).get("finds")
	if finds != null and finds.get("chunks") != null:
		bikes = RadPark.new()
		bikes.name = "Raeder"
		add_child(bikes)
		bikes.setup(finds.get("chunks"))


## Folgt der Kamera, damit auch Bilder und Filme ohne Spieler stimmen.
func tick(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if bikes != null and cam != null:
		bikes.tick(delta, cam.global_position)


## Feine Fassung der geparkten Autos am Platz: je Sammelbild der nahen Stufe ein zweites mit denselben Plätzen. Es steht in derselben Liste
## (`mmis`), deshalb nehmen Losfahren, Wegstoßen und platte Reifen es von selbst mit.
func _park(world: Node) -> void:
	var seen := {}
	for body: StaticBody3D in world.parked:
		var info: Dictionary = body.get_meta("parked_car")
		if not AutoLook.has(info["model"]):
			continue
		var near: MultiMeshInstance3D = info["mmis"][0]
		if not seen.has(near):
			seen[near] = {"near": near, "bodies": [], "inside": false}
		(seen[near]["bodies"] as Array).append(body)
		seen[near]["inside"] = seen[near]["inside"] or BaumLook.in_place(body.global_position)
	for near: MultiMeshInstance3D in seen:
		if not seen[near]["inside"]:
			continue
		var fine := MultiMeshInstance3D.new()
		fine.name = "Fein_%d" % cars.size()
		var old := near.multimesh
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = old.use_custom_data
		mm.use_colors = old.use_colors
		mm.mesh = AutoLook.mesh(((seen[near]["bodies"][0] as Node).get_meta("parked_car") as Dictionary)["model"])
		mm.instance_count = old.instance_count
		for i in old.instance_count:
			mm.set_instance_transform(i, old.get_instance_transform(i))
			if old.use_custom_data:
				mm.set_instance_custom_data(i, old.get_instance_custom_data(i))
			if old.use_colors:
				mm.set_instance_color(i, old.get_instance_color(i))
		fine.multimesh = mm
		fine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF              # Schatten wirft weiter die grobe Stufe
		fine.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		fine.visibility_range_end_margin = 4.0
		add_child(fine)
		var box := AABB((seen[near]["bodies"][0] as Node3D).global_position, Vector3.ZERO)
		for b: Node3D in seen[near]["bodies"]:
			box = box.expand(b.global_position)
			(b.get_meta("parked_car")["mmis"] as Array).append(fine)
		cars.append({"fine": fine, "near": near, "reach": box.size.length() * 0.5})


func apply(on: bool) -> void:
	trees.visible = on
	for old in get_tree().get_nodes_in_group("platz_alte_baeume"):
		(old as Node3D).visible = not on
	if on:
		for t: Node3D in trees.get_children():
			BaumLook.set_ranges(t, PlatzLook.quality)
	if bikes != null:
		bikes.apply(on)
	AutoLook.glaze(Transit.glass(), on)
	moving.apply(on)
	for c in cars:
		var fine: MultiMeshInstance3D = c["fine"]
		var near: MultiMeshInstance3D = c["near"]
		var far: float = float(FINE_RANGE.get(PlatzLook.quality, 0.0)) + float(c["reach"])
		fine.visible = on
		fine.visibility_range_end = far
		near.visibility_range_begin = far if on else 0.0
		near.visibility_range_begin_margin = 4.0 if on else 0.0


func check() -> Array[String]:
	var bad: Array[String] = []
	if trees.get_child_count() < 30:
		bad.append("nur %d neue Bäume am Platz" % trees.get_child_count())
	if cars.is_empty():
		bad.append("keine feinen Autos am Platz")
	for c in cars:
		if (c["fine"] as MultiMeshInstance3D).multimesh.instance_count != (c["near"] as MultiMeshInstance3D).multimesh.instance_count:
			bad.append("feines Auto-Sammelbild passt nicht zum nahen")
	return bad

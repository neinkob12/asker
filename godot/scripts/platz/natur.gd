extends Node3D
## Vorzeige-Platz, Teil „Natur und Fahrzeuge“ (Auftrag 68, docs/platz/natur.md): neue Bäume, Hecken, Autos, Zweiräder. Schaltet nur die Anzeige um;
## Kollision, Hindernisse und Wegenetz bleiben die alten.

var trees: Node3D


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


func apply(on: bool) -> void:
	trees.visible = on
	for old in get_tree().get_nodes_in_group("platz_alte_baeume"):
		(old as Node3D).visible = not on
	if on:
		for t: Node3D in trees.get_children():
			BaumLook.set_ranges(t, PlatzLook.quality)


func check() -> Array[String]:
	var bad: Array[String] = []
	if trees.get_child_count() < 30:
		bad.append("nur %d neue Bäume am Platz" % trees.get_child_count())
	return bad

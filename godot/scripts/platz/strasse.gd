extends Node
## Vorzeige-Platz, Teil „Straße und Häuser“ (Auftrag 68, docs/platz/strasse.md): hält die Stücke zusammen, jedes in einer eigenen Datei unter
## scripts/platz/strasse/ mit `setup(game)`, `apply(on)`, `tick(delta)` und `check()`.

const PIECES := ["res://scripts/platz/strasse/fronten.gd", "res://scripts/platz/strasse/kleinkram.gd", "res://scripts/platz/strasse/moebel.gd",
		"res://scripts/platz/strasse/waende.gd", "res://scripts/platz/strasse/fest.gd"]

var pieces: Array[Node] = []


func setup(sys: Node) -> void:
	for path: String in PIECES:
		var node: Node = (load(path) as GDScript).new()
		node.name = path.get_file().get_basename().capitalize()
		add_child(node)
		pieces.append(node)
		node.call("setup", sys.game)


func apply(on: bool) -> void:
	for n in pieces:
		n.call("apply", on)


func tick(delta: float) -> void:
	for n in pieces:
		n.call("tick", delta)


func check() -> Array[String]:
	var out: Array[String] = []
	for n in pieces:
		out.append_array(n.call("check"))
	if Fassaden.current != null:
		var edges := Fassaden.current.edges_ok()
		if edges != "":
			out.append(edges)
	return out

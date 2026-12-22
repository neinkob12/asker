class_name HomeSpot
extends StaticBody3D
## Ein Ding in der Wohnung, das E benutzt (Bett, Schrank, Dusche …; Auftrag 56, Strang `wohnung`). Form auf Ebene 1: Man kann es ansehen
## und stößt daran. Hinweis und Wirkung kommen vom System.

var hint_fn := Callable()       # `() -> String`; leer = gerade nicht benutzbar
var use_fn := Callable()        # `(player)`


static func make(parent: Node3D, spot_name: String, size: Vector3, pos: Vector3, hint: Callable, use: Callable) -> HomeSpot:
	var s := HomeSpot.new()
	s.name = spot_name
	s.collision_layer = 1
	s.collision_mask = 0
	s.hint_fn = hint
	s.use_fn = use
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	s.add_child(cs)
	s.position = pos
	parent.add_child(s)
	return s


func interact_hint(_player: Node) -> String:
	return String(hint_fn.call()) if hint_fn.is_valid() else ""


func interact(player: Node) -> void:
	if use_fn.is_valid():
		use_fn.call(player)

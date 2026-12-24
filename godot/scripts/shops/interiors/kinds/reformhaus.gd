class_name RoomReformhaus
extends RefCounted
## Platzhalter


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	return RoomKleidung.build(root, title, rng, accent)

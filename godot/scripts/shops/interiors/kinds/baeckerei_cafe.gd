class_name RoomBaeckereiCafe
extends RefCounted
## Bäckerei mit Café-Bereich (Auftrag 64, nach Grundriss seit Auftrag 67): wie die Bäckerei (`RoomBaeckerei.arrange`), dazu die Kaffeebar mit Siebträger,
## gepolsterte Bänke mit Tischen, die leuchtende Ähre und Holzlatten an der Decke. Warenfächer: Käsebrötchen, Laugenbrezel, Butterkuchen, Kaffee.

const AMBER := Color(0.96, 0.64, 0.2)


## Leuchtende Ähre an der Wand (Zeichen des Hauses, erfunden).
static func _ear(b: RoomBatch, pos: Vector3, s: float) -> void:
	b.push(pos, 0.0)
	b.box(Vector3(0.018, s * 1.15, 0.018), Vector3(0, s * 0.42, 0.02), AMBER, 1.6, false)
	for i in 5:
		for k: float in [-1.0, 1.0]:
			b.push(Vector3(k * 0.045 * s * 2.0, s * (0.28 + 0.16 * i), 0.02), 0.0, 0.0)
			b.sphere(0.05 * s * 1.6, Vector3.ZERO, AMBER, Vector3(0.55, 1.15, 0.3), 1.5, 7, 4)
			b.pop()
	b.sphere(0.05 * s * 1.6, Vector3(0, s * 1.1, 0.02), AMBER, Vector3(0.5, 1.3, 0.3), 1.5, 7, 4)
	b.pop()


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	return RoomBaeckerei.arrange(RoomLayout.new(root, rng, 0.5, Vector3(9.0, 7.6, ShopBalance.ROOM_HEIGHT)), title, accent, true)

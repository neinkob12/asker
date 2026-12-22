class_name WorldArea
extends RefCounted
## Die Kartenfläche (Auftrag 56): ein Rechteck in Godot-Koordinaten, x nach Osten, z nach Süden. Der Ursprung ist der Chlodwigplatz.
## Dieselben Zahlen stehen in `tools/kiez_data.py` (AREA, dort mit y nach Norden) und in `data/placement.json` (`area`);
## `tools/check_map.gd` prüft, dass alle übereinstimmen. Wer wissen will, ob ein Punkt auf der Karte liegt, fragt hier.

const RECT := Rect2(-660.0, -440.0, 1320.0, 770.0)
## Weiter weg als das liegt nichts mehr von der Karte, sondern ein Innenraum (Läden stehen bei x = 3000, `shop_balance.gd`).
const FAR := 1000.0


## Liegt der Punkt auf der Karte, mindestens `margin` Meter vom Rand?
static func has(p: Vector3, margin := 0.0) -> bool:
	return p.x >= RECT.position.x + margin and p.x <= RECT.end.x - margin and p.z >= RECT.position.y + margin and p.z <= RECT.end.y - margin


## Der nächste Punkt auf der Karte (Höhe bleibt).
static func clamped(p: Vector3, margin := 0.0) -> Vector3:
	return Vector3(clampf(p.x, RECT.position.x + margin, RECT.end.x - margin), p.y, clampf(p.z, RECT.position.y + margin, RECT.end.y - margin))


## Abstand zum Kartenrand (innen positiv).
static func rim_distance(p: Vector3) -> float:
	return minf(minf(p.x - RECT.position.x, RECT.end.x - p.x), minf(p.z - RECT.position.y, RECT.end.y - p.z))


## Ist der Punkt ein Innenraum weit abseits der Karte?
static func is_indoors(p: Vector3) -> bool:
	return absf(p.x) > FAR or absf(p.z) > FAR


## Zufälliger Punkt auf der Karte (für Stichproben in Prüfskripten).
static func random_point(rng: RandomNumberGenerator, margin := 5.0) -> Vector3:
	return Vector3(rng.randf_range(RECT.position.x + margin, RECT.end.x - margin), 0.0, rng.randf_range(RECT.position.y + margin, RECT.end.y - margin))

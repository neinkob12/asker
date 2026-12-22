class_name MapMath
extends RefCounted
## Reine Rechnungen für Karte und Bildrand-Pfeile (Auftrag 54, Gerüst). Kein Knoten, kein Bild: Das Prüfskript kann sie mit
## Zahlen prüfen.
##
## Das Kartenbild (`assets/ui/kiez_map.png`, gebaut von `tools/build_map.py`) zeigt die ganze Kartenfläche (`WorldArea.RECT`), Norden oben.
## Bildpunkt:  px = (x + 660) * IMAGE_PER_METER,  py = (z + 440) * IMAGE_PER_METER   (Godot-x nach Osten, Godot-z nach Süden).

const AREA := WorldArea.RECT
const IMAGE_PER_METER := 2.4
const IMAGE_SIZE := Vector2(AREA.size.x * IMAGE_PER_METER, AREA.size.y * IMAGE_PER_METER)     # 3168 × 1848


## Weltpunkt (x, z) -> Bildpunkt im Kartenbild.
static func world_to_image(x: float, z: float) -> Vector2:
	return Vector2((x - AREA.position.x) * IMAGE_PER_METER, (z - AREA.position.y) * IMAGE_PER_METER)


## Bildpunkt -> Weltpunkt (x, z).
static func image_to_world(p: Vector2) -> Vector2:
	return Vector2(p.x / IMAGE_PER_METER + AREA.position.x, p.y / IMAGE_PER_METER + AREA.position.y)


## Wohin der Spieler schaut, als Vektor in der Karte (x, z): Yaw 0 schaut nach -z (Norden).
static func forward(yaw: float) -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


## Ein Weltpunkt auf der drehenden Minikarte (Blickrichtung zeigt nach oben). `center` ist der Mittelpunkt der Anzeige,
## `px_per_m` die Bildschirmpixel je Meter. Ein Punkt genau vor dem Spieler liegt senkrecht über `center`.
static func to_view(world: Vector3, player: Vector3, yaw: float, px_per_m: float, center: Vector2) -> Vector2:
	var d := Vector2(world.x - player.x, world.z - player.z)
	var f := forward(yaw)
	var r := Vector2(-f.y, f.x)               # rechts vom Blick
	return center + Vector2(d.dot(r), -d.dot(f)) * px_per_m


## Winkel, mit dem das Kartenbild gedreht werden muss, damit die Blickrichtung oben liegt (für `draw_set_transform`).
static func map_rotation(yaw: float) -> float:
	return yaw


## Richtung auf dem Bildschirm (x rechts, y unten) von der Blickrichtung `yaw` aus zum Ziel. Gerade vor dem Spieler (0, -1).
static func screen_dir(player: Vector3, yaw: float, target: Vector3) -> Vector2:
	return to_view(target, player, yaw, 1.0, Vector2.ZERO)


## Schnittpunkt des Strahls von der Mitte des Rechtecks `size` in Richtung `dir` mit dem um `margin` verkleinerten Rand.
static func edge_point(size: Vector2, margin: float, dir: Vector2) -> Vector2:
	var c := size * 0.5
	if dir.length() < 0.0001:
		return Vector2(c.x, margin)
	var half := c - Vector2(margin, margin)
	var t := INF
	if absf(dir.x) > 0.0001:
		t = minf(t, half.x / absf(dir.x))
	if absf(dir.y) > 0.0001:
		t = minf(t, half.y / absf(dir.y))
	return c + dir * t


## Punkt auf einer Ellipse um die Bildmitte in Richtung `dir`: Dort laufen die Richtungspfeile (Auftrag 56). So bleiben sie im Blick und
## kommen den Anzeigen in den Ecken nicht nahe.
static func ring_point(size: Vector2, dir: Vector2) -> Vector2:
	var d := dir.normalized() if dir.length() > 0.0001 else Vector2.UP
	return size * 0.5 + Vector2(d.x * size.x * 0.27, d.y * size.y * 0.3)


## Entfernung in Metern als Text: "42 m", ab 1000 m "1,2 km".
static func distance_text(meters: float) -> String:
	if meters >= 1000.0:
		return ("%.1f km" % (meters / 1000.0)).replace(".", ",")
	return "%d m" % int(roundf(meters))

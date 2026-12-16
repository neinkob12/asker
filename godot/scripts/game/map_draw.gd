class_name MapDraw
extends RefCounted
## Gemeinsame Zeichenhilfen für Minikarte, große Karte und Bildrand (Auftrag 54, Gerüst): Form und Farbe je Art von Marker.
## Mission = Raute, Laden = Quadrat, Polizei = Dreieck, Info = Punkt.

const OUTLINE := Color(0.02, 0.03, 0.05, 0.9)


static func color_of(kind: String) -> Color:
	return GameBalance.COLORS.get(kind, GameBalance.COLORS["info"])


## Zeichnet das Zeichen einer Art mit Radius `r` bei `p`.
static func marker(ci: CanvasItem, kind: String, p: Vector2, r: float, color := Color(0, 0, 0, 0)) -> void:
	var c := color_of(kind) if color.a == 0.0 else color
	match kind:
		"mission":
			var pts := PackedVector2Array([p + Vector2(0, -r * 1.25), p + Vector2(r, 0), p + Vector2(0, r * 1.25), p + Vector2(-r, 0)])
			ci.draw_colored_polygon(_grow(pts, p, 1.35), OUTLINE)
			ci.draw_colored_polygon(pts, c)
		"shop":
			ci.draw_rect(Rect2(p - Vector2(r, r) - Vector2(1.5, 1.5), Vector2(r * 2 + 3, r * 2 + 3)), OUTLINE)
			ci.draw_rect(Rect2(p - Vector2(r, r), Vector2(r * 2, r * 2)), c)
		"police":
			var tri := PackedVector2Array([p + Vector2(0, -r * 1.2), p + Vector2(r * 1.1, r * 0.9), p + Vector2(-r * 1.1, r * 0.9)])
			ci.draw_colored_polygon(_grow(tri, p, 1.4), OUTLINE)
			ci.draw_colored_polygon(tri, c)
		_:
			ci.draw_circle(p, r + 1.5, OUTLINE)
			ci.draw_circle(p, r, c)


## Pfeil, der in Richtung `dir` zeigt (Spitze bei p + dir * size).
static func arrow(ci: CanvasItem, p: Vector2, dir: Vector2, size: float, color: Color) -> void:
	var d := dir.normalized() if dir.length() > 0.001 else Vector2.UP
	var n := Vector2(-d.y, d.x)
	var tip := p + d * size
	var pts := PackedVector2Array([tip, p - d * size * 0.6 + n * size * 0.75, p - d * size * 0.2, p - d * size * 0.6 - n * size * 0.75])
	ci.draw_colored_polygon(_grow(pts, p, 1.25), OUTLINE)
	ci.draw_colored_polygon(pts, color)


## Der Spieler: weißer Pfeil, der in Richtung `angle` (Bogenmaß, 0 = nach oben) zeigt.
static func player(ci: CanvasItem, p: Vector2, angle: float, size: float) -> void:
	var d := Vector2.UP.rotated(angle)
	var n := Vector2(-d.y, d.x)
	var pts := PackedVector2Array([p + d * size * 1.2, p - d * size * 0.8 + n * size * 0.8, p - d * size * 0.35, p - d * size * 0.8 - n * size * 0.8])
	ci.draw_colored_polygon(_grow(pts, p, 1.3), OUTLINE)
	ci.draw_colored_polygon(pts, GameBalance.PLAYER_COLOR)


static func _grow(pts: PackedVector2Array, center: Vector2, factor: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in pts:
		out.append(center + (v - center) * factor)
	return out


## Text mit dunklem Rand (lesbar auf jeder Karte).
static func text(ci: CanvasItem, p: Vector2, s: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	for o in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		ci.draw_string(font, p + o, s, align, -1, size, Color(0, 0, 0, 0.8))
	ci.draw_string(font, p, s, align, -1, size, color)

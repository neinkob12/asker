class_name MapDraw
extends RefCounted
## Gemeinsame Zeichenhilfen für Minikarte, große Karte und Bildrand (Auftrag 54, Symbole seit 56): Symbol und Farbe je Art von Marker.
## Ein Marker kann mit `icon` ein eigenes Symbol aus `HudIcons` mitbringen (Läden: nach ihrer Art).

const OUTLINE := Color(0.055, 0.035, 0.085, 0.92)
const ICONS := {"mission": "mission", "shop": "shop", "police": "cop", "info": "person", "waypoint": "waypoint",
	"customer": "phone", "supplier": "leaf", "drop": "box", "home": "home"}


static func color_of(kind: String) -> Color:
	return GameBalance.COLORS.get(kind, GameBalance.COLORS["info"])


static func icon_of(m: Dictionary) -> String:
	var own := String(m.get("icon", ""))
	return own if own != "" and HudIcons.has(own) else String(ICONS.get(m.get("kind", "info"), "person"))


## Zeichnet das Zeichen einer Art bei `p`, `r` ist der Radius.
static func marker(ci: CanvasItem, kind: String, p: Vector2, r: float, icon := "") -> void:
	var name := icon if icon != "" else String(ICONS.get(kind, "person"))
	match kind:
		"waypoint":
			HudIcons.draw(ci, name, p - Vector2(0, r), r * 2.6, color_of(kind), 0.8)
		"shop":
			HudIcons.draw(ci, name, p, r * 2.0, color_of(kind), 0.75)
		_:
			HudIcons.draw(ci, name, p, r * 2.3, color_of(kind), 0.8)


## Blickkegel eines Polizisten; `dir` in Kartenkoordinaten.
static func cone(ci: CanvasItem, p: Vector2, dir: Vector2, length: float, color: Color) -> void:
	var pts := PackedVector2Array([p])
	var cols := PackedColorArray([Color(color, 0.5)])
	for i in 7:
		pts.append(p + dir.rotated(deg_to_rad(-42.0 + 14.0 * i)) * length)
		cols.append(Color(color, 0.0))
	ci.draw_polygon(pts, cols)


## Pfeil, der in Richtung `dir` zeigt (Spitze bei p + dir * size).
static func arrow(ci: CanvasItem, p: Vector2, dir: Vector2, size: float, color: Color) -> void:
	var d := dir.normalized() if dir.length() > 0.001 else Vector2.UP
	var n := Vector2(-d.y, d.x)
	var pts := PackedVector2Array([p + d * size, p - d * size * 0.45 + n * size * 0.8, p - d * size * 0.1, p - d * size * 0.45 - n * size * 0.8])
	ci.draw_colored_polygon(_grow(pts, p, 1.3), OUTLINE)
	ci.draw_colored_polygon(pts, color)


## Der Spieler: weißer Pfeil, der in Richtung `angle` (Bogenmaß, 0 = nach oben) zeigt.
static func player(ci: CanvasItem, p: Vector2, angle: float, size: float) -> void:
	var d := Vector2.UP.rotated(angle)
	var n := Vector2(-d.y, d.x)
	var pts := PackedVector2Array([p + d * size * 1.25, p - d * size * 0.95 + n * size * 0.9, p - d * size * 0.5, p - d * size * 0.95 - n * size * 0.9])
	ci.draw_colored_polygon(_grow(pts, p, 1.38), OUTLINE)
	ci.draw_colored_polygon(pts, GameBalance.PLAYER_COLOR)


static func _grow(pts: PackedVector2Array, center: Vector2, factor: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in pts:
		out.append(center + (v - center) * factor)
	return out


## Text mit Schatten, lesbar auf jeder Karte.
static func text(ci: CanvasItem, p: Vector2, s: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	UiStyle.draw_text(ci, p, s, size, color, UiStyle.F.BOLD, align)

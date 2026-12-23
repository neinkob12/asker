extends WheelForm
## 2 Kölschkranz: das runde Tablett der Köbesse von oben. Jedes Fach ist eine Mulde mit einem Glas darin, der Rand wölbt sich um die Gläser.

const SEAT := 208.0                      # Abstand der Gläser von der Mitte
const BULGE := 91.0                      # Radius der Wölbung um ein Glas
const GLASS := 58.0


func _init() -> void:
	outer = 264.0
	tip = SEAT + BULGE
	item_r = SEAT


## Rand in Richtung `d` neben der Fachmitte: dort verlässt der Strahl den Kreis um das Glas.
## Bei weniger Fächern (im Auto) zieht sich die Wölbung in die Breite, sonst blieben große Lücken.
func _rim(d: float, half: float) -> float:
	d = maxf(absf(d) - maxf(half - PI / 7.0 + GAP, 0.0), 0.0)
	var s := SEAT * sin(d)
	return SEAT * cos(d) + sqrt(maxf(BULGE * BULGE - s * s, 0.0))


func outline(mid: float, half: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 41:
		var d := -half + 2.0 * half * i / 40.0
		out.append(Vector2.from_angle(mid + d) * _rim(d, half))
	return _close(out, mid, half)


func decor(mid: float, half: float) -> Array:
	var at := Vector2.from_angle(mid) * SEAT
	var lip := PackedVector2Array()                                      # umgebördelter Rand des Tabletts
	for i in 25:
		var d := lerpf(-half, half, (i + 2.0) / 28.0)
		lip.append(Vector2.from_angle(mid + d) * (_rim(d, half) - 7.0))
	return [arc(at, GLASS, 0.0, TAU, 48), arc(at, GLASS + 4.0, 0.0, TAU, 48),      # Glas in seiner Mulde
			arc(at, GLASS - 5.0, -2.75, -1.75, 12), lip]                         # Glanz, immer von links oben


func frame() -> Array:
	return [arc(Vector2.ZERO, inner - 8.0, 0.0, TAU, 96)]

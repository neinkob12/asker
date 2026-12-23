extends WheelForm
## 1 Torturm: Grundriss eines Kölner Stadttors von oben, ein Ring aus Mauerstücken mit Zinnen am äußeren Rand.

const TOOTH := 11.0                      # Höhe der Zinnen
const STEPS := 28


func outline(mid: float, half: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in STEPS + 1:
		var a := mid - half + 2.0 * half * i / STEPS
		var k := floori(float(i) / STEPS * 6.999)          # sieben Abschnitte: Zinne, Lücke, Zinne …
		if i > 0:
			var before := floori(float(i - 1) / STEPS * 6.999)
			if before != k:
				out.append(Vector2.from_angle(a) * (outer + (TOOTH if before % 2 == 0 else 0.0)))
		out.append(Vector2.from_angle(a) * (outer + (TOOTH if k % 2 == 0 else 0.0)))
	return _close(out, mid, half)

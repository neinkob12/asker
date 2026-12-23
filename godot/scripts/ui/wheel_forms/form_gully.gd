extends WheelForm
## 3 Gullydeckel: Gusseisen von oben. Außen zwei Reihen versetzter Noppen wie auf einem Kanaldeckel, dazu der Rahmen im Pflaster.

const FRAME := 282.0


func _init() -> void:
	outer = 272.0
	tip = FRAME
	item_r = 197.0


func outline(mid: float, half: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 29:
		out.append(Vector2.from_angle(mid - half + 2.0 * half * i / 28.0) * outer)
	return _close(out, mid, half)


func decor(mid: float, half: float) -> Array:
	var out := []
	for row in 2:
		var r0 := 247.0 + row * 12.0
		var r1 := r0 + 7.5
		var n := 6 + row
		var step := 2.0 * half / (n + 0.25)
		for i in n:
			var a := mid - half + step * (i + 0.25)
			var b := a + step * 0.72
			var pad := arc(Vector2.ZERO, r0, a, b, 3)
			pad.append_array(arc(Vector2.ZERO, r1, b, a, 3))
			pad.append(pad[0])
			out.append(pad)
	return out


func frame() -> Array:
	return [arc(Vector2.ZERO, FRAME, 0.0, TAU, 120), arc(Vector2.ZERO, FRAME - 4.0, 0.0, TAU, 120), arc(Vector2.ZERO, inner - 8.0, 0.0, TAU, 96)]

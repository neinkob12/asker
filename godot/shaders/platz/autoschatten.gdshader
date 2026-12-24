// Weicher Schatten unter einem Auto (Auftrag 68, docs/platz/natur.md): Dort kommt kein Himmelslicht hin, auch wenn die ganze Straße im Schatten liegt.
// Eine Fläche knapp über dem Boden; `halb` ist die halbe Breite und Länge des Wagens.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_back;

uniform vec2 halb = vec2(0.9, 2.2);
varying vec2 v_ort;

#include "../platz.gdshaderinc"

void vertex() {
	v_ort = VERTEX.xz;
}

void fragment() {
	if (platz_an < 0.5) {
		discard;
	}
	vec2 q = abs(v_ort) - halb + 0.35;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.35;      // Abstand zum Umriss, innen negativ
	ALBEDO = vec3(0.004, 0.004, 0.005);
	ALPHA = d < 0.0 ? mix(0.62, 0.93, smoothstep(0.0, 0.30, -d)) : 0.62 * pow(1.0 - clamp(d / 0.42, 0.0, 1.0), 2.4);
}

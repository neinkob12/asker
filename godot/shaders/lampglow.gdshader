// Lichtschein einer Laterne ohne echte Lichtquelle: weicher, additiver Fleck.
// Boden: flache Platte (Lichtkegel auf dem Pflaster), Heiligenschein: zur Kamera gedreht.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "platz.gdshaderinc"
#include "zuendung.gdshaderinc"

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.6, 0.28);
uniform float strength = 0.4;
uniform float power = 2.2;
uniform float billboard = 0.0;

varying flat float v_platz;
varying flat float v_an;

void vertex() {
	v_platz = platz_maske(MODEL_MATRIX[3].xyz);
	v_an = night * zuendung(MODEL_MATRIX[3].xz, night);
	if (billboard > 0.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	}
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float a = pow(max(1.0 - d, 0.0), power);
	// Vorzeige-Platz (Auftrag 68): Auf dem Boden liegt dort echtes Licht, der Schein um die Lampe ist enger und heller
	vec3 neu = vec3(1.0, 0.62, 0.30) * strength * v_an * (billboard > 0.5 ? pow(max(1.0 - d, 0.0), 5.0) * 1.6 : a * 0.12);
	ALBEDO = mix(tint * a * strength * v_an, neu, v_platz);
}

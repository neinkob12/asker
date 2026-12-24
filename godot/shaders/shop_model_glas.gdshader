// Glas in den Läden: Vitrinen, Flaschen, Kühlschranktüren. Deckung aus der Ecke, flach angesehen spiegelt es stärker, dazu Finger und Wischer.
shader_type spatial;
render_mode cull_back, depth_draw_never;

#include "shop_model.gdshaderinc"

uniform float helligkeit = 1.0;

varying vec3 v_ort;
varying vec3 v_wand;

void vertex() {
	if ((int(UV2.x) & 128) != 0 && INSTANCE_CUSTOM.a > 0.5) {
		COLOR.rgb = INSTANCE_CUSTOM.rgb;
	}
	v_ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wand = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 c = aus_srgb(COLOR.rgb);
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float f = 0.04 + 0.96 * pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 5.0);
	vec3 s = spuren_an(v_ort, v_wand, 0.9);
	float nah = 1.0 - smoothstep(2.5, 6.0, -VERTEX.z);
	float finger = clamp(s.g + s.r * 0.25, 0.0, 1.0) * spuren * nah;
	ALBEDO = mix(c, vec3(0.75, 0.76, 0.74), finger);
	EMISSION = raum_spiegel(normalize(r)) * helligkeit * umgebung * f * 0.9 * (1.0 - finger * 0.6);
	ALPHA = clamp(COLOR.a + f * 0.55 + finger * 0.16, 0.0, 1.0);
	ROUGHNESS = mix(0.08, 0.5, finger);
	SPECULAR = 0.6;
}

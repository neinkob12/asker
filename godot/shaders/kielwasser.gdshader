// Kielwasser hinter einem Schiff (Auftrag 67, scripts/details/river_life.gd). UV.y = 0 am Heck bis 1 am Ende, UV.x quer (-1 bis 1).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_schlick_ggx;

#include "common.gdshaderinc"

uniform float tempo = 3.0;
uniform float breite = 6.0;                 // halbe Schiffsbreite (m)

varying vec2 v_ort;

void vertex() {
	v_ort = VERTEX.xz;
}

void fragment() {
	float k = UV.y;
	vec2 p = vec2(v_ort.x, v_ort.y - TIME * tempo * 0.7);
	float n = vnoise(p * 0.9) * 0.5 + vnoise(p * 2.3) * 0.3 + vnoise(p * 6.0) * 0.2;
	// aufgewühlte Mitte hinter der Schraube, außen die beiden Bugwellen
	float mitte = smoothstep(1.0, 0.2, abs(v_ort.x) / (breite * (0.7 + 0.9 * k))) * pow(1.0 - k, 1.6);
	float arm = smoothstep(0.16, 0.0, abs(abs(UV.x) - 0.86)) * pow(1.0 - k, 1.2) * 0.75;
	float schaum = smoothstep(0.42, 0.75, n + (mitte + arm) * 0.45 - 0.12);
	float a = clamp((mitte + arm) * schaum, 0.0, 1.0) * (1.0 - smoothstep(0.85, 1.0, k));
	ALBEDO = vec3(0.62, 0.68, 0.66);
	ROUGHNESS = 0.7;
	ALPHA = a * 0.8;
}

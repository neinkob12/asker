// Atem, Auspuff und Dampf aus Gullys (Auftrag 67, scripts/details/air.gd). Jedes Wölkchen rechnet seinen Weg selbst; das Spiel schreibt nur beim
// Entstehen: Lage = Ort, Spalte x = Tempo (Welt), y.x = Größe am Ende, z.x = Zufall. Je Instanz: r = Beginn, g = Dauer, b = Dichte, a = Größe am Anfang.
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, cull_disabled, unshaded;

#include "common.gdshaderinc"

uniform float jetzt = 0.0;
uniform vec2 wind = vec2(0.0);
uniform sampler2D tiefe : hint_depth_texture, filter_nearest, repeat_disable;
global uniform float probe_nacht;
global uniform vec3 probe_horizont;

varying float v_a;
varying float v_z;

void vertex() {
	float t = jetzt - INSTANCE_CUSTOM.r;
	float k = t / max(INSTANCE_CUSTOM.g, 0.01);
	vec3 ort = MODEL_MATRIX[3].xyz;
	vec3 v = MODEL_MATRIX[0].xyz;
	v_z = MODEL_MATRIX[2].x;
	// Tempo läuft aus, danach trägt der Wind
	float weg = (1.0 - exp(-2.4 * t)) / 2.4;
	ort += v * weg + vec3(wind.x, 0.0, wind.y) * max(t - 0.2, 0.0) * 0.55;
	ort.y += 0.10 * t;
	float gr = mix(INSTANCE_CUSTOM.a, MODEL_MATRIX[1].x, sqrt(clamp(k, 0.0, 1.0)));
	if (k < 0.0 || k > 1.0) {
		gr = 0.0;
	}
	v_a = INSTANCE_CUSTOM.b * smoothstep(0.0, 0.12, k) * (1.0 - k) * (1.0 - k);
	float w = v_z * 6.28 + t * 0.4 * (v_z - 0.5);
	vec2 e = mat2(vec2(cos(w), sin(w)), vec2(-sin(w), cos(w))) * VERTEX.xy * gr;
	vec4 p = VIEW_MATRIX * vec4(ort, 1.0);
	p.xy += e;
	POSITION = PROJECTION_MATRIX * p;
	VERTEX = p.xyz;
}

void fragment() {
	vec2 q = UV - 0.5;
	float r = length(q) * 2.0;
	float n = vnoise(UV * 4.0 + v_z * 40.0) * 0.6 + vnoise(UV * 9.0 + v_z * 80.0) * 0.4;
	float a = smoothstep(1.0, 0.15, r + (n - 0.5) * 0.7) * v_a;
	float d = texture(tiefe, SCREEN_UV).r;
	vec4 h = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	a *= clamp((-(h.z / h.w) + VERTEX.z) * 5.0, 0.0, 1.0);
	ALBEDO = pow(mix(probe_horizont * 0.45 + 0.42, vec3(0.34, 0.31, 0.32), probe_nacht), vec3(2.2)) * (0.85 + 0.3 * n);
	ALPHA = clamp(a, 0.0, 1.0);
}

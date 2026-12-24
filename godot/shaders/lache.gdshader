// Wasserlache auf der Straße (Auftrag 67): wächst mit `gr`, trocknet mit `nass`, zeigt Ringe von fallenden Tropfen und spiegelt den Himmel.
shader_type spatial;
render_mode cull_back, shadows_disabled, depth_draw_never;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

uniform float gr : hint_range(0.0, 1.0) = 1.0;
uniform float nass : hint_range(0.0, 1.0) = 1.0;
uniform float tropfen : hint_range(0.0, 1.0) = 0.0;
uniform float zufall = 0.0;

varying vec3 v_w;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 ringe(vec2 p, float t) {
	vec2 c = floor(p);
	vec2 aus = vec2(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 z = c + vec2(float(x), float(y));
			float h = hash21(z + zufall);
			float a = fract(t * (0.8 + 0.5 * h) + h * 7.0);
			vec2 m = z + 0.2 + 0.6 * vec2(hash21(z * 1.7 + floor(t * (0.8 + 0.5 * h) + h * 7.0)), hash21(z * 2.3 + 4.0));
			vec2 d = p - m;
			float r = length(d);
			aus += normalize(d + 1e-4) * sin(clamp((r - a * 0.75) * 24.0, -PI, PI)) * (1.0 - a) * step(abs(r - a * 0.75), 0.13);
		}
	}
	return aus;
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float rand = length(q) + (vnoise(v_w.xz * 0.9 + zufall) - 0.5) * 0.55 + (vnoise(v_w.xz * 3.1 + zufall) - 0.5) * 0.14;
	float form = 1.0 - smoothstep(gr * 0.78 - 0.16, gr * 0.78, rand);
	float tief = 1.0 - smoothstep(gr * 0.45 - 0.2, gr * 0.62, rand + (vnoise(v_w.xz * 1.7 + 9.0) - 0.5) * 0.4);
	vec2 k = tropfen > 0.01 ? ringe(v_w.xz * 3.6, TIME * 1.7) * 0.12 * tropfen : vec2(0.0);
	vec3 n = normalize(vec3(k.x, 1.0, k.y));
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_w);
	float f = schlick(0.03, max(dot(n, v), 0.0));
	vec3 bild = stadt_spiegel(reflect(-v, n));
	ALBEDO = vec3(0.012, 0.013, 0.014);
	EMISSION = bild * f * tief * nass;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(0.6, 0.08, tief);
	SPECULAR = 0.4;
	ALPHA = form * nass * mix(0.42, 0.62 + 0.3 * f, tief);
}

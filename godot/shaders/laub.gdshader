// Laub und Papier, das hinter Autos aufwirbelt (Auftrag 67, scripts/details/air.gd). Aufbau der Daten wie in dampf.gdshader; a = Farbe.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, shadows_disabled;

#include "common.gdshaderinc"

uniform float jetzt = 0.0;
uniform vec2 wind = vec2(0.0);

varying float v_art;

void vertex() {
	float t = jetzt - INSTANCE_CUSTOM.r;
	float dauer = max(INSTANCE_CUSTOM.g, 0.01);
	float k = t / dauer;
	vec3 ort = MODEL_MATRIX[3].xyz;
	float boden = ort.y;
	vec3 v = MODEL_MATRIX[0].xyz;
	float z = MODEL_MATRIX[2].x;
	v_art = INSTANCE_CUSTOM.a;
	float auf = v.y / 1.6;                           // Blätter fallen langsam und schaukeln
	float weg = (1.0 - exp(-1.6 * t)) / 1.6;
	ort.xz += v.xz * weg + wind * t * 0.35 + 0.12 * vec2(sin(t * 5.0 + z * 30.0), cos(t * 4.3 + z * 50.0)) * min(t, 1.0);
	float h = max(v.y * t - 0.8 * t * t, 0.0);
	ort.y = boden + 0.02 + h;
	float lose = step(0.001, h);
	float w = t * (5.0 + 5.0 * z) * lose + z * 40.0;
	mat3 dreh = mat3(vec3(cos(w), 0.0, sin(w)), vec3(0.0, 1.0, 0.0), vec3(-sin(w), 0.0, cos(w)));
	float kipp = sin(t * 7.0 + z * 20.0) * 1.2 * lose;
	mat3 neig = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(kipp), sin(kipp)), vec3(0.0, -sin(kipp), cos(kipp)));
	float gr = INSTANCE_CUSTOM.b * smoothstep(1.0, 0.9, k) * step(0.0, k) * step(k, 1.0);
	vec3 p = dreh * neig * (vec3(VERTEX.x, 0.12 * abs(VERTEX.x), VERTEX.y) * gr);
	vec3 n = dreh * neig * vec3(0.0, 1.0, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(ort + p, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(ort + p, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	bool papier = v_art > 0.8;
	if (!papier) {
		// spitz zulaufende Blattform
		float b = 0.55 * (1.0 - q.y * q.y) * (1.0 + 0.25 * q.y);
		if (abs(q.x) > b) {
			discard;
		}
	}
	vec3 c = mix(vec3(0.30, 0.10, 0.02), vec3(0.42, 0.27, 0.04), fract(v_art * 7.0));
	c = mix(c, vec3(0.14, 0.17, 0.04), step(0.6, fract(v_art * 13.0)));
	c *= 1.0 - 0.35 * (1.0 - smoothstep(0.02, 0.08, abs(q.x)));
	ALBEDO = papier ? vec3(0.62, 0.61, 0.57) : c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}

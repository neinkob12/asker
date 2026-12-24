// Nackter Oberarm und Ellbogen (T-Shirt, Auftrag 67): Haut am Schlauch von `HandSleeve`, Licht wie `hand_echt.gdshader` (dort steht, warum so).
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/hand_schlauch.gdshaderinc"

uniform vec3 haut : source_color = vec3(0.80, 0.594, 0.48);
uniform vec3 ton = vec3(1.0);
uniform float form = 0.42;
uniform float direct_cap = 100.0;

void fragment() {
	if (-VERTEX.z < fade_near) {
		discard;
	}
	float ang = atan(UV.y, UV.x);
	float fleck = vnoise(vec2(ang * 9.0, UV2.x * 120.0)) * 0.6 + vnoise(vec2(ang * 23.0, UV2.x * 330.0)) * 0.4;
	vec3 base = haut * ton * mix(vec3(0.93, 0.90, 0.89), vec3(1.05, 1.07, 1.08), fleck) * mix(0.72, 1.0, smoothstep(0.1, 0.5, tief));
	float key = dot(normalize(NORMAL), normalize(vec3(-0.4, 0.75, 0.5))) * 0.5 + 0.5;
	ALBEDO = base * mix(vec3(1.0), mix(vec3(0.50, 0.40, 0.38), vec3(1.16), smoothstep(0.12, 0.98, key)), form);
	ROUGHNESS = 0.6;
	SPECULAR = 0.32;
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	EMISSION = base * lift + base * vec3(0.7, 0.25, 0.16) * pow(1.0 - ndv, 3.0) * lift * 0.8;
}

float ggx(float ndh, float a) {
	float a2 = a * a;
	float d = ndh * ndh * (a2 - 1.0) + 1.0;
	return a2 / (3.14159265 * d * d);
}

void light() {
	vec3 n = normalize(NORMAL);
	float ndl = dot(n, LIGHT);
	// je Farbe ein anderer Übergang: Rot läuft am weitesten in den Schatten
	vec3 w = vec3(0.34, 0.14, 0.09) + vec3(0.0);
	vec3 d = clamp((vec3(ndl) + w) / (1.0 + w), 0.0, 1.0);
	d *= mix(vec3(1.0), d, 0.35);
	vec3 direct = LIGHT_COLOR * ATTENUATION * d / 3.14159265;
	float peak = max(direct.r, max(direct.g, direct.b));
	float cap = min(1.0, direct_cap / max(peak, 0.0001));
	DIFFUSE_LIGHT += direct * cap;
	vec3 h = normalize(LIGHT + VIEW);
	float ndh = clamp(dot(n, h), 0.0, 1.0);
	float ndv = clamp(dot(n, VIEW), 0.02, 1.0);
	float fr = 0.028 + 0.972 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
	float a1 = ROUGHNESS * ROUGHNESS;
	float a2 = a1 * 0.45;
	float vis = 0.25 / max(mix(ndv, 1.0, a1 * 0.5) * mix(clamp(ndl, 0.0, 1.0), 1.0, a1 * 0.5), 0.05);
	float s = mix(ggx(ndh, a1), ggx(ndh, a2), 0.18) * fr * vis * clamp(ndl, 0.0, 1.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * min(s, 1.2) * cap;
}

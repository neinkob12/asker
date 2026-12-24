// Der Rhein: dunkles, grünbraunes Wasser mit trägen Wellen, die nach Norden ziehen. Undurchsichtig (nichts liegt darunter).
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

#include "common.gdshaderinc"

varying vec3 v_world;

// Kleine Wellen für den Blick knapp über dem Wasser (Auftrag 67): Höhe an einer Stelle, sie laufen quer zur Strömung.
float ripple(vec2 q, float t) {
	vec2 a = mat2(vec2(0.83, 0.56), vec2(-0.56, 0.83)) * q;               // gedreht, sonst sieht man das Raster des Rauschens
	vec2 b = mat2(vec2(0.34, -0.94), vec2(0.94, 0.34)) * q;
	return vnoise(q * vec2(2.1, 1.5) + vec2(t * 0.55, t * 0.2)) * 0.62 + vnoise(a * vec2(4.9, 3.7) - vec2(t * 0.8, t * 0.5)) * 0.24
			+ vnoise(b * vec2(9.0, 7.0) + vec2(-t, t * 1.3)) * 0.07;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 flow = vec2(-0.25, -1.0) * TIME * 0.9;
	vec2 p = v_world.xz - flow;
	float far = clamp(1.0 - length(v_world - CAMERA_POSITION_WORLD) / 220.0, 0.0, 1.0);
	float a = vnoise(p * vec2(0.35, 0.16)) + 0.5 * vnoise(p * vec2(1.1, 0.6) + flow * 0.4);
	float b = vnoise(p * vec2(0.3, 0.2) + 31.7) + 0.5 * vnoise(p * vec2(0.9, 0.7) - flow * 0.3);
	vec3 n = normalize(vec3((a - 0.75) * 0.16 * (0.25 + far), 1.0, (b - 0.75) * 0.16 * (0.25 + far)));
	float dist = length(v_world - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(12.0, 55.0, dist);
	float crest = 0.0;
	if (near > 0.01) {
		vec2 q = v_world.xz - flow * 0.35;
		float h = ripple(q, TIME);
		float hx = ripple(q + vec2(0.06, 0.0), TIME);
		float hz = ripple(q + vec2(0.0, 0.06), TIME);
		float soft = mix(0.55, 1.0, smoothstep(0.5, 4.0, dist));
		n = normalize(n + vec3(h - hx, 0.0, h - hz) * 3.1 * near * soft);
		crest = smoothstep(0.35, 0.95, h) * near;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float streak = smoothstep(0.55, 1.15, vnoise(p * vec2(0.05, 0.012)) + 0.25 * a);
	ALBEDO = mix(vec3(0.035, 0.055, 0.05), vec3(0.055, 0.075, 0.065), streak);
	ALBEDO += vec3(0.012, 0.018, 0.015) * crest;
	// Treibgut im Wasser: helle Blasen und Flöckchen, nur ganz nah
	if (dist < 14.0) {
		vec2 g = (v_world.xz - flow * 0.92) * 1.6;
		vec2 c = floor(g);
		float k = hash21(c + 3.0);
		float d = length(fract(g) - 0.25 - 0.5 * vec2(hash21(c + 1.7), hash21(c + 4.2)));
		ALBEDO = mix(ALBEDO, vec3(0.42, 0.45, 0.42), step(0.86, k) * (1.0 - smoothstep(0.02, 0.035, d)) * (1.0 - smoothstep(8.0, 14.0, dist)) * 0.8);
	}
	ROUGHNESS = mix(0.32, 0.14, far);
	SPECULAR = 0.6;
}

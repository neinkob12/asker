// Ringe und Schaum auf dem Wasser (Auftrag 67). INSTANCE_CUSTOM: x Alter 0..1, y Stärke, z Art (0 Ring, 1 Schaum), w Zufall.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_schlick_ggx;

#include "common.gdshaderinc"

varying vec4 v_data;
varying vec2 v_at;

void vertex() {
	v_data = INSTANCE_CUSTOM;
	v_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float age = v_data.x;
	float wob = vnoise(q * 3.0 + v_data.w * 40.0) - 0.5;
	float a = 0.0;
	if (v_data.z < 0.5) {
		// drei Wellenkämme, die nach außen laufen und breiter werden; eckig gestuft wie der Rest der Welt
		float edge = 1.0 - smoothstep(0.82, 1.0, r);
		float w = sin((r + wob * 0.06) * 21.0);
		a = smoothstep(0.35, 0.9, w) * edge * smoothstep(0.12, 0.4, r) * (1.0 - age) * 0.5;
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(q.x * w * 0.5, 1.0, q.y * w * 0.5)), 0.0)).xyz);
	} else {
		float n = vnoise(v_at * 3.2 + v_data.w * 17.0) * 0.6 + vnoise(v_at * 8.5 - age * 1.5) * 0.4;
		float hole = mix(0.36, 0.78, age) + r * 0.22;
		a = smoothstep(hole, hole + 0.1, n) * (1.0 - smoothstep(0.7, 1.0, r + wob * 0.3)) * (1.0 - age * age) * 0.85;
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
	ALBEDO = mix(vec3(0.34, 0.40, 0.39), vec3(0.62, 0.67, 0.66), v_data.z);
	ROUGHNESS = 0.35;
	SPECULAR = 0.5;
	ALPHA = a * v_data.y;
}

// Der Rhein: dunkles, grünbraunes Wasser mit trägen Wellen, die nach Norden ziehen. Undurchsichtig (nichts liegt darunter).
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

#include "common.gdshaderinc"

varying vec3 v_world;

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
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float streak = smoothstep(0.55, 1.15, vnoise(p * vec2(0.05, 0.012)) + 0.25 * a);
	ALBEDO = mix(vec3(0.035, 0.055, 0.05), vec3(0.055, 0.075, 0.065), streak);
	ROUGHNESS = mix(0.32, 0.14, far);
	SPECULAR = 0.6;
}

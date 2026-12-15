// Wasser im Brunnen: dunkles, glänzendes Wasser mit kleinen Wellen.
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

#include "common.gdshaderinc"

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME * 0.6;
	float w = vnoise(p * 3.0 + vec2(t, -t)) + vnoise(p * 7.0 - vec2(t * 1.3, t));
	NORMAL_MAP = vec3(0.5 + (w - 1.0) * 0.08, 0.5 + (vnoise(p * 5.0 + t) - 0.5) * 0.12, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	ALBEDO = vec3(0.03, 0.08, 0.1);
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
	ALPHA = 0.88;
}

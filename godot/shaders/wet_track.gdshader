shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Nasse Reifenspur nach einer Pfütze (Auftrag 67): dunkler, glatter Streifen, der von den Rändern her trocknet. INSTANCE_CUSTOM.x = Nässe.
#include "common.gdshaderinc"

varying float v_wet;
varying vec3 v_world;

void vertex() {
	v_wet = INSTANCE_CUSTOM.x;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = vnoise(v_world.xz * 9.0) * 0.6 + vnoise(v_world.xz * 27.0) * 0.4;
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float a = smoothstep(0.55 - 0.5 * v_wet, 0.75, n * 0.7 + edge * 0.5) * smoothstep(0.0, 0.25, edge) * smoothstep(0.0, 0.25, v_wet);
	ALBEDO = vec3(0.018, 0.019, 0.021);
	ROUGHNESS = 0.16;
	SPECULAR = 0.7;
	ALPHA = a * 0.5;
}

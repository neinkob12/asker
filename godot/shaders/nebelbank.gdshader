// Nebelbänke über dem Rhein (Auftrag 67, scripts/details/river_life.gd): große weiche Flächen, die sich um die Hochachse zur Kamera drehen und
// langsam mit dem Fluss ziehen. Nah lösen sie sich auf, damit man nie gegen eine Fläche läuft.
shader_type spatial;
render_mode skip_vertex_transform, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, unshaded, fog_disabled;

#include "common.gdshaderinc"

uniform float dichte = 0.0;
uniform sampler2D tiefe : hint_depth_texture, filter_nearest, repeat_disable;
global uniform float probe_nacht;
global uniform vec3 probe_horizont;

varying flat float v_z;

void vertex() {
	vec3 ort = MODEL_MATRIX[3].xyz;
	v_z = hash21(ort.xz);
	ort.xz += vec2(sin(TIME * 0.03 + v_z * 20.0) * 6.0, cos(TIME * 0.024 + v_z * 31.0) * 9.0);
	vec3 weg = ort - CAMERA_POSITION_WORLD;
	vec3 quer = normalize(vec3(-weg.z, 0.0, weg.x));
	vec3 p = ort + quer * VERTEX.x * length(MODEL_MATRIX[0].xyz) + vec3(0.0, VERTEX.y * length(MODEL_MATRIX[1].xyz), 0.0);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float n = vnoise(vec2(UV.x * 5.0 + v_z * 40.0 + TIME * 0.03, UV.y * 2.2)) * 0.6 + vnoise(vec2(UV.x * 11.0 - TIME * 0.05, UV.y * 5.0 + v_z * 9.0)) * 0.4;
	float a = smoothstep(1.0, 0.1, length(q * vec2(1.0, 0.95)) + (n - 0.5) * 0.7);
	float d = texture(tiefe, SCREEN_UV).r;
	vec4 h = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float weit = -VERTEX.z;
	a *= clamp((-(h.z / h.w) - weit) * 0.35, 0.0, 1.0) * smoothstep(6.0, 26.0, weit);
	ALBEDO = mix(probe_horizont * 0.85 + 0.04, vec3(0.045, 0.045, 0.055), probe_nacht);
	ALPHA = clamp(a * dichte, 0.0, 0.85);
}

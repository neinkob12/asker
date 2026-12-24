// Verblasste Wandwerbung und Schmutzfahnen auf kahlen Wänden (Auftrag 68, tools/platz/build_waende.py): liegt als dünne Farbe auf dem Putz
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

#include "../common.gdshaderinc"

uniform sampler2D werbung : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D klein : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
global uniform float wetter_nass;

varying vec3 v_ort;

void vertex() {
	v_ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 c = UV2.x < 0.5 ? texture(werbung, UV) : texture(klein, UV);
	// feiner Abrieb unabhängig von der Größe des Bilds: Der Putz kommt durch
	vec2 q = vec2(v_ort.x + v_ort.z, v_ort.y);
	float korn = vnoise(q * 38.0) * 0.55 + vnoise(q * 11.0) * 0.45;
	ALPHA = c.a * mix(1.0, smoothstep(0.18, 0.5, korn), UV2.x < 0.5 ? 0.6 : 0.2);
	ALBEDO = c.rgb * mix(1.0, 0.7, wetter_nass);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}

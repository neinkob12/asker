// Brauen (COLOR.g = 0) und Wimpern (COLOR.g = 1): nur Deckung und Farbe, die Wimpern gehen mit dem Lid.
shader_type spatial;
render_mode cull_disabled, depth_draw_never;
#include "res://shaders/platz/leute.gdshaderinc"

uniform sampler2D bild : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 haar : source_color = vec3(0.10, 0.06, 0.04);
uniform float dichte = 1.0;

void vertex() {
	VERTEX += mat3(head_r, head_u, cross(head_r, head_u)) * CUSTOM0.xyz * 0.01 * blink + NORMAL * 0.0004;
}

void fragment() {
	vec4 t = texture(bild, UV);
	float wimper = step(0.5, COLOR.g);
	ALBEDO = mix(haar * 1.1, vec3(0.012, 0.010, 0.009), wimper);
	float lod = textureQueryLod(bild, UV).x;
	ALPHA = clamp(t.a * (1.0 + max(lod, 0.0) * 0.25) * mix(dichte * 0.85, 0.9, wimper), 0.0, 1.0);
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	EMISSION = ALBEDO * lift;
}

// Haut: Farbe, Poren, Licht unter der Haut. COLOR.g = Haaransatz; der Bart kommt als Stoppelschatten aus einem zweiten Bild.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/platz/leute.gdshaderinc"

uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D bart : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec3 ton = vec3(1.0);                                   // Hautton: Faktor auf das Bild
uniform vec3 haar : source_color = vec3(0.08, 0.05, 0.035);
uniform float ansatz = 0.95;                                    // wie dunkel die Kopfhaut unter dem Haar ist
uniform float stoppel = 0.0;
uniform float licht_tief = 0.18;                                // Licht, das unter der Haut wandert

void vertex() {
	VERTEX += mat3(head_r, head_u, cross(head_r, head_u)) * CUSTOM0.xyz * 0.01 * blink;
}

void fragment() {
	vec4 t = texture(farbe, UV);
	vec3 c = t.rgb * ton;
	float korn = noise2(UV * 1900.0);
	float s = clamp(COLOR.g, 0.0, 1.0) * ansatz * (0.88 + 0.3 * korn);
	c = mix(c, haar * 0.75, clamp(s, 0.0, 0.95));
	float b = texture(bart, UV).r * stoppel * step(0.45, UV.x);
	c = mix(c, mix(c * 0.42, haar, 0.45), clamp(b * (0.45 + 0.75 * korn), 0.0, 0.9));
	float ao = clamp(COLOR.r, 0.02, 1.0);             // am Rand der Dreiecke rechnet MSAA darüber hinaus
	// Schatten in der Haut wird rot, nicht grau
	c *= pow(vec3(ao), vec3(0.55, 0.85, 0.95));
	ALBEDO = min(c, vec3(0.75)) * (1.0 - 0.18 * wet);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.55;
	float glanz = 0.47 + 0.10 * korn - 0.06 * smoothstep(0.30, 0.55, grey(t.rgb));
	ROUGHNESS = mix(glanz, 0.34, wet);
	SPECULAR = 0.42 * mix(0.35, 1.0, ao);
	SSS_STRENGTH = licht_tief;
	AO = mix(0.35, 1.0, ao);
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = c * lift;
}

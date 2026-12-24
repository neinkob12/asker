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
	VERTEX += gesicht(CUSTOM0, CUSTOM1, CUSTOM2, CUSTOM3);
}

void fragment() {
	vec4 t = texture(farbe, UV);
	vec3 c = t.rgb * ton;
	float korn = noise2(UV * 1900.0);
	float g = clamp(COLOR.g, 0.0, 1.0);
	float stoppeln = noise2(UV * 3400.0) * 0.6 + korn * 0.4;                       // der Ansatz läuft in einzelnen Punkten aus, keine Kante
	float s = smoothstep(0.10, 0.75, g + (stoppeln - 0.5) * 1.5 * (1.0 - g)) * mix(0.90, 1.05, stoppeln) * ansatz;
	c = mix(c, haar * 0.75 + c * 0.03, clamp(s, 0.0, 0.98));
	float b = texture(bart, UV).r * stoppel * step(0.45, UV.x);
	c = mix(c, mix(c * 0.16, haar, 0.6), clamp(b * (0.42 + 0.95 * stoppeln), 0.0, 0.93));
	float ao = clamp(COLOR.r, 0.02, 1.0);             // am Rand der Dreiecke rechnet MSAA darüber hinaus
	// Schatten in der Haut wird rot, nicht grau
	float unter = clamp(COLOR.g * 1.6, 0.0, 1.0);          // unter dem Haar glänzt und rötet sich nichts
	c *= mix(pow(vec3(ao), vec3(0.55, 0.85, 0.95)), vec3(ao), unter);
	ALBEDO = min(c, vec3(0.75)) * (1.0 - 0.18 * wet);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.55;
	float glanz = 0.47 + 0.10 * korn - 0.06 * smoothstep(0.30, 0.55, grey(t.rgb));
	ROUGHNESS = mix(mix(glanz, 0.34, wet), 0.9, unter);
	SPECULAR = 0.42 * mix(0.35, 1.0, ao) * (1.0 - 0.85 * unter);
	SSS_STRENGTH = licht_tief;
	AO = mix(0.35, 1.0, ao);
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = c * lift;
}

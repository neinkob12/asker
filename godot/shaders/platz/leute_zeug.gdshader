// Zubehör und Uniformteile (tools/platz_leute/zeug.py): ein Bild für alle. COLOR.r Schatten, g färben, b mit der zweiten Farbe, a Rauheit.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/platz/leute.gdshaderinc"

uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 ton : source_color = vec3(1.0);
uniform vec3 ton2 : source_color = vec3(1.0);
uniform float mitte = 0.5;                                      // Helligkeit der hellen Kacheln (linear)

void vertex() {
	if (COLOR.b > 0.5 && COLOR.g < 0.5) {                       // Aufnäher: 1,2 cm zur Kamera, sonst sticht der vereinfachte Stoff durch
		VERTEX += normalize((inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz - VERTEX) * 0.012;
	}
}

void fragment() {
	vec3 t = texture(farbe, UV).rgb;
	vec3 c = mix(t, mix(ton, ton2, step(0.5, COLOR.b)) * (grey(t) / mitte), step(0.5, COLOR.g));
	float ao = clamp(COLOR.r, 0.02, 1.0);
	c *= mix(0.42, 1.0, ao);
	ALBEDO = min(c, vec3(0.72)) * (1.0 - 0.42 * wet);
	NORMAL_MAP = texture(relief, UV).rgb;
	float rau = clamp(COLOR.a, 0.2, 1.0);
	ROUGHNESS = mix(rau, rau * 0.55, wet);
	SPECULAR = 0.4 * mix(0.4, 1.0, ao);
	AO = mix(0.35, 1.0, ao);
	AO_LIGHT_AFFECT = 0.3;
	EMISSION = c * lift;
}

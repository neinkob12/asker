// Laub, Unkraut, Kippen, Aufkleber und Plakate am Vorzeige-Platz (Auftrag 68, tools/platz/build_kleinkram.py)
shader_type spatial;
render_mode cull_disabled;

#include "../common.gdshaderinc"

uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float weit = 60.0;                  // m: hier ist alles weg (läuft vorher weich aus)
global uniform float wetter_nass;

varying vec3 v_ort;

void vertex() {
	v_ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.7 + v_ort.x * 0.7 + v_ort.z * 0.9;
	VERTEX.xz += vec2(sin(t), cos(t * 0.8)) * 0.008 * UV2.x;
}

void fragment() {
	vec4 c = texture(bild, UV);
	float fern = 1.0 - smoothstep(weit * 0.7, weit, length(VERTEX));
	ALPHA = c.a * fern;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	vec3 a = c.rgb * COLOR.rgb;
	a *= 0.86 + 0.26 * vnoise(v_ort.xz * 23.0 + v_ort.y * 17.0);
	ALBEDO = a * mix(1.0, 0.6, wetter_nass);
	ROUGHNESS = mix(0.78, 0.3, wetter_nass);
	SPECULAR = 0.3;
	NORMAL = FRONT_FACING || UV2.x > 0.0 ? NORMAL : -NORMAL;
	BACKLIGHT = vec3(0.12, 0.13, 0.05) * UV2.x;
}

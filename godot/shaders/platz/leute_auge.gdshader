// Auge: UV ist der Ort auf der Vorderseite der Kugel. Das Bild der Iris wandert mit dem Blick, die Hornhaut glänzt darüber.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/platz/leute.gdshaderinc"

uniform sampler2D iris : source_color, filter_linear_mipmap_anisotropic, repeat_disable;     // 3 x 2 Augen
uniform int farbton = 0;

void vertex() {
	VERTEX += gesicht(CUSTOM0, CUSTOM1, CUSTOM2, CUSTOM3);
}

void fragment() {
	if (COLOR.a < 0.5) {                     // Zähne und Zunge: tief im Mund, darum dunkel
		ALBEDO = COLOR.rgb * COLOR.rgb * vec3(0.84, 0.53, 0.28);          // warm, sonst macht das Himmelslicht sie blau
		ROUGHNESS = 0.6;
		SPECULAR = 0.03;
		AO = 0.55;
		AO_LIGHT_AFFECT = 0.35;
		EMISSION = ALBEDO * lift * 0.5;
	} else {
	vec2 p = (UV - 0.5) * 2.0;
	vec2 q = p - vec2(gaze.x, -gaze.y) * 0.24;
	float r = length(q);
	// Iris liegt hinter der Hornhaut: vom Rand gesehen wandert sie leicht mit
	vec3 v = normalize(VIEW);
	vec3 n = normalize(NORMAL);
	vec2 tief = (v - n * dot(v, n)).xy * 0.05 * smoothstep(0.5, 0.2, r);
	vec2 kachel = vec2(float(farbton % 3), float(farbton / 3));
	vec2 z = clamp(0.5 + (q - vec2(tief.x, -tief.y)) * 0.60, 0.01, 0.99);
	vec3 c = textureLod(iris, (kachel + z) / vec2(3.0, 2.0), textureQueryLod(iris, UV * 0.4).x).rgb;
	float weiss = smoothstep(0.47, 0.53, r);
	vec3 aug = mix(vec3(grey(c)), c, 0.55) * vec3(0.98, 0.93, 0.90);
	c = mix(mix(vec3(grey(c)) * vec3(1.06, 1.0, 0.90), c, 0.40) * 0.80, aug, weiss);
	c *= mix(1.0, 0.55, smoothstep(0.40, 0.49, r) * (1.0 - smoothstep(0.50, 0.56, r)));
	// Schatten von Lid und Wimpern: oben stark, an den Winkeln weich
	float lid = smoothstep(-0.52 + 0.5 * blink, 0.02, p.y);
	float ecke = 1.0 - smoothstep(0.45, 0.92, abs(p.x));
	float s = mix(0.30, 1.0, lid) * mix(0.42, 1.0, ecke) * (1.0 - 0.35 * smoothstep(0.30, 0.62, p.y));
	ALBEDO = c * s;
	ROUGHNESS = mix(0.05, 0.16, weiss);
	SPECULAR = mix(0.62, 0.45, weiss) * mix(0.35, 1.0, lid);
	CLEARCOAT = 0.0;
	AO = s;
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = c * s * lift;
	}
}

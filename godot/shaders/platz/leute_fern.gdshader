// Ferne Stufe: ein Mensch in einem Zeichenaufruf. Farbe steht am Punkt (tools/platz_leute/netz.py, `far`), `teil` färbt je Stück wie leute_stoff.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/platz/leute.gdshaderinc"

uniform sampler2D strang : filter_linear_mipmap, repeat_disable;
uniform vec4 teil[8];                                           // Farbe (linear) und wie stark gefärbt; Haut: Hautton; Haar: Haarfarbe
uniform vec2 art[8];                                            // mittlere Helligkeit des Bilds, Rauheit
uniform float grau = 0.0;

varying vec3 stoff;
varying float haarig;
varying float rauh;

void vertex() {
	int k = int(UV2.x + 0.5);
	vec3 c = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), COLOR.rgb));
	haarig = k == 1 ? 1.0 : 0.0;
	rauh = art[k].y;
	if (k == 0) {
		c *= teil[0].rgb;
		c = mix(c, max(teil[1].rgb, vec3(0.026, 0.0175, 0.0125)) * 0.75, clamp(UV2.y * 1.1, 0.0, 0.97));
	} else if (k == 1) {
		c = mix(max(teil[1].rgb, vec3(0.026, 0.0175, 0.0125)) * mix(1.15, 1.5, UV.y), vec3(0.36, 0.35, 0.33), grau * 0.85) * mix(0.72, 1.0, COLOR.g);
		c *= min(1.0, 0.34 / max(max(c.r, max(c.g, c.b)), 0.001));
	} else {
		c = mix(c, teil[k].rgb * (dot(c, vec3(0.30, 0.59, 0.11)) / art[k].x), teil[k].a * UV2.y);
	}
	stoff = min(c * mix(0.42, 1.0, COLOR.a), vec3(0.72));
}

void fragment() {
	float h = step(0.5, haarig);
	vec4 t = texture(strang, UV);
	ALPHA = mix(1.0, clamp(t.a * (1.0 + max(textureQueryLod(strang, UV).x, 0.0) * 0.32), 0.0, 1.0), h);
	ALPHA_SCISSOR_THRESHOLD = 0.30;
	ALBEDO = stoff * mix(1.0, mix(0.62, 1.1, t.r), h) * (1.0 - 0.35 * wet);
	ROUGHNESS = mix(rauh, rauh * 0.55, wet);
	SPECULAR = 0.3 * (1.0 - 0.8 * h);
	EMISSION = stoff * lift;
}

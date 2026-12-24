// Grashalme und Blümchen (Auftrag 67, docs/wiesen.md): Farbe und Ton wie der Boden darunter, wiegen sich im Wind und legen sich, wo jemand geht,
// fährt oder liegt (`druck`, scripts/wiese/halme.gd). Halme tauchen nie auf: Jeder hat einen Rang, je weiter weg, desto weniger Ränge stehen, und
// jeder wächst stufenlos aus dem Boden.
shader_type spatial;
render_mode cull_disabled, shadows_disabled;

#include "common.gdshaderinc"
#include "wiese.gdshaderinc"

uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D druck : filter_nearest, repeat_enable;     // r = Richtung (0..255) + Stärke, g = Zeit des Tritts
uniform vec3 blick = vec3(0.0);
uniform float weite = 26.0;
uniform float uhr = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
const float DRUCK_MASS = 32.0;             // Kantenlänge der Druckkarte in Metern (Halme.PRESS_SIZE)

varying vec3 v_ton;
varying vec3 v_normal;                    // Welt
varying float v_auf;                       // 0 Wurzel, 1 Spitze

void vertex() {
	vec3 fuss = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 p = fuss.xz;
	float rang = INSTANCE_CUSTOM.x;
	float d = distance(fuss, blick);
	float menge = pow(clamp(1.0 - d / weite, 0.0, 1.0), 1.5) * 1.18;       // muss zu Halme.share passen
	float da = smoothstep(rang, rang + 0.16, menge);
	vec4 lage = wiese_lage(p);
	v_auf = UV2.x;
	vec3 v = VERTEX;
	v.xz *= da * (0.8 + 0.9 * smoothstep(3.0, 18.0, d));                   // weiter weg weniger, dafür breitere Halme: sonst flimmert es
	v.y *= da * INSTANCE_CUSTOM.y * mix(lage.w, 1.0, 0.35);
	mat3 m = mat3(MODEL_MATRIX);
	v = m * v;
	// Neigung: Wind
	float takt = INSTANCE_CUSTOM.z * TAU;
	float boe = wiese_boe(p, TIME);
	vec2 neig = wind.xy * boe * 0.75;
	neig += vec2(sin(TIME * 2.3 + takt + p.x * 1.1), cos(TIME * 1.9 + takt * 1.7 + p.y)) * (0.035 + 0.16 * boe);
	// Neigung: Tritt, richtet sich wieder auf (Reifen und Liegende drücken länger)
	if (d < DRUCK_MASS * 0.5) {
		vec2 t = textureLod(druck, (p + (vec2(INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.x) - 0.5) * 0.12) / DRUCK_MASS, 0.0).rg;
		float kraft = fract(t.r);
		if (kraft > 0.01) {
			float rest = kraft * exp(-max(uhr - t.g, 0.0) / (3.0 + 42.0 * kraft * kraft)) * 1.75;
			float w = floor(t.r) / 255.0 * TAU + (INSTANCE_CUSTOM.z - 0.5) * 1.3;
			neig = mix(neig, vec2(cos(w), sin(w)) * rest, clamp(rest * 1.6, 0.0, 1.0));
		}
	}
	float ang = min(length(neig), 1.5);
	if (ang > 0.001) {
		float a = ang * (0.35 + 0.65 * v_auf);
		vec2 r = neig / ang;
		float h = v.y;
		v.y = h * cos(a);
		v.xz += r * h * sin(a);
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(fuss + v, 1.0)).xyz;
	// Licht wie auf der Wiese: Normalen überwiegend nach oben
	vec3 n = normalize(m * NORMAL);
	v_normal = normalize(vec3(n.x, 0.0, n.z) * 0.3 + vec3(0.0, 1.0, 0.0));
	v_ton = wiese_ton(lage) * mix(vec3(1.0), vec3(1.6, 1.25, 1.2), INSTANCE_CUSTOM.w);
	v_ton = mix(v_ton * vec3(0.075, 0.094, 0.023), vec3(1.0), COLOR.a);  // Mittel des Grasbilds; Blüten (COLOR.a = 1) bringen ihre Farbe mit
	// Am Fuß und in der Ferne so hell wie der Boden, die Spitzen in der Nähe heller
	float nah = 1.0 - smoothstep(0.35, 0.95, d / weite);
	v_ton *= mix(1.0, mix(0.75, 1.36, v_auf), nah * (1.0 - COLOR.a));
}

void fragment() {
	float hell = dot(texture(bild, UV).rgb, vec3(0.3, 0.6, 0.1)) * 2.1;          // nur die Zeichnung, die Farbe kommt vom Boden
	vec3 faser = mix(vec3(hell), vec3(1.0), COLOR.a);
	vec3 c = v_ton * mix(vec3(1.0), faser, 0.8) * mix(vec3(1.0), COLOR.rgb, COLOR.a);
	ALBEDO = c * mix(1.0, 0.82, wetness);
	NORMAL = normalize((VIEW_MATRIX * vec4(v_normal, 0.0)).xyz);     // auf beiden Seiten gleich, wie der Boden
	ROUGHNESS = mix(0.8, 0.42, wetness);
	SPECULAR = mix(0.2, 0.5, wetness) * v_auf;
	BACKLIGHT = c * 0.25;
}

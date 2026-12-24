// Haar aus Strähnen-Karten: Glanz läuft quer zum Haar (Kajiya-Kay, zwei Glanzlichter), der Rand löst sich in Haare auf.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, alpha_to_coverage;      // weiche Haarkanten über MSAA
#include "res://shaders/platz/leute.gdshaderinc"

uniform sampler2D strang : filter_linear_mipmap_anisotropic, repeat_disable;     // R Helligkeit, G Tiefe, B Wurzel..Spitze, A Deckung
uniform vec3 haar : source_color = vec3(0.10, 0.06, 0.04);
uniform vec3 spitze : source_color = vec3(0.16, 0.10, 0.06);
uniform float grau = 0.0;                                       // Anteil grauer Haare
uniform float glanz = 1.0;

varying float zahl;
varying vec3 lauf;                                              // Richtung der Strähne
varying float offen;

void vertex() {
	zahl = COLOR.g;
	VERTEX += gesicht(CUSTOM0, CUSTOM1, CUSTOM2, CUSTOM3);          // der Bart geht mit dem Kiefer
}

void fragment() {
	vec4 t = texture(strang, UV);
	float lod = textureQueryLod(strang, UV).x;
	float a = t.a * (1.0 + max(lod, 0.0) * 0.32);
	float hell = mix(0.62, 1.28, t.r) * mix(0.84, 1.16, zahl);
	// ganz schwarzes Haar gibt es kaum: Dunkel ist dunkles Braun
	vec3 grund = max(haar, vec3(0.026, 0.0175, 0.0125));
	vec3 c = mix(grund, max(spitze, grund), smoothstep(0.25, 1.0, UV.y) * 0.8);
	c = mix(c, c * vec3(1.35, 1.12, 0.92), smoothstep(0.62, 1.0, hash21(vec2(floor(zahl * 251.0), 3.0))) * 0.55);      // einzelne wärmere Strähnen
	float g = step(1.0 - grau, hash21(vec2(floor(UV.x * 260.0), floor(zahl * 97.0))));
	// aus der Ferne ist ein Haar kleiner als ein Bildpunkt: dann der Mittelwert, sonst rauscht graues Haar
	g = mix(g, grau, smoothstep(0.25, 0.9, fwidth(UV.x) * 260.0));
	c = mix(c, vec3(0.24, 0.235, 0.225), g * 0.85);
	// Wurzeln liegen tief im Haar und sind dunkler
	float tief = mix(0.62, 1.0, smoothstep(0.0, 0.30, UV.y)) * mix(0.6, 1.0, t.g);
	c *= min(1.0, 0.34 / max(max(c.r, max(c.g, c.b)), 0.001));      // helles Blond wurde im Dämmerlicht weiß
	ALBEDO = c * hell * (1.0 - 0.35 * wet);
	ALPHA = clamp(a, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.30;
	ALPHA_ANTIALIASING_EDGE = 0.45;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(strang, 0));
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ROUGHNESS = mix(0.42, 0.25, wet);
	SPECULAR = 0.05 * tief;
	METALLIC = 0.0;
	AO = tief;
	AO_LIGHT_AFFECT = 0.0;
	lauf = normalize(TANGENT);
	offen = tief * mix(0.55, 1.25, t.r);
	EMISSION = ALBEDO * lift;
}

float strahl(vec3 T, vec3 H, float schub, vec3 N, float e) {
	float d = dot(normalize(T + N * schub), H);
	return smoothstep(-1.0, 0.0, d) * pow(sqrt(max(1.0 - d * d, 0.0)), e);
}

void light() {
	vec3 T = normalize(lauf);
	vec3 H = normalize(LIGHT + VIEW);
	float nl = dot(NORMAL, LIGHT);
	float tl = sqrt(max(1.0 - pow(dot(T, LIGHT), 2.0), 0.0));
	float hell = clamp(nl * 0.7 + 0.30, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * hell * mix(0.45, 1.0, tl) * offen / PI;
	float weg = clamp(nl * 1.4 + 0.25, 0.0, 1.0) * ATTENUATION * offen * glanz;
	float s1 = strahl(T, H, -0.10 + 0.10 * (zahl - 0.5), NORMAL, 90.0);
	float s2 = strahl(T, H, 0.12 + 0.16 * (zahl - 0.5), NORMAL, 22.0);
	SPECULAR_LIGHT += LIGHT_COLOR * weg * (s1 * (0.013 + 0.10 * grey(ALBEDO)) + s2 * 0.10 * (ALBEDO * 3.0 + 0.020));
}

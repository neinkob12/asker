// Boden der Wiesen und Baumscheiben (Auftrag 67, docs/wiesen.md): Fotos von Gras, Klee, magerem Rasen, Erde, Parkweg und Laub, nach der Karte der
// Welt gemischt. Zwei verdrehte Lagen in verschiedener Größe brechen die Wiederholung, im Großen wechseln Ton und Trockenheit.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "wiese.gdshaderinc"

uniform sampler2DArray farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray flaeche : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float nur_erde = 0.0;              // 1 = Baumscheibe an der Straße
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float puddle : hint_range(0.0, 1.0) = 0.0;
uniform float ripples : hint_range(0.0, 1.0) = 0.0;
uniform vec2 blick = vec2(0.0);            // Mitte und Weite der Halme (`Halme`), dort liegt der Boden im Schatten der Halme
uniform float weite = 0.0;
uniform sampler2D druck : filter_nearest, repeat_enable;     // Tritte und Reifenspuren (`Halme.press`): r = Richtung + Stärke, g = Zeit
uniform float uhr = 0.0;
const float DRUCK_MASS = 32.0;
const float DRUCK_FELD = 160.0;
global uniform int probe_guete;

const float GRAS = 0.0;
const float KLEE = 1.0;
const float MAGER = 2.0;
const float ERDE = 3.0;
const float WEG = 4.0;
const float LAUB = 5.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 nimm(vec2 uv, float feld, out vec3 s) {
	s = texture(flaeche, vec3(uv, feld)).rgb;
	s.xy = s.xy * 2.0 - 1.0;
	return texture(farbe, vec3(uv, feld)).rgb;
}

// Mischt nach Höhe: Halme und Steinchen schauen zuerst durch, statt dass ein Bild ins andere verschwimmt
float hoehe(float k, float unten, float oben) {
	return smoothstep(-0.4, 0.4, (k - 0.5) * 1.8 + (oben - unten) * 0.8 * (1.0 - abs(k * 2.0 - 1.0)));
}

float gedrueckt(ivec2 q) {
	vec2 t = texelFetch(druck, ((q % 160) + 160) % 160, 0).rg;
	float kraft = fract(t.r);
	return kraft * exp(-max(uhr - t.g, 0.0) / (3.0 + 42.0 * kraft * kraft));
}

void fragment() {
	vec2 p = v_world.xz;
	vec4 k = wiese_karte(p);
	vec4 lage = wiese_lage(p);
	float px = max(length(dFdx(p)), length(dFdy(p)));
	float n1 = vnoise(p * 1.7 + 3.0);
	float n2 = vnoise(p * 6.3);
	bool fein = probe_guete > 0;

	// Gras in zwei Größen, die zweite verdreht
	vec3 s;
	vec3 s2;
	vec3 c = nimm(p / 1.9, GRAS, s);
	if (fein) {
		vec2 q = vec2(p.x * 0.819 - p.y * 0.574, p.x * 0.574 + p.y * 0.819) / 3.1 + 0.37;
		vec3 c2 = nimm(q, GRAS, s2);
		float m = smoothstep(0.35, 0.65, vnoise(p * 0.37 + 5.0));
		c = mix(c, c2, m);
		s = mix(s, vec3(s2.x * 0.819 + s2.y * 0.574, s2.y * 0.819 - s2.x * 0.574, s2.z), m);
	}
	if (lage.y > 0.01 && nur_erde < 0.5) {
		c = mix(c, nimm(p / 1.6, KLEE, s2) * vec3(1.15, 0.92, 0.95), lage.y);
		s = mix(s, s2, lage.y);
	}
	c *= wiese_ton(lage);
	float rauh = 0.93;

	// Magerer Rasen: an Rändern, wo viel gelaufen wird, und in trockenen Flecken; darin und dort am stärksten nackte Erde
	float rand = 1.0 - smoothstep(0.0, 0.32, k.r + (n1 - 0.5) * 0.2);
	float tritt = clamp(k.b * (0.3 + 0.55 * n1 + 0.35 * n2) + rand * 0.55 + smoothstep(0.86, 1.0, lage.x + n1 * 0.2) * 0.35, 0.0, 1.0);
	tritt = max(tritt, nur_erde);
	if (tritt > 0.02) {
		vec3 m = nimm(p / 2.3 + 0.21, MAGER, s2);
		float w = hoehe(smoothstep(0.1, 0.72, tritt), s.z, s2.z);
		c = mix(c, m * lage.z * vec3(1.02, 1.08, 0.95), w);
		s = mix(s, s2, w);
		vec3 e = nimm(p / 1.7 + 0.43, ERDE, s2);
		w = hoehe(smoothstep(0.55, 1.0, tritt + (n2 - 0.5) * 0.25), s.z, s2.z);
		c = mix(c, e * vec3(1.05, 1.16, 1.25) * (0.85 + 0.3 * n1), w);
		s = mix(s, s2, w);
	}
	float weg = 0.0;
	if (k.a > 0.01) {
		vec3 e = nimm(p / 1.4, WEG, s2);
		weg = hoehe(smoothstep(0.2, 0.75, k.a + (n1 - 0.5) * 0.35 + (n2 - 0.5) * 0.25), s.z, s2.z);
		c = mix(c, e * (0.82 + 0.3 * lage.z * n1), weg);
		s = mix(s, s2, weg);
	}
	// Laub: Flecken unter den Bäumen, einzelne Blätter weiter draußen; auf dem Weg fegt es an den Rand
	float laub = k.g * (0.5 + 0.8 * herbst) * smoothstep(0.25, 0.75, n1 * 0.55 + vnoise(p * 0.8 + 60.0) * 0.45 + k.g * 0.3) * (1.0 - 0.7 * weg);
	if (laub > 0.03) {
		vec2 q = vec2(p.x * 0.6 - p.y * 0.8, p.x * 0.8 + p.y * 0.6);
		vec3 l = nimm(q / 1.25, LAUB, s2);
		l = mix(vec3(dot(l, vec3(0.35, 0.55, 0.1))) * vec3(1.35, 1.0, 0.5), l, 0.45);    // mehr Ocker, weniger Weinrot
		float deck = s2.z;
		float da = step(1.0 - clamp(laub * 1.15, 0.0, 0.85), hash21(floor(q / 0.31) + 3.0) * 0.4 + vnoise(q * 2.6) * 0.6);
		float w = smoothstep(0.35, 0.65, deck) * mix(laub, da, 1.0 - smoothstep(0.05, 0.2, px));
		c = mix(c, l * (0.75 + 0.5 * hash21(floor(q / 0.09))), w);
		s.xy = mix(s.xy, s2.xy, w);
		rauh = mix(rauh, 0.75, w);
	}
	// Unter den Halmen ist es dunkler
	if (weite > 0.0) {
		float d = distance(p, blick) / weite;
		c *= mix(1.0, mix(0.88, 1.0, smoothstep(0.1, 0.75, d)), (1.0 - tritt) * (1.0 - weg) * step(d, 1.0));
		if (fein && distance(p, blick) < DRUCK_MASS * 0.47) {      // plattes Gras zeigt weniger Schatten zwischen den Halmen und liegt dunkler da
			vec2 q = p / DRUCK_MASS * DRUCK_FELD - 0.5 + (n2 - 0.5) * 0.7;
			ivec2 g = ivec2(floor(q));
			vec2 f = smoothstep(0.0, 1.0, fract(q));
			float w = mix(mix(gedrueckt(g), gedrueckt(g + ivec2(1, 0)), f.x), mix(gedrueckt(g + ivec2(0, 1)), gedrueckt(g + ivec2(1, 1)), f.x), f.y) * (1.0 - weg);
			c = mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))) * vec3(0.95, 1.0, 0.45) * 0.72, w * 0.62);
			s.xy *= 1.0 - 0.6 * w;
		}
	}
	// Nässe: satter und dunkler; Erde und Weg glänzen, in den Trittstellen steht Wasser
	float nackt = max(weg, smoothstep(0.55, 0.95, tritt));
	c *= mix(1.0, mix(0.8, 0.6, nackt), wetness);
	rauh = mix(rauh, mix(0.62, 0.38, nackt), wetness);
	if (puddle > 0.01 && nackt > 0.2 && fein) {
		float pm = smoothstep(1.0 - puddle * 0.42, 1.05 - puddle * 0.42, vnoise(p * 0.9 + 3.0) * 0.7 + (1.0 - s.z) * 0.3) * nackt;
		c *= mix(1.0, 0.55, pm);
		rauh = mix(rauh, 0.04, pm);
		s.xy *= 1.0 - pm;
	}
	ALBEDO = c;
	ROUGHNESS = rauh;
	SPECULAR = mix(0.25, 0.5, wetness);
	if (fein) {
		vec2 nk = s.xy * (1.0 - smoothstep(0.03, 0.12, px));
		NORMAL = normalize((VIEW_MATRIX * vec4(nk.x, 1.0, -nk.y, 0.0)).xyz);
	}
}

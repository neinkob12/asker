// Wiese (Auftrag 67, docs/wiesen.md): was Boden und Halme gemeinsam wissen, damit beide dieselbe Farbe haben. Braucht `common.gdshaderinc` davor.
// Karte der Welt (tools/build_wiese.py): R Abstand zum Rand (1 = 2 m und mehr), G Laub, B zertreten, A Parkweg.
uniform sampler2D karte : filter_linear, repeat_disable;
const vec2 KARTE_AB = vec2(-660.0, -440.0);
const vec2 KARTE_MASS = vec2(1320.0, 770.0);
global uniform vec3 wind;                  // Richtung (x, z) und Stärke 0 bis 1
uniform float herbst = 0.45;               // 0 Sommer, 1 Winter: strohiger, blasser, mehr Laub (WieseBalance.HERBST)

const float HELL = 1.55;                   // die Fotos sind dunkler belichtet als die Straßen des Spiels

vec4 wiese_karte(vec2 p) {
	return textureLod(karte, (p - KARTE_AB) / KARTE_MASS, 0.0);
}

// x trocken, y Klee, z Helligkeit im Großen, w Wuchs (1 = Mittel)
vec4 wiese_lage(vec2 p) {
	float a = vnoise(p * 0.043 + 13.0);
	float b = vnoise(p * 0.19 + 41.0);
	float c = vnoise(p * 0.71 + 7.0);
	float dry = smoothstep(0.52, 0.82, a * 0.55 + b * 0.3 + c * 0.15 + herbst * 0.16);
	float klee = smoothstep(0.6, 0.72, vnoise(p * 0.24 + 91.0) * 0.7 + c * 0.3) * (1.0 - dry);
	return vec4(dry, klee, 0.8 + 0.4 * (b * 0.6 + a * 0.4), 0.72 + 0.6 * b + 0.25 * c - 0.3 * dry);
}

// Ton des Grases als Faktor auf Bild und Halm
vec3 wiese_ton(vec4 lage) {
	vec3 frisch = mix(vec3(0.86, 1.08, 0.8), vec3(0.9, 1.04, 0.86), herbst);
	vec3 stroh = vec3(1.5, 1.24, 1.1);
	return mix(frisch, stroh, lage.x * (0.45 + 0.4 * herbst)) * lage.z * HELL;
}

// Windwellen: Böen ziehen als Flecken über die Wiese. x = Neigung 0 bis gut 1
float wiese_boe(vec2 p, float t) {
	vec2 q = p - wind.xy * t * 4.6;
	float b = vnoise(q * 0.13) * 0.65 + vnoise(q * 0.41 + 17.0) * 0.35;
	return wind.z * (0.25 + 1.5 * smoothstep(0.35, 0.85, b));
}

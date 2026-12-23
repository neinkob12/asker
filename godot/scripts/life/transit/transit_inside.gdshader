shader_type spatial;
// Innenraum von Bahn und Bus in der Nähe (Auftrag 65, docs/bahn.md „Innenraum“). Oberflächen und Spuren wie in den Läden (shop_model.gdshader),
// drei Dinge sind anders: Die Spuren hängen am Fahrzeug statt am Ort (es fährt), das Licht der beiden Lichtbänder ist gerechnet statt als Lampe
// gesetzt, und der Gelenkboden knickt mit. Ecke wie in shop_model.gdshaderinc; das Kennzeichen 128 heißt hier an Leuchtendem „Türlicht“,
// sonst „Fahrerraum“ (kaum Licht).
render_mode cull_back;

#include "res://shaders/shop_model.gdshaderinc"

uniform sampler2DArray oberflaechen : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bilder : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float bend_half = 0.0;                    // Gelenk: halbe Länge in m (0 = steif)
uniform float licht_y = 2.76;                     // Höhe der Lichtbänder über der Unterkante
instance uniform float door = 0.0;                // Türlicht blinkt
instance uniform float kink = 0.0;                // Knick am Gelenk in rad

varying flat float v_art;
varying float v_kante;
varying vec3 v_farbe;
varying vec3 v_ort;                               // im Fahrzeugteil
varying vec3 v_wand;

const float BAND = 0.48;                          // Abstand der Lichtbänder von der Mitte

void vertex() {
	v_art = UV2.x;
	v_kante = UV2.y;
	v_farbe = COLOR.rgb;
	v_ort = VERTEX;
	v_wand = NORMAL;
	if (bend_half > 0.0) {
		float a = kink * 0.5 * VERTEX.z / bend_half;
		VERTEX = vec3(cos(a) * VERTEX.x, VERTEX.y, VERTEX.z - sin(a) * VERTEX.x);
	}
}

// Helligkeit durch die zwei langen Lichtbänder an der Decke (0 bis etwa 1).
float baender(vec3 ort, vec3 n) {
	float e = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 d = vec2((i == 0 ? -BAND : BAND) - ort.x, licht_y + 0.05 - ort.y);
		float r = length(d);
		e += max(dot(n.xy, d / r) * 0.85 + 0.15, 0.0) / (r + 0.45);
	}
	return e * 0.5;
}

void fragment() {
	int art = int(v_art);
	int feld = art & 63;
	float metall = float((art >> 6) & 1);
	float marke = float((art >> 7) & 1);
	float abnutzung = float((art >> 8) & 3) / 3.0;
	float rau = fract(v_art) / 0.98;
	float leuchten = COLOR.a * 4.0;
	float nah = 1.0 - smoothstep(3.0, 8.0, -VERTEX.z);
	vec3 c = aus_srgb(v_farbe);
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	bool stoff = feld == OBERFLAECHEN || feld == OBERFLAECHEN + 1;

	if (feld >= OBERFLAECHEN) {
		c *= textureGrad(bilder, vec3(UV, float(feld - OBERFLAECHEN)), ux, uy).rgb;
	} else {
		c *= textureGrad(oberflaechen, vec3(UV, float(feld)), ux, uy).rgb / MITTEL;
	}
	if (nah > 0.0 && (feld < OBERFLAECHEN || stoff)) {
		float mal = stoff ? 3.0 : 1.0;                    // der Sitzstoff leiht sich das Relief vom Gewebe
		vec3 t = textureGrad(relief, vec3(UV * mal, stoff ? 6.0 : float(feld)), ux * mal, uy * mal).rgb;
		rau = clamp(rau * mix(1.0, t.b * 2.0, nah), 0.04, 1.0);
		vec3 px = dFdx(VERTEX);
		vec3 py = dFdy(VERTEX);
		vec3 a = cross(py, NORMAL);
		vec3 b = cross(NORMAL, px);
		vec3 tu = a * ux.x + b * uy.x;
		vec3 tv = a * ux.y + b * uy.y;
		float gross = max(dot(tu, tu), dot(tv, tv));
		if (gross > 1e-20 && gross < 1e20) {
			float s = inversesqrt(gross) * sign(dot(px, a) + 1e-30) * nah;
			NORMAL = normalize(NORMAL + tu * s * (t.r * 2.0 - 1.0) - tv * s * (t.g * 2.0 - 1.0));
		}
	}

	if (nah > 0.0 && leuchten < 0.1 && !stoff) {
		vec3 s = spuren_an(v_ort, v_wand, 0.9);
		float viel = spuren * (0.35 + abnutzung);
		float kratz = s.r * clamp(viel, 0.0, 1.0) * nah;
		c = mix(c, c * 1.25 + (metall > 0.5 ? 0.05 : 0.09), kratz * (feld >= OBERFLAECHEN ? 0.30 : (feld == 14 ? 0.25 : 0.5)));
		rau = mix(rau, metall > 0.5 ? 0.6 : 0.8, kratz * 0.7);
		float kante = v_kante * smoothstep(0.0, 0.10, clamp(viel, 0.0, 1.0) * 0.85 - s.b) * nah;
		bool durch = feld == 14 && metall < 0.5;
		c = mix(c, min(metall > 0.5 ? c * 1.6 + 0.10 : c * 1.35 + 0.07, vec3(0.85)), kante * (durch ? 0.12 : 0.7));
		rau = mix(rau, metall > 0.5 ? 0.12 : (durch ? 0.25 : 0.7), kante);
		float finger = clamp(s.g * spuren * 0.30 * nah, 0.0, 1.0);
		rau = mix(rau, rau < 0.45 ? 0.55 : 0.3, finger * 0.8);
		c *= 1.0 - 0.12 * finger;
		c = mix(c, c * vec3(0.55, 0.45, 0.33), clamp(smoothstep(0.62, 0.0, s.b) * spuren * 0.07 * nah, 0.0, 0.85));
	}

	mat3 heim = transpose(mat3(MODEL_MATRIX)) * mat3(INV_VIEW_MATRIX);        // Blickraum → Fahrzeugteil (starre Lage)
	vec3 n = heim * NORMAL;
	vec3 r = heim * reflect(-VIEW, NORMAL);
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	float kabine = leuchten < 0.1 ? marke : 0.0;
	float hell = mix(1.0, 0.16, kabine);
	float licht = baender(v_ort, n);
	float an = mix(1.0, door, leuchten >= 0.1 ? marke : 0.0);
	vec3 env = raum_spiegel(normalize(r)) * mix(0.75, 1.0, night) * mix(1.0, 0.35, kabine);
	float blank = 1.0 - smoothstep(0.05, 0.6, rau);
	ALBEDO = c * mix(1.0, 0.45, metall);
	EMISSION = c * leuchten * mix(0.8, 1.0, night) * mix(0.03, 1.0, an);
	if (leuchten < 0.1) {
		EMISSION += c * vec3(1.0, 0.965, 0.90) * hell * (licht * mix(0.26, 0.62, night) + mix(0.03, 0.07, night) + max(-n.y, 0.0) * mix(0.02, 0.09, night)) * mix(1.0, 0.6, metall);
	}
	EMISSION += metall * c * mix(vec3(0.30), env, blank * 0.75 + 0.15) * 0.5 * hell;
	EMISSION += (1.0 - metall) * env * blank * (0.03 + 0.40 * f) * hell;
	ROUGHNESS = max(rau, 0.08);
	METALLIC = metall * 0.35;
	SPECULAR = mix(0.3, 0.65, blank);
}

// Figuren: Farbe aus einer kleinen Palette je Person, Licht und Oberfläche je Farb-Platz (Auftrag 55, Strang figures; Haut, Haar und
// Stoff neu am 22.12.2026).
// Die Vertexfarbe trägt den Farb-Platz (Rot, 0..255) und einen Schatten (Grün). UV und UV2.x tragen den Ort in der Ruhelage
// (x, y, z in Metern, wandern nicht mit der Animation): daran hängen Gewebe, Falten, Schmutz und Wunden.
// Blau, Alpha und UV2.y (`detail`) heißen je Platz etwas anderes (gesetzt in tools/people_head.py, people_hair.py, people_body.py):
//   Augen  Blau/Alpha = Ort in der Lidspalte bzw. auf der Iris (0..1)
//   Haut   Blau = Lippenrot 0..1, Alpha = 1 minus Rötung (Wangen, Nase, Ohren, Knöchel)
//   Brauen Blau = quer (0..1), Alpha = längs
//   Haar   Alpha = Dichte (1 geschlossen, 0 ausgefranst), detail = Ort quer zur Strähne in Metern
//   Stoff  Blau = Art (0 glatt, 0,5 Jeans, 1 Rippstrick), detail = Ort quer zur Rippe in Metern
// Plätze (Reihenfolge wie PersonLook.SLOTS): 0 skin, 1 hair, 2 top, 3 top2, 4 bottom, 5 shoes, 6 sole, 7 eyewhite, 8 iris, 9 lip,
// 10 frame, 11 hat, 12 hat2, 13 brow, 14 stubble, 15 bottom2, 16 lens, 17 badge, 18 layer, 19 layer2, 20 acc, 21 acc2, 22 metal,
// 23 tag, 24 tag2 (Namensschild, Knöpfe und Stifte der Mitarbeiter: glatter Kunststoff).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D pal : source_color, filter_nearest, repeat_disable;
uniform float lift = 0.0;            // nachts etwas aufhellen, damit Gesichter nicht absaufen
uniform float wet = 0.0;             // 0 trocken .. 1 nass (Stoff dunkler und glänzender)
uniform float wrinkle = 0.3;         // Alter der Haut: 0 glatt .. 1 faltig
uniform float grime = 0.0;           // Schmutz an Knien, Ellbogen, Saum und Schuhen
// Spuren der Arbeit (Auftrag 64, nur Mitarbeiter; 0 = aus, Passanten bleiben wie bisher)
uniform vec4 stain_color : source_color = vec4(0.05, 0.045, 0.04, 0.0);      // Flecken auf der Vorderseite, Alpha = Stärke
uniform vec4 dust_color : source_color = vec4(0.93, 0.90, 0.84, 0.0);        // Wischer und Staub (Mehl, Erde, abgewischte Hände)
uniform float stain_seed = 0.0;
uniform float ink = 0.0;             // Tattoos auf den Unterarmen
uniform float smooth_amount = 1.0;   // 0 = ganz flach schattiert (alter Stil), 1 = weiche Normalen aus dem Baukasten
// Wunden (gehört Strang gore): je Eintrag xyz = Ort in der Ruhelage des Modells, w = Radius in Metern (0 = aus)
uniform vec4 wounds[8];
uniform vec4 wound_color : source_color = vec4(0.30, 0.02, 0.03, 1.0);
uniform float wound_amount = 1.0;
// Je Figur: Blick der Augen (in der Ebene des Kopfes, -1..1), Lidschlag (0 offen .. 1 zu), Achsen des Kopfes
instance uniform vec2 gaze = vec2(0.0);
instance uniform float blink = 0.0;
instance uniform vec3 head_r = vec3(1.0, 0.0, 0.0);
instance uniform vec3 head_u = vec3(0.0, 1.0, 0.0);

varying float slot_f;
varying float shade_f;
varying vec3 rest;
varying float detail;
varying vec2 aux;                   // Blau und Alpha der Eckpunktfarbe (Bedeutung je Platz, siehe oben)

const float KNEE_Y = 0.53;
const float ELBOW_X = 0.466;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x), mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x), mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash31(vec3(i, 7.0)), hash31(vec3(i + vec2(1, 0), 7.0)), f.x), mix(hash31(vec3(i + vec2(0, 1), 7.0)), hash31(vec3(i + vec2(1, 1), 7.0)), f.x), f.y);
}

// Normale nach einer Höhe h (Meter) kippen, ohne Tangenten (aus den Ableitungen im Bild)
vec3 bump(vec3 n, vec3 p, float h) {
	vec3 px = dFdx(p);
	vec3 py = dFdy(p);
	vec3 r1 = cross(py, n);
	vec3 r2 = cross(n, px);
	float det = dot(px, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(max(abs(det), 1e-12) * n - g);
}

void vertex() {
	slot_f = COLOR.r * 255.0;
	shade_f = COLOR.g;
	rest = vec3(UV, UV2.x);
	detail = UV2.y;
	aux = vec2(COLOR.b, COLOR.a);
	if (int(slot_f + 0.5) == 8) {
		// Die Iris folgt dem Blick: ein Stück in der Ebene des Kopfes verschieben
		VERTEX += (head_r * gaze.x + head_u * gaze.y) * 0.0046;
	}
}

void fragment() {
	int s = int(slot_f + 0.5);
	vec3 c = texelFetch(pal, ivec2(s, 0), 0).rgb;
	vec3 skin_c = texelFetch(pal, ivec2(0, 0), 0).rgb;
	bool is_skin = s == 0 || s == 9;
	bool is_eye = s == 7 || s == 8;
	bool is_cloth = s == 2 || s == 3 || s == 4 || s == 15 || s == 18 || s == 19 || s == 20 || s == 21 || s == 11 || s == 12;
	bool cut = false;                   // erst am Ende verwerfen: die Ableitungen im Bild brauchen alle Nachbarpunkte
	vec3 n = normalize(NORMAL);
	if (smooth_amount < 0.99) {
		vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		n = normalize(mix(flat_n * sign(dot(flat_n, n) + 1e-5), n, smooth_amount));
	}
	float rough = 0.86;
	float spec = 0.18;
	float metallic = 0.0;
	vec3 back = vec3(0.0);
	float rim = 0.0;
	float px_m = fwidth(rest.x) + fwidth(rest.y) + fwidth(rest.z);      // Meter je Bildpunkt: feine Muster blenden damit aus
	float fine = clamp(1.4 - px_m * 700.0, 0.0, 1.0);
	float mid = clamp(1.4 - px_m * 130.0, 0.0, 1.0);
	// Gesicht in Millimetern (wie tools/people_head.py): Kinn 0, Augen 114, Haaransatz 185
	float fx = abs(rest.x) / 0.001075;
	float fy = (rest.y - 1.575) / 0.001059;

	if (is_skin) {
		rough = 0.58;
		spec = 0.34;
		rim = 0.4;
		back = vec3(0.10, 0.035, 0.02);
		float n1 = vnoise(rest * 85.0);
		float n2 = fine > 0.0 ? vnoise(rest * 420.0) : 0.5;
		c *= 1.0 - 0.07 * (n1 - 0.5) - 0.05 * fine * (n2 - 0.5);
		// Rötung und durchscheinendes Blut: Wangen, Nase, Ohren, Knöchel
		float warm = clamp(1.0 - aux.y, 0.0, 1.0) * (0.75 + 0.5 * n1);
		c = mix(c, c * vec3(1.10, 0.76, 0.71), 0.62 * warm);
		rough = mix(rough, 0.50, warm * 0.6);
		if (fy > 0.0 && fy < 190.0 && rest.z > 0.03 && fx < 75.0 && wrinkle > 0.02) {
			// Falten: Stirn, Augenwinkel, Tränensack, Nase zum Mund (Tiefe wächst mit dem Alter)
			float wob = (n1 - 0.5) * 6.0;
			float fore = pow(0.5 + 0.5 * sin((fy + wob - fx * fx * 0.004) * 0.62), 6.0) * smoothstep(142.0, 152.0, fy) * smoothstep(182.0, 170.0, fy) * smoothstep(52.0, 30.0, fx);
			float crow = pow(0.5 + 0.5 * sin((fy - 112.0) / max(fx - 34.0, 4.0) * 16.0), 5.0) * smoothstep(46.0, 50.0, fx) * smoothstep(64.0, 54.0, fx) * smoothstep(16.0, 8.0, abs(fy - 112.0));
			float fold = smoothstep(2.6, 0.0, abs(fx - (20.0 + (76.0 - fy) * 0.42))) * smoothstep(80.0, 72.0, fy) * smoothstep(38.0, 52.0, fy);
			float bag = smoothstep(1.8, 0.0, abs(fy - 101.5 + (fx - 32.0) * (fx - 32.0) * -0.018)) * smoothstep(15.0, 9.0, abs(fx - 32.0));
			float lines = clamp(fore * 0.8 + crow * 0.7 + fold * 0.9 + bag * 0.7, 0.0, 1.0) * mid * wrinkle;
			c *= 1.0 - 0.26 * lines;
			n = bump(n, VERTEX, -0.0007 * lines);
			c = mix(c, c * vec3(0.90, 0.80, 0.72), 0.55 * smoothstep(0.62, 0.8, vnoise(rest * 150.0)) * smoothstep(0.5, 1.0, wrinkle));
		}
		// Lippen
		float lip = s == 9 ? 1.0 : smoothstep(0.25, 0.75, aux.x);
		if (lip > 0.0) {
			vec3 lc = texelFetch(pal, ivec2(9, 0), 0).rgb;
			c = mix(c, lc * (0.92 + 0.16 * vnoise(vec3(rest.x * 900.0, rest.y * 120.0, 0.0))), lip * 0.88);
			rough = mix(rough, 0.38, lip);
			spec = mix(spec, 0.5, lip);
		}
	} else if (s == 1) {
		// Haar: Strähnen laufen längs, `detail` misst quer dazu
		float along = rest.y + rest.z * 0.6;
		float s1 = vnoise2(vec2(detail * 1100.0, along * 26.0));
		float s2 = vnoise2(vec2(detail * 260.0, along * 9.0 + 3.0));
		s1 = mix(0.5, s1, clamp(1.5 - fwidth(detail) * 900.0, 0.0, 1.0));
		float st = s1 * 0.55 + s2 * 0.45;
		if (aux.y < 0.97 && st * 0.9 + 0.08 > aux.y) {
			cut = true;
		}
		c *= 0.62 + 0.70 * st;
		n = bump(n, VERTEX, 0.0016 * s2 + 0.0004 * s1);
		rough = 0.50 - 0.14 * s2;
		spec = (0.30 + 0.35 * st) * (1.0 - 0.6 * aux.x);     // Locken (aux.x 1) glänzen matter
		rough = mix(rough, 0.78, aux.x);
		rim = 0.25;
	} else if (s == 13) {
		// Brauen und Wimpern: einzelne schräge Haare, am Rand ausgefranst
		float w = aux.y * 34.0 - (aux.x - 0.5) * 5.0;
		float h = vnoise2(vec2(w * 1.6, 2.0)) * 0.6 + vnoise2(vec2(w * 0.7, aux.x * 3.0)) * 0.4;
		float edge = abs(aux.x - 0.5) * 2.0;
		float ends = smoothstep(0.0, 0.10, aux.y) * smoothstep(1.0, 0.86, aux.y);
		if (edge > 0.30 + 0.75 * h * (0.5 + 0.5 * ends)) {
			cut = true;
		}
		c *= 0.75 + 0.5 * h;
		rough = 0.6;
	} else if (s == 14) {
		// Stoppeln: Punkte auf der Haut, am Rand läuft der Bart in die Haut aus
		float d1 = vnoise(rest * 620.0);
		float dots = mix(0.5, smoothstep(0.35, 0.75, d1), fine);
		c = mix(skin_c, c * (0.75 + 0.3 * vnoise(rest * 60.0)), clamp(aux.y * (0.55 + 0.75 * dots), 0.0, 1.0));
		rough = 0.66;
		spec = 0.25;
		back = vec3(0.06, 0.02, 0.012);
	} else if (is_eye) {
		vec2 q = (aux - 0.5) * 2.0;
		float open_y;                                   // Höhe in der Lidspalte: 0 Unterlid .. 1 Oberlid
		if (s == 8) {
			float rr = length(q);
			if (rr > 1.0) {
				cut = true;
			}
			open_y = (q.y * 6.2 + 4.9) / 10.3;
			float ang = atan(q.y, q.x);
			float fib = vnoise2(vec2(ang * 9.0, rr * 2.0));
			c *= mix(0.75, 1.35, fib) * mix(1.25, 0.8, smoothstep(0.35, 0.95, rr));
			c *= mix(1.0, 0.28, smoothstep(0.80, 1.0, rr));                     // dunkler Rand
			c *= smoothstep(0.34, 0.42, rr);                                   // Pupille
			c = mix(c, vec3(1.0), 0.9 * smoothstep(0.21, 0.13, length(q - vec2(0.34, 0.40))));
			rough = 0.08;
		} else {
			open_y = aux.y;
			c = mix(c, vec3(0.80, 0.42, 0.36), 0.42 * smoothstep(0.55, 1.0, abs(q.x)));       // Augenwinkel
			c *= 0.95 - 0.07 * vnoise(rest * 300.0);
			rough = 0.28;
		}
		spec = s == 8 ? 0.7 : 0.4;
		c *= mix(1.0, 0.34, smoothstep(0.48, 1.02, open_y)) * mix(0.86, 1.0, smoothstep(0.0, 0.22, open_y));                       // Schatten des Oberlids
		// Lidschlag: das Oberlid kommt als Haut herunter, mit dem Wimpernrand davor
		float lid = 1.12 - 1.25 * blink;
		if (blink > 0.02 && open_y > lid) {
			c = mix(skin_c * vec3(0.92, 0.84, 0.80), vec3(0.05, 0.035, 0.03), smoothstep(0.13, 0.03, open_y - lid));
			rough = 0.6;
			spec = 0.3;
		}
	} else if (s == 16) {
		rough = 0.06;
		spec = 1.0;
		c *= 0.8;
	} else if (s == 22 || s == 17) {
		rough = 0.32;
		metallic = 0.8;
		spec = 0.6;
	} else if (is_cloth) {
		rough = 0.88;
		spec = 0.14;
		rim = 0.14;
		float weave = fine > 0.0 ? sin(rest.x * 1050.0) * sin(rest.y * 1050.0 + rest.z * 140.0) * 0.5 + 0.5 : 0.5;
		float fibre = vnoise(rest * 210.0);
		c *= 1.0 - 0.10 * fine * (weave - 0.5) - 0.09 * mid * (fibre - 0.5);
		// Kleine Falten als Relief: quer zum Ärmel um den Ellbogen, quer zum Bein an Knie, Schritt und Saum, schräg am Rumpf
		float ax = abs(rest.x);
		float sleeve = step(1.25, rest.y) * step(0.24, ax);
		float leg = step(rest.y, 0.93) * (1.0 - sleeve);
		vec3 fp = sleeve > 0.5 ? vec3(rest.x * 36.0 + rest.y * 13.0, rest.y * 11.0, rest.z * 13.0)
				: (leg > 0.5 ? vec3(rest.x * 11.0 + 5.0, rest.y * 21.0 + rest.z * 16.0, rest.z * 10.0) : vec3(rest.x * 10.0, rest.y * 15.0 + ax * 12.0, rest.z * 10.0));
		// Zwischen den Bereichen (Schulter, Hüfte) laufen sie aus, dort ist die Ruhelage gestaucht
		float amt = sleeve > 0.5 ? smoothstep(0.24, 0.34, ax) * (0.12 + 0.75 * smoothstep(0.13, 0.0, abs(ax - ELBOW_X)))
				: (leg > 0.5 ? smoothstep(0.93, 0.86, rest.y) * (0.08 + 0.55 * smoothstep(0.12, 0.0, abs(rest.y - KNEE_Y)) + 0.6 * smoothstep(0.28, 0.08, rest.y) + 0.35 * smoothstep(0.74, 0.86, rest.y))
				: 0.28 * smoothstep(0.93, 1.00, rest.y) * smoothstep(0.20, 0.13, ax));
		if (s == 20 || s == 21) {
			amt *= 0.3;                   // Taschen sind steifer
		}
		float knit = smoothstep(0.75, 1.0, aux.x);
		float f1 = vnoise(fp);
		float fold = 1.0 - abs(2.0 * f1 - 1.0);
		float h = 0.0060 * amt * fold * fold * (1.0 - knit);
		c *= 1.0 - 0.12 * amt * (0.45 - fold) * (1.0 - knit);
		if (knit > 0.0) {
			float rib = 0.5 + 0.5 * sin(detail * 1150.0);
			float rib_aa = clamp(1.5 - fwidth(detail) * 420.0, 0.0, 1.0);
			c *= 1.0 - 0.30 * knit * rib_aa * (1.0 - rib);
			h += 0.0009 * knit * rib_aa * rib;
		}
		n = bump(n, VERTEX, h);
		float denim = smoothstep(0.25, 0.45, aux.x) * (1.0 - knit);
		if (denim > 0.0) {
			// Jeans: Köper und ausgewaschene Stellen auf Oberschenkel und Knie
			float twill = 0.5 + 0.5 * sin((rest.y + abs(rest.x) * 0.8 + rest.z * 0.8) * 1500.0);
			c *= 1.0 + denim * (0.16 * fine * (twill - 0.5) + 0.20 * (fibre - 0.5) * mid);
			float worn = smoothstep(0.0, 0.075, rest.z + 0.015) * smoothstep(0.38, 0.60, rest.y) * smoothstep(0.92, 0.74, rest.y) * smoothstep(0.085, 0.0, abs(abs(rest.x) - 0.10));
			c = mix(c, c * 1.35 + vec3(0.035, 0.04, 0.045), denim * worn * (0.45 + 0.4 * fold));
		}
	} else if (s == 23 || s == 24) {
		rough = 0.34;
		spec = 0.45;
	} else if (s == 5 || s == 6) {
		rough = s == 6 ? 0.9 : 0.52;
		spec = 0.32;
		c *= 1.0 - 0.12 * (vnoise(rest * 95.0) - 0.5);
	}

	// Spuren der Arbeit: Spritzer und Tropfen vorn am Bauch, Wischer an der Hüfte, wo man die Hände abstreift
	if (stain_color.a + dust_color.a > 0.01 && is_cloth) {
		vec3 q = rest + vec3(stain_seed * 3.7, stain_seed * 1.3, 0.0);
		float front = smoothstep(0.02, 0.07, rest.z) * smoothstep(1.42, 1.20, rest.y) * smoothstep(0.50, 0.72, rest.y) * step(abs(rest.x), 0.26);
		float cuffs = smoothstep(0.44, 0.50, abs(rest.x)) * step(1.30, rest.y);
		float where = max(front, cuffs * 0.55);
		float big = smoothstep(0.66, 0.74, vnoise(q * 21.0) * 0.75 + vnoise(q * 63.0) * 0.25);
		float drops = smoothstep(0.80, 0.86, vnoise(q * 74.0));
		float ring = big * (0.72 + 0.28 * vnoise(q * 160.0));
		float st = clamp(ring + 0.85 * drops, 0.0, 1.0) * where * stain_color.a;
		c = mix(c, stain_color.rgb * (0.8 + 0.4 * vnoise(q * 40.0)), st);
		rough = mix(rough, 0.62, st);
		float wipe = smoothstep(0.42, 0.80, vnoise(vec3(q.x * 46.0, q.y * 9.0, q.z * 20.0))) * (0.55 + 0.45 * vnoise(q * 130.0));
		float hip = smoothstep(0.16, 0.05, abs(rest.y - 0.96)) * smoothstep(0.04, 0.10, abs(rest.x)) * smoothstep(-0.02, 0.05, rest.z);
		c = mix(c, dust_color.rgb, clamp(wipe * (0.95 * hip + 0.40 * front + 0.5 * cuffs), 0.0, 0.85) * dust_color.a);
	}
	if (ink > 0.01 && s == 0 && abs(rest.x) > 0.33 && abs(rest.x) < 0.655 && rest.y > 1.2) {
		// Tattoos: verwaschene blauschwarze Formen auf dem Unterarm, keine lesbaren Zeichen
		vec3 q = vec3(rest.x * 24.0 + stain_seed, rest.y * 34.0, rest.z * 34.0);
		float a1 = abs(vnoise(q) - 0.5);
		float lines = smoothstep(0.055, 0.025, a1) + 0.55 * smoothstep(0.60, 0.68, vnoise(q * 0.7 + 9.0));
		float ends = smoothstep(0.33, 0.37, abs(rest.x)) * smoothstep(0.655, 0.62, abs(rest.x));
		c = mix(c, vec3(0.055, 0.07, 0.085), clamp(lines, 0.0, 1.0) * ends * ink * 0.72);
	}

	// Schmutz: Knie, Ellbogen, Saum der Hose, Schuhe
	if (grime > 0.01 && (is_cloth || s == 5 || s == 6)) {
		float knee = smoothstep(0.11, 0.0, abs(rest.y - KNEE_Y));
		float elbow = smoothstep(0.09, 0.0, abs(abs(rest.x) - ELBOW_X)) * step(1.30, rest.y);
		float hem = smoothstep(0.30, 0.04, rest.y);
		float gn = vnoise(rest * 85.0);
		float amt = clamp((knee * 0.7 + elbow * 0.6 + hem * 0.8) * (0.3 + gn) * grime * 1.2, 0.0, 0.42);
		c = mix(c, c * vec3(0.55, 0.48, 0.40) + vec3(0.03, 0.02, 0.01), amt);
		rough = mix(rough, 0.95, amt);
	}
	// Nässe: Stoff dunkler, alles glänzt
	if (wet > 0.01) {
		c *= 1.0 - 0.28 * wet * (is_skin ? 0.3 : 1.0);
		rough = mix(rough, is_skin ? 0.42 : 0.38, wet);
		spec = mix(spec, 0.6, wet);
	}
	// Wunden (Strang gore)
	for (int i = 0; i < 8; i++) {
		float r = wounds[i].w;
		if (r > 0.0) {
			float m = smoothstep(r, r * 0.5, distance(rest, wounds[i].xyz)) * wound_amount;
			c = mix(c, wound_color.rgb, m * 0.92);
			rough = mix(rough, 0.2, m);
			spec = mix(spec, 0.8, m);
		}
	}
	if (cut) {
		discard;
	}
	NORMAL = n;
	ALBEDO = c * shade_f;
	EMISSION = c * shade_f * lift;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metallic;
	RIM = rim * 0.4;
	RIM_TINT = 0.5;
	BACKLIGHT = back;
}

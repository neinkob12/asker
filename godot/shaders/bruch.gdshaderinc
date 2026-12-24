// Zerbrochene Scheiben (Auftrag 67, docs/details.md): Risse, Löcher und Glasreste, gerechnet in den Shadern, die das Glas ohnehin zeichnen
// (Ladenfront, echte Ladenscheibe, Hausfassade). Die Liste füllt scripts/details/panes.gd, ohne kaputte Scheibe in der Nähe ist sie leer.
const int BRUCH_MAX = 32;
uniform int bruch_zahl = 0;
// je Scheibe vier Werte:  [Mitte xyz, Gier]  [halbe Breite, halbe Höhe, Zufall, Stärke 1]  [Treffer 1 xy, Treffer 2 xy]  [Treffer 3 xy, Stärke 2, Stärke 3]
// Stärke: 0 = kein Treffer, 1 = Loch mit Rissen, 2 = herausgefallen
uniform vec4 bruch[128];
// Immer 3. Als Zahl von außen, damit der Übersetzer die Schleifen unten nicht ausrollt: Der Hausfassaden-Shader brauchte sonst Minuten zum Bauen.
uniform int bruch_drei = 3;

float bruch_h(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

// Welche kaputte Scheibe liegt an diesem Punkt? `strahl`: der Punkt liegt hinter der Scheibe, dann zählt der Schnitt des Blicks mit ihr.
int bruch_finden(vec3 w, vec3 auge, bool strahl, out vec2 q) {
	q = vec2(0.0);
	for (int i = 0; i < min(bruch_zahl, BRUCH_MAX); i++) {
		vec4 a = bruch[i * 4];
		vec4 b = bruch[i * 4 + 1];
		vec3 d = w - a.xyz;
		if (dot(d, d) > b.x * b.x + b.y * b.y + 1.5) {
			continue;
		}
		vec3 tx = vec3(cos(a.w), 0.0, -sin(a.w));
		vec3 n = vec3(sin(a.w), 0.0, cos(a.w));
		if (strahl) {
			vec3 v = w - auge;
			float vn = dot(v, n);
			if (abs(vn) < 1e-4) {
				continue;
			}
			d = auge + v * (dot(a.xyz - auge, n) / vn) - a.xyz;
		} else if (abs(dot(d, n)) > 0.7) {
			continue;
		}
		q = vec2(dot(d, tx), d.y);
		if (abs(q.x) < b.x && abs(q.y) < b.y) {
			return i;
		}
	}
	return -1;
}

// Glasreste im Rahmen: Zacke an einer Kante. s = entlang der Kante, d = Abstand von ihr, h = größte Höhe. Gibt (Höhe der Zacke − d) zurück.
float bruch_zacke(float s, float d, float h, float z) {
	float best = -1.0;
	for (int k = 0; k < bruch_drei - 1; k++) {
		float weit = k == 0 ? 0.31 : 0.13;
		float x = s / weit + z * 7.3 + float(k) * 0.37;
		float c = floor(x);
		float f = fract(x);
		float r = bruch_h(c + z * 31.0 + float(k) * 57.0);
		float hoch = r < 0.42 ? 0.05 : h * (k == 0 ? 1.0 : 0.45) * (0.35 + 0.65 * bruch_h(c * 3.1 + z * 13.0));
		float spitze = 0.15 + 0.7 * bruch_h(c * 5.7 + z * 3.0);
		float form = f < spitze ? f / spitze : (1.0 - f) / (1.0 - spitze);
		best = max(best, hoch * form * (0.82 + 0.18 * form) + 0.008 - d);
	}
	return best;
}

// Bild der Scheibe `i` am Punkt q; lo..hi: das Glasfeld darum (zwischen den Hölzern), nur Treffer in diesem Feld zählen.
//   x = 1: hier ist kein Glas mehr     y = heller Riss oder Bruchkante (0 bis 1)     zw = Kippung des Splitters (für die Spiegelung)
vec4 bruch_bild(int i, vec2 q, vec2 lo, vec2 hi, float px) {
	vec4 b = bruch[i * 4 + 1];
	vec4 c = bruch[i * 4 + 2];
	vec4 e = bruch[i * 4 + 3];
	vec4 aus = vec4(0.0);
	for (int k = 0; k < bruch_drei; k++) {
		vec2 h = k == 0 ? c.xy : (k == 1 ? c.zw : e.xy);
		float st = k == 0 ? b.w : (k == 1 ? e.z : e.w);
		if (st < 0.5 || h.x < lo.x || h.x > hi.x || h.y < lo.y || h.y > hi.y) {
			continue;
		}
		float z = b.z + float(k) * 0.31;
		vec2 d = q - h;
		float r = length(d);
		if (st > 1.5) {
			// herausgefallen: nur an den Kanten steht noch etwas
			float rest = -1.0;
			for (int kante = 0; kante <= bruch_drei; kante++) {
				float am = kante == 0 ? q.y - lo.y : (kante == 1 ? hi.y - q.y : (kante == 2 ? q.x - lo.x : hi.x - q.x));
				rest = max(rest, bruch_zacke((kante < 2 ? q.x : q.y) + float(kante) * 3.0, am, kante == 0 ? 0.30 : 0.19, z + float(kante) * 0.2));
			}
			aus.x = max(aus.x, step(rest, 0.0));
			float grat = 1.0 - smoothstep(0.003, 0.0055 + px, abs(rest - 0.003));
			aus.y = max(aus.y, grat * clamp(0.006 / max(px, 0.006), 0.12, 1.0) * 0.8);
			aus.zw += (vec2(bruch_h(floor(q.x * 5.0) + z), bruch_h(floor(q.y * 5.0) + z * 3.0)) - 0.5) * 0.5;
			continue;
		}
		// Loch mit Strahlen und Ringen
		float n = 11.0 + floor(bruch_h(z * 9.0) * 5.0);
		float winkel = atan(d.y, d.x) / 6.2831853 + 0.5;
		float weit = 0.42 + 0.4 * bruch_h(z * 17.0);
		float krumm = (bruch_h(floor(r * 9.0) + z * 5.0) - 0.5) * 0.10 * smoothstep(0.08, 0.3, r);
		float w = winkel * n + krumm;
		float strahl = floor(w + 0.5);
		float versatz = (bruch_h(mod(strahl, n) * 1.7 + z * 23.0) - 0.5) * 0.55;
		float dw = abs(w - strahl - versatz);
		float lang = weit * (0.35 + 0.95 * bruch_h(mod(strahl, n) * 2.9 + z * 11.0));
		float linie = dw / n * 6.2831853 * r;
		float dick = 0.0011 + 0.0012 * (1.0 - r / max(lang, 0.01));
		float riss = (1.0 - smoothstep(dick, dick + px * 0.7 + 0.0006, linie)) * step(r, lang) * clamp(dick * 2.6 / max(px, 0.002), 0.18, 1.0);
		// Ringe: gerade Stücke zwischen den Strahlen
		float feld = floor(w - versatz);
		float mitte = fract(w - versatz) - 0.5;
		float gr = r * cos(mitte / n * 6.2831853);
		float ring = log2(max(gr, 0.012) / 0.03) * 1.25 + (bruch_h(mod(feld, n) * 3.7 + z * 7.0) - 0.5) * 0.5;
		float rn = floor(ring + 0.5);
		float dr = abs(ring - rn) * gr * 0.55;
		float da = step(0.38 + rn * 0.07, bruch_h(mod(feld, n) * 5.3 + rn * 9.1 + z)) * step(gr, weit * 0.8);
		riss = max(riss, (1.0 - smoothstep(0.0011, 0.0017 + px * 0.7, dr)) * da * clamp(0.0028 / max(px, 0.002), 0.18, 1.0));
		// zermahlenes Glas um das Loch
		float mehl = (1.0 - smoothstep(0.018, 0.05 + 0.03 * bruch_h(mod(strahl, n) + z), r)) * (0.55 + 0.45 * bruch_h(floor(q.x * 260.0) + floor(q.y * 260.0) * 17.0));
		aus.y = max(aus.y, max(riss, mehl * 0.85));
		aus.x = max(aus.x, step(r, 0.013 + 0.006 * bruch_h(mod(strahl, n) * 7.0 + z)));
		if (r < weit) {
			aus.zw += (vec2(bruch_h(mod(feld, n) * 11.0 + rn * 3.0 + z), bruch_h(mod(feld, n) * 13.0 + rn * 5.0 + z)) - 0.5) * 0.22;
		}
	}
	aus.y *= 1.0 - step(0.5, aus.x) * 1.0;
	return aus;
}

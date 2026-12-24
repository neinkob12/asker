// Ein Fenster, an dem gerade etwas geschieht (Auftrag 69, docs/hausleben.md): Flügel gehen nach innen auf, Rollläden herunter, Vorhänge zu, Licht an und aus.
// Ein flaches Rechteck dicht vor der Wand; die Tiefe rechnet der Sehstrahl wie in fassade.gdshader. Solange nur Rollladen oder Vorhang wirken, bleibt der Rest frei
// und man sieht das Fenster der Wand darunter.
// INSTANCE_CUSTOM = (Flügel 0..1, Rollladen 0..1, Vorhang 0..1, Licht: 0 wie die Wand, 0,5 dunkel, 1 an), COLOR = (Laibung, Form: 0 gerade, 0,5 flacher Bogen, 1 rund)
shader_type spatial;
render_mode cull_back, shadows_disabled;

#include "res://shaders/common.gdshaderinc"

global uniform vec3 wind;
uniform float night : hint_range(0.0, 1.0) = 0.0;

varying flat vec4 z;          // Zustand
varying flat vec4 f;          // Farbe der Laibung, Form
varying flat vec2 mass;       // halbe Breite, Höhe
varying flat vec3 v_t;
varying flat vec3 v_n;
varying flat float id;
varying vec3 v_w;
varying vec2 p;

const float D = 0.15;

void vertex() {
	z = INSTANCE_CUSTOM;
	f = COLOR;
	mass = vec2(length(MODEL_MATRIX[0].xyz) * 0.5, length(MODEL_MATRIX[1].xyz));
	v_t = normalize(MODEL_MATRIX[0].xyz);
	v_n = normalize(MODEL_MATRIX[2].xyz);
	id = hash21(floor(MODEL_MATRIX[3].xz * 3.0) + floor(MODEL_MATRIX[3].y * 3.0) * 0.37);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	p = vec2(VERTEX.x * 2.0 * mass.x, VERTEX.y * mass.y);
}

float bogen(float x) {
	float hw = mass.x;
	float rise = f.a < 0.25 ? 0.0 : (f.a < 0.75 ? 0.16 * mass.y / 1.9 : hw);
	if (rise <= 0.0) {
		return mass.y;
	}
	float r = (hw * hw + rise * rise) / (2.0 * rise);
	return mass.y - r + sqrt(max(r * r - x * x, 0.0));
}

void fragment() {
	if (p.y > bogen(p.x)) {
		discard;
	}
	float hw = mass.x;
	float px = max(fwidth(p.x), fwidth(p.y));
	vec3 V = normalize(CAMERA_POSITION_WORLD - v_w);
	float vz = max(dot(V, v_n), 0.06);
	vec2 s = vec2(-dot(V, v_t), -V.y) / vz;
	bool ganz = z.x > 0.001 || z.w > 0.25;          // das ganze Fenster kommt von hier
	vec3 weiss = vec3(0.70, 0.69, 0.66);
	vec3 c = vec3(0.0);
	vec3 e = vec3(0.0);
	vec3 n = v_n;
	float rough = 0.6;
	float spec = 0.3;
	bool da = false;
	float ao = 1.0;

	// Laibung bis zum Rahmen
	float tx = abs(s.x) > 1e-4 ? (sign(s.x) * hw - p.x) / s.x : 1e3;
	float ty = s.y < -1e-4 ? -p.y / s.y : (s.y > 1e-4 ? (bogen(p.x) - p.y) / s.y : 1e3);
	float t = min(tx, ty);

	// Rollladen: läuft 6 cm hinter der Wand, unten die Schiene
	float zr = 0.06;
	vec2 r = p + s * zr;
	float unten = mass.y * (1.0 - z.y) - (z.y > 0.0 ? 0.0 : -1.0);
	if (z.y > 0.002 && t > zr && r.y > unten) {
		float lam = fract((r.y - unten) / 0.052);
		c = mix(vec3(0.56, 0.55, 0.51), vec3(0.42, 0.40, 0.37), step(0.55, id));
		c *= mix(0.86, 0.62 + 0.45 * lam, 1.0 - smoothstep(0.01, 0.03, px));
		c *= r.y - unten < 0.05 ? 0.7 : 1.0;
		n = normalize(v_n + vec3(0.0, (0.5 - lam) * 0.5, 0.0) * (1.0 - smoothstep(0.01, 0.03, px)));
		// Licht aus dem Zimmer zwischen den Lamellen, solange er noch nicht ganz zu ist
		ao = 0.9;
		da = true;
	}
	if (!da && ganz) {
		if (t < D) {
			c = f.rgb * 0.9;
			n = tx < ty ? v_t * -sign(s.x) : vec3(0.0, -sign(s.y), 0.0);
			ao = mix(1.0, 0.55, t / D);
			da = true;
		} else {
			vec2 h = p + s * D;
			float rand = min(hw - abs(h.x), min(bogen(h.x) - h.y, h.y));
			float an = z.w > 0.75 ? 1.0 : 0.0;
			vec3 warm = mix(vec3(1.0, 0.62, 0.30), vec3(0.96, 0.86, 0.68), id);
			float win = z.x * 1.35;                                // Winkel der Flügel
			float cw = cos(win);
			float sw = sin(win);
			float wb = hw - 0.055;
			float glas = 0.0;
			if (rand < 0.055) {
				c = weiss * (0.9 + 0.1 * step(0.04, rand));
				da = true;
			}
			// Flügel links und rechts, jeder dreht um seine Bänder nach innen
			for (int k = 0; k < 2 && !da; k++) {
				float sg = k == 0 ? 1.0 : -1.0;
				float nenner = s.x * sw + sg * cw;
				if (abs(nenner) < 1e-3) {
					continue;
				}
				float u = (sg * wb - p.x - s.x * D) / nenner;
				float tiefe = D + sw * u;
				float y = p.y + s.y * tiefe;
				if (u < 0.0 || u > wb || y < 0.055 || y > bogen(sg * wb * 0.6) - 0.055) {
					continue;
				}
				float holz = min(min(u, wb - u), min(y - 0.055, bogen(sg * wb * 0.6) - 0.055 - y));
				if (holz < 0.055 || abs(y - mass.y * 0.7) < 0.022) {
					c = weiss * (0.78 + 0.22 * cw);
					n = normalize(v_n * cw - v_t * sg * sw);
					da = true;
				} else {
					glas = max(glas, 0.16 + 0.10 * sw);
				}
			}
			if (!da) {
				// Zimmer
				vec3 ro = vec3(h, 0.0);
				vec3 rd = vec3(s, 1.0);
				float zb = 1.9;
				float hoch = 1.75;                                  // Decke über der Fensterbank
				float b1 = (sign(rd.x) * zb - ro.x) / (abs(rd.x) < 1e-3 ? 1e-3 : rd.x);
				float b2 = ((rd.y > 0.0 ? max(hoch, mass.y + 0.2) : -0.9) - ro.y) / (abs(rd.y) < 1e-3 ? 1e-3 : rd.y);
				float b = min(min(abs(b1), abs(b2)), 3.4);
				vec3 q = ro + rd * b;
				vec3 zc = mix(vec3(0.46, 0.40, 0.31), mix(vec3(0.33, 0.39, 0.36), vec3(0.52, 0.46, 0.41), fract(id * 9.0)), fract(id * 5.0));
				if (b == abs(b2)) {
					zc = rd.y > 0.0 ? vec3(0.58, 0.56, 0.53) : vec3(0.22, 0.14, 0.09);
				} else if (b == 3.4) {
					float tuer = (fract(id * 23.0) - 0.5) * 2.0;
					zc = mix(zc, vec3(0.62, 0.59, 0.52), step(abs(q.x - tuer), 0.42) * step(q.y, 1.15));
					zc = mix(zc, vec3(0.17, 0.11, 0.07), step(abs(q.x + tuer * 0.8 + 0.3), 0.5) * step(q.y, 0.85));
					zc = mix(zc, vec3(0.32, 0.17, 0.12), step(abs(q.x - tuer - 0.9), 0.22) * step(abs(q.y - 0.75), 0.18));
				}
				float ecke = 0.5 + 0.5 * smoothstep(0.0, 0.9, zb - abs(q.x));
				vec2 lampe = vec2(q.y - hoch + 0.45, length(vec2(q.x, q.z - 1.7)));
				c = zc * 0.10 * ecke * (1.0 - b / 5.5);
				e = warm * zc * (0.32 + 1.4 / (0.7 + dot(lampe, lampe) * 0.55)) * ecke * an * mix(0.25, 0.62, night);
				rough = 0.9;
				if (glas > 0.0) {
					c = mix(c, mix(vec3(0.42, 0.48, 0.55), vec3(0.03, 0.035, 0.05), night), glas);
					e *= 1.0 - glas * 0.5;
					rough = 0.12;
					spec = 0.5;
				}
				da = true;
			}
		}
	}
	// Vorhang: 14 cm hinter dem Rahmen, von beiden Seiten; vor offenem Fenster bauscht ihn der Wind
	if (z.z > 0.002 && (!ganz || rough != 0.6) && t > D) {
		vec2 g = p + s * (D + 0.14);
		float weht = z.x * (0.02 + 0.10 * wind.z) * sin(TIME * 1.7 + id * 20.0 + g.y * 2.5) * (1.0 - g.y / mass.y);
		float innen = hw * (1.0 - z.z) + weht + 0.012 * sin(g.y * 9.0 + id * 30.0);
		float rand2 = min(hw - abs(p.x + s.x * D), min(p.y + s.y * D, bogen(p.x) - p.y - s.y * D));
		if (abs(g.x) > innen && rand2 > 0.055 && (ganz || abs(p.x + s.x * D) > 0.05)) {
			float falten = 0.5 + 0.5 * sin(g.x * 52.0 + sin(g.x * 19.0 + id * 9.0) * 1.6 + weht * 30.0);
			vec3 stoff = id < 0.35 ? vec3(0.60, 0.58, 0.52) : (id < 0.6 ? vec3(0.42, 0.22, 0.16) : (id < 0.8 ? vec3(0.22, 0.30, 0.34) : vec3(0.44, 0.38, 0.22)));
			c = stoff * (0.62 + 0.30 * falten) * 0.7;
			vec3 warm2 = mix(vec3(1.0, 0.6, 0.28), vec3(0.95, 0.86, 0.68), id);
			e = z.w > 0.25 && z.w < 0.75 ? vec3(0.0) : warm2 * stoff * (0.18 + 0.10 * falten) * smoothstep(0.35, 0.8, night);
			rough = 0.35;
			spec = 0.35;
			n = v_n;
			da = true;
		}
	}
	if (!da) {
		discard;
	}
	ALBEDO = c * ao;
	EMISSION = e;
	ROUGHNESS = rough;
	SPECULAR = spec;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

// Neue Hausfassade (Auftrag 61, docs/haeuser.md). Die Wand ist eine glatte Fläche; Öffnungen mit Laibung, Rahmen, Scheibe und Zimmer rechnet
// dieser Shader aus der Wandtafel: Der Sehstrahl läuft durch die Öffnung und trifft Laibung, Rahmen oder Glas in echter Tiefe. Alles, was
// vorsteht (Rahmungen, Bänke, Gesimse, Balkone), ist echte Form und kommt aus tools/build_facades.py mit demselben Raster.
// Eingaben je Ecke: COLOR.rgb = Wandfarbe, UV = (Meter entlang der Wand, Meter über dem Boden), UV2 = (Zeile der
// Wandtafel modulo 128, 1 + Zeile / 128; Vorzeichen = Richtung von u).
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "bruch.gdshaderinc"
#include "platz.gdshaderinc"
#include "platz/spiegel.gdshaderinc"
#include "platz/wand.gdshaderinc"            // Auftrag 68, nur im Kreis um den Platz
#include "platz/kante.gdshaderinc"

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float lit_share : hint_range(0.0, 1.0) = 0.55;
uniform float tv_flicker : hint_range(0.0, 1.0) = 0.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sonne = vec3(0.3, 0.8, 0.5);                 // Richtung zur Sonne (Welt), setzt scripts/fassaden.gd
uniform sampler2D tafel : filter_nearest, repeat_disable; // RGBA32F, 8 Texel je Wand, 256 Wände je Zeile

uniform sampler2D ecken : filter_nearest, repeat_disable; // RG32F je Wand: Hausecken nach außen, Meter entlang der Wand (Auftrag 68)

varying flat vec2 v_ecke;
varying flat vec4 t0;       // Zufall, Oberkante Wand, Höhe Erdgeschoss, Geschosshöhe
varying flat vec4 t1;       // Achse, Zahl, Rand, Geschosse
varying flat vec4 t2;       // halbe Fensterbreite, unten, oben, Tiefe
varying flat vec4 t3;       // Teilung, Sturz, Paar-Abstand, Wandtyp
varying flat vec4 t4;       // Schalter, Haustyp, Karte, Anteil Rollladen
varying flat vec4 t5;       // Erdgeschoss: Achse, Zahl, Rand, Tür
varying flat vec4 t6;       // Erdgeschoss: halbe Breite, unten, oben, Sturz + 4 * Türhöhe in cm
varying flat vec4 t7;       // Farben: Schmuck, Rahmen, Tür; Masken
varying flat vec3 v_n;      // Wand nach außen
varying flat vec3 v_t;      // Richtung von u
varying vec3 v_w;
varying float v_sonne;      // 1 = Sonne kommt hin

void vertex() {
	int nr = int(UV2.x + 0.5) + 128 * (int(abs(UV2.y) + 0.5) - 1);
	ivec2 at = ivec2((nr % 256) * 8, nr / 256);
	v_ecke = texelFetch(ecken, ivec2(nr % 256, nr / 256), 0).xy;
	t0 = texelFetch(tafel, at, 0);
	t1 = texelFetch(tafel, at + ivec2(1, 0), 0);
	t2 = texelFetch(tafel, at + ivec2(2, 0), 0);
	t3 = texelFetch(tafel, at + ivec2(3, 0), 0);
	t4 = texelFetch(tafel, at + ivec2(4, 0), 0);
	t5 = texelFetch(tafel, at + ivec2(5, 0), 0);
	t6 = texelFetch(tafel, at + ivec2(6, 0), 0);
	t7 = texelFetch(tafel, at + ivec2(7, 0), 0);
	v_n = normalize(NORMAL);
	v_t = normalize(cross(vec3(0.0, 1.0, 0.0), v_n)) * (UV2.y < 0.0 ? -1.0 : 1.0);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 farbe(float p) {
	vec3 c = vec3(floor(p / 65536.0), floor(mod(p, 65536.0) / 256.0), mod(p, 256.0)) / 255.0;
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

bool bit(float mask, float k) {
	return k >= 0.0 && k < 8.0 && mod(floor(mask / exp2(k)), 2.0) > 0.5;
}

// Oberkante der Öffnung an der Stelle x (gerade, flacher Bogen, Rundbogen)
float scheitel(float x, float hw, float y1, float rise) {
	if (rise <= 0.0) {
		return y1;
	}
	float r = (hw * hw + rise * rise) / (2.0 * rise);
	return y1 - r + sqrt(max(r * r - x * x, 0.0));
}

// Schatten eines vorstehenden Kastens (Bank, Verdachung) auf die Wand: Unterkante yb, Ausladung o, halbe Breite w
float kasten(vec2 p, vec3 l, float yb, float o, float w, float px) {
	if (l.y < 0.02 || l.z < 0.02 || p.y > yb + 0.01) {
		return 1.0;
	}
	float t = (yb - p.y) / l.y;
	float x = p.x + l.x * t;
	float f = max(length(l.xy / l.y) * 0.01, 0.012) + px;   // px von außen: p springt von Achse zu Achse, seine Ableitung gäbe Linien
	float drin = (1.0 - smoothstep(o - f, o + f, l.z * t)) * (1.0 - smoothstep(w - f, w + f, abs(x)));
	return 1.0 - drin;
}

void fragment() {
	float seed = t0.x;
	float top = t0.y;
	float gh = t0.z;
	float fh = t0.w;
	float kind = t4.y;                      // 0 Gründerzeit, 1 Nachkrieg, 2 Backstein, 3 Naturstein, 4 schlichter Altbau
	float typ = t3.w;                       // 0 Straße, 1 Hof, 2 Brandwand
	bool bossen = mod(t4.x, 2.0) > 0.5;
	bool ziegel = kind == 2.0 || mod(floor(t4.x / 8.0), 2.0) > 0.5;       // Ziegelwand, auch am Nachkriegsbau und unter Stuck
	bool bands = mod(floor(t4.x / 2.0), 2.0) > 0.5;
	float u = UV.x;
	float v = UV.y;
	float pu = fwidth(u);
	float pv = fwidth(v);
	float px = max(pu, pv);
	vec2 aa = vec2(pu, pv) * 0.8 + 0.002;
	float probe = probe_maske();
	vec3 wall = COLOR.rgb;
	vec3 schmuck = farbe(t7.x);
	vec3 rahmen = farbe(t7.y);
	vec3 V = normalize(CAMERA_POSITION_WORLD - v_w);
	vec3 sicht = vec3(dot(V, v_t), V.y, max(dot(V, v_n), 0.06));
	vec2 lauf_s = -sicht.xy / sicht.z;                  // so weit wandert der Strahl je Meter Tiefe
	vec3 L = vec3(dot(sonne, v_t), sonne.y, dot(sonne, v_n));
	float sun = 1.0;

	// --- Wand ----------------------------------------------------------------------------------------------------------
	float n = vnoise(vec2(u, v) * 0.6 + seed * 40.0) * 0.7 + vnoise(vec2(u, v) * 2.2) * 0.3;
	vec3 albedo = wall * (0.94 + 0.1 * n);
	float rough = 0.92;
	float spec = 0.25;
	vec3 emit = vec3(0.0);
	vec3 nw = v_n;                                      // Normale (Welt) am getroffenen Punkt
	vec2 relief = vec2(0.0);                            // Neigung aus gerechneten Fugen
	float loch = 0.0;                                   // 1 = Öffnung
	float glas = 0.0;
	float scheibe_id = 0.0;
	float fahnen = 0.0;
	vec4 kaputt = vec4(0.0);                            // Auftrag 67: zerbrochene Scheibe (bruch.gdshaderinc)

	// Fugen: Bossen im Erdgeschoss
	if (bossen && typ < 0.5 && v < gh - 0.3 && v > 0.72) {
		float h = 0.44;
		float r = floor((v - 0.72) / h);
		float fy = v - 0.72 - r * h;
		float d = min(fy, h - fy);
		float breit = 1.15;
		float fx = fract(u / breit + 0.5 * mod(r, 2.0)) * breit;
		float dx = min(fx, breit - fx);
		float weg = 1.0 - smoothstep(0.03, 0.12, px);
		float m = min(d, dx + (kind == 3.0 ? 0.0 : 0.03));
		float fuge = 1.0 - smoothstep(0.012, 0.045, m);
		albedo *= 1.0 - 0.34 * fuge * weg;
		relief = (d < dx ? vec2(0.0, fy < h * 0.5 ? -1.0 : 1.0) : vec2(fx < breit * 0.5 ? -0.3 : 0.3, 0.0)) * smoothstep(0.05, 0.02, m) * step(0.008, m) * 0.8 * weg;
		albedo *= 0.96 + 0.08 * hash21(vec2(floor(u / breit + 0.5 * mod(r, 2.0)), r) + seed * 9.0) * weg;
	}
	// Brandwand: ausgebesserte Putzfelder, zugesetzter Kaminzug, Abdruck eines alten Dachs
	if (typ > 1.5) {
		albedo = mix(albedo, vec3(dot(albedo, vec3(0.33))) * vec3(1.02, 0.98, 0.92), 0.35);
		vec2 fz = vec2(u / 3.7 + seed * 5.0, v / 2.9 + seed * 3.0);
		float fh2 = hash21(floor(fz) + seed * 31.0);
		vec2 lo = vec2(0.08, 0.1) + 0.22 * vec2(fract(fh2 * 7.0), fract(fh2 * 13.0));
		vec2 hi = vec2(0.92, 0.9) - 0.25 * vec2(fract(fh2 * 17.0), fract(fh2 * 23.0));
		float feld = rect(fract(fz) + (vnoise(vec2(u, v) * 3.0) - 0.5) * 0.03, lo, hi, aa * 0.4) * step(0.6, fh2);
		albedo *= mix(1.0, 0.8 + 0.42 * fract(fh2 * 41.0), feld);
		float zug = 1.4 + seed * 3.0;
		float band = smoothstep(0.32, 0.28 - aa.x, abs(mod(u, 5.2 + seed) - zug));
		albedo *= 1.0 - 0.13 * band;
	}

	// --- Öffnung suchen ------------------------------------------------------------------------------------------------
	vec2 p = vec2(0.0);
	float hw = 0.0;
	float y0 = 0.0;
	float y1 = 0.0;
	float rise = 0.0;
	float tief = t2.w;
	float teil = t3.x;
	float k = -1.0;
	float r = -1.0;
	float art = 0.0;                                    // 0 Fenster, 1 Haustür, 2 Loggia, 3 Balkontür
	bool da = false;
	float bw = 0.0;                                     // Achsmaß bei Fensterbändern
	if (typ > 1.5) {
		// wenige kleine Fenster (Bad, Treppenhaus)
		vec2 z = vec2(u / 3.1, (v - gh) / fh);
		k = floor(z.x);
		r = floor(z.y);
		float w = hash21(vec2(k, 3.0) + seed * 77.0);
		if (v > gh && w > 0.84 && r < t1.w && gh + (r + 1.0) * fh < top) {
			p = vec2((fract(z.x) - 0.5) * 3.1, fract(z.y) * fh);
			hw = 0.28;
			y0 = 1.35;
			y1 = 2.05;
			teil = 3.0;
			tief = 0.12;
			da = true;
		}
	} else if (v < gh) {
		float lu = u - t5.z;
		k = floor(lu / t5.x);
		if (lu > 0.0 && k < t5.y) {
			p = vec2(lu - (k + 0.5) * t5.x, v);
			da = true;
			float st = mod(t6.w, 4.0);
			if (k == t5.w) {
				art = 1.0;
				hw = 0.6;
				y0 = 0.14;
				y1 = floor(t6.w / 4.0) / 100.0;
				rise = kind == 2.0 ? 0.22 : 0.0;
				tief = 0.38;
			} else {
				hw = t6.x;
				y0 = t6.y;
				y1 = t6.z;
				rise = st == 1.0 ? 0.16 * (y1 - y0) / 1.9 : (st == 2.0 ? hw : 0.0);
				teil = teil == 5.0 ? 2.0 : teil;
			}
		}
	} else {
		float lu = u - t1.z;
		k = floor(lu / t1.x);
		r = floor((v - gh) / fh);
		float fy = v - gh - r * fh;
		if (lu > 0.0 && k < t1.y && r < t1.w) {
			da = true;
			p = vec2(lu - (k + 0.5) * t1.x, fy);
			hw = t2.x;
			y0 = t2.y;
			y1 = t2.z;
			rise = t3.y == 1.0 ? 0.16 * (y1 - y0) / 1.9 : (t3.y == 2.0 ? hw : 0.0);
			float m = t7.w;
			if (bit(mod(m, 256.0), k)) {
				art = 2.0;
				hw = t1.x * 0.5 - 0.15;
				y0 = 0.02;
				y1 = fh - 0.32;
				rise = 0.0;
				tief = 1.25;
			} else if (bit(mod(floor(m / 256.0), 256.0), k) && bit(floor(m / 65536.0), r)) {
				art = 3.0;
				y0 = 0.05;
				hw = max(hw, 0.55);
				teil = teil == 5.0 ? 1.0 : teil;
			} else if (bands) {
				bw = t1.x;
				p.x = lu - t1.y * t1.x * 0.5;
				hw = t1.y * t1.x * 0.5;
			} else if (t3.z > 0.0) {
				float s = p.x < 0.0 ? -1.0 : 1.0;
				p.x -= s * t3.z;
				k += 0.25 * s;
			}
		}
	}
	float zelle = hash21(vec2(k * 1.7, r) + seed * 91.0);

	// --- Rahmung auf der Wand (steht in der Nähe als echte Form davor, trägt das Bild in der Ferne) ----------------------
	if (da && typ < 1.5) {
		float oben = scheitel(p.x, hw, y1, rise);
		float st = (y1 - y0) / 1.9;
		if (art == 1.0 || (typ < 0.5 && kind != 1.0 && art != 2.0)) {
			float w = (kind == 3.0 ? 0.26 : (kind == 2.0 && art == 0.0 ? 0.0 : 0.14)) * (art == 1.0 ? 1.0 : hw / 0.6);
			float ring = step(abs(p.x), hw + w) * step(y0, p.y) * step(p.y, oben + (kind == 2.0 ? 0.25 : 0.14) * st);
			if (kind == 2.0 && art == 0.0) {
				ring *= step(oben, p.y) * step(abs(p.x), hw + 0.2);
			}
			albedo = mix(albedo, schmuck * (kind == 2.0 && rise > 0.0 ? 0.86 : 1.0), ring);
		}
		if (art == 0.0) {
			float bank = kind == 1.0 ? 0.045 : 0.1;
			albedo = mix(albedo, schmuck, step(abs(p.x), hw + 0.12) * step(y0 - bank, p.y) * step(p.y, y0));
			if (typ > 0.5) {
				sun *= kasten(p, L, y0 - bank, 0.03, hw + 0.1, px);
			}
			// Fahnen unter den Enden der Bank
			float ab = (abs(p.x) - hw - 0.06) / 0.09;
			float faden = vnoise(vec2(u * 17.0 + seed * 50.0, v * 0.9));
			fahnen = (exp(-ab * ab) + step(abs(p.x), hw) * 0.35) * smoothstep(0.3, 0.8, faden) * smoothstep(y0 - 1.3 - faden * 0.7, y0 - 0.12, p.y) * step(p.y, y0) * zelle;
		}
		if (typ < 0.5 && L.z > 0.0) {
			// Schatten der vorstehenden Teile: Bank immer, Verdachung nur bei Gründerzeit und Haustür
			if (art == 0.0) {
				float aus = kind == 1.0 ? 0.12 : (kind == 2.0 ? 0.13 : 0.17);
				sun *= kasten(p, L, y0 - 0.1, aus, hw + 0.2, px);
				if (kind == 0.0 && rise == 0.0) {
					sun *= kasten(p, L, y1 + 0.14 * st, 0.12, hw * 1.35, px);
				}
			} else if (art == 1.0) {
				sun *= kasten(p, L, y1 + 0.1, kind == 1.0 ? 0.0 : 0.24, 0.85, px);
			}
		}
	}

	// --- In die Öffnung hinein -------------------------------------------------------------------------------------------
	if (da) {
		float oben = scheitel(p.x, hw, y1, rise);
		loch = smoothstep(-aa.x, aa.x, hw - abs(p.x)) * smoothstep(-aa.y, aa.y, p.y - y0) * smoothstep(-aa.y, aa.y, oben - p.y);
	}
	if (loch > 0.001) {
		float fern = smoothstep(0.025, 0.07, px);       // weit weg: Tiefe weg, sonst flimmern die schmalen Laibungen
		vec2 s = lauf_s;
		// Auftrag 65: Schräg gesehen verdeckt die Laibung die Scheibe ganz. Dort bleibt die Tiefe auch fern, sonst spiegelt die Scheibe in der
		// Seitenwand eines Erkers nur Himmel und sieht aus wie ein Spalt
		float verdeckt = max(abs(s.x) * tief / max(2.0 * hw, 0.1), abs(s.y) * tief / max(y1 - y0, 0.1));
		fern *= 1.0 - smoothstep(0.55, 1.0, verdeckt);
		float D = max(tief * (1.0 - fern), 0.001);
		vec2 q = clamp(p, vec2(-hw + 0.0005, y0 + 0.0005), vec2(hw - 0.0005, y1));
		float tx = abs(s.x) > 1e-4 ? (sign(s.x) * hw - q.x) / s.x : 1e3;
		float oben = scheitel(q.x, hw, y1, rise);
		float ty = s.y < -1e-4 ? (y0 - q.y) / s.y : (s.y > 1e-4 ? max(oben - q.y, 0.0) / s.y : 1e3);
		float t = min(min(tx, ty), D);
		vec2 h = q + s * t;
		vec3 c;
		vec3 hn = v_n;
		float c_rough = 0.85;
		float c_spec = 0.25;
		vec3 c_emit = vec3(0.0);
		float ao = 1.0;
		float z_ab = t;                                 // Tiefe des getroffenen Punkts
		// Rollladenkasten: oben in der Öffnung, etwas vor dem Rahmen; manche Läden sind halb unten
		float laden = art == 0.0 && t4.w > 0.0 && typ < 1.5 ? 1.0 : 0.0;
		float unten = y1 - 0.2 - (zelle > 0.78 ? (y1 - y0 - 0.2) * (zelle > 0.93 ? 1.0 : fract(zelle * 57.0) * 0.6) : 0.0);
		if (t < D - 0.0001) {
			// Laibung
			if (tx < ty) {
				hn = v_t * -sign(s.x);
				c = kind == 2.0 || kind == 3.0 ? wall * 0.92 : mix(wall, schmuck, typ < 0.5 && kind == 0.0 ? 0.8 : 0.35);
			} else if (s.y < 0.0) {
				hn = vec3(0.0, 1.0, 0.0);
				c = art == 2.0 ? vec3(0.34, 0.32, 0.3) : (art == 1.0 ? vec3(0.32, 0.31, 0.29) : schmuck * 0.95);
			} else {
				hn = vec3(0.0, -1.0, 0.0);
				c = mix(wall, schmuck, 0.4);
			}
			c *= 0.95 + 0.08 * n;
			ao = mix(1.0, 0.55, clamp(t / max(tief, 0.01), 0.0, 1.0)) * (art == 2.0 ? 0.9 : 1.0);
		} else if (art == 1.0) {
			// Haustür: Blatt mit Füllungen, darüber Oberlicht
			vec3 tuer = farbe(t7.z);
			float kampf = min(2.2, y1 - 0.35);
			float bh = h.y - 0.19;
			c = rahmen * 0.8;
			vec2 q2 = h + s * 0.05;
			if (h.y > kampf + 0.05 && h.y < oben - 0.06 && abs(h.x) < hw - 0.06) {
				float sp = step(0.02, abs(h.x)) * (kind == 0.0 ? step(0.018, abs(abs(h.x) - 0.28)) : 1.0);
				glas = sp;
				c = mix(tuer * 0.9, vec3(0.03, 0.035, 0.04), sp);
				c_emit = vec3(1.0, 0.72, 0.42) * 0.17 * smoothstep(0.2, 0.7, night) * sp;
			} else if (h.y < kampf && abs(h.x) < hw - 0.05) {
				float fluegel = kind == 0.0 ? 1.0 : 0.0;             // Altbau: zwei Flügel
				float fx = fluegel > 0.5 ? abs(h.x) - 0.275 : h.x;
				float fw = fluegel > 0.5 ? 0.17 : 0.36;
				c = tuer;
				float fuge = fluegel > 0.5 ? 1.0 - smoothstep(0.004, 0.008 + pu, abs(h.x)) : 0.0;
				vec2 feld_lo = vec2(-fw, bh < 0.75 ? 0.16 : 0.86);
				vec2 feld_hi = vec2(fw, bh < 0.75 ? 0.7 : kampf - 0.36);
				float feld = rect(vec2(fx, bh), feld_lo, feld_hi, aa * 0.7);
				float feld_i = rect(vec2(fx, bh), feld_lo + 0.03, feld_hi - 0.03, aa * 0.7);
				float hell = fx < 0.0 ? 0.65 : 1.3;
				c *= mix(1.0, hell, (feld - feld_i) * (1.0 - fern));
				if (bh > 0.75) {
					glas = feld_i * (kind == 1.0 || zelle > 0.45 ? 1.0 : 0.0);
					c = mix(c, vec3(0.03, 0.035, 0.04), glas);
					c_emit = vec3(1.0, 0.72, 0.42) * 0.17 * smoothstep(0.2, 0.7, night) * glas;
				}
				c *= 1.0 - 0.7 * fuge;
				float griff = rect(vec2(h.x, bh), vec2(fluegel > 0.5 ? 0.03 : 0.38, 0.92), vec2(fluegel > 0.5 ? 0.06 : 0.42, 1.12), aa * 0.6);
				c = mix(c, vec3(0.45, 0.36, 0.2), griff);
				if (bh < 0.12) {
					c = mix(c, vec3(0.3, 0.27, 0.2), 0.5);
				}
			}
			c_rough = 0.5;
			ao = 0.78 - 0.25 * smoothstep(oben - 0.7, oben, h.y);
		} else if (laden > 0.5 && h.y > unten) {
			// Kasten und Panzer
			c = h.y > y1 - 0.2 ? rahmen * 0.86 : vec3(0.5, 0.49, 0.46);
			float lam = fract(h.y / 0.055);
			c *= h.y > y1 - 0.2 ? 1.0 : mix(0.85, 0.62 + 0.45 * lam, 1.0 - smoothstep(0.01, 0.03, px));
			ao = 0.88;
		} else {
			// Fenster: Rahmen auf Tiefe D, Scheibe 4 cm dahinter
			float wy0 = art == 2.0 ? 0.08 : y0;
			float whw = hw;
			float wx = h.x;
			bool wandstueck = false;
			if (art == 2.0) {
				// Loggia: Rückwand mit breiter Balkontür
				whw = min(hw - 0.25, 0.95);
				oben = y1 - 0.12;
				wandstueck = abs(h.x) > whw || h.y > oben || h.y < wy0;
			}
			if (wandstueck) {
				c = wall * 0.95;
				ao = 0.62 - 0.16 * smoothstep(0.6, 0.0, y1 - h.y);
			} else {
				float fw = 0.055;
				float g_lo = wy0;
				float g_hi = oben;
				float breite = whw;
				if (bw > 0.0) {
					wx = mod(h.x + hw, bw) - bw * 0.5;
					breite = bw * 0.5;
				}
				// Abstand zum nächsten Holz (negativ = Holz)
				float d = min(breite - abs(wx), min(g_hi - h.y, h.y - g_lo)) - fw;
				float hoehe = g_hi - g_lo;
				float kaempfer = g_lo + hoehe * 0.7;
				float unterteil = teil;
				if (art == 2.0) {
					unterteil = 1.0;
				}
				if (unterteil == 0.0 || unterteil == 4.0) {
					d = min(d, abs(h.y - kaempfer) - 0.045);
					d = min(d, h.y < kaempfer || breite > 0.5 ? abs(wx) - 0.045 : d);
				} else if (unterteil == 1.0) {
					d = min(d, abs(wx) - 0.05);
				} else if (unterteil == 2.0 || unterteil == 5.0) {
					d = min(d, abs(wx - breite * (zelle > 0.5 || unterteil == 5.0 ? 0.3 : -0.3)) - 0.05);
				} else if (unterteil == 6.0) {
					d = min(d, abs(abs(wx) - breite * 0.42) - 0.05);
					d = min(d, abs(h.y - kaempfer) - 0.045);
				}
				float spr = 1.0;
				if (unterteil == 4.0) {
					float sy = abs(fract((h.y - g_lo) / (hoehe * 0.7) * 3.0) - 0.5) * hoehe * 0.7 / 3.0;
					spr = h.y < kaempfer ? hoehe * 0.35 / 3.0 - sy - 0.012 : 1.0;
				}
				float holz = 1.0 - smoothstep(-px * 0.7 - 0.002, px * 0.7 + 0.002, min(d, spr));
				// Flügelprofil: helle Kante, dunkle Fuge zwischen Blendrahmen und Flügel
				vec3 rc = rahmen * (0.94 + 0.1 * step(-0.02, d));
				rc *= 1.0 - 0.3 * (1.0 - smoothstep(0.003, 0.006 + px, abs(d + 0.026))) * (1.0 - fern);
				// --- hinter der Scheibe ---
				float innen = max(D * 0.0 + 0.04, 0.0);
				vec2 g = vec2(wx, h.y) + s * innen;
				vec3 raum = vec3(0.02, 0.022, 0.026) * (0.8 + 0.7 * zelle);
				float lit_h = hash21(vec2(k, r) + seed * 57.0);
				float an = step(lit_h, lit_share) * smoothstep(lit_h * 0.5, lit_h * 0.5 + 0.2, night);
				float tv_h = hash21(vec2(k * 3.1 + 11.0, r * 1.7 + 5.0) + seed * 91.0);
				float tv = step(0.9, tv_h) * tv_flicker * step(0.0, r) * smoothstep(0.3, 0.7, night);
				vec3 warm = mix(vec3(1.0, 0.6, 0.28), vec3(0.95, 0.86, 0.68), hash21(vec2(k + 5.0, r) + seed * 3.0));
				if (tv > 0.0) {
					warm = vec3(0.42, 0.58, 1.0) * (0.45 + 0.55 * vnoise(vec2(TIME * 6.0 + tv_h * 40.0, k + r * 3.0)));
					an = max(an, tv);
				}
				vec3 leucht = warm * 0.3;
				if (probe_guete > 0 && fern < 0.99) {
					// Zimmer: Kasten 3,4 m tief, so breit wie die Achse, Decke bei 2,6 m
					float zb = 1.9;
					vec3 ro = vec3(g.x, g.y, 0.0);
					vec3 rd = vec3(s.x, s.y, 1.0);
					float b1 = (sign(rd.x) * zb - ro.x) / (abs(rd.x) < 1e-3 ? 1e-3 : rd.x);
					float b2 = ((rd.y > 0.0 ? fh - 0.25 : 0.0) - ro.y) / (abs(rd.y) < 1e-3 ? 1e-3 * sign(rd.y + 1e-6) : rd.y);
					float b3 = 3.4;
					float b = min(min(abs(b1), abs(b2)), b3);
					vec3 z = ro + rd * b;
					vec3 tapete = mix(vec3(0.42, 0.36, 0.28), mix(vec3(0.3, 0.36, 0.34), vec3(0.46, 0.4, 0.36), fract(zelle * 9.0)), fract(zelle * 5.0));
					vec3 zc = tapete;
					if (b == abs(b2)) {
						zc = rd.y > 0.0 ? vec3(0.55, 0.53, 0.5) : vec3(0.2, 0.13, 0.08);
					} else if (b == b3) {
						// Rückwand: Tür, Bild, Schrank
						float tuerx = (fract(zelle * 23.0) - 0.5) * 2.2;
						zc = mix(zc, vec3(0.6, 0.57, 0.5), step(abs(z.x - tuerx), 0.42) * step(z.y, 2.05));
						zc = mix(zc, vec3(0.16, 0.1, 0.06), step(abs(z.x + tuerx * 0.7), 0.5) * step(z.y, 1.7) * step(0.4, fract(zelle * 31.0)));
						zc = mix(zc, vec3(0.3, 0.18, 0.12), step(abs(z.x - tuerx - 1.0), 0.25) * step(abs(z.y - 1.6), 0.2));
					}
					float ecke = 0.55 + 0.45 * smoothstep(0.0, 0.9, min(zb - abs(z.x), fh - 0.25 - z.y));
					vec2 lampe = vec2(z.y - fh + 0.75, length(vec2(z.x, z.z - 1.7)));
					float nah = 1.0 / (0.7 + dot(lampe, lampe) * 0.55);
					raum = zc * 0.11 * (1.0 - b / 5.0) * ecke;
					leucht = warm * zc * (0.35 + 1.5 * nah) * ecke;
					// Hängelampe
					vec2 lp = ro.xy + rd.xy * 1.7;
					float schirm = smoothstep(0.02, 0.0, abs(lp.x) - 0.16 + (lp.y - fh + 0.85) * 0.4) * step(fh - 0.95, lp.y) * step(lp.y, fh - 0.75);
					leucht = mix(leucht, warm * 2.4, schirm);
				}
				// Behang 15 cm hinter dem Glas
				vec2 v2 = g + s * 0.12 * (1.0 - fern);
				float behang = hash21(vec2(k, r) * 3.1 + seed * 17.0);
				float zu = 0.0;
				vec3 stoff = vec3(0.6);
				float rel = (v2.y - g_lo) / hoehe;
				float seit = abs(v2.x) / breite;
				if (r < 0.0 && typ < 0.5) {
					// Erdgeschoss: Sichtschutz bis Augenhöhe
					behang = behang * 0.6;
				}
				if (behang < 0.4) {
					// Gardine: offen, halb oder ganz zu
					float offen = behang < 0.12 ? 0.0 : 0.45 + 0.35 * fract(behang * 37.0);
					float falten = sin(v2.x * 46.0 + sin(v2.x * 17.0) * 1.5) * (1.0 - smoothstep(0.01, 0.04, px));
					zu = smoothstep(offen - 0.02, offen + 0.02, seit + 0.03 * sin(v2.y * 2.0)) * (behang < 0.12 ? 0.82 : 0.94);
					stoff = mix(vec3(0.62, 0.6, 0.55), mix(vec3(0.5, 0.34, 0.24), vec3(0.34, 0.4, 0.42), fract(behang * 71.0)), step(0.24, behang)) * (0.85 + 0.15 * falten);
				} else if (behang < 0.56) {
					// Rollo von oben
					float bis = 1.0 - (0.15 + 0.55 * fract(behang * 43.0));
					zu = smoothstep(bis - 0.004 - px, bis + px, rel) * 0.96;
					stoff = mix(vec3(0.62, 0.58, 0.48), vec3(0.42, 0.36, 0.34), fract(behang * 19.0));
					stoff *= rel < bis + 0.02 ? 0.7 : 1.0;
				} else if (behang < 0.64) {
					// Lamellen
					float lam = fract(v2.y / 0.05);
					zu = mix(0.6, step(0.42, lam), 1.0 - smoothstep(0.012, 0.03, px));
					stoff = vec3(0.58, 0.57, 0.54);
				} else if (behang < 0.84) {
					// Pflanzen auf der inneren Bank
					float bx = v2.x * 5.0 + zelle * 7.0;
					float ph = 0.1 + 0.3 * hash11(floor(bx) + behang * 90.0);
					float blatt = ph * (1.0 - pow(abs(fract(bx) * 2.0 - 1.0), 2.0)) + 0.05 * sin(v2.x * 60.0);
					zu = step(v2.y - g_lo - fw, blatt) * step(0.35, hash11(floor(bx) * 3.0 + behang * 50.0)) * (1.0 - fern);
					stoff = v2.y - g_lo - fw < 0.09 ? vec3(0.34, 0.15, 0.09) : vec3(0.06, 0.12, 0.05);
				}
				vec3 stoff_licht = warm * stoff * (0.42 + 0.35 * smoothstep(-0.2, 1.0, rel));
				vec3 innenbild = mix(raum, stoff * 0.62, zu);
				vec3 innenlicht = mix(leucht, stoff_licht, zu) * an;
				float gl = 1.0 - holz;
				c = mix(rc, innenbild, gl);
				c_emit = innenlicht * gl * 0.62;
				glas = gl;
				if (bruch_zahl > 0 && gl > 0.0) {
					vec2 bq;
					int nr = bruch_finden(v_w + v_t * (h.x - p.x) + vec3(0.0, h.y - p.y, 0.0), CAMERA_POSITION_WORLD, false, bq);
					if (nr >= 0) {
						// Glasfeld um diesen Punkt: zwischen den Hölzern der Teilung, in Koordinaten der Scheibe
						float richt = sign(dot(v_t, vec3(cos(bruch[nr * 4].w), 0.0, -sin(bruch[nr * 4].w))));
						vec2 lo = vec2(-breite + fw, g_lo + fw);
						vec2 hi = vec2(breite - fw, g_hi - fw);
						float mx = 99.0;
						if (unterteil == 1.0 || ((unterteil == 0.0 || unterteil == 4.0) && (h.y < kaempfer || breite > 0.5))) mx = 0.0;
						if (unterteil == 2.0 || unterteil == 5.0) mx = breite * (zelle > 0.5 || unterteil == 5.0 ? 0.3 : -0.3);
						if (mx < 50.0) { if (wx < mx) hi.x = mx - 0.05; else lo.x = mx + 0.05; }
						if (unterteil == 6.0) {
							if (abs(wx) < breite * 0.42) { lo.x = -breite * 0.42 + 0.05; hi.x = -lo.x; } else if (wx > 0.0) lo.x = breite * 0.42 + 0.05; else hi.x = -breite * 0.42 - 0.05;
						}
						if (unterteil == 0.0 || unterteil == 4.0 || unterteil == 6.0) { if (h.y < kaempfer) hi.y = kaempfer - 0.045; else lo.y = kaempfer + 0.045; }
						vec2 ab = vec2(wx, h.y);                          // Punkt des Feldes minus Punkt der Scheibe
						vec2 l2 = bq + vec2(richt * ((richt > 0.0 ? lo.x : hi.x) - ab.x), lo.y - ab.y);
						vec2 h2 = bq + vec2(richt * ((richt > 0.0 ? hi.x : lo.x) - ab.x), hi.y - ab.y);
						kaputt = bruch_bild(nr, bq, l2, h2, px);
						kaputt.y *= gl;
						if (kaputt.x > 0.5) glas = 0.0;
					}
				}
				scheibe_id = zelle + (teil == 3.0 ? 0.0 : step(0.0, wx) * 0.13);
				c_rough = mix(0.55, 0.1, gl);
				c_spec = mix(0.3, 0.4, gl);
				ao = (0.8 - 0.3 * smoothstep(0.3, 0.0, oben - h.y) - 0.12 * smoothstep(0.12, 0.0, whw - abs(h.x))) * mix(1.0, 0.95, fern);
				if (art == 2.0) {
					ao *= 0.72;
				}
			}
		}
		// Sonne: Vom getroffenen Punkt zurück zur Wandebene; trifft das die Öffnung, liegt er im Licht.
		float hell = 0.0;
		if (L.z > 0.02) {
			vec2 a = h + L.xy / L.z * z_ab;
			float w = 0.012 + z_ab * 0.03 + px * 0.5;
			hell = smoothstep(-w, w, hw - abs(a.x)) * smoothstep(-w, w, scheitel(a.x, hw, y1, rise) - a.y) * smoothstep(-w, w, a.y - y0 + 0.01);
			if (typ < 0.5 && kind == 0.0 && art == 0.0 && rise == 0.0) {
				hell *= kasten(a, L, y1 + 0.14, 0.12, hw * 1.35, px);
			}
		}
		sun = mix(sun, hell, loch);
		albedo = mix(albedo, c * ao, loch);
		emit += c_emit * loch;
		rough = mix(rough, c_rough, loch);
		spec = mix(spec, c_spec, loch);
		if (loch > 0.5) {
			nw = hn;
			relief = vec2(0.0);
		}
		glas *= loch;
		AO = mix(1.0, ao, loch);
	}

	// --- Oberfläche der Wand ---------------------------------------------------------------------------------------------
	vec3 nv = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	float frei = 1.0 - loch;
	vec2 shift = vec2(seed * 17.3, seed * 9.1);
	float alter = hash11(seed * 311.0);
	alter = 0.1 + 0.8 * alter * alter;
	if (frei > 0.01) {
		vec2 neig = relief;
		vec3 wand_roh = albedo;
		if (ziegel && probe < 0.5) {
			vec2 bq = vec2(u / 0.25, v / 0.083);
			bq.x += 0.5 * mod(floor(bq.y), 2.0);
			vec2 bf = fract(bq);
			float seam = max(step(bf.x, 0.06), step(bf.y, 0.16));
			albedo *= mix(1.0, mix(0.86 + 0.28 * hash21(floor(bq) + seed * 7.0), 1.35, seam), (1.0 - smoothstep(0.015, 0.05, px)) * frei);
		}
		if (probe > 0.002) {
			float layer = seed < 0.5 ? M_PUTZ : M_PUTZ_RAU;
			float size = 2.6;
			float staerke = 0.45;                        // Putz ruhig: die Karte zeigte zu viele Risse
			if (ziegel) {
				layer = t4.z < 0.5 ? M_KLINKER : (t4.z < 1.5 ? M_KLINKER_HELL : M_KLINKER_ALT);
				size = layer == M_KLINKER ? 1.05 : (layer == M_KLINKER_HELL ? 1.5 : 2.2);
				staerke = 0.75;
			} else if (kind == 3.0) {
				layer = M_QUADER;
				size = 2.4;
				staerke = 0.8;
			}
			vec2 uv = vec2(u, -v) / size + shift;
			vec3 c = mat_farbe(uv, layer);
			if (ziegel) c = max(c, vec3(0.62, 0.6, 0.6));       // ausgebrochene Steine der Karte nicht als schwarze Löcher
			c = mix(vec3(1.0), c, staerke);
			vec3 s = mat_flaeche(uv, layer);
			neig += s.xy * (staerke < 0.5 ? 0.6 : 1.0);
			if (layer < 1.5 && probe_guete > 0) {
				// alter Putz nur am Fuß und unter der Traufe
				float gross = vnoise(vec2(u, v) * 0.35 + shift) * 0.6 + vnoise(vec2(u, v) * 1.1 + shift) * 0.4;
				float rand = exp(-v * 0.7) + exp(-max(top - v, 0.0) * 1.2) * 0.4 + (typ > 1.5 ? 0.4 : 0.0);
				float alt = smoothstep(0.85, 1.2, gross * 0.6 + rand * 0.45 + alter * 0.4);
				vec2 uv2 = vec2(u, -v) / 3.3 + shift.yx;
				c = mix(c, mix(vec3(1.0), mat_farbe(uv2, M_PUTZ_ALT), 0.6), alt * 0.5);
			}
			float traufe = smoothstep(top - 2.6, top - 0.5, v) * smoothstep(0.5, 0.9, vnoise(vec2(u * 5.0 + seed * 90.0, v * 0.22)));
			c *= mix(vec3(1.0), vec3(0.55, 0.52, 0.47), clamp(fahnen * 0.6 + traufe * 0.4, 0.0, 1.0) * (0.3 + 0.7 * alter));
			albedo = mix(albedo, albedo * c, probe * frei);
			rough = mix(rough, clamp(s.z, 0.6, 1.0), probe * frei);
		}
		float neu = probe * platz_maske(v_w);
		if (neu > 0.002) {
			vec3 a3 = wand_roh;
			float r3 = rough;
			vec2 n3b = relief;
			platz_wand(vec2(u, v), seed, ziegel, kind == 3.0, alter, top, px, a3, r3, n3b);
			if (typ > 0.5 || t1.y * t1.w < 0.5) {          // auch Straßenwände ganz ohne Fenster
				platz_brandwand(vec2(u, v), v_ecke, seed, typ > 1.5, ziegel, top, px, a3, r3, n3b);
			}
			// Hausecken und die Kanten der Öffnungen: gerundet und abgerieben
			float dl = u - v_ecke.x;
			float dr = v_ecke.y - u;
			float de = min(dl, dr);
			kante_abrieb(v_w, de, 0.022, 1.0 - smoothstep(0.5, 2.2, v), px, a3, r3);
			n3b.x += (dl < dr ? -1.0 : 1.0) * kante_rund(de, 0.03, px) * 1.1;
			if (da && art < 1.5) {
				vec2 raus = vec2(abs(p.x) - hw, max(y0 - p.y, p.y - scheitel(p.x, hw, y1, rise)));
				float dk = max(raus.x, raus.y);
				kante_abrieb(v_w, dk, 0.010, 0.0, px, a3, r3);
				float kr = kante_rund(dk, 0.014, px) * 0.9;
				n3b += raus.x > raus.y ? vec2(-sign(p.x) * kr, 0.0) : vec2(0.0, (p.y < y0 ? 1.0 : -1.0) * kr);
			}
			a3 *= mix(1.0, 0.6, clamp(fahnen, 0.0, 1.0) * (0.4 + 0.6 * alter));
			albedo = mix(albedo, a3, neu * frei);
			rough = mix(rough, r3, neu * frei);
			neig = mix(neig, n3b, neu);
		}
		float spritz = exp(-v * 1.6) * (0.5 + 0.7 * vnoise(vec2(u * 2.2, v * 3.0) + shift));
		albedo *= mix(vec3(1.0), vec3(0.62, 0.58, 0.52), clamp(spritz, 0.0, 1.0) * 0.7 * frei);
		// Verdeckung unter dem Traufgesims
		float da_oben = exp(-max(top - 0.25 - v, 0.0) * 3.2) * (typ < 0.5 ? 0.35 : 0.12) * step(v, top + 0.05);
		albedo *= 1.0 - da_oben * frei;
		if (probe_guete > 0 || dot(relief, relief) > 0.01) {
			vec3 vt = normalize((VIEW_MATRIX * vec4(v_t, 0.0)).xyz);
			vec3 vu = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
			nv = normalize(nv + (vt * neig.x + vu * neig.y) * frei);
		}
	}
	if (glas > 0.01) {
		vec3 schief = (vec3(scheibe_id, fract(scheibe_id * 7.3), fract(scheibe_id * 13.7)) - 0.5) * 0.07;
		schief += (vec3(vnoise(vec2(u, v) * 1.6), vnoise(vec2(v, u) * 1.4 + 3.0), 0.5) - 0.5) * 0.025;
		schief += v_t * kaputt.z + vec3(0.0, kaputt.w, 0.0);
		vec3 rr = reflect(-V, normalize(v_n + schief));
		float nah = mix(0.6, 1.0, AO);
		if (probe > 0.002) {
			emit += platz_spiegel(rr, v_w, 0.0) * schlick(0.055, dot(v_n, V)) * glas * probe * nah;
		}
	}
	emit += mix(probe_horizont * 0.6 + 0.08, vec3(0.1, 0.09, 0.08), probe_nacht) * kaputt.y;
	albedo *= 1.0 - wet * 0.2 * (1.0 - smoothstep(0.0, 4.0, v) * 0.6) * frei;
	rough = mix(rough, min(rough, 0.5), wet * 0.5 * frei);
	NORMAL = nv;
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emit;
	v_sonne = sun;
}

// Wie das eingebaute Licht (Lambert und ein einfacher Glanz), nur liegt in den Öffnungen und unter den Bänken gerechneter Sonnenschatten.
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float a = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sonne : 1.0);
	DIFFUSE_LIGHT += nl * a * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float r2 = max(ROUGHNESS * ROUGHNESS, 0.01);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float d = nh * nh * (r2 * r2 - 1.0) + 1.0;
	float f = 0.04 + 0.96 * pow(1.0 - clamp(dot(LIGHT, h), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += min(r2 * r2 / (4.0 * PI * d * d) * f / (0.25 + r2), 0.8) * nl * a * LIGHT_COLOR * SPECULAR_AMOUNT;
}

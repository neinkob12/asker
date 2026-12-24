// Boden am Vorzeige-Platz (Auftrag 68, docs/platz/strasse.md): 2K-Karten mit Höhe, Fugen und Risse sinken wirklich ein, dazu Rollspuren, Öl,
// Bremsspuren und Dreck an den Hauswänden aus `spuren.webp` (tools/platz/build_spuren.py). Braucht common, material und platz davor.
#include "strasse_mat.gdshaderinc"
global uniform sampler2D platz_spuren : filter_linear_mipmap_anisotropic, repeat_disable;      // R Rollspur, G Öl, B Dreck, A 1 - Bremsspur

const vec3 SPUREN = vec3(-3.0, 18.0, 250.0);         // Mitte und Kantenlänge, gleich mit build_spuren.py

// Eine Karte mit Tiefe. `blick` zeigt vom Auge zum Boden (Welt), `size` Meter je Kachel, `tief` in Metern.
void boden_karte(vec2 p, float size, float feld, vec3 blick, float tief, float px, out vec4 c, out vec4 s) {
	vec2 uv = p / size;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	if (probe_guete > 1 && tief > 0.0 && px < 0.012) {
		float nah = 1.0 - smoothstep(0.006, 0.012, px);
		uv = platz_tiefe(uv, feld, vec3(blick.x, blick.z, max(-blick.y, 0.05)), tief * nah / size, 14, dx, dy);
	}
	// etwas schärfer als üblich: Fugen und Kanten halten so weiter durch
	c = platz_farbe(uv, feld, dx * 0.7, dy * 0.7);
	s = platz_flaeche(uv, feld, dx * 0.7, dy * 0.7);
}

// Asphalt aus zwei verdrehten Lagen, damit sich nichts sichtbar wiederholt
void asphalt_lage(vec2 p, float px, out vec4 c, out vec4 s) {
	vec4 c2;
	vec4 s2;
	boden_karte(p, 3.3, P_ASPHALT, vec3(0.0, -1.0, 0.0), 0.0, px, c, s);
	boden_karte(vec2(p.y, -p.x) + 1.7, 4.7, P_ASPHALT, vec3(0.0, -1.0, 0.0), 0.0, px, c2, s2);
	float k = smoothstep(0.35, 0.65, vnoise(p * 0.27 + 5.0));
	c = mix(c, c2, k);
	s = mix(s, vec4(-s2.y, s2.x, s2.zw), k);
}

void platz_boden(vec2 p, float px, vec3 blick, float n2, inout vec3 albedo, inout float rough, inout float metal, inout vec2 nrm, inout float tief_wasser) {
	vec4 c = vec4(1.0);
	vec4 s = vec4(0.0, 0.0, 0.85, 1.0);
	float macro = 0.82 + 0.36 * (0.6 * vnoise(p * 0.13 + 3.0) + 0.4 * vnoise(p * 0.61 + 8.0));
	float fleck = smoothstep(0.5, 0.85, vnoise(p * 0.8 + 21.0) * 0.6 + n2 * 0.4);
	vec4 spur = textureLod(platz_spuren, (p - SPUREN.xy) / SPUREN.z + 0.5, max(log2(px / SPUREN.z * 4096.0), 0.0));
	float nah = 1.0 - smoothstep(0.006, 0.03, px);
	// Flach gesehen ist ein Bildpunkt lang und schmal: Fugen quer dazu bleiben viel weiter sichtbar, als die lange Seite `px` sagt
	float quer = sqrt(px * max(min(length(dFdx(p)), length(dFdy(p))), px * 0.0625));
	float dreck = spur.b * (0.55 + 0.6 * vnoise(p * 4.0));
	if (kind == 0 || kind == 6) {
		asphalt_lage(p, px, c, s);
		vec3 base = vec3(0.14, 0.138, 0.134) * macro;
		vec3 a = base * mix(vec3(1.0), c.rgb, 1.1);
		vec2 n = s.xy * 1.2;
		float r = clamp(s.z, 0.62, 1.0);
		// Risse: auf alten Stücken, je Feld anders gedreht, mit echter Tiefe und Splitt in der Fuge
		float alt = smoothstep(0.48, 0.62, vnoise(p * 0.09 + 11.0));
		if (alt > 0.0 && kind == 0) {
			float w = 0.6 + floor(hash21(floor(p / 9.0)) * 4.0) * 1.57;
			mat2 dreh = mat2(vec2(cos(w), sin(w)), vec2(-sin(w), cos(w)));
			vec2 rp = dreh * p;
			vec4 cr;
			vec4 sr;
			boden_karte(rp, 2.4, P_ASPHALT_RISS, vec3((dreh * blick.xz).x, blick.y, (dreh * blick.xz).y), 0.018, px, cr, sr);
			float riss = 1.0 - smoothstep(0.3, 0.62, dot(cr.rgb, vec3(0.333)));
			a = mix(a, base * cr.rgb * mix(1.0, 0.55, riss), alt);
			n = mix(n, (sr.xy * dreh) * 1.1, alt);
			tief_wasser = max(tief_wasser, riss * alt * 0.5);
		}
		// Flicken: neuere, dunkle Stücke mit vergossener Naht
		vec2 fz = vec2(6.3, 4.7);
		vec2 fc = floor(p / fz);
		float fh = hash21(fc + 17.0);
		if (fh < 0.3 && kind == 0) {
			vec2 fq = (fract(p / fz) - 0.5) * fz;
			vec2 halb = vec2(0.5 + 1.6 * hash21(fc + 3.0), 0.35 + 1.1 * hash21(fc + 8.0));
			vec2 dq = abs(fq + (vnoise(p * 2.6) - 0.5) * 0.05) - halb;
			float d = max(dq.x, dq.y) + (vnoise(p * 31.0) - 0.5) * 0.012;
			float drin = 1.0 - smoothstep(-0.006, 0.006 + px, d);
			float naht = (1.0 - smoothstep(0.012, 0.022 + px, abs(d))) * smoothstep(0.03, 0.01, px);
			a = mix(a, a * (fh < 0.17 ? 0.68 : 1.16), drin);
			a = mix(a, vec3(0.022), naht * 0.85);
			r = mix(r, 0.38, naht);
			n *= 1.0 - 0.8 * naht;
		}
		// Öl, Rollspuren (glatt gefahren, etwas heller und glänzender), Gummi
		float troepf = smoothstep(0.55, 0.8, vnoise(p * 2.3) * 0.5 + vnoise(p * 7.0) * 0.5);
		a *= 1.0 - spur.g * (0.3 + 0.45 * troepf);
		a *= mix(1.0, 0.8, spur.r * (0.6 + 0.4 * vnoise(p * vec2(1.1, 0.9))));
		r = mix(r, 0.52, spur.r * 0.6);
		n *= 1.0 - 0.35 * spur.r;
		float gummi = (1.0 - spur.a) * smoothstep(0.2, 0.55, c.a + 0.2);
		a = mix(a, vec3(0.018), gummi * 0.75);
		// Kaugummi und kleine Steinchen
		if (nah > 0.0 && kind == 0) {
			vec2 kc = floor(p * 1.7);
			vec2 kq = fract(p * 1.7) - 0.2 - 0.6 * vec2(hash21(kc + 2.0), hash21(kc + 7.0));
			float kr = 0.014 + 0.012 * hash21(kc + 5.0);
			a = mix(a, vec3(0.2, 0.19, 0.17) * (0.5 + 0.8 * hash21(kc)), (1.0 - smoothstep(kr * 1.4, kr * 1.7 + px * 1.7, length(kq))) * step(0.72, hash21(kc + 11.0)) * nah * 0.7);
		}
		if (kind == 6) {
			// Markierung: aufgelegte Farbe, an den Körnern abgefahren, grau vom Verkehr
			float weg = smoothstep(0.35, 0.75, vnoise(p * 9.0) * 0.45 + vnoise(p * 41.0) * 0.3 + spur.r * 0.35);
			a = mix(vec3(0.5, 0.49, 0.46) * mix(vec3(1.0), c.rgb, 0.35) * (0.8 + 0.25 * macro), a, weg * 0.75);
			r = 0.62;
		}
		albedo = a;
		rough = r;
		nrm = n;
	} else if (kind == 1 || kind == 13 || kind == 7) {
		// Platten: 60 x 30 cm am Gehweg, 90 x 45 cm am Platz. Jede hat ihren Ton und liegt eine Spur schief.
		float size = kind == 7 ? 2.7 : 1.8;
		boden_karte(p, size, P_PLATTEN, blick, 0.007, px, c, s);
		vec2 uv = p / size;
		float row = floor(uv.y * 6.0);
		vec2 zelle = vec2(floor(uv.x * 3.0 + (mod(row, 2.0) < 0.5 ? 0.5 : 0.0)), row);
		float ton = hash21(zelle);
		vec3 base = kind == 7 ? mix(vec3(0.25, 0.232, 0.21), vec3(0.33, 0.31, 0.282), ton) : (kind == 1 ? vec3(0.27, 0.262, 0.25) : vec3(0.165, 0.164, 0.166)) * (0.8 + 0.4 * ton);
		float fuge = 1.0 - smoothstep(0.3, 0.62, c.a);
		vec3 a = base * mix(vec3(1.0), c.rgb, 1.15) * macro * mix(0.8, 1.0, s.w);
		// Fugen: Sand und Moos, wo es feucht bleibt
		vec3 fugenfarbe = mix(vec3(0.075, 0.066, 0.055), vec3(0.045, 0.06, 0.022), smoothstep(0.5, 0.75, vnoise(p * 0.7 + 31.0)));
		a = mix(a, fugenfarbe, fuge * (1.0 - smoothstep(0.012, 0.05, quer)) * 0.8);
		// Laufflecken, Kaugummi (viele, wie vor jeder Haltestelle), Getränkeflecken
		a *= mix(vec3(1.0), vec3(0.66, 0.63, 0.58), fleck * 0.75);
		vec2 dc = floor(p / 1.3);
		vec2 dq = fract(p / 1.3) - 0.25 - 0.5 * vec2(hash21(dc + 5.0), hash21(dc + 6.0));
		float dr = 0.06 + 0.16 * hash21(dc + 9.0);
		a *= 1.0 - 0.3 * step(0.78, hash21(dc + 71.0)) * (1.0 - smoothstep(dr * 0.75, dr, length(dq) + (vnoise(p * 9.0) - 0.5) * 0.09));
		if (px < 0.02) {
			for (int k = 0; k < 2; k++) {
				float f = 2.3 + 1.9 * float(k);
				vec2 kc = floor(p * f + 3.3 * float(k));
				vec2 kq = fract(p * f + 3.3 * float(k)) - 0.15 - 0.7 * vec2(hash21(kc + 2.0), hash21(kc + 7.0));
				float kr = (0.013 + 0.012 * hash21(kc + 5.0)) * f;
				float g = (1.0 - smoothstep(kr * 0.75, kr + px * f, length(kq * vec2(1.0, 0.8 + 0.4 * hash21(kc + 1.0))))) * step(0.66, hash21(kc + 11.0));
				a = mix(a, vec3(0.1, 0.096, 0.09) * (0.55 + 1.1 * hash21(kc + 13.0)), g * 0.8 * (1.0 - smoothstep(0.008, 0.02, px)));
			}
		}
		albedo = a;
		rough = clamp(mix(s.z, 0.97, fuge) - 0.12 * fleck, 0.45, 1.0);
		nrm = s.xy * 1.2 + (vec2(ton, hash21(zelle + 2.0)) - 0.5) * 0.045;
		tief_wasser = max(tief_wasser, fuge * 0.5);
	} else if (kind == 4 || kind == 10 || kind == 12 || kind == 8) {
		// Granitpflaster
		float size = kind == 4 ? 1.35 : (kind == 10 ? 2.1 : (kind == 8 ? 1.5 : 0.95));
		vec2 q = p;
		if (kind == 12) {
			float bogen = fract(p.x / 1.4) - 0.5;
			q.y += bogen * bogen * 1.0;
		}
		boden_karte(q, size, P_PFLASTER, blick, kind == 12 ? 0.012 : 0.026, px, c, s);
		vec3 base = kind == 4 ? vec3(0.235, 0.22, 0.2) : (kind == 8 ? vec3(0.13, 0.125, 0.115) : vec3(0.225, 0.217, 0.205));
		// Fugenmaske und Ton je Stein aus der Karte (build_materialien.py, `stones`); weit weg mischen sich Stein und Fuge zu etwa 0,55
		float fern = smoothstep(0.02, 0.075, quer);
		float fuge = (1.0 - smoothstep(0.12, 0.5, s.w)) * (1.0 - fern);
		float ton = clamp((s.w - 0.55) / 0.45, 0.0, 1.0);
		float ton2 = vnoise(q * 7.3 + 40.0);                 // bricht die Wiederholung der Kachel
		vec3 stein = mix(vec3(0.96, 0.98, 1.03), vec3(1.08, 0.98, 0.9), step(0.72, fract(ton * 7.0)));
		vec3 a = base * c.rgb * macro * mix(vec3(1.0), stein * mix(0.62, 1.32, ton * 0.65 + ton2 * 0.35), 1.0 - fern);
		vec3 fugenfarbe = mix(vec3(0.034, 0.029, 0.023), vec3(0.026, 0.036, 0.012), smoothstep(0.55, 0.8, vnoise(p * 0.5 + 13.0)));
		a = mix(a, fugenfarbe, fuge * 0.88);
		a *= mix(1.0, 0.8, fern);
		// Kanten der Steine blank gefahren
		a *= 1.0 + 0.16 * smoothstep(0.62, 0.95, c.a) * (1.0 - fuge) * (1.0 - fern);
		a *= mix(1.0, 0.72, fleck);
		if (kind == 4) {
			a *= 1.0 - 0.35 * spur.g;
		}
		albedo = a;
		rough = clamp(mix(s.z, 0.95, fuge), 0.42, 1.0);
		nrm = s.xy * 1.25 + (vec2(fract(ton * 13.0), fract(ton * 29.0)) - 0.5) * 0.16 * (1.0 - fuge) * (1.0 - fern);     // jeder Stein liegt etwas schief
		tief_wasser = max(tief_wasser, fuge * 0.6);
	} else if (kind == 2) {
		boden_karte(p, 0.8, P_GRANIT, blick, 0.0, px, c, s);
		albedo = vec3(0.33, 0.322, 0.31) * mix(vec3(1.0), c.rgb, 0.7) * macro * mix(1.0, 0.68, fleck);
		rough = 0.78;
		nrm = s.xy * 0.4;
	} else if (kind == 5) {
		// Schiene: blank gefahren, am Rand Rost
		float rost = smoothstep(0.45, 0.8, vnoise(p * 9.0));
		albedo = mix(vec3(0.56, 0.55, 0.53), vec3(0.2, 0.11, 0.06), rost * 0.25);
		rough = 0.2 + 0.14 * rost;
		metal = 0.95;
	}
	albedo = mix(albedo, vec3(0.07, 0.062, 0.05), clamp(dreck, 0.0, 1.0) * (kind == 3 || kind == 5 ? 0.0 : 0.62));
	rough = mix(rough, 0.95, clamp(dreck, 0.0, 1.0) * 0.6);
}

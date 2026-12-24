// Rechnung des Bodens (Auftrag 56, `tempo`): gemeinsam für `ground.gdshader` (alles Undurchsichtige) und `ground_marking.gdshader`
// (Farbstriche mit abgeriebenen Stellen, `GROUND_CUTOUT`). Getrennt, weil ein Shader, der ALPHA setzt, schon beim Vorzeichnen der Tiefe
// (und im Schatten) die ganze Rechnung macht: Der Boden füllt das halbe Bild und wurde so doppelt gerechnet.
#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "platz.gdshaderinc"

// 0 Asphalt, 1 Gehweg, 2 Bordstein, 3 Wiese, 4 Gleiskörper, 5 Schiene, 6 Markierung, 7 Platz, 8 Rinne, 9 Schienenrille,
// 10 Großpflaster, 11 Schotter, 12 Kleinpflaster in Bögen, 13 dunkle Betonplatten (Auftrag 56)
uniform int kind = 0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
// Auftrag 55 (Strang life): Pfützen und Regenringe, nur bei Regenwetter (nicht bei nassem Boden von der Nacht allein)
uniform float puddle : hint_range(0.0, 1.0) = 0.0;
uniform float ripples : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;
#ifdef GROUND_EDGE
uniform vec2 near_at = vec2(0.0);           // Auftrag 66: so weit um den Betrachter liegen einzelne Steine statt dieser Flächen
uniform float near_r = 0.0;
#endif

#include "platz/boden.gdshaderinc"          // Auftrag 68: nur im Kreis um den Platz, sonst unverändert

// ---- Grafikprobe (Auftrag 57) ----

// Fläche aus zwei gegeneinander verschobenen Lagen derselben Karte: bricht die Wiederholung (nur für Karten ohne Fugen).
void zwei_lagen(vec2 p, float size, float layer, out vec3 c, out vec3 s) {
	vec2 a = p / size;
	vec2 b = vec2(p.y, -p.x) / (size * 1.37) + 0.37;
	c = mat_farbe(a, layer);
	s = mat_flaeche(a, layer);
	if (probe_guete > 0) {
		float k = smoothstep(0.35, 0.65, vnoise(p * 0.31 + 5.0));
		vec3 s2 = mat_flaeche(b, layer);
		c = mix(c, mat_farbe(b, layer), k);
		s = mix(s, vec3(-s2.y, s2.x, s2.z), k);       // die zweite Lage ist um 90 Grad gedreht
	}
}

// Fuge: Neigung zum Rand der Platte hin (`f` = Lage in der Platte 0..1, `size` in Metern, `w` = Breite der Fase)
vec2 fase(vec2 f, vec2 size, float w) {
	vec2 lo = 1.0 - smoothstep(0.0, w, f * size);
	vec2 hi = 1.0 - smoothstep(0.0, w, (1.0 - f) * size);
	return hi - lo;
}

void boden_probe(vec2 p, float px, float n1, float n2, inout vec3 albedo, inout float rough, inout float metal, out vec2 nrm, out float sealed) {
	float f_near = 1.0 - smoothstep(0.02, 0.07, px);
	vec3 c = vec3(1.0);
	vec3 s = vec3(0.0, 0.0, 0.85);
	nrm = vec2(0.0);
	sealed = 0.0;                               // glatte Stellen (Öl, Teer): dort sammelt sich kein Wasser
	float macro = 0.86 + 0.28 * vnoise(p * 0.17 + 3.0);
	float schmutz = smoothstep(0.45, 0.8, vnoise(p * 0.55 + 21.0) * 0.6 + n2 * 0.4);
	if (kind == 0 || kind == 6) {
		zwei_lagen(p, 4.04, M_ASPHALT, c, s);
		vec3 base = vec3(0.13, 0.127, 0.123) * macro;
		// Zustand je Gegend (über gut 100 m): 1 = alt und geflickt wie am Platz, 0 = fast neu
		float zustand = smoothstep(0.3, 0.6, vnoise(p * 0.0085 + 59.0));
		// alte Decke mit Rissen: selten und fein (Rückmeldung 23.12.2026: vorher lang, dick und schwarz quer über die Straße)
		float schwelle = mix(0.86, 0.68, zustand);
		float alt = smoothstep(schwelle, schwelle + 0.09, vnoise(p * 0.075 + 11.0));
		if (alt > 0.0) {
			vec2 rp = vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8) / 1.35;
			c = mix(c, mix(vec3(1.0), mat_farbe(rp, M_ASPHALT_RISS), 0.6), alt);
			s = mix(s, mat_flaeche(rp, M_ASPHALT_RISS) * vec3(0.6, 0.6, 1.0), alt);
		}
		// Flicken: rechteckige Stücke neuerer Asphalt mit Teernaht
		vec2 fc = floor(p / vec2(5.3, 4.1));
		float fh = hash21(fc + 17.0);
		if (fh < mix(0.06, 0.24, zustand)) {
			vec2 fq = (fract(p / vec2(5.3, 4.1)) - 0.5) * vec2(5.3, 4.1);
			vec2 half_s = vec2(0.6 + 1.5 * hash21(fc + 3.0), 0.45 + 1.1 * hash21(fc + 8.0));
			vec2 dq = abs(fq + (vnoise(p * 3.0) - 0.5) * 0.06) - half_s;
			float d = max(dq.x, dq.y);
			float in_p = 1.0 - smoothstep(-0.01, 0.01 + px, d);
			float naht = (1.0 - smoothstep(0.008, 0.02 + px, abs(d))) * (1.0 - smoothstep(0.02, 0.08, px) * 0.7);
			c = mix(c, mat_farbe(p / 2.6 + fc * 0.31, M_ASPHALT), in_p);
			base *= mix(1.0, fh < 0.12 ? 0.62 : 1.28, in_p);
			base *= mix(1.0, 0.45, naht);
			sealed = naht * 0.7;
		}
		// Ölflecken
		vec2 oc = floor(p / 2.7);
		if (hash21(oc + 71.0) < 0.3) {
			vec2 od = fract(p / 2.7) - 0.3 - 0.4 * vec2(hash21(oc + 5.0), hash21(oc + 6.0));
			float r = 0.05 + 0.1 * hash21(oc + 9.0);
			float oil = 1.0 - smoothstep(r * 0.4, r, length(od) + (vnoise(p * 7.0) - 0.5) * 0.06);
			base *= 1.0 - 0.6 * oil;
			sealed = max(sealed, oil * 0.8);
		}
		albedo = kind == 6 ? vec3(0.58, 0.57, 0.54) * mix(0.75, 1.0, n2) * mix(vec3(1.0), c, 0.6) : base * c;
		rough = mix(clamp(s.z, 0.6, 1.0), 0.42, sealed);
		nrm = s.xy * 1.3;
	} else if (kind == 1 || kind == 13) {
		vec2 uv = p / 1.8;
		c = mat_farbe(uv, M_PLATTEN);
		s = mat_flaeche(uv, M_PLATTEN);
		// Ton je Platte (Raster der Karte: sechs Reihen, drei Platten, jede zweite Reihe versetzt)
		float row = floor(uv.y * 6.0);
		float tone = hash21(vec2(floor(uv.x * 3.0 + mod(row, 2.0) * 0.5), row));
		albedo = (kind == 1 ? vec3(0.3, 0.285, 0.265) : vec3(0.175, 0.174, 0.176)) * c * macro * mix(1.0, 0.86 + 0.28 * tone, 1.0 - smoothstep(0.08, 0.25, px));
		albedo *= mix(vec3(1.0), vec3(0.72, 0.69, 0.64), schmutz * 0.7);
		rough = s.z;
		nrm = s.xy * 1.2;
	} else if (kind == 2) {
		zwei_lagen(p, 1.6, M_ASPHALT, c, s);
		albedo = vec3(0.34, 0.33, 0.315) * mix(vec3(1.0), c, 1.2) * macro;
		albedo *= mix(1.0, 0.7, schmutz);
		rough = 0.8;
		nrm = s.xy;
	} else if (kind == 8) {
		c = mat_farbe(p / 1.5, M_PFLASTER);
		s = mat_flaeche(p / 1.5, M_PFLASTER);
		albedo = vec3(0.1, 0.095, 0.085) * c * macro * mix(1.0, 0.6, schmutz);
		rough = 0.9;
		nrm = s.xy;
	} else if (kind == 4 || kind == 10) {
		float size = kind == 4 ? 1.5 : 2.3;
		c = mat_farbe(p / size, M_PFLASTER);
		s = mat_flaeche(p / size, M_PFLASTER);
		albedo = (kind == 4 ? vec3(0.24, 0.222, 0.2) : vec3(0.23, 0.22, 0.205)) * c * macro;
		albedo *= mix(1.0, 0.75, schmutz);
		rough = clamp(s.z + 0.1, 0.5, 1.0);
		nrm = s.xy * 1.1;
	} else if (kind == 7) {
		// Platz: unsere Platten (0,9 x 0,45 m) mit Granitkorn, je Platte ein anderer Ausschnitt, gefaste Kanten
		float row = floor(p.y / 0.45);
		vec2 q = vec2(p.x / 0.9 + mod(row, 2.0) * 0.5, p.y / 0.45);
		vec2 cell = floor(q);
		vec2 f = fract(q);
		float tone = hash21(cell);
		vec2 shift = vec2(hash21(cell + 4.0), hash21(cell + 9.0));
		c = mat_farbe(p / 1.5 + shift, M_ASPHALT);
		s = mat_flaeche(p / 1.5 + shift, M_ASPHALT);
		vec2 dd = min(f, 1.0 - f) * vec2(0.9, 0.45);
		float d = min(dd.x, dd.y);
		vec3 base = mix(vec3(0.27, 0.25, 0.225), vec3(0.4, 0.375, 0.34), tone) * mix(vec3(1.0), c, 1.25) * macro;
		float joint = smoothstep(0.002, 0.008 + px * 1.1, d);
		albedo = mix(base * 0.88, mix(vec3(0.1, 0.092, 0.08), base, joint), 1.0 - smoothstep(0.03, 0.12, px));
		albedo *= mix(vec3(1.0), vec3(0.7, 0.67, 0.61), schmutz * 0.65);
		rough = mix(0.95, clamp(s.z - 0.12, 0.5, 1.0), joint);
		nrm = s.xy * 1.1 + fase(f, vec2(0.9, 0.45), 0.014) * 0.45 * f_near + (vec2(tone, hash21(cell + 2.0)) - 0.5) * 0.035;
	} else if (kind == 12) {
		// Kleinpflaster in Bögen: unser Muster, jeder Stein leicht gewölbt
		float fan = fract(p.x / 1.4) - 0.5;
		vec2 q = vec2(p.x / 0.11, p.y / 0.11 + fan * fan * 9.0);
		q.x += mod(floor(q.y), 2.0) * 0.5;
		vec2 f = fract(q);
		vec2 cell = floor(q);
		float d = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		zwei_lagen(p, 1.1, M_ASPHALT, c, s);
		vec3 base = mix(vec3(0.15, 0.145, 0.138), vec3(0.34, 0.32, 0.29), hash21(cell)) * c * macro;
		albedo = mix(base * 0.72, mix(vec3(0.045, 0.042, 0.036), base, smoothstep(0.03, 0.17 + px * 14.0, d)), f_near);
		albedo *= mix(1.0, 0.75, schmutz);
		rough = mix(0.95, 0.72, smoothstep(0.05, 0.2, d));
		nrm = s.xy * 0.8 + (f - 0.5) * 0.75 * smoothstep(0.1, 0.5, length(f - 0.5)) * f_near + (vec2(hash21(cell + 3.0), hash21(cell + 6.0)) - 0.5) * 0.12 * f_near;
	} else if (kind == 3) {
		float halm = mix(0.5, vnoise(p * vec2(60.0, 47.0)), 1.0 - smoothstep(0.004, 0.02, px));
		albedo *= 0.7 + 0.6 * halm;
		albedo = mix(albedo, vec3(0.13, 0.115, 0.045) * (0.7 + 0.5 * halm), smoothstep(0.55, 0.85, vnoise(p * 0.45 + 40.0)) * 0.55);     // trockene Stellen
		nrm = (vec2(vnoise(p * 23.0), vnoise(p * 23.0 + 50.0)) - 0.5) * 0.9 * f_near;
	} else if (kind == 5) {
		rough = 0.24 + 0.2 * n2;
		metal = 0.9;
	} else if (kind == 11) {
		zwei_lagen(p, 1.2, M_PFLASTER, c, s);
		albedo *= mix(vec3(1.0), c, 0.6);
		nrm = s.xy;
	}
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
#ifdef GROUND_EDGE
	if (near_r > 0.0 && v_world.y < 0.1415) {              // höher liegt die Einfassung der Wiesen, die bleibt
		float bleibt = smoothstep(near_r - 7.0, near_r - 1.0, distance(v_world.xz, near_at));
		if (fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= bleibt) {
			discard;
		}
	}
#endif
	vec2 p = v_world.xz;
	// Pixelgröße auf dem Boden in Metern: Muster, die kleiner sind als ein Pixel, werden zum Mittelwert ausgeblendet
	// (sonst flimmert und rauscht der Boden in der Ferne, vor allem bei Bewegung).
	float px = max(length(dFdx(p)), length(dFdy(p)));
	float f_fine = 1.0 - smoothstep(0.004, 0.014, px);      // Körnung, Steinchen, Halme (1 bis 4 cm)
	float f_mid = 1.0 - smoothstep(0.02, 0.07, px);          // Kopfsteine (12 cm), Rauschen 4 cm
	float f_big = 1.0 - smoothstep(0.08, 0.25, px);          // Platten (40 cm), Fugen
	vec3 albedo = vec3(0.1);
	float rough = 0.9;
	float metal = 0.0;
	float alpha = 1.0;
	float n1 = vnoise(p * 1.3);
	float n2 = mix(0.5, vnoise(p * 6.0), 1.0 - smoothstep(0.05, 0.16, px));
	float n3 = mix(0.5, vnoise(p * 27.0), f_mid);

	if (kind == 0) {
		// Asphalt: mittleres Grau mit Körnung, Flicken und Spurrillen-Tönung (heller als vorher, damit er sich vom Gleiskörper abhebt)
		float grain = mix(0.5, vnoise(p * 70.0), f_fine) * 0.5 + mix(0.5, vnoise(p * 23.0), f_mid) * 0.5;
		float g = 0.082 + 0.03 * n1 + 0.018 * n2 + 0.03 * (grain - 0.5);
		float patch_n = smoothstep(0.62, 0.64, vnoise(p * 0.11 + 7.0));
		g = mix(g, g * 0.72, patch_n);
		// helle Steinchen
		g += 0.045 * mix(0.07, step(0.93, hash21(floor(p * 55.0))), f_fine);
		albedo = vec3(g * 1.02, g * 1.0, g * 0.97);
		rough = mix(0.9, 0.22, wetness * (0.55 + 0.45 * n1));
	} else if (kind == 1) {
		// Gehweg: Platten in Reihen, jede Reihe versetzt und leicht verdreht, Töne je Platte, weiche Fugen.
		float row = floor(p.y / 0.4);
		vec2 q = vec2(p.x / 0.4 + mod(row, 2.0) * 0.5 + (hash11(row) - 0.5) * 0.4, p.y / 0.4);
		vec2 cell = floor(q);
		vec2 f = fract(q);
		float d = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float tone = hash21(cell);
		vec3 stone = vec3(0.25, 0.235, 0.22) * (0.8 + 0.3 * tone) * (0.94 + 0.12 * n2);
		vec3 seam = vec3(0.16, 0.15, 0.14);
		albedo = mix(mix(seam, stone, 0.85), mix(seam, stone, smoothstep(0.03, 0.06 + fwidth(d) * 2.0, d)), f_big);
		rough = mix(0.88, 0.4, wetness * 0.7);
	} else if (kind == 2) {
		float g = 0.32 + 0.08 * n2 + 0.05 * n3;
		albedo = vec3(g, g * 0.98, g * 0.95);
		rough = 0.85;
	} else if (kind == 3) {
		float blade = mix(0.5, vnoise(p * 38.0), f_fine);
		albedo = mix(vec3(0.035, 0.09, 0.022), vec3(0.09, 0.17, 0.04), n1 * 0.6 + blade * 0.4);
		albedo *= 0.8 + 0.4 * n2;
		rough = 1.0;
	} else if (kind == 4) {
		// Gleiskörper: Kleinpflaster (Granit, gelblich-grau), deutlich heller als der Asphalt, dunkle Fugen
		float row = floor(p.y / 0.12);
		vec2 q = vec2(p.x / 0.12 + mod(row, 2.0) * 0.5 + hash11(row) * 4.0, p.y / 0.12);
		vec2 f = fract(q);
		float d = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float tone = hash21(floor(q));
		vec3 base = mix(vec3(0.17, 0.155, 0.14), vec3(0.34, 0.31, 0.27), tone) * (0.9 + 0.2 * n2);
		albedo = mix(mix(vec3(0.035), base, 0.82), mix(vec3(0.035), base, smoothstep(0.05, 0.22 + fwidth(d) * 1.8, d)), f_mid);
		rough = mix(0.8, 0.4, wetness * 0.8);
	} else if (kind == 5) {
		// Schiene: Stahl, im Abendlicht heller als der Asphalt
		albedo = vec3(0.6, 0.58, 0.55);
		metal = 0.8;
		rough = 0.3;
	} else if (kind == 6) {
		albedo = vec3(0.65);
		rough = 0.6;
		alpha = mix(0.9, step(0.3, n2 + 0.35 * n3), f_fine);
	} else if (kind == 8) {
		// Rinne am Bordstein: dunkler, mit Schmutz und Laub-Resten
		float g = 0.05 + 0.025 * n2 + 0.02 * n3;
		g *= 0.8 + 0.4 * mix(0.2, step(0.8, vnoise(p * 4.0)), 1.0 - smoothstep(0.05, 0.16, px));
		albedo = vec3(g * 1.05, g, g * 0.92);
		rough = 0.95;
	} else if (kind == 9) {
		albedo = vec3(0.012);
		rough = 0.9;
	} else if (kind == 10 || kind == 12) {
		// Granitpflaster: große Steine in Reihen (10) oder kleine in Bögen (12), je Stein ein Ton, dunkle Fugen
		vec2 q;
		if (kind == 10) {
			float row10 = floor(p.y / 0.2);
			q = vec2(p.x / 0.24 + mod(row10, 2.0) * 0.5 + hash11(row10) * 0.3, p.y / 0.2);
		} else {
			float fan = fract(p.x / 1.4) - 0.5;
			q = vec2(p.x / 0.11, p.y / 0.11 + fan * fan * 9.0);
			q.x += mod(floor(q.y), 2.0) * 0.5;
		}
		vec2 f = fract(q);
		float d = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float tone = hash21(floor(q));
		vec3 base = mix(vec3(0.17, 0.165, 0.155), vec3(0.33, 0.31, 0.28), tone) * (0.88 + 0.24 * n2);
		float vis = kind == 10 ? f_big : f_mid;
		albedo = mix(base * 0.8, mix(vec3(0.05, 0.047, 0.042), base, smoothstep(0.03, 0.16 + fwidth(d) * 1.8, d)), vis);
		rough = mix(0.82, 0.4, wetness * 0.8);
	} else if (kind == 11) {
		// Schotter: grobe graubraune Steine, dazwischen Schwellen als dunkle Bänder nur in der Nähe
		float s1 = mix(0.5, hash21(floor(p * 14.0 + vnoise(p * 9.0) * 2.0)), f_mid);
		albedo = mix(vec3(0.12, 0.105, 0.09), vec3(0.3, 0.27, 0.235), s1) * (0.85 + 0.3 * n1);
		rough = 0.98;
	} else if (kind == 13) {
		float row13 = floor(p.y / 0.4);
		vec2 q = vec2(p.x / 0.6 + mod(row13, 2.0) * 0.5, p.y / 0.4);
		vec2 f = fract(q);
		vec2 dd = vec2(min(f.x, 1.0 - f.x) * 0.6, min(f.y, 1.0 - f.y) * 0.4);
		float d = min(dd.x, dd.y);
		vec3 base = vec3(0.165, 0.165, 0.168) * (0.84 + 0.3 * hash21(floor(q))) * (0.9 + 0.2 * n2);
		albedo = mix(base * 0.95, mix(vec3(0.07), base, smoothstep(0.004, 0.014 + fwidth(d) * 1.6, d)), f_big);
		rough = mix(0.86, 0.36, wetness * 0.8);
	} else {
		float row = floor(p.y / 0.45);
		vec2 q = vec2(p.x / 0.9 + mod(row, 2.0) * 0.5, p.y / 0.45);
		vec2 f = fract(q);
		vec2 dd = vec2(min(f.x, 1.0 - f.x) * 0.9, min(f.y, 1.0 - f.y) * 0.45);
		float d = min(dd.x, dd.y);
		float tone = hash21(floor(q));
		vec3 base = mix(vec3(0.3, 0.27, 0.24), vec3(0.4, 0.37, 0.33), tone) * (0.9 + 0.2 * n2);
		albedo = mix(mix(vec3(0.07), base, 0.88), mix(vec3(0.07), base, smoothstep(0.006, 0.018 + fwidth(d) * 1.6, d)), f_mid);
		rough = mix(0.8, 0.4, wetness * 0.8);
	}
	float probe = probe_maske();
	if (probe > 0.002) {
		// Karte: x nach Osten, oben im Bild = −z. Senkrechte Seiten (Bordstein) bekommen ihre Karte von der Seite.
		vec3 ng = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		if (ng.y < 0.7) {
			p = vec2(p.x + p.y, v_world.y);
		}
		vec3 a2 = albedo;
		float r2 = rough;
		float m2 = metal;
		vec2 nrm;
		float sealed;
		boden_probe(p, px, n1, n2, a2, r2, m2, nrm, sealed);
		float neu = ng.y < 0.7 ? 0.0 : platz_maske(v_world);
		if (neu > 0.002) {
			vec3 a3 = a2;
			float r3 = r2;
			float m3 = m2;
			vec2 n3b = nrm;
			float hohl = 0.0;
			platz_boden(p, px, normalize(v_world - CAMERA_POSITION_WORLD), n2, a3, r3, m3, n3b, hohl);
			a2 = mix(a2, a3, neu);
			r2 = mix(r2, r3, neu);
			m2 = mix(m2, m3, neu);
			nrm = mix(nrm, n3b, neu);
		}
		// Nässe: Wasser füllt die Poren (dunkler, glatter), Pfützen decken das Korn zu und stehen zuerst in den Fugen
		float porig = kind == 5 || kind == 3 ? 0.0 : 1.0;
		float film = smoothstep(0.0, 0.75, wetness) * porig * (0.8 + 0.2 * n1);
		float tief = clamp(0.5 - dot(a2, vec3(0.8)), 0.0, 0.5);
		a2 *= 1.0 - 0.36 * film;
		r2 = mix(r2, 0.13 + 0.1 * n2, film);
		nrm *= 1.0 - 0.65 * film;
		float pm = 0.0;
		if (puddle > 0.001 && porig > 0.5) {
			float pn = vnoise(p * 0.42 + 3.0) * 0.62 + vnoise(p * 1.7 + 9.0) * 0.38 + tief * 0.12;
			float edge = 1.0 - puddle * 0.47;
			pm = smoothstep(edge, edge + 0.045, pn);
			a2 *= mix(1.0, 0.5, pm);
			r2 = mix(r2, 0.02, pm);
			nrm *= 1.0 - pm;
			if (ripples > 0.001 && pm > 0.2 && px < 0.03) {
				for (int k = 0; k < 2; k++) {
					vec2 q2 = p * (3.0 + 1.7 * float(k)) + float(k) * 7.3;
					vec2 cell = floor(q2);
					float h = hash21(cell);
					vec2 c = cell + 0.25 + 0.5 * vec2(hash21(cell + 1.7), hash21(cell + 4.2));
					float tt = fract(TIME * (0.8 + 0.6 * h) + h * 7.0);
					vec2 dv = q2 - c;
					float d = length(dv) + 1e-4;
					float w = (d - tt * 0.5) * 34.0;
					nrm += dv / d * sin(w) * exp(-w * w * 0.05) * (1.0 - tt) * 0.35 * pm * step(h, 0.3 + 0.7 * ripples);
				}
			}
		}
		albedo = mix(albedo, a2, probe);
		rough = mix(rough, r2, probe);
		metal = mix(metal, m2, probe);
		SPECULAR = mix(0.5, mix(0.35, 0.85, max(film, pm)), probe);
		if (probe_guete > 0) {
			vec2 kipp = clamp(nrm, vec2(-0.8), vec2(0.8)) * probe * step(0.7, ng.y);
			NORMAL = normalize((VIEW_MATRIX * vec4(ng + vec3(kipp.x, 0.0, -kipp.y), 0.0)).xyz);
		}
	}
	// Pfützen: Rauschen über dem Boden, wo es über der Schwelle liegt, glatt und dunkel (spiegelt den Himmel); Regenringe darin
	if (probe < 0.5 && puddle > 0.001 && (kind == 0 || kind == 1 || kind == 4 || kind == 7 || kind >= 12)) {
		float pn = vnoise(p * 0.42 + 3.0) * 0.62 + vnoise(p * 1.7 + 9.0) * 0.38;
		float edge = 1.0 - puddle * 0.44;
		float pm = smoothstep(edge, edge + 0.07, pn);
		albedo *= mix(1.0, 0.5, pm);
		rough = mix(rough, 0.035, pm);
		if (ripples > 0.001 && pm > 0.2) {
			vec2 q2 = p * 3.0;
			vec2 cell = floor(q2);
			float h = hash21(cell);
			vec2 c = cell + vec2(hash21(cell + 1.7), hash21(cell + 4.2));
			float tt = fract(TIME * (0.7 + 0.5 * h) + h * 7.0);
			float d = length(q2 - c);
			float ring = (1.0 - smoothstep(0.0, 0.07, abs(d - tt * 0.9))) * (1.0 - tt) * step(h, 0.35 + 0.6 * ripples);
			albedo += vec3(0.16) * ring * pm * ripples;
		}
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
#ifdef GROUND_CUTOUT
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
}

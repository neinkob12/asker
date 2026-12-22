// Hausfassade aus Metern: Die Fenster sind kein Mesh, sondern ein Raster im Shader.
// Eingaben je Ecke: COLOR.rgb = Wandfarbe, COLOR.a = Traufhöhe / 32, UV = (Meter entlang der Wand, Meter über dem Boden),
// UV2 = (Stil + Zufallszahl der Wand, Länge dieses Wandstücks). Stil (Auftrag 56, wie in tools/houses.py): 0 schlichter Putz, 1 Fensterbänder
// (Nachkrieg), 2 Gründerzeit mit Stuck, 3 Backstein, 4 Fensterbänder mit rostroten Brüstungen, 5 mit blaugrauen, 6 Natursteinplatten,
// 7 Mauerwerk mit Spitzbogenfenstern (Kirchen, Stadttürme).
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

uniform float night : hint_range(0.0, 1.0) = 0.0;
// Auftrag 55 (Strang life): Fenster nach Uhrzeit (Anteil beleuchteter Fenster), Fernseher-Flackern, nasse Wände bei Regen
uniform float lit_share : hint_range(0.0, 1.0) = 0.55;
uniform float tv_flicker : hint_range(0.0, 1.0) = 0.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_nrm;
varying vec3 v_world;

void vertex() {
	v_nrm = NORMAL;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 wall = COLOR.rgb;
	float eave = COLOR.a * 32.0;
	// Zufallszahl und Wandlänge sind je Wand konstant, kommen aber durch die Interpolation mit Rundungsfehlern an (1e-6).
	// hash21 ist darauf empfindlich (ein Fenster würfelt dann je Pixel neu: Punktmuster in der Scheibe). Darum auf das
	// Raster runden, mit dem tools/build_world.py sie schreibt (Seed: Mitte von 1/1024, Länge: ganze Millimeter).
	float style = floor(UV2.x);
	bool bands = style == 1.0 || style == 4.0 || style == 5.0;
	float seed = (floor(fract(UV2.x) * 1024.0) + 0.5) / 1024.0;
	float wlen = floor(UV2.y * 1000.0 + 0.5) / 1000.0;
	float u = UV.x;
	float v = UV.y;
	vec2 aa = vec2(fwidth(u), fwidth(v)) * 0.8 + 0.003;

	// Putz: leichtes Rauschen und Schmutz unten
	// Putz: nur großflächige Töne, kein feines Korn (stilisiert, flächig)
	float n = vnoise(vec2(u, v) * 0.6) * 0.7 + vnoise(vec2(u, v) * 2.2) * 0.3;
	vec3 albedo = wall * (0.93 + 0.14 * n);
	albedo *= 1.0 - 0.22 * exp(-v * 0.9);
	float rough = 0.92;
	vec3 emit = vec3(0.0);
	float spec = 0.25;
	float probe = probe_maske(v_world.xz);
	float glas = 0.0;                    // Anteil Scheibe, Rahmen und Ladenteile an diesem Punkt (dort liegt kein Putz)
	float anbau = 0.0;
	float lauf = 0.0;                    // Schmutzfahnen unter den Fensterbänken
	float scheibe_id = 0.0;

	// Giebeldreieck über der Traufe (Spitzgiebel an Schrägdächern): dunkler Verschlag mit Brettern statt Putz in der Wandfarbe,
	// sonst leuchtet die tiefe Abendsonne die glatte Fläche orange an.
	float above = smoothstep(eave + 0.05, eave + 0.4, v);
	float boards = 0.82 + 0.18 * smoothstep(0.2, 0.5, abs(fract(v / 0.22) - 0.5) * 2.0 + fwidth(v) * 4.0);
	albedo = mix(albedo, albedo * vec3(0.5, 0.46, 0.44) * boards * (0.9 + 0.2 * vnoise(vec2(u * 0.8, v * 3.0))), above);
	float wallish = step(abs(v_nrm.y), 0.55);
	if (wallish > 0.5) {
		float gh = 3.9;
		float fh = 3.1;
		float bay = 2.05 + floor(seed * 3.0) * 0.4;
		float usable = max(wlen - 1.5, 0.0);
		float nb = floor(usable / bay);
		float off = (wlen - nb * bay) * 0.5;
		float lu = u - off;
		float bi = floor(lu / bay);
		float bx = lu - bi * bay - bay * 0.5;
		bool in_bay = lu > 0.0 && bi < nb;
		bool shop = fract(seed * 13.7) > 0.5 && wlen > 3.6 && eave > 3.15;

		// Sockel, Gurtgesims und Traufgesims
		if (v < 0.75) {
			albedo = mix(albedo, vec3(0.16, 0.15, 0.15) * (0.8 + 0.4 * n), (1.0 - smoothstep(0.6, 0.75, v)));
		}
		float belt = rect(vec2(0.0, v), vec2(-1.0, gh - 0.12), vec2(1.0, gh + 0.1), vec2(0.0, aa.y));
		albedo = mix(albedo, wall * 1.12, belt * 0.9);
		float cornice = rect(vec2(0.0, v), vec2(-1.0, eave - 0.55), vec2(1.0, eave + 0.05), vec2(0.0, aa.y));
		albedo = mix(albedo, wall * 1.1, cornice);
		albedo *= 1.0 - 0.35 * rect(vec2(0.0, v), vec2(-1.0, eave - 0.62), vec2(1.0, eave - 0.55), vec2(0.0, aa.y));

		// Mauerwerk: Muster, die kleiner als ein Pixel sind, werden zum Mittelwert (sonst flimmert die Wand in der Ferne)
		float px = max(fwidth(u), fwidth(v));
		if (style == 3.0) {
			vec2 bq = vec2(u / 0.25, v / 0.083);
			bq.x += 0.5 * mod(floor(bq.y), 2.0);
			vec2 bf = fract(bq);
			float seam = max(step(bf.x, 0.06), step(bf.y, 0.16));
			float tone = 0.86 + 0.28 * hash21(floor(bq) + seed * 7.0);
			albedo *= mix(1.0, mix(tone, 1.35, seam), (1.0 - smoothstep(0.015, 0.05, px)) * (1.0 - probe));
		} else if (style == 6.0 || style == 7.0) {
			vec2 sq = vec2(u / 0.9 + 0.5 * mod(floor(v / 0.45), 2.0), v / 0.45);
			vec2 sf = fract(sq);
			float seam = max(step(sf.x, 0.02), step(sf.y, 0.04));
			albedo *= mix(1.0, mix(0.9 + 0.2 * hash21(floor(sq) + seed), 0.6, seam), (1.0 - smoothstep(0.03, 0.12, px)) * (1.0 - probe));
		} else if (style == 2.0) {
			// Stuck: Bossen im Erdgeschoss, Gurtgesimse über jedem zweiten Geschoss
			float boss = step(fract(v / 0.42), 0.1) * step(0.75, v) * step(v, gh - 0.2);
			albedo *= 1.0 - 0.28 * boss * (1.0 - smoothstep(0.04, 0.14, px));
			float bv = v - gh - fh;
			float belt2 = rect(vec2(0.0, bv), vec2(-1.0, -0.1), vec2(1.0, 0.1), vec2(0.0, aa.y));
			albedo = mix(albedo, wall * 1.16, belt2 * step(gh + fh * 1.5, eave));
		} else if (bands && v > gh && v < eave - 0.6) {
			// Brüstungsfelder unter den Fensterbändern
			vec3 panel = style == 4.0 ? vec3(0.24, 0.085, 0.05) : (style == 5.0 ? vec3(0.2, 0.26, 0.32) : wall * 0.86);
			float bf = fract((v - gh) / fh) * fh;
			albedo = mix(albedo, panel, step(bf, 0.78) * step(0.75, u) * step(u, wlen - 0.75) * step(1.0, nb));
		}

		if (style == 7.0) {
			// Kirchenwand: je Achse ein hohes Spitzbogenfenster in Steinrahmen (nur, wenn die Wand hoch genug ist)
			if (in_bay && eave > 9.0) {
				float hw7 = 0.72;
				float top7 = eave - 1.8 - abs(bx) * abs(bx) * 2.2;
				float in7 = step(abs(bx), hw7) * step(2.6, v) * step(v, top7);
				float rim7 = step(abs(bx), hw7 + 0.18) * step(2.4, v) * step(v, top7 + 0.35);
				float bar7 = max(step(abs(bx), 0.05), step(fract(v / 1.5), 0.06));
				albedo = mix(albedo, wall * 1.25, rim7);
				albedo = mix(albedo, mix(vec3(0.03, 0.045, 0.06), wall * 0.7, bar7), in7);
				rough = mix(rough, 0.35, in7 * (1.0 - bar7));
				glas = in7 * (1.0 - bar7);
				anbau = in7 * bar7;
				emit += vec3(1.0, 0.6, 0.25) * 0.12 * in7 * (1.0 - bar7) * night;
			}
		} else if (in_bay) {
			float row;
			float fy;
			if (v < gh) {
				row = -1.0;
				fy = v;
			} else {
				float fv = v - gh;
				row = floor(fv / fh);
				fy = fv - row * fh;
			}
			bool row_ok = (row < 0.0) || (gh + row * fh + 2.5 < eave);
			if (row_ok) {
				vec2 p = vec2(bx, fy);
				float cellh = hash21(vec2(bi, row) + seed * 91.0);
				vec2 lo;
				vec2 hi;
				if (row < 0.0) {
					if (shop) {
						lo = vec2(-bay * 0.5 + 0.22, 0.35);
						hi = vec2(bay * 0.5 - 0.22, 2.62);
					} else {
						lo = vec2(-0.55, 1.1);
						hi = vec2(0.55, 2.55);
					}
				} else {
					float half_w = bands ? bay * 0.5 : 0.62;
					lo = vec2(-half_w, 0.85);
					hi = vec2(half_w, 2.4);
				}
				float frame_w = 0.11;
				float outer = rect(p, lo, hi, aa);
				float inner = rect(p, lo + frame_w, hi - frame_w, aa);
				float frame = outer - inner;
				// Fensterkreuz bei hohen Fenstern
				float mull = 0.0;
				if (!(row < 0.0 && shop)) {
					mull = rect(p, vec2(-0.025, lo.y), vec2(0.025, hi.y), aa) * inner;
					mull += rect(p, vec2(lo.x, (lo.y + hi.y) * 0.62 - 0.02), vec2(hi.x, (lo.y + hi.y) * 0.62 + 0.02), aa) * inner;
					mull = clamp(mull, 0.0, 1.0);
				}
				// Laibung: oben und links liegt das Glas im Schatten
				float depth_shade = 1.0 - 0.5 * rect(p, vec2(lo.x, hi.y - 0.22), vec2(hi.x, hi.y), aa)
						- 0.3 * rect(p, vec2(lo.x, lo.y), vec2(lo.x + 0.12, hi.y), aa);
				// Sims unter dem Fenster
				if (style == 2.0 && row >= 0.0) {
					// Stuckrahmen, im ersten Stock mit Dreiecksgiebel
					float surround = rect(p, lo - vec2(0.16, 0.0), hi + vec2(0.16, 0.18), aa);
					albedo = mix(albedo, wall * 1.2, surround);
					if (row < 1.0) {
						float t = hi.y + 0.2 + 0.32 * (1.0 - abs(p.x) / (hi.x + 0.22));
						float gable = step(abs(p.x), hi.x + 0.22) * step(hi.y + 0.18, p.y) * (1.0 - smoothstep(t - 0.02, t + aa.y, p.y));
						albedo = mix(albedo, wall * 1.22, gable);
					}
				}
				float sill = rect(p, vec2(lo.x - 0.1, lo.y - 0.1), vec2(hi.x + 0.1, lo.y - 0.02), aa);
				// Laden: Schild darüber
				if (row < 0.0 && shop) {
					float fascia = rect(p, vec2(-bay * 0.5 - 1.0, 3.12), vec2(bay * 0.5 + 1.0, 3.62), aa);
					// Markise: gestreift, zwischen Schaufenster und Schild
					float awning = rect(p, vec2(-bay * 0.5 + 0.1, 2.68), vec2(bay * 0.5 - 0.1, 3.06), aa);
					float stripe = step(0.5, fract((p.x + bay * 0.5) * 2.4));
					vec3 awn = mix(vec3(0.42, 0.16, 0.13), vec3(0.78, 0.74, 0.64), stripe);
					albedo = mix(albedo, awn, awning);
					vec3 sign_col = mix(vec3(0.03, 0.05, 0.04), vec3(0.2, 0.03, 0.03), step(0.5, fract(seed * 37.0)));
					sign_col = mix(sign_col, vec3(0.04, 0.05, 0.12), step(0.8, fract(seed * 23.0)));
					albedo = mix(albedo, sign_col, fascia);
					anbau = max(awning, fascia);
					emit += sign_col * 0.8 * fascia * night;
				}
				albedo = mix(albedo, wall * 1.15, sill);
				scheibe_id = cellh;
				if (probe > 0.002 && p.y < lo.y) {
					// Regenwasser läuft an den Enden der Fensterbank herunter und zieht Fahnen
					float ab = (abs(p.x) - hi.x - 0.02) / 0.09;
					float ende = exp(-ab * ab);
					float mitte = step(abs(p.x), hi.x) * 0.45;
					float faden = vnoise(vec2(u * 17.0 + seed * 50.0, v * 0.9));
					lauf = (ende + mitte) * smoothstep(0.3, 0.8, faden) * smoothstep(lo.y - 1.5 - faden, lo.y - 0.1, p.y) * (0.35 + 0.65 * hash21(vec2(bi, row) + seed));
				}

				vec3 glass = mix(vec3(0.015, 0.02, 0.03), vec3(0.04, 0.05, 0.07), cellh) * depth_shade;
				// Vorhänge bei manchen Fenstern
				float curtain = step(0.7, hash21(vec2(bi, row) * 3.1 + seed * 17.0)) * rect(p, lo + frame_w, hi - frame_w, aa)
						* smoothstep(hi.y - 0.8, hi.y - 0.2, p.y);
				glass = mix(glass, vec3(0.5, 0.42, 0.32) * 0.5 * depth_shade, curtain * 0.7);
				vec3 frame_col = vec3(0.62, 0.6, 0.56);
				vec3 win = mix(glass, frame_col, clamp(frame + mull, 0.0, 1.0));
				albedo = mix(albedo, win, outer);
				rough = mix(rough, mix(0.3, 0.6, clamp(frame + mull, 0.0, 1.0)), outer);
				spec = mix(spec, 0.45, outer * (1.0 - clamp(frame + mull, 0.0, 1.0)));
				glas = outer * (1.0 - clamp(frame + mull, 0.0, 1.0));
				anbau = max(anbau, outer - glas);

				// Nachts leuchten einige Fenster warm.
				float lit_h = hash21(vec2(bi, row) + seed * 57.0);
				float lit = step(lit_h, lit_share) * smoothstep(lit_h * 0.5, lit_h * 0.5 + 0.2, night);
				float tv_h = hash21(vec2(bi * 3.1 + 11.0, row * 1.7 + 5.0) + seed * 91.0);
				float tv = step(0.9, tv_h) * tv_flicker * step(0.0, row);
				lit = max(lit, tv * smoothstep(0.3, 0.7, night));
				if (row < 0.0 && shop) {
					lit = step(0.25, fract(seed * 7.0 + bi * 0.37)) * smoothstep(0.1, 0.5, night);
				}
				vec3 warm = mix(vec3(1.0, 0.62, 0.3), vec3(0.95, 0.9, 0.75), hash21(vec2(bi + 5.0, row) + seed * 3.0));
				float inner_glow = inner * (1.0 - clamp(mull, 0.0, 1.0));
				float brighter = 0.75 + 0.25 * smoothstep(lo.y, hi.y, p.y);
				vec3 shown = warm;
				if (tv > 0.0) {
					// Fernseher: blaues, unruhiges Licht
					float fl = 0.45 + 0.55 * vnoise(vec2(TIME * 6.0 + tv_h * 40.0, bi + row * 3.0));
					shown = vec3(0.42, 0.58, 1.0) * fl;
				}
				float level = 0.38;       // Leuchtstärke abends (vorher 0,7: weiß überstrahlt, mit Glow noch mehr)
				if (row < 0.0 && shop) {
					// Schaufenster mit Auslage statt einer leeren hellen Fläche: Regalböden, bunte Waren, heller oben (Deckenlampe)
					vec2 wq = clamp((p - lo) / max(hi - lo, vec2(0.01)), 0.0, 1.0);
					float cell = hash21(floor(vec2(p.x * 4.0, wq.y * 3.0)) + vec2(bi, seed * 13.0));
					vec3 goods = mix(vec3(0.85, 0.5, 0.28), vec3(0.38, 0.5, 0.72), step(0.5, hash21(vec2(bi, seed * 5.0))));
					float shelf = 1.0 - step(0.07, fract(wq.y * 3.0));
					shown = mix(warm * 0.7, goods * (0.3 + 0.7 * cell), 0.6) * (1.0 - shelf * 0.75);
					brighter = mix(0.45, 1.0, wq.y);
					level = 0.34;
				}
				emit += shown * lit * inner_glow * brighter * (1.0 - curtain * 0.5) * level;
			}
		}
	}

	if (probe > 0.002) {
		float frei = 1.0 - clamp(glas + anbau, 0.0, 1.0);
		vec2 shift = vec2(seed * 17.3, seed * 9.1);
		float alter = hash11(seed * 311.0);
		alter = 0.12 + 0.88 * alter * alter;        // wie verwittert dieses Haus ist
		float giebel = step(eave + 0.2, v);
		// Karte je Wandart (Größe in Metern)
		float layer = seed < 0.5 ? M_PUTZ : M_PUTZ_RAU;
		float size = 2.6;
		if (style == 3.0) {
			float w3 = fract(seed * 5.7);
			layer = w3 < 0.45 ? M_KLINKER : (w3 < 0.8 ? M_KLINKER_HELL : M_KLINKER_ALT);
			size = layer == M_KLINKER ? 1.05 : (layer == M_KLINKER_HELL ? 1.5 : 2.2);
		} else if (style == 6.0 || style == 7.0) {
			layer = M_QUADER;
			size = 2.4;
		}
		bool putz = layer < 1.5;
		if (giebel > 0.5) {
			layer = M_HOLZ;
			size = 1.8;
		}
		vec2 uv = vec2(u, -v) / size + shift;
		vec3 c = mat_farbe(uv, layer);
		vec3 s = mat_flaeche(uv, layer);
		vec2 nrm = s.xy;
		float gross = vnoise(vec2(u, v) * 0.35 + shift) * 0.6 + vnoise(vec2(u, v) * 1.1 + shift) * 0.4;
		if (putz && giebel < 0.5) {
			c = mix(vec3(1.0), c, layer == M_PUTZ ? 1.1 : 0.5);     // die raue Karte ist gestreckt, ihre Flecken würden sonst groß
			if (probe_guete > 0) {
				// alter Putz scheint fleckig durch, am Fuß und unter der Traufe zuerst
				float rand = exp(-v * 0.55) + exp(-max(eave - v, 0.0) * 0.8) * 0.6;
				float alt = smoothstep(0.72, 1.1, gross * 0.6 + rand * 0.45 + alter * 0.4);
				vec2 uv2 = vec2(u, -v) / 3.3 + shift.yx;
				c = mix(c, mix(vec3(1.0), mat_farbe(uv2, M_PUTZ_ALT), 0.7) * 0.95, alt * 0.55);
				nrm = mix(nrm, mat_flaeche(uv2, M_PUTZ_ALT).xy, alt);
			}
			nrm *= 1.5;
			// feine Risse
			vec2 rp = vec2(u, v) * 0.8 + shift + (vec2(vnoise(vec2(u, v) * 2.3), vnoise(vec2(v, u) * 2.3 + 8.0)) - 0.5) * 0.5;
			float linie = abs(vnoise(rp) - 0.5);
			float riss = (1.0 - smoothstep(0.001, 0.005 + aa.x * 0.6, linie)) * smoothstep(0.66, 0.78, vnoise(vec2(u, v) * 0.3 + shift * 2.0)) * step(0.45, alter);
			c *= 1.0 - 0.35 * riss * (1.0 - smoothstep(0.01, 0.04, aa.x));
		}
		vec3 a2 = albedo * c;
		// Schmutz: Fahnen unter Fensterbänken und Traufe, Spritzwasser am Sockel, Verdeckung unter dem Gesims
		float traufe = smoothstep(eave - 3.5, eave - 0.6, v) * smoothstep(0.45, 0.85, vnoise(vec2(u * 5.0 + seed * 90.0, v * 0.22))) * (1.0 - giebel);
		float dreck = clamp(lauf * 0.75 + traufe * 0.55, 0.0, 1.0) * (0.35 + 0.65 * alter);
		a2 *= mix(vec3(1.0), vec3(0.5, 0.47, 0.42), dreck);
		float spritz = exp(-v * 1.5) * (0.5 + 0.8 * vnoise(vec2(u * 2.2, v * 3.0) + shift));
		a2 *= mix(vec3(1.0), vec3(0.6, 0.56, 0.49), clamp(spritz, 0.0, 1.0) * 0.8);
		a2 *= 1.0 - 0.3 * exp(-max(eave - 0.6 - v, 0.0) * 2.5) * step(v, eave - 0.6);
		albedo = mix(albedo, a2, probe * frei);
		rough = mix(rough, clamp(s.z, 0.55, 1.0), probe * frei);
		if (probe_guete > 0) {
			NORMAL = mat_kippen(NORMAL, VERTEX, UV, nrm * probe * frei);
		}
		if (glas > 0.01) {
			// Scheibe: jede sitzt ein wenig anders, das Spiegelbild springt von Fenster zu Fenster
			vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
			vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
			vec3 schief = (vec3(scheibe_id, fract(scheibe_id * 7.3), fract(scheibe_id * 13.7)) - 0.5) * 0.09;
			schief += (vec3(vnoise(vec2(u, v) * 1.6), vnoise(vec2(v, u) * 1.4 + 3.0), 0.5) - 0.5) * 0.03;
			vec3 r = reflect(-vw, normalize(nw + schief));
			emit += stadt_spiegel(r) * schlick(0.1, dot(nw, vw)) * glas * probe * 1.1;
			rough = mix(rough, 0.12, glas * probe);
			spec = mix(spec, 0.3, glas * probe);
		}
	}
	albedo *= 1.0 - wet * 0.22 * (1.0 - smoothstep(0.0, 4.0, v) * 0.6);
	rough = mix(rough, min(rough, 0.5), wet * 0.5);
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emit;
}

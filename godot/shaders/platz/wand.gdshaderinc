// Hauswände am Vorzeige-Platz (Auftrag 68): Putz, Klinker und Naturstein in 2K, dazu das, was echte Fassaden alt macht: Rußfahnen,
// Haarrisse, ausgebesserte Stellen, hochgezogene Feuchte und abgestoßene Farbe am Sockel. Braucht common, material, platz davor.
#include "strasse_mat.gdshaderinc"

void platz_wand(vec2 w, float seed, bool ziegel, bool stein, float alter, float top, float px, inout vec3 albedo, inout float rough, inout vec2 neig) {
	vec2 shift = vec2(seed * 17.3, seed * 9.1);
	float nah = 1.0 - smoothstep(0.004, 0.02, px);
	float size = ziegel ? 1.18 : (stein ? 2.6 : 2.3);
	float feld = ziegel ? P_KLINKER : (stein ? P_GRANIT : P_PUTZ);
	vec2 uv = vec2(w.x, -w.y) / size + shift;
	vec2 dx = dFdx(vec2(w.x, -w.y)) / size;
	vec2 dy = dFdy(vec2(w.x, -w.y)) / size;
	vec4 c = platz_farbe(uv, feld, dx, dy);
	vec4 s = platz_flaeche(uv, feld, dx, dy);
	float gross = vnoise(w * 0.33 + shift) * 0.6 + vnoise(w * 1.3 + shift) * 0.4;
	vec3 a = albedo;
	// Heller Putz ist in der Sonne höchstens 0,54, gestaucht statt gekappt und VOR dem Schmutz: Eine Grenze danach bügelte ihn auf hellen Wänden weg.
	float hell = max(a.r, max(a.g, a.b));
	a *= hell > 0.3 ? (0.3 + 0.24 * (1.0 - exp(-(hell - 0.3) / 0.24))) / hell : 1.0;
	if (ziegel) {
		// die Farbe des Hauses bleibt, die Karte bringt Unterschiede je Stein und die Fugen
		float grau = dot(c.rgb, vec3(0.3, 0.5, 0.2));
		float fuge = smoothstep(0.42, 0.24, c.a);
		a *= mix(mix(vec3(grau), c.rgb, 0.45), vec3(1.05, 1.02, 0.98), fuge * 0.4) * mix(0.72, 1.0, s.w);
		neig += s.xy * 1.1;
		rough = mix(0.78, 0.95, fuge);
	} else {
		a *= mix(vec3(1.0), c.rgb, stein ? 0.6 : 1.35);
		// Reibeputz: feines Korn aus der Nähe
		float korn = vnoise(w * 190.0) * 0.6 + vnoise(w * 420.0) * 0.4;
		a *= mix(1.0, 0.9 + 0.2 * korn, nah * (stein ? 0.0 : 1.0));
		neig += s.xy * 0.9 + (stein ? vec2(0.0) : (vec2(vnoise(w * 190.0 + 0.7), vnoise(w * 190.0 + 9.0)) - 0.5) * 0.5 * nah);
		rough = clamp(s.z + 0.05, 0.7, 1.0);
		// ausgebesserte Stellen mit eigenem Ton
		vec2 fz = w / vec2(2.9, 2.3) + shift;
		float fh = hash21(floor(fz) + seed * 51.0);
		if (fh > 0.86 && !stein) {
			vec2 halb = vec2(0.12 + 0.25 * fract(fh * 91.0), 0.1 + 0.22 * fract(fh * 57.0));
			vec2 d = abs(fract(fz) - 0.5 + (vnoise(w * 4.0) - 0.5) * 0.08) - halb;
			a *= 1.0 + 0.1 * (fract(fh * 33.0) - 0.35) * 2.0 * (1.0 - smoothstep(-0.01, 0.01 + px, max(d.x, d.y)));
		}
		// Haarrisse
		float riss = abs(vnoise(w * vec2(1.3, 0.8) + shift * 3.0 + (vnoise(w * 6.0) - 0.5) * 0.16) - 0.5);
		a *= 1.0 - 0.5 * (1.0 - smoothstep(0.0015, 0.004 + px * 0.8, riss)) * smoothstep(0.55, 0.7, gross) * nah * alter * (stein ? 0.0 : 1.0);
	}
	// Ruß und Regen: breite, weiche Fahnen von oben, unten hochgezogene Feuchte mit Salzrand und Spritzwasser
	float fahne = vnoise(vec2(w.x * 1.7 + seed * 40.0, w.y * 0.12)) * 0.6 + vnoise(vec2(w.x * 6.0 + seed * 90.0, w.y * 0.25)) * 0.4;
	float oben = 0.35 + 0.65 * smoothstep(top - 5.0, top, w.y);
	a *= mix(vec3(1.0), vec3(0.58, 0.55, 0.5), smoothstep(0.48, 0.85, fahne) * oben * (0.3 + 0.6 * alter));
	a *= mix(vec3(0.9, 0.885, 0.86), vec3(1.04, 1.035, 1.03), gross);
	if (!ziegel) {
		// Zeichnung für die Ferne, alles größer als 0,3 m: wolkiger Anstrich, Bahnen vom Streichen je Gerüstlage, vergrauter Regenschatten
		float wolke = vnoise(w * vec2(0.55, 0.8) + shift * 2.0) * 0.5 + vnoise(w * vec2(1.9, 2.3) + shift) * 0.3 + vnoise(w * vec2(4.3, 1.1) + shift) * 0.2;
		a *= 0.84 + 0.3 * smoothstep(0.25, 0.75, wolke);
		float lage = w.y / 2.05 + seed * 3.0 + (vnoise(vec2(w.x * 0.7, seed * 9.0)) - 0.5) * 0.12;
		a *= 1.0 + 0.09 * (hash21(vec2(floor(lage), seed * 77.0)) - 0.5) - 0.07 * smoothstep(0.42, 0.5, abs(fract(lage) - 0.5)) * smoothstep(0.4, 0.6, gross);
		float grau = smoothstep(0.5, 0.78, vnoise(vec2(w.x * 0.8 + seed * 60.0, w.y * 0.3)) * 0.7 + vnoise(w * 2.7 + shift) * 0.3);
		a = mix(a, a * vec3(0.76, 0.755, 0.74), grau * (0.45 + 0.55 * alter));
	}
	float feucht = 0.3 + 0.75 * vnoise(vec2(w.x * 0.9 + seed * 20.0, 3.0)) + 0.18 * vnoise(w * 5.0);
	a *= mix(vec3(1.0), vec3(0.62, 0.59, 0.54), 0.75 * (1.0 - smoothstep(feucht - 0.25, feucht + 0.1, w.y)));
	a *= mix(vec3(1.0), vec3(0.45, 0.42, 0.38), exp(-max(w.y - 0.14, 0.0) * 9.0) * 0.8);
	a *= min(1.0, 0.62 / max(max(a.r, max(a.g, a.b)), 0.001));
	albedo = a;
}

// Brand- und Hofwände: große glatte Flächen bekommen die Geschichte, die sie in echt haben. `ecke` = Meter der Hausecken (weit weg, wenn die
// Wand dort an ein Nachbarhaus stößt), `brand` = kahle Wand zum Nachbarn.
void platz_brandwand(vec2 w, vec2 ecke, float seed, bool brand, bool ziegel, float top, float px, inout vec3 albedo, inout float rough, inout vec2 neig) {
	vec2 shift = vec2(seed * 31.7, seed * 53.1);
	vec3 a = albedo;
	float ger = vnoise(w * 0.42 + shift);
	float fein = vnoise(w * 3.1 + shift);
	float korn = vnoise(w * 13.0 + shift);
	float rand = (fein - 0.5) * 0.5 + (korn - 0.5) * 0.16;
	if (brand && !ziegel) {
		// Abdruck des alten Nachbarhauses: darunter anderer Putz, schräge Dachlinie mit Teerkante, der Kaminzug mit Ruß
		float h0 = top * (0.46 + 0.3 * fract(seed * 71.0));
		float schraeg = (fract(seed * 23.0) - 0.5) * 1.1;
		float linie = h0 + (w.x - 5.0) * schraeg;
		float dl = w.y - linie + rand * 0.1;
		float unter = 1.0 - smoothstep(-0.02, 0.02 + px, dl);
		a *= mix(vec3(1.0), mix(vec3(0.74, 0.7, 0.64), vec3(0.9, 0.8, 0.66), fract(seed * 5.0)), unter);
		a = mix(a, a * vec3(0.4, 0.38, 0.36), (1.0 - smoothstep(0.02, 0.05 + px, abs(dl))) * 0.75 * smoothstep(0.42, 0.7, fein * 0.6 + korn * 0.5));
		// Decken des abgerissenen Hauses: helle Streifen, wo Balken und Tapeten endeten
		float stock = fract(w.y / 3.15 + seed * 7.0) * 3.15;
		a = mix(a, a * 1.28 + 0.02, unter * (1.0 - smoothstep(0.1, 0.13 + px, abs(stock - 0.2 + rand * 0.05))) * smoothstep(0.35, 0.6, ger + 0.1) * 0.8);
		float kx = 1.6 + 4.0 * fract(seed * 13.0);
		float kamin = (1.0 - smoothstep(0.24, 0.3, abs(mod(w.x, 9.0) - kx + rand * 0.12))) * step(w.y, linie + 1.4);
		a = mix(a, a * vec3(0.5, 0.47, 0.44), kamin * (0.4 + 0.5 * vnoise(vec2(w.x * 3.0, w.y * 0.7) + shift)));
		// abgeplatzter Putz: darunter der Hintermauerziegel, die Kante wirft Schatten und ist hell gebrochen
		float loch = vnoise(w * vec2(0.36, 0.3) + shift * 1.7) * 0.62 + vnoise(w * 1.15 + shift) * 0.28 + korn * 0.1;
		float grenze = 0.665 - 0.12 * exp(-w.y * 0.55) - 0.05 * exp(-max(top - w.y, 0.0));
		float offen = smoothstep(grenze - 0.002, grenze + 0.004 + px * 0.2, loch);
		if (loch > grenze - 0.06) {
			vec2 uv = vec2(w.x, -w.y) / 1.18 + shift;
			vec2 dx = dFdx(vec2(w.x, -w.y)) / 1.18;
			vec2 dy = dFdy(vec2(w.x, -w.y)) / 1.18;
			vec4 c = platz_farbe(uv, P_KLINKER, dx, dy);
			vec4 s = platz_flaeche(uv, P_KLINKER, dx, dy);
			vec3 stein = vec3(0.235, 0.135, 0.095) * c.rgb * mix(0.65, 1.0, s.w);
			stein = mix(stein, vec3(0.3, 0.285, 0.26), smoothstep(0.5, 0.75, fein) * 0.55);        // Reste vom Mörtel
			float abbruch = smoothstep(grenze - 0.014, grenze - 0.002, loch) * (1.0 - offen);
			a = mix(a, a * 1.18 + 0.03, abbruch * 0.7);
			a = mix(a, stein * mix(0.45, 1.0, smoothstep(grenze, grenze + 0.02, loch)), offen);
			rough = mix(rough, 0.95, offen);
			neig = mix(neig, s.xy, offen);
			float weg = 1.0 - smoothstep(0.01, 0.05, px);
			neig += normalize(vec2(vnoise((w + vec2(0.05, 0.0)) * 1.15 + shift) - vnoise((w - vec2(0.05, 0.0)) * 1.15 + shift),
					vnoise((w + vec2(0.0, 0.05)) * 1.15 + shift) - vnoise((w - vec2(0.0, 0.05)) * 1.15 + shift)) + 1e-5) * -0.8 * abbruch * weg;
		}
	}
	// Flicken in drei Größen mit eigenem Ton, abgezogen mit der Kelle; einer ist frisch und hell
	if (!ziegel) {
		for (int i = 0; i < 2; i++) {
			vec2 feld = i == 0 ? vec2(4.3, 3.6) : vec2(1.9, 1.5);
			vec2 z = w / feld + shift * float(i + 1);
			float h = hash21(floor(z) + float(i) * 7.0);
			if (h > 0.7) {
				vec2 q = (fract(z) - 0.5) * feld;
				vec2 halb = feld * vec2(0.14 + 0.24 * fract(h * 77.0), 0.12 + 0.24 * fract(h * 41.0));
				vec2 d = abs(q + rand * 0.05) - halb;
				float dd = max(d.x, d.y);
				float drin = 1.0 - smoothstep(-0.012, 0.012 + px, dd);
				vec3 ton = mix(vec3(0.8, 0.79, 0.78), vec3(1.2, 1.17, 1.1), fract(h * 19.0));
				float kelle = vnoise(vec2(dot(w, vec2(0.8, 0.6)) * 2.0, dot(w, vec2(-0.6, 0.8)) * 17.0) + shift);
				a = mix(a, a * ton * (0.93 + 0.14 * kelle), drin);
				a *= 1.0 - 0.16 * (1.0 - smoothstep(0.004, 0.012 + px, abs(dd))) * (1.0 - smoothstep(0.004, 0.02, px)) * smoothstep(0.3, 0.6, fein);
			}
		}
	}
	// Wasser: von der Mauerkrone schwarze Zungen, unten Algen. Wo die Rinne tropft, eine nasse Bahn über die ganze Höhe
	float zunge = vnoise(vec2(w.x * 2.4 + shift.x, 1.0)) * 0.65 + vnoise(vec2(w.x * 9.0 + shift.y, w.y * 0.18)) * 0.35;
	float tiefe = mix(0.6, 6.5, zunge * zunge);
	float lauf = (1.0 - smoothstep(tiefe * 0.25, tiefe, top - w.y)) * (0.55 + 0.45 * vnoise(vec2(w.x * 21.0, w.y * 0.35) + shift));
	a *= mix(vec3(1.0), vec3(0.34, 0.325, 0.3), clamp(lauf, 0.0, 1.0) * (brand ? 0.8 : 0.45));
	float bahn_x = mod(w.x + 3.0 * fract(seed * 29.0), 7.3) - 3.4;
	float bahn = exp(-pow(bahn_x / (0.12 + 0.3 * vnoise(vec2(w.y * 0.5, 7.0) + shift)), 2.0)) * step(0.4, fract(seed * 37.0));
	a *= mix(vec3(1.0), vec3(0.46, 0.45, 0.38), bahn * (0.45 + 0.4 * fein) * (brand ? 1.0 : 0.5));
	float algen = (1.0 - smoothstep(0.2, 1.7 + 1.3 * ger, w.y)) * smoothstep(0.35, 0.7, fein * 0.5 + ger * 0.5);
	a = mix(a, a * vec3(0.62, 0.7, 0.42), algen * 0.7);
	// Salzränder über dem Sockel
	a = mix(a, a * 1.16 + 0.018, smoothstep(0.06, 0.0, abs(w.y - 1.1 - 0.9 * vnoise(vec2(w.x * 0.8, 2.0) + shift) - rand * 0.2)) * 0.45 * float(!ziegel));
	albedo = a * min(1.0, 0.6 / max(max(a.r, max(a.g, a.b)), 0.001));
}

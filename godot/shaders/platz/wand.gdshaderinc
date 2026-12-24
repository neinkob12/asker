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
	float feucht = 0.3 + 0.75 * vnoise(vec2(w.x * 0.9 + seed * 20.0, 3.0)) + 0.18 * vnoise(w * 5.0);
	a *= mix(vec3(1.0), vec3(0.62, 0.59, 0.54), 0.75 * (1.0 - smoothstep(feucht - 0.25, feucht + 0.1, w.y)));
	a *= mix(vec3(1.0), vec3(0.45, 0.42, 0.38), exp(-max(w.y - 0.14, 0.0) * 9.0) * 0.8);
	// heller Putz bleibt unter 0,65, sonst brennt er im neuen Licht aus
	a *= min(1.0, 0.62 / max(max(a.r, max(a.g, a.b)), 0.001));
	albedo = a;
}

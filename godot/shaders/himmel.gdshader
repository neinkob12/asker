// Wolken, Mond, Sterne und Sonnenscheibe (Auftrag 67, scripts/details/sky_dome.gd). Eine Kuppel um die Kamera, die immer ganz hinten liegt.
// Sie steht neben dem eigentlichen Himmel, weil jede Änderung an ihm die Spiegelungen der ganzen Stadt neu rechnen ließe.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "common.gdshaderinc"

uniform vec3 sonne = vec3(0.0, 1.0, 0.0);      // Richtung zur Sonne
uniform vec3 mond = vec3(0.0, 1.0, 0.0);
uniform vec3 oben = vec3(0.3, 0.5, 0.8);
uniform vec3 rand = vec3(0.6, 0.7, 0.85);
uniform float nacht = 0.0;
uniform float glut = 0.0;                      // Dämmerung 0 bis 1
uniform float decke = 0.35;                    // Bewölkung 0 bis 1
uniform vec2 zug = vec2(0.0);                  // so weit sind die Wolken gezogen
uniform float mondphase = 0.35;                // −1 bis 1: Schatten auf der Scheibe
uniform int lagen = 4;

varying vec3 v_dir;

void vertex() {
	v_dir = VERTEX;
	vec4 p = PROJECTION_MATRIX * vec4((VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz, 1.0);
	p.z = p.w * 1e-6;                          // Tiefe von hinten gezählt: hinter allem, vor dem Himmel
	POSITION = p;
}

float wolke(vec2 p, int n) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < n; i++) {
		s += a * vnoise(p);
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 3.7;
		a *= 0.5;
	}
	return s;
}

void fragment() {
	vec3 d = normalize(v_dir);
	vec3 farbe = vec3(0.0);
	float a = 0.0;
	float hoch = d.y;
	if (hoch > 0.0) {
		// Sterne und Mond liegen hinter den Wolken
		float dunst = smoothstep(0.02, 0.35, hoch);
		if (nacht > 0.3) {
			vec3 g = d * 70.0;
			vec3 z = floor(g);
			float h = hash21(z.xy + z.z * 17.3);
			vec3 m = fract(g) - 0.5 - (vec3(hash21(z.yz), hash21(z.zx + 3.0), hash21(z.xy + 9.0)) - 0.5) * 0.6;
			float stern = step(0.972, h) * (1.0 - smoothstep(0.04, 0.13, length(m))) * (0.35 + 0.65 * fract(h * 917.0));
			a = stern * dunst * smoothstep(0.55, 1.0, nacht) * 0.8;
			farbe = vec3(0.85, 0.9, 1.0);
			float cm = dot(d, mond);
			if (cm > 0.985) {
				vec3 mx = normalize(cross(vec3(0.0, 1.0, 0.0), mond));
				vec3 my = cross(mond, mx);
				vec2 q = vec2(dot(d, mx), dot(d, my)) / 0.027;
				float r = length(q);
				float scheibe = 1.0 - smoothstep(0.94, 1.0, r);
				float kante = mondphase * sqrt(max(1.0 - q.y * q.y, 0.0));
				float licht = smoothstep(-0.10, 0.10, q.x - kante);
				float flecken = 1.0 - 0.32 * smoothstep(0.45, 0.62, wolke(q * 2.1 + 5.0, 3));
				vec3 mf = vec3(0.98, 0.95, 0.86) * flecken * (0.05 + 1.35 * licht);
				farbe = mix(farbe, mf, scheibe);
				a = max(a, scheibe * nacht);
				float hof = exp(-max(r - 0.9, 0.0) * 0.8) * 0.3 * nacht * (1.0 - scheibe);
				farbe = mix(farbe, vec3(0.7, 0.76, 0.9), hof / max(hof + a, 1e-4));
				a = max(a, hof);
			}
		}
		// Sonne: Scheibe und weiter Schein, tief am Horizont größer und rot
		float cs = max(dot(d, sonne), 0.0);
		if (nacht < 0.98) {
			float tief = 1.0 - smoothstep(0.05, 0.35, sonne.y);
			float sch = smoothstep(cos(mix(0.012, 0.024, tief)), cos(mix(0.009, 0.020, tief)), cs);
			vec3 sf = mix(vec3(1.0, 0.95, 0.84), vec3(1.0, 0.56, 0.24), tief);
			float schein = pow(cs, mix(260.0, 38.0, tief)) * mix(0.35, 0.55, tief);
			float s = max(sch, schein) * (1.0 - nacht) * step(0.0, sonne.y + 0.05);
			farbe = mix(farbe, sf * (1.0 + 1.2 * sch), s / max(s + a * (1.0 - s), 1e-4));
			a = max(a, s);
		}
		// Wolken: eine Schicht in der Höhe, der Blick trifft sie unterschiedlich weit weg
		vec2 p = d.xz / (hoch + 0.11) * 1.25 + zug;
		float n = wolke(p + 0.35 * vec2(vnoise(p * 0.7 + 4.0), vnoise(p * 0.7 + 9.0)), lagen);
		float grenze = mix(0.63, 0.12, decke);
		float dicht = smoothstep(grenze, grenze + mix(0.20, 0.34, decke), n);
		if (dicht > 0.004) {
			// Licht: ein zweiter Griff ein Stück zur Sonne hin; ist es dort dünner, ist diese Seite hell
			vec2 zur = normalize(sonne.xz + 1e-4) * 0.16;
			float n2 = wolke(p + zur + 0.35 * vec2(vnoise(p * 0.7 + 4.0), vnoise(p * 0.7 + 9.0)), max(lagen - 1, 2));
			float hell = clamp(0.55 + (n - n2) * 3.2, 0.0, 1.0);
			vec3 schatten = mix(mix(oben, rand, 0.55) * 0.82, vec3(0.62, 0.65, 0.70), 0.45 * (1.0 - nacht));
			vec3 licht = vec3(1.0, 0.985, 0.95);
			licht = mix(licht, mix(vec3(1.0, 0.50, 0.26), vec3(0.95, 0.42, 0.40), 1.0 - smoothstep(-0.2, 0.9, dot(d.xz, normalize(sonne.xz + 1e-4)))), glut * 0.92);
			schatten = mix(schatten, vec3(0.38, 0.30, 0.42), glut * 0.8);
			// nachts leuchtet die Stadt die Wolken von unten an, der Mond säumt sie
			vec3 nf = vec3(0.225, 0.19, 0.20) + vec3(0.07, 0.075, 0.095) * hell;
			vec3 wf = mix(mix(schatten, licht, hell * (1.0 - 0.55 * decke)), nf, nacht);
			wf += vec3(1.0, 0.8, 0.55) * pow(cs, 12.0) * (1.0 - dicht) * 0.5 * (1.0 - nacht);
			float wa = dicht * mix(0.88, 0.96, decke) * smoothstep(0.0, 0.10, hoch);
			farbe = mix(farbe * (a / max(a + wa * (1.0 - a), 1e-4)) + wf * 0.0, wf, clamp(wa / max(wa + a * (1.0 - wa), 1e-4), 0.0, 1.0));
			a = wa + a * (1.0 - wa);
		}
	}
	ALBEDO = pow(max(farbe, vec3(0.0)), vec3(2.2));      // oben sind alle Farben so geschrieben, wie man sie sieht
	ALPHA = clamp(a, 0.0, 1.0);
}

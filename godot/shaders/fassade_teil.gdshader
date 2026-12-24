// Bauteile der neuen Fassaden (Auftrag 61, docs/haeuser.md). COLOR.rgb = Farbe, COLOR.a: 1 = Schmuckfarbe des Hauses (INSTANCE_CUSTOM.rgb),
// 0,5 = Glas, 0 = eigene Farbe. Ein Material für alle Teile; `leiste` = Gesimse und Leisten in den Haus-Kacheln (keine Exemplare).
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "platz.gdshaderinc"
#include "platz/spiegel.gdshaderinc"
#include "platz/strasse_mat.gdshaderinc"
#include "platz/kante.gdshaderinc"

uniform float night = 0.0;
uniform float lit_share = 0.55;
uniform float wet = 0.0;
uniform float leiste = 0.0;

varying vec3 v_w;
varying vec3 v_tint;
varying float v_rnd;
varying vec4 v_kante;           // Abstand zu den drei Kanten des Dreiecks, w = 2: bekannt (Auftrag 68)

void vertex() {
	v_kante = CUSTOM0;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_tint = leiste > 0.5 ? vec3(1.0) : mix(vec3(1.0), INSTANCE_CUSTOM.rgb, step(0.75, COLOR.a));
	v_rnd = leiste > 0.5 ? 0.5 : INSTANCE_CUSTOM.a;
}

void fragment() {
	// Normale je Dreieck, am Blickvektor ausgerichtet (klare Kanten, siehe flat.gdshader)
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
	NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 c = COLOR.rgb * v_tint;
	float rough = 0.85;
	float glas = step(0.25, COLOR.a) * step(COLOR.a, 0.75) * (1.0 - leiste);
	if (glas > 0.5) {
		vec3 V = normalize(CAMERA_POSITION_WORLD - v_w);
		vec3 r = reflect(-V, nw);
		EMISSION = platz_spiegel(r, v_w, 1.0) * schlick(0.1, dot(nw, V)) * probe_maske()
				+ vec3(1.0, 0.66, 0.34) * 0.26 * step(v_rnd, lit_share * 0.8) * smoothstep(0.3, 0.7, night);
		rough = 0.12;
	} else {
		// Staub oben auf Gesimsen, dunkler auf der Unterseite; grobe Töne statt feinem Korn
		float n = vnoise(vec2(v_w.x + v_w.z, v_w.y) * 1.7);
		c *= 0.93 + 0.1 * n;
		c *= mix(1.0, 0.86, smoothstep(0.5, 0.95, nw.y));
		c *= mix(1.0, 0.8, smoothstep(0.5, 0.95, -nw.y));
		c *= mix(1.0, 0.7, leiste * exp(-max(v_w.y, 0.0) * 4.0) * (0.6 + 0.6 * n));       // Spritzwasser am Sockel
		float neu = probe_maske() * platz_maske(v_w);
		if (neu > 0.002) {
			// Vorzeige-Platz (Auftrag 68): Stuck und Leisten aus gestrichenem Putz, Ruß in Läufen, Taubendreck und Moos oben drauf
			vec2 q = abs(nw.y) > 0.6 ? v_w.xz : vec2(abs(nw.x) > abs(nw.z) ? v_w.z : v_w.x, -v_w.y);
			vec2 dx = dFdx(q) / 1.4;
			vec2 dy = dFdy(q) / 1.4;
			vec4 t = platz_farbe(q / 1.4, P_PUTZ, dx, dy);
			vec4 f = platz_flaeche(q / 1.4, P_PUTZ, dx, dy);
			vec3 a = c * mix(vec3(1.0), t.rgb, 1.3);
			float lauf = vnoise(vec2(q.x * 7.0, q.y * 0.6)) * 0.6 + vnoise(vec2(q.x * 19.0, q.y * 1.1)) * 0.4;
			a *= mix(vec3(1.0), vec3(0.55, 0.52, 0.47), smoothstep(0.45, 0.8, lauf) * 0.65);
			a = mix(a, vec3(0.13, 0.125, 0.1), smoothstep(0.7, 0.97, nw.y) * (0.35 + 0.5 * vnoise(q * 9.0)));
			a *= mix(1.0, 0.72, smoothstep(0.6, 0.95, -nw.y));
			a *= min(1.0, 0.65 / max(max(a.r, max(a.g, a.b)), 0.001));
			c = mix(c, a, neu);
			rough = mix(rough, clamp(f.z, 0.65, 1.0), neu);
			vec3 seite = abs(nw.x) > abs(nw.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
			NORMAL = normalize((VIEW_MATRIX * vec4(nw + (abs(nw.y) > 0.6 ? vec3(f.x, 0.0, -f.y) : seite * f.x + vec3(0.0, f.y, 0.0)) * 0.7 * neu, 0.0)).xyz);
			if (v_kante.w > 1.5) {
				vec3 tx = dFdx(VERTEX);
				vec3 ty = dFdy(VERTEX);
				float px = max(length(tx), length(ty));
				vec3 k1 = cross(ty, flat_n);
				vec3 k2 = cross(flat_n, tx);
				float det = max(abs(dot(tx, k1)), 1e-9);
				vec3 raus = vec3(0.0);
				float da = 9.0;
				for (int i = 0; i < 3; i++) {
					float d = v_kante[i];
					raus -= normalize(k1 * dFdx(d) + k2 * dFdy(d) + vec3(0.0, 0.0, 1e-12)) * sign(dot(tx, k1)) * kante_rund(d, 0.011, px);
					da = min(da, d);
				}
				NORMAL = normalize(NORMAL + raus * 0.85 * neu);
				vec3 k = c;
				kante_abrieb(v_w, da, 0.008, 1.0 - smoothstep(0.4, 1.6, v_w.y), px, k, rough);
				c = mix(c, k, neu);
			}
		}
		c *= 1.0 - wet * 0.16;
		rough = mix(rough, 0.45, wet * 0.5);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}

// Undurchsichtige kleine Gegenstände (Auftrag 58): Metall, Kunststoff, Holz, Papier aus einem Sammelbild, blanke Kanten, Spiegelung.
// Grafikstufe niedrig (`probe_guete` 0): nur die Farbe, keine Normalen, keine Spiegelung.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "gegenstand.gdshaderinc"

uniform float lift = 0.0;                                   // Eigenhelligkeit in der Hand: nachts bleibt der Gegenstand lesbar
uniform vec4 faerbung : source_color = vec4(1.0);           // Glas der einfachen Flasche (weiße Ecken auf dem Feld Gummi), Ware im Tütchen
uniform float daempfen = 1.0;                               // dunkler für helle Dinge ganz dicht am Auge (Papier des Joints)
uniform float mal = 1.0;                                    // Kachelung

void fragment() {
	int feld = int(UV2.x + 0.5);
	float rand = clamp(UV2.y, 0.0, 1.0);
	vec3 ton = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float zu = clamp(COLOR.a, 0.0, 1.0);
	vec2 uv = vec2(UV.x, UV.y) * mal;
	vec3 t = texture(farbe, vec3(uv, float(feld))).rgb;
	bool bild = feld == G_ETIKETT || feld == G_RUECKSEITE || feld == G_KRONKORKEN || feld == G_BILDSCHIRM || feld == G_DOSE || feld == G_GELD || feld == G_KASTEN;
	bool ware = feld == G_BLUETE || feld == G_HARZ || feld == G_KRUME;
	vec3 c = ton * (bild ? t : t / DING_MEAN);
	if (ware || (feld == G_GUMMI && COLOR.r > 0.99)) {
		c *= faerbung.rgb;
	}
	c *= daempfen;
	float metall = feld == G_STAHL || feld == G_KLINGE ? 1.0 : (feld == G_KRONKORKEN || feld == G_DOSE ? 0.35 : 0.0);
	if (probe_guete == 0) {
		ALBEDO = c * zu;
		METALLIC = metall * 0.4;
		ROUGHNESS = metall > 0.5 ? 0.4 : 0.7;
		EMISSION = c * (lift + metall * 0.25);
	} else {
		vec3 f = texture(flaeche, vec3(uv, float(feld))).rgb;
		f = dot(f, f) < 4.0 ? f : vec3(0.5, 0.5, 0.6);
		float rau = f.b;
		// Abrieb: An den Kanten ist die Brünierung weg (Metall wird blank, Kunststoff heller), unregelmäßig durch die Karte selbst
		float riss = smoothstep(0.35, 0.9, rand + (dot(t, vec3(0.333)) - 0.5) * 1.6 + (vnoise(uv * 23.0) - 0.5) * 0.7);
		if (feld == G_STAHL) {
			c = mix(c, vec3(0.34, 0.335, 0.32), riss * 0.75);
			rau = mix(rau, 0.24, riss);
			// Kratzer im Feld selbst sind blank
			c += vec3(0.16) * smoothstep(0.66, 0.95, t.r);
		} else if (feld == G_KLINGE) {
			c = mix(c, vec3(0.86, 0.87, 0.9), rand * 0.8);
			rau = mix(rau, 0.13, rand);
		} else if (metall < 0.1 && !ware && !bild) {
			c = mix(c, c * 1.9 + 0.008, riss * 0.6);
			rau = mix(rau, rau * 0.75, riss);
		}
		vec2 kipp = f.rg * 2.0 - 1.0;
		if (feld == G_BILDSCHIRM || feld == G_HANDYGLAS) {
			kipp = vec2(0.0);
		}
		float perle = 0.0;
		if (naesse > 0.01 && !ware) {
			vec2 tuv = uv * (feld == G_ETIKETT || feld == G_RUECKSEITE ? 1.0 : 1.7) + 0.37;
			vec3 tr = texture(farbe, vec3(tuv, float(G_FINGER))).rgb;
			perle = smoothstep(0.05, 0.4, tr.g) * naesse;
			kipp = mix(kipp, texture(flaeche, vec3(tuv, float(G_FINGER))).rg * 2.0 - 1.0, perle);
			c *= mix(1.0, 0.75, naesse * (1.0 - metall));
			rau = mix(mix(rau, min(rau, 0.3), naesse * 0.7), 0.05, perle);
		}
		vec3 n = mat_kippen(normalize(NORMAL), VERTEX, uv, kipp);
		NORMAL = n;
		float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
		vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz);
		vec3 f0 = mix(vec3(0.04), c, metall);
		vec3 fr = f0 + (max(vec3(1.0 - rau), f0) - f0) * pow(1.0 - ndv, 5.0);
		ALBEDO = c * mix(1.0, zu, 0.85);
		METALLIC = metall * 0.85;
		ROUGHNESS = clamp(rau, 0.05, 1.0);
		SPECULAR = 0.5;
		AO = zu;
		AO_LIGHT_AFFECT = 0.4;
		EMISSION = umgebung(r, rau) * fr * zu * zu * mix(0.75, 0.9, metall) + c * lift * zu;
		// Nachts ein kühler Schimmer an Rändern und blanken Kanten, sonst verschwindet Dunkles vor dunklem Grund
		if (!bild && !ware) {
			EMISSION += vec3(0.085, 0.1, 0.13) * probe_nacht * zu * (0.12 + 0.9 * pow(1.0 - ndv, 2.0) + 0.7 * riss);
		}
	}
}

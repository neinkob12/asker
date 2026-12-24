// Neue Ladenfronten (Auftrag 68, tools/platz/build_fronten.py): Stein, Klinker, Lack, Metall, Stoff und leuchtende Schilder.
//   COLOR = Farbe (sRGB), a = Eigenleuchten   UV = Lage in Metern   UV2.x = Karte + Rauheit * 0,98   UV2.y = Lichtschein der Fenster + 2 * Metall
shader_type spatial;
render_mode cull_back;

#include "../common.gdshaderinc"
#include "../material.gdshaderinc"
#include "strasse_mat.gdshaderinc"

uniform float night = 0.0;                 // wie hell Laternen und Schilder brennen
global uniform float wetter_nass;
instance uniform float weg : hint_range(0.0, 1.0) = 0.0;          // 1 = verschwunden (Tür, sobald der echte Raum da ist)
uniform vec3 spill_color : source_color = vec3(1.0, 0.76, 0.5);

varying flat vec3 v_art;                    // Karte, Rauheit, Metall
varying flat float v_schein;
varying flat vec4 v_col;
varying vec3 v_ort;

void vertex() {
	v_art = vec3(floor(UV2.x + 0.001), clamp(fract(UV2.x + 0.001) / 0.98, 0.0, 1.0), step(1.5, UV2.y));
	v_schein = UV2.y - 2.0 * v_art.z;
	v_col = vec4(mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, step(COLOR.rgb, vec3(0.04045))), COLOR.a);
	v_ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (weg > 0.001 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) < weg) {
		discard;
	}
	vec3 c = v_col.rgb;
	float rau = v_art.y;
	float glow = v_col.a;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	float px = max(length(dx), length(dy));
	float nah = 1.0 - smoothstep(0.004, 0.02, px);
	float frei = 1.0 - step(0.02, glow);
	int feld = int(v_art.x);
	if (feld < 8) {
		float m = feld == 5 ? 1.35 : (feld == 7 ? 0.9 : 2.0);
		vec4 t = platz_farbe(UV / m, float(feld), dx / m, dy / m);
		vec4 s = platz_flaeche(UV / m, float(feld), dx / m, dy / m);
		c *= mix(vec3(1.0), t.rgb, feld == 7 ? 0.55 : 1.0) * mix(0.75, 1.0, s.w);
		rau = clamp(mix(rau, rau * s.z * 1.25, 0.6), 0.05, 1.0);
		NORMAL = mat_kippen(NORMAL, VERTEX, UV, s.xy * (feld == 5 ? 1.0 : 0.45));
	} else if (feld == 9) {
		// Markisenstoff: Gewebe, Regenflecken, vom Dreck gestreift
		vec2 w = UV * 420.0;
		float web = mix(0.5, 0.5 + 0.25 * (sin(w.x) + sin(w.y)), 1.0 - smoothstep(0.001, 0.006, px));
		c *= 0.86 + 0.18 * web;
		c *= 1.0 - 0.22 * smoothstep(0.45, 0.8, vnoise(vec2(UV.x * 5.0, UV.y * 0.8)) * 0.6 + vnoise(UV * 1.3) * 0.4);
	} else if (frei > 0.5) {
		// Lack und Metall: ganz leicht wellig, feiner Staub, kleine Unterschiede im Glanz
		float w = vnoise(v_ort.xy * 2.3 + v_ort.z * 1.7);
		rau = clamp(rau * (0.8 + 0.5 * vnoise(UV * 7.0) * nah + 0.1 * w), 0.06, 1.0);
		if (v_art.z > 0.5) {
			rau = clamp(rau + 0.12 * (vnoise(vec2(UV.x * 6.0, UV.y * 260.0)) - 0.5) * nah, 0.1, 1.0);
		}
		c *= 0.95 + 0.1 * w;
	}
	// Schmutz: Spritzwasser unten, Läufe unter Kanten, Staub auf waagerechten Flächen
	float h = v_ort.y - 0.14;
	float lauf = vnoise(vec2(UV.x * 9.0, UV.y * 0.7)) * vnoise(vec2(UV.x * 2.3 + 5.0, UV.y * 0.4));
	float dreck = exp(-max(h, 0.0) * 5.0) * (0.45 + 0.6 * vnoise(UV * 6.0)) + 0.3 * smoothstep(0.3, 0.7, lauf);
	c = mix(c, vec3(0.085, 0.075, 0.062), clamp(dreck, 0.0, 1.0) * 0.5 * frei);
	rau = mix(rau, 0.85, clamp(dreck, 0.0, 1.0) * 0.6 * frei);
	vec3 n_welt = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	c = mix(c, vec3(0.2, 0.185, 0.165), 0.22 * smoothstep(0.7, 1.0, n_welt.y) * frei);
	float w2 = wetter_nass * smoothstep(-0.2, 0.6, n_welt.y + 0.3);
	c *= 1.0 - 0.3 * w2 * frei;
	rau = mix(rau, 0.12, w2 * 0.7);
	ALBEDO = c * min(1.0, 0.65 / max(max(c.r, max(c.g, c.b)), 0.001));      // nichts über 0,65, sonst brennt es im neuen Licht aus
	ROUGHNESS = rau;
	METALLIC = v_art.z * 0.9;
	SPECULAR = 0.5;
	// Leuchtkästen: Röhren dahinter, darum nicht ganz gleichmäßig; am Tag nur ein Hauch
	float roehre = 0.82 + 0.22 * vnoise(vec2(UV.x * 1.7, 3.0)) + 0.1 * sin(UV.y * 11.0);
	EMISSION = c * (glow * mix(0.22, 2.4, night) * roehre + spill_color * v_schein * night * 0.5 * frei);
}

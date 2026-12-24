// Ladenfronten aus data/shop_fronts*.bin (Auftrag 56, tools/shop_fronts.py): Farbe, Normale und Leuchten stehen je Ecke in CUSTOM0/1.
//   CUSTOM0  rgb = Farbe (sRGB), a = Anteil des Lichtscheins vom Schaufenster (wie bei shopfront.gdshader); 0 = hinter der Scheibe
//   CUSTOM1  rgb = Normale * 0.5 + 0.5, a = Eigenleuchten (Schild, Auslage, Lampen)
// Die Normale kommt aus den Daten, nicht aus Ableitungen: Kleine Buchstaben flimmern sonst in der Ferne.
shader_type spatial;
render_mode cull_back;

uniform float night = 0.0;
uniform vec3 spill_color : source_color = vec3(1.0, 0.72, 0.42);
uniform float spill_strength = 0.75;
uniform float glow_day = 0.10;
uniform float glow_night = 1.35;
uniform float open_share = 1.0;      // 0 = alles dunkel (nur Vorschau)

varying flat vec4 face_col;
varying flat float face_glow;
varying vec3 v_world;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "bruch.gdshaderinc"
#include "platz/front_weg.gdshaderinc"

void vertex() {
	face_col = vec4(pow(CUSTOM0.rgb, vec3(2.2)), CUSTOM0.a);
	face_glow = CUSTOM1.a;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(CUSTOM1.rgb * 2.0 - 1.0039);
	if (platz_weg(v_world)) {
		VERTEX = vec3(0.0, -60.0, 0.0);     // Auftrag 68: hier steht die neue Front
	}
}

void fragment() {
	ALBEDO = face_col.rgb;
	vec3 mirror = vec3(0.0);
	vec4 kaputt = vec4(0.0);                // Auftrag 67: zerbrochene Scheibe
	float px = length(fwidth(v_world));
	if (bruch_zahl > 0 && face_col.a < 0.006) {
		vec2 q;
		int nr = bruch_finden(v_world, CAMERA_POSITION_WORLD, true, q);
		if (nr >= 0) {
			vec2 halb = bruch[nr * 4 + 1].xy;
			kaputt = bruch_bild(nr, q, -halb, halb, px);
		}
	}
	if (face_col.a > 0.002 && face_col.a < 0.006) {
		// Runde Ware hinter der Scheibe (Auftrag 59): die Spiegelung gehört zur Scheibe, nicht zur Rundung, deshalb hier nur ein Hauch
		ALBEDO *= mix(0.55, 0.9, night);
		mirror = mix(vec3(0.4, 0.45, 0.5), vec3(0.012, 0.014, 0.03), night) * 0.05;
	} else if (face_col.a < 0.002) {
		// Schaufenster ohne eigene Glasscheibe (spart durchsichtige Flächen): Am Tag ist es drinnen dunkler, dazu spiegelt sich oben der
		// Himmel und unten die Straße, je flacher der Blick, desto stärker.
		ALBEDO *= mix(0.5, 0.9, night);
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, normalize(NORMAL + vec3(kaputt.zw, 0.0))), 0.0)).xyz;
		float f = 0.05 + 0.75 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		mirror = mix(mix(vec3(0.13, 0.13, 0.13), vec3(0.62, 0.74, 0.88), smoothstep(0.02, 0.14, r.y)), vec3(0.012, 0.014, 0.03), night) * f;
		float probe = probe_maske();
		if (probe > 0.002) {
			// die Scheibe hängt nie ganz glatt: das Spiegelbild wellt sich ein wenig
			vec3 well = vec3(vnoise(v_world.xy * 0.9) - 0.5, vnoise(v_world.zy * 0.8 + 7.0) - 0.5, vnoise(v_world.xz + v_world.y) - 0.5) * 0.035;
			mirror = mix(mirror, stadt_spiegel(normalize(r + well)) * (schlick(0.09, dot(NORMAL, VIEW)) * 1.15), probe);
		}
	}
	if (kaputt.x > 0.5) {
		mirror = vec3(0.0);                  // kein Glas mehr: nichts spiegelt
	} else if (kaputt.y > 0.0) {
		mirror = mix(mirror, mix(probe_horizont * 0.75 + 0.1, vec3(0.13, 0.12, 0.1), probe_nacht), kaputt.y);
	}
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
	float glow = face_glow * mix(glow_day, glow_night, night) * open_share;
	EMISSION = face_col.rgb * (glow + spill_color * face_col.a * night * spill_strength) + mirror;
}

// Schaufenster und Türglas am Vorzeige-Platz (Auftrag 68): dahinter ein in Cycles gerechneter Laden mit echter Tiefe
// (tools/platz/build_auslagen.py). Der Blick läuft erst durch die Auslage dicht an der Scheibe, dann durch den Raum; davor spiegelt das Glas.
//   UV = Lage im Raumbild in Metern (x von der Mitte, y über dem Boden)   UV2.x = Raumart (+ 0,5 = gespiegelt)   UV2.y = 1 Tür (ohne Auslage), 2 Fenster, hinter dem nie ein echter Raum steht
// `echt`: 1 = dahinter steht der begehbare Raum, dann bleibt nur die Auslage (blendet gerastert über).
shader_type spatial;
render_mode cull_back;

#include "../common.gdshaderinc"
#include "../material.gdshaderinc"
#include "../bruch.gdshaderinc"
#include "../platz.gdshaderinc"
#include "spiegel.gdshaderinc"

uniform sampler2DArray raum : source_color, filter_linear_mipmap, repeat_disable;             // A = Tiefe / TIEFE
uniform sampler2DArray auslage : source_color, filter_linear_mipmap, repeat_disable;          // A = 0 leer, sonst 0,25 + 0,75 * Tiefe / VORN
uniform float night = 0.0;
instance uniform float echt : hint_range(0.0, 1.0) = 0.0;
instance uniform float offen : hint_range(0.0, 1.0) = 1.0;                                      // 0 = Laden zu, nur Notlicht

const float HALB = 2.2;                     // halbe Breite, Höhe und Tiefe des Raums (gleich mit build_auslagen.py)
const float HOCH = 2.65;
const float TIEFE = 4.6;
const float VORN = 0.75;
const float KAMERA = 2.6;

varying vec3 v_ort;
varying flat vec2 v_art;

void vertex() {
	v_ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_art = UV2;
}

// Raumpunkt -> Lage im Bild
vec2 bild(vec3 p) {
	float k = KAMERA / (KAMERA + p.z);
	return vec2(0.5 + p.x * k / (2.0 * HALB), 0.5 - (p.y - HOCH * 0.5) * k / HOCH);
}

void fragment() {
	vec2 breite = fwidth(UV);
	float px = max(breite.x, breite.y);
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec4 kaputt = vec4(0.0);
	if (bruch_zahl > 0) {
		vec2 q;
		int nr = bruch_finden(v_ort, CAMERA_POSITION_WORLD, true, q);
		if (nr >= 0) {
			vec2 halb = bruch[nr * 4 + 1].xy;
			kaputt = bruch_bild(nr, q, -halb, halb, px);
		}
	}
	vec3 re = vec3(nw.z, 0.0, -nw.x);
	vec3 rd = vec3(dot(vw, re), vw.y, max(-dot(vw, nw), 0.02));
	rd /= rd.z;                              // je Meter Tiefe
	vec3 ro = vec3(UV, 0.0);
	float feld = floor(v_art.x);
	rd.x *= fract(v_art.x) > 0.25 ? -1.0 : 1.0;             // gespiegelt, damit breite Läden sich nicht wiederholen
	float lod = max(log2(px / (2.0 * HALB) * 2048.0), 0.0);

	// Auslage: nah Schritt für Schritt durch die Tiefe (ohne Mischen, sonst fransen die Kanten aus), fern ein flaches Bild
	vec3 farbe = vec3(0.0);
	float treffer = 0.0;
	if (v_art.y < 0.5 || v_art.y > 1.5) {
		float fern = smoothstep(1.0, 1.8, lod);
		vec4 flach = vec4(0.0);
		if (fern > 0.0) {
			flach = textureLod(auslage, vec3(bild(ro + rd * 0.34), feld), lod);
			flach.a = clamp((flach.a - 0.12) / 0.3, 0.0, 1.0);
		}
		vec4 nah_bild = vec4(0.0);
		if (fern < 1.0) {
			ivec2 groesse = textureSize(auslage, 0).xy;
			float vor = 0.0;
			for (int i = 0; i < 26; i++) {
				float z = 0.01 + (VORN + 0.05) * float(i) / 25.0;
				vec2 t = bild(ro + rd * z);
				if (t.x < 0.0 || t.x > 1.0 || t.y < 0.0 || t.y > 1.0) {
					break;
				}
				float a = texelFetch(auslage, ivec3(ivec2(t * vec2(groesse)), int(feld)), 0).a;
				if (a > 0.2) {
					float d = (a - 0.25) / 0.75 * VORN;
					if (z >= d - 0.004 && z < d + 0.12) {
						nah_bild = vec4(textureLod(auslage, vec3(bild(ro + rd * clamp(d, vor, z)), feld), lod).rgb, 1.0);
						break;
					}
				}
				vor = z;
			}
		}
		vec4 z = mix(vec4(nah_bild.rgb * nah_bild.a, nah_bild.a), vec4(flach.rgb * flach.a, flach.a), fern);
		treffer = z.a;
		farbe = z.rgb;                       // schon mit der Deckung malgenommen
	}
	float wuerfel = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (treffer < 0.99) {
		if (v_art.y < 1.5 && wuerfel < echt && treffer < 0.5) {
			discard;
		}
		// Raum: bis zur Wand laufen, an der Tiefe anhalten
		vec2 seite = (vec2(rd.x > 0.0 ? HALB : -HALB, rd.y > 0.0 ? HOCH : 0.0) - ro.xy) / (abs(rd.xy) + 1e-4) * sign(rd.xy + 1e-6);
		float ende = clamp(min(min(seite.x, seite.y), TIEFE), 0.05, TIEFE);
		float z0 = 0.0;
		float z1 = ende;
		float l1 = min(max(lod - 0.86, 0.0), 3.0);
		for (int i = 1; i <= 16; i++) {
			float t = float(i) / 16.0;
			float z = ende * t * (0.5 + 0.5 * t);
			float d = textureLod(raum, vec3(bild(ro + rd * z), feld), l1).a * TIEFE;
			if (z >= d) {
				z1 = z;
				break;
			}
			z0 = z;
		}
		for (int i = 0; i < 4; i++) {
			float z = (z0 + z1) * 0.5;
			if (z >= textureLod(raum, vec3(bild(ro + rd * z), feld), l1).a * TIEFE) {
				z1 = z;
			} else {
				z0 = z;
			}
		}
		farbe += (1.0 - treffer) * textureLod(raum, vec3(bild(ro + rd * z1), feld), max(lod - 0.86, 0.0)).rgb;
	}
	float an = mix(0.12, 1.0, offen);
	float hell = mix(0.2, 1.25, night) * an;          // am Tag ist es drinnen viel dunkler als draußen, dafür spiegelt die Scheibe sichtbar
	farbe = mix(mix(vec3(dot(farbe, vec3(0.3, 0.55, 0.15))), farbe, 0.72), farbe, night);      // neben dem Tageslicht wirkt Lampenlicht drinnen fahler
	// Glas: Spiegelbild der Straße, leicht wellig, dazu Staub unten und ein paar Wischspuren
	vec3 well = vec3(vnoise(v_ort.xy * 0.9) - 0.5, vnoise(v_ort.zy * 0.8 + 7.0) - 0.5, vnoise(v_ort.xz + v_ort.y) - 0.5) * 0.02;
	vec3 r = reflect(vw, normalize(nw + well + vec3(kaputt.zw, 0.0) * 0.6));
	float f = schlick(0.14, dot(NORMAL, VIEW));
	float staub = 0.05 * vnoise(UV * vec2(3.0, 9.0)) * vnoise(UV * 1.7) + 0.09 * exp(-max(v_ort.y - 0.72, 0.0) * 9.0);
	vec3 spiegel = platz_spiegel(r, v_ort, 0.5);
	vec3 bildlicht = farbe * hell * (1.0 - f) + spiegel * f;
	bildlicht = mix(bildlicht, vec3(0.5, 0.48, 0.44) * dot(probe_horizont, vec3(0.33)), staub * (1.0 - night));
	if (kaputt.x > 0.5) {
		bildlicht = farbe * hell;            // kein Glas mehr
	}
	bildlicht = mix(bildlicht, probe_horizont * 0.75 + 0.1, kaputt.y);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.05;
	SPECULAR = 0.35;
	EMISSION = bildlicht;
}

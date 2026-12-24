// Heile Autoscheiben (Auftrag 67, scripts/car_screen.gd): dunkles Glas wie bisher, dazu Regentropfen, Schmutzschleier und auf der Frontscheibe
// der Bogen, den die Wischer frei halten. Dieselbe Uhr treibt die Wischblätter in `autoplastik.gdshader`.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "tropfen.gdshaderinc"
#include "wischer.gdshaderinc"

instance uniform float schmutz : instance_index(0) = 0.35;

varying vec3 v_teil;
varying flat float v_schmutz;
varying flat float v_an;

void vertex() {
	v_teil = VERTEX;
	v_schmutz = schmutz;
	v_an = wischen;
	if (dot(INSTANCE_CUSTOM.rgb, INSTANCE_CUSTOM.rgb) > 0.0001) {
		float z = hash21(floor(MODEL_MATRIX[3].xz * 4.0));
		v_schmutz = 0.12 + 0.75 * z * z;
		v_an = 0.0;
	}
}

void fragment() {
	vec3 lokal = normalize((inverse(VIEW_MATRIX * MODEL_MATRIX) * vec4(NORMAL, 0.0)).xyz);
	vec3 rel = v_teil - w_mitte;
	bool vorn = dot(lokal, w_n) > 0.85;
	vec2 p = vorn ? vec2(rel.x, dot(rel, w_v)) : (abs(lokal.x) > 0.6 ? v_teil.zy : v_teil.xy);
	float jung = 1.0;
	float frei = 0.0;
	if (vorn && v_an > 0.5) {
		jung = 9.0;
		for (int i = 0; i < 2; i++) {
			vec2 q = p - vec2(w_dreh[i], w_unten);
			float r = length(q);
			float phi = atan(q.y, -q.x);                           // 0 = liegt nach links, wächst nach oben
			if (r > w_lang * 0.17 && r < w_lang * 1.01 && phi > w_ruhe && phi < w_ruhe + w_weit) {
				jung = min(jung, wisch_alter((phi - w_ruhe) / w_weit));
				frei = 1.0;
			}
		}
	}
	// Schmutz liegt überall, wo die Wischer nicht hinkommen
	float film = clamp(v_schmutz - 0.15, 0.0, 1.0) * (0.10 + 0.22 * vnoise(p * 7.0) + 0.12 * vnoise(p * 60.0));
	film *= (1.0 - 0.8 * wetter_nass) * (1.0 - frei * 0.9);
	vec3 n = NORMAL;
	float weiss = 0.0;
	float nah = 1.0 - smoothstep(2.5, 8.0, -VERTEX.z);
	if (wetter_nass > 0.02 && nah > 0.01) {
		float dicht = mix(0.35, 0.95, wetter_regen) * wetter_nass;
		vec3 t = tropfen(p, 0.026, dicht, clamp(jung * 0.9, 0.0, 1.0), wetter_regen * TIME) + tropfen(p + 4.3, 0.012, dicht * 0.8, clamp(jung * 1.4, 0.0, 1.0), 0.0) * 0.8;
		if (frei < 0.5) {
			t += rinnsal(p, 0.06, 0.55 * wetter_regen, TIME);
		}
		vec3 quer = vorn ? vec3(1.0, 0.0, 0.0) : (abs(lokal.x) > 0.6 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
		vec3 hoch = vorn ? w_v : vec3(0.0, 1.0, 0.0);
		n = normalize(n + (VIEW_MATRIX * MODEL_MATRIX * vec4(quer * t.x + hoch * t.y, 0.0)).xyz * 0.38 * nah);
		weiss = t.z * 0.10 * nah;
	}
	// Fern sind Tropfen kleiner als ein Bildpunkt: ein matter Schleier, der gewischte Bogen bleibt klar
	float schleier = wetter_regen * 0.09 * (1.0 - 0.85 * frei) * (1.0 - 0.5 * nah);
	NORMAL = n;
	ALBEDO = mix(w_farbe * COLOR.rgb, vec3(0.30, 0.28, 0.25), film) + vec3(weiss + schleier) * vec3(0.75, 0.82, 0.88);
	METALLIC = 0.2;
	SPECULAR = 0.9 * (1.0 - film);
	ROUGHNESS = clamp(0.06 + film * 0.6 + schleier * 1.2, 0.0, 1.0);
}

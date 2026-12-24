// Regen, Schmutz und Wischer auf einer Autoscheibe (Auftrag 67). Gemeinsam für heile Scheiben (`autoscheibe`) und für solche mit Einschüssen
// oder Leuten dahinter (`autoglas`): Eine Scheibe sieht nass gleich aus, ob beschossen oder nicht.
#include "tropfen.gdshaderinc"
#include "wischer.gdshaderinc"

instance uniform float schmutz : instance_index(0) = 0.35;

// `teil`, `lokal`: Ort und Normale im Raum des Autos, `weit`: Abstand zum Auge. Heraus kommen der Schmutzfilm, das Weiß der Tropfen samt
// Schleier, der Schleier allein und die Neigung der Oberfläche (Raum des Autos).
void nasse_scheibe(vec3 teil, vec3 lokal, float weit, float dreck, float an, float zeit, out float film, out float weiss, out float schleier, out vec3 kipp) {
	vec3 rel = teil - w_mitte;
	bool vorn = dot(lokal, w_n) > 0.85;
	vec2 p = vorn ? vec2(rel.x, dot(rel, w_v)) : (abs(lokal.x) > 0.6 ? teil.zy : teil.xy);
	float jung = 1.0;
	float frei = 0.0;
	if (vorn && an > 0.5) {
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
	film = clamp(dreck - 0.15, 0.0, 1.0) * (0.10 + 0.22 * vnoise(p * 7.0) + 0.12 * vnoise(p * 60.0));
	film *= (1.0 - 0.8 * wetter_nass) * (1.0 - frei * 0.9);
	kipp = vec3(0.0);
	weiss = 0.0;
	float nah = 1.0 - smoothstep(2.5, 8.0, weit);
	if (wetter_nass > 0.02 && nah > 0.01) {
		float dicht = mix(0.35, 0.95, wetter_regen) * wetter_nass;
		vec3 t = tropfen(p, 0.026, dicht, clamp(jung * 0.9, 0.0, 1.0), wetter_regen * zeit) + tropfen(p + 4.3, 0.012, dicht * 0.8, clamp(jung * 1.4, 0.0, 1.0), 0.0) * 0.8;
		if (frei < 0.5) {
			t += rinnsal(p, 0.06, 0.55 * wetter_regen, zeit);
		}
		vec3 quer = vorn ? vec3(1.0, 0.0, 0.0) : (abs(lokal.x) > 0.6 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
		vec3 hoch = vorn ? w_v : vec3(0.0, 1.0, 0.0);
		kipp = (quer * t.x + hoch * t.y) * 0.38 * nah;
		weiss = t.z * 0.10 * nah;
	}
	// Fern sind Tropfen kleiner als ein Bildpunkt: ein matter Schleier, der gewischte Bogen bleibt klar
	schleier = wetter_regen * 0.09 * (1.0 - 0.85 * frei) * (1.0 - 0.5 * nah);
	weiss += schleier;
}

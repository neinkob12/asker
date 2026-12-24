// Alte Ladenfronten ausblenden, solange am Vorzeige-Platz die neuen stehen (Auftrag 68, scripts/platz/strasse.gd). Eine Karte sagt, welche
// Fronten an einer Stelle stehen, die Tafel deren Lage; Tische, Schirme, Rollgitter und lose Ware bleiben.
uniform sampler2D platz_karte : filter_nearest, repeat_disable;         // R, G, B = Nummer der Front + 1
uniform vec3 platz_karte_ort = vec3(0.0, 0.0, 1.0);                       // Ecke x, z und Kantenlänge
uniform float platz_neu = 0.0;                                            // 1 = die neuen Fronten stehen
uniform vec4 platz_front[128];                                            // x, z, Gier, halbe Breite; negative Breite = Ecke
uniform float platz_weit[128];                                            // so weit reicht die Markise
instance uniform float platz_zelle = 0.0;                                 // 1 = Netz einer ganzen Zelle (nur dort liegen alte Fronten)

bool platz_weg(vec3 w) {
	if (platz_neu < 0.5 || platz_zelle < 0.5) {
		return false;
	}
	vec2 uv = (w.xz - platz_karte_ort.xy) / platz_karte_ort.z;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return false;
	}
	vec3 k = textureLod(platz_karte, uv, 0.0).rgb * 255.0;
	for (int i = 0; i < 3; i++) {
		int nr = int(k[i] + 0.5) - 1;
		if (nr < 0) {
			return false;
		}
		vec4 f = platz_front[nr];
		vec2 d = w.xz - f.xy;
		float c = cos(f.z);
		float s = sin(f.z);
		vec2 q = vec2(d.x * c - d.y * s, d.x * s + d.y * c);
		float breit = abs(f.w) + 0.08 + ((f.w < 0.0 && w.y > 2.0 && q.y > 0.2) ? 1.65 : 0.0);
		// Die Markise endet unter 2,32 m bei 1,6 m, die Sonnenschirme davor fangen erst darüber an
		if (abs(q.x) < breit && q.y > -0.1 && (q.y < 0.75 || (w.y > 2.02 && q.y < (w.y < 2.32 ? 1.68 : platz_weit[nr])))) {
			return true;
		}
	}
	return false;
}

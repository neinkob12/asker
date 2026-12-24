// Materialkarten in 2K mit Höhe für Straße und Häuser am Vorzeige-Platz (Auftrag 68, docs/platz/strasse.md).
// Felder in derselben Reihenfolge wie LAYERS in tools/platz/build_materialien.py. Braucht `material.gdshaderinc` davor.
global uniform sampler2DArray platz_mat_farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;      // RGB Faktor um MAT_MEAN, A Höhe
global uniform sampler2DArray platz_mat_flaeche : filter_linear_mipmap_anisotropic, repeat_enable;                  // RG Normale, B Rauheit, A Verdeckung

const float P_MAUER = 0.0;
const float P_ASPHALT = 1.0;
const float P_ASPHALT_RISS = 2.0;
const float P_PFLASTER = 3.0;
const float P_PLATTEN = 4.0;
const float P_KLINKER = 5.0;
const float P_PUTZ = 6.0;
const float P_GRANIT = 7.0;

// rgb Faktor der Farbe, a Höhe. Ableitungen von außen: Nach dem Verschieben (Tiefe) wären die eigenen falsch.
vec4 platz_farbe(vec2 uv, float feld, vec2 dx, vec2 dy) {
	vec4 c = textureGrad(platz_mat_farbe, vec3(uv, feld), dx, dy);
	c.rgb /= MAT_MEAN;
	return dot(c, c) < 100.0 ? c : vec4(1.0, 1.0, 1.0, 0.5);
}

// xy Neigung, z Rauheit, w Verdeckung
vec4 platz_flaeche(vec2 uv, float feld, vec2 dx, vec2 dy) {
	vec4 s = textureGrad(platz_mat_flaeche, vec3(uv, feld), dx, dy);
	return dot(s, s) < 5.0 ? vec4(s.rg * 2.0 - 1.0, s.b, s.a) : vec4(0.0, 0.0, 0.9, 1.0);
}

// Echte Tiefe: verschiebt `uv` so, dass Fugen und Risse unter die Oberfläche sinken. `blick` = Blickrichtung zur Fläche hin in den Achsen
// von uv (xy) und nach innen (z > 0), `tief` = Tiefe in Einheiten von uv. Wenige Schritte, dann Gerade durch die letzten zwei.
vec2 platz_tiefe(vec2 uv, float feld, vec3 blick, float tief, int schritte, vec2 dx, vec2 dy) {
	vec2 weg = blick.xy / max(blick.z, 0.18) * tief;
	float n = float(schritte);
	float vor = 0.0;
	float h_vor = 0.0;
	for (int i = 1; i <= schritte; i++) {
		float t = float(i) / n;
		float h = 1.0 - textureGrad(platz_mat_farbe, vec3(uv + weg * t, feld), dx, dy).a;
		if (h <= t) {
			float a = h_vor - vor;
			float b = t - h;
			return uv + weg * mix(vor, t, clamp(a / max(a + b, 1e-4), 0.0, 1.0));
		}
		vor = t;
		h_vor = h;
	}
	return uv + weg;
}

// Alles in den Läden (Auftrag 64, docs/laeden-innen.md): gemeinsamer Teil von shop_model.gdshader (fest) und shop_model_glas.gdshader.
// Ecke: COLOR = Farbe (sRGB) und Leuchten (Alpha, 1 = 4), UV = Lage im Feld, UV2.y = 1 an freien Kanten,
// UV2.x = Feld + 64 Metall + 128 Farbe vom Platzieren + 256 * Abnutzung (0 bis 3) + 1024 * Fett (0 bis 3) + Rauheit * 0,98 (tools/shopkit.py).
// Ein MultiMesh gibt die Farbe je Stück in INSTANCE_CUSTOM mit (Alpha > 0,5 = gesetzt).

const int OBERFLAECHEN = 16;               // so viele Felder sind Oberflächen (Faktor um MITTEL), danach kommen die Bilder der Quelle
const float MITTEL = 0.5;

uniform sampler2D spuren_bild : filter_linear_mipmap_anisotropic, repeat_enable;       // R Kratzer, G Finger und Ringe, B Flecken; 1 m
instance uniform float umgebung : hint_range(0.0, 1.0) = 1.0;                          // wie hell das gedachte Spiegelbild ist (Wohnung: Licht aus = dunkel)
instance uniform float spuren : hint_range(0.0, 1.0) = 0.5;                            // wie abgenutzt der Laden ist

vec3 aus_srgb(vec3 c) {
	c = clamp(c, 0.0, 1.0);                 // schmale Dreiecke rechnen über den Rand hinaus: pow(negativ) wäre NaN und leuchtet weiß
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

// Spuren liegen im Raum, nicht am Modell: Zwei gleiche Stühle sind verschieden zerkratzt.
vec3 spuren_an(vec3 ort, vec3 n, float weite) {
	vec3 a = abs(n);
	vec2 p = a.y > a.x && a.y > a.z ? ort.xz : (a.x > a.z ? ort.zy : ort.xy);
	return texture(spuren_bild, p / weite).rgb;
}

// Gedachte Umgebung des Raums für blanke Dinge: heller Streifen oben (Lampen), dunkler Boden, Schaufenster zur Seite.
vec3 raum_spiegel(vec3 r) {
	float up = smoothstep(-0.35, 0.95, r.y);
	vec3 c = mix(vec3(0.10, 0.085, 0.075), vec3(0.62, 0.60, 0.56), up);
	c += vec3(1.0, 0.95, 0.86) * smoothstep(0.90, 0.98, r.y + 0.12 * sin(r.x * 7.0)) * 0.9;
	c += vec3(0.55, 0.6, 0.68) * smoothstep(0.55, 0.9, abs(r.z)) * smoothstep(0.35, 0.0, abs(r.y - 0.08)) * 0.45;
	return c;
}

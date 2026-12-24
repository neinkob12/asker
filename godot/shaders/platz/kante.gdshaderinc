// Weiche Kanten am Vorzeige-Platz (Auftrag 68, tools/platz/build_kanten.py): Auf den letzten Zentimetern vor einer scharfen Kante dreht sich
// die Normale nach außen, wie an einer Fase, und die Farbe ist dort abgerieben.

// Runde Kante: d = Abstand (m), r = Breite der Rundung, px = Meter je Bildpunkt. 1 = genau auf der Kante
float kante_rund(float d, float r, float px) {
	float b = max(r, px * 1.2);
	return (1.0 - smoothstep(0.0, b, d)) * (1.0 - smoothstep(r * 1.5, r * 5.0, px));
}

// Abrieb: heller, nackter Putz oder Stein, unregelmäßig breit, dazu ein schmutziger Saum. `hoch` 0 oben .. 1 am Boden: unten stoßen Räder,
// Tonnen und Schuhe an
void kante_abrieb(vec3 ort, float d, float r, float hoch, float px, inout vec3 c, inout float rough) {
	float lang = vnoise(vec2(ort.x + ort.z, ort.y) * 5.0) * 0.6 + vnoise(vec2(ort.x - ort.z, ort.y) * 23.0) * 0.4;
	float breit = r * mix(0.35, 2.6, smoothstep(0.35, 0.8, lang)) * mix(0.8, 1.9, hoch);
	float ab = (1.0 - smoothstep(breit * 0.7, breit + px, d)) * smoothstep(0.34 - 0.2 * hoch, 0.6 - 0.2 * hoch, lang) * (1.0 - smoothstep(r, r * 5.0, px));
	float grau = dot(c, vec3(0.3, 0.5, 0.2));
	c = mix(c, mix(vec3(grau), c, 0.45) * 1.25 + vec3(0.045, 0.04, 0.032), ab * 0.75);
	c *= 1.0 - 0.22 * smoothstep(breit * 0.8, breit * 1.6 + px, d) * (1.0 - smoothstep(breit * 1.8, breit * 5.0 + px, d)) * (1.0 - smoothstep(r, r * 6.0, px));
	rough = mix(rough, 0.95, ab);
}

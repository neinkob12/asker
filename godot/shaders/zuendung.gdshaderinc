// Laternen zünden nacheinander (Auftrag 69, docs/betrieb.md). Dieselbe Rechnung steht in scripts/betrieb/lamps.gd, beide zusammen ändern.
uniform float defekt = 1.0;          // Helligkeit der kaputten Laternen gerade eben

float zuendung(vec2 p, float level) {
	float ph = 0.5 + 0.34 * sin(p.x * 0.023 + p.y * 0.017) + 0.16 * sin(p.x * 1.31 + p.y * 2.17);
	float t = (level - ph * 0.45) / 0.05;
	float an = t <= 0.0 ? 0.0 : (t >= 1.0 ? 1.0 : (fract(t * 3.0) > 0.45 ? 0.3 + 0.6 * t : 0.05));
	return an * (sin(p.x * 3.7 + p.y * 5.3) > 0.9985 ? defekt : 1.0);
}

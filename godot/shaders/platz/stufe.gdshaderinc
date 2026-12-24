// Überblenden zwischen den Stufen der neuen Bäume (Auftrag 68): Auf 5 m löst sich die eine Stufe in einem Punktmuster auf, das die andere füllt.
instance uniform vec2 stufe = vec2(0.0, 100000.0);          // gilt von … bis (m Abstand zum Fuß des Baums)
const float STUFE_BAND = 5.0;

bool stufe_weg(vec2 punkt, vec3 fuss, vec3 kamera) {
	float d = distance(fuss, kamera);
	float z = fract(52.9829189 * fract(dot(floor(punkt), vec2(0.06711056, 0.00583715))));
	return z > clamp((stufe.y + STUFE_BAND * 0.5 - d) / STUFE_BAND, 0.0, 1.0) || z < clamp((stufe.x + STUFE_BAND * 0.5 - d) / STUFE_BAND, 0.0, 1.0);
}

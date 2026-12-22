// Ladenfronten und Feinheiten an den Erdgeschossen: flächig geschattet, Farbe je Ecke (rgb). Die Alpha-Farbe der Ecken ist der
// Anteil des Lichtscheins vom Schaufenster: Abends (night) leuchten die Dinge davor warm an, als fiele das Licht aus dem Laden darauf.
shader_type spatial;
render_mode cull_back;

uniform float night = 0.0;
uniform vec3 spill_color : source_color = vec3(1.0, 0.72, 0.42);
uniform float spill_strength = 0.9;
uniform float roughness = 0.85;

void fragment() {
	// Normale zur Kamera ausrichten (Begründung in flat.gdshader)
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
	NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = roughness;
	SPECULAR = 0.2;
	EMISSION = COLOR.rgb * spill_color * COLOR.a * night * spill_strength;
}

// Dach: Ziegel/Schiefer in Reihen auf der Schräge, Kies auf Flachdächern.
// COLOR.rgb = Farbe, COLOR.a = 1 für Schrägdach, 0 für Flachdach; UV = Meter (entlang First, an der Schräge).
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"

void fragment() {
	vec3 base = COLOR.rgb;
	vec3 albedo;
	float rough = 0.85;
	if (COLOR.a > 0.5) {
		float row = UV.y / 0.34;
		float r = floor(row);
		float fr = fract(row);
		float col = UV.x / 0.24 + mod(r, 2.0) * 0.5;
		float c = floor(col);
		float tone = hash21(vec2(c, r));
		albedo = base * (0.8 + 0.4 * tone);
		albedo *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.18, fr));
		albedo *= 1.0 - 0.25 * (1.0 - smoothstep(0.0, 0.06, fract(col)));
		albedo *= 0.9 + 0.2 * vnoise(vec2(UV.x, UV.y) * 1.5);
		rough = 0.75;
	} else {
		float n = vnoise(UV * 6.0) * 0.5 + vnoise(UV * 27.0) * 0.5;
		albedo = base * (0.7 + 0.5 * n);
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
}

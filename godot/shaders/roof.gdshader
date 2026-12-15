// Dach: Ziegel/Schiefer in Reihen auf der Schräge, Kies auf Flachdächern.
// COLOR.rgb = Farbe, COLOR.a = 1 für Schrägdach, 0 für Flachdach; UV = Meter (entlang First, an der Schräge).
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"

void fragment() {
	vec3 base = COLOR.rgb;
	vec3 albedo;
	float rough = 0.88;
	if (COLOR.a > 0.5) {
		float row = UV.y / 0.34;
		float r = floor(row);
		float fr = fract(row);
		float col = UV.x / 0.24 + mod(r, 2.0) * 0.5;
		float c = floor(col);
		float tone = hash21(vec2(c, r));
		// Muster kleiner als ein Pixel wird zum Mittelwert ausgeblendet (sonst Moiré auf entfernten Dächern)
		float aa = max(max(fwidth(row), fwidth(UV.x / 0.24)), 0.0001);
		float keep = 1.0 - smoothstep(0.25, 0.7, aa);
		float shade = (0.8 + 0.4 * tone);
		shade *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.18, fr));
		shade *= 1.0 - 0.25 * (1.0 - smoothstep(0.0, 0.06, fract(col)));
		shade *= 0.9 + 0.2 * vnoise(vec2(UV.x, UV.y) * 1.5);
		// je Dach ein anderer Ton (die Dächer einer Straße sind nie gleich gealtert)
		float macro = 0.88 + 0.24 * vnoise(vec2(UV.x * 0.07, UV.y * 0.11) + base.r * 40.0);
		albedo = base * mix(0.74 * macro, shade * macro, keep);
		rough = 0.78;
	} else {
		float n = vnoise(UV * 6.0) * 0.5 + mix(0.5, vnoise(UV * 27.0), 1.0 - smoothstep(0.03, 0.12, max(fwidth(UV.x), fwidth(UV.y)))) * 0.5;
		albedo = base * (0.7 + 0.5 * n);
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = 0.12;
}

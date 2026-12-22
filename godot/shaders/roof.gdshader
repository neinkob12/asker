// Dach: Ziegel/Schiefer in Reihen auf der Schräge, Kies auf Flachdächern.
// COLOR.rgb = Farbe, COLOR.a = 1 für Schrägdach, 0 für Flachdach; UV = Meter (entlang First, an der Schräge).
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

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
	float probe = probe_maske(v_world.xz);
	if (probe > 0.002) {
		bool schraeg = COLOR.a > 0.5;
		float layer = schraeg ? (base.r > base.b * 1.35 ? M_ZIEGEL : M_SCHIEFER) : M_ASPHALT;
		vec2 uv = vec2(UV.x, -UV.y) / (layer == M_ZIEGEL ? 2.5 : (schraeg ? 1.7 : 3.1));
		vec3 c = mat_farbe(uv, layer);
		vec3 s = mat_flaeche(uv, layer);
		float alt = vnoise(UV * 0.35 + base.r * 40.0) * 0.6 + vnoise(UV * 1.3) * 0.4;
		vec3 a2 = base * c * (0.62 + 0.5 * alt);
		albedo = mix(albedo, a2, probe);
		rough = mix(rough, clamp(s.z, 0.45, 1.0), probe);
		if (probe_guete > 0) {
			NORMAL = mat_kippen(NORMAL, VERTEX, UV, s.xy * probe);
		}
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = mix(0.12, 0.3, probe);
}

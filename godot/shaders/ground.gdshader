// Boden aus Weltkoordinaten: Asphalt, Pflaster, Bordstein, Wiese, Kopfsteinpflaster am Gleis, Schienen, Markierungen.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"

// 0 Asphalt, 1 Gehweg, 2 Bordstein, 3 Wiese, 4 Gleiskörper, 5 Schiene, 6 Markierung, 7 Platz
uniform int kind = 0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	vec3 albedo = vec3(0.1);
	float rough = 0.9;
	float metal = 0.0;
	float alpha = 1.0;
	float n1 = vnoise(p * 1.3);
	float n2 = vnoise(p * 6.0);
	float n3 = vnoise(p * 27.0);

	if (kind == 0) {
		float g = 0.055 + 0.03 * n1 + 0.02 * n2 + 0.018 * n3;
		// ausgebesserte Flecken
		float patch_n = smoothstep(0.62, 0.64, vnoise(p * 0.11 + 7.0));
		g = mix(g, g * 0.7, patch_n);
		albedo = vec3(g, g * 0.99, g * 0.97);
		rough = mix(0.88, 0.22, wetness * (0.55 + 0.45 * n1));
	} else if (kind == 1) {
		// Gehweg: Platten in Reihen, jede Reihe versetzt und leicht verdreht, Töne je Platte, weiche Fugen.
		float row = floor(p.y / 0.4);
		vec2 q = vec2(p.x / 0.4 + mod(row, 2.0) * 0.5 + (hash11(row) - 0.5) * 0.4, p.y / 0.4);
		vec2 cell = floor(q);
		vec2 f = fract(q);
		float d = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float tone = hash21(cell);
		vec3 stone = vec3(0.25, 0.235, 0.22) * (0.8 + 0.3 * tone) * (0.94 + 0.12 * n2);
		vec3 seam = vec3(0.16, 0.15, 0.14);
		albedo = mix(seam, stone, smoothstep(0.03, 0.06 + fwidth(d) * 2.0, d));
		rough = mix(0.88, 0.4, wetness * 0.7);
	} else if (kind == 2) {
		float g = 0.32 + 0.08 * n2 + 0.05 * n3;
		albedo = vec3(g, g * 0.98, g * 0.95);
		rough = 0.85;
	} else if (kind == 3) {
		float blade = vnoise(p * 38.0);
		albedo = mix(vec3(0.035, 0.09, 0.022), vec3(0.09, 0.17, 0.04), n1 * 0.6 + blade * 0.4);
		albedo *= 0.8 + 0.4 * n2;
		rough = 1.0;
	} else if (kind == 4) {
		float row = floor(p.y / 0.13);
		vec2 q = vec2(p.x / 0.13 + mod(row, 2.0) * 0.5, p.y / 0.13);
		vec2 f = fract(q);
		float d = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float tone = hash21(floor(q));
		vec3 base = mix(vec3(0.08, 0.075, 0.07), vec3(0.2, 0.185, 0.17), tone);
		albedo = mix(vec3(0.025), base, smoothstep(0.04, 0.2 + fwidth(d) * 1.6, d));
		rough = mix(0.8, 0.4, wetness * 0.8);
	} else if (kind == 5) {
		// Schiene: Stahl, im Abendlicht heller als der Asphalt
		albedo = vec3(0.42, 0.41, 0.39);
		metal = 0.85;
		rough = 0.35;
	} else if (kind == 6) {
		albedo = vec3(0.65);
		rough = 0.6;
		alpha = step(0.3, n2 + 0.35 * n3);
	} else {
		float row = floor(p.y / 0.45);
		vec2 q = vec2(p.x / 0.9 + mod(row, 2.0) * 0.5, p.y / 0.45);
		vec2 f = fract(q);
		vec2 dd = vec2(min(f.x, 1.0 - f.x) * 0.9, min(f.y, 1.0 - f.y) * 0.45);
		float d = min(dd.x, dd.y);
		float tone = hash21(floor(q));
		vec3 base = mix(vec3(0.3, 0.27, 0.24), vec3(0.4, 0.37, 0.33), tone) * (0.9 + 0.2 * n2);
		albedo = mix(vec3(0.07), base, smoothstep(0.006, 0.018 + fwidth(d) * 1.6, d));
		rough = mix(0.8, 0.4, wetness * 0.8);
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}

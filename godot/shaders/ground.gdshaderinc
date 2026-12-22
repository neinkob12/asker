// Rechnung des Bodens (Auftrag 56, `tempo`): gemeinsam für `ground.gdshader` (alles Undurchsichtige) und `ground_marking.gdshader`
// (Farbstriche mit abgeriebenen Stellen, `GROUND_CUTOUT`). Getrennt, weil ein Shader, der ALPHA setzt, schon beim Vorzeichnen der Tiefe
// (und im Schatten) die ganze Rechnung macht: Der Boden füllt das halbe Bild und wurde so doppelt gerechnet.
#include "common.gdshaderinc"

// 0 Asphalt, 1 Gehweg, 2 Bordstein, 3 Wiese, 4 Gleiskörper, 5 Schiene, 6 Markierung, 7 Platz, 8 Rinne, 9 Schienenrille,
// 10 Großpflaster, 11 Schotter, 12 Kleinpflaster in Bögen, 13 dunkle Betonplatten (Auftrag 56)
uniform int kind = 0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
// Auftrag 55 (Strang life): Pfützen und Regenringe, nur bei Regenwetter (nicht bei nassem Boden von der Nacht allein)
uniform float puddle : hint_range(0.0, 1.0) = 0.0;
uniform float ripples : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	// Pixelgröße auf dem Boden in Metern: Muster, die kleiner sind als ein Pixel, werden zum Mittelwert ausgeblendet
	// (sonst flimmert und rauscht der Boden in der Ferne, vor allem bei Bewegung).
	float px = max(length(dFdx(p)), length(dFdy(p)));
	float f_fine = 1.0 - smoothstep(0.004, 0.014, px);      // Körnung, Steinchen, Halme (1 bis 4 cm)
	float f_mid = 1.0 - smoothstep(0.02, 0.07, px);          // Kopfsteine (12 cm), Rauschen 4 cm
	float f_big = 1.0 - smoothstep(0.08, 0.25, px);          // Platten (40 cm), Fugen
	vec3 albedo = vec3(0.1);
	float rough = 0.9;
	float metal = 0.0;
	float alpha = 1.0;
	float n1 = vnoise(p * 1.3);
	float n2 = mix(0.5, vnoise(p * 6.0), 1.0 - smoothstep(0.05, 0.16, px));
	float n3 = mix(0.5, vnoise(p * 27.0), f_mid);

	if (kind == 0) {
		// Asphalt: mittleres Grau mit Körnung, Flicken und Spurrillen-Tönung (heller als vorher, damit er sich vom Gleiskörper abhebt)
		float grain = mix(0.5, vnoise(p * 70.0), f_fine) * 0.5 + mix(0.5, vnoise(p * 23.0), f_mid) * 0.5;
		float g = 0.082 + 0.03 * n1 + 0.018 * n2 + 0.03 * (grain - 0.5);
		float patch_n = smoothstep(0.62, 0.64, vnoise(p * 0.11 + 7.0));
		g = mix(g, g * 0.72, patch_n);
		// helle Steinchen
		g += 0.045 * mix(0.07, step(0.93, hash21(floor(p * 55.0))), f_fine);
		albedo = vec3(g * 1.02, g * 1.0, g * 0.97);
		rough = mix(0.9, 0.22, wetness * (0.55 + 0.45 * n1));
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
		albedo = mix(mix(seam, stone, 0.85), mix(seam, stone, smoothstep(0.03, 0.06 + fwidth(d) * 2.0, d)), f_big);
		rough = mix(0.88, 0.4, wetness * 0.7);
	} else if (kind == 2) {
		float g = 0.32 + 0.08 * n2 + 0.05 * n3;
		albedo = vec3(g, g * 0.98, g * 0.95);
		rough = 0.85;
	} else if (kind == 3) {
		float blade = mix(0.5, vnoise(p * 38.0), f_fine);
		albedo = mix(vec3(0.035, 0.09, 0.022), vec3(0.09, 0.17, 0.04), n1 * 0.6 + blade * 0.4);
		albedo *= 0.8 + 0.4 * n2;
		rough = 1.0;
	} else if (kind == 4) {
		// Gleiskörper: Kleinpflaster (Granit, gelblich-grau), deutlich heller als der Asphalt, dunkle Fugen
		float row = floor(p.y / 0.12);
		vec2 q = vec2(p.x / 0.12 + mod(row, 2.0) * 0.5 + hash11(row) * 4.0, p.y / 0.12);
		vec2 f = fract(q);
		float d = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float tone = hash21(floor(q));
		vec3 base = mix(vec3(0.17, 0.155, 0.14), vec3(0.34, 0.31, 0.27), tone) * (0.9 + 0.2 * n2);
		albedo = mix(mix(vec3(0.035), base, 0.82), mix(vec3(0.035), base, smoothstep(0.05, 0.22 + fwidth(d) * 1.8, d)), f_mid);
		rough = mix(0.8, 0.4, wetness * 0.8);
	} else if (kind == 5) {
		// Schiene: Stahl, im Abendlicht heller als der Asphalt
		albedo = vec3(0.6, 0.58, 0.55);
		metal = 0.8;
		rough = 0.3;
	} else if (kind == 6) {
		albedo = vec3(0.65);
		rough = 0.6;
		alpha = mix(0.9, step(0.3, n2 + 0.35 * n3), f_fine);
	} else if (kind == 8) {
		// Rinne am Bordstein: dunkler, mit Schmutz und Laub-Resten
		float g = 0.05 + 0.025 * n2 + 0.02 * n3;
		g *= 0.8 + 0.4 * mix(0.2, step(0.8, vnoise(p * 4.0)), 1.0 - smoothstep(0.05, 0.16, px));
		albedo = vec3(g * 1.05, g, g * 0.92);
		rough = 0.95;
	} else if (kind == 9) {
		albedo = vec3(0.012);
		rough = 0.9;
	} else if (kind == 10 || kind == 12) {
		// Granitpflaster: große Steine in Reihen (10) oder kleine in Bögen (12), je Stein ein Ton, dunkle Fugen
		vec2 q;
		if (kind == 10) {
			float row10 = floor(p.y / 0.2);
			q = vec2(p.x / 0.24 + mod(row10, 2.0) * 0.5 + hash11(row10) * 0.3, p.y / 0.2);
		} else {
			float fan = fract(p.x / 1.4) - 0.5;
			q = vec2(p.x / 0.11, p.y / 0.11 + fan * fan * 9.0);
			q.x += mod(floor(q.y), 2.0) * 0.5;
		}
		vec2 f = fract(q);
		float d = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float tone = hash21(floor(q));
		vec3 base = mix(vec3(0.17, 0.165, 0.155), vec3(0.33, 0.31, 0.28), tone) * (0.88 + 0.24 * n2);
		float vis = kind == 10 ? f_big : f_mid;
		albedo = mix(base * 0.8, mix(vec3(0.05, 0.047, 0.042), base, smoothstep(0.03, 0.16 + fwidth(d) * 1.8, d)), vis);
		rough = mix(0.82, 0.4, wetness * 0.8);
	} else if (kind == 11) {
		// Schotter: grobe graubraune Steine, dazwischen Schwellen als dunkle Bänder nur in der Nähe
		float s1 = mix(0.5, hash21(floor(p * 14.0 + vnoise(p * 9.0) * 2.0)), f_mid);
		albedo = mix(vec3(0.12, 0.105, 0.09), vec3(0.3, 0.27, 0.235), s1) * (0.85 + 0.3 * n1);
		rough = 0.98;
	} else if (kind == 13) {
		float row13 = floor(p.y / 0.4);
		vec2 q = vec2(p.x / 0.6 + mod(row13, 2.0) * 0.5, p.y / 0.4);
		vec2 f = fract(q);
		vec2 dd = vec2(min(f.x, 1.0 - f.x) * 0.6, min(f.y, 1.0 - f.y) * 0.4);
		float d = min(dd.x, dd.y);
		vec3 base = vec3(0.165, 0.165, 0.168) * (0.84 + 0.3 * hash21(floor(q))) * (0.9 + 0.2 * n2);
		albedo = mix(base * 0.95, mix(vec3(0.07), base, smoothstep(0.004, 0.014 + fwidth(d) * 1.6, d)), f_big);
		rough = mix(0.86, 0.36, wetness * 0.8);
	} else {
		float row = floor(p.y / 0.45);
		vec2 q = vec2(p.x / 0.9 + mod(row, 2.0) * 0.5, p.y / 0.45);
		vec2 f = fract(q);
		vec2 dd = vec2(min(f.x, 1.0 - f.x) * 0.9, min(f.y, 1.0 - f.y) * 0.45);
		float d = min(dd.x, dd.y);
		float tone = hash21(floor(q));
		vec3 base = mix(vec3(0.3, 0.27, 0.24), vec3(0.4, 0.37, 0.33), tone) * (0.9 + 0.2 * n2);
		albedo = mix(mix(vec3(0.07), base, 0.88), mix(vec3(0.07), base, smoothstep(0.006, 0.018 + fwidth(d) * 1.6, d)), f_mid);
		rough = mix(0.8, 0.4, wetness * 0.8);
	}
	// Pfützen: Rauschen über dem Boden, wo es über der Schwelle liegt, glatt und dunkel (spiegelt den Himmel); Regenringe darin
	if (puddle > 0.001 && (kind == 0 || kind == 1 || kind == 4 || kind == 7 || kind >= 12)) {
		float pn = vnoise(p * 0.42 + 3.0) * 0.62 + vnoise(p * 1.7 + 9.0) * 0.38;
		float edge = 1.0 - puddle * 0.44;
		float pm = smoothstep(edge, edge + 0.07, pn);
		albedo *= mix(1.0, 0.5, pm);
		rough = mix(rough, 0.035, pm);
		if (ripples > 0.001 && pm > 0.2) {
			vec2 q2 = p * 3.0;
			vec2 cell = floor(q2);
			float h = hash21(cell);
			vec2 c = cell + vec2(hash21(cell + 1.7), hash21(cell + 4.2));
			float tt = fract(TIME * (0.7 + 0.5 * h) + h * 7.0);
			float d = length(q2 - c);
			float ring = (1.0 - smoothstep(0.0, 0.07, abs(d - tt * 0.9))) * (1.0 - tt) * step(h, 0.35 + 0.6 * ripples);
			albedo += vec3(0.16) * ring * pm * ripples;
		}
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
#ifdef GROUND_CUTOUT
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
}

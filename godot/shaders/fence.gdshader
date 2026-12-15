// Bauzaun am Rand der Welt: Gitterfelder zwischen Pfosten, unten ein Betonfuß, oben ein rot-weißer Balken.
// Alles wird aus der Weltlage gerechnet (keine Textur): Die Fläche muss nur senkrecht und achsenparallel stehen.
shader_type spatial;
render_mode cull_disabled;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float u = wp.x + wp.z;
	float v = wp.y;
	vec3 col = vec3(0.45, 0.47, 0.5);
	float a = 1.0;
	float panel = fract(u / 3.5);
	bool post = panel < 0.03 || panel > 0.97;
	bool foot = v < 0.35;
	bool top = v > 2.15 && v < 2.45;
	if (top) {
		float s = step(0.5, fract((u + v) * 1.6));
		col = mix(vec3(0.86, 0.86, 0.82), vec3(0.8, 0.16, 0.1), s);
	} else if (foot) {
		col = vec3(0.5, 0.5, 0.48);
	} else if (post) {
		col = vec3(0.3, 0.32, 0.35);
	} else {
		float gx = step(0.9, fract(u * 6.0));
		float gy = step(0.9, fract(v * 6.0));
		a = max(gx, gy);
		col = vec3(0.55, 0.57, 0.6);
	}
	if (v > 2.45) {
		a = 0.0;
	}
	ALBEDO = col;
	ROUGHNESS = 0.7;
	METALLIC = 0.4;
	EMISSION = col * 0.06;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}

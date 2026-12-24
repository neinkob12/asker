// Nasser Film auf einer Scheibe, die gerade gewischt wird (Auftrag 69): Schlieren in Wischbahnen, trocknet vom Rand her.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;

instance uniform float nass = 0.0;

float h(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

float rausch(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float bahn = UV.y + 0.05 * sin(UV.x * 5.0);
	float streif = rausch(vec2(UV.x * 5.0, bahn * 60.0)) * 0.6 + rausch(vec2(UV.x * 40.0, bahn * 14.0)) * 0.4;
	float rand = 1.0 - smoothstep(0.55, 1.0, max(abs(q.x), abs(q.y)) + 0.25 * rausch(UV * 7.0));
	float da = smoothstep(1.0 - nass, 1.25 - nass, streif * 0.6 + rand * 0.4);
	ALBEDO = vec3(0.86, 0.90, 0.94);
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	ALPHA = da * rand * (0.10 + 0.22 * streif) * step(0.001, nass);
}

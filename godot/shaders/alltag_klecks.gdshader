shader_type spatial;
// Klecks am Boden (Auftrag 69 H): unregelmäßiger Rand mit Spritzern, in der Mitte dicker und glänzender, trocknet mit `alter` (0 bis 1).
render_mode depth_draw_never, cull_back, shadows_disabled;

instance uniform vec4 farbe : source_color = vec4(0.25, 0.14, 0.07, 1.0);
instance uniform float samen = 0.0;
instance uniform float alter = 0.0;

float zufall(vec2 p) {
	return fract(sin(dot(p, vec2(41.7, 289.3))) * 43758.5);
}

float rauschen(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(zufall(i), zufall(i + vec2(1.0, 0.0)), f.x), mix(zufall(i + vec2(0.0, 1.0)), zufall(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float w = atan(p.y, p.x);
	float r = length(p);
	float rand = 0.52 + 0.22 * rauschen(vec2(cos(w), sin(w)) * 1.9 + samen) + 0.10 * rauschen(vec2(cos(w), sin(w)) * 6.0 + samen * 3.1);
	float d = rand - r;
	vec2 zelle = floor((p + samen) * 7.0);
	vec2 mitte = (zelle + 0.5 + 0.5 * (vec2(zufall(zelle), zufall(zelle + 9.1)) - 0.5)) / 7.0 - samen;
	float tropfen = (0.012 + 0.035 * zufall(zelle + 3.7)) * step(0.72, zufall(zelle + 5.3)) - length(p - mitte);
	float maske = max(smoothstep(0.0, 0.03, d), smoothstep(0.0, 0.012, tropfen) * step(r, 0.95));
	float dick = smoothstep(0.0, 0.25, d);
	ALBEDO = farbe.rgb * mix(1.0, 0.75, dick);
	ALPHA = maske * mix(0.55, 0.92, dick) * farbe.a * (1.0 - smoothstep(0.85, 1.0, alter));
	ROUGHNESS = mix(0.12, 0.75, smoothstep(0.05, 0.6, alter));
	SPECULAR = 0.5;
}

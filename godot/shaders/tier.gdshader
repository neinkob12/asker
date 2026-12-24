// Tiere (Auftrag 69 H, docs/alltag.md): Fell ohne Bild. Eckenfarbe r hell, g dunkel, b Sorte (0 Fell, 0.33 Nase, 0.66 Haut, 1 Auge), a Felllänge;
// UV und UV2.x tragen die Lage am ruhenden Tier (der Strich wandert also nicht, wenn es läuft).
shader_type spatial;
render_mode cull_back;

instance uniform vec4 fell_a : source_color = vec4(0.45, 0.30, 0.16, 1.0);     // Grundfarbe, a = Streifen (0 keine)
instance uniform vec4 fell_b : source_color = vec4(0.75, 0.62, 0.45, 1.0);     // hell
instance uniform vec4 fell_c : source_color = vec4(0.10, 0.07, 0.05, 1.0);     // dunkel; a = Flecken
instance uniform float nass = 0.0;
uniform float hoehe = 0.5;

varying vec3 v_ruhe;
varying vec4 v_zone;

float h13(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float rausch(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h13(i), h13(i + vec3(1, 0, 0)), f.x), mix(h13(i + vec3(0, 1, 0)), h13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h13(i + vec3(0, 0, 1)), h13(i + vec3(1, 0, 1)), f.x), mix(h13(i + vec3(0, 1, 1)), h13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

vec3 fellfarbe(vec3 r, vec4 z) {
	vec3 q = r / hoehe;
	float n = rausch(q * 7.0) - 0.5;
	vec3 c = mix(fell_a.rgb, fell_b.rgb, smoothstep(0.35, 0.65, z.r + n * 0.35));
	c = mix(c, fell_c.rgb, smoothstep(0.35, 0.7, z.g + n * 0.3));
	if (fell_a.a < 0.99) {          // getigert
		float s = sin((q.z * 30.0 + q.y * 9.0 * sign(q.z) + n * 5.0)) * 0.5 + 0.5;
		c = mix(c, fell_c.rgb, smoothstep(0.45, 0.95, s) * 0.85 * (1.0 - fell_a.a) * (1.0 - z.r * 0.8));
	}
	if (fell_c.a < 0.99) {          // gescheckt
		c = mix(c, fell_b.rgb, smoothstep(0.52, 0.56, rausch(q * 2.3 + 7.0)) * (1.0 - fell_c.a));
	}
	return c * (0.80 + 0.4 * rausch(vec3(q.x * 60.0, q.y * 60.0, q.z * 16.0)));
}

void vertex() {
	v_ruhe = vec3(UV, UV2.x);
	v_zone = COLOR;
}

void fragment() {
	float art = v_zone.b;
	vec3 c = fellfarbe(v_ruhe, v_zone);
	float rau = 0.82;
	if (art > 0.85) {
		c = vec3(0.022, 0.012, 0.007);
		rau = 0.06;
	} else if (art > 0.5) {
		c = vec3(0.52, 0.22, 0.20);
		rau = 0.42;
	} else if (art > 0.2) {
		c = vec3(0.018, 0.016, 0.017);
		rau = 0.28;
	}
	ALBEDO = c * (1.0 - 0.35 * nass);
	ROUGHNESS = mix(rau, 0.35, nass * 0.6);
	SPECULAR = 0.35;
	RIM = art < 0.2 ? 0.25 : 0.0;
	RIM_TINT = 0.7;
}

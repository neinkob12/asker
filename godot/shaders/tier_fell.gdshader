// Fellhüllen für nah (Auftrag 69 H): dieselbe Farbe wie tier.gdshader, UV2.y ist die Höhe der Hülle; Haare als Punkte am ruhenden Tier.
shader_type spatial;
render_mode cull_back;
uniform float laenge = 0.012;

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

varying float v_h;

void vertex() {
	v_ruhe = vec3(UV, UV2.x);
	v_zone = COLOR;
	v_h = UV2.y;
	float l = laenge * COLOR.a * v_h * (1.0 - 0.6 * nass);
	VERTEX += NORMAL * l * 0.75 + vec3(0.0, -0.55, -0.55) * l * v_h;      // Strich nach hinten unten
}

void fragment() {
	vec3 z = v_ruhe * (0.9 / max(laenge, 0.004)) * 5.5;
	vec3 zelle = floor(z);
	vec3 rest = fract(z) - 0.5;
	float len = h13(zelle);
	float dick = length(rest) * 1.6;
	if (v_zone.a < 0.05 || len < v_h * 0.92 || dick > 1.05 - v_h * 0.75) {
		discard;
	}
	ALBEDO = fellfarbe(v_ruhe, v_zone) * (0.78 + 0.32 * v_h) * (0.90 + 0.2 * len) * (1.0 - 0.35 * nass);
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
}

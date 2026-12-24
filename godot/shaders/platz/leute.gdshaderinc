// Vorzeige-Platz, Leute (docs/platz/figuren.md): was Haut, Augen, Haar und Stoff gemeinsam haben.
uniform float lift = 0.0;            // nachts etwas aufhellen (wie person.gdshader)
uniform float wet = 0.0;             // 0 trocken .. 1 nass
instance uniform vec2 gaze = vec2(0.0);
instance uniform float blink = 0.0;
instance uniform vec4 miene = vec4(0.0);                         // Mund offen, froh (negativ: traurig), wütend, ängstlich (`LeuteMimik`)
instance uniform vec3 head_r = vec3(1.0, 0.0, 0.0);
instance uniform vec3 head_u = vec3(0.0, 1.0, 0.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float grey(vec3 c) {
	return dot(c, vec3(0.30, 0.59, 0.11));
}

// Verschiebung eines Punkts durch Lidschlag und Miene (Zentimeter in CUSTOM0..3, siehe tools/platz_leute/netz.py)
vec3 gesicht(vec4 a, vec4 b, vec4 c, vec4 d) {
	vec3 v = a.xyz * blink + vec3(a.w, b.xy) * miene.x + vec3(b.zw, c.x) * miene.y + c.yzw * miene.z + d.xyz * miene.w;
	return mat3(head_r, head_u, cross(head_r, head_u)) * v * 0.01;
}

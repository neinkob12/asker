// Ärmel der echten Hände (Auftrag 66): Köpergewebe und gestricktes Bündchen als Relief, gerechnet statt Textur. UV = Richtung um den Arm (Kosinus, Sinus),
// UV2 = Lage am Arm (m) und Bündchen (1). Das Muster wird weich, wo ein Bildpunkt größer ist als eine Masche.
shader_type spatial;
render_mode cull_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float lift = 0.05;
uniform float smooth_normals = 1.0;
uniform float fade_near = 0.0;
uniform float fade_far = 0.0;
const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	if (fade_far > 0.0) {
		float k = clamp((-VERTEX.z - fade_near) / max(fade_far - fade_near, 0.001), 0.0, 1.0);
		int idx = int(mod(FRAGCOORD.x, 4.0)) + 4 * int(mod(FRAGCOORD.y, 4.0));
		if (k < (BAYER[idx] + 0.5) / 16.0) {
			discard;
		}
	}
	float has = step(0.2, dot(UV, UV));                  // Oberarm und Ellbogen haben keine Stoffkoordinaten
	float ang = atan(UV.y, UV.x);
	float z = UV2.x;
	float px = max(length(dFdx(VERTEX)), length(dFdy(VERTEX)));      // Größe eines Bildpunkts (m)
	float cuff = UV2.y;
	// Köper: schräge Grate alle 1,3 mm; Bündchen: 72 Rippen um den Arm mit Maschen
	float around = ang * 26.0 / 6.2831853 * 6.0;
	float twill = sin((ang * 0.045 + z) * 6.2831853 / 0.0017) * (1.0 - smoothstep(0.00022, 0.0005, px));
	float yarn = (vnoise(vec2(around * 7.0, z * 1500.0)) - 0.5) * (1.0 - smoothstep(0.0003, 0.0008, px));
	float ribs = sin(ang * 66.0);
	float knit = sin(z * 6.2831853 / 0.0021 + abs(ribs) * 1.6) * (1.0 - smoothstep(0.0003, 0.0007, px));
	float h = mix(twill * 0.00011 + yarn * 0.00016, ribs * 0.0006 + knit * 0.00018, cuff) * has;
	vec3 n = normalize(NORMAL);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, n);
	vec3 r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	n = normalize(abs(det) * n - g * 0.8);
	NORMAL = n;
	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * albedo.rgb;
	float wear = vnoise(vec2(ang * 5.0, z * 60.0)) * 0.6 + vnoise(vec2(ang * 14.0, z * 190.0)) * 0.4;
	base *= mix(1.0, 0.86 + 0.26 * wear, has);
	base *= 1.0 + has * mix(twill * 0.09 + yarn * 0.22, ribs * 0.20 + knit * 0.10, cuff);
	float key = dot(n, normalize(vec3(-0.4, 0.75, 0.5))) * 0.5 + 0.5;
	base *= mix(0.70, 1.10, smoothstep(0.1, 0.95, key));
	ALBEDO = base;
	ROUGHNESS = 0.92;
	SPECULAR = 0.18;
	float ndv = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	EMISSION = base * lift + base * pow(1.0 - ndv, 3.0) * lift * 1.5;       // Flaum am Rand
}

// Ärmel aus einem Stück (Auftrag 67, `HandSleeve`): Das Netz liegt als Schlauch (VERTEX = Radius, –, Knoten; UV = Richtung um den Arm, Armbeuge oben) vor, `orte`
// und `drehungen` legen ihn an den Arm. Falten sind Form und Normale aus einer Höhe (`fold`). Gewebe und Bündchen wie `hand_stoff.gdshader`.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/hand_schlauch.gdshaderinc"

void fragment() {
	if (fade_far > 0.0) {
		float k = clamp((-VERTEX.z - fade_near) / max(fade_far - fade_near, 0.001), 0.0, 1.0);
		int idx = int(mod(FRAGCOORD.x, 4.0)) + 4 * int(mod(FRAGCOORD.y, 4.0));
		if (k < (BAYER[idx] + 0.5) / 16.0) {
			discard;
		}
	}
	const float has = 1.0;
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
	vec3 base = mix(stoff.rgb, bund.rgb, cuff) * mix(1.0, mix(0.62, 1.08, smoothstep(0.0, 0.8, tief)), 1.0 - cuff) * (1.0 - 0.3 * am_bund);
	base *= 1.0 - 0.25 * (1.0 - cuff) * smoothstep(0.02, 0.008, abs(ang + 1.9));          // Naht unten am Arm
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

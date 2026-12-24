// Wasserfächer neben einem Reifen (Auftrag 67): eine dünne Haut, die vom Rad schräg nach außen fliegt, ausfranst und in Tropfen zerfällt.
// Das Netz ist ein Gitter (UV.x längs der Fahrt, 1 = vorn; UV.y von unten nach oben), die Flugbahn rechnet der Vertex-Shader.
// INSTANCE_CUSTOM: x Alter in s, y Stärke 0..1.2, z Zufall, w Verzug vorn/hinten in s (vorn hat der Reifen das Wasser eben erst gepackt).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_schlick_ggx;

#include "common.gdshaderinc"

const float LIFE = 0.55;

varying float v_age;
varying float v_seed;
varying float v_soft;

void vertex() {
	float k = INSTANCE_CUSTOM.y;
	v_seed = INSTANCE_CUSTOM.z * 57.0;
	float t = INSTANCE_CUSTOM.x - UV.x * INSTANCE_CUSTOM.w;
	v_age = t / LIFE;
	t = clamp(t, 0.0, LIFE);
	float rag = vnoise(vec2(UV.x * 6.0 + v_seed, 3.0)) * 0.55 + vnoise(vec2(UV.x * 17.0 + v_seed, 9.0)) * 0.45;      // Zungen am oberen Rand
	float tip = UV.y * (0.62 + 0.7 * rag);
	vec3 v = vec3(-0.5 * k * tip, (1.0 + 3.9 * k) * tip, (1.2 + 3.1 * k) * (0.3 + 0.7 * tip));          // +x Fahrt, +y hoch, +z außen
	vec3 at = vec3(VERTEX.x, 0.0, 0.0) + v * t;
	at.y = max(at.y - 4.9 * t * t * (0.4 + 0.6 * tip), 0.0) + 0.015;
	VERTEX = at;
	v_soft = smoothstep(0.0, 0.12, UV.x) * smoothstep(0.0, 0.12, 1.0 - UV.x);
}

void fragment() {
	if (v_age <= 0.0 || v_age >= 1.0) {
		discard;
	}
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	// Längs der Flugbahn gezogene Strähnen, die mit dem Alter aufreißen, oben zuerst
	float a = vnoise(vec2(UV.x * 26.0 + v_seed, UV.y * 5.0 - v_age * 2.0));
	float b = vnoise(vec2(UV.x * 60.0 - v_seed, UV.y * 17.0 - v_age * 5.0));
	float web = a * 0.6 + b * 0.4;
	float tear = mix(0.08, 0.72, v_age) + 0.3 * UV.y * UV.y;
	float body = smoothstep(tear, tear + 0.16, web);
	float rim = body * (1.0 - smoothstep(tear + 0.12, tear + 0.36, web));
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = mix(vec3(0.13, 0.18, 0.22), vec3(0.4, 0.48, 0.54), clamp(rim * 0.75 + fres * 0.3, 0.0, 1.0));
	ROUGHNESS = 0.12;
	SPECULAR = 0.8;
	ALPHA = body * v_soft * mix(0.44, 0.74, rim) * (1.0 - v_age * v_age) * smoothstep(0.0, 0.08, UV.y + 0.03);
}

// Gittermatte der Kölner Parkbank (Auftrag 67): runde, kunststoffbeschichtete Drähte auf zwei flachen Lagen. UV in Metern (x längs, y über die
// Bank); ab x = 10 liegt die Lage der Querdrähte. Nah ist jeder Draht scharf, in der Ferne wird daraus ein gleichmäßiger Schleier statt Flimmern.
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

#include "common.gdshaderinc"

uniform float masche = 0.027;
uniform float draht = 0.0056;
uniform float spruehen = 0.28;             // Anteil der Bänke mit Sprühfarbe auf der Lehne

varying vec3 v_world;
varying vec3 v_quer;                       // quer zum Draht (Welt)
varying flat float v_los;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	bool rund = UV.x > 19.0;                                       // Parkmülleimer: Gitter um einen Zylinder, UV.x um 20 verschoben
	vec3 along = rund ? normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL)) : vec3(1.0, 0.0, 0.0);
	vec3 across = (rund ? UV.x < 29.0 : UV.x < 9.0) ? normalize(cross(NORMAL, along)) : along;
	v_quer = normalize(mat3(MODEL_MATRIX) * across);
	v_los = hash21(floor(MODEL_MATRIX[3].xz * 7.0));
}

float ign(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// Anteil des Bildpunkts (Breite w), den der Draht deckt; ab einer Masche je Bildpunkt der Mittelwert
float deckt(float t, float w) {
	float h = draht * 0.5;
	float d = abs(fract(t / masche + 0.5) - 0.5) * masche;
	float nah = max(min(d + w * 0.5, h) - max(d - w * 0.5, -h), 0.0) / w;
	return mix(nah, draht / masche, smoothstep(0.35, 0.8, w / masche));
}

// Umriss eines Herzens aus der Sprühdose (0 bis 1), `q` von -1 bis 1
float herz(vec2 q) {
	q.y += 0.08;
	float k = q.x * q.x + q.y * q.y - 1.0;
	float f = k * k * k - q.x * q.x * q.y * q.y * q.y;
	vec2 g = vec2(6.0 * q.x * k * k - 2.0 * q.x * q.y * q.y * q.y, 6.0 * q.y * k * k - 3.0 * q.x * q.x * q.y * q.y);
	return 1.0 - smoothstep(0.09, 0.16, abs(f) / max(length(g), 0.12));
}

void fragment() {
	bool rund = UV.x > 19.0;
	float u = rund ? UV.x - 20.0 : UV.x;
	bool quer = u > 9.0;
	vec2 m = vec2(quer ? u - 10.0 : u, UV.y);
	float t = quer ? m.x : m.y;
	float w = max(fwidth(t), 1e-5);
	float a = deckt(t, w);
	float fern = smoothstep(0.15, 0.45, w / masche);
	if (IN_SHADOW_PASS) {
		a = step(clamp(ign(FRAGCOORD.xy), 0.02, 0.98), a);                                          // ferner Schatten: gerastert statt weg
	}
	ALPHA = a;
	vec3 n = normalize(NORMAL);
	float seite = (fract(t / masche + 0.5) - 0.5) * masche / (draht * 0.5);
	vec3 q = normalize((VIEW_MATRIX * vec4(v_quer, 0.0)).xyz);
	// `v_quer` zeigt bei Längsdrähten gegen den Lauf von UV.y, bei Querdrähten mit UV.x
	float kante = clamp(seite, -1.0, 1.0) * (1.0 - smoothstep(0.25, 0.7, w / draht));
	NORMAL = normalize(n * sqrt(max(1.0 - kante * kante * 0.9, 0.1)) + q * kante * (quer ? 1.0 : -1.0));

	vec3 c = COLOR.rgb * 0.95;
	float alt = vnoise(m * 7.0 + v_los * 50.0);
	c = mix(c, c * 1.35 + 0.015, smoothstep(0.45, 0.9, alt) * 0.7);                        // ausgeblichen
	float rost = smoothstep(0.80, 0.86, vnoise(m * 31.0 + v_los * 90.0)) * smoothstep(0.5, 0.8, alt) * (rund ? 0.25 : 1.0);
	c = mix(c, vec3(0.060, 0.030, 0.016), rost);
	float rauh = mix(mix(0.42, 0.62, smoothstep(0.25, 0.7, w / draht)), 0.8, max(rost, alt * 0.4));
	if (!rund && v_los < spruehen && m.y > 0.55) {                                                           // weiße Farbe sitzt nur vorn auf den Drähten
		float f = herz((m - vec2(0.42 + fract(v_los * 37.0) * 0.95, 0.76)) / 0.15) * step(0.0, seite * 0.5 + 0.8);
		f *= smoothstep(0.12, 0.3, vnoise(m * 60.0));
		c = mix(c, vec3(0.62, 0.64, 0.66), f * (FRONT_FACING ? 1.0 : 0.25));
		rauh = mix(rauh, 0.7, f);
	}
	ALBEDO = c;
	ROUGHNESS = rauh;
	SPECULAR = 0.5;
}

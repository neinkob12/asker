// Belag der Bahnsteige (Auftrag 66, tools/stops.py): Noppenplatten an der Kante, Rillenstreifen, Betonpflaster im Verband.
// UV in Metern: x längs des Gleises, y quer. Das Relief ist gerechnet und blendet aus, sobald es feiner als ein Bildpunkt wird.
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform int muster = 0;                    // 0 Noppen, 1 Rillen, 2 Pflaster
uniform float wetness = 0.0;

#include "common.gdshaderinc"

float fuge(float v, float teil, float breit) {
	float d = abs(fract(v / teil + 0.5) - 0.5) * teil;
	float px = max(fwidth(v), 1e-5);
	return (1.0 - smoothstep(breit, breit + px, d)) * clamp(breit * 3.0 / px, 0.0, 1.0);
}

void fragment() {
	vec2 q = UV;
	float px = max(max(fwidth(q.x), fwidth(q.y)), 1e-5);
	vec3 c = albedo.rgb;
	vec2 kippe = vec2(0.0);                // Neigung in UV-Richtung
	float tief = 0.0;
	vec2 stein;
	if (muster == 0) {
		stein = floor(q / vec2(0.8, 0.6));
		vec2 m = (fract(q / 0.05) - 0.5) * 0.05;
		float r = length(m);
		float nah = clamp(0.012 / px - 1.0, 0.0, 1.0);
		float rand = smoothstep(0.018, 0.012, r) * smoothstep(0.004, 0.011, r);
		kippe = m / max(r, 1e-4) * rand * 0.7 * nah;
		c *= 1.0 + (0.45 * smoothstep(0.017, 0.012, r) - 0.12) * nah;
		tief = max(fuge(q.x, 0.8, 0.004), fuge(q.y, 0.6, 0.004));
	} else if (muster == 1) {
		stein = floor(q / 0.3);
		float t = fract(q.y / 0.0375 + 0.5) - 0.5;      // acht Stege auf 30 cm
		float nah = clamp(0.012 / px - 1.0, 0.0, 1.0);
		kippe.y = sign(t) * smoothstep(0.16, 0.26, abs(t)) * smoothstep(0.42, 0.32, abs(t)) * 0.8 * nah;
		c *= mix(0.86, mix(1.12, 0.52, smoothstep(0.2, 0.34, abs(t))), nah);
		tief = fuge(q.x, 0.3, 0.003);
	} else {
		float reihe = floor(q.y / 0.1);
		q.x += mod(reihe, 2.0) * 0.1;
		stein = vec2(floor(q.x / 0.2), reihe);
		tief = max(fuge(q.x, 0.2, 0.004), fuge(q.y, 0.1, 0.004));
	}
	c *= 0.86 + 0.24 * mix(0.5, hash21(stein + 7.0), clamp(0.08 / px, 0.0, 1.0));
	c *= 0.92 + 0.14 * vnoise(q * 1.3);
	c *= 1.0 - 0.45 * tief;
	NORMAL = normalize(NORMAL + (TANGENT * kippe.x + BINORMAL * kippe.y));
	float nass = wetness * (0.75 + 0.25 * vnoise(q * 0.8 + 3.0));
	ALBEDO = c * (1.0 - 0.42 * nass);
	ROUGHNESS = mix(0.88, 0.22 + 0.3 * tief, nass);
	SPECULAR = mix(0.25, 0.5, nass);
}

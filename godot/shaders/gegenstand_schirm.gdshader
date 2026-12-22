// Bildschirm des Handys (Auftrag 58): leuchtet selbst, bleibt also immer lesbar; darüber nur ein Hauch Spiegelung und Fingerabdrücke.
shader_type spatial;
render_mode unshaded, cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "gegenstand.gdshaderinc"

uniform float glow = 1.0;

void fragment() {
	vec3 c = texture(farbe, vec3(UV, float(G_BILDSCHIRM))).rgb * glow * mix(1.05, 0.62, probe_nacht);
	if (probe_guete > 0) {
		vec3 f = texture(farbe, vec3(UV * vec2(1.0, 2.0), float(G_FINGER))).rgb;
		vec3 n = normalize(NORMAL);
		float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
		vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz);
		vec3 s = umgebung(r, 0.06);
		c += s * (schlick(0.035, ndv) * 0.6 + f.r * 0.045) + s * smoothstep(0.05, 0.4, f.g) * naesse * 0.18;
	}
	ALBEDO = c;
}

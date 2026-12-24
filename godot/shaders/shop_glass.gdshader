// Glasscheiben der Läden, durch die man wirklich in den Raum sieht (Auftrag 62, Teil B). Von außen spiegelt sich die Straße, je flacher der
// Blick, desto stärker; nachts fast nichts, dann ist es drinnen heller. Von innen bleibt nur ein Hauch.
// `klar`: 0 = zu (der Raum dahinter fehlt noch), 1 = durchsichtig. Damit blendet die Scheibe auf, statt umzuspringen.
shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled, depth_draw_never;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "bruch.gdshaderinc"

instance uniform float klar : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Auftrag 67: zerbrochene Scheibe
	vec4 kaputt = vec4(0.0);
	float px = length(fwidth(v_world));
	if (bruch_zahl > 0) {
		vec2 q;
		int nr = bruch_finden(v_world, CAMERA_POSITION_WORLD, true, q);
		if (nr >= 0) {
			vec2 halb = bruch[nr * 4 + 1].xy;
			kaputt = bruch_bild(nr, q, -halb, halb, px);
			if (kaputt.x > 0.5) {
				discard;
			}
		}
	}
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, normalize(NORMAL + vec3(kaputt.zw, 0.0))), 0.0)).xyz;
	float f = schlick(0.06, abs(dot(NORMAL, VIEW)));
	vec3 mirror = stadt_spiegel(normalize(r));
	float stark = (FRONT_FACING ? 1.0 : 0.25) * mix(1.0, 0.3, probe_nacht);
	float a = clamp(f * stark, 0.02, 0.75);
	ALBEDO = mix(mirror * 0.35, mirror, klar);
	ALPHA = mix(1.0, a, klar);
	if (kaputt.y + abs(kaputt.z) > 0.0) {
		vec3 licht = mix(probe_horizont * 0.9 + 0.12, vec3(0.16, 0.15, 0.13), probe_nacht);
		ALBEDO = mix(ALBEDO, licht, kaputt.y);
		ALPHA = max(ALPHA, max(kaputt.y * 0.9, 0.12));
	}
}

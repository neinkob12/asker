// Glasscheiben der Läden, durch die man wirklich in den Raum sieht (Auftrag 62, Teil B). Von außen spiegelt sich die Straße, je flacher der
// Blick, desto stärker; nachts fast nichts, dann ist es drinnen heller. Von innen bleibt nur ein Hauch.
// `klar`: 0 = zu (der Raum dahinter fehlt noch), 1 = durchsichtig. Damit blendet die Scheibe auf, statt umzuspringen.
shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled, depth_draw_never;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

instance uniform float klar : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float f = schlick(0.06, abs(dot(NORMAL, VIEW)));
	vec3 mirror = stadt_spiegel(normalize(r));
	float stark = (FRONT_FACING ? 1.0 : 0.25) * mix(1.0, 0.3, probe_nacht);
	float a = clamp(f * stark, 0.02, 0.75);
	ALBEDO = mix(mirror * 0.35, mirror, klar);
	ALPHA = mix(1.0, a, klar);
}

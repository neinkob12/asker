// Kleidung und Schuhe: Bild und Falten-Relief des Stücks, dazu Gewebe aus der Nähe, Umfärben und Nässe.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/platz/leute.gdshaderinc"

uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 ton : source_color = vec3(1.0);                    // Farbe des Stoffs
uniform float faerben = 0.0;                                    // 0 Bild wie es ist .. 1 nur Helligkeit des Bilds mal `ton`
uniform float mitte = 0.3;                                      // mittlere Helligkeit des Bilds (linear)
uniform float faden = 420.0;                                    // Fäden je Bildbreite
uniform float gewebe = 0.35;
uniform float rau = 0.85;
uniform float flaum = 0.25;                                     // heller Saum am Rand (Wolle, Baumwolle)
uniform float tiefe = 1.0;                                      // Stärke der Falten

void fragment() {
	vec4 t = texture(farbe, UV);
	if (t.a < 0.4) {
		discard;
	}
	float g = grey(t.rgb);
	vec3 c = mix(t.rgb, ton * (g / mitte), faerben);
	float nah = 1.0 - smoothstep(0.25, 0.6, fwidth(UV.x) * faden);
	vec2 w = sin(UV * faden * 6.2832);
	float f = (w.x * w.y) * nah * gewebe;
	c *= 1.0 + 0.16 * f;
	float ao = clamp(COLOR.r, 0.02, 1.0);             // am Rand der Dreiecke rechnet MSAA darüber hinaus
	c *= mix(0.42, 1.0, ao);
	ALBEDO = min(c, vec3(0.72)) * (1.0 - 0.42 * wet);      // kein Stoff wirft mehr zurück
	vec3 n = texture(relief, UV).rgb;
	n.xy += vec2(cos(UV.x * faden * 6.2832), cos(UV.y * faden * 6.2832)) * 0.07 * nah * gewebe;
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = tiefe;
	ROUGHNESS = mix(rau, rau * 0.55, wet);
	SPECULAR = 0.35 * mix(0.4, 1.0, ao);
	RIM = flaum * (1.0 - wet);
	RIM_TINT = 0.8;
	AO = mix(0.35, 1.0, ao);
	AO_LIGHT_AFFECT = 0.3;
	EMISSION = c * lift;
}

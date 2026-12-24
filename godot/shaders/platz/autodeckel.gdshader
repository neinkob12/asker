// Klare oder rote Abdeckung der Leuchten: fast unsichtbar von vorn, spiegelt flach gesehen. Vormultipliziert, damit die Spiegelung nicht mit verblasst.
shader_type spatial;
render_mode cull_back, blend_premul_alpha, depth_draw_never;

#include "../common.gdshaderinc"
#include "../material.gdshaderinc"
#include "../tropfen.gdshaderinc"
#include "lack.gdshaderinc"

uniform vec3 toenung = vec3(0.02);
uniform float deckung = 0.06;
uniform float riffel = 0.0;          // rotes Glas: senkrechte Prismen unter der glatten Fläche
varying vec3 v_teil;

void vertex() {
	v_teil = VERTEX;
}

void fragment() {
	float f = schlick(0.045, abs(dot(NORMAL, VIEW)));
	vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
	float prisma = mix(1.0, 0.72 + 0.28 * sin(v_teil.x * 1250.0) * sin(v_teil.y * 1250.0), riffel * (1.0 - smoothstep(0.0008, 0.003, length(fwidth(v_teil)))));
	ALBEDO = toenung * deckung * prisma;
	EMISSION = platz_spiegel(r, 0.1) * f * mix(1.0, 0.55, riffel);
	ROUGHNESS = 0.03;
	SPECULAR = 0.5;
	ALPHA = clamp(deckung + f * 0.6, 0.0, 1.0);
}

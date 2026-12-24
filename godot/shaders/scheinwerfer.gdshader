// Lichtkegel vor fahrenden Autos (Auftrag 67, scripts/details/beams.gd): Dunst, Regen und Schwaden im Licht der Scheinwerfer. Dünner, additiver
// Mantel; wo er auf Boden oder Wände trifft, läuft er weich aus. INSTANCE_CUSTOM.r = Helligkeit dieses Autos.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "common.gdshaderinc"

uniform float dunst : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D tiefe : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 v_world;
varying flat float v_hell;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_hell = INSTANCE_CUSTOM.r;
}

void fragment() {
	float seite = pow(abs(dot(normalize(NORMAL), VIEW)), 3.0);
	float weit = clamp(1.0 - UV.y, 0.0, 1.0);                                      // 1 an der Lampe, 0 am Ende
	float hell = weit * weit * 0.8 + pow(weit, 10.0) * 1.6;
	float schwaden = 0.6 + 0.8 * vnoise(vec2(v_world.x + v_world.y * 0.6, v_world.z - v_world.y) * 1.1 + TIME * vec2(0.25, 0.12));
	float d = texture(tiefe, SCREEN_UV).r;
	vec4 h = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float weich = clamp((-(h.z / h.w) + VERTEX.z) * 1.6, 0.0, 1.0);
	float nah = smoothstep(0.8, 3.5, -VERTEX.z) * (1.0 - smoothstep(38.0, 60.0, -VERTEX.z));
	ALBEDO = vec3(1.0, 0.95, 0.86) * seite * hell * schwaden * weich * nah * v_hell * mix(0.045, 0.22, dunst);
}

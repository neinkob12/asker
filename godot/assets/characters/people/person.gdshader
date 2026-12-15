// Figuren: flach schattiert (Normale aus den Bildschirm-Ableitungen), Farbe aus einer kleinen Palette je Person.
// Die Vertexfarbe trägt den Farb-Platz (Rot, 0..255) und einen Schatten (Grün).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D pal : source_color, filter_nearest, repeat_disable;
uniform float lift = 0.0;            // nachts etwas aufhellen, damit Gesichter nicht absaufen

varying float slot_f;
varying float shade_f;

void vertex() {
	slot_f = COLOR.r * 255.0;
	shade_f = COLOR.g;
}

void fragment() {
	NORMAL = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 c = texelFetch(pal, ivec2(int(slot_f + 0.5), 0), 0).rgb;
	ALBEDO = c * shade_f;
	EMISSION = c * shade_f * lift;
	ROUGHNESS = 0.86;
	SPECULAR = 0.18;
}

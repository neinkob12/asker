// Kleinleben (Auftrag 56): flache Auflagen (Flecken, Laub, Kaugummi, Graffiti, Plakate, Schatten unter Dingen), halb durchsichtig.
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	vec4 t = texture(atlas, UV);
	ALBEDO = t.rgb * COLOR.rgb * mix(1.0, 0.75, wetness);
	ALPHA = t.a * COLOR.a;
	ROUGHNESS = mix(0.95, 0.35, wetness);
	SPECULAR = 0.15;
}

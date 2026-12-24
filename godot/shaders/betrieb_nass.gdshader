// Nasser Streifen hinter der Kehrmaschine (Auftrag 69). INSTANCE_CUSTOM.x = wie nass noch (0..1)
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
varying flat float wet;
void vertex() { wet = INSTANCE_CUSTOM.x; }
void fragment() {
	float edge = smoothstep(0.0, 0.14, UV.x) * smoothstep(1.0, 0.86, UV.x);
	float streak = 0.75 + 0.25 * sin(UV.x * 61.0) * sin(UV.x * 23.0 + 1.3);
	ALBEDO = vec3(0.012, 0.013, 0.015);
	ROUGHNESS = 0.18;
	SPECULAR = 0.6;
	ALPHA = 0.42 * edge * streak * wet;
}

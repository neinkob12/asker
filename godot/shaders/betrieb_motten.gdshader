shader_type spatial;
// Motten um eine Laterne (Auftrag 69): jede kreist auf eigener, zuckender Bahn; Flügelschlag als Breite.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

varying float v_wing;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float t = TIME * (1.6 + c.x * 1.8) + c.y * 40.0;
	float r = 0.22 + 0.55 * c.z + 0.12 * sin(t * 3.1 + c.x * 9.0);
	vec3 p = vec3(cos(t) * r, 0.25 * sin(t * 1.7 + c.z * 6.0) + 0.06 * sin(t * 9.0) - 0.12, sin(t * (0.8 + 0.4 * c.y)) * r);
	v_wing = 0.35 + 0.65 * abs(sin(TIME * 38.0 + c.x * 20.0));
	vec3 mid = (VIEW_MATRIX * MODEL_MATRIX * vec4(p, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(vec4(v_wing, 0, 0, 0), vec4(0, 1, 0, 0), vec4(0, 0, 1, 0), vec4(mid, 1.0));
}

void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float a = smoothstep(1.0, 0.6, length(vec2(abs(u.x) - 0.45, u.y * 1.3) * 1.7));
	ALBEDO = vec3(0.62, 0.5, 0.34);
	ALPHA = a * 0.8;
}

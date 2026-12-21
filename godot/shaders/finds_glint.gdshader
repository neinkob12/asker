// Kleinleben (Auftrag 56): kleines Glitzern über einem Fundstück, dreht sich zur Kamera, blinkt kurz und selten.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform float strength = 0.8;
varying float v_on;

void vertex() {
	vec3 w = MODEL_MATRIX[3].xyz;
	float phase = fract(TIME * 0.55 + fract(w.x * 7.31 + w.z * 3.17));
	v_on = smoothstep(0.0, 0.10, phase) * (1.0 - smoothstep(0.14, 0.34, phase));
	float d = length(w - CAMERA_POSITION_WORLD);
	v_on *= 1.0 - smoothstep(4.5, 7.0, d);
	mat4 bill = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * bill;
	VERTEX *= 0.5 + 0.6 * v_on;
}

void fragment() {
	vec4 t = texture(atlas, UV);
	ALBEDO = t.rgb * vec3(1.0, 0.95, 0.8);
	ALPHA = t.a * v_on * strength;
}

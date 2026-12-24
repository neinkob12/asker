shader_type spatial;
// Lichtschein kleiner Lampen (Auftrag 69): dreht sich zur Kamera, addiert, blendet im Dunst mit.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.2, 1.0);
uniform float power = 1.6;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0]), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1]), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX[3].xyz += normalize(-MODELVIEW_MATRIX[3].xyz) * 0.12;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = pow(max(1.0 - d, 0.0), 2.6) + 0.9 * smoothstep(0.24, 0.12, d);
	ALBEDO = tint.rgb * power * a;
	ALPHA = clamp(a, 0.0, 1.0);
}

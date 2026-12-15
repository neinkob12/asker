// Lichtschein einer Laterne ohne echte Lichtquelle: weicher, additiver Fleck.
// Boden: flache Platte (Lichtkegel auf dem Pflaster), Heiligenschein: zur Kamera gedreht.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.6, 0.28);
uniform float strength = 0.4;
uniform float power = 2.2;
uniform float billboard = 0.0;

void vertex() {
	if (billboard > 0.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	}
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float a = pow(max(1.0 - d, 0.0), power);
	ALBEDO = tint * a * strength * night;
}

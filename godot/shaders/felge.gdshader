// Verwischte Felge (Auftrag 63, `car_wheel.gd`): die im Umlauf gemittelten Farben als Scheibe vor den Speichen, mit weichen Glanzkeilen, die
// wie bei gebürstetem Metall stehen bleiben, während sich das Rad dreht.
shader_type spatial;
render_mode cull_back, depth_draw_never;

instance uniform float amount = 0.0;

void fragment() {
	float r = UV.y;
	float keil = 0.5 + 0.5 * cos((UV.x - 0.12) * TAU * 2.0);
	float ring = 0.96 + 0.04 * sin(r * 38.0);
	ALBEDO = COLOR.rgb * ring * mix(0.8, 1.35, keil * keil * smoothstep(0.1, 0.5, r));
	METALLIC = 0.35;
	ROUGHNESS = 0.45;
	ALPHA = COLOR.a * amount * 0.88;
}

// Weiche Schatten unter Möbeln und Dingen und dunkle Ecken des Raums (Auftrag 64): Die Lampen drinnen werfen keine Schatten, ohne diese
// Flecken schwebt alles. Ein Netz je Raum. Ecke: UV = Lage im Fleck (−1 bis 1), UV2 = Größe in Metern, COLOR.a = Stärke, COLOR.r = Weite (m).
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;

void fragment() {
	float weit = max(COLOR.r, 0.004);
	vec2 innen = UV2 * 0.5 - vec2(weit);
	vec2 q = max(abs(UV) * UV2 * 0.5 - innen, vec2(0.0));
	float d = clamp(1.0 - length(q) / weit, 0.0, 1.0);
	ALBEDO = vec3(0.02, 0.016, 0.014);
	ALPHA = COLOR.a * d * d * (3.0 - 2.0 * d);
}

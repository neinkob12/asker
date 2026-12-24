// Flirrende Luft über einem Feuer (Auftrag 66): verschiebt das Bild dahinter ein wenig. Nur für das nächste Feuer sichtbar (`Blaze`).
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float amount = 0.012;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	vec3 side = normalize(vec3(to.z, 0.0, -to.x) + vec3(0.0001, 0.0, 0.0));
	vec3 p = at + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec2 n = vec2(texture(noise, UV * vec2(1.4, 1.0) + vec2(0.0, TIME * 0.7)).r, texture(noise, UV * vec2(1.1, 1.2) + vec2(0.37, TIME * 0.55)).r) - 0.5;
	vec2 e = smoothstep(vec2(0.0), vec2(0.3), UV) * smoothstep(vec2(1.0), vec2(0.6), UV);
	float w = e.x * e.y;
	ALBEDO = textureLod(screen, SCREEN_UV + n * amount * w, 0.0).rgb;
	ALPHA = w;
}

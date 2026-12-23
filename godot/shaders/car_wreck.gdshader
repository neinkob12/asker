// Ausgebranntes Blech (Auftrag 66): Gerippe und abgerissene Teile, von beiden Seiten zu sehen. Ruß, Asche, Rost und an wenigen Stellen noch Lack;
// frisch nach dem Knall glühen Risse. COLOR.r = trug Lack, .g = Kunststoff und Gummi (bleibt schwarz).
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform vec3 shift = vec3(0.0);                   // Mitte des Teils im Raum des Autos: Das Muster läuft über alle Teile durch
instance uniform vec3 tint : source_color = vec3(0.3);
instance uniform float heat = 0.0;
varying vec3 at;

void vertex() {
	at = VERTEX + shift;
}

float grain(vec3 p) {
	return texture(noise, p.xz * 0.55 + p.yy * vec2(0.37, 0.21)).r * 0.6 + texture(noise, p.zy * 1.7 + p.xx * 0.4).r * 0.4;
}

void fragment() {
	float n = grain(at);
	float m = grain(at * 2.3 + 4.0);
	vec3 c = mix(vec3(0.014, 0.013, 0.012), vec3(0.085, 0.08, 0.075), smoothstep(0.35, 0.8, n));
	c = mix(c, vec3(0.105, 0.048, 0.024), smoothstep(0.4, 0.75, grain(at * 0.8 + 2.0)) * 0.8);
	c = mix(c, tint * 0.55, COLOR.r * smoothstep(0.66, 0.74, grain(at * 0.9 + 9.0)) * 0.8);
	ALBEDO = mix(c, vec3(0.012), COLOR.g);
	if (dot(NORMAL, VIEW) < 0.0) {
		NORMAL = -NORMAL;                                       // nie FRONT_FACING: kommt unter Vulkan verkehrt herum an
	}
	ROUGHNESS = 0.93;
	SPECULAR = 0.2;
	float crack = smoothstep(0.035, 0.0, abs(m - 0.5)) * smoothstep(0.5, 0.7, n);
	EMISSION = vec3(1.0, 0.2, 0.015) * crack * heat * (0.8 + 0.2 * sin(TIME * 7.0 + n * 30.0)) * 1.8;
}

// Haut der Ego-Hände (Auftrag 55): weiche Normalen, weiche Beleuchtung mit gedehntem Hell-Dunkel-Übergang (der Rand wird warm
// und rötlich wie bei Streulicht unter der Haut), Nägel mit Glanz. Vertex-Farbe: rgb = Abdunklung (Falten, Knöchel, Tattoo),
// a = Nagelmaske. Der Hautton kommt aus `albedo`, `nail` ist die Nagelfarbe.
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(0.7, 0.52, 0.41, 1.0);
uniform vec4 nail : source_color = vec4(0.86, 0.66, 0.62, 1.0);
uniform float lift = 0.06;
uniform float warmth = 0.3;
uniform float wrap = 0.38;

void fragment() {
	vec3 shade = pow(COLOR.rgb, vec3(2.2));
	vec3 base = mix(albedo.rgb * shade, nail.rgb * (0.7 + 0.3 * shade), COLOR.a);
	ALBEDO = base;
	ROUGHNESS = mix(0.66, 0.28, COLOR.a);
	SPECULAR = 0.35;
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 2.2);
	// am Rand scheint das Blut durch: wärmer und etwas heller
	EMISSION = base * lift + vec3(0.62, 0.18, 0.1) * albedo.rgb * rim * warmth * 0.35;
}

void light() {
	float ndl = dot(normalize(NORMAL), LIGHT);
	float d = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	float zone = smoothstep(0.0, 0.3, d) * (1.0 - smoothstep(0.3, 0.75, d));
	vec3 tint = mix(vec3(1.0), vec3(1.0, 0.6, 0.48), zone * 0.55);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * d * tint / 3.14159265;
	vec3 h = normalize(LIGHT + VIEW);
	float s = pow(clamp(dot(normalize(NORMAL), h), 0.0, 1.0), mix(18.0, 90.0, 1.0 - ROUGHNESS));
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * s * 0.05 * (1.0 - ROUGHNESS + 0.2);
}

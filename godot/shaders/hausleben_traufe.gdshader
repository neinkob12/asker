// Tropfen von der Kante einer nassen Markise (Auftrag 69). INSTANCE_CUSTOM: x = Zufall, y = 1 Guss beim Einfahren, z = Höhe der Kante über dem Boden.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;

varying float v_deckt;

void vertex() {
	float r = INSTANCE_CUSTOM.x;
	float guss = INSTANCE_CUSTOM.y;
	float h = max(INSTANCE_CUSTOM.z, 0.5);
	float dauer = sqrt(2.0 * h / 9.81);
	float pause = mix(0.5 + 2.2 * fract(r * 7.31), 0.02, guss);      // erst hängt der Tropfen, dann fällt er
	float t = mod(TIME + r * 13.7, dauer + pause) - pause;
	float fall = t > 0.0 ? 0.5 * 9.81 * t * t : 0.0;
	float wachs = t > 0.0 ? 1.0 : clamp(1.0 + t / pause, 0.0, 1.0);
	float lang = mix(0.012, 0.05, clamp(t * 3.0, 0.0, 1.0)) * (1.0 + guss * 3.0);
	vec3 ort = MODEL_MATRIX[3].xyz + vec3((fract(r * 91.7) - 0.5) * 0.1 * guss, -fall, 0.0);
	vec3 seit = normalize(cross(vec3(0.0, 1.0, 0.0), CAMERA_POSITION_WORLD - ort));
	vec3 p = ort + seit * VERTEX.x * 0.010 * wachs * (1.0 + guss) + vec3(0.0, VERTEX.y * lang * wachs, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
	v_deckt = wachs;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float k = 1.0 - smoothstep(0.5, 1.0, dot(q, q));
	ALBEDO = vec3(0.75, 0.80, 0.85);
	ROUGHNESS = 0.1;
	ALPHA = k * 0.55 * v_deckt;
}

shader_type spatial;
// Kellerfenster (Auftrag 69): Rahmen, Gitter und Scheibe in einer Platte, tief gerechnet. INSTANCE_CUSTOM: r = Licht 0..1, g = Same, b = Partykeller 0/1.
render_mode cull_back;

uniform float nacht = 0.0;
varying flat vec3 v_c;
varying vec3 v_eye;

float h(float x) { return fract(sin(x * 91.7) * 4375.5); }

void vertex() {
	v_c = INSTANCE_CUSTOM.rgb;
	vec3 e = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
	v_eye = e;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(0.84, 0.34);               // Meter
	vec2 d = abs(p) - vec2(0.405, 0.158);
	float rand = max(d.x, d.y);
	vec3 stein = vec3(0.42, 0.4, 0.37) * (0.85 + 0.15 * h(v_c.g * 7.0));
	vec3 col = stein;
	vec3 em = vec3(0.0);
	float rauh = 0.85;
	if (rand < 0.0) {
		vec3 e = normalize(v_eye) * vec3(1.0, -1.0, 1.0);    // UV.y zeigt nach unten
		vec2 q = p - e.xy / max(e.z, 0.25) * 0.11;        // die Scheibe liegt elf Zentimeter tief
		float innen = max(abs(q.x) - 0.375, abs(q.y) - 0.13);
		vec2 g = p - e.xy / max(e.z, 0.25) * 0.035;
		float gitter = min(abs(fract(g.x / 0.103 + 0.5) - 0.5) * 0.103, abs(abs(g.y) - 0.1)) - 0.007;
		vec3 warm = mix(vec3(1.0, 0.66, 0.32), vec3(0.75, 0.86, 1.0), step(0.75, h(v_c.g * 3.0)));
		float t = TIME * 2.0;
		vec3 bunt = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + floor(t) * 2.4 + q.x * 3.0);
		vec3 licht = mix(warm, bunt * (0.5 + 0.5 * exp(-3.0 * fract(t))), v_c.b);
		float wer = smoothstep(0.075, 0.05, abs(q.x - 0.6 * sin(TIME * 0.21 + v_c.g * 50.0))) * step(0.55, h(v_c.g * 11.0 + floor(TIME * 0.05)));
		if (innen > 0.0) {
			col = stein * 0.35;                           // Laibung
			em = licht * v_c.r * 0.10;
			if (abs(q.x) < 0.40 && abs(q.y) < 0.155) { col = vec3(0.16, 0.13, 0.1); }
		} else {
			col = vec3(0.03, 0.035, 0.04);
			rauh = 0.25;
			float staub = 0.75 + 0.25 * h(floor(q.x * 60.0) + 31.0 * floor(q.y * 60.0));
			em = licht * v_c.r * staub * (0.55 + 0.45 * smoothstep(0.12, -0.12, q.y)) * (1.0 - 0.8 * wer) * mix(0.7, 1.7, nacht);
		}
		if (gitter < 0.0) { col = vec3(0.05); em *= 0.0; rauh = 0.5; }
	} else {
		col *= mix(0.6, 1.0, smoothstep(0.0, 0.012, rand));
	}
	ALBEDO = col;
	EMISSION = em;
	ROUGHNESS = rauh;
}

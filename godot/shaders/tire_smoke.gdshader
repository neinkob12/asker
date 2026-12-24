// Reifenrauch (Auftrag 67, `details/car_marks.gd`): ein dünner, weicher Schleier statt der dichten Ballen aus dem Motorbrand.
// INSTANCE_CUSTOM.y = Alter 0..1, .z = Zufall (Partikel aus CPUParticles3D).
shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, specular_disabled, diffuse_lambert_wrap;

uniform sampler2D noise : repeat_enable;
varying float v_age;
varying float v_seed;

void vertex() {
	v_age = INSTANCE_CUSTOM.y;
	v_seed = INSTANCE_CUSTOM.z;
	mat4 view = mat4(normalize(INV_VIEW_MATRIX[0]) * length(MODEL_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]) * length(MODEL_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	vec3 at = (VIEW_MATRIX * view * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(at * max(1.0 - 0.7 / length(at), 0.4), 1.0);      // in der Tiefe 70 cm nach vorn: keine harte Kante am Boden
	VERTEX = at;
}

void fragment() {
	vec2 p = UV - 0.5;
	float a = v_seed * 6.28 + v_age * 0.7;
	p = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p;
	float n = texture(noise, p * 0.55 + v_seed * 7.0).r * 0.65 + texture(noise, p * 1.3 - v_age * 0.12 + v_seed * 3.0).r * 0.35;
	float r = length(p) * 2.0;
	float body = smoothstep(1.0, 0.0, r + (n - 0.5) * 1.1 * smoothstep(0.1, 0.6, r));
	ALBEDO = COLOR.rgb;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	ALPHA = clamp(COLOR.a * body * mix(0.55, 1.35, n), 0.0, 1.0);
}

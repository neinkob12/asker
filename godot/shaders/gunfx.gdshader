// Rauch, Staub und Einschusslöcher beim Schießen (Auftrag 65). INSTANCE_CUSTOM: x = Feld im Bild, y = Drehung (nur Rauch).
shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D bild : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 felder = vec2(2.0, 2.0);
uniform float ballen = 1.0;                 // 1 = dreht sich zur Kamera (Rauch), 0 = liegt auf der Fläche (Loch)
varying flat vec2 feld;

void vertex() {
	float k = floor(INSTANCE_CUSTOM.x + 0.5);
	feld = vec2(mod(k, felder.x), floor(k / felder.x));
	if (ballen > 0.5) {
		float s = length(MODEL_MATRIX[0].xyz);
		float a = INSTANCE_CUSTOM.y;
		mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec3 m = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		m.xy += r * VERTEX.xy * s;
		POSITION = PROJECTION_MATRIX * vec4(m, 1.0);
		NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
}

void fragment() {
	vec4 t = texture(bild, (feld + clamp(UV, 0.01, 0.99)) / felder);
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a * COLOR.a;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

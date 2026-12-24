// Dunkle Kunststoffteile der Autos wie bisher (Farbe aus der Vertex-Farbe), dazu die Wischer (Auftrag 67): Ecken mit UV2.x = 1 oder 2 gehören zu
// einem Wischblatt und drehen sich mit der Uhr in der Ebene der Frontscheibe.
shader_type spatial;
render_mode cull_back;

#include "wischer.gdshaderinc"

void vertex() {
	if (UV2.x > 0.5 && dot(INSTANCE_CUSTOM.rgb, INSTANCE_CUSTOM.rgb) < 0.0001 && wischen > 0.5) {
		float a = wisch_lage() * w_weit;
		vec3 q = VERTEX - w_mitte;
		float x0 = q.x;
		vec2 dreh = vec2(UV2.x < 1.5 ? w_dreh.x : w_dreh.y, w_unten);
		vec2 p = vec2(q.x, dot(q, w_v)) - dreh;
		float ab = dot(q, w_n);
		float c = cos(-a);
		float s = sin(-a);
		p = vec2(c * p.x - s * p.y, s * p.x + c * p.y) + dreh;
		VERTEX = w_mitte + vec3(p.x, 0.0, 0.0) + w_v * p.y + w_n * (ab - w_bauch * (p.x * p.x - x0 * x0));
		vec2 m = vec2(NORMAL.x, dot(NORMAL, w_v));
		float o = dot(NORMAL, w_n);
		m = vec2(c * m.x - s * m.y, s * m.x + c * m.y);
		NORMAL = normalize(vec3(m.x, 0.0, 0.0) + w_v * m.y + w_n * o);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.6;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}

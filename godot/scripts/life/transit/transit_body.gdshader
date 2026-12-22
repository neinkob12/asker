shader_type spatial;
// Bahn und Bus (Auftrag 56): eine Fläche für außen, innen und alle Lampen. Die Farbe steht je Ecke, Alpha sagt, was leuchtet:
// 0 außen · 0,3 innen (mattes Eigenlicht, nachts stärker) · 0,5 Innenlampe · 0,6 Scheinwerfer · 0,7 Rücklicht · 0,8 Türlicht · 0,9 Bremslicht
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float bend_half = 0.0;                    // Faltenbalg: halbe Länge in m (0 = kein Balg)
instance uniform float head = 0.0;
instance uniform float rear = 0.0;
instance uniform float brake = 0.0;
instance uniform float door = 0.0;
instance uniform float kink = 0.0;                // Knick am Gelenk in rad
instance uniform float wrap = 0.0;                // 1 = Vollwerbung: weinrot mit gelben Streifen statt weiß

varying float code;
varying float height;

void vertex() {
	code = COLOR.a;
	height = VERTEX.y;
	if (bend_half > 0.0) {
		float a = kink * 0.5 * VERTEX.z / bend_half;
		VERTEX = vec3(cos(a) * VERTEX.x, VERTEX.y, VERTEX.z - sin(a) * VERTEX.x);
	}
}

float is(float v) {
	return step(abs(code - v), 0.045);
}

void fragment() {
	vec3 c = COLOR.rgb;
	float inside = is(0.3);
	float white = wrap * is(0.0) * step(0.6, min(c.r, min(c.g, c.b)));
	float stripe = max(step(0.30, height) * step(height, 0.42), step(2.44, height) * step(height, 2.54));
	c = mix(c, mix(vec3(0.085, 0.006, 0.022), vec3(0.78, 0.50, 0.03), stripe), white);
	ALBEDO = c;
	ROUGHNESS = mix(0.38, 0.8, max(inside, is(0.5)));
	SPECULAR = mix(0.5, 0.25, inside);
	EMISSION = c * (inside * mix(0.13, 0.34, night)
		+ is(0.5) * mix(0.55, 1.5, night)
		+ is(0.6) * head * mix(0.9, 3.0, night)
		+ is(0.7) * rear * mix(0.7, 2.2, night)
		+ is(0.8) * door * 3.0
		+ is(0.9) * brake * 2.6);
}

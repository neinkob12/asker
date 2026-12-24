shader_type spatial;
// Schal und Fähnchen (Auftrag 69): Streifen quer zur Länge in zwei Farben, Strickmaschen, Fransen; `weht` lässt das Tuch im Fahrtwind flattern.
render_mode cull_disabled;

uniform vec4 farbe1 : source_color = vec4(0.0, 0.42, 0.4, 1.0);
uniform vec4 farbe2 : source_color = vec4(0.93, 0.74, 0.22, 1.0);
uniform float weht = 0.0;

void vertex() {
	if (weht > 0.5) {
		VERTEX.x += sin(VERTEX.z * 16.0 - TIME * 17.0) * 0.035 * smoothstep(-0.2, 0.2, VERTEX.z);
	}
}

void fragment() {
	float strich = weht > 0.5 ? step(0.5, UV.y) : step(0.5, fract(UV.x / 0.13));
	vec3 c = mix(farbe1.rgb, farbe2.rgb, strich);
	if (weht < 0.5) {
		float masche = abs(sin(UV.x * 520.0 + sin(UV.y * 150.0) * 1.4));
		c *= 0.72 + 0.28 * masche;
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
}

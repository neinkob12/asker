shader_type spatial;
render_mode cull_back, ambient_light_disabled;
// Rolltreppe: jede Stufe ist ein Kasten, `lauf` schiebt alle gemeinsam weiter. INSTANCE_CUSTOM: x Platz der Stufe (0 bis 1), y Laufrichtung.
uniform float lauf = 0.0;                   // Meter waagerecht
uniform float laenge = 11.0;                // waagerechte Länge samt flachen Stücken
uniform float flach = 0.55;
uniform float hoehe = 5.6;
varying vec3 loc;
varying vec3 nn;

void vertex() {
	float t = mod(INSTANCE_CUSTOM.x * laenge + lauf * INSTANCE_CUSTOM.y, laenge);
	float k = clamp((t - flach) / (laenge - 2.0 * flach), 0.0, 1.0);
	loc = VERTEX;
	nn = NORMAL;
	VERTEX.x += t - flach;
	VERTEX.y -= k * hoehe;
}

void fragment() {
	float rille = smoothstep(0.25, 0.6, abs(fract(loc.z * 55.0) - 0.5) * 2.0);
	rille = mix(rille, 0.56, smoothstep(0.25, 0.7, fwidth(loc.z * 55.0)));      // in der Ferne ruhige Fläche statt Flimmern
	vec3 col = mix(vec3(0.05), vec3(0.3, 0.31, 0.32), rille);
	float rand = step(0.17, abs(loc.x)) * step(0.5, nn.y);
	col = mix(col, vec3(0.62, 0.44, 0.06), rand * 0.8);
	ALBEDO = col;
	ROUGHNESS = 0.5;
	METALLIC = 0.4;
	EMISSION = col * (nn.y > 0.5 ? 1.0 : 0.42) * vec3(0.95, 1.0, 1.02);
}

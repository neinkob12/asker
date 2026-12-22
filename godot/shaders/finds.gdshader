// Kleinleben (Auftrag 56): alle Dinge am Straßenrand mit einem Material. Bild aus dem Bogen mal Ecken-Farbe, Kanten ausgestanzt,
// COLOR.a = Glanz. Die Seite kommt aus den Ableitungen (nie über FRONT_FACING), die Rundung aus dem Modell.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Dreiecke genau auf der Kante haben keine Fläche: ohne Schutz entsteht NaN, und das Leuchten macht daraus einen weißen Ball
	vec3 c = cross(dFdx(VERTEX), dFdy(VERTEX)) * 1000.0;
	float len2 = dot(c, c);
	vec3 flat_n = len2 > 1e-16 && len2 < 1e16 ? c / sqrt(len2) : VIEW;
	flat_n = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	// Auftrag 58: weiche Normalen aus dem Modell, zur sichtbaren Seite gedreht (beidseitige Blätter); ohne brauchbare Normale die der Fläche
	vec3 soft = dot(NORMAL, flat_n) < 0.0 ? -NORMAL : NORMAL;
	NORMAL = normalize(mix(flat_n, soft, step(0.2, dot(soft, flat_n))));
	vec4 t = texture(atlas, UV);
	if (t.a < 0.45) {
		discard;
	}
	ALBEDO = t.rgb * COLOR.rgb * mix(1.0, 0.72, wetness * (1.0 - COLOR.a));
	ROUGHNESS = mix(mix(0.92, 0.34, COLOR.a), 0.3, wetness * 0.7);
	SPECULAR = mix(0.2, 0.5, COLOR.a);
}

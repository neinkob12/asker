// Hände, Ärmel und Requisiten in Ego-Sicht: Stoff mit weichen oder flachen Normalen, Falten über die Vertex-Farbe, leichte
// Eigenhelligkeit und ein weicher Rand, damit alles auch in der Nacht lesbar bleibt (statt schwarz).
// `smooth_normals` = 1: Normalen aus dem Mesh (Ärmel), 0: flach aus den Bildschirmableitungen (Requisiten, Würfel).
shader_type spatial;
render_mode cull_disabled;      // beide Seiten: wo der Arm an der nahen Ebene der Kamera angeschnitten wird, bleibt er geschlossen (innen sichtbar)

uniform vec4 albedo : source_color = vec4(1.0);
uniform float lift = 0.3;
uniform float smooth_normals = 0.0;

// Nahes Ausblenden: was weniger als `fade_near` vor der Kamera liegt, verschwindet ganz, bis `fade_far` dünnt es per Raster aus.
// So füllen Ellbogen und Ärmel, die dicht vor der Kamera vorbeigehen, nie das Bild (und die nahe Ebene schneidet nichts auf).
uniform float fade_near = 0.0;
uniform float fade_far = 0.0;
const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void near_fade(vec2 frag, float view_z) {
	if (fade_far <= 0.0) {
		return;
	}
	float k = clamp((-view_z - fade_near) / max(fade_far - fade_near, 0.001), 0.0, 1.0);
	int idx = int(mod(frag.x, 4.0)) + 4 * int(mod(frag.y, 4.0));
	if (k < (BAYER[idx] + 0.5) / 16.0) {
		discard;
	}
}

void fragment() {
	near_fade(FRAGCOORD.xy, VERTEX.z);
	if (smooth_normals < 0.5) {
		// Normale zur Kamera ausrichten (Begründung in flat.gdshader)
		vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
		NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	}
	// max: Am Rand eines Dreiecks rechnet die Kantenglättung die Farbe leicht unter 0, pow gäbe dort NaN (weißer Leuchtball, Auftrag 56)
	vec3 c = albedo.rgb * pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	EMISSION = c * (lift + rim * 0.2);
}

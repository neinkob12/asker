// Waffen in Ego-Sicht (Auftrag 55, Strang „hands“): glatte Normalen aus dem Mesh (Fasen fangen das Licht), die Farbe steht in der
// Vertex-Farbe, das Alpha ist die Materialart: 0 Polymer (matt), 0.5 Holz (halbmatt), 1 Metall (glänzend). Dazu eine Eigenhelligkeit
// (`lift`), damit die Waffe nachts lesbar bleibt, und ein heller Rand wie ein Kantenlicht.
shader_type spatial;
render_mode cull_back;

uniform float lift = 0.3;
uniform float sheen = 0.22;

void fragment() {
	float m = COLOR.a;
	float metal = smoothstep(0.75, 1.0, m);
	float wood = 1.0 - smoothstep(0.0, 0.25, abs(m - 0.5));
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALBEDO = c;
	METALLIC = metal * 0.5;
	// Holz ist matt: Mit Glanz spiegelte ein Schaft dicht vor der Kamera das Licht so hell, dass er wie Haut aussah
	ROUGHNESS = mix(mix(0.72, 0.9, wood), 0.34, metal);
	SPECULAR = mix(0.5, 0.1, wood);
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 3.0);
	EMISSION = c * lift + vec3(0.8, 0.86, 1.0) * rim * sheen * (0.25 + 0.75 * metal) + c * rim * 0.15;
}

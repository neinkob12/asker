// Rinde der neuen Bäume (Auftrag 68): Platten der Platane, unten krustige Borke. COLOR: R Verdeckung, G Anteil Borke, B Phase, A wie dünn der Ast ist.
shader_type spatial;

uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flaeche : filter_linear_mipmap_anisotropic, repeat_enable;        // Normale (R, G), Rauheit (B)
uniform sampler2D borke : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D borke_flaeche : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float mit_borke = 0.0;
uniform vec3 ton : source_color = vec3(1.0);
uniform vec3 zweig : source_color = vec3(0.36, 0.33, 0.25);         // dünne Äste
global uniform vec3 wind;
global uniform float wetter_nass;

#include "stufe.gdshaderinc"
varying flat vec3 v_fuss;

void vertex() {
	v_fuss = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float s = 1.0 / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.01);
	float hoch = smoothstep(2.0, 14.0, VERTEX.y);
	float boe = 0.25 + wind.z * (0.6 + 0.6 * sin(TIME * 0.55 - dot(w.xz, wind.xy) * 0.09) * sin(TIME * 0.31 + w.x * 0.05));
	float schwung = sin(TIME * 1.15 + w.x * 0.35 + w.z * 0.27) * 0.6;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * (vec3(wind.x, 0.0, wind.y) * boe * (0.10 + 0.05 * schwung) * hoch) * s;
}

void fragment() {
	if (!IN_SHADOW_PASS && stufe_weg(FRAGCOORD.xy, v_fuss, CAMERA_POSITION_WORLD)) {
		discard;
	}
	vec3 c = texture(farbe, UV).rgb;
	vec3 f = texture(flaeche, UV).rgb;
	if (mit_borke > 0.5 && COLOR.g > 0.01) {
		vec3 c2 = texture(borke, UV * 1.25).rgb;
		vec3 f2 = texture(borke_flaeche, UV * 1.25).rgb;
		float m = smoothstep(0.35, 0.65, COLOR.g * 0.9 + (dot(c, vec3(0.33)) - 0.42) * -0.9 + 0.06);
		c = mix(c, c2 * 1.15, m);
		f = mix(f, f2, m);
	}
	c = mix(c * ton, zweig, COLOR.a * 0.75);
	vec2 nn = f.xy * 2.0 - 1.0;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	vec3 tu = normalize(dx * uy.y - dy * ux.y + vec3(1e-9));
	vec3 tv = normalize(dy * ux.x - dx * uy.x + vec3(1e-9));
	float dreh = sign(ux.x * uy.y - ux.y * uy.x);
	NORMAL = normalize(NORMAL + (tu * nn.x + tv * nn.y) * dreh * 1.15 * (1.0 - COLOR.a));
	float nass = wetter_nass * 0.7;
	ALBEDO = c * (1.0 - 0.45 * nass);
	ROUGHNESS = mix(clamp(f.b, 0.55, 1.0), 0.42, nass);
	SPECULAR = 0.35;
	AO = mix(0.35, 1.0, COLOR.r);
	AO_LIGHT_AFFECT = 0.25;
}

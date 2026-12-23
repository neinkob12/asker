// Autolack: Farbe je Auto (Uniform) oder je Instanz (MultiMesh, INSTANCE_CUSTOM.rgb), Verdeckung kommt aus der Vertex-Farbe.
// Die Normalen stehen im Modell (`tools/build_cars.py` rechnet sie aus der Fläche). Das Alpha der Vertex-Farbe sagt, wie heil das Blech
// ist: 1 = glatt, 0 = zerbeult (`CarDamage`); dort gilt die Normale der Dreiecksfläche, das knittert von selbst und stimmt mit jeder Beule.
shader_type spatial;
render_mode cull_back;

uniform vec3 tint : source_color = vec3(0.5, 0.5, 0.5);
// Folie auf dem Lack (Auftrag 66, Fahrdienste): sie sitzt im Blech statt als Brett davor, biegt sich also mit jeder Beule. Das Bild
// hat oben den Schriftzug für die Türen (4:1) und unten links das Zeichen für die Haube. `folie_feld`: Mitte z, Mitte y, halbe Länge,
// halbe Höhe des Schriftzugs (halbe Höhe 0 = keine Folie); `folie_haube`: Mitte z, halbe Kante, kleinste Höhe.
uniform sampler2D folie : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 folie_feld = vec4(0.0);
uniform vec3 folie_haube = vec3(0.0);
varying vec3 v_tint;
varying vec3 v_world;
varying vec3 v_teil;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

void vertex() {
	v_tint = tint;
	v_teil = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (dot(INSTANCE_CUSTOM.rgb, INSTANCE_CUSTOM.rgb) > 0.0001) {
		v_tint = INSTANCE_CUSTOM.rgb;
	}
}

void fragment() {
	// Normale zur Kamera ausrichten (Begründung in flat.gdshader)
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
	flat_n = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	vec3 smooth_n = dot(NORMAL, NORMAL) > 0.01 ? normalize(NORMAL) : flat_n;
	smooth_n = dot(smooth_n, flat_n) < 0.0 ? -smooth_n : smooth_n;
	vec3 n = normalize(mix(smooth_n, flat_n, clamp(1.0 - COLOR.a, 0.0, 1.0)));
	float facing = dot(n, VIEW);
	if (facing < 0.02) {                     // weiche Normale am Umriss, die schon wegzeigt: bis zur Kante zurückdrehen
		n = normalize(n + VIEW * (0.02 - facing));
	}
	NORMAL = n;
	vec3 lack = v_tint;
	if (folie_feld.w > 0.0) {
		vec3 dn = abs(normalize(cross(dFdx(v_teil), dFdy(v_teil)) + vec3(1e-9)));
		vec2 tuer = vec2(-(v_teil.z - folie_feld.x) * sign(v_teil.x), folie_feld.y - v_teil.y) / folie_feld.zw;
		vec2 haube = vec2(-v_teil.x, folie_haube.x - v_teil.z) / max(folie_haube.y, 0.01);
		vec4 f_tuer = textureGrad(folie, vec2(0.5, 0.25) + tuer * vec2(0.5, 0.25), dFdx(tuer) * vec2(0.5, 0.25), dFdy(tuer) * vec2(0.5, 0.25));
		vec4 f_haube = textureGrad(folie, vec2(0.125, 0.75) + haube * vec2(0.125, 0.25), dFdx(haube) * vec2(0.125, 0.25), dFdy(haube) * vec2(0.125, 0.25));
		float an_tuer = step(max(abs(tuer.x), abs(tuer.y)), 0.985) * step(0.6, dn.x);
		float an_haube = step(max(abs(haube.x), abs(haube.y)), 0.985) * step(0.7, dn.y) * step(folie_haube.z, v_teil.y);
		lack = mix(lack, f_tuer.rgb, f_tuer.a * an_tuer);
		lack = mix(lack, f_haube.rgb, f_haube.a * an_haube);
	}
	ALBEDO = lack * COLOR.rgb;
	METALLIC = 0.25;
	ROUGHNESS = 0.3;
	SPECULAR = 0.6;
	CLEARCOAT = 0.4;
	CLEARCOAT_ROUGHNESS = 0.08;
	float probe = probe_maske();
	if (probe > 0.002) {
		// Klarlack: Himmel und Häuserzeile spiegeln sich, flach gesehen stärker; Straßenstaub an den Schwellern
		vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
		float f = schlick(0.06, dot(NORMAL, VIEW));
		EMISSION = stadt_spiegel(r) * f * 0.9 * probe * COLOR.r;
		float staub = (1.0 - smoothstep(0.2, 0.75, v_world.y)) * (0.35 + 0.5 * vnoise(v_world.xz * 3.0 + v_world.y * 5.0));
		ALBEDO = mix(ALBEDO, vec3(0.16, 0.145, 0.125), staub * 0.55 * probe);
		METALLIC = mix(0.25, 0.4 * (1.0 - staub), probe);
		ROUGHNESS = mix(0.3, mix(0.28, 0.75, staub), probe);
		CLEARCOAT = mix(0.4, 0.8 * (1.0 - staub), probe);
	}
}

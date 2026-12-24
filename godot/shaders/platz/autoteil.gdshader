// Kleinteile der feinen Autos am Vorzeige-Platz: Felge, Chrom, Reflektor, Klavierlack, Lichtleiter. Farbe aus der Vertex-Farbe, Verdeckung aus UV2.x.
shader_type spatial;
render_mode cull_back;

#include "../common.gdshaderinc"
#include "../material.gdshaderinc"
#include "../tropfen.gdshaderinc"
#include "../platz.gdshaderinc"
#include "lack.gdshaderinc"
#include "teile.gdshaderinc"

uniform float metall = 0.0;
uniform float rau = 0.3;
uniform float glanz = 0.5;           // SPECULAR
uniform float spiegel = 0.5;         // wie viel von der Häuserzeile sich spiegelt
uniform float linse = 0.0;           // klarer Kunststoff: Kante hell, Mitte tief
instance uniform vec3 lampen : instance_index(4) = vec3(0.0);     // Scheinwerfer links, rechts, Rücklicht
uniform float lampe = 0.0;           // 1 leuchtet vorn, 2 hinten
uniform float staubig = 0.0;         // Bremsstaub auf der Felge
varying vec3 v_teil;

void vertex() {
	v_teil = VERTEX;
	if (teil_weg(UV2.y)) {
		VERTEX = vec3(0.0);
	} else if (kaputt > 0.5) {
		VERTEX = verbeult(VERTEX);
	}
}

void fragment() {
	float frei = UV2.x;
	float fleck = vnoise(v_teil.zy * 26.0) * 0.6 + vnoise(v_teil.zy * 90.0 + v_teil.x * 60.0) * 0.4;
	float staub = staubig * clamp((1.0 - frei) * 1.1 + 0.22 * fleck, 0.0, 1.0);
	vec3 farbe = mix(COLOR.rgb, vec3(0.055, 0.047, 0.040), staub);
	farbe *= mix(1.0, 0.30 + 0.85 * pow(clamp(1.0 - abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.5), linse);
	ALBEDO = farbe;
	METALLIC = metall * (1.0 - staub * 0.8);
	ROUGHNESS = clamp(rau + 0.10 * (fleck - 0.5) * rau + staub * 0.5, 0.02, 1.0);
	SPECULAR = glanz;
	AO = frei;
	AO_LIGHT_AFFECT = 0.3;
	vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
	float f = schlick(0.04, abs(dot(NORMAL, VIEW)));
	EMISSION = auto_spiegel(r, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, clamp(rau * 2.0, 0.0, 1.0)) * mix(vec3(f), farbe * 0.8, metall) * spiegel * (1.0 - staub) * frei * frei;
	if (lampe > 0.5) {
		EMISSION += lampe < 1.5 ? vec3(1.0, 0.86, 0.66) * COLOR.rgb * (v_teil.x < 0.0 ? lampen.x : lampen.y) : vec3(1.0, 0.03, 0.02) * lampen.z;
	}
}

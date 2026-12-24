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
// Seitenstreifen der Einsatzwagen im feinen Netz (Auftrag 68, `AutoFein`): Mitte y, halbe Höhe, halbe Länge, w > 0 an
uniform vec4 streifen = vec4(0.0);
uniform vec3 streifen_farbe : source_color = vec3(0.1, 0.22, 0.62);
varying float v_flanke;
// Schmutz (0 frisch gewaschen bis 1): fahrende Autos je Instanz (`scripts/details/car_weather.gd`), geparkte fest aus ihrem Ort (Auftrag 67)
instance uniform float schmutz : instance_index(0) = 0.35;
varying flat float v_schmutz;
varying vec3 v_tint;
varying vec3 v_world;
varying vec3 v_teil;
varying float v_frei;                     // gerechnete Verdeckung der feinen Modelle (UV2.x), sonst 1
varying flat float v_sorte;               // Vorzeige-Platz: 0 Unilack, 1 Metallic

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "tropfen.gdshaderinc"
#include "platz.gdshaderinc"
#include "platz/lack.gdshaderinc"
#include "platz/teile.gdshaderinc"

void vertex() {
	v_tint = tint;
	v_teil = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_schmutz = schmutz;
	v_frei = UV2.x > 0.002 ? UV2.x : 1.0;
	if (dot(INSTANCE_CUSTOM.rgb, INSTANCE_CUSTOM.rgb) > 0.0001) {
		v_tint = INSTANCE_CUSTOM.rgb;
		float z = hash21(floor(MODEL_MATRIX[3].xz * 4.0));
		v_schmutz = 0.12 + 0.75 * z * z;
	}
	v_sorte = lack_sorte(v_tint);
	v_flanke = abs(NORMAL.x) * step(0.4, abs(VERTEX.x));
	if (teil_weg(UV2.y)) {
		VERTEX = vec3(0.0);
	} else if (kaputt > 0.5) {                // feines Netz: Beulen rechnet der Shader, das Blech knittert dort wie beim alten
		vec3 neu = verbeult(VERTEX);
		COLOR.a = 1.0 - min(distance(neu, VERTEX) / 0.07, 1.0);
		VERTEX = neu;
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
	vec3 netz = vec3(0.0);
	if (wetter_nass > 0.02) {
		netz = nasses_blech(v_teil, normalize((inverse(VIEW_MATRIX * MODEL_MATRIX) * vec4(n, 0.0)).xyz), -VERTEX.z, TIME);
		n = normalize(n + (VIEW_MATRIX * MODEL_MATRIX * vec4(netz, 0.0)).xyz);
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
	if (streifen.w > 0.0) {
		lack = mix(lack, streifen_farbe, step(abs(v_teil.y - streifen.x), streifen.y) * step(abs(v_teil.z), streifen.z) * step(0.3, v_flanke));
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
		float fleck = 0.35 + 0.5 * vnoise(v_world.xz * 3.0 + v_world.y * 5.0);
		float staub = (1.0 - smoothstep(0.2, 0.62 + 0.4 * v_schmutz, v_world.y)) * fleck * clamp(v_schmutz * 2.86, 0.0, 1.7);
		// stark verschmutzt: ein Schleier überall und Spritzer an den Flanken, Regen macht ihn dunkler und dünner
		float spritzer = smoothstep(0.62, 0.72, vnoise(v_teil.zy * vec2(26.0, 34.0))) * (1.0 - smoothstep(0.35, 1.15, v_world.y));
		staub = clamp(staub + max(v_schmutz - 0.4, 0.0) * (0.55 * fleck + 0.9 * spritzer), 0.0, 1.0) * (1.0 - 0.45 * wetter_nass);
		ALBEDO = mix(ALBEDO, vec3(0.16, 0.145, 0.125) * (1.0 - 0.4 * wetter_nass), staub * 0.55 * probe);
		METALLIC = mix(0.25, 0.4 * (1.0 - staub), probe);
		ROUGHNESS = mix(0.3, mix(mix(0.28, 0.16, wetter_nass), 0.75, staub * (1.0 - 0.7 * wetter_nass)), probe);
		CLEARCOAT = mix(0.4, 0.8 * (1.0 - staub), probe);
	}
	if (platz_an > 0.5) {
		platz_lack(lack * COLOR.rgb, v_sorte, v_frei, v_teil, v_world, v_schmutz, COLOR.a, n, VIEW, INV_VIEW_MATRIX, VIEW_MATRIX * MODEL_MATRIX, -VERTEX.z,
				ALBEDO, METALLIC, ROUGHNESS, SPECULAR, CLEARCOAT, CLEARCOAT_ROUGHNESS, EMISSION, NORMAL, AO);
		// Lippen und Kanten, die schmaler als ein Bildpunkt sind, glänzten sonst als einzelne helle Punkte
		float eng = clamp(length(fwidth(n)) - 0.12, 0.0, 1.0);
		CLEARCOAT_ROUGHNESS = max(CLEARCOAT_ROUGHNESS, min(eng * 1.4, 0.75));
		CLEARCOAT *= 1.0 - 0.8 * smoothstep(0.1, 0.7, eng);
		ROUGHNESS = max(ROUGHNESS, min(eng * 1.6, 0.9));
		AO_LIGHT_AFFECT = 0.25;
	}
}

// Dunkle Kunststoffteile der Autos wie bisher (Farbe aus der Vertex-Farbe), dazu die Wischer (Auftrag 67): Ecken mit UV2.x = 1 oder 2 gehören zu
// einem Wischblatt und drehen sich mit der Uhr in der Ebene der Frontscheibe.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "wischer.gdshaderinc"
#include "platz.gdshaderinc"
#include "platz/teile.gdshaderinc"

varying vec3 v_teil;
varying float v_frei;

void vertex() {
	v_teil = VERTEX;
	v_frei = UV2.x > 0.002 && UV2.x < 1.0 ? UV2.x : 1.0;          // ab 1 zählt UV2.x die Wischer
	if (UV2.x > 0.5 && dot(INSTANCE_CUSTOM.rgb, INSTANCE_CUSTOM.rgb) < 0.0001 && wischen > 0.5) {
		float a = wisch_lage() * w_weit;
		vec3 q = VERTEX - w_mitte;
		float x0 = q.x;
		vec2 dreh = vec2(UV2.x < 1.5 ? w_dreh.x : w_dreh.y, w_unten);
		vec2 p = vec2(q.x, dot(q, w_v)) - dreh;
		float ab = dot(q, w_n);
		float c = cos(-a);
		float s = sin(-a);
		p = vec2(c * p.x - s * p.y, s * p.x + c * p.y) + dreh;
		VERTEX = w_mitte + vec3(p.x, 0.0, 0.0) + w_v * p.y + w_n * (ab - w_bauch * (p.x * p.x - x0 * x0));
		vec2 m = vec2(NORMAL.x, dot(NORMAL, w_v));
		float o = dot(NORMAL, w_n);
		m = vec2(c * m.x - s * m.y, s * m.x + c * m.y);
		NORMAL = normalize(vec3(m.x, 0.0, 0.0) + w_v * m.y + w_n * o);
	}
	if (teile <= -100.0 ? UV2.x < 1.0 : teil_weg(UV2.y)) {          // -100: altes Netz unter dem feinen, nur seine Wischer
		VERTEX = vec3(0.0);
	} else if (kaputt > 0.5) {
		VERTEX = verbeult(VERTEX);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.6;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	if (platz_an > 0.5) {
		// genarbter Kunststoff: matt mit Streiflicht, unten staubig
		float korn = vnoise(v_teil.xy * 900.0 + v_teil.z * 700.0) * 0.5 + vnoise(v_teil.zy * 340.0) * 0.5;
		float staub = (1.0 - smoothstep(0.12, 0.45, v_teil.y)) * (0.4 + 0.6 * vnoise(v_teil.xz * 9.0 + v_teil.y * 14.0));
		ALBEDO = mix(COLOR.rgb * (0.85 + 0.3 * korn), vec3(0.10, 0.092, 0.080), staub * 0.30 * step(0.003, COLOR.r));
		ROUGHNESS = 0.62 + 0.16 * korn;
		SPECULAR = 0.42;
		AO = v_frei;
		AO_LIGHT_AFFECT = 0.35;
	}
}

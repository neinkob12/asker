// Reifen am Vorzeige-Platz: UV in Metern (x Umfang, y quer ab der Mitte der Lauffläche), Farbe.r = 0 Lauffläche bis 1 Wulst.
// Längsrillen, Querrillen an den Schultern, Lamellen; auf der Flanke umlaufende Rippen und ein Feld wie eingeprägte Schrift (nicht lesbar).
shader_type spatial;
render_mode cull_back;

#include "../common.gdshaderinc"
#include "../material.gdshaderinc"
#include "teile.gdshaderinc"

uniform float breite = 0.10;         // halbe Laufflächenbreite (m)
varying float v_flanke;
varying vec3 v_teil;

void vertex() {
	v_flanke = COLOR.r;
	v_teil = VERTEX;
	if (teil_weg(UV2.y)) {
		VERTEX = vec3(0.0);
	}
}

float hoehe(vec2 q, float flanke, float fein, out float rille) {
	rille = 0.0;
	float y = abs(q.y);
	if (y < breite * 1.02) {
		float a = smoothstep(0.0050, 0.0035, abs(y - breite * 0.22));
		float b = smoothstep(0.0050, 0.0035, abs(y - breite * 0.62));
		float u = q.x + y * 0.35 * sign(q.y);
		float quer = smoothstep(0.0024, 0.0014, abs(fract(u / 0.030) - 0.5) * 0.030) * smoothstep(breite * 0.62, breite * 0.70, y);
		float lam = smoothstep(0.0012, 0.0006, abs(fract(u / 0.012) - 0.5) * 0.012) * step(y, breite * 0.60) * step(breite * 0.26, y) * 0.5;
		rille = max(max(a, b), max(quer, lam));
		return -rille;
	}
	float h = 0.0;
	h += smoothstep(0.30, 0.31, flanke) * smoothstep(0.36, 0.35, flanke) * 0.5;
	h += smoothstep(0.90, 0.91, flanke) * 0.6;
	h += 0.16 * sin(flanke * 150.0) * fein * smoothstep(0.62, 0.66, flanke) * smoothstep(0.88, 0.84, flanke);
	// eingeprägte Zeichen: Blöcke in zwei Bögen
	float bogen = fract(q.x / 1.04);
	float feld = step(0.12, bogen) * step(bogen, 0.34) + step(0.62, bogen) * step(bogen, 0.80);
	vec2 z = vec2(q.x / 0.020, (flanke - 0.42) / 0.15);
	float zeichen = step(0.0, z.y) * step(z.y, 1.0) * step(0.18, fract(z.x)) * (1.0 - step(0.55, fract(z.y * 1.5 + hash11(floor(z.x)) * 0.8)) * step(0.45, fract(z.x)));
	h += zeichen * feld * 0.55;
	return h;
}

void fragment() {
	float rille;
	float r0;
	float r1;
	float e = 0.0006;
	float fein = 1.0 - smoothstep(0.004, 0.02, fwidth(v_flanke));
	float h = hoehe(UV, v_flanke, fein, rille);
	vec2 px = fwidth(UV);
	float nah = 1.0 - smoothstep(0.0012, 0.0060, max(px.x, px.y));
	float hu = hoehe(UV + vec2(e, 0.0), v_flanke, fein, r0) - h;
	float hv = hoehe(UV + vec2(0.0, e), v_flanke + e / 0.075, fein, r1) - h;
	NORMAL = mat_kippen(NORMAL, VERTEX, UV, vec2(-hu, -hv) * 0.55 * nah);
	float staub = vnoise(UV * vec2(9.0, 24.0)) * 0.6 + vnoise(UV * 70.0) * 0.4;
	float lauf = 1.0 - smoothstep(0.02, 0.12, v_flanke);
	vec3 gummi = mix(vec3(0.021, 0.021, 0.022), vec3(0.050, 0.048, 0.045), clamp(staub * 0.45 + lauf * 0.45, 0.0, 1.0));
	ALBEDO = mix(gummi, vec3(0.008), rille * 0.85 * (nah * 0.7 + 0.3));
	ROUGHNESS = mix(0.72, 0.92, staub);
	SPECULAR = 0.35;
	AO = UV2.x;
	AO_LIGHT_AFFECT = 0.3;
}

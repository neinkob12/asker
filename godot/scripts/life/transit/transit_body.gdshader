shader_type spatial;
// Bahn und Bus (Auftrag 56): eine Fläche für außen, innen und alle Lampen. Die Farbe steht je Ecke, Alpha sagt, was leuchtet:
// 0 außen · 0,3 innen (mattes Eigenlicht, nachts stärker) · 0,5 Innenlampe · 0,6 Scheinwerfer · 0,7 Rücklicht · 0,8 Türlicht · 0,9 Bremslicht
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/common.gdshaderinc"
#include "res://shaders/material.gdshaderinc"
#include "res://shaders/tropfen.gdshaderinc"
#include "res://shaders/platz.gdshaderinc"
#include "res://shaders/platz/lack.gdshaderinc"

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float bend_half = 0.0;                    // Faltenbalg: halbe Länge in m (0 = kein Balg)
instance uniform float head = 0.0;
instance uniform float rear = 0.0;
instance uniform float brake = 0.0;
instance uniform float door = 0.0;
instance uniform float kink = 0.0;                // Knick am Gelenk in rad
instance uniform float wrap = 0.0;                // 1 = Vollwerbung: weinrot mit gelben Streifen statt weiß

varying float code;
varying float height;
varying vec3 v_teil;                              // Punkt im Wagen, für Schmutz und Blech am Vorzeige-Platz

void vertex() {
	code = COLOR.a;
	height = VERTEX.y;
	v_teil = VERTEX;
	if (bend_half > 0.0) {
		float a = kink * 0.5 * VERTEX.z / bend_half;
		VERTEX = vec3(cos(a) * VERTEX.x, VERTEX.y, VERTEX.z - sin(a) * VERTEX.x);
	}
}

float is(float v) {
	return step(abs(code - v), 0.045);
}

void fragment() {
	vec3 c = COLOR.rgb;
	float inside = is(0.3);
	float white = wrap * is(0.0) * step(0.6, min(c.r, min(c.g, c.b)));
	float stripe = max(step(0.30, height) * step(height, 0.42), step(2.44, height) * step(height, 2.54));
	c = mix(c, mix(vec3(0.085, 0.006, 0.022), vec3(0.78, 0.50, 0.03), stripe), white);
	ALBEDO = c;
	ROUGHNESS = mix(0.38, 0.8, max(inside, is(0.5)));
	SPECULAR = mix(0.5, 0.25, inside);
	EMISSION = c * (inside * mix(0.13, 0.34, night)
		+ is(0.5) * mix(0.55, 1.5, night)
		+ is(0.6) * head * mix(0.9, 3.0, night)
		+ is(0.7) * rear * mix(0.7, 2.2, night)
		+ is(0.8) * door * 3.0
		+ is(0.9) * brake * 2.6);
	if (platz_an > 0.5 && is(0.0) > 0.5) {
		// Außenhaut: Lack mit Klarlack auf leicht welligem Blech, unten Straßenstaub, Schlieren von oben, Bremsstaub über den Drehgestellen.
		// Fast schwarze Flächen sind Gummi, Rahmen und Dachgerät: matt.
		vec3 n = NORMAL;
		float hell = max(c.r, max(c.g, c.b));
		float lack = smoothstep(0.10, 0.22, hell);
		vec3 hoch = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
		float nah = 1.0 - smoothstep(6.0, 24.0, -VERTEX.z);
		vec3 blech = vec3(0.0, vnoise(v_teil.zy * vec2(1.3, 2.1)) - 0.5, vnoise(v_teil.zy * vec2(1.7, 1.1) + 9.0) - 0.5) * 0.020 * nah;
		float schliere = vnoise(vec2(v_teil.z * 34.0 + v_teil.x * 20.0, height * 0.9)) * vnoise(vec2(v_teil.z * 7.0, height * 2.3 + 5.0));
		float unten = 1.0 - smoothstep(0.25, 1.05, height);
		float fleck = vnoise(v_teil.zy * 5.0 + v_teil.x * 3.0) * 0.6 + vnoise(v_teil.zy * 23.0) * 0.4;
		float dach = smoothstep(0.55, 0.95, hoch.y) * step(2.2, height);
		float staub = clamp(unten * (0.22 + 0.55 * fleck) + 0.30 * schliere * (1.0 - unten) * lack + dach * (0.35 + 0.3 * fleck), 0.0, 1.0) * (1.0 - 0.6 * wetter_nass);
		vec3 grund = c * mix(1.0, 0.84, smoothstep(0.45, 0.85, min(c.r, min(c.g, c.b))));
		ALBEDO = mix(grund, vec3(0.105, 0.092, 0.078), staub * 0.62);
		ROUGHNESS = mix(0.78, mix(0.42, 0.85, staub), lack);
		SPECULAR = mix(0.32, 0.5, lack);
		CLEARCOAT = lack * (1.0 - 0.85 * staub);
		CLEARCOAT_ROUGHNESS = 0.05 + 0.2 * staub;
		vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, normalize(n + (VIEW_MATRIX * vec4(blech, 0.0)).xyz)), 0.0)).xyz);
		EMISSION = auto_spiegel(r, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.15 + 0.4 * staub) * schlick(0.04, abs(dot(n, VIEW))) * lack * (1.0 - 0.8 * staub);
		// unter dem Wagen und in tiefen Fugen kommt kaum Licht an
		AO = mix(0.45, 1.0, smoothstep(0.10, 0.60, height));
		AO_LIGHT_AFFECT = 0.3;
	}
}

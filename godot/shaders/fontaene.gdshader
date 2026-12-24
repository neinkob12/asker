// Wasser aus einem abgerissenen Hydranten (Auftrag 67, scripts/details/street_power.gd). Ein Netz aus Vierecken; jedes ist ein Tropfen oder ein
// Schwall und rechnet seine Bahn hier selbst (Wurf nach oben, Schwerkraft, Wind), das Spiel setzt nur `druck`.
//   UV = Ecke des Vierecks, UV2 = zwei Zufallszahlen, COLOR.rg = zwei weitere, COLOR.b = Art (0 Strahl, 0.5 Tropfen, 1 Nebel)
shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never, specular_disabled, diffuse_lambert_wrap;

#include "common.gdshaderinc"

uniform float druck : hint_range(0.0, 1.0) = 1.0;
uniform vec2 wind = vec2(0.0);
uniform float hoehe = 5.2;
global uniform float probe_nacht;
global uniform vec3 probe_horizont;

varying float v_art;
varying float v_alter;
varying float v_zufall;

void vertex() {
	float art = COLOR.b;
	vec2 z = UV2;
	float v0 = sqrt(2.0 * 9.8 * hoehe * max(druck, 0.02));
	float dauer;
	vec3 v;
	float w = z.x * TAU;
	if (art < 0.25) {
		v = vec3(cos(w), 0.0, sin(w)) * 0.35 * COLOR.r + vec3(0.0, v0 * (0.82 + 0.2 * z.y), 0.0);
		dauer = v.y / 9.8 * 1.25;
	} else if (art < 0.75) {
		float aus = 0.12 + 1.5 * COLOR.r * COLOR.r;
		v = vec3(cos(w) * aus, v0 * (1.02 - 0.42 * z.y * z.y), sin(w) * aus);
		dauer = v.y / 9.8 * 2.02;
	} else {
		v = vec3(cos(w) * 0.9, v0 * 0.62, sin(w) * 0.9);
		dauer = 1.9;
	}
	float t = fract(TIME / dauer + COLOR.g);
	float s = t * dauer;
	vec3 p = v * s + vec3(wind.x, 0.0, wind.y) * s * s * (art > 0.75 ? 0.9 : 0.35);
	p.y -= 4.9 * s * s * (art > 0.75 ? 0.55 : 1.0);
	p.y = max(p.y, 0.02);
	vec3 geschw = v + vec3(wind.x, -9.8 * s, wind.y);
	vec3 mitte = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	vec3 blick = normalize(CAMERA_POSITION_WORLD - mitte);
	vec3 hoch = normalize(geschw + vec3(0.0, 0.001, 0.0));
	vec3 quer = normalize(cross(hoch, blick));
	vec2 gr;
	if (art < 0.25) {
		gr = vec2(0.075 + 0.11 * t, 0.42) * (0.7 + 0.6 * z.y);
	} else if (art < 0.75) {
		gr = vec2(0.007 + 0.009 * COLOR.r, 0.016 + 0.0065 * length(geschw)) * (0.7 + 0.7 * z.y);
	} else {
		hoch = vec3(0.0, 1.0, 0.0);
		quer = normalize(cross(hoch, blick));
		gr = vec2(0.45 + 0.9 * t);
	}
	gr *= smoothstep(0.0, 0.12, druck);
	vec3 ort = mitte + quer * (UV.x - 0.5) * gr.x * 2.0 + hoch * (UV.y - 0.5) * gr.y * 2.0;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(ort, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
	v_art = art;
	v_alter = t;
	v_zufall = z.y;
}

void fragment() {
	vec2 q = UV - 0.5;
	float rund = 1.0 - smoothstep(0.25, 0.5, length(q));
	vec3 hell = mix(probe_horizont * 0.55 + vec3(0.42, 0.47, 0.5), vec3(0.14, 0.16, 0.2), probe_nacht);
	ALBEDO = hell;
	float a;
	if (v_art < 0.25) {
		float faser = 0.55 + 0.45 * vnoise(vec2(UV.x * 7.0 + v_zufall * 30.0, UV.y * 2.5 - TIME * 9.0));
		a = rund * faser * 0.62 * (1.0 - v_alter * 0.55);
	} else if (v_art < 0.75) {
		a = rund * 0.8;
	} else {
		a = rund * rund * 0.11 * smoothstep(0.0, 0.2, v_alter) * (1.0 - v_alter);
	}
	ROUGHNESS = 0.2;
	ALPHA = clamp(a, 0.0, 1.0);
}

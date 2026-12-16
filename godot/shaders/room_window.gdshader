// Fensterscheibe der Schaufensterwand: Blick auf die Straße. Tag: heller Himmel und Häuser gegenüber; Nacht: dunkelblau mit
// beleuchteten Fenstern und dem Schimmer einer Laterne. Leuchtet von selbst (kein Licht nötig), `daylight` 0 Nacht bis 1 Tag.
shader_type spatial;
render_mode cull_back, unshaded;

#include "common.gdshaderinc"

uniform float daylight : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 1.0;

void fragment() {
	vec2 uv = UV;
	float y = 1.0 - uv.y;        // 0 unten, 1 oben
	// Himmel
	vec3 sky_day = mix(vec3(0.82, 0.86, 0.88), vec3(0.5, 0.68, 0.9), smoothstep(0.3, 1.0, y));
	vec3 sky_night = mix(vec3(0.07, 0.09, 0.15), vec3(0.015, 0.02, 0.05), smoothstep(0.2, 1.0, y));
	vec3 col = mix(sky_night, sky_day, daylight);
	// Häuser gegenüber: Streifen mit zufälliger Höhe
	float bx = floor(uv.x * 7.0 + seed * 3.0);
	float bh = 0.35 + 0.35 * hash11(bx * 1.37 + seed);
	float in_house = step(y, bh);
	vec3 wall_day = mix(vec3(0.62, 0.55, 0.47), vec3(0.45, 0.4, 0.36), hash11(bx + 9.0));
	vec3 wall_night = vec3(0.03, 0.035, 0.055);
	vec3 house = mix(wall_night, wall_day, daylight);
	// Fenster im Haus: Raster
	vec2 g = vec2(uv.x * 7.0 * 4.0 + seed * 12.0, y * 9.0);
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float win = step(0.2, f.x) * step(f.x, 0.75) * step(0.25, f.y) * step(f.y, 0.8);
	float lit = step(0.55, hash21(cell + seed));
	vec3 win_day = vec3(0.4, 0.5, 0.6);
	vec3 win_night = mix(vec3(0.05, 0.06, 0.09), vec3(1.0, 0.78, 0.4), lit);
	house = mix(house, mix(win_night, win_day, daylight), win * step(0.06, y));
	col = mix(col, house, in_house);
	// Straße unten, dunkel
	float street = 1.0 - smoothstep(0.0, 0.13, y);
	col = mix(col, mix(vec3(0.03, 0.03, 0.04), vec3(0.45, 0.45, 0.46), daylight), street);
	// Laternenschimmer nachts
	vec2 lp = uv - vec2(0.78, 0.35);
	float glow = exp(-dot(lp, lp) * 22.0);
	col += (1.0 - daylight) * glow * vec3(1.0, 0.62, 0.28) * 0.55;
	// leichte Spiegelung: hellerer Streifen schräg über die Scheibe
	float streak = smoothstep(0.0, 0.05, 0.12 - abs(uv.x - uv.y * 0.6 - 0.25));
	col += streak * 0.05;
	// alle Farben oben sind sRGB-Werte, unshaded schreibt linear
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}

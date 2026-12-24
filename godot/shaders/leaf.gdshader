// Laub (Auftrag 59): Die Normale kommt aus dem Modell und zeigt von der Mitte der Krone weg, auch auf der Rückseite eines Blatts. So
// bleibt die Krone rund, obwohl sie aus einzelnen Blättern besteht.
shader_type spatial;
render_mode cull_disabled;

uniform float core = 1.0;                  // 1 = Kern der Krone (Ecken mit Alpha 1) bekommt ein gemaltes Laubmuster, 0 = einzelne Blätter

uniform sampler2D blatt : source_color, filter_linear_mipmap, repeat_disable;    // Auftrag 67: Blattadern (Büsche, Hecken)
uniform float mit_blatt = 0.0;
uniform vec2 wiegen = vec2(1.2, 7.0);      // zwischen diesen Höhen nimmt das Wiegen zu
global uniform vec3 wind;

varying vec3 v_world;
varying vec3 v_out;

#include "common.gdshaderinc"

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_out = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;           // eigene Normale: Die eingebaute dreht Godot auf Rückseiten um
	float reach = smoothstep(wiegen.x, wiegen.y, VERTEX.y);       // unten steht alles still
	float boe = wind.z * smoothstep(0.3, 0.85, vnoise((v_world.xz - wind.xy * TIME * 4.6) * 0.13));
	VERTEX.xz += (transpose(mat3(MODEL_MATRIX)) * vec3(wind.x, 0.0, wind.y)).xz * boe * 0.22 * reach;
	VERTEX.xz += vec2(sin(TIME * 1.1 + v_world.x * 0.7 + v_world.z * 0.4), cos(TIME * 0.9 + v_world.z * 0.8 + v_world.y * 0.5)) * (0.03 + 0.09 * boe) * reach;
}

void fragment() {
	vec3 n = normalize(v_out + vec3(0.0, 0.0, 1e-9));
	vec3 tone = COLOR.rgb;
	if (core * COLOR.a > 0.5) {
		// Laubmuster: Flecken aus zwei Rauschlagen, dunkle Lücken und helle Blattspitzen, mit gekippter Normale
		vec3 on = abs((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
		vec2 q = on.y > 0.6 ? v_world.xz : (on.x > on.z ? v_world.zy : v_world.xy);
		float a = vnoise(q * 7.0) * 0.6 + vnoise(q * 15.0 + 3.7) * 0.4;
		float e = 1.0 - smoothstep(25.0, 90.0, -VERTEX.z);
		tone *= mix(0.86, 0.34 + 1.05 * smoothstep(0.3, 0.72, a), 0.25 + 0.75 * e);
		n = normalize(n + (VIEW_MATRIX * vec4(vnoise(q * 9.0 + 11.0) - 0.5, a - 0.5, vnoise(q * 9.0 + 29.0) - 0.5, 0.0)).xyz * 1.1 * e);
	}
	if (mit_blatt * (1.0 - COLOR.a) > 0.5) {
		tone *= mix(vec3(1.0), texture(blatt, UV).rgb * 2.0, 1.0 - smoothstep(12.0, 35.0, -VERTEX.z));
	}
	float near = 1.0 - smoothstep(10.0, 40.0, -VERTEX.z);
	float spots = vnoise(v_world.xz * 5.0 + v_world.y * 3.7);
	ALBEDO = tone * mix(1.0, 0.82 + 0.36 * spots, near);
	float facing = dot(n, VIEW);
	NORMAL = facing < 0.05 ? normalize(n + VIEW * (0.05 - facing)) : n;
	ROUGHNESS = 0.72;
	SPECULAR = 0.3;
	BACKLIGHT = tone * 0.3;
}

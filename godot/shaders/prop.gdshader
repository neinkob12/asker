// Gegenstände mit echten Rundungen (Auftrag 59): nimmt die Normalen des Modells (weich, mit harten Kanten, wo sie hingehören) statt der
// Bildschirm-Ableitung aus flat.gdshader. Dazu Abrieb an den Kanten, Staub am Boden und eine leise Fleckigkeit, alles gerechnet.
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float use_vertex_color = 1.0;
uniform float dirt : hint_range(0.0, 1.0) = 0.5;
uniform float stoff = -1.0;                // Feld der Materialkarte wie in flat.gdshader, -1 = keins
uniform float stoff_size = 1.5;
uniform float upright = 0.0;               // 1 = Maserung senkrecht bzw. längs z
uniform float grain = 0.0;                 // 1 = Holz: Maserung längs der langen Achse (nur, wo keine Karte liegt)

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "platz.gdshaderinc"
#include "platz/strasse_mat.gdshaderinc"

varying vec3 v_obj;
varying vec3 v_nrm;
varying vec3 v_world;

void vertex() {
	v_obj = VERTEX;
	v_nrm = NORMAL;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL + vec3(0.0, 0.0, 1e-9));
	NORMAL = dot(n, VIEW) < -0.35 ? -n : n;          // nur echte Rückseiten drehen, am Umriss darf die Normale leicht wegzeigen
	vec3 c = albedo.rgb;
	if (use_vertex_color > 0.5) {
		c *= COLOR.rgb;
	}
	vec3 on = abs(v_nrm);
	vec2 q = on.y > 0.6 ? v_obj.xz : (on.x > on.z ? v_obj.zy : v_obj.xy);
	if (upright > 0.5) {
		q = q.yx;
	}
	float rough = roughness;
	float probe = stoff > -0.5 ? probe_maske() : 0.0;
	float near = 1.0 - smoothstep(6.0, 22.0, -VERTEX.z);       // Feinheiten nur aus der Nähe, sonst flimmern sie
	if (near > 0.0) {
		if (grain > 0.5 && probe < 0.5) {
			float w = vnoise(vec2(q.x * 3.0, q.y * 90.0)) * 0.6 + vnoise(vec2(q.x * 9.0 + 7.0, q.y * 220.0)) * 0.4;
			c *= mix(1.0, 0.72 + 0.5 * w, near);
			rough += (w - 0.5) * 0.15 * near;
		}
		float spots = vnoise(q * 14.0 + v_world.xz * 0.37) * 0.6 + vnoise(q * 43.0) * 0.4;
		c *= mix(1.0, 0.90 + 0.18 * spots, near * dirt);
		rough = clamp(rough + (spots - 0.5) * 0.28 * near * dirt, 0.05, 1.0);
	}
	// Staub und Spritzwasser am Boden, Staub auf waagerechten Flächen
	float low = (1.0 - smoothstep(0.02, 0.32, v_obj.y)) * (0.45 + 0.55 * vnoise(v_world.xz * 7.0 + v_obj.y * 9.0));
	float top = smoothstep(0.75, 1.0, v_nrm.y) * 0.18;
	c = mix(c, vec3(0.105, 0.095, 0.08), clamp(low * 0.6 + top, 0.0, 1.0) * dirt * 0.75);
	rough = mix(rough, 0.92, clamp(low * 0.7 + top, 0.0, 1.0) * dirt);
	if (probe > 0.002) {
		vec3 k = mat_farbe(vec2(q.x, -q.y) / stoff_size, stoff);
		vec3 s = mat_flaeche(vec2(q.x, -q.y) / stoff_size, stoff);
		c *= mix(vec3(1.0), k, probe);
		rough = mix(rough, s.z, probe);
		if (probe_guete > 1) {
			NORMAL = mat_kippen(NORMAL, VERTEX, q, s.xy * probe);
		}
	}
	float neu = near > 0.0 ? platz_maske(v_world) : 0.0;
	float metall = metallic;
	if (neu > 0.002) {
		// Vorzeige-Platz (Auftrag 68): Wetter und Hände. Regenläufe, abgeplatzter Lack mit Rost, Kratzer, stumpfer Lack; Stein und Holz bekommen Fleisch
		vec3 a = c;
		float r = rough;
		float hoch = 1.0 - smoothstep(0.5, 0.8, on.y);
		vec2 w = q + v_world.xz * 0.31;
		float lauf = vnoise(vec2(w.x * 26.0, w.y * 1.6)) * 0.6 + vnoise(vec2(w.x * 71.0, w.y * 3.0)) * 0.4;
		a *= mix(1.0, 0.62, smoothstep(0.52, 0.85, lauf) * hoch * 0.75 * near);
		vec2 kippe = vec2(0.0);
		if (stoff > -0.5) {
			vec2 dx = dFdx(q) / 0.9;
			vec2 dy = dFdy(q) / 0.9;
			vec4 k = platz_farbe(q / 0.9, P_GRANIT, dx, dy);
			vec4 f = platz_flaeche(q / 0.9, P_GRANIT, dx, dy);
			a *= mix(vec3(1.0), k.rgb, 0.45);
			kippe = f.xy * 0.4;
		} else {
			float platz_n = vnoise(w * 19.0) * 0.55 + vnoise(w * 57.0 + 3.0) * 0.3 + vnoise(w * 140.0) * 0.15;
			float unten = 1.0 - smoothstep(0.0, 0.5, v_obj.y);
			float ab = smoothstep(0.765 - 0.13 * unten, 0.79 - 0.13 * unten, platz_n) * dirt * 1.4;
			vec3 rost = mix(vec3(0.16, 0.065, 0.028), vec3(0.3, 0.125, 0.045), vnoise(w * 90.0));
			a = mix(a, rost, clamp(ab, 0.0, 1.0) * near);
			r = mix(r, 0.93, clamp(ab, 0.0, 1.0));
			metall *= 1.0 - clamp(ab, 0.0, 1.0);
			float rand = smoothstep(0.72 - 0.13 * unten, 0.765 - 0.13 * unten, platz_n) * (1.0 - clamp(ab, 0.0, 1.0));
			a = mix(a, a * vec3(1.35, 1.1, 0.9) + vec3(0.02, 0.008, 0.0), rand * 0.6 * near * dirt);
			// feine Kratzer
			vec2 z = mat2(vec2(0.88, 0.47), vec2(-0.47, 0.88)) * w;
			float kr = smoothstep(0.91, 0.96, vnoise(vec2(z.x * 6.0, z.y * 330.0))) * step(0.5, vnoise(w * 5.0));
			a = mix(a, a * 1.5 + 0.03, kr * 0.5 * near);
			r = clamp(r + (vnoise(w * 33.0) - 0.4) * 0.22, 0.12, 1.0);
			kippe = (vec2(vnoise(w * 47.0), vnoise(w * 47.0 + 11.0)) - 0.5) * 0.10;
		}
		c = mix(c, a, neu);
		rough = mix(rough, r, neu);
		metall = mix(metallic, metall, neu);
		NORMAL = mat_kippen(NORMAL, VERTEX, q, kippe * neu * near);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = metall;
	SPECULAR = 0.42;
}

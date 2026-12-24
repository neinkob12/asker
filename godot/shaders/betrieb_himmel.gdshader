shader_type spatial;
// Ferne Dinge am Himmel (Auftrag 69): kein Dunst der Straße, sondern eigene Farbe je Tageszeit. `art`: 0 Flugzeug und Hubschrauber, 1 Kondensstreifen,
// 2 Vögel (Flügelschlag, Phase in INSTANCE_CUSTOM.x), 3 Ballonhülle.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_opaque;

uniform int art = 0;
uniform vec4 farbe : source_color = vec4(0.8, 0.82, 0.85, 1.0);     // im Licht
uniform vec4 schatten : source_color = vec4(0.4, 0.45, 0.55, 1.0);
uniform vec3 sonne = vec3(0.3, 0.8, 0.2);
uniform float deckung = 1.0;
uniform float flamme = 0.0;
uniform float tempo = 1.0;
uniform int schwarm = 0;                                            // Vögel: 1 Keil (Gänse), 2 Schwarm (Stare); Nummer und Anzahl in INSTANCE_CUSTOM.yz
uniform float zeit = 0.0;

varying vec3 v_n;

float h(float x) { return fract(sin(x * 91.7) * 4375.5); }

void vertex() {
	if (art == 2) {
		float ph = INSTANCE_CUSTOM.x * 6.283;
		float gleit = smoothstep(0.2, 0.5, sin(TIME * 0.7 + ph * 3.0) + 0.6);
		VERTEX.y += abs(VERTEX.x) * (0.75 * sin(TIME * 7.0 * tempo + ph) * gleit + 0.12);
		float i = INSTANCE_CUSTOM.y;
		if (schwarm == 1) {                           // Keil: ein Arm länger, jeder schwingt etwas hinterher
			float arm = mod(i, 3.0) > 0.5 ? 1.0 : -1.0;
			float dritt = floor(i / 3.0);
			float k = arm > 0.0 ? i - dritt : dritt;
			float lag = sin(zeit * 0.8 - k * 0.45 + arm) * 0.35 * sqrt(k);
			float n = -lag * 0.12;
			VERTEX.xy = mat2(vec2(cos(n), sin(n)), vec2(-sin(n), cos(n))) * VERTEX.xy;
			VERTEX += vec3(arm * k * 1.7 + lag, lag * 0.5, k * 1.9);
		} else if (schwarm == 2) {                    // Schwarm aus zusammengehörenden Wellen, jeder schaut in Flugrichtung
			float g = i * 2.39996;
			float r = 3.0 + 9.0 * sqrt(i / max(INSTANCE_CUSTOM.z, 1.0));
			float w = zeit * 1.15 + mod(i, 7.0) * 0.11;
			float q = 0.65 + 0.35 * sin(zeit * 0.6 + g);
			vec3 ort = vec3(cos(g + w * 0.6) * r * 1.6 * q, sin(g * 1.7 + w) * r * 0.45 * (1.3 - q), sin(g + w * 0.6) * r * q);
			vec3 z = -normalize(vec3(-sin(g + w * 0.6), 0.35 * cos(g * 1.7 + w), cos(g + w * 0.6)));
			vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), z));
			mat3 dreh = mat3(x, cross(z, x), z);
			VERTEX = dreh * VERTEX * 0.55 + ort;
			NORMAL = dreh * NORMAL;
		}
	}
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float licht = smoothstep(-0.4, 0.8, dot(normalize(v_n), normalize(sonne)));
	vec3 c = mix(schatten.rgb, farbe.rgb, licht);
	float a = deckung;
	if (art == 1) {                                   // UV.x längs (0 am Flugzeug), UV.y quer
		float q = abs(UV.y * 2.0 - 1.0);
		float alt = UV.x;
		float zwei = mix(smoothstep(0.35, 0.1, abs(q - 0.42)), smoothstep(1.0, 0.1, q), smoothstep(0.0, 0.25, alt));
		float faser = 0.75 + 0.25 * sin(alt * 90.0 + 4.0 * h(floor(alt * 40.0)));
		c = farbe.rgb;
		a *= zwei * faser * smoothstep(0.0, 0.03, alt) * (1.0 - smoothstep(0.35, 1.0, alt)) * 0.75;
	} else if (art == 3) {
		float bahn = step(0.5, fract(UV.x * 8.0));
		c *= mix(vec3(0.93, 0.55, 0.16), vec3(0.1, 0.42, 0.42), bahn) * 1.15;
		c += vec3(1.0, 0.45, 0.12) * flamme * smoothstep(0.75, 0.0, UV.y);
	}
	ALBEDO = c;
	ALPHA = a;
}

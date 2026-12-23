// Der Lack brennt ab (Auftrag 66): liegt als zweite Haut über der Karosserie. Das Feuer frisst sich von `source` nach außen; vor der Front wirft
// der Lack braune Blasen, an der Front glimmt eine Kante, dahinter bleibt schwarzer Ruß, später graue Asche und rostiges Blech.
shader_type spatial;
render_mode depth_draw_never, specular_schlick_ggx;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 source = vec3(0.0);
uniform float reach = 0.0;                                 // so weit ist das Feuer (m)
uniform float hot = 1.0;                                   // 0 = gelöscht, nichts glimmt mehr
varying vec3 at;

void vertex() {
	at = VERTEX;
	VERTEX += NORMAL * 0.006;
}

float grain(vec3 p) {
	return texture(noise, p.xz * 0.55 + p.yy * vec2(0.37, 0.21)).r * 0.6 + texture(noise, p.zy * 1.7 + p.xx * 0.4).r * 0.4;
}

void fragment() {
	float n = grain(at);
	vec3 way = at - source;
	way.y *= way.y > 0.0 ? 0.55 : 1.5;                       // nach oben geht es schneller, die Schweller zuletzt
	float over = reach - length(way) + (n - 0.5) * 0.8;       // > 0 = schon verbrannt
	float blister = smoothstep(-0.55, 0.0, over);
	float burnt = smoothstep(0.0, 0.22, over);
	float ash = smoothstep(0.9, 2.2, over + n);
	float bare = smoothstep(0.42, 0.75, grain(at * 0.9 + 4.0));
	vec3 soot = mix(vec3(0.012), vec3(0.03, 0.027, 0.025), n);
	vec3 metal = mix(vec3(0.075, 0.07, 0.066), vec3(0.10, 0.05, 0.028), bare);
	ALBEDO = mix(vec3(0.10, 0.055, 0.028), mix(soot, metal, ash * 0.75), burnt);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	float edge = smoothstep(-0.05, 0.05, over) * smoothstep(0.13, 0.05, over);
	float flick = 0.65 + 0.35 * sin(TIME * 9.0 + n * 40.0 + at.z * 6.0);
	EMISSION = vec3(1.0, 0.23, 0.02) * edge * flick * hot * 2.6;
	ALPHA = max(blister * 0.72, burnt);
}

// Himmel des Vorzeige-Platzes (Auftrag 68, docs/platz/licht.md): zwei HDR-Halbkugeln je Tageszeit, darüber die Wolkendecke des Wetters.
// Die feinen Werte kommen als globale Uniforms: Sie ändern das sichtbare Bild in jedem Bild, ohne dass Godot die Spiegelung des Himmels neu
// rechnet. Nur eine Änderung an `stand` (grobe Schritte, `PlatzHimmel`) löst das aus.
shader_type sky;

global uniform vec4 platz_sonne;               // Richtung zur Sonne, w = Stärke der Scheibe
global uniform vec4 platz_himmel;              // Drehung a, Drehung b, Mischung a nach b, Wolkendecke
global uniform vec4 platz_himmel_hell;         // Helligkeit a, b, Decke; w = Dunst der Stadt am Horizont (nachts)
global uniform vec4 platz_himmel_hoch;         // Krümmung der Höhe a, b (bringt die Sonne der Aufnahme auf die Höhe unserer Sonne)

uniform sampler2D bild_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D bild_b : filter_linear_mipmap, repeat_enable;
uniform sampler2D bild_grau : filter_linear_mipmap, repeat_enable;
uniform vec3 boden = vec3(0.2);                // was von unten zurückkommt (nur für Licht und Spiegelung, der Horizont ist verbaut)
uniform vec3 schein : source_color = vec3(1.0, 0.74, 0.52);
uniform vec3 ton_a = vec3(1.0);
uniform vec3 ton_b = vec3(1.0);
uniform vec3 decke_farbe = vec3(1.0);
uniform float stand = 0.0;

vec3 halbkugel(sampler2D bild, vec3 d, float dreh, float krumm, float lod) {
	float h = pow(clamp(asin(clamp(d.y, 0.0, 1.0)) / (0.5 * PI), 0.0, 1.0), krumm);
	float az = atan(d.x, d.z) - dreh;
	return textureLod(bild, vec2(0.5 - az / TAU, clamp(1.0 - h, 0.0005, 0.9985)), lod).rgb;
}

void sky() {
	vec3 d = EYEDIR;
	float lod = AT_CUBEMAP_PASS || AT_HALF_RES_PASS || AT_QUARTER_RES_PASS ? 3.0 : 0.0;
	vec3 c = halbkugel(bild_a, d, platz_himmel.x, platz_himmel_hoch.x, lod) * platz_himmel_hell.x * ton_a;
	if (platz_himmel.z > 0.001) {
		c = mix(c, halbkugel(bild_b, d, platz_himmel.y, platz_himmel_hoch.y, lod) * platz_himmel_hell.y * ton_b, platz_himmel.z);
	}
	if (platz_himmel.w > 0.001) {
		c = mix(c, halbkugel(bild_grau, d, 0.6, 1.0, lod) * platz_himmel_hell.z * decke_farbe, platz_himmel.w);
	}
	c += schein * platz_himmel_hell.w * exp(-max(d.y, 0.0) * 5.0);
	if (!AT_CUBEMAP_PASS) {
		c *= platz_himmel_hoch.z;              // nur das sichtbare Bild: Die Farbkurve schluckt sonst das Blau
		float cs = dot(d, platz_sonne.xyz);
		c += vec3(1.0, 0.86, 0.66) * platz_sonne.w * (smoothstep(0.99986, 0.99993, cs) * 40.0 + pow(max(cs, 0.0), 1800.0) * 1.5);
	}
	COLOR = mix(boden * platz_himmel_hell.x, c, smoothstep(-0.02, 0.0, d.y));
	COLOR += vec3(stand * 1e-9);
}

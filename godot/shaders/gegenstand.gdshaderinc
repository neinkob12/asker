// Kleine Gegenstände (Auftrag 58, docs/waffen.md): Sammelbild lesen, Umgebung spiegeln. Braucht `common.gdshaderinc` und `material.gdshaderinc` davor.
// Die Karten kommen aus tools/build_item_textures.py, die Formen aus tools/build_items.py. UV2 = (Feld, Abrieb), COLOR = Farbton und Verdeckung.
uniform sampler2DArray farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray flaeche : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float naesse = 0.0;                // Regen: Tropfen und Glanz (setzt ItemLook)

const float DING_MEAN = 0.5;
// Felder (gleiche Reihenfolge wie NAMES in build_item_textures.py)
const int G_STAHL = 0;
const int G_KLINGE = 1;
const int G_GRIFF = 2;
const int G_KUNSTSTOFF = 3;
const int G_HOLZ = 4;
const int G_GUMMI = 5;
const int G_ETIKETT = 6;
const int G_RUECKSEITE = 7;
const int G_KRONKORKEN = 8;
const int G_HANDYGLAS = 9;
const int G_BILDSCHIRM = 10;
const int G_FINGER = 11;
const int G_FOLIE = 12;
const int G_BLUETE = 13;
const int G_HARZ = 14;
const int G_KRUME = 15;
const int G_ROHHOLZ = 16;
const int G_ZIEGEL = 17;
const int G_STEIN = 18;
const int G_DOSE = 19;
const int G_GELD = 20;
const int G_STOFF = 21;
const int G_LEDER = 22;
const int G_KASTEN = 23;

// Weiches Spiegelbild für matte Flächen: Himmel oben, Häuser in der Mitte, Straße unten. Nachts bleibt ein Rest vom Laternenlicht.
vec3 umgebung_weich(vec3 r) {
	float hell = dot(probe_horizont, vec3(0.3, 0.5, 0.2));
	vec3 himmel = mix(probe_horizont, probe_zenit, smoothstep(0.2, 1.0, r.y));
	vec3 haus = vec3(0.5, 0.44, 0.37) * hell * 0.5;
	vec3 c = mix(haus, himmel, smoothstep(0.05, 0.6, r.y));
	c = mix(vec3(0.3, 0.28, 0.26) * hell * 0.45, c, smoothstep(-0.5, 0.15, r.y));
	c = mix(vec3(dot(c, vec3(0.3, 0.55, 0.15))), c, 0.55);        // dunkles Metall soll nicht himmelblau werden
	return c + vec3(0.10, 0.07, 0.042) * probe_nacht * smoothstep(-0.6, 0.7, r.y);
}

// Spiegelbild je Rauheit: glatt zeigt die Häuserzeile, matt nur den Verlauf
vec3 umgebung(vec3 r, float rau) {
	vec3 w = umgebung_weich(r);
	return rau > 0.42 ? w : mix(stadt_spiegel(r) + vec3(0.10, 0.07, 0.042) * probe_nacht * step(0.3, r.y), w, smoothstep(0.04, 0.42, rau));
}

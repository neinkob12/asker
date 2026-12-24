// Vorzeige-Platz (Auftrag 68): 1 im neuen Bild, 0 im alten. `p` ist die Lage in der Welt.
global uniform float platz_an;
global uniform vec4 platz_kreis;        // Mitte x, z, Radius, Breite des Übergangs

float platz_maske(vec3 p) {
	return platz_an * (1.0 - smoothstep(platz_kreis.z, platz_kreis.z + platz_kreis.w, distance(p.xz, platz_kreis.xy)));
}

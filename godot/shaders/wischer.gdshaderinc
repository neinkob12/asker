// Lage der Frontscheibe je Modell und der Takt der Wischer (Auftrag 67). Werte setzt `CarScreen`, die Uhr `car_weather.gd`.
uniform vec3 w_farbe = vec3(0.045, 0.06, 0.075);
uniform vec3 w_mitte = vec3(0.0);                 // Mitte der Frontscheibe
uniform vec3 w_n = vec3(0.0, 0.0, -1.0);          // Normale
uniform vec3 w_v = vec3(0.0, 1.0, 0.0);           // die Scheibe hinauf
uniform float w_bauch = 0.0;                      // Wölbung: Tiefe = w_bauch * x²
uniform float w_unten = -0.3;                     // Höhe der Drehpunkte auf der Scheibe
uniform vec2 w_dreh = vec2(0.02, 0.6);            // Drehpunkte (x)
uniform float w_lang = 0.55;                      // Arm und Blatt
global uniform float wischer_uhr;                       // läuft in Zügen: 1 = einmal hin und her
uniform float w_dauer = 1.3;                      // s je Zug
instance uniform float wischen : instance_index(1) = 0.0;

const float w_ruhe = 0.05;
const float w_weit = 1.55;

float wisch_lage() {
	return 0.5 - 0.5 * cos(fract(wischer_uhr) * TAU);
}

// Sekunden, seit das Blatt zuletzt über die Stelle `k` (0 bis 1 des Wegs) kam
float wisch_alter(float k) {
	float c = acos(1.0 - 2.0 * clamp(k, 0.0, 1.0)) / TAU;
	float t = fract(wischer_uhr);
	return min(fract(t - c), fract(t - 1.0 + c)) * w_dauer;
}

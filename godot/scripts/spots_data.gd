class_name SpotsData
extends RefCounted
## Feste Orte als Daten (Weltkoordinaten x, z in Metern; werden beim Start auf die Navigationsfläche gesetzt).
## Spots: dort warten Kunden. Büdchen: Hein und der Wiedereinstieg nach Festnahme oder Aufgeben (Tresen zeigt nach −Z,
## `yaw_deg` dreht es; 180 = Tresen zeigt nach Süden zum Platz). Route: Weg der Streife (Schleife).
## Die Karte dazu: der Platz liegt zwischen x −35 und 25, z −10 und 65; Spieler startet bei (−4, 31,5).

## Das Büdchen steht neben dem Tor, nicht davor: Bei x = -16 versperrte es den Ausgang der Durchfahrt (Rückmeldung 16.12.2026).
const KIOSK := {"name": "Büdchen", "x": -6.5, "z": 2.2, "yaw_deg": 180.0}

const SPOTS := [
	{"id": "brunnen", "name": "Unter den Platanen", "x": -7.0, "z": 23.0},
	{"id": "tor", "name": "Beim Tor", "x": -3.5, "z": -3.0},
	{"id": "ecke", "name": "Nordostecke", "x": 4.5, "z": 11.0},
	{"id": "haltestelle", "name": "Haltestelle", "x": 40.0, "z": 60.0},
	{"id": "west", "name": "Seitenstraße West", "x": -26.0, "z": 50.0},
	{"id": "sued", "name": "Südplatz", "x": 8.0, "z": 58.0},
]

const ROUTE := [
	{"x": -16.0, "z": 45.0},
	{"x": -8.0, "z": 16.0},
	{"x": -16.0, "z": -2.0},
	{"x": 16.0, "z": 6.0},
	{"x": 18.0, "z": 38.0},
	{"x": 2.0, "z": 52.0},
]

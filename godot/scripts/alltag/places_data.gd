class_name PlacesData
extends RefCounted
## Feste Szenen des Alltags als Daten (docs/alltag.md). `at` = Ort als [x, y] wie in placement.json (y nach Norden), der Boden wird dort gesucht.
##  props   [Modell, x, z, Drehung, Farbe oder null] um den Ort; `seats` = [x, z, Blickrichtung (rad), Alter] für Sitzende
##  hours   von, bis; `wet` 0 = nur trocken

const PLACES := {
	"schach": {"kind": "chess", "hours": [10.0, 20.0], "wet": 0, "near_bench": 1,
		"props": [["schachtisch", 0.0, 0.0, 0.0, null], ["klapphocker", 0.0, 0.72, 0.0, Color(0.18, 0.35, 0.29)], ["klapphocker", 0.0, -0.72, PI, Color(0.42, 0.20, 0.16)]],
		"seats": [[0.0, 0.72, PI], [0.0, -0.72, 0.0]]},
	"lager": {"kind": "camp", "hours": [0.0, 24.0], "wall": 1,
		"props": [["lager", 0.0, 0.0, 0.0, null], ["klapphocker", -1.0, 0.05, 0.0, Color(0.25, 0.24, 0.22)]],
		"seats": [[-1.0, 0.05, 0.0]]},
}

## Läden, vor denen man ansteht, und womit man herauskommt
const QUEUES := {"kiosk": "kaffee", "eis": "eis", "baeckerei": "brezel", "doener": "doener", "blumen": "blumen", "supermarkt": "einkauf_plastik", "metzger": "einkauf_papier", "feinkost": "einkauf_papier"}
const QUEUE_HOURS := {"eis": [12.0, 21.0], "baeckerei": [6.0, 17.0], "doener": [11.0, 24.0], "blumen": [9.0, 18.0], "supermarkt": [7.0, 22.0], "metzger": [8.0, 18.0], "feinkost": [9.0, 19.0]}
const QUEUE_MAX := 4
const QUEUE_TURN := [7.0, 13.0]          # s, bis der Nächste dran ist
const QUEUE_PATIENCE := 3.5              # s ohne Annäherung, dann neuer Versuch, nach dem zweiten gibt er auf

const CHESS_SAY := ["Schach.", "Hm. Der Springer. Immer der Springer.", "Nimm dir Zeit. Ich hab den ganzen Tag.", "Das war ein Fehler, Junge.", "Remis? Niemals."]
const CHESS_WATCH := ["Kiebitze schweigen, ja?", "Setz dich ruhig dazu, aber sag nichts.", "Der Turm, denkst du? Ha. Das denkt er auch."]
const CAMP_THANKS := ["Danke dir. Pass auf dich auf.", "Das ist anständig. Danke.", "Gott segne dich. Oder wer auch immer.", "Danke. Heute gibt's was Warmes."]
const CAMP_TALK := ["Früher hab ich hier um die Ecke gewohnt. Dritter Stock, Balkon.", "Die Bahn hör ich im Schlaf. Die 15 klingt anders als die 16.", "Nachts ist es am Rhein kälter. Hier geht der Wind nicht so."]
const CARNIVAL_SAY := ["Kölle …? ALAAF!", "Einer geht noch!", "Ich bin seit elf Uhr elf wach!", "Wo is'n mein Hut? Ach, auf'm Kopp."]
const CARNIVAL_EVERY := 11               # jeder elfte Tag ist Karneval

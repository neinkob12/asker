class_name DetailsBalance
extends RefCounted
## Teile des Systems `details` (Auftrag 67, docs/details.md). Ein neuer Teil ist eine Zeile hier und eine Datei daneben.
##   Kurzname: Datei, `level`: bis zu dieser Grafikstufe an (1 = nur hoch, 2 = auch mittel, 3 = auch niedrig). Was das Spiel selbst ändert
##   (kaputte Scheiben, Wasser), steht auf 3 und spart in niedrig nur am Bild (`DetailsSystem.level`).
const PARTS := {
	"glass": {"file": "res://scripts/details/panes.gd", "level": 3},
	"street": {"file": "res://scripts/details/street_power.gd", "level": 3},
	"sky": {"file": "res://scripts/details/sky_dome.gd", "level": 3},
	"air": {"file": "res://scripts/details/air.gd", "level": 2},
	"beams": {"file": "res://scripts/details/beams.gd", "level": 2},
	"cars": {"file": "res://scripts/details/car_weather.gd", "level": 3},
	"cloth": {"file": "res://scripts/details/cloth.gd", "level": 2},
	"river": {"file": "res://scripts/details/river_life.gd", "level": 3},
	"marks": {"file": "res://scripts/details/car_marks.gd", "level": 3},
	"tires": {"file": "res://scripts/details/tires.gd", "level": 3},
	"panels": {"file": "res://scripts/details/car_panels.gd", "level": 3},
	"bikefire": {"file": "res://scripts/details/bike_fire.gd", "level": 3},
	"water": {"file": "res://scripts/details/water/river_water.gd", "level": 3},
	"puddles": {"file": "res://scripts/details/water/puddles.gd", "level": 3},
}

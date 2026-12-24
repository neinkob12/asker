class_name AnimalData
extends RefCounted
## Tiere als Daten (docs/alltag.md, „Tiere“). Fell: [Grund, hell, dunkel, Streifen 0–1, Flecken 0–1]

const COATS := {
	"labrador": [
		[Color("#c9a06a"), Color("#e6cda2"), Color("#b0824a"), 0.0, 0.0], [Color("#231f1d"), Color("#2c2724"), Color("#171412"), 0.0, 0.0],
		[Color("#5a3420"), Color("#6e4530"), Color("#40230f"), 0.0, 0.0], [Color("#3a332e"), Color("#e8e2d6"), Color("#1f1a17"), 0.0, 0.9]],
	"schaefer": [[Color("#9a6a3a"), Color("#c9a878"), Color("#1f1916"), 0.0, 0.0], [Color("#8d8a84"), Color("#e4e1da"), Color("#3a3a3d"), 0.0, 0.0], [Color("#d8c8ae"), Color("#f0e8da"), Color("#b99f7a"), 0.0, 0.0]],
	"terrier": [[Color("#d9d2c4"), Color("#f2eee6"), Color("#a5713e"), 0.0, 0.0], [Color("#4a4744"), Color("#b9b2a6"), Color("#26231f"), 0.0, 0.0], [Color("#b57e48"), Color("#e8d6b8"), Color("#7a4a24"), 0.0, 0.0]],
	"dackel": [[Color("#6a3418"), Color("#a8662e"), Color("#1e1613"), 0.0, 0.0], [Color("#7a3f1e"), Color("#9a5a2e"), Color("#6a3418"), 0.0, 0.0]],
	"katze": [
		[Color("#8a7a66"), Color("#c9bda8"), Color("#2e2721"), 1.0, 0.0], [Color("#c0763a"), Color("#eed9bc"), Color("#8f4a1c"), 0.9, 0.0],
		[Color("#1c1a1b"), Color("#232021"), Color("#121112"), 0.0, 0.0], [Color("#7c7f86"), Color("#a7a9ae"), Color("#5c5f66"), 0.0, 0.0], [Color("#262223"), Color("#efeae2"), Color("#1a1718"), 0.0, 0.8]],
	"fuchs": [[Color("#b0541e"), Color("#efe6da"), Color("#211814"), 0.0, 0.0]],
	"ratte": [[Color("#5a4c40"), Color("#8f8272"), Color("#3a3029"), 0.0, 0.0], [Color("#3a3533"), Color("#6a625c"), Color("#262322"), 0.0, 0.0]],
}
const LOOK := {}

## Hunde an der Leine: Art, Gewicht, Stimme, Tonhöhe
const DOGS := [["labrador", 4.0, "mittel", 0.95], ["schaefer", 2.5, "gross", 1.0], ["terrier", 4.0, "klein", 1.1], ["dackel", 3.0, "klein", 0.92]]
const NAMES := ["Bella", "Rocky", "Frieda", "Pucki", "Socke", "Emma", "Bärchen", "Lotte", "Rudi", "Knut"]
const OWNER_SNIFF := ["Komm, weiter jetzt.", "%s! Pfui, lass das liegen.", "Ja, fein gemacht, %s.", "%s, bei Fuß. Bei! Fuß!"]
const OWNER_PET := ["Der mag dich! Das macht %s sonst nie.", "%s beißt nicht. Meistens.", "Na, %s, hast du einen Freund gefunden?"]
const OWNER_BARK := ["%s! Aus! Entschuldigung, der ist sonst ganz lieb.", "Ruhig, %s. Der tut nichts."]
const MAX := {"dogs": {1: 3, 2: 2, 3: 1}, "cats": {1: 2, 2: 2, 3: 1}, "rats": {1: 3, 2: 2, 3: 0}, "sparrows": {1: 11, 2: 8, 3: 0}, "gulls": {1: 7, 2: 5, 3: 3}}
const RAT_HOURS := [21.5, 5.5]
const FOX_HOURS := [23.0, 5.0]
const SNIFF_AT := ["lantern", "bollard", "sign_square", "sign_round", "sign_triangle", "hydrant", "column", "mailbox", "planterbox", "litter", "cabinet"]
const RAT_AT := ["bin240", "glasscont", "litter"]

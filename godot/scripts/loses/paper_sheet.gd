class_name PaperSheet
extends RefCounted
## Ein loser Bogen (Papier, Laub, Schein). Kein Knoten: `Papers` rechnet ihn und zeichnet alle in einem MultiMesh.

enum { LIES, FLIES, SETTLES, HANGS, RIDES }

var slot := -1                           # Platz im MultiMesh
var kind := ""
var data: Dictionary
var cell := 0                            # Bild vorn
var back := 0
var seed_ := 0.0                         # 0..1: Falten, Schmutz, wie leicht er abhebt
var heavy := 1.0
var pos := Vector3.ZERO
var basis := Basis.IDENTITY              # y = Normale des Blatts
var vel := Vector3.ZERO
var spin := Vector3.ZERO
var state: int = LIES
var wet := 0.0
var left := 0.0                          # Restzeit des Zustands
var age := 0.0                           # s im Flug
var n := Vector3.UP                      # Boden bzw. Wand, an der er liegt oder hängt
var goal := Basis.IDENTITY               # Lage nach dem Hinlegen
var host := 0                            # Kennung des Fahrzeugs beim Mitfahren
var local := Transform3D.IDENTITY
var curl := 0.0
var flut := 0.0
var held := false                        # jemand oder etwas hält ihn (nicht rechnen)
var tag := ""                            # Zugehörigkeit (z. B. "geld"), fremde Teile fragen danach
var value := 0                           # Geldwert in Euro
var guard := 0.0                         # s: solange nicht wegräumen

#!/usr/bin/env bash
# Prüft, dass Start und eine Spielsitzung ohne Warnungen und Fehler des Motors laufen (Fehlerrunde).
#   Aufruf (im Ordner godot): GODOT=/pfad/zu/godot tools/check_log.sh
# 1. load_all.gd mit Debugger: jede GDScript-Warnung (nur mit -d sichtbar) steht im Protokoll.
# 2. session_run.gd: fünf Minuten Spiel mit Kunden, Passanten, Auto und Fahrrad.
# 3. check_game.gd: Start, Handel, Kampf, Pause, Speichern.
# Gezählt werden Zeilen mit WARNING, ERROR, SCRIPT ERROR. Nicht gezählt werden die Meldungen, die der Motor nur im Kopflos-
# Betrieb beim Beenden ausgibt (Rendering-Server ist ein Platzhalter, aufgeräumt wird nicht): "RID allocations ... leaked at exit",
# "Leaked instance dependency" samt der "at:"-Zeilen, "ObjectDB instances were leaked at exit", "resources still in use at exit",
# "Pages in use exist at exit". Ausgang 1, wenn etwas anderes übrig bleibt.
set -u
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/.."
BEKANNT='RID allocations of type .* were leaked at exit|Leaked instance dependency|ObjectDB instances were leaked at exit|resources still in use at exit|Pages in use exist at exit|instance_notify_deleted'
total=0
run() {
  local name="$1"; shift
  local log
  log="$(mktemp)"
  timeout 1500 "$GODOT" --headless --path . "$@" >"$log" 2>&1
  local code=$?
  local bad
  bad="$(grep -aE 'WARNING|ERROR|SCRIPT ERROR|Parse Error' "$log" | grep -avE "$BEKANNT" || true)"
  local count=0
  [ -n "$bad" ] && count="$(printf '%s\n' "$bad" | wc -l)"
  echo "$name: $count Meldungen (Ausgang $code)"
  if [ "$count" -gt 0 ]; then printf '%s\n' "$bad" | head -20; fi
  total=$((total + count))
  rm -f "$log"
}
run "load_all (Warnungen)" -d --script res://tools/load_all.gd
run "session_run (5 Minuten)" --script res://tools/session_run.gd
run "check_game" --script res://tools/check_game.gd
echo "Summe: $total Meldungen"
[ "$total" -eq 0 ]

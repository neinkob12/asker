#!/usr/bin/env bash
# Szenarien über alle Systeme (Auftrag 55, Strang qa): startet tools/check_scenarios.gd (oder check_monkey.gd) und prüft das
# Protokoll auf Skriptfehler, die das Skript selbst nicht zählen kann. Ausgang 1, wenn eine Prüfung fehlschlägt oder ein
# SCRIPT ERROR / Parse Error / unerwartetes ERROR im Protokoll steht.
#   Aufruf (im Ordner godot):  tools/check_scenarios.sh [-- --nur=autoraub,bahn]
#                              SKRIPT=check_monkey tools/check_scenarios.sh -- --sekunden=120 --seed=7
#   Umgebung: GODOT=/pfad/zu/godot, XDG_DATA_HOME (eigener Speicherort empfohlen), ZEIT=Sekunden (Standard 900)
# Nicht gezählt werden die Meldungen, die der Motor nur im Kopflos-Betrieb beim Beenden ausgibt (siehe check_log.sh).
set -u
GODOT="${GODOT:-godot}"
SKRIPT="${SKRIPT:-check_scenarios}"
cd "$(dirname "$0")/.."
BEKANNT='RID allocations of type .* were leaked at exit|Leaked instance dependency|ObjectDB instances were leaked at exit|resources still in use at exit|Pages in use exist at exit|instance_notify_deleted|^ +at: |^\s*$'
log="$(mktemp)"
args=()
if [ "${1:-}" = "--" ]; then shift; args=("$@"); fi
timeout "${ZEIT:-900}" "$GODOT" --headless --path . --script "tools/${SKRIPT}.gd" -- "${args[@]}" >"$log" 2>&1
code=$?
grep -a -E '^\s*(FEHLER|PROBLEM)|Prüfungen,' "$log" | head -60
bad="$(grep -aE 'SCRIPT ERROR|Parse Error|^ERROR:|WARNING:|Invalid |Cannot |Attempt to' "$log" | grep -avE "$BEKANNT" || true)"
count=0
[ -n "$bad" ] && count="$(printf '%s\n' "$bad" | wc -l)"
echo "${SKRIPT}: Ausgang $code, $count Meldungen im Protokoll"
if [ "$count" -gt 0 ]; then printf '%s\n' "$bad" | sort | uniq -c | sort -rn | head -30; fi
if [ -n "${LOGDATEI:-}" ]; then cp "$log" "$LOGDATEI"; fi
rm -f "$log"
[ "$code" -eq 0 ] && [ "$count" -eq 0 ]

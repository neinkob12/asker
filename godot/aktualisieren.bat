@echo off
rem Sicher aktualisieren (Windows): Godot vorher schliessen.
rem Verwirft, was der Godot-Editor an versionierten Dateien (project.godot, *.import) lokal umgeschrieben hat, raeumt von Godot
rem erzeugte neue Dateien weg (*.uid, *.import, die das Repo jetzt selbst mitbringt) und holt dann den neuesten Stand.
rem Der Import-Zwischenspeicher .godot\ bleibt erhalten (wird nicht versioniert).
cd /d "%~dp0.."
git restore --staged --worktree -- godot
git clean -fd -- godot
git pull
echo.
echo Fertig. Godot wieder starten; beim ersten Start importiert es Neues.
pause

#!/bin/sh
# Sicher aktualisieren (Linux/macOS): Godot vorher schliessen. Siehe aktualisieren.bat.
cd "$(dirname "$0")/.." || exit 1
git restore --staged --worktree -- godot
git clean -fd -- godot
git pull

#!/usr/bin/env bash
# Lance un scénario de test dans un écran virtuel (Linux, sans carte graphique).
# Usage : tools/run_test.sh <scenario>   (ex. movement)
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/home/claude/godot/godot}"
SCENARIO="${1:-movement}"
# Import des ressources si nécessaire (première fois / nouveaux assets).
[ -d .godot ] || timeout 300 "$GODOT" --headless --path . --import >/dev/null 2>&1
if [ "${HEADLESS:-0}" = "1" ]; then
  timeout 900 "$GODOT" --headless --path . --fixed-fps 60 -- --test="$SCENARIO" 2>&1 | grep -Ev '^$'
  exit "${PIPESTATUS[0]}"
fi
timeout 900 xvfb-run -a -s "-screen 0 1280x720x24" \
  "$GODOT" --path . --rendering-driver opengl3 --fixed-fps 60 --audio-driver Dummy \
  -- --test="$SCENARIO" 2>&1 | grep -Ev '^$|ALSA|audio_driver_alsa|init_output_device'
exit "${PIPESTATUS[0]}"

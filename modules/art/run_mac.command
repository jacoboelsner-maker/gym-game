#!/bin/bash
# Double-click me (first time: right-click > Open). Builds every gym-game art asset into ./output
cd "$(dirname "$0")"
B="/Applications/Blender.app/Contents/MacOS/Blender"
[ -x "$B" ] || B="$HOME/Applications/Blender.app/Contents/MacOS/Blender"
[ -x "$B" ] || B="$(command -v blender)"
if [ -z "$B" ] || [ ! -x "$B" ]; then
  echo "Could not find Blender. Install it free from https://www.blender.org/download/ and run me again."
  read -n 1 -s -r -p "Press any key to close"; exit 1
fi
"$B" --background --factory-startup --python scripts/build_all.py
echo; echo "Finished. Your files are in $(pwd)/output"
read -n 1 -s -r -p "Press any key to close"

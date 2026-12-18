#!/bin/bash
# Builds every gym-game art asset into ./output.  BLENDER=/path/to/blender ./run_linux.sh to pick one.
cd "$(dirname "$0")"
B="${BLENDER:-$(command -v blender)}"
if [ -z "$B" ]; then
  # no Blender app? the pip "bpy" module works too (Python 3.13 + pip install bpy)
  exec python3 scripts/build_all.py "$@"
fi
"$B" --background --factory-startup --python scripts/build_all.py -- "$@"

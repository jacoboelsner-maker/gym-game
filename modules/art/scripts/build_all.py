"""Build every asset in one go:  blender --background --python scripts/build_all.py
Add  -- --no-previews  to skip the (slow-ish) preview renders."""
import os
import runpy
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

for script in ("make_character.py", "make_equipment.py"):
    print("\n=== running", script, "===")
    runpy.run_path(os.path.join(HERE, script), run_name="__main__")

if "--no-previews" not in sys.argv:
    print("\n=== rendering previews ===")
    sys.argv = [sys.argv[0], "--", "all"]
    runpy.run_path(os.path.join(HERE, "render_previews.py"), run_name="__main__")

print("\nDONE. Files are in", os.path.normpath(os.path.join(HERE, "..", "output")))

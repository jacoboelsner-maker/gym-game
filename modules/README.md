# Modules

Each game system lives in its own folder here, imported from its standalone
build. Imported together so the root settings stay in one place.

| Folder | What it does | Status |
|---|---|---|
| sim-core | Training, food, sleep, stats | imported, tests pass |
| coop-net | 4-player online co-op | imported, tests pass |
| body-morph | Body shape changes as you train | imported, tests pass |
| chaos-physics | Ragdolls, flying plates, mayhem | imported, tests pass |
| shop-upgrades | Shop and gym upgrades | imported, tests pass |
| gym-level | The garage gym map | imported, tests pass |
| ui-hud | Menus and HUD | imported, tests pass |
| mirror-posing | Mirror flexing minigame | imported, tests pass |
| npcs | Gym regulars and their antics | imported, tests pass |
| audio | Sound effects and music (all generated in code) | imported, wired to reps, PRs, eating, posing, jumps |
| art | Blender character and equipment (.glb) | imported; loose plates/dumbbells used as physics props, character behind F2 |
| content-data | Balance tables (exercises, foods, milestones, day clock) | imported, data only, not wired yet |

Rules: a module only talks to others through its signals/autoloads listed in
its own README. The glue that connects modules lives in `res://game/`.

## Importing a module

Modules were built as standalone Godot projects. On import, every `res://` path
is rewritten to `res://modules/<name>/`, and the module's autoloads, input
actions and physics layer names are merged into the root `project.godot`.
The module's own README still describes how to run its demo; run demos from
the Godot editor's FileSystem panel (right-click the demo scene, "Run").

## Tests (run from the repo root)

```
godot --headless --path . -s res://modules/sim-core/tests/run_tests.gd
godot --headless --path . -s res://modules/body-morph/tests/smoke_test.gd
godot --headless --path . -s res://modules/gym-level/tests/smoke_test.gd
godot --headless --path . -s res://modules/mirror-posing/tests/run_tests.gd
godot --headless --path . -s res://modules/shop-upgrades/tests/run_tests.gd
godot --headless --path . --fixed-fps 60 res://modules/npcs/tests/test_runner.tscn
godot --headless --path . res://modules/ui-hud/tests/smoke_test.tscn
godot --headless --path . res://modules/chaos-physics/tests/smoke_test.tscn
GODOT=godot bash modules/coop-net/tools/run_local_test.sh
```

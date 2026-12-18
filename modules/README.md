# Modules

Each game system lives in its own folder here, imported from its standalone
build. One module per pull request so each import is easy to review.

| Folder | What it does | Status |
|---|---|---|
| sim-core | Training, food, sleep, stats | not imported yet |
| coop-net | 4-player online co-op | not imported yet |
| body-morph | Body shape changes as you train | not imported yet |
| chaos-physics | Ragdolls, flying plates, mayhem | not imported yet |
| shop-upgrades | Shop and gym upgrades | not imported yet |
| gym-level | The garage gym map | not imported yet |
| ui-hud | Menus and HUD | not imported yet |
| mirror-posing | Mirror flexing minigame | not imported yet |
| npcs | Gym regulars and their antics | not imported yet |
| audio | Sound effects and music | not imported yet |

Rules: a module only talks to others through its signals/autoloads listed in
its own README. The glue that connects modules lives in `res://game/`.

# Gym Game

A comedic 4-player co-op gym sim made in Godot 4 (free game engine).

## How to play the current build (no coding needed)

1. **Download Godot 4.8** (free) from https://godotengine.org/download.
   Pick the normal "Godot Engine" download, not the ".NET" one.
   It's a single app, no installer: unzip it and double-click it.
2. **Download this game's files.** On the GitHub page for this repo, click the
   green **Code** button, then **Download ZIP**, and unzip it somewhere.
3. In Godot's Project Manager, click **Import**, choose the `project.godot`
   file inside the unzipped folder, then click **Import & Edit**.
   The first open takes a minute while Godot prepares files.
4. Press **F5** (or the ▶ play button at the top right) to run the game.

![the garage](docs/screenshots/1_spawn.png)

### Controls

| Key | Does |
|---|---|
| Click the game window | Grab the mouse (move it to look around) |
| WASD, Shift, Space | Walk, run, jump |
| E | Use what's in front of you: a station, the fridge, the mirror (posing rhythm game: D F J K). With nothing in front of you, pick up / drop a plate or dumbbell |
| Left mouse | Throw what you're holding |
| R (not in a set) | Flop over like a ragdoll |
| J | Work a 4-hour shift for money |
| B | Shop (1 hour trip). B or Esc to leave |
| + / - | Chaos level up / down |
| Up / Down arrows | Change the weight before a set |
| Space during a set | Hold to brace, tap in the green to lift, hold to lower |
| R | Rack the bar (end the set) |
| N | I'm done for today (sleep, muscles grow overnight) |
| F2 | Swap to the Blender-made character (preview: no animations yet) |
| F1 | Hide or show the first-day tips |
| Esc | Let go of the mouse |

Your progress saves on its own after every set and every night.

On day 1, tips at the top of the screen walk you through it one step at a time (F1 hides them).

![first-day tips](docs/screenshots/7_tutorial.png)

## Folder layout

| Folder | What's in it |
|---|---|
| `game/` | The main scene and the glue that connects all the systems |
| `modules/` | One folder per game system (training, co-op, body changes, shop...) |
| `assets/` | Shared art, audio and fonts |
| `tests/` | Automatic checks that the game still starts |
| `docs/` | Notes and design docs |

## For developers

- Engine: Godot 4.8, Jolt physics, Forward+ renderer.
- Smoke test: `godot --headless --path . res://tests/smoke_test.tscn`
- Long playtest (30 scripted days of lifting, eating, posing, work, shop, save/reload, all-nighters): `godot --headless --path . res://tests/playtest.tscn -- --days=30`. Also look for `SCRIPT ERROR` lines in its output.
- Screenshots: `xvfb-run godot --path . --rendering-driver opengl3 res://tests/screenshots.tscn -- docs/screenshots`
- The playable scene is `game/gym_game.tscn`; `game/gym_game.gd` is the glue between modules.
- Never push straight to `main`; open a pull request.

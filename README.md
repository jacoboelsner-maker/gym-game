# Gym Game

A comedic 4-player co-op gym sim made in Godot 4 (free game engine).

## How to play the current build (no coding needed)

1. **Download Godot 4.5** (free) from https://godotengine.org/download.
   Pick the normal "Godot Engine" download, not the ".NET" one.
   It's a single app, no installer: unzip it and double-click it.
2. **Download this game's files.** On the GitHub page for this repo, click the
   green **Code** button, then **Download ZIP**, and unzip it somewhere.
3. In Godot's Project Manager, click **Import**, choose the `project.godot`
   file inside the unzipped folder, then click **Import & Edit**.
   The first open takes a minute while Godot prepares files.
4. Press **F5** (or the ▶ play button at the top right) to run the game.

Controls right now: **WASD** to move, **Space** to jump, **Esc / close window** to quit.

## Folder layout

| Folder | What's in it |
|---|---|
| `game/` | The main scene and the glue that connects all the systems |
| `modules/` | One folder per game system (training, co-op, body changes, shop...) |
| `assets/` | Shared art, audio and fonts |
| `tests/` | Automatic checks that the game still starts |
| `docs/` | Notes and design docs |

## For developers

- Engine: Godot 4.5.x, Jolt physics, Forward+ renderer.
- Smoke test: `godot --headless --path . -s res://tests/smoke_test.gd`
- Never push straight to `main`; open a pull request.

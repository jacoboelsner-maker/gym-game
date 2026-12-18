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
   You land on the main menu: type your name, then **TRAIN SOLO**, or
   **HOST A GYM** / **JOIN THE CREW** to play with friends (below).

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
| Esc | Let go of the mouse |

Your progress saves on its own after every set and every night.

## Playing with friends (up to 4)

1. The host clicks **HOST A GYM**. The locker room shows a **GYM CODE**:
   that's the host computer's address, like `192.168.1.20`.
2. Friends click **JOIN THE CREW** and type that address.
   Playing on the same computer (testing)? Type `LOCAL`.
3. Everyone clicks **READY UP**, then the host clicks **HIT THE GYM!**
   Friends can also join after the host is already in the gym.
4. Each player trains their own body (it saves on their own computer and
   comes with them to any gym). The **gym fund** and **gym upgrades** belong
   to the host's gym and are shared. Your own wallet and bag stay yours.
5. The day only flips when **everyone** has pressed N ("done for today").
6. **Esc** in the gym opens the menu with **LEAVE GYM**.

![four lifters in one gym](docs/screenshots/7_coop.png)

Try 4 players on one computer: in Godot, menu **Debug → Customize Run
Instances…**, tick **Enable Multiple Instances**, set **4**, press F5.

Over the internet (not the same Wi-Fi) works only if the host forwards UDP
port 24680 on their router, until Steam lobbies are added (needs the $100
Steam fee and an App ID).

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
- Co-op tests: `GODOT=godot bash tests/coop_test.sh` (host + 3 bots + a refused 5th, real gym scene;
  `POSEDOWN=1` also runs the end-of-day vote) and `GODOT=godot bash tests/coop_lobby_test.sh`
  (menus → locker room → gym). Co-op glue lives in `game/coop/` (see `coop_game.gd` header).
- Screenshots: `xvfb-run godot --path . --rendering-driver opengl3 res://tests/screenshots.tscn -- docs/screenshots`
- The playable scene is `game/gym_game.tscn`; `game/gym_game.gd` is the glue between modules.
- Never push straight to `main`; open a pull request.

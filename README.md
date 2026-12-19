# Gym Game

A comedic 4-player co-op gym sim made in Godot 4 (free game engine).

## How to play on Windows (easiest, nothing to install)

Every time a pull request is merged into `main`, GitHub builds a fresh
Windows version of the game by itself (takes about 3 to 5 minutes).

1. Open the **[latest Windows build](https://github.com/jacoboelsner-maker/gym-game/releases/latest)**
   page (it's also under **Releases** on the right side of the repo's main page).
2. Under **Assets**, click **GymGame-Windows.zip** to download it.
3. Right-click the downloaded zip, choose **Extract All**, then **Extract**.
   (Don't run the game from inside the zip.)
4. Double-click **GymGame.exe** in the extracted folder.
5. Windows will probably show a blue box saying **"Windows protected your PC"**.
   That's because the game isn't signed with a paid certificate, not because
   anything is wrong. Click **More info**, then **Run anyway**. You only have
   to do this once per new build.

Your save is kept outside the game folder (in
`%APPDATA%\Godot\app_userdata\Gym Game`), so downloading a newer build
keeps your progress. To update, just download the new zip and repeat.

**Sharing with friends:** this repo is private, so the download link only
works for people who can see the repo. Either send friends the zip yourself
(Google Drive, Discord, a USB stick), or add them on GitHub: repo
**Settings** > **Collaborators** > **Add people** (they need a free GitHub
account).

**If a build ever doesn't show up:** open the repo's **Actions** tab and
click **Windows build**. A red X means that build failed; the newest
working build stays on the Releases page. You can also start a build by hand
there with the **Run workflow** button.

## How to play from the source (needs Godot)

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

### How a day works

Every day you do three things, in any order, on one clock:
**LIFT** at a station, **EAT** at the fridge, **POSE** at the mirror.
Each has a goal on the board (top right), and every goal you tick pays cash
($40, plus $40 more for all three). Spend it in the shop (B).
Press **N** when you're done. When the whole crew is in bed, everyone poses and
votes for the **SWOLELORD**, then you sleep and your muscles grow.
The one-page version is [docs/GAME_LOOP.md](docs/GAME_LOOP.md).

### Controls

| Key | Does |
|---|---|
| Click the game window | Grab the mouse (move it to look around) |
| WASD, Shift, Space | Walk, run, jump |
| E | Use what's in front of you: a station, the fridge, the mirror (flex-off: hold X/A/Y/B or D F J K to flex, let go in the gold, don't over-flex). With nothing in front of you, pick up / drop a plate or dumbbell |
| Left mouse | Throw what you're holding |
| R (not in a set) | Flop over like a ragdoll |
| B | Shop (1 hour trip). B or Esc to leave |
| Up / Down arrows | Change the weight before a set, or pick what to eat at the fridge |
| Space during a set | MASH to push the bar up, then HOLD to lower it slowly and let go in the green |
| Q / E during curls and rows | Alternate left, right, left, right to curl (same hand twice = fumble) |
| R | Rack the bar (end the set) |
| N | I'm done for today (sleep, muscles grow overnight) |
| F1 | Controls card (on day 1 it swaps with the first-day tips) |
| Esc | Pause menu (volume sliders, save & quit) and let go of the mouse |

Extras (not needed to play): **F3** adds AI swole mates to your crew (0 to 3; they
train, eat, pose and vote), **F4** brings the gym regulars (NPCs) in or sends them
home, **F2** swaps to the Blender-made character, **+ / -** turn the physics chaos
up or down.

Your progress saves on its own after every set and every night.

### Every night: who is the SWOLELORD?

When everyone presses N, the crew (plus gym regulars who've been training too) lines up at the mirror
under spotlights. Each poser gets a stat card (PRs, sets, calories, overnight gains), everyone votes for
who looks the most jacked (Left/Right and Enter, never yourself), the judges give their reasons, and
the winner gets the crown. The Swolelord wears it all next day, gets $100 and +10% posing. Last place
wakes up Hungry (+15% gains). Every 7 days the week's top Swolelord goes on the Wall of Swole.

![the vote](docs/screenshots/7_swolelord_vote.png)
![the crowning](docs/screenshots/8_swolelord_crown.png)

### Xbox controller

Plug in (or pair) an Xbox controller any time. The on-screen buttons switch to
Xbox buttons the moment you touch it, and back to keys when you touch the keyboard.
If your guy ever keeps running with nothing pressed, tap any key: touching the
keyboard or mouse clears a stuck stick. A new controller shows its name in the
feed, and the game log lists every controller it finds (lines starting `Pad:`).

| Button | Does |
|---|---|
| Left stick / right stick | Walk / look around |
| A | Jump. In a set: **mash A** to push the bar up, then **hold A** to lower it |
| LB / RB | Curls and rows: alternate LB, RB, LB, RB |
| X | Use a station, the fridge or the mirror; pick up / drop |
| RT | Throw what you're holding |
| B | Rack the bar (end the set), or flop over. In menus: back |
| Y | Shop |
| D-pad up / down | Change the weight before a set |
| D-pad right | Controls card |
| View (two squares) | I'm done for today |
| Menu (three lines) | Pause. In menus the stick / D-pad moves and A clicks |

### Settings and FlatBurrito Custom Keybinds

The game now opens on the **main menu** (start or continue, new game, change
my look, play with friends, settings, keybinds, quit). The first time you press
START LIFTING it takes you through the character creator, then straight into
the gym. **SETTINGS** is also in the pause menu (Esc / Menu button).

- **Video:** window mode (windowed, borderless fullscreen, exclusive fullscreen),
  window size, VSync, FPS cap, render scale (lower = faster on weak PCs),
  anti-aliasing, UI size.
- **Audio:** everything, music, sound effects, grunts.
- **Gameplay:** mash difficulty (Chill / Normal / Hard / GIGACHAD), mouse and
  controller look speed, invert Y, screen shake, feed messages, PR! popups.
- **Accessibility:** reduce flashing, colorblind-friendly controller button
  colours, hold to mash (hold the push button and it taps for you), UI size.
- **FLATBURRITO CUSTOM KEYBINDS:** every control, for keyboard + mouse and Xbox
  controller separately. Up to 3 binds per action. Click a bind, press the new
  key or button. Clashes on the same screen get flagged in orange, and you can
  move the key over or keep it on both. ↺ resets one action, RESET THIS PAGE
  resets them all. Saved right away; every on-screen prompt follows your binds.

![FlatBurrito Custom Keybinds](docs/screenshots/settings/6_flatburrito_keyboard.png)

**How a rep works now:** after "GET SET", mash to push the bar to the green
LOCKOUT line. The weight keeps pulling the bar down, and your GAS TANK drains
while you're under it. Heavy reps hit a sticking point halfway up (the orange
band): the bar sinks harder, everything shakes and the controller rumbles, so
mash harder. Run out of gas on a near-max rep and the bar wins (ragdoll time).
At the top, hold to lower slowly and let go in the green. Your rhythm, gas left
and lowering still feed the same form score the sim always used.

![grinding a heavy bench on keyboard](docs/screenshots/8_lift_keyboard_grind.png)
![curls on an Xbox controller](docs/screenshots/9_lift_xbox_curl.png)

On day 1, tips at the top of the screen walk you through it one step at a time (F1 swaps them for the full controls card).

![first-day tips](docs/screenshots/7_tutorial.png)
## Playing with friends (up to 4)

On the title screen click **PLAY WITH FRIENDS**, type your name, then:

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
6. **Esc** opens the pause menu (the game keeps running for everyone) with
   **SAVE & LEAVE THE GYM**.

7. Thrown plates, shoved dumbbells and the gym regulars (NPCs) are the same
   on every screen: hit a friend with a plate and it knocks them over on
   theirs too. Knock an NPC down and they get mad at you, not at a ghost.
8. **Voice chat**: hold **T** (or d-pad up) to talk. Friends hear you from
   where you stand: loud up close, gone past about 28 m, muffled through
   walls. A yellow speaker icon floats over whoever is talking. The pause
   menu has the friends' volume, mic mode (hold T / open mic / off) and a
   mute button for each friend. Grunt into the mic as you finish a rep for a
   **GRUNT BONUS** (extra pump).

![four lifters in one gym](docs/screenshots/7_coop.png)

Try 4 players on one computer: in Godot, menu **Debug → Customize Run
Instances…**, tick **Enable Multiple Instances**, set **4**, press F5.

**Over the internet with Steam (no router setup):** have Steam open and
logged in on every computer. The host clicks **HOST A GYM**, and the code
shows as **STEAM GYM #…**. Friends who are on the host's Steam friends list
see **JOIN <NAME>'S GYM** in their join list, the host can press **INVITE**
in the lobby, or a friend can type the Steam gym number. Until the game has
its own Steam page it uses Steam's free test app (Steam shows "Spacewar").
The Windows build downloads the GodotSteam add-on automatically
(`tools/get_godotsteam.sh`); without it, or with Steam closed, co-op falls
back to typing the host's address (which needs UDP port 24680 forwarded on
the host's router for internet play).

**Controller does nothing in Steam co-op?** While the game borrows Steam's
test app ("Spacewar"), Steam Input can grab an Xbox controller and hand the
game a pad that sends nothing. Solo play never starts Steam, so this only
happens once you open co-op. Fix it once in Steam: with the game running in
co-op, open the **Steam** window, click **Library**, find **Spacewar** in the
list, right-click it, **Properties**, **Controller**, and set the drop-down to
**Disable Steam Input**. (Guess, not tested on a real pad: if Spacewar isn't
in the list, try Steam > **Settings** > **Controller** and switch "Steam Input
for Xbox controllers" the other way.) Once the game has its own Steam page we
turn Steam Input off for it there and this goes away.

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
- Polish layer (camera feel, lighting, juice, start screen, sleep sequence, pause): `game/polish/`, hooked in with one line in `gym_game.gd`. Screenshots: `xvfb-run godot --path . --rendering-driver opengl3 res://tests/polish_shots.tscn -- <dir>`
- Smoke test: `godot --headless --path . res://tests/smoke_test.tscn`
- Blender character animation test: `godot --headless --path . res://tests/blender_anim_test.tscn` (add `-- <dir>` under xvfb-run with `--rendering-driver opengl3` for screenshots)
- Swolelord vote rules: `godot --headless --path . -s res://tests/swolelord_test.gd`
- Rep minigame: `game/lifting/tap_lift.gd` (TapLift, extends sim-core's GSRepMinigame, same result fields), drawn by `game/rep_meter.gd`. Test: `godot --headless --path . res://tests/tap_lift_test.tscn`. Controller: `game/controls/pad.gd` (autoload `Pad`), test `res://tests/pad_test.tscn`. Shots: `xvfb-run godot --path . --rendering-driver opengl3 res://tests/lift_shots.tscn -- <dir>`
- Settings + keybinds: autoload `Keybinds` (`game/controls/keybinds.gd`) owns every rebindable action (list at the top of the file, saved to `user://keybinds.cfg`); game code reads named actions (`Keybinds.pressed(event, &"interact")`), and prompt text like `[E] BENCH` goes through `Keybinds.translate()`. Settings screen: `game/settings/settings_screen.gd` (values in the `Settings` autoload, `user://settings.cfg`). Test: `godot --headless --path . res://tests/keybinds_test.tscn`. Shots: `xvfb-run godot --path . --rendering-driver opengl3 res://tests/settings_shots.tscn -- <dir>`
- Long playtest (30 scripted days of lifting, eating, posing, work, shop, save/reload, all-nighters): `godot --headless --path . res://tests/playtest.tscn -- --days=30`. Also look for `SCRIPT ERROR` lines in its output.
- Windows build: `.github/workflows/windows-build.yml` runs on every push to `main` and replaces the `windows-latest` release. Local: `godot --headless --path . --export-release Windows builds/windows/GymGame.exe` (needs the 4.8 export templates). Preset is in `export_presets.cfg` (single .exe with the game data embedded; docs/ and tests/ left out).
- Co-op tests: `GODOT=godot bash tests/coop_test.sh` (host + 3 bots + a refused 5th, real gym scene;
  `POSEDOWN=1` also runs the nightly Swolelord vote online (all 4 votes counted, same winner everywhere), `TRANSPORT=fakesteam` runs it over the Steam code with a Steam stand-in, `VOICE=1` checks voice chat;
  voice details: `godot --headless --path . res://tests/voice_test.tscn`) and `GODOT=godot bash tests/coop_lobby_test.sh`
  (menus → locker room → gym). Co-op glue lives in `game/coop/` (see `coop_game.gd` header).
- Screenshots: `xvfb-run godot --path . --rendering-driver opengl3 res://tests/screenshots.tscn -- docs/screenshots`
- The playable scene is `game/gym_game.tscn`; `game/gym_game.gd` is the glue between modules.
- Never push straight to `main`; open a pull request.

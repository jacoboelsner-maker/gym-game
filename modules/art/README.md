# gym-game art scripts (Blender → Godot)

Python scripts that **build all the cartoon art from code**: a stylized base character
with muscle/fat shape keys and a rig, plus low-poly gym equipment. Output is glTF (`.glb`),
which Godot 4 imports by just dropping the file into the project.

The ready-made files are already in `output/` — you only need to run anything if you
change a script (sizes, colors, muscle strength) and want fresh files.

## One-click run

1. Install Blender (free): https://www.blender.org/download/ — tested with **Blender 5.3**.
   *Guess, not tested:* 4.2 LTS or newer should also work.
2. Double-click the launcher for your computer:
   - Windows: `run_windows.bat`
   - Mac: `run_mac.command` (first time: right-click → Open, because it's unsigned)
   - Linux: `./run_linux.sh`
3. Wait about 1–2 minutes. New files appear in `output/`.

No Blender window opens; it runs in the background. Previews are rendered at the end
(skip them with `run_linux.sh --no-previews`, or by editing `build_all.py`).

## What you get

| File | What it is |
|---|---|
| `output/character/gym_character.glb` | Cartoon guy, ~17.6k triangles, 22-bone rig, 13 shape keys |
| `output/character/gym_character.blend` | Same, editable in Blender |
| `output/equipment/*.glb` | One file per item (barbell, 6 plates, 5 dumbbells, kettlebell, bench, squat rack, treadmill) |
| `output/equipment/_all_equipment.glb` | Everything in one file |
| `output/previews/*.png` | Pictures of the 6 body presets, a flex pose test, and the equipment |
| `godot/gym_character_body.gd` | Small Godot script that sets the shape keys from body stats |

### Character
- **Shape keys** use exactly the stat names from the body-morph module (`CartoonBodyStats.NAMES`):
  `fat, chest, shoulders, back, arms, forearms, core, glutes, quads, calves, neck`.
  Value 0 = untrained, 1 = cartoon max (slider allows up to 1.5 for steroid gags).
  Extra comedy keys: `face_blink`, `face_angry`.
- `core` is the six-pack. `gym_character_body.gd` fades it out as `fat` goes up.
- **Bones** use Godot's humanoid names (`Hips, Spine, Chest, UpperChest, Neck, Head,
  LeftShoulder, LeftUpperArm, LeftLowerArm, LeftHand, LeftUpperLeg, LeftLowerLeg, LeftFoot, LeftToes`, and Right…),
  so in Godot's import dialog you can pick *Skeleton → Retarget → SkeletonProfileHumanoid* and use
  Mixamo or other humanoid animations. Rest pose is a T-pose, character faces +Z in Godot.
- Mitten hands (no finger bones) — on purpose for the cartoon look, and it keeps the rig simple.
- Materials are flat colours (skin, hair, shorts, shoes, sole, eyes, pupils, brows). In Godot you can
  swap them for the body-morph module's `toon.gdshader`.

### Equipment
- Real-ish sizes in meters; bumper plate colors follow gym convention (25 red, 20 blue, 15 yellow, 10 green, 5 white).
- **Collisions come built in.** Hidden helper shapes named `-colonly` / `-convcolonly` turn into
  `StaticBody3D` + collision shapes when Godot imports (checked in Godot 4.5).
  For loose items (plates, dumbbells, bar) the physics code should swap that StaticBody3D for a
  RigidBody3D and reuse its `CollisionShape3D`.
- Useful numbers are stored as glTF extras on each item (Godot: node metadata), e.g. rack `bar_rest_height`,
  bench `sit_height`, treadmill `belt_center`/`belt_size`, barbell `sleeve_inner_x`.
  *Guess:* Godot only keeps these if "Import → Meta → extras" is on (it is by default in 4.4+).

## Tweaking (no coding experience needed, just change a number)
- Muscles too small/big: `MUSCLE_SCALE` at the top of `scripts/make_character.py`.
- Fewer/more triangles: `TARGET_TRIS` in the same file.
- Colors: `PALETTE` at the top of `scripts/common.py`.
- Each muscle's bulge (position, size, strength) is a line in the `KEYS` table in `make_character.py`.

## Scripts
- `scripts/common.py` — palette, mesh helpers, glTF export
- `scripts/make_character.py` — character: primitives → voxel remesh → smooth → decimate → rig + auto weights → shape keys
- `scripts/make_equipment.py` — equipment + collision proxies
- `scripts/render_previews.py` — Cycles preview renders
- `scripts/build_all.py` — runs all of the above

Also runs without the Blender app: `pip install bpy` (Python 3.13), then `python scripts/build_all.py`.

## Animation (Godot, all from code)

`godot/gym_character_animator.gd` (`GymCharacterAnimator`) animates `gym_character.glb` with no
animation files: it turns the humanoid bones every frame. Poses live in `godot/gym_character_poses.gd`
as plain angle tables, so a pose is tweaked by changing a number.

- Moves: idle (breathing, blinking, looking around), walk, run, jump/fall, carrying, squat, bench press,
  deadlift, curl, pull-up, overhead press, eating (drumstick), sleeping and waking up, the 5 mirror flexes,
  a ragdoll hand-off (the model follows the chaos-physics ragdoll, then gets back up), cartoon squash and stretch.
- Feet stay planted with two-bone IK; hands reach the bar with arm IK. Held barbell/dumbbells come from `output/equipment/`.
- Shape keys follow body stats and grow smoothly; pump and flexing bulge muscles; abs fade with fat.
- In game: F2 swaps between the cartoon body and this character. `game/player.gd` forwards events with `anim_event()`.
- Preview every pose: `xvfb-run godot --path . --rendering-driver opengl3 -s res://tests/blender_anim_gallery.gd -- /tmp/gallery`

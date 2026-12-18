# Body Morph: cartoon body that changes as you train

A self-contained Godot 4 module for the gym game. A procedural cartoon character
(no imported models, rigs or textures) whose body visibly changes with 11 stats,
with toon shading, outlines, springy cartoon poses, squash and stretch on reps,
fat/pec/glute jiggle, a pump effect, body oil shine and a working gym mirror.

![presets](docs/presets.png)
![mirror](docs/mirror.png)

## Run the demo

1. Install Godot 4.5 or newer (standard version, not .NET) from godotengine.org.
2. Open Godot, click **Import**, pick `project.godot` in this folder, then press **Run** (F5).
3. Use the panel: presets, a slider per stat, mirror poses, "Turn to mirror",
   single reps, "Pump!", and **Auto-train** to watch the body grow rep by rep.

Tested with Godot 4.5.1 on the Compatibility renderer (runs on weak laptops).
It should also work on Forward+.

## Folder layout

| Path | What it is |
|---|---|
| `body_morph/` | **The module.** Copy this folder into the main game. No other dependencies. |
| `body_morph/cartoon_body.gd` | `CartoonBody` node: builds, morphs and animates the character |
| `body_morph/body_stats.gd` | `CartoonBodyStats` resource: the 11 stats (0..1) plus presets |
| `body_morph/poses.gd` | `CartoonBodyPoses`: pose library, mirror poses, which muscles each exercise trains |
| `body_morph/loft_mesh.gd` | `CartoonLoftMesh`: builds the bulgy limb and torso meshes |
| `body_morph/shaders/` | Toon shader (bands, rim, redness, oil) and outline shader |
| `demo/` | Demo scene, slider UI and a planar mirror (`mirror.gd`, also reusable) |
| `tests/smoke_test.gd` | `godot --headless --path . -s res://modules/body-morph/tests/smoke_test.gd` |

## Stats

All 0..1. `fat, chest, shoulders, back, arms, forearms, core, glutes, quads, calves, neck`.
`core` = abs, which only show through when fat is low. Presets: skinny, average,
dad_bod, gym_bro (skipped leg day), bodybuilder, strongman.

## Public API (for the sim core, networking, mirror and UI threads)

```gdscript
var body := CartoonBody.new()          # faces +Z, origin between the feet
add_child(body)

# Stats: the sim owns the numbers, the body just shows them.
body.set_stat("arms", 0.8)              # grows smoothly (growth_speed)
body.set_stat("arms", 0.8, true)        # instant
body.apply_stats_dict(dict, instant)    # e.g. from the network (11 floats)
body.get_stats_dict()                   # send this over the network
body.apply_preset("dad_bod")
body.train("squat", 0.02)               # spreads growth over quads/glutes/calves/core, burns a bit of fat

# Animation
body.play_pose("double_biceps")         # body.pose_names() lists mirror poses
await body.do_rep("curl")               # "curl" | "squat" | "press"; optional 2nd arg grows stats
body.is_busy()
body.face_yaw(180)                      # turn around (e.g. to face a mirror)
body.add_pump(1.0)                      # muscles swell, fades over ~20 s
body.oil = 0.8                          # posing oil shine
body.redness                            # strain/sunburn tint, decays on its own
body.kick_jiggle(Vector3(0, -1, 0))     # slap / landing wobble
body.set_colors(skin, shorts)

# Signals
rep_finished(exercise), pose_changed(pose_name), body_rebuilt
```

Networking note: only the stats dict, current pose name and rep events need to be
sent. Pump, jiggle, blinking and wobble are cosmetic and can run locally.

## How it works (short)

- The skeleton is a tree of plain `Node3D` joints. Arms and spine use springy
  pose targets (under-damped springs = cartoon overshoot). Legs use two-bone IK so
  feet stay planted while the hips squat.
- Torso, neck and limbs are lofted meshes rebuilt from the stats (at most 20 times a
  second while something changes). Each ring can bulge more to the front than the
  back, which makes biceps, bellies and calves.
- Pecs, belly, glutes, double chin, traps and abs are ellipsoids on top. The fatty
  ones sit on springs, so they jiggle more as fat goes up.
- Squash and stretch scales the whole body with volume preserved on each rep impact.

## Known gaps and guesses

- Only one body type (a male-ish cartoon). A female/other base and more faces are open questions in the design doc.
- No walk/run animation yet; that belongs with the character controller. Poses are
  hand-tuned numbers in `poses.gd`; side chest and most muscular are rough.
- Stat-to-shape numbers are guesses tuned by eye. Tweak them in `_rebuild()` in `cartoon_body.gd`.
- Clothes are limited to shorts, headband and shoes.
- The mirror in `demo/` is basic (one mirror, no recursion). The mirror-posing thread may replace it.

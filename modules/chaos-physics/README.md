# Chaos physics module (Godot 4.8 + Jolt)

The "physics chaos" pillar of the gym game: ragdolls, heavy bars, rolling
plates, a launching treadmill, a bar-carry relay and a chaos slider.
Everything is placeholder shapes built in code, so it runs with zero art.

![test room](docs/shot_chaos.png)

## Run it

1. Install **Godot 4.8** (standard build, not .NET): https://godotengine.org/download
2. Open Godot, click **Import**, pick this folder's `project.godot`.
3. Press **F5**. You spawn in the test room.

| Key | What it does |
|---|---|
| WASD / Space / mouse | move, jump, look (click to grab the mouse, Esc to free it) |
| E | grab / drop the nearest prop (plates, bars, crates, kettlebells, cones) |
| Left click | throw what you're holding |
| R | flop (ragdoll on purpose) |
| F at a squat rack | start a squat: **hold F** to drive up, **A/D** to keep the bar level. 3 reps. |
| Up / Down near a treadmill | change belt speed (works on someone else's treadmill too) |
| G | plate rain |
| - / = or the slider | chaos level |
| Backspace | reset the room |

Things to try: crank Dummy Dave's treadmill past 7 m/s; try the 140 kg rack
(you're set to 100 kg strength, so you will faceplant); walk up the ramp and
roll a plate down at the cones and Dummy Dan; grab the bar on the green START
pad to start the relay.

## Automated check

```
godot --headless --path . res://modules/chaos-physics/tests/smoke_test.tscn
```

Forces every gag once (plate knockdown, treadmill launch, failed squat
faceplant, successful squat, plate strip on drop, relay, throw) and prints
`SMOKE TEST: ALL PASSED`. Exit code 0 = pass. Passed on Godot 4.8 / Jolt on
2026-12-18.

## Files

```
chaos/                 <- the module. Copy this folder into the main game.
  chaos.gd             autoload "Chaos": slider, tuning knobs, event bus
  gym_player.gd        ChaosPlayer: placeholder character, carry/throw, ragdoll switch
  ragdoll.gd           ChaosRagdoll: 7 jointed rigid bodies
  chaos_prop.gd        ChaosProp: base for anything carryable/knock-overable
  plate.gd             ChaosPlate: loose plate, rolls forever
  barbell.gd           ChaosBarbell: bar + loaded plates, strips them on hard landings
  lift_station.gd      ChaosLiftStation: squat rack + balance minigame
  treadmill.gd         ChaosTreadmill: conveyor that launches you
  bar_carry_relay.gd   ChaosBarCarryRelay: START/TURN pads, legs, splits, drop penalty
  chaos_hud.gd         ChaosHUD: slider, lift meter, relay timer, gag feed
  follow_camera.gd     ChaosFollowCam: third-person cam that follows the ragdoll
scenes/test_room.*     the playground (built in code in test_room.gd)
tests/                 smoke test + screenshot script
```

All classes have `class_name`, so they show up in Godot's **Add Node** dialog.

## Public API (for the other threads)

To use the module in another project: copy `chaos/`, add `res://modules/chaos-physics/chaos/chaos.gd`
as an autoload named `Chaos`, and set Physics > 3D > Physics Engine to Jolt.

**Chaos (autoload)**
- `Chaos.level` 0..1, the chaos slider. Every knob below reads it.
- Knobs: `launch_mult()`, `knockdown_momentum()`, `strip_chance()`, `bounce()`,
  `lift_wobble()`, `ragdoll_time()`, `treadmill_max_speed()`. Tune numbers in `chaos.gd`.
- Signals: `player_ragdolled(player, reason)` (reason: faceplant / treadmill / hit / flop),
  `player_recovered`, `prop_knocked(prop, victim)`, `plates_stripped(bar, count)`,
  `lift_started(player, kg)`, `lift_finished(player, success, kg)`,
  `relay_finished(results)`, `gag(text)` (kill-feed lines).
- `Chaos.rng`: seed it from the lobby.

**ChaosPlayer** (CharacterBody3D)
- `ragdoll(impulse, reason, faceplant_dir)`, `recover()`, `is_ragdoll`
- `pick_up(prop)`, `drop()`, `throw()`, `held`
- `strength_kg`: **sim core sets this.** It controls grip, carry speed and lift difficulty.
- `body_scale`: **body-morph code sets this.** The ragdoll uses it.
- `is_local`, `move_input`, `want_jump`: drive remote players / AI.
- `input_locked`, `set_squash(f)`, `get_focus_point()`

**ChaosLiftStation**: `try_start_lift(player)`, `rerack()`, signal `lift_finished(player, success, kg)`;
`balance`, `progress`, `reps` for UI; `steer_input` / `push_input` for non-keyboard control.

**ChaosBarbell**: `add_plate_pair(kg)`, `clear_plates()`, `total_kg()`, `strip_plates(fling)`.

**ChaosTreadmill**: `set_speed(mps)`, signal `launched(player, speed)`.

**ChaosBarCarryRelay**: `legs`, `drop_penalty`, `reset()`, signals `leg_done`, `finished(results)`.

## Notes for networking (co-op)

Decisions (ragdoll, strip, launch, lift fail) should run on the **host only**.
Each one is a plain method call, so the networking layer can wrap it in an RPC
and send the result. Ragdoll limbs, loose plates and clutter are fine to
simulate locally per client (cosmetic). Only the barbell positions, the player
position after `recover()` and the relay state need syncing. Not built here.

## Known limits / guesses

- The ragdoll is a separate 7-box body, not the real skeleton. When the real
  character rig exists, switch to `PhysicalBoneSimulator3D` and keep the same API.
- Only a squat rack for now. Bench/deadlift would reuse `ChaosLiftStation`.
- Tuning numbers are first guesses; they need playtesting.
- No sound, no animations, no networking.
- Screenshots in `docs/` come from the software (Compatibility) renderer in a
  cloud container, so lighting looks flatter than on a real GPU.

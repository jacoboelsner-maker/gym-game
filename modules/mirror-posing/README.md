# Mirror posing minigame (Godot 4.3)

A self-contained prototype of the gym mirror posing minigame:

- **Solo mirror routine.** You flex at the gym mirror (seen from behind, with your reflection showing the front). Poses scroll in on the beat; hit the right one on time. Perfect/Good/Wrong/Miss judging, combo multiplier, a grade at the end, and gym-goers who cheer, laugh or boo.
- **4-player pose-off.** Up to 4 players on stage, same routine for everyone. Empty spots get bots with random skill and silly names. Live scores, per-player hype meters, a crowd that reacts to each player, and a results podium with titles (Mirror Champion, Crowd Favorite, Combo Machine, Biggest Flop).

Everything is drawn and synthesized in code: no art, sound or model files needed.

## Run it

1. Install [Godot 4.3](https://godotengine.org/download) (the standard version, not .NET).
2. Open Godot, click **Import**, pick `project.godot` in this folder.
3. Press **F5** (Run).

## Controls

| | Double Biceps | Lat Spread | Side Chest | Most Muscular |
|---|---|---|---|---|
| Solo | D / Left / 1 | F / Down / 2 | J / Up / 3 | K / Right / 4 |
| Pose-off Player 1 | 1 | 2 | 3 | 4 |
| Pose-off Player 2 | 7 | 8 | 9 | 0 |
| Pose-off Player 3 | Z | X | C | V |
| Pose-off Player 4 | N | M | , | . |
| Gamepad (player = pad number) | X | A | Y | B |

Enter or Start begins/rematches, Escape or Back leaves. In solo, **B** gives you a random new body and **O** toggles body oil (both change the score bonus). In the pose-off lobby, press any of your keys to join; **B** rerolls bodies.

## Tests

```
godot --headless --path . --script res://modules/mirror-posing/tests/run_tests.gd
```

24 checks: chart generation, timing judgement, scoring, bots, determinism, and full auto-played rounds of both modes. `tests/screenshots.gd` saves a screenshot of each screen (needs a display).

## Files

| File | What it does |
|---|---|
| `posing/rhythm_chart.gd` | Builds a routine (which pose on which beat) from a seed. |
| `posing/pose_scorer.gd` | Judges one player's presses, keeps score, combo and hype. No nodes, pure logic. |
| `posing/pose_off_match.gd` | Up to 4 scorers on one chart, bots, final standings and titles. |
| `posing/poser_rig.gd` | Placeholder cartoon bodybuilder drawn in code, with springy pose changes. |
| `posing/pose_library.gd` | The poses as joint angles. Add a pose here. |
| `posing/mirror_solo.gd` | Solo screen. |
| `posing/pose_off_scene.gd` | Pose-off screen. |
| `posing/crowd.gd`, `lane_highway.gd`, `beat_audio.gd` | Crowd, scrolling pose strip, placeholder beat and sounds. |
| `posing/input_setup.gd` | Creates the input actions at runtime, so nothing has to be added to the main game's input map. |
| `demo/` | The menu you see on F5. |

## Plugging into the main game

- **Start it:** add `preload("res://modules/mirror-posing/posing/mirror_solo.gd").new()` or `preload("res://modules/mirror-posing/posing/pose_off_scene.gd").new()` as a child, and listen to its `finished` signal (solo gives score/grade, pose-off gives the standings). Copy the `posing/` folder as-is.
- **Body system:** set `muscle`, `fat`, `oil` (0 to 1) on the solo scene before adding it, or on each `PoserRig`. `PoserRig.body_multiplier()` turns them into a score bonus (currently `1 + muscle × 0.3 + oil × 0.1`, a guess). When the real character exists, replace `PoserRig` with anything that has `set_pose(id)`, `punch()`, `mood` and `body_multiplier()`. The pose names in `pose_library.gd` map to animation names.
- **Co-op networking:** the routine and the bots come from one seed, so the host sends only the seed (`start_match(seed)`) and then each human press as `(player, lane, song_time)`, which every machine feeds into `PoseOffMatch.press()`. Scores come out identical everywhere (there's a test for this). The networking thread would own the actual sending.
- **Sound:** `beat_audio.gd` is a stand-in kick/hat loop. A real track just needs its BPM set in `BPM`.
- **Rewards:** the solo `finished` result has `grade` and `score` to pay out gym money, hype or confidence.

## Guesses to tune by playtesting

Timing windows (Perfect ±0.07 s, Good ±0.15 s), BPM (100 solo, 104 pose-off), routine length (16 bars, about 40 seconds), the body bonus formula, bot skill range, and crowd lines. All are constants at the top of their files.

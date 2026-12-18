# Gym NPC caricatures (Godot 4.3)

Six gym regulars with simple brains, funny text barks and slapstick reactions.
Bodies are placeholder capsules (colored shirt, head, a nose so you can see
which way they face). Self-contained: no other module is needed.

## Run it

1. Install Godot 4.3 (standard build, free): https://godotengine.org/download
2. Open Godot, click **Import**, pick `project.godot` in this folder.
3. Press **F5**.

Controls in the demo: **WASD** move, **SPACE** shove whoever is in front of you,
**Q** drop a dumbbell (knocks people over, everyone nearby reacts),
**E** re-rack the plates people left lying around. Top left shows each NPC's
state and how annoyed they are. Bottom left is a log of what they said.

## The cast

| NPC | What he does | What sets him off |
|---|---|---|
| Mirror Hog | Camps the mirror 20-30 s, flexes and compliments himself | Anyone standing between him and the mirror |
| The Grunter | 3 sets on the bench, every rep louder ("Hnn." up to "*windows rattle*") | Nothing. He annoys everyone else |
| Never Re-Racks | Loads 4-6 plates, does half a rep, walks off. Plates stay on the spot | Nothing. Other NPCs yell when they find his mess |
| Advice Guy | Finds the nearest player and follows them giving terrible tips | Nothing, he's having a great time |
| Rack Curler | Takes the squat rack to do curls | Anyone walking up to "his" rack |
| Gym Influencer | Puts a phone on the floor, films himself barely working out | Anyone walking through the shot |

Everybody shares the same reactions: knocked over (falls flat, slides, gets up
after 2-4 s and pretends it was on purpose), witnessing chaos nearby, being
annoyed by grunting, waiting for a taken machine. Get on someone's nerves
enough (shove them twice, stand in their shot) and they chase you yelling for
about 5 seconds, then give up ("You're lucky I'm cutting.").

## Changing the jokes

All lines are in `npcs/barks.gd`, grouped by NPC and by situation. Add or edit
lines freely; no code changes needed. If an NPC has no line for a situation it
uses the "generic" one.

## Files

- `npcs/gym_npc.gd` base NPC: state machine (IDLE, WALKING, ACTIVITY,
  KNOCKED_DOWN, GETTING_UP, ANGRY), barks, knockdowns, annoyance.
- `npcs/archetypes/*.gd` one file per caricature. A new one is ~40 lines:
  copy `squat_rack_curler.gd` and change the activity.
- `npcs/gym_spot.gd` a usable spot (mirror, bench, squat_rack, fountain,
  phone_spot, open_floor). Drop them into any level and NPCs find them.
- `npcs/npc_events.gd` autoload `NpcEvents`, the hook for other modules.
- `demo/` the test gym. `tests/` automated checks.

## Hooking up other modules

- Physics chaos: call `NpcEvents.report_chaos(position, strength, source)`
  for anything crashing down, or `npc.apply_hit(push_vector, who)` for a direct hit.
- Sound and UI: listen to `NpcEvents.npc_barked(npc, text, kind)`,
  `npc_knocked_down`, `npc_got_up`, `noise_made` (grunts, with loudness).
- Player: NPCs find players through the `"player"` group. Add your player
  node to that group.
- Body morph: swap the capsule built in `_build_body()` for the real
  character; `pulse()` (flex) and `bob()` (rep) are where animations go.
- Level: place `gym_spot.gd` nodes and set `show_placeholder = false`.
- Co-op (guess, not built yet): run NPC brains on the host only and sync
  position, state and bark text to clients. `rng_seed` makes behavior repeatable.

## Tests

```
godot --headless --fixed-fps 60 res://modules/npcs/tests/test_runner.tscn
```
Runs about 50 simulated seconds of gym in a few seconds. Last run: 20 of 20 passed.
(Headless Godot prints harmless `Parameter "m" is null` render warnings.)

## Known limits / guesses

- No pathfinding: NPCs walk in straight lines and slide along obstacles. Fine
  for an open gym floor; real levels will want a NavigationRegion3D.
- Knockdown is a fake tip-over, not a ragdoll. The physics module's ragdoll
  can replace it in `_tick_knocked_down()`.
- Never Re-Racks keeps piling plates on the same spot until someone re-racks.
- Barks are text only for now; the voice/sound thread can key off `kind`.

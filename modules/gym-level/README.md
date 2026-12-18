# Garage gym level (Godot 4)

The garage gym and the small block around it, for the co-op gym game.
Everything is built in code from simple shapes (boxes, cylinders, spheres) with a
bright cartoon look and ink outlines, so there are no art files to buy yet and
nothing binary to merge.

## Run it

1. Install Godot 4.5 or newer (free, godotengine.org). Tested with **Godot 4.5.1**.
2. Open Godot, click **Import**, pick `project.godot` in this folder.
3. Press **F5** (Play).

Controls in the preview:

| Key | Does |
|---|---|
| Hold right mouse + move | Look around |
| W A S D, Q / E, Shift | Fly, down / up, faster |
| 1 to 5 | Camera spots: street, inside from door, mirror corner, top-down plan, drone |
| U | Show / hide upgrade spots (green pads) |
| R | Show / hide roof |
| T | Day, sunset, night |
| H | Hide help text |

Screenshots of each view are in `screenshots/`.

## What's in it

- **Garage** (10 m wide, 12 m deep, open roll-up door): rubber floor mats, rafters,
  strip lights, windows, side door, "PUMP" neon sign over a 5 m mirror wall.
- **Equipment**: squat rack (with pull-up bar), bench press, deadlift platform,
  dumbbell rack (5 to 30 kg), spare bench, treadmill, pull-up/dip station,
  plate tree, protein fridge, boombox shelf, whiteboard ("LEG DAY"), kettlebells,
  big spinning fan, yoga mats, foam roller.
- **Loose physics props**: two plates and a medicine ball (RigidBody3D) for the chaos module.
- **Outside**: driveway with basketball hoop, fenced yard, two neighbour houses,
  two across the street, street with lane lines, sidewalks, trees, lamps (on at night),
  mailbox, hydrant, trash cans, two parked cars. "IRON DISTRICT" sign over the door.
- **10 upgrade spots** (green pads): cable machine, leg press, second cardio machine,
  tanning bed, wall poster, party lights, giant tire, sled lane, chicken grill, hot tub.

## For other modules (how to hook in)

Find things by Godot group. Nothing else in the level needs to be known.

| Group | Node | Meta |
|---|---|---|
| `player_spawn` | Marker3D x4 on the driveway, facing the garage | `index` |
| `exercise_station` | Node3D per station | `station`: squat, bench, deadlift, dumbbell, treadmill, pullup |
| `station_use_point` | Marker3D child of a station: where the player stands | `station` (also `eat` on the fridge) |
| `upgrade_slot` | Marker3D | `slot_id`, `category`, `footprint` (Vector2 m), `label`, `occupied` |
| `pose_spot` | Marker3D x3 in front of the mirror | |
| `mirror`, `food_spot`, `music_source`, `whiteboard` | Node3D | |
| `loose_prop` | RigidBody3D | |
| `barbell` | Node3D per barbell | |
| `night_light` | OmniLight3D street lamps | |

Functions on the level root (`res://modules/gym-level/level/gym_level.gd`):

- `get_player_spawns()`, `get_upgrade_slots()`, `get_upgrade_slot(id)`
- `place_upgrade(slot_id, node) -> bool` puts a bought item's scene on its spot (false if taken or unknown)
- `clear_upgrade(slot_id)`
- `set_upgrade_slots_visible(bool)`, `set_roof_visible(bool)`, `set_time_of_day("day" | "sunset" | "night")`

All solid things have collision (StaticBody3D), so characters and props can walk and land on them.
Physics engine is set to Jolt.

## Files

- `main.tscn` – the level scene (one node; the script builds the rest)
- `level/gym_level.gd` – layout, lighting, markers, upgrade spots, preview controls
- `level/props.gd` – each piece of equipment
- `level/outside.gd` – the street and neighbours
- `level/builder.gd` – shape helpers; `level/palette.gd` – colours and toon materials
- `level/shaders/outline.gdshader` – cartoon ink outline
- `tests/smoke_test.gd` – headless check

## Checks

```
godot --headless --path . --script res://modules/gym-level/tests/smoke_test.gd     # prints SMOKE TEST PASSED
godot --path . -- --shots=/tmp/shots                            # renders every camera view to PNGs
```

## Guesses (change freely)

- Upgrade spot ids and positions are placeholders until the shop module publishes its item list.
- "IRON DISTRICT" is the design doc's draft working title.
- The mirror shows a static reflection of the room (ReflectionProbe). Seeing your own
  character flex in it needs a real-time mirror camera, which belongs with the posing module.
- Sizes are roughly real-world metres; equipment is slightly chunky for the cartoon look.

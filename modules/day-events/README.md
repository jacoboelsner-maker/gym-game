# Day events and goals

Makes each in-game day feel different and gives you something to chase:

![plate avalanche event with the goals board](docs/avalanche.png)

- **One random funny event per day**: a plate avalanche, a protein shipment mix-up, a rival lifter
  laughing at your bench, a power outage, a pose-off dare from a mate, a 6 AM leaf blower,
  a ghost spotter, a food truck... 21 so far. A banner drops in, the feed tells the story,
  something happens (plates rain down, the lights go out, you lose energy, you find $20),
  and most events add a **BONUS** sticky note to the goals board with a cash reward.
- **Weekly goals**: two per in-game week (days 1-7, 8-14...), getting a bit harder each week.
- **Plate clubs**: the next plate club you're closest to (bench/squat/deadlift, 1 to 6 plates) sits on
  the goals board with your progress in kg. Reaching one fires the big PR popup, a cheer and a cash prize.
  The clubs come from `modules/content-data/data/milestones.json`.

Prize money goes into your shop wallet (25% to the gym fund, like every other earning).

## Add or change events (no coding)

Open `data/events.json` in any text editor. Copy one `{ ... }` event block, give it a new `id`,
and change the words. The notes at the top of the file list every effect and goal type.
`weight` is how often it comes up compared to others (2 = twice as often as 1).
`min_day` stops it from appearing too early. Weekly goals are in `data/weekly_goals.json`.

Run the checks afterwards; they catch typos like an unknown effect name.

## How it plugs in

`DayLife` (a Node) listens to the sim's signals (`set_finished`, `food_eaten`, `personal_record`,
`day_started`, `clock_changed`, `done_for_day_changed`). Glue in `game/gym_game.gd`:

```gdscript
life = DayLife.new()
life.setup(sim, player, level, save_path, shop_save_path)
add_child(life)
life.board_changed.connect(_emit_goals)   # board = daily goals + life.board_goals()
life.note("pose")                         # after a mirror routine (the sim can't see posing)
```

State saves to `<save_path>_events.json` (for the default save: `user://save_local_events.json`).

| File | What it is |
|---|---|
| `day_events/day_event_deck.gd` | `DayEventDeck`: loads the JSON, picks the day's event and the week's goals. Pure logic. |
| `day_events/day_goals.gd` | `DayGoals`: progress for bonus, weekly and plate-club goals; builds the board notes. Pure logic. |
| `day_events/day_life.gd` | `DayLife`: the scene side: fires events, applies effects, pays, saves. |
| `day_events/event_banner.gd` | The yellow event card that drops in at the top of the screen. |
| `data/events.json`, `data/weekly_goals.json` | The content. Edit these. |
| `tests/run_tests.gd` | Headless checks. |

## Co-op

- The day still flips only when everyone is done: DayLife never flips the day, it reacts to `sim.day_started`.
- Picks are seeded by `(world_seed, day)`. Set `life.world_seed` to the host's value before `add_child`
  on every client and everyone gets the same event at the same hour.
- Set `life.is_host = false` on clients: only the host spawns the avalanche plates (physics props
  would desync otherwise). Lights, sounds, energy and goals run on each client for their own player.

## Debug

- `life.force_event("power_outage")` fires any event right now.
- `life.fire_now()` fires today's event early.

## Tests

```
godot --headless --path . -s res://modules/day-events/tests/run_tests.gd
```

## Guesses (tune in playtests)

- About 1 day in 10 is a quiet day with no event.
- Rewards ($20 to $70 for bonus goals, $60 to $120+ for weekly goals) are guesses against the $120 job shift.
- Weekly targets (15 sets, 120 reps, 15 chicken breasts...) assume roughly 3 training days a week.
- Power outage dims every light in the level, including the sun. Looks dramatic; may be too dark.
- Morning events wait 2.5 seconds after waking so the "DAY N" banner shows first.

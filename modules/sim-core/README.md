# Gym Sim Core (prototype)

The single-player training sim for the gym game: lifts as a timing minigame,
9 muscle groups, fatigue, recovery, food and bulking (lots of boiled chicken),
sleep, plateaus, personal records, and save/load. Placeholder art only: the
character is a blob drawn from shapes that grow as you train.

![Day 41 of a dirty bulk](docs/screenshot_day41_dirty_bulk.png)

## Open and play (about 5 minutes)

1. Install **Godot 4** (standard version, not .NET) from https://godotengine.org/download.
   Tested on Godot 4.4.1. Any 4.4 or newer should work.
2. Open Godot, click **Import**, pick the `project.godot` file in this folder, then **Import & Edit**.
3. Press **F5** (or the Play button, top right).

### How to play
- Right panel: pick a lift, set the weight (it suggests ~70% of your max), click **Start set**.
- Each rep is three steps, all on **SPACE** (or left-click on the character):
  1. **Brace**: hold SPACE, the face goes red, let go when the meter is in the green.
  2. **Lift**: the yellow marker climbs the tall bar. Tap SPACE when it is in the green zone.
     Near failure the zone shrinks and the bar wobbles. Miss it when it is that hard and the rep fails.
  3. **Lower**: hold SPACE to lower slowly, let go when the blue meter is in the green.
- Press **R** to rack the bar (end the set). A failed rep ends the set on its own.
- Eat, pick a diet phase (Maintain, Bulk, Dirty Bulk, Cut), and sleep to grow.
  Muscle only grows overnight, and only as much as your protein, calories and sleep allow.
- **The day is a budget.** You wake at 7 AM. Every set and meal costs 30 minutes, a nap 1.5 h,
  a work shift 4 h. The top-left shows hours and sets left before 11 PM bedtime.
  Press **N** (or "I'm done: go to bed") to end your day. Going to bed early means more sleep and
  more growth. Stay up past 2 AM and you pass out on the spot (bad sleep).
- **Co-op rule:** the day only flips when every player is in bed. Click "Toggle fake co-op crew"
  to add 3 bots, go to bed, and watch it wait for them ("Waiting on Dave...").
- **Auto-train** runs 3 sets with a simulated player, handy for skipping ahead.
- The game auto-loads your save on start. Click **Save** to keep progress.

## Run the automated checks
From this folder, with the Godot binary on your PATH:

```
godot --headless --path . -s res://modules/sim-core/tests/run_tests.gd
```

It checks the minigame, growth, bulking, plateaus, save/load, and prints a
60-day pacing run (muscle sizes and lifts at day 4, 11, 31, 61).

## Files
| Path | What it is |
|---|---|
| `core/gym_sim.gd` | `GymSim`: the whole sim. No nodes, no art. This is what other modules use. |
| `core/gs_rep_minigame.gd` | `GSRepMinigame`: one rep's timing logic (brace, lift, lower). UI-free. |
| `core/gs_day_flow.gd` | `GSDayFlow`: flips the day only when every player is done. Glue for coop-net. |
| `core/gs_data.gd` | `GSData`: lifts, muscle groups, foods, diet phases. Edit numbers here. |
| `demo/` | The playable test scene with placeholder art. Throwaway. |
| `tests/` | Headless tests and a screenshot script. |

## Public API (for the body, networking, shop and chaos modules)

Everything lives on one `GymSim` object per character (`var sim := GymSim.new()`).
Class names are prefixed `GS`/`GymSim` so they won't clash when folders merge.

**Training**
- `start_set(lift_id, weight_kg) -> {ok, reason, relative_intensity}`
- `next_rep_params() -> {difficulty 0..1, technique 1..5, reps_in_reserve_hint, impossible}`, feed into `GSRepMinigame.start()`
- `commit_rep(result) -> {ok, success, reps, set_over}` with the minigame's `result`
- `end_set() -> summary` (reps, avg_form, grade S..D, stimulus per muscle, PRs, injury)
- `auto_set(lift_id, weight, target_reps, skill)` for bots and NPCs
- `current_1rm(lift_id)` (today, after fatigue), `base_1rm(lift_id)` (fresh)

**Food and bulking**
- `eat(food_id, servings, speed_skill 0..1) -> {eaten, events, stomach, bloat, ...}`.
  `speed_skill` is the hook for an eating minigame: better eaters fit more and bloat less.
- `eating_challenge_info(food_id)`: servings until full / until the body refuses, chew difficulty.
- `set_diet_phase("maintain" | "bulk" | "dirty_bulk" | "cut")`, `get_nutrition()`
- Bulking streaks stretch the stomach (fits more chicken over time). Chicken gets a running
  lifetime count for jokes and achievements.

**Day clock and action budget**
- Clock: `hour` (7.0 = 7 AM, 25.0 = 1 AM the same "day"), `clock_text()` -> "9:30 PM",
  `hours_left_today()` (until the 2 AM pass-out), `hours_until_bedtime()` (until 11 PM),
  `actions_left("set")`. Signal `clock_changed(hour, hours_left)`.
- Costs live in `GymSim.ACTIVITY_HOURS` (set, meal, nap, shop_trip, job_shift, cardio, posing, cook, hang_out).
- Other modules spend time with `do_activity(id, hours := -1)`, e.g. the shop calls
  `sim.do_activity("shop_trip")`. Check first with `can_do(id)` -> `{ok, reason, hours, hours_left}`.
  `start_set` and `eat` already check and spend time themselves.
- `set_done_for_day(true/false)`: into bed / back up (not after passing out). Signal `done_for_day_changed(done)`.
- `end_day()`: sleep from your bedtime until 7 AM, then overnight growth. Returns the report.
  Don't call it yourself if a `GSDayFlow` or coop-net is managing the day.
- `bed_quality` (0..1) is for the shop to raise with better beds.

**Co-op day flip ("the day doesn't flip until everyone is done")**
- Online, with coop-net: once per client, `GSDayFlow.bind_coop_net(coop_net, my_sim)`. It sends
  `set_day_done(done)` to coop-net when you go to bed or get up, and runs `my_sim.end_day()` on
  coop-net's `day_flipped`. coop-net keeps the flags and decides when to flip.
- HUD done button: connect `UiBus.day_done_requested` to `my_sim.set_done_for_day`.
- Offline / tests: `var flow := GSDayFlow.new()`, `flow.add_player(id, sim)` for each player.
  It flips once all are done. Signals `waiting_changed(done, total, waiting_on)` and `day_flipped(day, reports)`.
  Each player sleeps from their own bedtime, so the early sleeper still gets their full night.

**Low-level time**: `sleep(hours, quality 0..1) -> overnight report`, `pass_time(hours)`

**Body output** (for the morphing module): `get_body_snapshot()` returns
`{muscle: {group: 0..1}, pump: {group: 0..1}, body_fat 0..1, body_fat_pct, bloat 0..1, bodyweight_kg, chicken_total}`.
Listen to the `body_changed(snapshot)` signal instead of polling.

**Save**: `to_dict()` / `from_dict(d)` (plain JSON-safe data, also what networking can send),
`save_to_file(path)`, `load_from_file(path)`.

**Signals**: `set_started`, `rep_committed`, `set_finished`, `personal_record(lift, kind, value)`,
`plateau_detected(lift, hint)`, `injured(muscle, days)`, `food_eaten`, `comedy_event(id, text)`,
`day_started(day, report)`, `body_changed(snapshot)`.
`comedy_event` ids so far: `failed_rep`, `dropped_weight`, `too_full_to_lift`, `stomach_refuses`,
`meat_sweats`, `cluck`, `food_coma`, `chicken_100`, `dirty_bulk_start`, `bulk_week`, `passed_out`, `late_nap`.
Hook ragdolls, sounds and VO to these.

## How the sim works (short)
- **Stimulus**: reps close to failure with good form count most. Training a tired muscle gives less.
- **Growth** happens overnight: stimulus x protein x calories x sleep x distance from genetic ceiling.
  Lost muscle comes back twice as fast (muscle memory). Untrained for 7+ days slowly shrinks.
- **Strength** = muscle size (70%) + neural skill from heavy sets (30%) + technique stars (up to +10%).
- **Plateaus**: 4 sessions on a lift with no new best triggers a hint. Doing the same rep range
  over and over makes a lift "stale"; light deload sets or a new rep range fix it.
- **Fat** follows the calorie balance (sped up 2x). Bloat is temporary belly from overeating.
- **Injuries** are rare and come from bad form, fatigue, heavy weight and failed reps. 2 or 7 days.

## Guesses to tune in playtests
All numbers are first guesses. The biggest ones:
- Pacing: in the 60-day test run a decent player goes from 5% to roughly 55-70% muscle,
  bench 47 kg to ~145 kg. That is fast on purpose (visible change every session) but strength
  may be too fast. Constants are at the top of `core/gym_sim.gd`.
- Lift numbers (starting and elite 1RMs) and food values in `core/gs_data.gd`.
- Minigame timing windows at the top of `core/gs_rep_minigame.gd`.
- Day length and activity costs: about 16 sets plus meals fit in a day. Energy runs low by late evening.
- Only 8 lifts so far (no cardio yet), no supplements or vices yet, no spotter.

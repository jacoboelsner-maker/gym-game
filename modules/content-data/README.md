# Content data: exercises, body stages, milestones, food, day clock, progression

Game content as plain JSON that any module can load (`JSON.parse_string(FileAccess.get_file_as_string(path))` in Godot).
No code depends on it yet. **Every number is a first guess** unless the README says otherwise. Tune in playtests.

`data/` is the source of truth. `sheets/` holds CSV copies for reading in a spreadsheet (regenerate with `python3 tools/export_csv.py`).

## Files

| File | What's in it | Who reads it |
|---|---|---|
| `data/exercises.json` | 13 lifts + 2 cardio + warm-up. Muscle shares, start/elite 1RM, **minutes per set**, energy per set, funny gym name, fail lines, equipment (shop item id) | sim-core, shop, HUD, NPC barks |
| `data/muscle_groups.json` | The 9 sim muscle groups with nicknames, and how to fill body-morph's 11 stats (forearms, neck) from them | body-morph |
| `data/body_stages.json` | 10 named body stages ("Fresh Meat" to "Mythical Mass Monster") by average muscle, fat-% tags ("Fluffy", "Shredded"), special titles ("Certified Dad Bod", "Skipped Leg Day") | HUD, mirror posing, NPCs |
| `data/milestones.json` | Plate clubs (1 to 6 plates), total clubs, bodyweight goals, first-hour hooks, chicken count milestones, co-op crew goals. Each has a target day and rewards | HUD, shop (rewards) |
| `data/pr_messages.json` | PR popup lines by kind and size, crew feed, plate club and stage-up banners, plateau hints | HUD (pr_popup), co-op feed |
| `data/foods.json` | 23 foods (the 8 sim-core ones unchanged plus 15 new), **minutes to eat**, price, chicken math table, 4 sample days of eating | sim-core, shop |
| `data/day_clock.json` | **Jacob's day limit**: day runs 06:00 to midnight, time cost of every action (set, meal, shop visit, job, travel, posing), late-night penalties, 02:00 pass-out, energy rules, example day budgets | sim-core clock, HUD, co-op |
| `data/progression.json` | Proposed sim-core tuning (fixes the too-fast bench), target curves per day, reward cadence, economy (jobs and pay), difficulty levers | sim-core, shop |

## The day clock (Jacob's rule: each set uses part of the day)

- A day has 1,080 in-game minutes (06:00 to 24:00). A working set costs 6 to 12 minutes depending on the lift, a meal 1 to 45, a shop visit 30, a job shift 240.
- Energy is the second limit: 100 a day, 1.5 to 7 per set, 15 per shift. About 18 to 22 sets fit in a day. Fatigue means sets past the 4th or 5th on one muscle in a day give much less growth, so cramming doesn't pay.
- Staying up past midnight costs sleep quality and tomorrow's energy. At 02:00 you pass out (ragdoll).
- A normal day (a shift, 14 sets, 4 meals) uses about 560 of 1,080 minutes. See `budget_examples` in the file.

## Pacing check (tools/pace_sim.py)

A Python port of sim-core's growth and strength maths with the day clock added. A simulated player works 5 shifts a week, trains 3 of every 4 days (push/pull/legs) and eats to target. Run `python3 tools/pace_sim.py [--current] [--player casual|decent|tryhard] [--days N] [--csv file]`.

Decent player, proposed tuning (1 in-game day is about 25 real minutes):

| Day (real hours) | Avg muscle | Body stage | Bench | Squat | Deadlift |
|---|---|---|---|---|---|
| 5 (2 h) | 0.11 | Noodle With Potential | 56 | 73 | 82 |
| 31 (13 h) | 0.35 | Certified Lifter | 88 | 109 | 124 |
| 61 (25 h) | 0.52 | Walking Protein Shake | 107 | 135 | 152 |
| 121 (50 h) | 0.70 | Gym Legend | 143 | 178 | 201 |

Current sim-core constants in the same run: bench 131 kg at day 61 and 171 kg at day 121. The proposal cuts bench at day 61 by about 25 kg. Body growth stays about the same, because it was already on target.

All 9 body stages through Gym Legend land within 3 days of their target. Plate clubs and total clubs had their target days set from this run. Milestones come every 1 to 4 real hours for the first 15 hours, then every 3 to 6 hours.

Output curves are in `output/pacing_*.csv` (decent, casual, tryhard, current sim-core).

## Proposed sim-core changes (not applied, that module is another thread's)

In `progression.json` → `sim_tuning_proposal`:
1. `GROWTH_RATE` 0.004 → 0.0036, plus **newbie gains**: overnight growth ×1.5 on day 1, fading to ×1.0 by day 14.
2. Neural gain per set 0.006 → 0.04 (it still levels off on its own). Early strength comes from skill.
3. `base_1rm`: strength = 0.8 × muscle^2.8 + 0.2 × neural (was 0.7 × muscle^1.3 + 0.3 × neural). Late strength follows body size.

## Guesses and open questions

- **Everything is a guess.** The pacing sim is a port, not sim-core itself. Its form/rep model is a simplified version of `GSRepMinigame.simulate_rep`. Verify in Godot after the change.
- 1 in-game day is about 25 real minutes (the design doc says 20 to 30).
- **Casual players are slow**: a casual player (sloppier form, less food and sleep) progresses at about 40% of the decent player's pace. The `casual` difficulty lever (growth ×1.5) brings that to about 60%. Is that what friends goofing around should get?
- A tryhard player is about 2× faster than decent and reaches Gym Legend by around day 62 (26 h).
- The simulated player bulks forever, so body fat creeps to about 23% by day 200. Real players will cut.
- Pull-ups and dips use a bodyweight-plus-load mode that sim-core doesn't have yet. The pacing sim skips them.
- Bench 1-plate lands at about 4 hours, not 2. Lower bench `base_1rm` or the club if that feels slow.
- Job pay, food costs and milestone money are rough. They aim for a gym upgrade every session or two and the full garage gym in about 80 to 100 in-game days.
- Co-op: one shared clock or one per player is still an open design question. The time costs work either way.

## Tools

- `tools/validate.py`: checks JSON, unique ids, increasing thresholds and plate math, and that equipment exists in the shop's `items.json` and foods/lifts in sim-core's `GSData`. Currently 0 failures.
- `tools/pace_sim.py`: the pacing simulation above.
- `tools/export_csv.py`: refreshes `sheets/*.csv`.

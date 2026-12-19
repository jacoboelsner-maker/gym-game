# The game loop (one page)

**One sentence:** train all day on a clock, then the whole crew poses and votes
for the **SWOLELORD**, then you sleep and your body grows.

## A day

```
  WAKE UP (7 AM)  ->  LIFT / EAT / POSE, any order, all on one clock  ->  press N
        ^                                                                    |
        |                                                                    v
   GAINS SHOW UP  <-  SLEEP  <-  CROWN THE SWOLELORD  <-  POSEDOWN VOTE (everyone in bed)
```

| Verb | Where | What it gives you | Goal on the board |
|---|---|---|---|
| **LIFT** | any station (E) | strength, PRs, muscle that grows overnight | do 3 sets |
| **EAT** | the fridge (E) | fuel; protein turns today's training into muscle | 3 protein meals (20 g+) |
| **POSE** | the mirror (E) | pump, tips, and a head start at tonight's vote | flex once |

- Every goal you tick pays **$40**, all three in one day pays **$40 more**.
  Mirror tips and the Swolelord's **$100** prize add to that.
- Money goes to the **shop** (B, costs 1 hour): supplements, oil, clothes, gym upgrades.
  Those make the next days' lifting, eating and posing better.
- The day only flips when **everyone** has pressed N. Stay up past 2 AM and you pass out.
- At night every poser gets a stat card, everyone votes (never for yourself), the
  winner wears the crown all next day. Last place wakes up Hungry (+15% gains).

## The gas tank (energy)

The clock says how long your day is. **Energy** says how much lifting fits in it.

- Every set burns energy: a flat 3, plus more for heavy and long sets (the
  station prompt shows the cost, like `CHEST FRESH  -9 ENERGY`).
- **Food refills it**: about +1 energy per 50 kcal, up to +15 a meal. A nap (1.5 h) gives +25.
- Below 25 energy you're **on fumes**: sets only count 60-100% until you eat.
- Each muscle is **FRESH**, **TIRED** or **COOKED**. Sets on a cooked muscle are
  **junk sets**: they barely grow anything. Switch muscles, or rest and eat.
- Result (guesses to playtest): a full tank with no food fits about 12-13 normal
  sets; eating through the day gets you about 18. The clock alone would allow 32.

So every set is a small choice: which muscle, how heavy, eat now or push on.
Numbers: `ENERGY_*` and `FATIGUE_*` at the top of `modules/sim-core/core/gym_sim.gd`.
Words: `game/gas_tank.gd`.

## Tonight's theme

Every morning has a **theme** for tonight's posedown, picked from the day number
(so everyone in co-op gets the same one). Eight themes, no repeats in an 8-day run:
LEG NIGHT, CHEST DAY NIGHT, BACK ATTACK, ARMS RACE, PUMP NIGHT, HEAVY METAL,
PR HUNTERS, CHICKEN NIGHT.

- The theme's goal sits on the goals board, like `LEG NIGHT: 3 leg sets`.
- Hit it and you go on stage with a **theme bonus** (+0.12 on the jacked score,
  a guess): the bot and NPC judges rate you higher, your stat card gets a gold
  `* LEG NIGHT DONE *` line, and judges' reasons can mention it.
- Humans still vote for whoever they want. The theme gives them a reason.
- Code: `game/night_theme.gd`. Test: `godot --headless --path . -s res://tests/night_theme_test.gd`.

## The long game: ranks and the Big Show

**Ranks** come from your **Big 3 total**: squat + bench + deadlift (your fresh
1RM, in kg). It only goes up when you really train. The goals board always shows
the next rank, how close you are and what it unlocks. Ranking up gets a fanfare
and new items in the shop. (All numbers are guesses to playtest.)

| Rank | Big 3 total | Unlocks in the shop |
|---|---|---|
| Twig | start (~185 kg) | the basics |
| Noodle | 225 kg | stringer tank, tiny shorts, glitter oil |
| Gym Rat | 300 kg | lifting belt, knee sleeves, lifting shoes, posing trunks |
| Unit | 375 kg | gold chain, selfie ring light, steroid starter cycle |
| Absolute Unit | 475 kg | infinite shaker, heavy steroid cycle |
| Mythic Swole | 600 kg | bragging rights |

The playtest robot (a steady player) is a Noodle around day 4, Gym Rat around
day 18, and Unit around day 28.

**The Big Show**: every 7th night. The posedown is billed as THE BIG SHOW, the
prize is doubled ($200), and the week's top Swolelord goes on the Wall of Swole.

Code: `game/swole_rank.gd`. Test: `godot --headless --path . -s res://tests/swole_rank_test.gd`.

## Why each piece is there

- **Lifting** is the sim: real weights, real progress, the rep minigame.
- **Eating** is the "fuel" half of the sim, and the boiled chicken jokes.
- **Posing** is the comedy, and it feeds the vote.
- **The vote** is the friends part: a reason to end every day together.
- **Money** only comes from playing the loop, and only buys things that help the loop.

## What got trimmed (December 2026)

Everything below is switched off in `game/daily_loop.gd`, not deleted. Flip the
`true`/`false` at the top of that file to bring one back.

| Trimmed | Why | Switch |
|---|---|---|
| J: work a 4-hour shift for $120 | Four hours of nothing, outside the loop. Goals pay instead | `JOB_SHIFT` |
| CHAOS slider at the top of the screen | Screen clutter. Chaos stays at "spicy"; `+` / `-` still change it | `SHOW_CHAOS_SLIDER` |
| Weekly goals on the goals board | Too many sticky notes. Today's 3 goals + today's event + the next plate club is enough | `SHOW_WEEKLY_GOALS` |
| Fridge: 11 foods -> 5 | Scrolling through near-identical foods. Each of the 5 now has a job | `FRIDGE` |
| STAMINA bar in the HUD | Started at 0 and nothing you did today changed it in a way you could see | (hud.gd stat list) |
| "Eat 3 chicken breasts" | Now "3 protein meals": any food with 20 g+ protein counts, chicken still the star | `PROTEIN_MEAL_G` |

Still in the game but not part of the core loop (extras): F2 swap character,
F3 AI swole mates, F4 gym regulars (NPCs), R flop over, throwing plates, random
daily events, plate clubs, Wall of Swole.

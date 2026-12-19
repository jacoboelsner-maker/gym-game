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

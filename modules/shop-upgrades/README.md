# Shop and gym upgrades (Godot 4.3)

The money, shop, inventory, crew gym upgrades and save/load for the gym game.
It is a self-contained Godot project with a playable demo screen.

![demo](screenshot.png)

## Try it (no coding needed)

1. Download Godot 4.3 (free, standard version, not .NET): https://godotengine.org/download
2. Open Godot, click **Import**, pick `project.godot` in this folder.
3. Press **F5** (or the Play button).
4. Click "Work a shift" to earn money, "Win crew event" to fill the gym fund, then buy stuff.
   "Wait 1 hour" and "Sleep 1 day" move the clock so you can watch oil, weed and steroid cycles wear off.
   Hover an item to see its exact effects.

## Change items and prices

All items live in `shop/data/items.json`. Copy an existing item and edit it. No code changes are needed
for new items. After editing, run the tests (below) to catch typos.

Item fields:

| Field | Meaning |
|---|---|
| `id` | Unique name used in code and saves. Don't rename after release. |
| `category` | `equipment`, `upgrade`, `decor` (paid by the shared gym fund) or `supplement`, `substance`, `clothes`, `oil`, `funny` (paid by one player) |
| `price`, `name`, `description` | Shown in the shop |
| `buyable` | `false` for things the crew starts with |
| `effects` | List of `{stat, op, value}`. `op` is `add` or `mul`. Applied while the crew owns it, while it's worn, or while a consumable is active |
| `consumable`, `duration_hours` | Used up on use; effect lasts this long |
| `delay_hours` | Effect starts later (the brownie) |
| `exclusive_group` | Only one active per group; using another replaces it (oils, stims) |
| `no_overlap` | Can't use again until the effect and its comedown are over (steroid cycles) |
| `after` | Comedown effect that starts when the main effect ends |
| `overuse` | Extra effect if used `uses` times within `window_hours` |
| `permanent` | Long-lasting stat change, e.g. `long_term_health` |
| `flags` | Visual/state tags for other systems: `acne`, `hazy_screen`, `oiled`, `detectable_gear`, ... |
| `requires` | Item ids needed first. `requires_unlock` needs a gym unlock |
| `upgrade_of` | This crew item replaces that one (its effects and unlocks stop counting) |
| `unlocks` | Keys like `exercise:leg_press`, `chaos:treadmill_launch`, `chaos_mode:pose_off`, `zone:posing_stage` |
| `slot` | Clothes slot: `top`, `bottom`, `feet`, `belt`, `knees`, `head`, `neck` |
| `use_action`, `prop`, `emote` | For funny items: tells other systems what to do when used |
| `share_effects_with_crew`, `cooldown_hours` | Megaphone hypes everyone; shaker has a cooldown |

## Run the tests

```
godot --headless --path . -s tests/run_tests.gd
```

Prints `78 passed, 0 failed` today. Exit code 0 means all passed.

## For the other parts of the game (public API)

`Shop` is an autoload (see `project.godot`). To use it in the main game, copy the `shop/` folder and add
the autoload line `Shop="*res://modules/shop-upgrades/shop/shop.gd"`. Player ids are Strings (Steam id or peer id).
Every action returns `{"ok": bool, "reason": String}`; `reason` is player-facing text.

**Sim core (clock, jobs, training):**
- `Shop.advance_time(hours)`: call from the game clock.
- `Shop.earn(pid, amount)`: job pay. 25% goes to the gym fund automatically (`Shop.crew_cut`).
- `Shop.add_crew_money(amount)`: team prizes.
- `Shop.get_stat(pid, "muscle_gain_mult")`: multiply your numbers by this. Stats ending in `_mult` default to 1.0, others to 0.
  Stats used so far: `muscle_gain_mult`, `strength_mult`, `recovery_mult`, `fatigue_rate_mult`, `injury_risk_mult`,
  `stamina_add`, `form_stability_add`, `reaction_speed_mult`, `mood_add`, `sleep_quality_add`, `calories_add`,
  `protein_g_add`, `appetite_mult`, `calorie_burn_mult`, `max_load_kg`, `rage_fight_chance_mult`.
- `Shop.has_unlock("exercise:leg_press")`, `Shop.get_unlocks()`: which exercises the gym supports.
- `Shop.get_permanent_stat(pid, "long_term_health")`.

**Body morphing and visuals:** `Shop.get_flags(pid)` / `Shop.has_flag(pid, "acne")`,
`get_stat(pid, "shine_add")`, `get_stat(pid, "tan_add")`, `Shop.get_equipped(pid)` (slot -> item id),
signals `effect_started`, `effect_ended`, `equipment_changed`.

**Chaos physics:** `get_stat(pid, "slip_chance_add")` (body oil, flip-flops), signal
`item_used(pid, item_id, action, item)` with actions `spawn_prop`, `place_trap`, `air_horn`, `emote`, `hype`, `drink`, `consume`;
`unlocked` signal and `chaos:` / `chaos_mode:` unlock keys.

**Posing:** `get_stat(pid, "posing_score_mult")`, `followers_mult`.

**Networking:** the shop holds plain data, so the host can own it. Suggested setup: clients send
"buy/use/equip" requests by RPC, the host calls the same `Shop` function and replicates `Shop.to_dict()`
(or just the changed player) on `state_changed`. Nothing here does networking itself.

**Save/load:** `Shop.save_game(path)`, `Shop.load_game(path)` (JSON, default `user://shop_save.json`),
`Shop.to_dict()` / `Shop.from_dict()` to embed in a bigger save, and `export_player` / `import_player`
if the crew picks "each player carries their own character between worlds". Items deleted from the
JSON are dropped from old saves instead of crashing.

**UI:** `ShopUI` (`shop/ui/shop_ui.gd`) is a placeholder screen built in code; set `player_id` and add it to the scene.
The HUD thread can restyle or replace it; it only calls the public API.

## Guesses to confirm

- **Money model (guess):** each player has their own wallet, plus one shared gym fund. Gym equipment, upgrades and
  decor come out of the gym fund; personal items out of your own wallet. 25% of every paycheck goes to the gym fund
  automatically, and anyone can chip in more.
- **All prices and effect sizes** are first-pass guesses. A full gym costs about $14,000 of crew money
  (the design doc wants it to take most of the 3 to 6 hour first release).
- 59 items: 11 equipment, 7 upgrades, 5 decor, 6 supplements, 4 substances, 13 clothes, 4 oils and tans, 9 funny items.
- Steroid cycles last one in-game week and can't be stacked or chained past the comedown.
- No selling items back yet. No real-money shop, ever (per the design doc).

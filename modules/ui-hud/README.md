# Gym game: menus and HUD (Godot 4)

Self-contained UI module. Runs on fake data, no other module needed. No image, font or sound
files: the whole loud cartoon look is drawn in code, so nothing can go missing.

![HUD with PR flash](screenshots/5_pr_popup.png)

## Run it
1. Install Godot 4.3 or newer (standard build, not .NET).
2. Open Godot, click **Import**, pick `project.godot` in this folder, then press **F5**.
3. Main menu -> **HOST A GYM** -> fake friends join and ready up -> ready up yourself -> **HIT THE GYM!**

In the demo game scene: `N` = I'm done for the day, `P` = fake PR flash, `G` = goal progress, `F` = funny feed line,
`E` = show/hide an interaction prompt, `Esc` = pause menu.

Tested (2026-12-18, Godot 4.3): `godot --headless --path . res://modules/ui-hud/tests/smoke_test.tscn` prints
`ALL UI SMOKE TESTS PASSED` (22 checks). Screenshots come from
`xvfb-run godot --path . res://modules/ui-hud/tests/screenshots.tscn -- ./screenshots`.

## What's here
| Screen | File | Notes |
|---|---|---|
| Main menu | `ui/menus/main_menu.gd` | name box, Host, Join (6-letter gym code popup), Settings, Quit, random taglines |
| Lobby | `ui/lobby/lobby.gd` | 4 colored seats, ready-up, gym code + copy, invite, host-only gym pick + chaos slider, start when all ready |
| HUD | `ui/hud/hud.gd` | stats panel, money, day clock, chaos meter, goals cork board, crew list, event feed, prompt |
| PR flash | `ui/hud/pr_popup.gd` | spinning starburst "PR!", lift + weight, random shout, screen flash, queues multiple PRs |
| Done for the day | `ui/hud/hud.gd` (crew panel) | Co-op rule (Jacob): the day only flips when EVERY player is done. Button + `N` key, crew list shows DONE / LIFTING, "Waiting on 2 bros...", big DAY 2 banner on flip. Clock holds at 11:59 PM until then |
| Goals | `ui/hud/goals_board.gd` | sticky notes, progress x/y, red check, "DONE!" stamp |
| Pause | `ui/menus/pause_menu.gd` | does NOT pause the world (co-op), resume / settings / invite / leave |
| Settings | `ui/menus/settings_menu.gd` + `ui/settings.gd` | audio, video, UI size, screen shake, mouse, PR popups on/off, reduce flashing. Saved to `user://settings.cfg` |
| Theme | `ui/theme/ui_theme.gd`, `ui_fx.gd`, `backdrop.gd` | colors, chunky outlined boxes, wobble/pop/shake tweens, spinning sunburst |

## Wiring it to the other modules
Everything goes through the `UiBus` autoload (`ui/ui_bus.gd`). The UI never calls the game directly.

Game -> UI (emit these):
```gdscript
UiBus.stat_changed.emit("strength", 42.0, 100.0)   # ids: strength, stamina, energy, hunger, pump
UiBus.report_pr("Big Dave", "Bench Press", 225.0, "LB")
UiBus.chaos_changed.emit(0.7)                     # 0..1, host value synced to clients
UiBus.goals_changed.emit([{id="bench", text="Bench 3 sets", progress=1, target=3}])
UiBus.money_changed.emit(350)
UiBus.clock_changed.emit(day, hour, minute)
UiBus.crew_changed.emit([{name="Dave", color_index=1, pump=0.6, is_host=false, done_for_day=false, is_local=false}])
UiBus.day_flipped.emit(2)                         # host flips the day once everyone is done
UiBus.feed_message.emit("Dave got launched by the cable machine", Color.WHITE)
```
UI -> game (listen to these): `host_requested`, `join_requested(code)`, `start_requested(lobby)`,
`chaos_requested(value)`, `leave_requested`, `day_done_requested(done)` (send to host; host flips the day when all are done), `ui_sound(kind)` (kinds: hover, click, pr, goal, back:
the sound module should hook this).

Networking: set `use_fake_backend = false` on the lobby and call `lobby.set_players([...])`.
Game scene: instance `ui/hud/hud.tscn` under a CanvasLayer, and delete `demo/fake_game.gd`.
Other settings: read `Settings.get_value("screen_shake")` etc. and listen to `Settings.changed`.

## Guesses (change freely)
- Title "IRON DISTRICT" is the design doc's working title.
- Stat list (strength, stamina, energy, fuel, pump) is a guess; the sim module owns the real list.
- Chaos slider is host-only, live in the HUD and in the lobby, 0..1 with 5 named levels (CHILL to FULL SEND).
- Gym names in the lobby and all jokes/taglines are placeholders.
- Uses Godot's built-in font (made bolder). A chunky licensed font (~$0-$30) would be the cheapest big visual upgrade.
- Lobby portraits are smiley placeholders until the body module can render a face.

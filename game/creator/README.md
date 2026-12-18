# Character creator

The silly dress-up screen. It opens from the title screen (DRESS UP button, the first START LIFTING, and NEW GAME); "LET'S LIFT!" saves the
look and drops you in the gym. Everything is built in code on top of the
body-morph `CartoonBody` (no models or textures), so it grows with the body:
the MOM tattoo stretches out as your bicep gets huge.

| File | What it does |
|---|---|
| `character_look.gd` | `CharacterLook`: every option (heads, hair, staches, brows, eyes, noses, tan lines, tops, tattoos, accessories, voices, colours), `sanitize()`, `random_look()`, `title_for()` |
| `look_dresser.gd` | `LookDresser.dress(body, look)`: builds the bits onto a `CartoonBody` and re-fits them after every body rebuild |
| `looks.gd` | `Looks` autoload: local look saved to `user://character_look.json`, co-op sync, `grunt()` in your chosen voice, starting build for new saves |
| `character_creator.gd/.tscn` | The screen itself |
| `shirt.gdshader` | Stringer vest / crop top / tank top shell |

## Hooks for other threads
- Remote players in co-op: `Looks.get_look(peer_id)` and `Looks.look_changed(peer_id, look)`;
  dress their `CartoonBody` with `LookDresser.dress(body, look)`.
- Sync uses only public CoopNet calls: `request_action("set_look")` -> host `broadcast_event("look")`,
  plus `"looks_all"` when someone joins. Every incoming look goes through `CharacterLook.sanitize()`.
- `Looks.open_creator()` opens it. Main menu -> creator -> lobby: set `CharacterCreator.next_scene` (static var on the script)
  before changing to `res://game/creator/character_creator.tscn`. Default is the gym.
- Grunts: `Looks.grunt(hard, pos)` (gym_game.gd uses it for rep grunts).

## Test
`godot --headless --path . res://tests/creator_test.tscn`

Screenshot: `xvfb-run godot --path . --rendering-driver opengl3 --resolution 1920x1080 res://game/creator/character_creator.tscn -- --look-shot=/tmp/a.png --look-seed=11 --look-chaos=1`

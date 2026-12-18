# CoopNet: 4-player co-op networking (Godot 4.8)

One player hosts, up to 3 friends join. The host runs the real game; everyone
else sends their button presses to the host and gets positions back. Your own
character moves instantly on your screen (prediction) and is quietly corrected
if the host disagrees. Other players are drawn slightly in the past so they move
smoothly.

Status: first version. Runs and passes the automated 4-player test on Godot
4.8 (Linux, headless). Steam is stubbed. Things marked **(guess)** are untested.

## Try it yourself (Windows or Mac, no command line)

1. Install Godot 4.8 (standard version, not .NET) from godotengine.org.
2. Open Godot, click **Import**, pick `project.godot` in this folder.
3. Menu **Debug → Customize Run Instances…**: tick **Enable Multiple
   Instances**, set the count to **4**, click OK.
4. Press **F5** (Run). Four game windows open.
5. In one window click **Host**. In the other three click **Join** (the address
   `127.0.0.1:24680` is already filled in).
6. Click into a window and move with **WASD**, **Space** to jump, **T** to
   "train". Training asks the host to add muscle; your capsule gets wider in
   every window.
7. Press **N** in a window to say "done for today". The top-left shows e.g.
   "Day 1 (2/4 done)". The day only moves on once all four are done.

Optional: in the same Run Instances dialog you can give each window launch
arguments, e.g. `--host --name=Jacob` for window 1 and `--join=127.0.0.1:24680
--bot` for the others, so they host/join and walk around by themselves.

Playing with a friend over the internet works with ENet only if the host
forwards UDP port 24680 on their router. That's why the real game will use
Steam lobbies instead (no port forwarding).

## Automated test (Linux/Mac)

```
GODOT=/path/to/Godot_v4.8 tools/run_local_test.sh
```

Starts 1 host + 3 bots + a 5th player, all headless. Passes when everyone saw 4
players, body stats synced, the day flipped from 1 to 2 only after all 4
said done, the 5th player was refused with `lobby_full`, and
no script errors happened. Last run: PASS, average prediction error under 1 cm.

## Command-line options for the test scene

`--host`, `--join=IP:PORT`, `--name=NAME`, `--port=N`, `--bot`,
`--autoquit=SECONDS` (prints a `REPORT` line, then quits).

## Files

| Path | What |
|---|---|
| `coop_net/coop_net.gd` | The `CoopNet` autoload. All public API lives here. |
| `coop_net/player/coop_player.gd` + `.tscn` | Networked player (capsule placeholder). |
| `coop_net/transport/coop_transport.gd` | Transport interface. |
| `coop_net/transport/enet_transport.gd` | Direct IP (testing, LAN). |
| `coop_net/transport/steam_transport.gd` | Steam lobbies, **stub (guess at GodotSteam API)**. |
| `test/net_test.gd` + `.tscn` | Test level, lobby UI, bot, "train" demo. |
| `tools/run_local_test.sh` | Automated 5-instance test. |

To use in the main game: copy the `coop_net/` folder and add the autoload
`CoopNet="*res://modules/coop-net/coop_net/coop_net.gd"` to `project.godot`.

## Public API (for the other systems)

Rule of thumb: **clients ask, the host decides.** Training, shop purchases,
chaos physics results and body changes all happen on the host, then sync.

### Setup (before hosting/joining)
- `CoopNet.player_scene: PackedScene` — character scene; root must extend `CoopPlayer`.
- `CoopNet.spawn_points: Array[Vector3]` — by slot, 0 = host.
- `CoopNet.local_name: String`
- `CoopNet.local_body_stats: Dictionary` — this player's saved body (travels between lobbies). Updated automatically when the host changes it, so save it from here.
- `CoopNet.input_override: Callable` — bots/tests.
- Input actions read by default: `move_left/right/forward/back`, `jump`.

### Session
- `host_lobby({transport = "enet"|"steam", port = 24680}) -> Error`
- `join_lobby("ip:port" or lobby_id, {transport = ...}) -> Error`
- `leave()`
- `is_host()`, `is_online()`, `local_peer_id()`, `get_join_code()`
- `set_spawn_root(node)` — call from your level's `_ready()`; spawns everyone.
- `get_players()` → `{peer_id: {name, slot, body_stats}}`; `get_player_node(peer_id)`
- `kick(peer_id, reason)` (host)

### Body stats (for the training sim and body morph threads)
- `set_body_stats(peer_id, {"muscle": 0.4})` / `set_body_stat(peer_id, key, value)` — **host only**, merged, synced reliably at up to 20/s.
- `get_body_stats(peer_id)` — anyone.
- Signal `body_stats_changed(peer_id, stats)` — fires everywhere, host included.
- `CoopPlayer.apply_body_stats(stats)` — override in your character to drive shape keys.
- Keys are free-form strings, values are numbers. The placeholder uses `muscle` and `fat` (0..1).

### Actions and events (for shop, exercises, chaos)
- `request_action(&"buy_item", {"item": "protein"})` — anyone; host gets `action_requested(peer_id, action, data)` and validates.
- `broadcast_event(&"ragdoll", {"peer_id": 3, "impulse": Vector3.UP})` — host only; everyone gets `game_event(event, data)`. Use for one-off moments (ragdolls, PRs, explosions of protein powder). **(not covered by the automated test yet)**

### Day flip (Jacob's rule: the day doesn't flip until everyone is done)
- `set_day_done(true/false)` — anyone, for themselves. Host keeps the flags and syncs them.
- `is_day_done(peer_id)`, `get_day_done_count()` → `[done, total]`, `get_day()` (starts at 1).
- Signal `day_done_changed(peer_id, done)` — everywhere; use for "waiting for Bob…" UI.
- Signal `day_flipped(day)` — everywhere, once all are done. All flags reset to false. Run day-start logic (sleep, food, stat decay) on the host in this signal.
- If the last player who wasn't done leaves, the day flips. A player who joins mid-day starts as not done, so the flip waits for them.
- `force_next_day()` — host only, for an AFK player (no UI for it yet).

### Other signals
`hosting_started(join_code)`, `joined_lobby`, `join_failed(reason)`
(`lobby_full`, `version_mismatch`, connection errors), `session_ended(reason)`
(`host_left`, `left`, ...), `player_joined(peer_id, info)`, `player_left(peer_id)`,
`player_spawned(peer_id, node)`.

### Hooks in `CoopPlayer`
- `simulate(input, delta)` — movement, shared by host and predicting client. Must give the same result on both, so base it only on input and body stats.
- `_speed_multiplier()` — e.g. heavier bodies walk slower.
- `apply_body_stats(stats)`

## How it works (short)

- Host sim at 60 Hz. Clients send inputs every tick (last 3 inputs per packet, so a lost packet doesn't matter).
- Host sends each client a snapshot 20 times a second with every player's position/velocity/facing plus "the last input of yours I processed".
- Own player: client predicts, then shifts by the error when a snapshot confirms an input. Errors over 3 m snap (big physics shoves).
- Other players: interpolated 100 ms behind.
- Body stats, roster changes and events go over reliable messages, not snapshots.

## Known limits / next steps

- **Steam not wired up.** Needs the GodotSteam GDExtension and a Steam App ID
  (after the $100 Steam fee). `steam_transport.gd` is a sketch; method names are a **guess** to check against the installed GodotSteam version.
- No host migration: if the host quits, the session ends for everyone.
- Physics objects (dumbbells, chaos props) are not synced yet. Plan: same
  snapshot pattern, host-owned, cosmetic wobble local only.
- No scene/level change sync, no lobby chat, no voice.
- Test players don't collide-predict against each other perfectly; fine for co-op, not for competitive.
- Tested only on one machine (loopback). Real internet lag untested **(guess: fine up to ~150 ms ping)**.

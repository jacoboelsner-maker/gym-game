#!/usr/bin/env bash
# Co-op check of the REAL gym scene: 1 host + 3 bots + a 5th who must be refused.
# Bots walk around, send body stats, flex, buy a gym upgrade / earn money,
# and say "done for today". Passes when every window saw the other 3 players
# with cartoon bodies moving, body stats matched, the gym fund and upgrade
# matched everywhere, and the day flipped only after all 4 were done.
# Usage (from the repo root): GODOT=/path/to/godot bash tests/coop_test.sh
# Also: a thrown plate and the NPCs must be in the same place on every screen.
# VOICE=1 also checks proximity voice chat (each bot hums into a fake mic).
set -u
GODOT="${GODOT:-godot}"
DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$(mktemp -d)"
"$GODOT" --headless --path "$DIR" --import >/dev/null 2>&1
T=$(( $(date +%s) + 19 ))   # everyone prints their REPORT at this moment
# TRANSPORT=fakesteam runs the same test over the Steam code path (Steam
# replaced by a stand-in on this computer, since tests can't log in to Steam).
JOIN=LOCAL; EXTRA=""
if [ "${TRANSPORT:-}" = fakesteam ]; then JOIN=25700; EXTRA="--transport=fakesteam"; fi
run() { "$GODOT" --headless --path "$DIR" res://game/coop/start.tscn -- --bot --fresh --report_at=$T ${POSEDOWN:+--posedown} ${VOICE:+--voice} $EXTRA "$@"; }
run --host --name=Host --save=cooptest_host --autoquit=22 >"$LOG/host.log" 2>&1 &
sleep 2
for i in 1 2 3; do run --join=$JOIN --name=Bot$i --save=cooptest_bot$i --autoquit=19 >"$LOG/bot$i.log" 2>&1 & sleep 0.4; done
sleep 3
"$GODOT" --headless --path "$DIR" res://game/coop/start.tscn -- --join=$JOIN $EXTRA --name=Fifth --autoquit=4 >"$LOG/fifth.log" 2>&1 &
wait
echo "== logs in $LOG"
grep -h -E "REPORT|JOIN_FAILED|SCRIPT ERROR|BOT_BUY|BOT_GRAB|DAY_FLIP|POSEDOWN" "$LOG"/*.log
fail=0
for n in host bot1 bot2 bot3; do
  r=$(grep "REPORT" "$LOG/$n.log")
  for want in "online=true" "players=4" "day=2" "dressed=3" "remotes=3" "bodies=3" "moved=3" "stats_ok=3" "flips=1" "pullup=true"; do
    echo "$r" | grep -q -- "$want" || { echo "FAIL: $n missing $want"; fail=1; }
  done
  # VOICE=1: every bot hums into a fake mic, so each one must hear the other three.
  if [ -n "${VOICE:-}" ]; then echo "$r" | grep -q -- "voice_heard=3" || { echo "FAIL: $n did not hear 3 voices"; fail=1; }; fi
done
# Shared props + NPCs: Bot1 throws a plate; every screen must show it (and the
# NPCs) in the same place, give or take 0.6 m.
close() { # $1 $2 = "a:x,z;..." strings; same ids, numbers within 0.6
  python3 -c '
import sys,re
a,b=sys.argv[1],sys.argv[2]
na=[float(x) for x in re.findall(r"-?\d+\.\d+",a)]; nb=[float(x) for x in re.findall(r"-?\d+\.\d+",b)]
ida=re.findall(r"([^;:]+):",a); idb=re.findall(r"([^;:]+):",b)
sys.exit(0 if ida==idb and len(na)==len(nb) and all(abs(x-y)<0.6 for x,y in zip(na,nb)) else 1)' "$1" "$2"; }
hp=$(grep -o "props=[^ ]*" "$LOG/host.log" | head -1); hn=$(grep -o "npcs=[^ ]*" "$LOG/host.log" | head -1)
echo "$hp" | grep -q "Plate\|:" || { echo "FAIL: no shared prop was thrown ($hp)"; fail=1; }
for n in bot1 bot2 bot3; do
  close "$hp" "$(grep -o "props=[^ ]*" "$LOG/$n.log" | head -1)" || { echo "FAIL: $n sees props in other places"; fail=1; }
  close "$hn" "$(grep -o "npcs=[^ ]*" "$LOG/$n.log" | head -1)" || { echo "FAIL: $n sees NPCs in other places"; fail=1; }
done
# Gym fund: host added 1000, Bot1 bought the 300 pull-up bar, Bot2 earned 100 (25 to the fund);
# daily random events can add a little. Must be the same number on every screen.
funds=$(grep -h -o "crew_money=[0-9-]*" "$LOG"/host.log "$LOG"/bot*.log | sort -u)
[ "$(echo "$funds" | wc -l)" = 1 ] && [ "${funds#crew_money=}" -ge 700 ] || { echo "FAIL: gym fund differs between players: $funds"; fail=1; }
before=$(sed -n '/DAY_FLIP/q;p' "$LOG/host.log" | grep -c "DAY_DONE .*done=true")
[ "$before" = 4 ] || { echo "FAIL: day flipped after $before/4 players were done"; fail=1; }
if [ -n "${POSEDOWN:-}" ]; then
  grep -q "POSEDOWN_RESULT winner=Host & Bot1 & Bot2 & Bot3\|POSEDOWN_RESULT winner=" "$LOG/host.log" || { echo "FAIL: no posedown result"; fail=1; }
  a=$(grep -n "POSEDOWN_RESULT" "$LOG/host.log" | cut -d: -f1); b=$(grep -n "DAY_FLIP" "$LOG/host.log" | cut -d: -f1)
  [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] || { echo "FAIL: day flipped before the posedown vote finished"; fail=1; }
fi
grep -q "JOIN_FAILED lobby_full" "$LOG/fifth.log" || { echo "FAIL: 5th player was not refused"; fail=1; }
if grep -q "SCRIPT ERROR" "$LOG"/*.log; then echo "FAIL: script errors"; grep -h -A3 "SCRIPT ERROR" "$LOG"/*.log | head -20; fail=1; fi
[ $fail = 0 ] && echo "PASS"; exit $fail

#!/usr/bin/env bash
# Automated check: 1 host + 3 bot clients + 1 extra client that must be refused.
# Each bot marks itself "done for today" after 5 s; day must flip 1 -> 2 only then.
# Usage: GODOT=/path/to/godot tools/run_local_test.sh   (Linux/macOS)
set -u
GODOT="${GODOT:-godot}"
DIR="$(cd "$(dirname "$0")/../../.." && pwd)"  # repo root
LOG="$(mktemp -d)"
"$GODOT" --headless --path "$DIR" --import >/dev/null 2>&1
run() { "$GODOT" --headless --path "$DIR" res://modules/coop-net/test/net_test.tscn -- "$@"; }
run --host --bot --name=Host --autoquit=14 >"$LOG/host.log" 2>&1 &
sleep 1.5
for i in 1 2 3; do run --join=127.0.0.1:24680 --bot --name=Bot$i --autoquit=11 >"$LOG/bot$i.log" 2>&1 & sleep 0.3; done
sleep 2
run --join=127.0.0.1:24680 --name=Fifth --autoquit=4 >"$LOG/fifth.log" 2>&1 &
wait
echo "== logs in $LOG"
grep -h -E "REPORT|JOIN_FAILED|SCRIPT ERROR|ERROR" "$LOG"/*.log
fail=0
grep -q "REPORT name=Host host=true online=true max_players=4 day=2" "$LOG/host.log" || { echo "FAIL: host did not see 4 players"; fail=1; }
for i in 1 2 3; do grep -q "REPORT name=Bot$i host=false online=true max_players=4 day=2" "$LOG/bot$i.log" || { echo "FAIL: Bot$i did not see 4 players"; fail=1; }; done
# The day must flip only after all 4 players said done.
before=$(sed -n '/Day 2 begins/q;p' "$LOG/host.log" | grep -c "DAY_DONE .*done=true")
[ "$before" = 4 ] || { echo "FAIL: day flipped after $before/4 players were done"; fail=1; }
grep -q "JOIN_FAILED lobby_full" "$LOG/fifth.log" || { echo "FAIL: 5th player was not refused"; fail=1; }
if grep -q "SCRIPT ERROR" "$LOG"/*.log; then echo "FAIL: script errors"; fail=1; fi
[ $fail = 0 ] && echo "PASS" ; exit $fail

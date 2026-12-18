#!/usr/bin/env bash
# Runs tests/coop_lobby_test.gd (host clicks through the menus) plus a friend
# who joins by address, readies up in the locker room, and follows into the gym.
set -u
GODOT="${GODOT:-godot}"
DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$(mktemp -d)"
timeout 90 "$GODOT" --headless --path "$DIR" res://tests/coop_lobby_test.tscn -- "$@" >"$LOG/host.log" 2>&1 &
HOST=$!
sleep 4
timeout 90 "$GODOT" --headless --path "$DIR" res://tests/coop_lobby_friend.tscn >"$LOG/friend.log" 2>&1 &
wait $HOST; code=$?
wait
cat "$LOG/host.log" | grep -E "PASS|FAIL|RESULT|SCRIPT ERROR"
grep -E "PASS|FAIL|SCRIPT ERROR" "$LOG/friend.log"
grep -q "FAIL\|SCRIPT ERROR" "$LOG/friend.log" && code=1
echo "== logs in $LOG"; exit $code

#!/bin/bash
# nhkey.sh — inject keystrokes into a running iNetHack2 simulator app.
#
# The simulator runs headless (no Simulator.app window), so HID-level key
# injection (idb ui key, osascript keystroke) never reaches the app.
# Instead we attach lldb to the app process and push events straight into
# the app's own NethackEventQueue — the same queue that touch input uses.
#
# Usage:
#   tools/nhkey.sh "hl"          # send h then l
#   tools/nhkey.sh $'\e'         # send ESC (use $'..' for special chars)
#   tools/nhkey.sh "#:10"        # any mix of printable chars
#
# Optional env: SIM_UDID (defaults to the iPhone 16 sim used in dev).
set -euo pipefail

KEYS=${1:?usage: nhkey.sh \"keys\"}

if [[ -z "${SIM_UDID:-}" ]]; then
	SIM_UDID=$(xcrun simctl list devices booted | grep -oE '[0-9A-F-]{36}' | head -1)
fi
if [[ -z "${SIM_UDID:-}" ]]; then
	echo "nhkey: no booted simulator found" >&2
	exit 1
fi

APP_PATH=$(xcrun simctl get_app_container "$SIM_UDID" com.futureshocksoftware.inethack2 app 2>/dev/null)
PID=$(pgrep -f "$APP_PATH/iNetHack2" | head -1 || true)
if [[ -z "${PID:-}" ]]; then
	echo "nhkey: iNetHack2 is not running on $SIM_UDID" >&2
	exit 1
fi

# Build one lldb expression per character so a whole sequence costs a
# single attach/detach cycle.
LLDB_CMDS=()
for ((i = 0; i < ${#KEYS}; i++)); do
	c=${KEYS:i:1}
	code=$(printf '%d' "'$c")
	LLDB_CMDS+=(-o "expr -l objc -- (void)[[[NSClassFromString(@\"MainViewController\") instance] nethackEventQueue] addKeyEvent:$code]")
done

xcrun lldb -p "$PID" --batch "${LLDB_CMDS[@]}" -o detach -o quit >/dev/null 2>&1
echo "nhkey: sent ${#KEYS} key(s) to pid $PID"
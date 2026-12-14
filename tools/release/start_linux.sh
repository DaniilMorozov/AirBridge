#!/bin/bash
# Starts the Linux app on an empty display and checks that its window comes: start_linux.sh <program> <picture.png>
# Openbox sometimes stands still on GitHub's machines and then shows no window at all. An unrelated window tells the two
# apart: when that one shows and AirBridge's doesn't, the app is at fault and the release stops.
set -uo pipefail
APP=$1 PICTURE=$2 SECONDS_TO_WAIT=${WAIT:-60}
export DISPLAY=:95 SLINT_BACKEND=winit-software
shows() { xdotool search --onlyvisible --name "$1" >/dev/null 2>&1; }
X= O= P= M=
clean() { kill -9 $M $P $O $X 2>/dev/null; wait 2>/dev/null; rm -f /tmp/.X95-lock; M=; }
trap clean EXIT
for try in 1 2 3; do
  Xvfb :95 -screen 0 1000x900x24 >/dev/null 2>&1 & X=$!
  sleep 2; openbox >/dev/null 2>&1 & O=$!
  [ "$try" = 1 ] && [ -n "${FREEZE_OPENBOX:-}" ] && { sleep 1; kill -STOP $O; }
  sleep 1; "$APP" > app.log 2>&1 & P=$!
  for i in $(seq "$SECONDS_TO_WAIT"); do shows '^AirBridge$' && break; sleep 1; done
  sleep 3; cat app.log
  kill -0 $P 2>/dev/null || { echo "::error::AirBridge isn't running"; exit 1; }
  if shows '^AirBridge$'; then echo "AirBridge shows its window (try $try)"; import -window root "$PICTURE"; exit 0; fi
  xmessage -title unrelated hello >/dev/null 2>&1 & M=$!; sleep 3
  if shows '^unrelated$'; then echo "::error::AirBridge runs but shows no window"; xwininfo -root -tree | head -40; exit 1; fi
  echo "::warning::This machine shows no window of any program (try $try)"; clean
done
echo "::error::No display to test on"; exit 1

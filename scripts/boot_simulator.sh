#!/bin/bash
# Boots the first iPhone simulator on an iOS 27 runtime, for CI, and saves its id as $UDID.
# Then waits, up to 10 minutes, for the machine to calm down, and fails if it doesn't: a new
# simulator keeps working after it has booted, and on CI that has starved the tests of time.
set -euo pipefail
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
ids = [d["udid"] for runtime, ds in sorted(devices.items()) if "iOS-27" in runtime for d in ds if d["name"].startswith("iPhone")]
print(ids[0] if ids else "")')
if [ -z "$UDID" ]; then
  echo "::error::No iOS 27 iPhone simulator on this runner."; xcrun simctl list devices available; exit 1
fi
echo "UDID=$UDID" >> "${GITHUB_ENV:-/dev/null}"
xcrun simctl list devices | grep "$UDID"
xcrun simctl bootstatus "$UDID" -b | tail -1
CORES=$(sysctl -n hw.ncpu)
for i in $(seq 0 40); do
  LOAD=$(sysctl -n vm.loadavg | awk '{print $2}')
  echo "Load $LOAD on $CORES cores"
  awk -v l="$LOAD" -v c="$CORES" 'BEGIN { exit !(l < c) }' && exit 0
  # What is using the machine, about once a minute.
  [ $((i % 4)) = 0 ] && top -l 2 -n 12 -o cpu -stats pid,command,cpu,mem | awk '/^Processes:/ { n++ } n == 2' | grep -vE "^(SharedLibs|MemRegions|Networks|Disks|$)" || true
  [ "$i" = 40 ] || sleep 15
done
# Tests on a machine this busy never start, and the job then dies without a log.
echo "::error::The machine is still too busy to run tests (load $LOAD on $CORES cores)."; exit 1

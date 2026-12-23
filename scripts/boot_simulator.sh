#!/bin/bash
# Boots the first iPhone simulator on an iOS 27 runtime, for CI, and saves its id as $UDID.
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
xcrun simctl bootstatus "$UDID" -b

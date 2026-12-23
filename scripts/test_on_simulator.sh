#!/bin/bash
# Runs one already built test target on a simulator, for CI.
#   scripts/test_on_simulator.sh <simulator UDID> <test target> <minutes per try>
# Sometimes the simulator never starts the tests. Only then does it restart the simulator
# and try once more; a test that fails, or gets stuck after starting, fails straight away.
set -uo pipefail
UDID=$1 TARGET=$2 MINUTES=$3
LOG=$(mktemp)
for try in 1 2; do
  # perl's alarm ends xcodebuild when time is up (macOS has no `timeout`).
  perl -e 'alarm shift; exec @ARGV' $((MINUTES * 60)) \
    xcodebuild test-without-building -project CookFlow.xcodeproj -scheme CookFlow \
    -destination "platform=iOS Simulator,id=$UDID" -only-testing:"$TARGET" CODE_SIGNING_ALLOWED=NO > "$LOG" 2>&1
  status=$?
  grep -vE "^objc\[" "$LOG" | tail -150
  [ $status = 0 ] && exit 0
  if [ $try = 2 ] || grep -qE "Test run started|Test Case .* started" "$LOG"; then
    echo "::error::$TARGET failed (exit $status)."; exit 1
  fi
  echo "::warning::$TARGET never started (exit $status). Restarting the simulator."
  xcrun simctl shutdown "$UDID"
  xcrun simctl bootstatus "$UDID" -b
done

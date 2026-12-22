#!/bin/zsh
# Archives CookFlow and uploads it to App Store Connect for TestFlight.
# Uses the Apple ID signed in under Xcode > Settings > Accounts; no API key on disk.
#   scripts/testflight.sh <TEAM_ID>
# The team ID is the 10-character ID shown in Xcode > Settings > Accounts or on
# developer.apple.com > Membership.
set -euo pipefail
TEAM_ID=${1:?usage: scripts/testflight.sh <TEAM_ID>}
cd "$(dirname "$0")/.."
BUILD=build/testflight
rm -rf "$BUILD"
xcodebuild archive \
  -project CookFlow.xcodeproj -scheme CookFlow -configuration Release \
  -destination "generic/platform=iOS" -archivePath "$BUILD/CookFlow.xcarchive" \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM_ID"
xcodebuild -exportArchive \
  -archivePath "$BUILD/CookFlow.xcarchive" -exportPath "$BUILD/export" \
  -exportOptionsPlist scripts/ExportOptions-TestFlight.plist \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM_ID"
echo "Uploaded. The build shows in App Store Connect > TestFlight after processing (about 10-30 min)."

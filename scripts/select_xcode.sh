#!/bin/bash
# Selects Xcode on a CI machine: 27.2 to match the local toolchain, or else the newest Xcode 27.
set -euo pipefail
XCODE=/Applications/Xcode_27.2.app
[ -d "$XCODE" ] || XCODE=$(ls -d /Applications/Xcode_27*.app 2>/dev/null | sort -V | tail -1)
if [ -z "$XCODE" ]; then
  echo "::error::No Xcode 27 on this runner. Installed:"; ls -d /Applications/Xcode*.app; exit 1
fi
sudo xcode-select -s "$XCODE"
xcodebuild -version

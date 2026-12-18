#!/bin/bash
# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

guest=${TEST_RUNNER_COPYNEST_UI_GUEST:-}
if [[ ( "$guest" != copynest-mac-test && "$guest" != copynest-mac-ui ) ||
      $(/usr/sbin/sysctl -n hw.model) != VirtualMac* ]]; then
    echo "Native UI testing requires explicit opt-in inside the isolated CopyNest guest." >&2
    exit 1
fi
if [[ $# != 1 || $1 != /* || ! -d $1 ]]; then
    echo "Pass the absolute path of the private guest job directory." >&2
    exit 1
fi

if /usr/bin/pgrep -x CopyNest >/dev/null; then
    echo "Quit the product app before running the native fixture." >&2
    exit 1
fi

project=CopyNest.xcodeproj
if [[ ! -r scripts/native_ui_result.py ]]; then
    echo "Stage scripts/native_ui_result.py alongside the native UI runner." >&2
    exit 1
fi
cmp Package.resolved "$project/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
receipt=$(mktemp -d "$1/native.XXXXXX")
result="$receipt/Panel.xcresult"
echo "Guest result bundle at $result"
xcodebuild test -project "$project" -scheme CopyNest -configuration Debug \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath "$1/dd" \
    -scmProvider system -disableAutomaticPackageResolution \
    -onlyUsePackageVersionsFromResolvedFile -skipPackageUpdates -jobs 2 \
    -parallel-testing-enabled NO -resultBundlePath "$result" \
    -only-testing:CopyNestNativeUITests/HistoryPanelSmokeTests/testKeyboardSearchAndEscape \
    CODE_SIGNING_ALLOWED=NO

summary="$receipt/summary.json"
xcrun xcresulttool get test-results summary --path "$result" > "$summary"
xcrun xcresulttool get test-results tests --path "$result" > "$receipt/tests.json"
/usr/bin/python3 -I -B scripts/native_ui_result.py "$summary" "$receipt/tests.json"

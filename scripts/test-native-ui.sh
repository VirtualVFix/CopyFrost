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
if [[ $# -lt 1 || $# -gt 2 || $1 != /* || ! -d $1 || ( $# == 2 && $2 != --extended && $2 != --paper ) ]]; then
    echo "Pass the absolute path of the private guest job directory and optional --extended or --paper." >&2
    exit 1
fi

if /usr/bin/pgrep -x CopyNest >/dev/null || /usr/bin/pgrep -x CopyFrost >/dev/null ||
   /usr/bin/pgrep -x CopyNestUITestHost >/dev/null; then
    echo "Quit the product and any earlier fixture before running native tests." >&2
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
selection=(-only-testing:CopyNestNativeUITests/HistoryPanelSmokeTests/testKeyboardSearchAndEscape)
if [[ $# == 2 ]]; then
    suite=--list-extended
    [[ $2 != --paper ]] || suite=--list-paper
    /usr/bin/python3 -I -B scripts/native_ui_result.py "$suite" > "$receipt/selection.txt"
    selection=()
    while IFS= read -r name; do
        selection+=("-only-testing:$name")
    done < "$receipt/selection.txt"
    # Every listed name reaches xcodebuild. The result check then requires each one to pass once.
    listed=$(grep -c . "$receipt/selection.txt")
    [[ ${#selection[@]} == "$listed" ]] || exit 1
fi
job=$1
shift
xcodebuild test -project "$project" -scheme CopyNest -configuration Debug \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath "$job/dd" \
    -scmProvider system -disableAutomaticPackageResolution \
    -onlyUsePackageVersionsFromResolvedFile -skipPackageUpdates -jobs 2 \
    -parallel-testing-enabled NO -resultBundlePath "$result" \
    "${selection[@]}" \
    CODE_SIGNING_ALLOWED=NO

summary="$receipt/summary.json"
xcrun xcresulttool get test-results summary --path "$result" > "$summary"
xcrun xcresulttool get test-results tests --path "$result" > "$receipt/tests.json"
/usr/bin/python3 -I -B scripts/native_ui_result.py "$summary" "$receipt/tests.json" "$@"

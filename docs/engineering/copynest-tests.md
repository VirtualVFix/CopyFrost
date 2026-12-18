# CopyNest guest verification

On Swift revision `52f7f1f`, the generated CopyNest scheme had empty testables and
`xcodebuild test` exited 66 before execution (CN-37). SwiftPM's `CopyNestUITests`
exercises library code. Continue to run `swift test` separately. The native scheme action has its own guest result.
The [full guest command](copynest-tart.md#reuse-the-reviewed-guest-setup)
runs both suites and checks the built products.

## Run the native smoke test

Use the isolated, offline `copynest-mac-test` or `copynest-mac-ui` guest with a logged-in
synthetic desktop, clipboard sharing disabled and no host mounts. Confirm isolation before
staging. A virtual hardware model alone cannot identify the guest. Keep the
shipping app closed and leave system permissions unchanged. If Xcode cannot
launch the runner, record the error and keep the check open.

From the staged project root, use the reviewed offline mirrors, XcodeGen 2.46.0,
Xcode 26.3 and the reviewed `Package.resolved`. Include `UITestHost/`, `UITests/`,
`scripts/test-native-ui.sh`, `scripts/native_ui_result.py` and
`scripts/test_native_ui_result.py`. Preserve the runner's executable bit.
Set `G` to the absolute private guest job directory.

```sh
/usr/bin/python3 -B scripts/test_native_ui_result.py
xcodegen generate
pins=CopyNest.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$pins"
cp Package.resolved "$pins/Package.resolved"
TEST_RUNNER_COPYNEST_UI_GUEST=copynest-mac-test ./scripts/test-native-ui.sh "$G"
```

The script selects `CopyNestNativeUITests/HistoryPanelSmokeTests/testKeyboardSearchAndEscape`
on the local arm64 macOS destination. It leaves signing disabled. The checker
requires one pass, zero failures and zero skips in the summary, plus exactly
one passing test case under the matching UI bundle in the result tree.
The first command exercises this check with synthetic reports.
Record the input digest, command,
exit status and counts. Keep the result bundle and diagnostics private to the guest.

[Xcode strips the TEST_RUNNER_ prefix](https://developer.apple.com/documentation/xcode-release-notes/xcode-13-release-notes)
before launching XCTest. The test passes `COPYNEST_UI_GUEST` to the fixture via
`launchEnvironment`. Both processes require Debug, `hw.model` starting with
`VirtualMac` and the explicit name of the verified guest. When the UI clone already owns the
slot, substitute `copynest-mac-ui` in the command. No other value is accepted.
The name is an operator assertion. Verify the actual guest with the launcher
before the transfer. The scheme has no saved opt-in.

The test launches `ai.copynest.CopyNest.UITestHost` with its own defaults domain,
in-memory settings, a fresh ephemeral key, an in-memory encrypted store and a
search index. It uses the real `PanelWindow` and `HistoryPanelView`. Both grouped
row labels must appear. Typing narrows the list to one row. ⌘P pins and unpins
that row in the in-memory store. An unmatched term yields no results.
Backspacing restores one row and then both. A numeric search must reach the
field without triggering delivery. Clicking Clear search and filters restores
the list. Escape must hide the panel while the app stays alive. The fixture starts no pasteboard
poller, file watcher, Keychain store or delivery service. Test the shipping
app's startup, hotkeys, capture and delivery separately in the guest.

## Visual fixtures

After running the native test in the guest, close the product and any earlier fixture.
The Debug-only test host can open the same production views without unlocking,
replacing or migrating the product vault. Use the actual verified guest name below.
The default keyboard case uses two generated records. The other scene names are
`empty`, `first-use`, `recent`, `permissions` and `about`.

```sh
host="$G/dd/Build/Products/Debug/CopyNestUITestHost.app"
COPYNEST_UI_GUEST=copynest-mac-ui COPYNEST_UI_SCENE=empty \
  "$host/Contents/MacOS/CopyNestUITestHost" --debug-allow-screen-capture
```

The views render inside a test process with synthetic state. For `first-use` and `recent`, click the fixture status item to open the menu after it appears. The About and menu actions are inert except for fixture quit. Permissions uses simulated inputs and
the host's own App Sandbox entitlement. Compare geometry, text, contrast, keyboard
focus and visibility. Do not count this as a test of the product's capture,
entitlements, grant prompts or real history. Quit the fixture between scenes.
The screenshot argument applies only to that Debug process.

## Release checks

After the separate Release app build with the same derived data path, inspect
the app's own resource and any manifests bundled by dependencies.

```sh
app="$G/dd/Build/Products/Release/CopyNest.app"
plutil -lint "$app/Contents/Resources/PrivacyInfo.xcprivacy"
plutil -p "$app/Contents/Resources/PrivacyInfo.xcprivacy"
find "$app" -name PrivacyInfo.xcprivacy
```

Confirm the Release app contains neither test product nor the
`COPYNEST_UI_GUEST` string. Inspect a separately authorized signed artifact
with `codesign -d --entitlements :- "$app"` before accepting CN-32. Verify
App Sandbox, [read-only selected folders](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.files.user-selected.read-only),
app-scoped bookmarks and the original expanded Keychain group. Reject unexpected
network, iCloud, App Group or selected-file write grants. Verify folder selection,
reading a fresh synthetic screenshot, relaunch, revocation and key continuity
under the signed sandbox. Keep export restricted pending a write-access decision.

Permissions reads the current process’s [App Sandbox entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.app-sandbox) using [SecTaskCopyValueForEntitlement](https://developer.apple.com/documentation/security/sectaskcopyvalueforentitlement%28_%3A_%3A_%3A%29). A missing or unreadable value is shown as unverified. For the signed upgrade, clipboard, recording, accessibility and platform matrix, use the [device checklist](copynest-device-checks.md).

## First-party privacy inventory (CN-35)

The app declares no tracking or off-device data collection. Apple's
[privacy manifest guidance](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files)
lists required-reason reporting for other Apple platforms. We document these
[approved reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype)
for the native macOS app as well.

| Category | Reason | First-party use |
|---|---|---|
| User defaults | `CA92.1` | Settings, transforms, update state, lock, pause, consent and selected Settings pane in the app's own domain. |
| File timestamp | `3B52.1` | The screenshot watcher calls `fstat` and `lstat` for identity, size and modification time checks in user-granted folders. |

`HistoryOpening` requests `.fileSizeKey` for the local database. Apple does
not list this key as a required-reason API. The first-party scan found no direct
boot-time, available disk-space or active-keyboard APIs.

Legacy Desktop entries require a valid scoped bookmark even in an upgrade. Reason
`3B52.1` covers user-granted locations only. Require an explicit folder grant
before inspecting that Desktop. Verify sandbox behavior separately and compare the
archive's [generated privacy report](https://developer.apple.com/documentation/bundleresources/describing-data-use-in-privacy-manifests)
against the app and each dependency before distribution.

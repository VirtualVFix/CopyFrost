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
search index. It uses the real `PanelWindow` and `HistoryPanelView`. Filter the four
keyboard fixture records by typing in the search field. The fourth item keeps its
number as it becomes the only result, gets pinned and is unpinned. Backspace and Clear
recover from a no-match state. Numeric text must remain searchable without triggering
delivery. Escape hides the panel while the host stays alive. The fixture starts no pasteboard
poller, file watcher, Keychain store or delivery service. Test the shipping
app's startup, hotkeys, capture and delivery separately in the guest.

## Visual fixtures

After running the native test in the guest, close the product and any earlier fixture.
The Debug-only test host can open the same production views without unlocking,
replacing or migrating the product vault. Use the actual verified guest name below.
The keyboard case uses four synthetic clips. The other populated History examples use 30. The
`--fixture-scene` flag selects `history`, `peek`, `resize`, `strip`, `notices`, `proxies`, `menu`,
`recent`, `about`, `first-use`, `empty` or a `settings-` pane. The pane names are `general`, `view`,
`capture`, `security`, `transforms`, `keyboard`, `permissions`, `logs` and Debug-only `telemetry`.
Use `code-preview`, `color-preview`, `markdown-preview`, `code-editor`, `markdown-editor` and `text-editor`
for reading and editing. Additional scenes include `expiration`, `terminal-review`, `color-review` and
`paste-slots`. The media scenes are `image-compact`, `image-preview` (Comfortable),
`image-rich`, `video-preview`, `audio-preview`, `pdf-preview`, `media-menu` and `media-strip`.
They use two original gallery samples bundled only in the test host, a generated two-page PDF
and silent PCM audio. The staging script checks the exact two media digests. Both app builds
must exclude these samples. The `proxy-history` scene uses real references to the synthetic
files. Its after state marks one reference as in the Bin without moving an actual file. Verify
real Finder selection, events and cleanup independently in a guest test directory.

Use `--fixture-appearance dark` or `light`, `--fixture-state before` or `after`,
`--fixture-filtered`, `--fixture-strip-rows 1` through `4`, `--fixture-no-icons`, `--fixture-mask`,
`--fixture-recording` and `--fixture-locked` as needed. Seeded states show layouts. Record a
specific user action separately before claiming an interaction works.

```sh
host="$G/dd/Build/Products/Debug/CopyNestUITestHost.app"
COPYNEST_UI_GUEST=copynest-mac-ui COPYNEST_UI_SCENE=empty \
  "$host/Contents/MacOS/CopyNestUITestHost" --debug-allow-screen-capture
```

The fixture uses isolated state and simulated permissions. Close each instance before changing
scenes. Use window-only screenshots of synthetic data, compare both appearances and verify
that the selected identity is still visible and protected appropriately. Keep the product closed
during fixture tests.

The extended run invokes sixteen named XCUITests. These exercise selection and filtering, one-item
inline peeks, the scrolling strip, divider and window resizing, menu pinning and masking, View
setting exclusivity, PDF navigation and zoom, video metadata and playback, editing with Control-Z
and redo, whole-row drag and renumbering, proxy availability and selection concealment when there
is no recording signal. Four additional cases check numbered delivery callbacks, the Terminal
replacement confirmation, a failed recipe test with an unavailable service and the action bar
when an inline preview initially opens near the footer. The paste-slot
fixture only acknowledges the selected number in its own accessibility identifier. Unexpected
delivery terminates the fixture. From the staged source
directory inside the verified guest, run the following command with the actual guest name.

```sh
TEST_RUNNER_COPYNEST_UI_GUEST=copynest-mac-test ./scripts/test-native-ui.sh "$G" --extended
```

Retain the result bundle and its validated totals separately from SwiftPM. A skip, duplicate, missing
test or wrong runner cannot satisfy this check.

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
App Sandbox, [user-selected file access](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox),
app-scoped bookmarks and the original expanded Keychain group. The approved editor requests
read/write access for a file the user explicitly selects. Persistent watcher and proxy bookmarks
must still specify read-only scope. Reject unexpected network, iCloud, App Group and wider file
permissions. Test a matching selected document, a replacement at the same path, an unrelated
selection and revoked access. Check that the watcher cannot write inside its selected directory.

Verify the embedded `CopyNestTransformService.xpc` binary, identifier and architectures. Check
that its effective entitlements request only sandboxing and the required signing identity metadata.
Run the signed worker with a small deterministic recipe, an over-budget sample, cancellation and
a subsequent valid sample. The app must not fall back to an in-process interpreter.

Check the Release product for usage instrumentation, report and sharing resources, the former
private JavaScript symbol and debug capture switches. Open a Release profile with earlier Debug
preferences and verify there is no Telemetry route and no new counters or report queue.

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
| File timestamp | `3B52.1` | The screenshot watcher and reference resolver check identity, size and modification time for authorized files. File saves verify the same revision again. |

`HistoryOpening` requests `.fileSizeKey` for the local database. Apple does
not list this key as a required-reason API. The first-party scan found no direct
boot-time, available disk-space or active-keyboard APIs.

Legacy Desktop entries require a valid scoped bookmark even in an upgrade. Reason
`3B52.1` covers user-granted locations only. Require an explicit folder grant
before inspecting that Desktop. Verify sandbox behavior separately and compare the
archive's [generated privacy report](https://developer.apple.com/documentation/bundleresources/describing-data-use-in-privacy-manifests)
against the app and each dependency before distribution.

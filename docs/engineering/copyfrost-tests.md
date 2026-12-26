# CopyFrost guest verification

On Swift revision `52f7f1f`, the generated CopyFrost scheme had empty testables and
`xcodebuild test` exited 66 before execution (CN-37). SwiftPM's `CopyFrostUITests`
exercises library code. Continue to run `swift test` separately. The native scheme action has its own guest result.
The [full guest command](copyfrost-tart.md#reuse-the-reviewed-guest-setup)
runs both suites and checks the built products.

Normally run tests from the host with `scripts/guest_check.py unit`, `ui` or `full`, as listed in the
[runbook](copyfrost-tart.md#normal-runs). The commands below run inside the guest.

A `unit` run fails on a skipped package test that is not in `ALLOWED_SKIPS` of the script, also with `--filter`. The listed tests need Secure Enclave hardware or another running app.

## Run the native smoke test

Use the isolated, offline `copyfrost-mac-test` guest with a logged-in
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
pins=CopyFrost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$pins"
cp Package.resolved "$pins/Package.resolved"
TEST_RUNNER_COPYFROST_UI_GUEST=copyfrost-mac-test ./scripts/test-native-ui.sh "$G"
```

The script selects `CopyFrostNativeUITests/HistoryPanelSmokeTests/testKeyboardSearchAndEscape`
on the local arm64 macOS destination. It leaves signing disabled. The checker
requires one pass, zero failures and zero skips in the summary, plus exactly
one passing test case under the matching UI bundle in the result tree.
The first command exercises this check with synthetic reports.
Record the input digest, command,
exit status and counts. Keep the result bundle and diagnostics private to the guest.

[Xcode strips the TEST_RUNNER_ prefix](https://developer.apple.com/documentation/xcode-release-notes/xcode-13-release-notes)
before launching XCTest. The test passes `COPYFROST_UI_GUEST` to the fixture via
`launchEnvironment`. Both processes require Debug, `hw.model` starting with
`VirtualMac` and the explicit name of the verified guest. [Recreate the optional UI guest](copyfrost-tart.md#recreate-the-optional-ui-guest-only-for-first-launch) only for a clean product profile. If it already owns the slot for that check, substitute `copyfrost-mac-ui` in the command. No other value is accepted.
The name is an operator assertion. Verify the actual guest with the launcher
before the transfer. The scheme has no saved opt-in.

The test launches `ai.copyfrost.CopyFrost.UITestHost` with its own defaults domain,
in-memory settings, a fresh ephemeral key, an in-memory encrypted store and a
search index. It uses the real `PanelWindow` and `HistoryPanelView`. Filter the four
keyboard fixture records by typing in the search field. The fourth item keeps its
number as it becomes the only result, gets pinned and is unpinned. Backspace and Clear
recover from a no-match state. Numeric text must remain searchable without triggering
delivery. Escape hides the panel while the host stays alive. The fixture starts no pasteboard
poller, file watcher, Keychain store or delivery service. Test the shipping
app's startup, hotkeys, capture and delivery separately in the guest.

## Check the running app

`UITests/RealAppTests.swift` launches the Debug `CopyFrost.app` that Xcode built next to the runner. It covers what the host cannot show: the menu bar, Lock behind a modal dialog, window placement, the History title bar, the Settings sidebar and the Setup steps for VoiceOver.

```sh
python3 scripts/guest_check.py ui --tree "$PWD" --only RealAppTests
```

The app has no option for another store, so these tests use its real profile. Before and after each test they erase the app's data folder, defaults, caches and Keychain items on the guest. They stop with an error outside the named Debug guest or while a CopyFrost is already running. Never run them on a Mac with a real history. All records are synthetic. The launch arguments are `--debug-allow-screen-capture` and the keyboard navigation mode, which is a system setting and differs between guests.

## Visual fixtures

After running the native test in the guest, close the product and any earlier fixture.
The Debug-only test host can open the same production views without unlocking,
replacing or migrating the product vault. Use the actual verified guest name below.
The keyboard case uses four synthetic clips. Most other populated History examples use 30 unless the gallery flag is set. The
`--fixture-scene` flag selects `history`, `peek`, `resize`, `strip`, `notices`, `proxies`, `menu`,
`recent`, `about`, `first-use`, `empty` or a `settings-` pane. The pane names are `general`, `view`,
`capture`, `security`, `transforms`, `keyboard`, `permissions`, `logs` and Debug-only `telemetry`.
Use `code-preview`, `color-preview`, `markdown-preview`, `code-editor`, `markdown-editor` and `text-editor`
for reading and editing. Additional scenes include `expiration`, `terminal-review`, `color-review` and
`paste-slots`. The media scenes are `image-compact`, `image-preview` (Comfortable),
`image-rich`, `video-preview`, `audio-preview`, `pdf-preview`, `media-menu` and `media-strip`.
They use two original gallery samples bundled only in the test host, a generated two-page PDF
and a short, synthetic PCM track. Audio never starts automatically. The staging script checks the exact two media digests. Both app builds
must exclude these samples. The `proxy-history` scene uses real references to the synthetic
files. Its after state marks one reference as in the Bin without moving an actual file. Verify
real Finder selection, events and cleanup independently in a guest test directory.

Add `--fixture-gallery` to match the sample set in the [separate comparison](../ui/compare.html). This includes a protected countdown collection, 15 recent records and longer Quick strip examples. The gallery applies an actual manual move to the synthetic Secret so its age and stored ten-minute cap remain consistent. Choose `--fixture-original inBin`, `--fixture-original deleted` or `--fixture-original unavailable` for `proxy-history` to change the second reference’s status in the private store. The files are never moved by these flags. Use `--fixture-state after` with `proxies` to see the three inactive middle rows.

Use `--fixture-row-buttons` to hide Move to Secrets and Delete in History and Transform and Pin in the menu. Combine it with `--fixture-mask` for the masked menu. For the History hover check, combine `--fixture-mask` and `--fixture-mask-pair` to keep just Reveal and Paste. Use `--fixture-no-thumbnails` for the image and proxy menu controls. The gallery proxy menu creates a temporary folder of generated files and stores verified references. Check the same rows with thumbnails enabled and disabled.

The screenshot script adds `--fixture-design`: the design's records and sizes, fresh-install mask style, its desktop color behind the glass, a parked pointer and no focus ring. UI tests don't pass it. A `do-*` variant in `scripts/guest/shots.sh` opens a state that needs a click or a key: `--fixture-steps` presses the host's own controls (`press:`, `toggle:`, `focus:`, `type:`, `key:`, `wait:`, `see:` and a last `menu:`, separated by `;`) and the picture is taken only after `CN_STEPS done`. A step that finds no control fails that scene at once and lists the controls it saw; the other scenes of the job still run. The screen region of the window is photographed, so a menu opened by `menu:` shows where it lies over that region.

Only the test host accepts `--fixture-gallery --fixture-scroll N` on a Settings scene. The requested offset is in layout points. The emitted `CN_SCROLL` receipt contains the viewport x, y, width, height, document height, current offset and maximum offset in display pixels. The log timeline uses its own scroll view. A missing or unstable receipt is a failed capture. Compare overlapping whole windows from offset zero through the settled bottom. The last view of each source must reach its own document end. The gallery uses a separate interactive link for each view.

For What’s New, open the real menu command in the `menu` scene or the link in `about`. The latter can simulate a missing version with `--fixture-unversioned` or missing release notes with `--fixture-missing-notes`. The fixture shares the production window factory. Its checkbox writes to a temporary in-memory preference. Dismiss, reopen, check the preference again and restore it.

For transform reviews, confirm that the notice appears above the action buttons before and after choosing Replace. The editor coverage checks Name, Sample input, the result area and the sample-only notice while limits or a failure are visible. On small displays, scroll through the form and check that the notice, any error and the action row stay accessible. The test host lacks the production service. Verify that the error explains how to open the signed CopyFrost.app, that Run test remains available and that Save stays disabled. Real recipe execution still needs the signed service.

For category expiration, set a custom value, cancel, verify the original default, then repeat and save. This changes only the test host’s temporary preference. In the media popover, check the last metadata rows above Done. In the settings footer, check Restore defaults and Try in history. Permissions → Edit ignored apps should open Capture with the same count.

For the divider test, compare the splitter and preview title **relative to the panel origin** before and after the drag. A change in the absolute x coordinate can come from the panel moving. Assert that the window stays put and that dragging the outer edges still resizes the window.

For the keyboard fixture, use `--fixture-space-peek` or `--fixture-shift-peek`. The latter changes the binding in memory. Use `--fixture-paste-click` for click delivery, `--fixture-gate-only` for a closed authentication gate without a session lock, or `--fixture-small-settings` to check the minimum 680 × 460 content size. A settings launch seeds only the test host’s sidebar selection. It simulates permission status and never authorizes a request.

Use `--fixture-appearance dark` or `light`, `--fixture-state before` or `after`,
`--fixture-filtered`, `--fixture-strip-rows 1` through `4`, `--fixture-no-icons`, `--fixture-mask`,
`--fixture-recording` and `--fixture-locked` as needed. Seeded states show layouts. Record a
specific user action separately before claiming an interaction works.

```sh
host="$G/dd/Build/Products/Debug/CopyFrostUITestHost.app"
COPYFROST_UI_GUEST=copyfrost-mac-test COPYFROST_UI_SCENE=empty \
  "$host/Contents/MacOS/CopyFrostUITestHost" --debug-allow-screen-capture
```

The fixture uses isolated state and simulated permissions. Close each instance before changing
scenes. Use window-only screenshots of synthetic data, compare both appearances and verify
that the selected identity is still visible and protected appropriately. Keep the product closed
during fixture tests.

The extended run selects **97 named XCUITests**. They exercise keyboard and pointer input, selection, grouped pins, expiry, Space peek, whole-row drag, horizontal and wrapped strip overflow, thumbnail pixels, menu actions, previews, editing, controls and settings. The test for disclosure color checks a synthetic Transform button in both appearances. A missing-service case verifies that an untested recipe cannot be saved. In the Terminal review, use `--fixture-restricted-result` for the rejection path. That sample retains the longer URLs that caused the first full run to withhold Paste and Replace. All named cases must run exactly once and succeed. The [verification record](native-verification.md) lists the evidence for the current candidate.

The paste-slot fixture only acknowledges the selected number in its own accessibility identifier. Unexpected delivery terminates the fixture. The location and permission cases validate callbacks without opening Finder or System Settings. From the staged source
directory inside the verified guest, run the following command with the actual guest name.

```sh
TEST_RUNNER_COPYFROST_UI_GUEST=copyfrost-mac-test ./scripts/test-native-ui.sh "$G" --extended
```

The extended tests attach **42 named screenshots**, 21 per appearance. These include the transform editor, limits and failure response, item details, shortcut editor, custom expiration, What’s New, replacement confirmation, animation popover, Settings search, two font states, two media-capture states, the revealed sample and the sparse Quick strip. Export only the expected `CopyFrostReview-` attachments from successful cases with `xcrun xcresulttool export attachments` inside the guest. Match the panel, window, popover or sheet bounds to the recorded pixel dimensions. Keep full desktops and unrelated diagnostics in the guest.

Use `--fixture-gallery --fixture-strip-count 10 --fixture-strip-rows 4` with `media-strip` to check two occupied rows. Remove the tenth synthetic record using its context menu. At 1,010 points wide the frame should shrink from 295 to 174 points with its top edge fixed. The deletion callback is limited to the isolated strip seed. Use `--fixture-large-content` for Serif at 20 pt. Use `--fixture-legacy-media` only with `settings-capture` to inspect independent clipboard and folder consent. The Desktop row is presentation-only data with no working bookmark. Verify that Remove clears the example and leaves Add folder available. The fixture never grants filesystem access. `--fixture-reveal-cycle` works only with the unmasked synthetic expiration scene and no session lock or recording. It exercises Reveal and Hide again without a system authentication prompt.

The session checks initial and selected Raw/Preview states, arrow navigation and appearance of a keyboard-only focus indicator in the viewer, editor and View preferences. The transform icon test samples the glyph region and its gap separately. The animation test checks for a blue pin in the enlarged example after its 520 ms replay has finished. The four-row strip header names the limit. The revealed-item reminder must disappear on Hide again and on a selection change. These pixel checks use the opt-in capture flag only on the Debug fixture. The app’s default recording policy stays in place.

Retain the result bundle and its validated totals separately from SwiftPM. A skip, duplicate, missing
test or wrong runner cannot satisfy this check.

## CopyFrost and Paper Nest workflows

Use the same private job and generated project for the [CopyFrost checks](copyfrost-verification.md). The `--paper` selector retains its earlier name. It runs 148 methods. The [60 Paper Nest cases](paper-nest-verification.md) and 18 `CopyFrostTests` are joined by 14 layout, 29 preview, 14 settings, four library, three support, three pane and three row cases. The separate extended suite brings the total to 245 distinct methods. The cases cover the setup wizard, What’s New, click and keyboard behavior, filter and transform controls, the status menu, export and storage recovery. They also verify a two-week deadline stored on a single record, date and type filters in cleanup, and the Quick strip options menu. The result checker compares the names with the declared test methods and requires each case to pass exactly once.

```sh
TEST_RUNNER_COPYFROST_UI_GUEST=copyfrost-mac-test ./scripts/test-native-ui.sh "$G" --paper
```

Set `TEST_RUNNER_COPYFROST_NATIVE_REVIEW=1` for the reviewed synthetic window attachments. `TEST_RUNNER_COPYFROST_UI_SYSTEM=1` keeps CopyFrost’s app preference on System while the host selects an effective dark or light desktop for its own process. It leaves the Mac’s settings alone. The tests use fixtures for allowed and rejected requests. The Save panel exercises format selection and cancellation. Its file browser is deliberately excluded from the gallery.

Only export the named `CopyFrostReview-`, `CopyFrost-` and `PaperNest-` images associated with successful tests. Use `--fixture-match` with `--fixture-gallery` to choose a synthetic subject such as `filterProxies`, `inBin`, `deleted`, `setCode`, `setMedia` or `fourth`. Check the expected selected record and wait for `CN_SAMPLE` before using its window. A missing marker, offscreen panel, duplicate image name, unexpected file type or different input manifest invalidates that capture. Keep named guest evidence separate from the archived [December 20 comparison](../ui/compare-2026-12-20.html).

For a menu bar icon set change, select all three presets in General and in the fourth setup step. Check Back, Skip, cancel and Finish. Test a skipped draft after changing Fox to Paws and back to Fox in Settings. Repeat after resetting preferences. Replay all eleven actions from both surfaces without performing them. Check the icon at menu size and the enlarged mark after 350 ms for Capture and Copy or 520 ms for other actions. The menu keeps Lock and Pause while active. Increased contrast and reduced transparency suppress the decorative artwork. Reduce Motion keeps the status marks.

Use `--paper-flow motion-fox`, `--paper-flow motion-paws` or `--paper-flow motion-clipboard` only with the synthetic Debug fixture. Each contact sheet uses the status renderer at explicit animation phases. Time-based tests and real menu-button tests are separate from these images. Verify the app catalog in Debug and Release. Xcode stores all ten Finder renditions in `Assets.car` and a compatibility set in `AppIcon.icns`.

### Settings and preview fixtures

The `--fixture-part` argument selects an existing Settings subsection in the synthetic guest. The standard fixture opens the same 908 × 644 point frame as the desktop design. Use `--fixture-small-settings` for the minimum window. The review cases also resize the window by its corner, test the 820-point breakpoint and follow direct links from History. The automated comparison records the requested subsection and measures the highlight on the actual native window.

The fixture for `settings-transforms` accepts `--fixture-library` to supply one Steps and one Debug Code recipe in memory. Opening the editor does not execute either sample. The `settings-general` fixture accepts `--fixture-pane-fallback` to provide separate activity choices and exercise absent callbacks. Menu and proxy tests can select manual Copy with `--fixture-manual-delivery`. The missing-image test uses `--fixture-expire-original` only for the gallery’s `proxy-history` and `filterProxies` combination. The validated location callback removes the generated photo from the fixture’s own private directory.

Package tests check rendering, layout, policies, requests and state transitions. Verify actual control identifiers, keyboard focus, accessibility labels and pointer actions through XCUITest. On the macOS 15 test guest, an in-process SwiftUI host could omit virtual controls from the AppKit accessibility tree. Each native test that launches a fixture should register teardown for that process before making its first UI assertion.

## Investigating slow video previews

Use the six-second synthetic movie in `UITestHost/Samples`. The selected preview must show its metadata and Play control while the frame is loading. Try Play, Pause, selecting another row, then closing the panel. A frame delivered after selection changes must never appear on the next record. A real missing or changed original must still revoke access. Keep the 16 MiB pre-play budget intact.

In the private guest checkout, run the focused reader and preview tests before a long capture session.

```sh
swift test --disable-automatic-resolution --jobs 2 \
  --filter 'CN92ReaderTests|CN93PlayerTests|CN92MovieReadinessTests|CN83MediaActionTests|MediaPreviewTests|WatchedMoviePreviewTests'
```

The timing regression was reproduced on a long-running guest where AVFoundation took about 30 seconds to decode the bundled video directly. Compare the same clip and frame size before diagnosing a theme difference. For large screenshot batches check for a visible poster, a waveform and thumbnails on every unmasked movie card. A stable window frame alone can be ready before its media. Preserve the source digest and the test host identity across a guest restart, and repeat affected captures on the same inputs.

## Reviewing a comparison update

1. Freeze the Swift inputs and record the digest. After the native test pass, use the same test host for each appearance. Select only its window by process ID and bundle identity. Check that the bounds are on the guest display and unchanged across capture. Stop the fixture before opening the next scene. Record the input manifest and the whole test host bundle digest before and after the batch.
2. Keep the gallery blocks in `gallery.html`, the current interactive examples in `activities.html` and the paired pictures in `compare.html`. Use a stable screen name. Review the [task and record mapping](../ui/frost/scenes.csv) independently when adding a case. A swapped record, changed view or unexpected section must fail the comparison checker even if each image is valid. Capture the effective desktop in both Light and Dark with System enabled, plus the two fixed palettes. Render the HTML in WebKit with the corresponding selection and window geometry. Capture each native appearance independently.
3. Preserve original 2× PNGs and SHA-256 digests in the local report. The bundled WebP copies keep the original resolution. The December 20 overview has separate 540-pixel-wide versions. The current page loads the relevant full-resolution image packs on demand. The JSON screen list, image IDs and gallery return links must agree. Add any remaining system differences to the screen ledger.
4. Check the static files with `python3 -I -B docs/ui/verify-comparison.py`. Add `--native-evidence reports/2026-12-23-copyfrost-corrections` for the current receipts or `--paper-evidence reports/2026-12-22-paper-nest` for the Paper Nest window captures and `--evidence reports/2026-12-20-controls` for the December 20 local receipts. This optional comparison checks each PNG and corresponding full-resolution WebP against the image inventory and matches the build digest against the test totals. For Settings, match all 27 subsection IDs in each appearance and check that the visible highlight agrees with the design. Compare each 908 × 644 point window and the second Keyboard position independently. For Logs, use the scroll positions to confirm coverage to the bottom.
5. Exercise the page in an offline browser. Switch appearance inside each pair, the slider and the overview. Check both image sources, intrinsic dimensions, shared scale, title and return link. Check that category, divider and zoom survive a theme change. Try the earlier Bin link, narrow widths, keyboard navigation and a round trip through **Open design**. A file inventory alone cannot verify these interactions.

## Release checks

After the separate Release app build with the same derived data path, inspect
the app's own resource and any manifests bundled by dependencies.

```sh
app="$G/dd/Build/Products/Release/CopyFrost.app"
plutil -lint "$app/Contents/Resources/PrivacyInfo.xcprivacy"
plutil -p "$app/Contents/Resources/PrivacyInfo.xcprivacy"
find "$app" -name PrivacyInfo.xcprivacy
```

Confirm the Release app contains neither test product nor the
`COPYFROST_UI_GUEST` string. Inspect a separately authorized signed artifact
with `codesign -d --entitlements :- "$app"` before accepting CN-32. Verify
App Sandbox, [user-selected file access](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox),
app-scoped bookmarks and the original expanded Keychain group. The approved editor requests
read/write access for a file the user explicitly selects. Persistent watcher and proxy bookmarks
must still specify read-only scope. Reject unexpected network, iCloud, App Group and wider file
permissions. Test a matching selected document, a replacement at the same path, an unrelated
selection and revoked access. Check that the watcher cannot write inside its selected directory.

For the [signed build](signed-build.md), verify the embedded `CopyFrostTransformService.xpc` binary, identifier and architectures. Check
that its effective entitlements request only sandboxing and the required signing identity metadata.
Run the signed worker with a small deterministic recipe, an over-budget sample, cancellation and
a subsequent valid sample. The app must not fall back to an in-process interpreter.

Check the Release product for usage instrumentation, report and sharing resources, the former
private JavaScript symbol and debug capture switches. Open a Release profile with earlier Debug
preferences and verify there is no Telemetry route and no new counters or report queue.

Permissions reads the current process’s [App Sandbox entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.app-sandbox) using [SecTaskCopyValueForEntitlement](https://developer.apple.com/documentation/security/sectaskcopyvalueforentitlement%28_%3A_%3A_%3A%29). A missing or unreadable value is shown as unverified. For the signed upgrade, clipboard, recording, accessibility and platform matrix, use the [device checklist](copyfrost-device-checks.md).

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

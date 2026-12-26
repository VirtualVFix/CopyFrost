# Native Swift verification · 19 December 2026

**Local unsigned candidate.** The [approved design](../ui/gallery.html#swift-review/latest) has 163 examples. The [acceptance map](design-acceptance.md) links 70 decisions to Swift and tests. The manager kept development on the Swift lineage of `main` at `52f7f1f`. The comparison point is design commit `51b73bedc5df58fcb39ca640bf491b9c661b4976`, tree `9af65e70117b74eaeebe600dbb95794723ff1442`. The earlier [delivery record](delivery-results.md) covers a different version.

License wording in this record names the license the app ships now, GPL v3 or later. The run itself checked the license text bundled at that time.

## Candidate identity

- Snapshot `cn24` contains 338 package, app, script and test inputs. Manifest SHA-256 `8f758963ffc713b6ba7be585dc83ee5ef96f8eab28cb39f5725593743e42cffb`.
- Local source commit `23dd2d34a20407a3bfef86b37facbd8a5428699c`, tree `bce1e147413858d145cb5495b5a2202099f8d35f`. All build input digests matched their committed blobs.
- Regenerate the input list from this tree using `python3 -I -B scripts/stage-guest.py | shasum -a 256`. The command inventories build inputs. Explanatory documentation and private receipts are outside that hash.
- Offline headless `copyfrost-mac-test` running macOS 15.7.7 on arm64, Xcode 26.3, Swift 6.2.4, SDK 26.2, XcodeGen 2.46.0. The virtual display was 1,024 × 768 points at 2×. The manager verified the console account, absence of host shares and default routes, and both dependency revisions and the SQLite submodule.
- Release app executable SHA-256 `77e253cbfa1b616811fa492a7b1368ecfa93a41f9240d42666b6eb44d17136cf`. Embedded transform service SHA-256 `7cee65834f68140cc88040b42fcf71f25fc3d25e1f31003cf42c159fa5935405`.

## Measured results

All steps below finished with exit 0. The [guest runbook](copyfrost-tart.md) defines the staged inputs and offline configuration. Run the package steps with `--disable-automatic-resolution --jobs 2`.

| Gate | Result |
|---|---|
| SwiftPM build | `swift build` completed after pinned resolution |
| Debug package | `swift test` passed 1637 cases in 147 suites, zero failures or skips |
| Release package | `swift test -c release` passed 1622 cases in 144 suites, zero failures or skips |
| Native desktop | `scripts/test-native-ui.sh "$G" --extended` passed all 16 named cases, zero failures or skips. A separate smoke run repeated the keyboard case. |
| Result validation | All 8 Python checks passed, including rejection of missing, duplicate, skipped and unexpected cases |
| Xcode app and XPC | Debug and Release built for arm64 and x86_64 with signing disabled. Deployment floor 15.0, status item identity, icon, privacy manifest, the app license and both MIT resources verified. |
| Release contents | No test host or gallery samples, private JavaScript watchdog, Debug telemetry or Debug capture opt-in markers detected. The app excludes the recipe evaluator. Worker entitlements were checked as source declarations. |
| Input consistency | Staged hashes checked before and after the runs. Reproducible script in [verify-guest.py](../../scripts/verify-guest.py). |

Debug ran 1,114 Core and 523 UI library cases. Release ran 1,102 Core and 520 UI library cases. The counts overlap. A comparison of the exact test names found 16 Debug-only cases and one Release-only recording-policy case. The separate Swift Testing footer has no tests. Xcode warned about skipping App Intents metadata extraction on targets without an App Intents dependency. No Swift compiler warnings were recorded.

## Failures found and fixed

- The initial 16-case comparison against the pre-change Swift code produced 35 assertion failures across 13 tests. Three positive controls passed. All 16 passed on the updated implementation.
- Guest compilation exposed a Swift type-inference limit, actor and Sendable issues and an IR generation failure. Explicit bindings and smaller typed expressions resolved these. The full suite then exposed a null origin read during editing and two incompatible expectations around menu size and the protected status of converted text.
- The first native menu opened before the status item acquired its final coordinates. Waiting for the actual anchor fixed the offscreen popover. Removing the extra native title inset exposed all strip rows.
- A PDF could have a correct bitmap size while its content was too small. Both page samples initially failed the new content check. Explicit rendering scale, PDF thumbnails and Fit page are covered by library and desktop tests.
- A lower inline peek covered part of its action bar. The new geometry test failed before the scroll correction. Escape now closes item details while keeping the video available. Select All, Control-Z, redo and saving work inside the nonactivating editor.

## Desktop checks

The [native fixture](copyfrost-tests.md) has its own identity, a test-only store and synthetic media. The selection, panel, controls, rendering and editor views are native. The numbered case verifies the exact delivery callbacks without writing to the clipboard. The Bin example uses a controlled availability state. A failed worker test checks safe handling of a missing service.

| Native case | Observed behavior |
|---|---|
| `testKeyboardSearchAndEscape` | Search, Clear, pin and unpin, numeric text, Escape |
| `testClickPeekTransfersAndCollapses` | Click and Space peek, transfer, collapse and Escape |
| `testStripExpansionAndUnnumberedSearch` | Expand strip and filter with the original shortcut positions |
| `testResizePreview` | Drag the preview border and resize the outer window |
| `testMenuPinAndMask` | Pin and unpin in the menu, toggle masking and keep the recording warning |
| `testSettingsPeekExclusivity` | Choose between the side preview and click to peek |
| `testPDFNavigationAndZoom` | Change PDF pages, zoom and fit the page |
| `testVideoStartsPausedAndShowsDetails` | Open paused, inspect media details, close with Escape, play and pause |
| `testEditorUndoRedoAndSave` | Select all, type, Control-Z, redo and save a draft |
| `testWholeRowReordersDigits` | Drag a record and verify its number and the shifted pin |
| `testProxyFilterKeepsBinItemUnnumbered` | Keep the Bin record while filtering with no active slot |
| `testMaskWithoutDetectionRevealsOnlyOneSelection` | Turn on masking without detection, reveal once and conceal after selection changes |
| `testEveryNumberedCommandUsesItsOriginalSlot` | Select Command-1 through Command-9 and verify filtered callbacks |
| `testTerminalReplacementNeedsConfirmation` | Review Terminal replacement, go back and cancel |
| `testUnavailableWorkerCannotSaveAnUntestedTransform` | Show the service error and keep Save disabled |
| `testOpeningPeekKeepsItsActionBarAboveTheFooter` | Open a lower peek with action buttons above the footer |

The existing guest profiles and their keys were preserved. The clean-profile product walkthrough remains unverified for this revision.

## Ownership and open evidence

The manager integrated the four worktrees for capture, storage, presentation and verification. The local Codex API carried the assignments. Each of the four unfocused CopyFrost Herdr tabs used GPT-6.3 Astra at high effort and was closed after an idle handoff. Pre-existing tabs were preserved.

Two completed cross-reviews covered their assigned correctness and privacy findings through `cn04`, manifest `5a09e1ea9c21d9cd16430bdbab42ee678e3d50f84bb4cef89adbb2f4b28ccc46`. Two other review turns received provider policy notices. Those verdicts remain unavailable. Distinct permitted implementation tasks continued. The manager subsequently corrected compilation, integration, view and test failures. The earlier reviews are not independent approval of this later snapshot.

The [device checklist](copyfrost-device-checks.md) remains open for effective entitlements, signed worker authorization, upgrades with the same signing identity, hardware authentication, login items, granted paste permissions, real recording software, additional OS versions and Intel execution. A capture exclusion request cannot guarantee invisibility to every recorder. Custom recipes need the authorized XPC worker. No signing identity was installed and nothing was published.

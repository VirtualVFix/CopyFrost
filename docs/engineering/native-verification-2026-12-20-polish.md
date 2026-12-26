# CopyFrost Swift verification · 20 December 2026

[Design vs. native app](../ui/compare.html) · [Screen ledger](ui-comparison.md) · [Interactive design](../ui/gallery.html#swift-review) · [Device verification](copyfrost-device-checks.md)

License wording in this record names the license the app ships now, GPL v3 or later. The run itself checked the license text bundled at that time.

## Local result

The local Swift candidate is verified for the package and desktop checks below. Shipping remains subject to signing, privacy and system integration checks. Product data was left intact. All UI interactions used the synthetic guest host.

| Check | Result |
|---|---|
| SwiftPM build | Pinned local resolution and Debug build passed |
| Debug package | 1,669 XCTest cases in 152 suites, zero skips or failures |
| Release package | 1,654 XCTest cases in 149 suites, zero skips or failures |
| Desktop | 54 named XCUITests passed exactly once in the extended run. A separate smoke run repeated the search case. |
| Result checker | 8 tests passed, including missing, duplicate, skipped and unexpected case rejection |
| Xcode products | Both app builds and both embedded transform workers verified for arm64 and x86_64 with signing disabled. Deployment floor macOS 15. |
| Release separation | App and service checks verified package pins, worker placement, resource and notice packaging and absence of Debug-only test, capture and usage markers |
| Images | 50 screen states × 2 appearances × 2 sources. Native and design originals retained as separate PNGs. |
| Offline pages | Each appearance has its own pair and overview thumbnails. Links in the gallery open the separate page. |

Debug covered 1,118 Core and 551 UI library cases. Release covered 1,106 Core and 548 UI library cases. These configurations overlap. The native suite is independent of the UI library tests. The package difference reflects 16 Debug-only cases and one Release-only case. A separate result check compared the complete test names to the required inventory.

## Reproducible inputs

- Local source commit `ec28e2c2f6fed712817ec5c758512d8325afdadf`, tree `b211d8394e52fec6a4073accf6108dc28915b785`. The branch is based on the Swift main lineage through `0aa726d`.
- Reviewed and tested snapshot `cn44` contains 349 build, resource, verification and test inputs. Manifest SHA-256 `017bce31f11d432ea469268cae782312f8525232146e28b900aa51b2df868f6d`. Recreate with `python3 -I -B scripts/stage-guest.py | shasum -a 256`. Documentation and local receipts are outside this manifest.
- Headless `copyfrost-mac-test` on macOS 15.7.7 (arm64), Xcode 26.3, SDK 26.2, Apple Swift version 6.2.4, XcodeGen 2.46.0. Desktop 1,024 × 768 points at 2×. The manager checked the guest identity, console, display, lack of host shares and absence of default routes.
- Release executable SHA-256 `86db3413135faa7fb9e4794aeb4a4207bd1a9d4efc8b8339510c6af272ebb5b0`. Release worker SHA-256 `45a5cf2a398f0917ef35284fc12d2bd9310787927a65ed437c57d70e48ef9fbd`.
- The Swift build and both package test logs had no compiler warnings. Xcode skipped App Intents metadata extraction because the targets do not link that framework.
- The [Tart runbook](copyfrost-tart.md) and [native test guide](copyfrost-tests.md) describe the checks. The guest validated both pinned package revisions. The same manifest was checked after execution.

## What failed before the fix

- The baseline ran 13 focused package tests with 18 failed assertions. The initial native run failed seven of nine cases. Two controls passed. It reproduced pin grouping, Space peek routing, missing disabled Paste controls, PDF button size, the missing alternate-transform link and the preview action menu.
- Later native runs caught additional bugs. A reload interrupted opening an editor. The covered More action exposed separate label fragments. A lower peek could collide with the footer. The settings host forced its initial selection and keyboard focus could stay on the wrong row.
- Window comparisons exposed missed thumbnails in filtered results, clipped quick commands in the menu, an expired synthetic Secret, different expiration and alert scenarios and a selected record outside the visible list. After correcting the controls and sample setup, new tests inspect the rendered icon column, action geometry, lifetime and selection.
- Correctness and privacy review also found distinct authentication-on-open and session-lock states, unknown secret provenance, stale permission and proxy descriptions, and a fallback path that forgot the chosen transform. Regression tests cover the corrected behavior.
- The 53-case desktop run on `cn40` passed 51 cases. A link-heavy Terminal sample produced a protected output and correctly hid Paste and Replace. Two tests had expected an accepted result. The test-only follow-up retained that sample as a rejection control and added an ordinary positive case. The four targeted Terminal tests passed before the full rerun. No product file or classifier changed between those runs. A later test also checks that Cancel leaves the fixture open.
- Captures for the first fully passing version showed the last character of a movie filename wrapping on its own. A new measurement reproduced a 52-point caption in a 42-point allowance. The row now shortens the middle of unmasked reference names while retaining the complete accessibility label. All three inactive states passed the strengthened check.

## Visual and page verification

- The [separate comparison](../ui/compare.html) contains 100 Light and Dark pairs across 50 screens. The [ledger](ui-comparison.md) identifies intentional differences and evidence limits. See the [interactive gallery](../ui/gallery.html#swift-review) for the controls themselves.
- Offscreen WebKit rendered 100 approved references, verified 100 gallery return links and ran 68 behavior assertions on pinning, masking, peek and shortcut digits. The comparison checks switch the page appearance on each case and verify the actual image sources, intrinsic size, scale, identifier and brightness. All 100 rendered pairs passed. Median brightness of opaque image pixels ranged from 30 to 46 in Dark and from 231 to 247 in Light on a 0–255 scale. A separate 17-step run covered search, category changes, zoom, focus, overview, slider, keyboard navigation, the older Bin bookmark and widths from 320 to 1,440 CSS pixels.
- The guest returned window-only captures of the synthetic Swift test host. Its bundle checksum was `1b9255e0f30bab7194b290b9106692fa79b2ae966dcd6133daa84e1c04717aa6` before and after the batch. The input manifest stayed unchanged. All 200 original PNGs are kept separately in the local report. The HTML embeds 200 full-resolution WebP images and 200 thumbnails. The [static validator](../ui/verify-comparison.py) checks their metadata, theme relationships and, with the local receipts, their source and display hashes.

## Desktop case inventory

These cases run against [HistoryPanelSmokeTests](../../UITests/HistoryPanelSmokeTests.swift). The host uses the real Swift views and an in-memory encrypted store. Test callbacks do not operate the system clipboard, obtain a grant, write user files or activate a real destination.

| # | Case | What it checks |
|---:|---|---|
| 01 | `testKeyboardSearchAndEscape` | Search, Clear, pin and unpin, numeric text, Escape |
| 02 | `testClickPeekTransfersAndCollapses` | Click and Space peek, transfer, collapse and Escape |
| 03 | `testStripExpansionAndUnnumberedSearch` | Expand strip and filter with the original shortcut positions |
| 04 | `testResizePreview` | Drag the preview border and resize the outer window |
| 05 | `testMenuPinAndMask` | Pin and unpin in the menu, toggle masking and keep the recording warning |
| 06 | `testSettingsPeekExclusivity` | Switch between the side preview and inline Space peek |
| 07 | `testPDFNavigationAndZoom` | Change PDF pages, zoom and fit the page |
| 08 | `testVideoStartsPausedAndShowsDetails` | Open paused, inspect media details, close with Escape, play and pause |
| 09 | `testEditorUndoRedoAndSave` | Select all, type, Control-Z, redo and save a draft |
| 10 | `testWholeRowReordersDigits` | Move a regular row to another regular slot while its neighboring pin keeps its digit |
| 11 | `testProxyFilterKeepsBinItemUnnumbered` | Keep the Bin record while filtering with no active slot |
| 12 | `testMaskWithoutDetectionRevealsOnlyOneSelection` | Turn on masking without detection, reveal once and conceal after selection changes |
| 13 | `testEveryNumberedCommandUsesItsOriginalSlot` | Select Command-1 through Command-9 and verify filtered callbacks |
| 14 | `testTerminalReplacementNeedsConfirmation` | Review Terminal replacement, go back and cancel |
| 15 | `testUnavailableWorkerCannotSaveAnUntestedTransform` | Show the service error and keep Save disabled |
| 16 | `testOpeningPeekKeepsItsActionBarAboveTheFooter` | Open a lower peek with action buttons above the footer |
| 17 | `testPinnedRowsLeadHistoryAndKeepShortcutIdentity` | Group pins before regular records while preserving their assigned digit and relative order |
| 18 | `testPasteAndLocationStayAlignedForInactiveProxies` | Keep a visible Paste control and a location control for every unavailable proxy |
| 19 | `testSpaceOpensInlinePreviewFromEmptySearch` | Expand and collapse by Space from empty search, then type a phrase with spaces |
| 20 | `testTerminalReviewOffersOtherTransforms` | Reach Other transforms in the Terminal review footer |
| 21 | `testPDFNavigationMatchesCompactDesignSize` | Measure all five PDF controls and their vertical alignment |
| 22 | `testMaskedPreviewMoreAndNoFloatingPin` | Open More, find Unpin and check that no separate Pin remains in the covered preview |
| 23 | `testSpaceWithPeekDisabledDoesNotExpandASelectedRow` | Keep the selected row collapsed with Space peek disabled |
| 24 | `testSpaceDoesNotReplaceVisiblePreviewPane` | Keep the side preview visible when Space is pressed |
| 25 | `testPreviewToolbarAndSingleToneTransform` | Measure the preview actions, sample the Transform fill, open the menu and inspect Info in both themes |
| 26 | `testProxyPreviewDispatchAndLifetime` | Click the Proxy badge and verify the selected revision and folder callback |
| 27 | `testMissingOriginalRemainsVisibleAndCanBeLocated` | Inspect Bin, deleted and unavailable statuses and dispatch Locate without delivering the clip |
| 28 | `testMarkdownViewerSwitchAndEditorControls` | Switch between Raw and Preview, enter the Markdown editor and check formatting and undo placement |
| 29 | `testCodeBlockInsetAndSelectionOnOpen` | Verify the source block and its padding below the header |
| 30 | `testColorSwatchFormatRowsAndSelectedItemStayVisible` | Measure the color swatch and five format rows and confirm the selected clip stays visible |
| 31 | `testOtherTransformsChangesTheLiveReviewAndKeepsOriginal` | Switch transform proposals and verify the same input is retained, then cancel |
| 32 | `testColorReviewShowsApproximationDuringConfirmation` | Preserve the CMYK approximation message through confirmation and Back |
| 33 | `testSettingsSidebarAndRecordingRequestAreIndependent` | Check all nine sidebar rows, keyboard navigation and a deliberate recording request with a test double |
| 34 | `testMaskedMenuKeepsPinOrderAndRestoresVisibleSlots` | Verify pinned shortcuts before and after removing the recording mask |
| 35 | `testMenuTransformOpensReviewAndMaskedRowsHideTransformChoices` | Open a transform from a menu row and verify masked rows hide transform choices |
| 36 | `testMixedProxyMenuKeepsFivePasteAndPinPositions` | Verify all five Paste and Pin positions and four locations, including three disabled Paste controls |
| 37 | `testFilteredThumbnailsAreRenderedAtAllThreeDensities` | Check the actual thumbnail pixels on two filtered records for Compact, Comfortable and Rich |
| 38 | `testPinnedPhotoKeepsNumberAndSelectionAcrossRefresh` | Pin photo 4 and confirm that selection, slot and preview survive the refresh |
| 39 | `testKeyboardMenuTransformUsesTheSelectedRow` | Choose a transform through the selected menu row’s keyboard commands |
| 40 | `testLockedHistoryHidesControlsAndExplainsCaptureSuspension` | Show capture suspension during a session lock, without exposing history |
| 41 | `testLargeMenuCommandsRemainFullHeight` | Check the 48-point Pause, Lock and Settings buttons |
| 42 | `testNoticesShareOneSummaryAndOpenReview` | Open and dismiss the summary for two and one unresolved alerts |
| 43 | `testRecordingWarningLinksToPrivacySettingsWithoutLockingHistory` | Press the recording warning’s settings button while the history remains accessible |
| 44 | `testAudioWaveformStartsPausedAndClearsWithSelection` | Show the waveform without starting playback and clear it on selection change |
| 45 | `testAboutShowsGPLNoticeAndLicenseButton` | Verify the visible license notice and the License button |
| 46 | `testReboundSpacePeekRespectsSearchText` | Use a remapped Shift-Space in empty search and keep spaces in a nonempty phrase |
| 47 | `testPasteOnClickOmitsRowPasteWhileKeepingLocationAndPin` | Remove duplicate Paste controls in click mode and preserve all location and pin actions |
| 48 | `testUnavailableProxyCanBeSelectedBeforeLocatingIt` | Select a deleted reference in History before explicitly choosing Locate |
| 49 | `testCountdownUsesSingleUnitsAndProtectedPreviewHidesContents` | Check a protected preview’s major time unit, Reveal icon and recovery action |
| 50 | `testStripOverflowCuesCanScrollForwardAndBackWithoutRenumbering` | Scroll the two-row strip in both directions and check that slots 1 and 9 stay fixed |
| 51 | `testAuthenticationOnOpenMakesNoCaptureSuspensionClaim` | Distinguish authentication on open from a real capture suspension |
| 52 | `testProtectedPreviewShowsNeverOrPinnedAndConcealsBothUnderMask` | Check Never, Pinned and an all-secret masked preview with no content, origin or lifetime exposed |
| 53 | `testSettingsAtMinimumWidthKeepsLogsAndPermissionsInsideWindow` | Keep Logs filters, export and recording controls usable in a 680-point settings window |
| 54 | `testRestrictedTerminalResultKeepsCancelButCannotPasteOrReplace` | Withhold Paste and Replace for a rejected result and keep Cancel available |

## Review and scope

The manager coordinated four isolated Swift worktrees through four unfocused CopyFrost Herdr tabs, using the local Codex API for assignments, review and corrections. Each curator used GPT-6.3 Astra at high effort. All four handed back changes and reviewed another area. The manager verified the idle session and file identities before closing those tabs. The existing tabs and all worktrees were preserved.

Independent correctness and privacy reviews passed for the new UI delta through `cn44`. An intermediate review identified a gap in the masked test. The final test uses a six-secret fixture and checks the active preview while the text, lifetime and origin stay hidden. The pass concerns this correction cycle, including the two test refinements and the final filename presentation change. The independent visual reviewer checked the earlier Light contact sheets, then confirmed the corrected row and complete file extension across the final three missing-original states and the menu. The manager also inspected Dark evidence. Earlier held work remains recorded in the [December 19 baseline](native-verification-2026-12-19.md).

The manager verified that the product and test host were closed, no persistent capture override was set and the CopyFrost guest had stopped. No signing identity, distribution, real-vault migration, new system permission grants or deployment actions were part of the proof. [Remaining device checks](copyfrost-device-checks.md) include a signed installation and upgrade, the actual worker connection, Keychain and hardware authentication, login items, real clipboard and target-app delivery, file access and Finder, recorder behavior, VoiceOver and the supported macOS matrix. A second architecture in a universal build does not verify execution on Intel hardware.

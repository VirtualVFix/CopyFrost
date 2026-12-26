# CopyFrost Swift verification · 20 December 2026

[Design vs. native app](../ui/compare.html) · [Interactive gallery](../ui/gallery.html#swift-review) · [UI audit](ui-comparison.md) · [Previous comparison run](native-verification-2026-12-20-polish.md) · [Earlier baseline](native-verification-2026-12-19.md)

License wording in this record names the license the app ships now, GPL v3 or later. The run itself checked the license text bundled at that time.

## Local result

The Swift changes passed verification on a headless Mac guest. This is a local, unsigned build. The current [device checklist](copyfrost-device-checks.md) covers the remaining system checks.

| Check | Result |
|---|---|
| Debug package | 1,726 passed in 159 suites. 1,129 Core and 597 UI library tests. Zero failures or skips. |
| Release package | 1,711 passed in 156 suites. 1,117 Core and 594 UI library tests. Zero failures or skips. |
| Native desktop | All 80 named XCUITests passed exactly once in the extended run, with zero skips. The keyboard smoke test also passed separately. |
| Result validation | All 8 result-reader tests passed. The validator rejects missing, extra, duplicate, skipped and failed tests. |
| Application | Both configurations built for arm64 and x86_64 with signing disabled. Deployment floor macOS 15. The guest ran the arm64 code. |
| Packaging | The app and isolated transform worker passed product inspection. Both app bundles contain the same seven readable highlights for version 0.1.0, build 1. |
| Visual evidence | 71 comparisons, 88 whole views per appearance and 352 original PNGs across the WebKit and Swift captures. |

Debug and Release exercise overlapping functionality. The build-specific cases cover Debug usage counters, capture overrides and the Release behavior without them. The native desktop run is separate from the package suites.

## Verified inputs

- Product and test commit `92c1fca9658e73e442face14bb8bcb828f918f2a`, tree `5cc18b41bee04aa8aed9454e6361b5695c2afb78`. It follows `85e7a3577d307708c3848be64f9a5a2d4162fea8` on the Swift delivery line. Only documentation and the comparison pages follow this tested source in the handoff.
- Snapshot `cn66` covers 360 files. SHA-256 of the input manifest is `caf72e9489c2d231719ec34a9ec4a8a9c9e970d865bc5f3411549bf5b82ec0e5`. Recreate it from the checkout with `python3 -I -B scripts/stage-guest.py | shasum -a 256`.
- The manager used the [headless runbook](copyfrost-tart.md) for `copyfrost-mac-test` on macOS 15.7.7, Xcode 26.3, SDK 26.2, Swift 6.2.4 and XcodeGen 2.46.0. The desktop was 1,024 × 768 points at 2×. The manager checked the guest identity, console, network isolation and absence of host shares. Both SwiftPM and Xcode used the reviewed offline pins.
- Release executable SHA-256 `c3b1c06218e845b50207ef8d641b9d371c0766f243c655350206958682bc53ef`. Release transform service SHA-256 `4d2dff23be6d6846d543a66594feaf6d1ce2988d5ad2399ee7d6da5ead954df8`.
- The complete test-host bundle digest was `733b4e058c3e430726f23fee348033d023c74d41eb727c6c1a805dc3c55dfd4c`. Its executable digest was `8f99ec85bd254e2ce6735d2e0831f18880235fd78a53db234c4b1e3ceb834bc5`. The bundle and input checks matched across the capture run.
- No Swift compilation warnings were reported in the package or app verification logs. Xcode skipped App Intents metadata extraction because the targets do not link that framework.

## Failures reproduced and corrected

| Reproduction | Fix and regression |
|---|---|
| Eight new desktop cases failed against the earlier Swift UI. Labels changed button widths, peek had extra tools, the protected preview lacked Info, the selector varied, and available proxy menu media used generic icons. | Use common fixed metrics and whole-button wrapping. Cover the actual preview, peek, editor, Settings, About and proxy thumbnail pixels. Negative controls use the same generated originals with previews switched off. |
| A protected eye and a pinned row could shift on hover. A command created before a refresh could reach a replacement item or reverse a stale Hide request. | Reserve only eligible masked slots. Test the original eye center and reject old revisions or protection states before dispatch. Current controls remain usable. |
| AppKit selected the entire prefilled search. A retained text selection could also outlive the query and crash on Clear. | Place the caret once. Verify appending, explicit Select All, replacement, Clear and restored rows. |
| The image in a text search could revert to its generic icon despite working in all three density views. | Renew thumbnail tasks when results publish. Exercise an interrupted provider and the rapid type-and-clear case as well as native search results. |
| A 45-point divider drag moved the panel by 45 points and changed the split by zero. The earlier test counted absolute movement as success. | A nine-point AppKit hit area owns the drag. At 6%, 50% and 94% of the divider height the split moved −45, +67 and −32 points as requested. The window moved 0 points on both axes at each stop. The outside edges and corner still resized the frame. |
| What’s New could silently return on an unmatched marketing version. The original host also ignored that command. Its preference initially failed to reflect a change. | Open the shared notes window from the status menu and About. Test actual bundled notes, an unversioned build, missing notes, repeated opens, checkbox feedback and callback delivery. Fallback notes never advance the seen-version marker. |
| An expanded recipe guide could cover its test fields. A failed test could hide a heading. Long previews also pushed a replacement warning behind the footer. | Size the editor from its measured document. Keep the sample-only notice and the replacement warning outside scrolling content. Check the visible warning and keep Back as the default. |
| Custom expiration looked like a deadline for one record. Media popovers could hide the last details. | Distinguish Save default for new items from Apply for a selected item. Check Cancel and Save separately. Size media details to include Captured, Pinned and Expiry above Done. |
| Permissions and Capture disagreed about the fixture’s ignored apps. Transform switches were centered. | Pass the same synthetic settings to both surfaces. Check the edit link, trailing toggle column, reset and the Try in history callback. |
| The initial comparison showed only the beginning of Settings. The return link could close when switching parts of the same pane. | Preserve every scroll position in the comparison and its section links. Check each source from top to bottom and keep the selected part across theme changes. |

The five corrective checks for resizing and What’s New followed a `cn58` reproduction with two failed divider cases and an unhandled status-menu command. The outer-edge positive control passed before the fix. In an earlier pass an old assertion still expected Locate above Proxy. The approved missing-file layout puts them on the same line. Its replacement checks both frames, separation, the retention position and the callback for each status.

## Desktop case inventory

| # | Real desktop test | Behavior under test |
|---:|---|---|
| 1 | `testKeyboardSearchAndEscape` | Search, Clear, pin and unpin, numeric text, Escape |
| 2 | `testClickPeekTransfersAndCollapses` | Click and Space peek, transfer, collapse and Escape |
| 3 | `testStripExpansionAndUnnumberedSearch` | Expand strip and filter with the original shortcut positions |
| 4 | `testResizePreview` | Drag the preview border and resize the outer window |
| 5 | `testMenuPinAndMask` | Pin and unpin in the menu, toggle masking and keep the recording warning |
| 6 | `testSettingsPeekExclusivity` | Switch between the side preview and inline Space peek |
| 7 | `testPDFNavigationAndZoom` | Change PDF pages, zoom and fit the page |
| 8 | `testVideoStartsPausedAndShowsDetails` | Open paused, inspect media details, close with Escape, play and pause |
| 9 | `testEditorUndoRedoAndSave` | Select all, type, Control-Z, redo and save a draft |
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
| 55 | `testActionsHaveFixedDimensionsAcrossContentAndInlinePeek` | Paste, Paste as text, Transform and More retain fixed frames in different previews and inline peek |
| 56 | `testInlinePeekHasLabeledMoreWithoutEditAndInfoTools` | Inline peek shows a labeled More button with Edit and Info inside the menu |
| 57 | `testProtectedInfoAndRevealUseDifferentLocations` | Protected Info stays separate from the Reveal and Move out of Secrets controls |
| 58 | `testPreviewProxyHasConsistentLargeTargetAndMissingFileHelp` | The enlarged proxy action shows the appropriate help for missing files |
| 59 | `testAboutButtonsUseEqualFixedFrames` | Website, Source and License use equal frames and spacing |
| 60 | `testModePickerMatchesViewerEditorAndSettings` | The same Raw and Preview switch is usable in the viewer, editor and View settings |
| 61 | `testCaptureSettingsContainOnlyLiveProxyOptions` | Capture offers only working proxy settings and omits the copy simulator |
| 62 | `testProxyMenuRendersPhotoAndMovieThumbnails` | Real photo and video proxies show thumbnails only when enabled |
| 63 | `testCreateTransformSwitchToCodeAndReviewLimits` | Create a transform, select code and expand the limits in both themes |
| 64 | `testColorTransformEditorAndServiceFailureRemainReviewable` | Review a color transform and a controlled service failure in both themes |
| 65 | `testCustomSecretExpirationRejectsZeroAndSupportsWeeks` | Reject a zero lifetime and apply two weeks to new secrets |
| 66 | `testNumberedShortcutEditorShowsItsModifierControls` | Inspect the modifier choices for numbered paste shortcuts |
| 67 | `testReviewMediaDetailsInBothAppearances` | Open the image, video, PDF and protected-item details in each theme |
| 68 | `testTerminalReplacementDialogInBothAppearances` | Confirm or back out of a terminal layout replacement in each theme |
| 69 | `testRowButtonSettingsAreIndependentAndRestorable` | Restore defaults after changing the independent History and menu preferences |
| 70 | `testConfiguredRowButtonsStayIndependentAndSafeInMenuAndHistory` | Check the chosen buttons on History, menu and masked menu rows |
| 71 | `testInlineMoreCanShowDetailsAndEnterTheEditor` | Open Details and Edit via More from an inline peek |
| 72 | `testSearchPrefillAppendsAndExplicitSelectAllReplaces` | Keep prefilled search text, select all, replace, clear and restore results |
| 73 | `testMaskedRevealStaysAtItsOriginalPositionOnHover` | Hover a masked record and click the original eye location with full and reduced controls |
| 74 | `testSearchedImageRetainsThumbnailAfterEditingAndClearingQuery` | Render a real search-result thumbnail, update the search and restore other images on Clear |
| 75 | `testDividerDragsStayInsideHistoryAtTopMiddleAndBottom` | Drag the divider near the top, center and bottom. Verify local and preview displacement with a stationary window. |
| 76 | `testOutsideHistoryEdgesResizeWithoutMovingOppositeEdges` | Resize from the right and bottom edges while keeping the opposite boundaries in place |
| 77 | `testWhatsNewOpensFromStatusMenuInBothAppearances` | Click What’s New from the status menu in both themes, inspect bundled notes and dismiss the window |
| 78 | `testAboutCanReopenWhatsNewAndExplainMissingNotes` | From About, open, close and reopen the fallback and missing-notes windows while preserving the launch preference |
| 79 | `testTransformSettingsUseTrailingSwitchesAndOpenHistory` | Check right-aligned transform switches, restore their defaults and open History |
| 80 | `testPermissionAndCaptureAgreeAboutIgnoredApps` | Compare ignored app counts and follow Edit from Permissions to Capture |

## Screens and scope

- The [comparison](../ui/compare.html) contains 75 window captures and 13 named sheets, popovers or windows per theme. The gallery design uses synthetic examples. Both sources keep their actual rendering and proportions. The [ledger](ui-comparison.md) records per-screen differences.
- Offscreen WebKit opened all 170 interactive examples in both themes at 390 and 1,420 pixels wide. All 680 layouts passed the presence, control and page-width checks. The round-trip index passed 176 gallery returns including lower pane links. Additional checks covered the two button columns, masks, action sizes, menu and About navigation, and divider drags.
- The final WebKit pass decoded the correct 352 pictures in each comparison mode. It exercised 142 screen and theme combinations side by side and the same 142 with a slider. There were 23 additional navigation checks and 14 section checks at widths from 320 to 1,440 pixels. Two bursts of over 100 rapid changes settled on the correct theme and link. The operator verified large screenshots separately from overview thumbnails.
- The local report at `reports/2026-12-20-layout/index.html` retains original 2× PNGs, a checksum list, verified counts and scroll measurements. Use the [comparison checks](copyfrost-tests.md#reviewing-a-comparison-update) to validate the paired pages and evidence.
- The manager used four isolated curator tabs for the first changes and two for the later owner reports. Assignments and handoffs used the local Codex API. All six assigned tabs were closed after their handoffs. Existing tabs remained open. Independent correctness and privacy reviews passed on the final Swift inputs.
- Only the synthetic test host ran the desktop interactions. It uses production Swift views, generated files, in-memory history and test callbacks. The product’s own vault was left alone. No real clipboard delivery, Finder selection, external recording exclusion, live permission grant, physical authentication, signed upgrade, entitlement validation or signed worker execution is claimed.
- The app and test host were closed. No persistent screen capture override was left. After the captures matched, the manager removed this job’s temporary build intermediates. The guest retained the app builds, verified test results and original test profile. The manager confirmed shutdown with about 5 GiB free inside the guest. The optional first-use clone was removed at the owner's request after the earlier evidence was checked. The [recreation procedure](copyfrost-tart.md#recreate-the-optional-ui-guest-only-for-first-launch) keeps ordinary UI checks on one guest.

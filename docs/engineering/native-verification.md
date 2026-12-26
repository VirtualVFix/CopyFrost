# Swift verification

[Current CopyFrost verification](copyfrost-verification.md) · [Design vs. native app](../ui/compare.html) · [Signed build](signed-build.md)

License wording in this record names the license the app ships now, GPL v3 or later. The run itself checked the license text bundled at that time.

The [Paper Nest checks](paper-nest-verification.md), [change record](paper-nest-results.md) and [earlier native comparison](../ui/compare-2026-12-23.html) describe the preceding build.

## Previous run · 20–21 December 2026

The results below belong to the previous controls pass. Its links open the archived comparison.

[Design vs. native app](../ui/compare-2026-12-20.html) · [Interactive design](../ui/gallery.html#swift-review) · [Icon concepts](../ui/icons.html) · [Screen ledger](ui-comparison.md) · [Signed build](signed-build.md) · [Earlier run](native-verification-2026-12-20-layout.md)

## Results

These checks used the isolated CopyFrost test Mac and sample data. The [signed-device checklist](copyfrost-device-checks.md) applies separately.

| Check | Result |
|---|---|
| Debug package | 1,786 passed in 169 suites. 1,149 Core and 637 UI library tests. Zero failures or skips. |
| Release package | 1,771 passed in 166 suites. 1,137 Core and 634 UI library tests. Zero failures or skips. |
| Native desktop | All 97 named XCUITests passed exactly once in the extended run. A separate keyboard smoke case also passed. No skips. |
| Test and packaging tools | Eight result-reader tests and eight bundle-checker tests passed. The latter use temporary files with simulated signing metadata. A make dry run selected the bundled Release product and the unset-team path failed before building. |
| Application | Debug and Release built for arm64 and x86_64 with signing disabled. Deployment floor macOS 15. The guest ran the arm64 code. |
| Bundle | Both products contain the isolated XPC service, the original AppIcon and seven bundled update entries for 0.1.0, build 1. The four proposed icons are review assets. |
| Visual evidence | 79 comparisons across seven categories. Each theme has 97 complete views including 18 Settings continuations. The report retains 388 original PNGs from both sources. |

Debug and Release exercise overlapping functionality. The build-specific cases cover Debug usage counters, capture overrides and the Release behavior without them. The native desktop run is separate from the package suites.

## Verified inputs

- Product and test commit `fbb370d5d736097577de91625b634b77276666b8`, tree `18305cbbcf531090bb94a6446881abeda277a74b`. Swift delivery base `8362bb821c61db0b8451f7a40f0a77a27c29e881`.
- Snapshot `cn80` covers 378 files. Its manifest SHA-256 is `5c7b723334f4d6f4c62496c2114c3743e6c13e8439335bd45a3f6e72b14fab1d`. Reproduce the input list with `python3 -I -B scripts/stage-guest.py`.
- The manager used the [headless runbook](copyfrost-tart.md) for `copyfrost-mac-test` on macOS 15.7.7, Xcode 26.3, SDK 26.2, Swift 6.2.4 and XcodeGen 2.46.0. The desktop was 1,024 × 768 points at 2×. The manager checked the guest identity, console, network isolation and absence of host shares. Both SwiftPM and Xcode used the reviewed offline pins.
- Release executable SHA-256 `652a5854e58435a8e80c4ca47a2ad8cb8ae0c705ed664cca3b1c634c1b569fed`. Release transform service SHA-256 `28c9a581f7ae4a002de8b57b20aa9459c26d99ccc9fd735d440f6f9e45f01aee`.
- Test host bundle SHA-256 `b12012f8214604cca98b209e9dd1f98152abd25a6f8f5a44155429cb8d20d0a5`. Executable SHA-256 `fb0dedb319e7aa97b70aae5121e1b418aac8ea69e6cb51df618f396a25b4d900`. These values and the Swift manifest were checked across the capture run.
- The verification logs contained three App Intents metadata warnings and no Swift compilation warnings. The targets do not link App Intents.

## Reproductions and corrections

| Before | Follow-up |
|---|---|
| On the previous app, 11 of 12 new desktop checks failed. The menu was inset differently by 6 points. An expiration picker measured 74 and Reveal measured 88. | Share command padding. Reserve 125 × 21 pt expiration controls, 104 × 28 pt secret actions and one More control per side preview. Keep the labeled action for peek. Measure log actions, the numbered shortcut editor and the red reset label. |
| The menu switch could leave video enabled or turn on image capture for a legacy video-only profile. Three focused tests failed before integration. | A single clipboard switch handles images and video. Preserve mixed settings on load. The labels identify the active types, and including video in an older image-only grant requires explicit opt-in. The menu cannot enable folder watching. |
| Nine assertions reproduced missed movie writes, incorrect warning actions and a clipboard permission warning cleared by a folder event. | A growing recording remains pending through changing revisions. In the same batch an image can complete independently. Recheck authorization and the file revision. Folder and clipboard advisories stop their own sources. Storage and unrelated media failures survive. |
| A copied movie fixture retained the reproducible archive’s zero creation date. The ordinary file verifier rejected it. | Export the same bundled MP4 as a new file. Verify its stored reference, thumbnail, duration, dimensions and frame rate without relaxing admission. |
| The mode picker could show a pointer focus ring and lose arrow navigation when returning to Raw or selecting a setting. | A local responder receives unmodified arrows. Check both the selection and focus ink in the viewer, editor and View preferences. The draft field claims initial focus only once. |
| Select All failed in the transform source field under the standalone fixture. An inaccessible worker also produced no actionable instructions. | Select the active field only, preserve source through highlighting, test both method choices and show [recovery guidance](signed-build.md) while Save stays disabled. |
| Four extra checks caught issues in the first screenshot review. An enlarged menu icon rested without its badge, the revealed item lacked guidance, the folder example had no selected row and the two font menus were different widths. | Draw the large SF Symbols at their own size and keep the chosen badge for inspection. Check the orange pin after replay, fixed Reveal position and concealment after selection. Remove a synthetic Desktop row without accessing a real folder. Match the font menus. |
| A four-row Quick strip could reserve unused height. Text had fixed content fonts. | Delete the tenth sample and verify 295 → 174 pt with the top edge fixed. Check 20 pt Serif and the independent font reset. Keep controls and shortcut digits stable across surfaces. |
| Settings lacked search and in-place menu animation examples. | Use ⌘F, aliases, Up, Down, Return and Escape to find the appropriate group. Replay menu actions without changing active preferences. |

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
| 81 | `testResetActionUsesDangerInkWithoutResettingOnDisplay` | Verify the red reset action before requesting a reset |
| 82 | `testEveryExpirationMenuUsesOneFrameFromMinutesToNever` | Uniform 125 pt expiration pickers for minutes, days and Never |
| 83 | `testLogsKeepFixedActionsAtBothWindowWidths` | Fixed log export and clear sizes at both window widths |
| 84 | `testFullPreviewsHaveExactlyOneHeaderMoreAndPeekHasOneFooterMore` | One header More in side previews and labeled More in Space peek |
| 85 | `testHideAgainKeepsTheRevealFrameAndOnlyRevealsOnClick` | Reveal and Hide again stay at the same position and size |
| 86 | `testStatusMenuCommandsAlignWithRecentRecords` | Status commands and media switches line up with recent clips |
| 87 | `testSingleClipboardSwitchAndSharedFolderListStayIndependent` | Separate copied media, watched folders and audio controls |
| 88 | `testTransformMethodFollowsPreviewSegmentsAndHighlightsEditing` | Steps and Code use shared controls, preserve source and show syntax colors |
| 89 | `testNumberedPasteUsesAKeycapAndFourEqualModifierButtons` | Fixed 1–9 keycap, four modifier buttons and aligned actions |
| 90 | `testSettingsSearchFindsOptionsAndClearsWithoutChangingThem` | Search aliases and empty results, open expiration and clear search |
| 91 | `testAnimationHintsReplayWithoutChangingCapturePreferences` | Replay individual menu actions without changing capture settings |
| 92 | `testPasteOnClickOptionCaptionInGeneralAndPermissions` | Paste on click appears in General and Permissions |
| 93 | `testFourRowStripUsesOnlyOccupiedRowsAndShrinksAfterDeletion` | A four-row limit fits the occupied rows and shrinks after deletion |
| 94 | `testViewFontAndSizePreviewCanBeResetWithoutChangingOtherChoices` | Choose a font and text size, preview and reset independently |
| 95 | `testSettingsSearchLinksToRowClickAndNavigatesUsingTheKeyboard` | Find History and menu actions and navigate results by keyboard |
| 96 | `testFolderConsentAndLegacyMediaChoicesNeedExplicitOptIn` | Keep mixed clipboard and watched-folder choices until explicit opt-in |
| 97 | `testLargeContentFontPreservesHistoryMenuAndStripControls` | Verify controls at 20 pt in History, the menu and Quick strip |

## Visual coverage and boundaries

- The [comparison](../ui/compare-2026-12-20.html) includes 76 fixture windows and 21 named test attachments in each theme. The Settings views use measurable, overlapping scroll coverage through the end of each pane.
- WebKit opened 178 interactive examples at widths of 390 and 1,420 pixels in both themes. All 712 layouts passed the navigation and page-width checks. There were 194 verified cross-links and 87 focused control checks per theme.
- Side-by-side and slider mode each decoded 388 pictures across 158 theme and screen combinations. The viewer passed 31 navigation checks and 14 multi-part page checks down to 320 px wide. Repeated rapid theme and screen changes preserved the active image and return link. The local report at `reports/2026-12-20-controls/index.html` retains the original captures, verified counts and SHA-256 checksums. The report directory stays local.
- The [icon review](../ui/icons.html) passed Light, Dark and enlarged-image checks at 390, 840 and 1,300 px. The separate originals are RGBA PNGs, each 1,254 × 1,254. The package still uses the existing AppIcon catalog.
- The manager assigned four scoped curator tabs, then two for font settings and strip sizing. Assignments and handoffs used the local Codex API. All six tabs closed after handoff. Independent functionality and privacy reviews checked the frozen inputs. A separate visual reviewer compared the earlier and final UI samples in both appearances.
- The Mac guest ran the Debug UI test host using real Swift views, synthetic files and in-memory records. Test callbacks verified the requested commands. No evidence is claimed for a real clipboard paste, real Finder selection, live recording exclusion, file grants, biometric prompts, Keychain continuity, signed XPC use or a signed upgrade.
- The normal guest ran headless. Both app processes were closed and the persistent capture override was absent before shutdown. Temporary build intermediates for this run were removed. The guest had about 5.6 GiB free before shutdown, which the manager confirmed. The optional first-use clone remains absent. Its [recreation procedure](copyfrost-tart.md#recreate-the-optional-ui-guest-only-for-first-launch) remains available.

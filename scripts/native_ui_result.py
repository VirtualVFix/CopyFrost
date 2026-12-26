# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later

import json
import sys

BUNDLE = "CopyFrostNativeUITests"
DEFAULT = ("testKeyboardSearchAndEscape",)
EXTENDED = DEFAULT + (
    "testClickPeekTransfersAndCollapses",
    "testStripExpansionAndUnnumberedSearch",
    "testResizePreview",
    "testMenuPinAndMask",
    "testSettingsPeekExclusivity",
    "testPDFNavigationAndZoom",
    "testVideoStartsPausedAndShowsDetails",
    "testEditorUndoRedoAndSave",
    "testWholeRowReordersDigits",
    "testProxyFilterKeepsBinItemUnnumbered",
    "testMaskWithoutDetectionRevealsOnlyOneSelection",
    "testEveryNumberedCommandUsesItsOriginalSlot",
    "testTerminalReplacementNeedsConfirmation",
    "testUnavailableWorkerCannotSaveAnUntestedTransform",
    "testOpeningPeekKeepsItsActionBarAboveTheFooter",
    "testPinnedRowsLeadHistoryAndKeepShortcutIdentity",
    "testPasteAndLocationStayAlignedForInactiveProxies",
    "testSpaceOpensInlinePreviewFromEmptySearch",
    "testTerminalReviewOffersOtherTransforms",
    "testPDFNavigationMatchesCompactDesignSize",
    "testMaskedPreviewMoreAndNoFloatingPin",
    "testSpaceWithPeekDisabledDoesNotExpandASelectedRow",
    "testSpaceDoesNotReplaceVisiblePreviewPane",
    "testPreviewToolbarAndSingleToneTransform",
    "testProxyPreviewDispatchAndLifetime",
    "testMissingOriginalRemainsVisibleAndCanBeLocated",
    "testMarkdownViewerSwitchAndEditorControls",
    "testCodeBlockInsetAndSelectionOnOpen",
    "testColorSwatchFormatRowsAndSelectedItemStayVisible",
    "testOtherTransformsChangesTheLiveReviewAndKeepsOriginal",
    "testColorReviewShowsApproximationDuringConfirmation",
    "testSettingsSidebarAndRecordingRequestAreIndependent",
    "testMaskedMenuKeepsPinOrderAndRestoresVisibleSlots",
    "testMenuTransformOpensReviewAndMaskedRowsHideTransformChoices",
    "testMixedProxyMenuKeepsFivePasteAndPinPositions",
    "testFilteredThumbnailsAreRenderedAtAllThreeDensities",
    "testPinnedPhotoKeepsNumberAndSelectionAcrossRefresh",
    "testKeyboardMenuTransformUsesTheSelectedRow",
    "testLockedHistoryHidesControlsAndExplainsCaptureSuspension",
    "testLargeMenuCommandsRemainFullHeight",
    "testNoticesShareOneSummaryAndOpenReview",
    "testRecordingWarningLinksToPrivacySettingsWithoutLockingHistory",
    "testAudioWaveformStartsPausedAndClearsWithSelection",
    "testAboutShowsGPLNoticeAndLicenseButton",
    "testReboundSpacePeekRespectsSearchText",
    "testPasteOnClickOmitsRowPasteWhileKeepingLocationAndPin",
    "testUnavailableProxyCanBeSelectedBeforeLocatingIt",
    "testCountdownUsesSingleUnitsAndProtectedPreviewHidesContents",
    "testStripOverflowCuesCanScrollForwardAndBackWithoutRenumbering",
    "testAuthenticationOnOpenMakesNoCaptureSuspensionClaim",
    "testProtectedPreviewShowsNeverOrPinnedAndConcealsBothUnderMask",
    "testSettingsAtMinimumWidthKeepsLogsAndPermissionsInsideWindow",
    "testRestrictedTerminalResultKeepsCancelButCannotPasteOrReplace",
    "testActionsHaveFixedDimensionsAcrossContentAndInlinePeek",
    "testInlinePeekHasLabeledMoreWithoutEditAndInfoTools",
    "testProtectedInfoAndRevealUseDifferentLocations",
    "testPreviewProxyHasConsistentLargeTargetAndMissingFileHelp",
    "testAboutButtonsUseEqualFixedFrames",
    "testModePickerMatchesViewerEditorAndSettings",
    "testCaptureSettingsContainOnlyLiveProxyOptions",
    "testProxyMenuRendersPhotoAndMovieThumbnails",
    "testCreateTransformSwitchToCodeAndReviewLimits",
    "testColorTransformEditorAndServiceFailureRemainReviewable",
    "testCustomSecretExpirationRejectsZeroAndSupportsWeeks",
    "testNumberedShortcutEditorShowsItsModifierControls",
    "testReviewMediaDetailsInBothAppearances",
    "testTerminalReplacementDialogInBothAppearances",
    "testRowButtonSettingsAreIndependentAndRestorable",
    "testConfiguredRowButtonsStayIndependentAndSafeInMenuAndHistory",
    "testInlineMoreCanShowDetailsAndEnterTheEditor",
    "testSearchPrefillAppendsAndExplicitSelectAllReplaces",
    "testMaskedRevealStaysAtItsOriginalPositionOnHover",
    "testSearchedImageRetainsThumbnailAfterEditingAndClearingQuery",
    "testDividerDragsStayInsideHistoryAtTopMiddleAndBottom",
    "testOutsideHistoryEdgesResizeWithoutMovingOppositeEdges",
    "testWhatsNewOpensFromStatusMenuInBothAppearances",
    "testAboutCanReopenWhatsNewAndExplainMissingNotes",
    "testTransformSettingsUseTrailingSwitchesAndOpenHistory",
    "testPermissionAndCaptureAgreeAboutIgnoredApps",
    "testResetActionUsesDangerInkWithoutResettingOnDisplay",
    "testEveryExpirationMenuUsesOneFrameFromMinutesToNever",
    "testLogsKeepFixedActionsAtBothWindowWidths",
    "testFullPreviewsHaveExactlyOneHeaderMoreAndPeekHasOneFooterMore",
    "testHideAgainKeepsTheRevealFrameAndOnlyRevealsOnClick",
    "testStatusMenuCommandsAlignWithRecentRecords",
    "testImageAndVideoSwitchesAndFolderListsStayIndependent",
    "testTransformMethodFollowsPreviewSegmentsAndHighlightsEditing",
    "testNumberedPasteUsesAKeycapAndFourEqualModifierButtons",
    "testSettingsSearchFindsOptionsAndClearsWithoutChangingThem",
    "testAnimationHintsReplayWithoutChangingCapturePreferences",
    "testPasteOnClickOptionCaptionInGeneralAndPermissions",
    "testFourRowStripUsesOnlyOccupiedRowsAndShrinksAfterDeletion",
    "testViewFontAndSizePreviewCanBeResetWithoutChangingOtherChoices",
    "testSettingsSearchLinksToRowClickAndNavigatesUsingTheKeyboard",
    "testEarlierImageOnlyChoicesKeepVideosOffUntilChosen",
    "testLargeContentFontPreservesHistoryMenuAndStripControls",
)


PAPER_NEST = (
    "PaperNestNativeTests/testOneRowStripMenuKeepsRowsIconsAndDeliveryChoicesTogether",
    "PaperNestNativeTests/testLinkExpirationReviewsTwoWeeksAndAppliesOnlyToTheSelectedItem",
    "PaperNestCleanupTests/testDateRangeCombinesTypesAndResetRestoresTheSafeSelection",
    "PaperNestCleanupTests/testFilterReviewCancelAndDeleteExactSelection",
    "PaperNestCleanupTests/testLightCleanupSelectionAndReview",
    "PaperNestCleanupTests/testSelectAllRedactsProtectedItemsAndCancelPreservesHistory",
    "PaperNestCleanupTests/testDarkCleanupProtectedAndEmptyResults",
    "PaperNestCleanupTests/testMinimumWindowKeepsEveryPartReachable",
    "PaperNestCleanupTests/testBlockedPaneShowsNoCountsOrRecords",
    "PaperNestExportTests/testTextSelectsMarkdownAndCancelsWithoutWriting",
    "PaperNestExportTests/testSaveOptionsClosesThePanelAndAsksForSettings",
    "PaperNestExportTests/testProtectedDenialThenCancelAtUnprotectedCopyWarning",
    "PaperNestExportTests/testProtectedWarningInDarkAppearanceNeverWritesTheUnprotectedFile",
    "PaperNestGuideTests/testSetupLight",
    "PaperNestGuideTests/testSetupDark",
    "PaperNestGuideTests/testCompactSetupLight",
    "PaperNestGuideTests/testCompactSetupDark",
    "PaperNestGuideTests/testSetupHasTheSizesOfTheDesign",
    "PaperNestGuideTests/testWhatsNewHasTheSizesOfTheDesignAndOffersFilterSets",
    "PaperNestGuideTests/testTheChooserAddsAFilterToTheCustomListAndTheReview",
    "PaperNestGuideTests/testLoweringTheHistoryLimitAsksOverSetupLight",
    "PaperNestGuideTests/testLoweringTheHistoryLimitAsksOverSetupDark",
    "PaperNestGuideTests/testTabGoesFromTheOptionsPastTheSampleToEnlarge",
    "PaperNestGuideTests/testClosingTheWindowKeepsAFirstRunPendingAndEscapeDoesNotSkipIt",
    "PaperNestGuideTests/testSkipKeepsBasicUntilResumedSetupIsApplied",
    "PaperNestGuideTests/testSkippedRelaunchWithoutDraftAppliesExistingCodeLists",
    "PaperNestGuideTests/testRejectedSetupKeepsDraftForEditingAndRetry",
    "PaperNestGuideTests/testRejectedTourKeepsPreviewAndAllowsANewSelection",
    "PaperNestGuideTests/testClickPasteAndSpacePeekStayExclusiveThroughFinish",
    "PaperNestGuideTests/testTourLight",
    "PaperNestGuideTests/testTourDark",
    "PaperNestNativeTests/testMenuPinKeepsAmberColumnAndShortcutWhenMovingInAndOutOfPinnedFirst",
    "PaperNestNativeTests/testSettingsSearchRevealsActualViewAndRecipeControls",
    "PaperNestNativeTests/testEditingAQuickStripCardStaysInItsPeek",
    "PaperNestNativeTests/testMaskedPreviewDeliveryRemainsDisabledAfterRevealing",
    "PaperNestNativeTests/testHistoryLayoutOffersTallChoicesAndWrapsFiltersOnlyWhenRequested",
    "PaperNestNativeTests/testTransformReviewsKeepOriginalAboveResultAndConfirmReplacement",
    "PaperNestNativeTests/testItemDetailsShowsSaveForTextAudioAndAnAvailableImageProxy",
    "PaperNestNativeTests/testActivityMenuSwitchesSetsAndOffersCustomBeforeAListExists",
    "PaperNestNativeTests/testFourRowsSelectTheLastDataCardWithoutGivingItANumber",
    "PaperNestNativeTests/testMaskedStatusMenuDisablesPasteAndKeepsSetupAndUpdates",
    "PaperNestNativeTests/testStatusMenuOpensCleanupWithoutDiscardingTheSelection",
    "PaperNestNativeTests/testMaskingOffRestoresTheFilterRowWithAllFiltersAtItsEnd",
    "PaperNestNativeTests/testMaskedFullMenuKeepsCleanupDisabled",
    "PaperNestNativeTests/testFinishSetupFromMenuOpensTheActualGuideAndCanClose",
    "PaperNestNativeTests/testListOnlySpaceAndClickablePeekShareExpansionWithoutSendingTheRow",
    "PaperNestNativeTests/testArrowNavigationTransfersInlinePeekAndReboundSpaceKeepsItsLabel",
    "PaperNestNativeTests/testStripWrapUsesFixedCardPitchAndKeepsLayoutChoices",
    "PaperNestNativeTests/testTwoRowStripShowsPartialThirdRowAndScrollCueUntilAllCardsFit",
    "PaperNestNativeTests/testStripPeekUsesAssignedKeyAndCollapsesWithoutLeavingTheStrip",
    "PaperNestNativeTests/testKeyboardCanRebindPeekWithoutEnablingClickToPeek",
    "PaperNestNativeTests/testEmbeddedURLReviewsTheExactDestinationAndCancelPreservesSelection",
    "PaperNestNativeTests/testStandaloneLinkOpensLocalReviewAndCancelKeepsTheLinkSelected",
    "PaperNestNativeTests/testMarkdownPreviewAndRawKeepTransformAvailableWithoutEditing",
    "PaperNestNativeTests/testEditableMarkdownAndPhotoProxyOfferCompatibleTransforms",
    "PaperNestNativeTests/testRevealedManualSecretCanReviewCorrectionAndCancelWithoutMoving",
    "PaperNestNativeTests/testConfirmedFixtureCorrectionRestoresOnlyTheRevealedManualItem",
    "PaperNestNativeTests/testMenuMasterOpensCaptureWithAudioAndImageChoicesPreserved",
    "PaperNestNativeTests/testPausedCaptureMenuRestoresOnlyLegacySources",
    "PaperNestNativeTests/testAllMediaProxyDefaultIsIndependentOfLargeFilesAndCaptureMaster",
    "PaperNestNativeTests/testDebugTransformEditorLabelsCodeAndReturnsToSteps",
    "PaperNestNativeTests/testDebugFilterEditorLabelsCodeAndReturnsToRules",
    "PaperNestNativeTests/testFilterExampleShowsDebugResultAndCannotSaveCode",
)

COPY_FROST = (
    "CopyFrostTests/testProtectedMenuAfterAuthenticationKeepsPreviewsHiddenWithoutClaimingCaptureIsPaused",
    "CopyFrostTests/testAboutShowsCopyFrostName",
    "CopyFrostTests/testGeneralOffersThreeMenuBarSymbols",
    "CopyFrostTests/testSetupLayoutOffersThreeMenuBarSymbols",
    "CopyFrostTests/testGeneralSymbolsAndExamplesLight",
    "CopyFrostTests/testGeneralSymbolsAndExamplesDark",
    "CopyFrostTests/testSetupSymbolsAndExamplesLight",
    "CopyFrostTests/testSetupSymbolsAndExamplesDark",
    "CopyFrostTests/testChangingSymbolLeavesAnimationDisabled",
    "CopyFrostTests/testCompactSymbolSearchLight",
    "CopyFrostTests/testCompactSymbolSearchDark",
    "CopyFrostTests/testCompactLayoutKeepsSymbolChoicesAboveFooter",
    "CopyFrostTests/testPopulatedHistoryLight",
    "CopyFrostTests/testPopulatedHistoryDark",
    "CopyFrostTests/testEmptyHistoryLight",
    "CopyFrostTests/testEmptyHistoryDark",
    "CopyFrostTests/testAboutLayoutLight",
    "CopyFrostTests/testAboutLayoutDark",
)


PANEL_AND_SETTINGS = (
    "CopyFrostLayoutTests/testViewOptionsCentersIconsAboveLabelsInEqualTiles",
    "CopyFrostLayoutTests/testViewOptionsAlignsDensityTypeFontAndAppearance",
    "CopyFrostLayoutTests/testViewOptionsDensityAndSizeAtNormalWidth",
    "CopyFrostLayoutTests/testViewOptionsDensityAndSizeAtMinimumWidth",
    "CopyFrostLayoutTests/testStripReturnUsesSelectedSlot",
    "CopyFrostLayoutTests/testStripPasteHintIsPassive",
    "CopyFrostLayoutTests/testStripCopyHintFollowsManualDelivery",
    "CopyFrostLayoutTests/testPlaySitsInTheCenterOfVideoAndAudioPictures",
    "CopyFrostLayoutTests/testStripRowLimitsChangeHeightAndOverflow",
    "CopyFrostLayoutTests/testStripScrollsASelectedCardClearOfTheArrowsAndTheFade",
    "CopyFrostLayoutTests/testStripIconAndPasteOptionsWorkAcrossRowLimits",
    "CopyFrostLayoutTests/testStripOpensWithoutHeaderFocusRings",
    "CopyFrostLayoutTests/testIconlessStripOpensWithoutHeaderFocusRings",
    "CopyFrostLayoutTests/testIconlessStripKeepsKeyboardSelectionAfterOptionsClose",
    "CopyFrostLayoutTests/testStripSpacePeekShowsActionsBelowCardsAndCollapses",
    "CopyFrostLayoutTests/testMenuCaptureMediaNamesSurvivePauseAndResume",
    "CopyFrostPreviewTests/testHistorySaveBetweenEditAndInfo",
    "CopyFrostPreviewTests/testHistoryTextMenusAndEditorExclusion",
    "CopyFrostPreviewTests/testRowMenuShowDetailsOpensTheDetailsPopover",
    "CopyFrostPreviewTests/testDiscardQuestionKeepsTheDraftOnReturnAndEscape",
    "CopyFrostPreviewTests/testHistorySpacePeekActions",
    "CopyFrostPreviewTests/testQuickStripSpacePeekActions",
    "CopyFrostPreviewTests/testCompactImageSaveHeader",
    "CopyFrostPreviewTests/testVideoSaveHeader",
    "CopyFrostPreviewTests/testOtherMediaAndVerifiedProxySaveHeaders",
    "CopyFrostPreviewTests/testBasicCompactImageReviewsDimensions",
    "CopyFrostPreviewTests/testCaptionedImageRetainsTextActions",
    "CopyFrostPreviewTests/testBasicVideoReviewsMediaSummary",
    "CopyFrostPreviewTests/testMediaSetKeepsVideoPinOrder",
    "CopyFrostPreviewTests/testBasicAudioReviewsDuration",
    "CopyFrostPreviewTests/testBasicPDFReviewsOnlyFileName",
    "CopyFrostPreviewTests/testBasicImageProxyReviewsVerifiedName",
    "CopyFrostPreviewTests/testHistoryImagePeekReviewsDimensions",
    "CopyFrostPreviewTests/testQuickStripImagePeekReviewsDimensions",
    "CopyFrostPreviewTests/testImageDetailsUseVerifiedPixelsAndSize",
    "CopyFrostPreviewTests/testAvailableProxyDetailsUseOriginalBytes",
    "CopyFrostPreviewTests/testVideoAudioPDFAndFileDetails",
    "CopyFrostPreviewTests/testBinProxyKeepsPDFMetadataAndRecovery",
    "CopyFrostPreviewTests/testDeletedProxyKeepsImageMetadataAndRecovery",
    "CopyFrostPreviewTests/testUnavailableProxyKeepsPDFMetadataAndRecovery",
    "CopyFrostPreviewTests/testMaskedPreviewKeepsActionsAndMetadataPrivate",
    "CopyFrostPreviewTests/testProtectedDetailsExcludeSaveUntilReveal",
    "CopyFrostPreviewTests/testLockedHistoryHasNoPreview",
    "CopyFrostPreviewTests/testTallPictureStaysInsideTheHistoryPeek",
    "CopyFrostPreviewTests/testRenderedMarkdownKeepsSearchMarksInProseAndInlineCode",
    "CopyFrostPreviewTests/testOpenMenusCloseWhenARecordingStarts",
    "CopyFrostPreviewTests/testClicksPastEitherEndOfTheFiltersChooseNothing",
    "CopyFrostSettingsTests/testGeneralStartsWithSetupAndKeepsStartupSeparate",
    "CopyFrostSettingsTests/testNormalSectionsLight",
    "CopyFrostSettingsTests/testNormalSectionsDark",
    "CopyFrostSettingsTests/testCompactSectionsLight",
    "CopyFrostSettingsTests/testCompactSectionsDark",
    "CopyFrostSettingsTests/testArrowKeysFollowASectionClickedAfterATab",
    "CopyFrostSettingsTests/testMinimumKeyboardNavigationRemembersEachSection",
    "CopyFrostSettingsTests/testSinglePagesDoNotInheritSubsections",
    "CopyFrostSettingsTests/testMinimumSearchSelectsSectionAndPaneWithoutScrolling",
    "CopyFrostSettingsTests/testHistoryLimitOnlyPersistsAfterApply",
    "CopyFrostSettingsTests/testLockedSettingsKeepLibraryHidden",
    "CopyFrostSettingsTests/testMaskedSettingsKeepLibraryHidden",
    "CopyFrostSettingsTests/testCaptureLimitFieldsSaveRestoreAndExplain",
    "CopyFrostSettingsTests/testProtectedItemsAndActiveAppTitles",
    "CopyFrostSettingsTests/testTelemetryChartCardKeepsItsControlsAndSizes",
    "CopyFrostSettingsTests/testGlobalShortcutKeyCapRecordsClearsAndRestores",
    "CopyFrostLibraryTests/testActivityPreviewAndLibraryReflow",
    "CopyFrostLibraryTests/testFilterSearchEditorAndConfirmedPresetRestore",
    "CopyFrostLibraryTests/testRemovingAFilterAsksAfterTheEditorCloses",
    "CopyFrostLibraryTests/testAddRulePromptWaitsForAnAppAndCancels",
    "CopyFrostLibraryTests/testSavedRecipeRowsAndBuiltInExample",
    "CopyFrostLibraryTests/testStepRowsAreAddedChangedMovedAndRemoved",
    "CopyFrostSupportTests/testBugReportFromFirstFieldToCopiedText",
    "CopyFrostSupportTests/testClosingADraftAsksFirstAndEscapeKeepsIt",
    "CopyFrostSupportTests/testSuggestionAndUnpublishedPages",
    "CopyFrostPaneTests/testHeadingActionsAndBlockedContent",
    "CopyFrostPaneTests/testInitialPanesAndSiblingDestinations",
    "CopyFrostPaneTests/testLayoutAndShortcutBindings",
    "CopyFrostRowTests/testClickPreferencesAndHistoryToolsFollowDelivery",
    "CopyFrostRowTests/testPasteWithoutPermissionReadsCopyAndPointsAtSettings",
    "CopyFrostRowTests/testStatusAndMissingProxyDeliveryButtons",
    "CopyFrostRowTests/testOpenImageLosesTransformWhenOriginalDisappears",
)


def identifiers(extended=False, *, paper=False):
    if paper:
        if extended:
            raise ValueError("Select one test suite.")
        return list(PAPER_NEST + COPY_FROST + PANEL_AND_SETTINGS)
    return ["HistoryPanelSmokeTests/" + name for name in (EXTENDED if extended else DEFAULT)]


def cases(nodes, bundle=None):
    if not isinstance(nodes, list):
        raise ValueError("Missing test nodes")
    for node in nodes:
        if not isinstance(node, dict) or not isinstance(node.get("nodeType"), str):
            raise ValueError("Malformed test node")
        kind = node["nodeType"]
        parent = node.get("name") if kind == "UI test bundle" else bundle
        if kind == "Test Case":
            yield bundle, node
        yield from cases(node.get("children", []), parent)


def passed(summary, tests, extended=False, *, paper=False):
    if not isinstance(summary, dict) or not isinstance(tests, dict):
        return False
    expected = identifiers(extended, paper=paper)
    counts = dict(totalTestCount=len(expected), passedTests=len(expected), failedTests=0, skippedTests=0)
    if any(type(summary.get(key)) is not int or summary[key] != value for key, value in counts.items()):
        return False
    if summary.get("result", "Passed") != "Passed" or summary.get("expectedFailures", 0) != 0:
        return False
    actual = []
    try:
        for bundle, case in cases(tests.get("testNodes")):
            name = case.get("nodeIdentifier")
            if bundle != BUNDLE or case.get("result") != "Passed" or not isinstance(name, str):
                return False
            actual.append(name[:-2] if name.endswith("()") else name)
    except ValueError:
        return False
    return sorted(actual) == sorted(expected)


if __name__ == "__main__":
    args = sys.argv[1:]
    if args in (["--list-extended"], ["--list-paper"]):
        for identifier in identifiers(args == ["--list-extended"], paper=args == ["--list-paper"]):
            print(BUNDLE + "/" + identifier)
        sys.exit(0)
    if len(args) not in (2, 3) or (len(args) == 3 and args[2] not in ("--extended", "--paper")):
        sys.exit("Pass the summary, test tree and optional --extended or --paper.")
    extended = args[2:] == ["--extended"]
    paper = args[2:] == ["--paper"]
    with open(args[0]) as summary, open(args[1]) as tests:
        if not passed(json.load(summary), json.load(tests), extended, paper=paper):
            sys.exit("Expected each selected native UI case to pass exactly once with zero failures and skips.")
    print("Verified %d named native UI test(s), zero failures and skips." %
          len(identifiers(extended, paper=paper)))

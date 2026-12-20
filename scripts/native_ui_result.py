# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later

import json
import sys

BUNDLE = "CopyNestNativeUITests"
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
    "testSingleClipboardSwitchAndSharedFolderListStayIndependent",
    "testTransformMethodFollowsPreviewSegmentsAndHighlightsEditing",
    "testNumberedPasteUsesAKeycapAndFourEqualModifierButtons",
    "testSettingsSearchFindsOptionsAndClearsWithoutChangingThem",
    "testAnimationHintsReplayWithoutChangingCapturePreferences",
    "testPasteOnClickOptionCaptionInGeneralAndPermissions",
    "testFourRowStripUsesOnlyOccupiedRowsAndShrinksAfterDeletion",
    "testViewFontAndSizePreviewCanBeResetWithoutChangingOtherChoices",
    "testSettingsSearchLinksToRowClickAndNavigatesUsingTheKeyboard",
    "testFolderConsentAndLegacyMediaChoicesNeedExplicitOptIn",
    "testLargeContentFontPreservesHistoryMenuAndStripControls",
)


def identifiers(extended):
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


def passed(summary, tests, extended=False):
    if not isinstance(summary, dict) or not isinstance(tests, dict):
        return False
    expected = identifiers(extended)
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
    if args == ["--list-extended"]:
        for identifier in identifiers(True):
            print(BUNDLE + "/" + identifier)
        sys.exit(0)
    if len(args) not in (2, 3) or (len(args) == 3 and args[2] != "--extended"):
        sys.exit("Pass the summary, test tree and optional --extended.")
    extended = len(args) == 3
    with open(args[0]) as summary, open(args[1]) as tests:
        if not passed(json.load(summary), json.load(tests), extended):
            sys.exit("Expected each selected native UI case to pass exactly once with zero failures and skips.")
    print("Verified %d named native UI test(s), zero failures and skips." % len(identifiers(extended)))

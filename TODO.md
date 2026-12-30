# TODO list
Open work first, then the manual checklist, then what is done. A ticked check in the manual checklist is covered by the named test.

## Links
**Internal**:

- [docs/design.md](docs/design.md)
- [docs/ui-design.md](docs/ui-design.md)
- [docs/components/README.md](docs/components/README.md)
- [docs/ui/studio/updates.md](docs/ui/studio/updates.md)

## Before the first release
- [ ] Set the Apple team, make a signed archive and run the [device checks](docs/engineering/copyfrost-device-checks.md) on it
- [ ] Prepare the App Store upload: export compliance key, reviewer notes ([plan](docs/plan/infra-05-appstore-submission-prep.md))
- [ ] Check the paste permission in the signed app: an old Accessibility grant still counts, and System Settings lists CopyFrost ([device checks](docs/engineering/copyfrost-device-checks.md))
- [ ] Make the first release
- [ ] Choose a public support email, add it to [SUPPORT.md](SUPPORT.md) and decide if the Help forms ship in Release
- [ ] Add the Website and App Store addresses to Help and About. The [web site](https://virtualvfix.github.io/CopyFrost/) is online, and its address changes when it gets a domain.
- [ ] In the App Store version, let About say that the source code is under GPL and the app is under [separate terms](LICENSE-APPSTORE.md)

## App
- [ ] Fix the code style and choose a linter or formatter
- [ ] Refactor the places that solve the same thing in different ways
- [ ] Add an event bus
- [ ] Add an events manager with a queue for operations that depend on each other
- [ ] Let a record change category without going through Secrets
- [ ] Let people choose the preview buttons, as they can for History and menu row buttons
- [ ] Use the macOS pasteboard detect APIs ([plan](docs/plan/feature-07-macos26-detect-apis.md))
- [ ] Detect person names in more languages than English
- [ ] Add "Paste as text" for text files
- [ ] Show the duration on Quick strip audio and video cards
- [ ] Leave a gap around inline code in the Markdown preview, as the design does. Its box touches the word before it
- [ ] Mark an image that can't be decrypted before its thumbnail or preview is opened
- [ ] List a record whose own ID is damaged, and include it in "Remove unpinned"
- [ ] Open an old database (version 7 or 8) that holds a damaged row instead of stopping with an error
- [ ] With the system clock set back, keep every new copy instead of letting the next one replace it
- [ ] Show which records hold the same pin slot instead of "Couldn't load history"
- [ ] Cloud sync and an iOS companion, both blocked on provisioning ([sync](docs/plan/feature-12-cloudkit-sync.md), [iOS](docs/plan/feature-13-ios-companion.md))

## Security
- [ ] Encrypt the whole database, including the metadata columns ([plan](docs/plan/feature-10-sqlcipher-db-encryption.md))
- [ ] Add rotation of the encryption key
- [ ] Apply idle lock and expiry while the Save to File panel is open
- [ ] Close the Add Rule sheet when History locks

## Design and languages
- [ ] Let native speakers read the eleven translations, the open questions are in the [word lists](docs/engineering/words/README.md)
- [ ] Listen to the app with VoiceOver in at least one long language and one without spaces
- [ ] Finish the Code editor for filters and transforms, now Debug only
- [ ] Decide when New Filter and New Transform go into Release, then check and enable them

## Owner decisions
- [ ] Ordinary long links are hidden as Secrets. Proposal: hide a link only when one of its parts looks like a token
- [ ] The app pastes a hidden secret after authentication without showing it, the design asks to reveal it first
- [ ] A History search by app name also finds protected records. Proposal: skip them
- [ ] Code from other people: the contributor agreement went away with CONTRIBUTING.md. Without one, a pull request comes in under the GPL only and can't go into the App Store version. Proposal: ask each author for permission before a merge
- [ ] Help still says "Link coming soon" for Getting Started and Frequently Asked Questions. Proposal: open the [tutorial](docs/release/docs/tutorial.md) and the [answers](docs/release/docs/faq.md) on `main`, and hide Website and Rate until they have an address
- [ ] Reset All Settings also deletes custom filters and doesn't say so. Proposal: keep them, as it keeps custom transforms, and say so
- [ ] The privacy policy leaves out what the local log holds: the names of apps you copy from and paste into, up to 500 entries for up to 30 days, not cleared with the records. In Release it can't be saved as a file. Proposal: correct [PRIVACY.md](PRIVACY.md) after the owner has read the wording
- [ ] Settings and code for a sync that doesn't exist are still in the app. Proposal: remove them, old settings must still load
- [ ] The sheet for a global shortcut saves at once and has only Done. The design has Use default, Cancel and Save, but no way to remove a shortcut

## Manual verification checklist
Use sample data only. An open line needs a person. `make run` is enough except for the last section.

### Clipboard capture
- [ ] Basic capture. How: copy text in another app. See: a row at the top of History within about a second. Doc: [capture-arch](docs/components/capture-arch.md)
- [x] Dedupe: the same text copied twice stays one row and moves up. Tests: `testBumpKeepsUUIDPinPayloadsAndEarlierProtectedTTL`, `testBumpedRowSurfacesFirstInRecent`
- [ ] Access prompt (macOS 15.4+). How: run `defaults write <bundle-id> EnablePasteboardPrivacyDeveloperPreview -bool yes`, then copy. See: at most one system prompt, with "never" nothing is saved and nothing crashes. Doc: [permission-deferral-arch](docs/components/permission-deferral-arch.md)

### Sensitive skips
- [ ] Password manager. How: copy a password from a real password manager. See: no row. Doc: [capture-arch](docs/components/capture-arch.md)
- [x] Ignored apps: a copy from a listed app is not saved, also when only the declared source names it. Tests: `testDeniedSourceSkipped`, `testDeniedDeclaredSourceSkipsBeforeAnyContentRead`
- [ ] Other clipboard managers. How: copy a Secret from CopyFrost while another manager runs. See: the other manager does not save it.

### Secrets and masking
- [x] A 64-character hex token is treated as a Secret with a short lifetime, and the mask has the same number of dots for any length. Tests: `testSixtyFourHexTokenIsCredentialShapedEndToEnd`, `testMaskDotsNumberTheSameForEveryLength`
- [ ] Card number. How: copy 4111 1111 1111 1111. See: a masked row under Secrets. Doc: [classifier-arch](docs/components/classifier-arch.md)
- [ ] Reveal. How: choose Reveal on a masked row and authenticate if asked. See: the content in place, then Hide again masks it.
- [x] Personal info: a name or phone number is tagged, and the row is never dropped. Tests: `testRealTaggerDetectsPersonName`, `testRealTaggerDetectsPhoneNumber`, `testPIIRowIsNotAutoDropped`

### History window
- [ ] Open shortcut. How: press Option+Command+V in another app. See: History opens with the search field ready.
- [x] Search: `%` and `_` are plain characters, `*` and `?` are wildcards. Tests: `testMetadataSearchPercentIsLiteralNotWildcard`, `testMetadataSearchUnderscoreIsLiteralNotWildcard`, `testOneUnicodeCharacterAndEscapedSignsWithLiteralPunctuation`
- [ ] Paste. How: turn on Paste into active app, allow Accessibility, pick a row, press Return. See: the content lands in the previous app. Doc: [paste-delivery-arch](docs/components/paste-delivery-arch.md)
- [x] Pin and expiry: a pinned row stays after its lifetime, unpinned rows go. Tests: `testExpiredPinnedRowStaysVisible`, `testFireDropsExpiredRowAndSchedulesNothingFurther`
- [x] Row age is shown as relative text. Test: `testVisibleAgesShortenHoursOnly`
- [x] Move to Secrets asks first, then the row is protected. Tests: `testEveryRouteAsksAndOnlyTheAnswerActs`, `testReclassifiedRowPastesConcealed`
- [x] A record that can't be decrypted says "Can't read this item" and offers Delete. Tests: `testUnreadableRowDisplaysCaptionNotMaskAndNotBlank`, `testDeleteAsksTheUsualQuestionAndIsTheOnlyThingThatWorks`

### Menu bar and notices
- [x] The status menu shows recent records and open notices. Tests: `testStatusMenuCommandsAlignWithRecentRecords`, `testNoticesShareOneSummaryAndOpenReview`
- [ ] Notice badge. How: cause a notice, for example copy a very large image. See: a badge on the menu bar icon.
- [x] An image over the size limit gives one notice without content, and it can be muted. Tests: `testScreenshotWithOnlyOversizedImageFiresOversizeSkip`, `testOversizedTitleAndMessageAreMetadataOnly`, `testSuppressRemovesLiveAdvisoryAndMutes`
- [x] Text over the size limit gives its own notice. Tests: `testOversizedTextTitleAndMessageAreMetadataOnly`, `testOversizedTextSuppressionWritesRemovesAndThenDrops`
- [ ] "Raise limit". How: press it on a size notice. See: Settings, Capture opens at the size limits.
- [x] Notices that need action can't be muted. Tests: `testPermissionAlwaysPresentsEvenIfRawValueInSuppressedSet`, `testPermissionKindRendersNoSuppressButton`

### Settings
- [x] With copied images off, an image is neither saved nor reported. Tests: `testClipboardImageDisabledSkipsWithoutContentRead`, `testClipboardImageDisabledBeatsOversizeCheck`
- [x] Capture has whole-number fields for the maximum image size (1-50 MB) and text size (1-16 MB). Test: `testCaptureLimitFieldsSaveRestoreAndExplain`
- [x] A language chosen in General is in use after Restart Now, and Same as macOS brings the old one back. Tests: `testANewLanguageIsInUseAfterRestartNow`, `testChoosingALanguageOffersARestartUntilItIsTakenBack`
- [x] Damaged saved settings give one settings reset notice. Test: `testSecurityRelevantFallbackMapsToOneSettingsResetNotice`

### Watched folders
- [ ] Screenshot capture. How: in Settings, Capture, turn on the image folder switch, choose the screenshot folder, press Command+Shift+3. See: a new row. Doc: [capture-arch](docs/components/capture-arch.md)
- [x] A file over the size limit is never read and gives only a notice. Tests: `testOverCapAttributeSizeIsNotRead`, `testWatcherOversizedFileFiresAdvisoryNotice`
- [x] A file is not saved when the switch goes off or capture pauses while it is being read. Tests: `testMidFlightIngestAbortsWhenCaptureDisabledDuringStableWait`, `testMidFlightIngestAbortsWhenPausedDuringStableWait`
- [ ] Lost folder. How: delete a watched folder, then start the app again. See: a folder access notice without "Don't show again".

### Pause and resume
- [x] Nothing copied while paused is saved later, and new copies are saved after Resume. Tests: `testResumeDoesNotCaptureClipCopiedWhilePaused`, `testFileFromPauseIsNotIngestedAfterResumeButNewFileIs`, `testResumeAfterPauseResumesCapturing`

### Screen recording
- [ ] History window. How: with window exclusion on, record with Command+Shift+5 and other recorders, open History. See: the window is left out. Note each recorder that still shows it. Doc: [screen-capture-exclusion-arch](docs/components/screen-capture-exclusion-arch.md)
- [ ] Status menu. How: open it several times while recording. See: it is left out from the first frame.

### Never checked yet
- [ ] Increase Contrast, Reduce Transparency and VoiceOver by ear
- [ ] Everything behind a successful Touch ID or password prompt
- [ ] A real save, then a lock while the "File saved" panel is open
- [ ] Delete on a damaged record in the running app

### Signed app only
Build it as the [signed build guide](docs/engineering/signed-build.md) says.

- [ ] Secure Enclave key. How: start the signed app and read its log. See: a hardware key line, History still opens after a restart. Doc: [security-arch](docs/components/security-arch.md)
- [ ] Keychain migration. How: start with an older key item. See: History still opens and no second key appears on the next start.
- [ ] Secure Enclave fallback. How: run an unsigned Release build. See: a fallback notice that can't be muted. Doc: [notifications-arch](docs/components/notifications-arch.md)
- [ ] Custom transform. How: run a test in the transform editor. See: a result from the transform service.
- [ ] Language. How: in Settings, General, Setup & files choose Deutsch and press Restart Now. See: one German copy with General open, and the same choice in System Settings, Language & Region. Doc: [ui-settings-arch](docs/components/ui-settings-arch.md)
- [ ] Debug, then Release in one account. See: whether the Keychain asks for a password.

## Done
- [x] History window: view options layout, a repeated copy moves to the top, row menu cleanup
- [x] Move records to Secrets and back, with a choice of category on the way back
- [x] Resize the History window and the preview divider
- [x] Buttons on the preview, and a choice of row buttons for History and the menu
- [x] No total storage limit, old unpinned records roll over, pins and "Never" keep records
- [x] Pins: Command+number, one pin button, "Expired" at the end of a countdown
- [x] Transform button on rows and in the preview
- [x] Quick strip keeps the shape of image previews
- [x] Secrets: masked display, Reveal button, a new mask style applies to records that have saved ends
- [x] Notification system, log storage and the Logs page in Settings
- [x] GPL v3 or later for the source and [separate terms](LICENSE-APPSTORE.md) for the App Store version
- [x] User pages with a tutorial, answers and screenshots on `main`, [developer pages](docs/README.md) on `dev`
- [x] Screen capture switch

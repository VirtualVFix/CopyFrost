# CopyFrost verification

[Gallery](../ui/gallery.html#home) · [Interactive design](../ui/activities.html) · [Design changes](../ui/design-compare.html#diff/dark/frost/cf-history) · [Design vs. native app](../ui/compare.html#compare/dark-cf-history) · [Change notes](../ui/copyfrost-notes.md)

This is a local Swift development build with synthetic test data. The review does not authorize distribution. The project still requires a signed upgrade and device verification before using personal History. The [signed build instructions](signed-build.md) describe the separate checks.

## Source and continuity

The manager reconciled the integrated [Paper Nest work](paper-nest-verification.md) with the current owner checkout, including the accepted artwork, language rules and pending GPL edits. The protected checkout is `codex/swift-delivery`. The private candidates descend from the Swift `main` commit. No Rust rewrite or branch replacement is part of this update.

| Input | Identity |
|---|---|
| Swift main | `52f7f1f3e8adb48fee08310139b704d45adc9fa9` |
| Owner checkout at handoff | `346f0c184f1ec128a14455cf5b1dee702c9c0263` |
| Paper Nest integration | `747408c5a2c1ec3c57149edaa5cfa252fa934e3a` |
| Previous 489-file Swift input digest | `d93332d905f2c92b51c09f6b9229cc2c7efaea6e8794a641e9de49b252e3ef86` |
| Reconciled baseline | `5ba7a6c2617a52679878d5011e929bf093b18550` |
| Baseline tree | `5c2d195dfa7afa9d8466ac25bea1476de6b71806` |
| Tested Swift revision | `e2aa132f9ff7cab8b08d4aa16314107e48f75e35` |
| Tested tree | `1421e9e580601f7b50c27bb3a448e8ba36d75367` |
| SHA-256 of 510 verification inputs | `225030383b32f9b6842f488f905c8f886260708aebf668928b4fca430c99f2d4` |

The Xcode product and executable are `CopyFrost.app/Contents/MacOS/CopyFrost`. The project, scheme and internal modules keep their existing identifiers. The app ID remains `ai.copynest.CopyNest`. The embedded `CopyNestTransformService.xpc`, its service ID, the Keychain access group, settings domain, History location, authenticated payload formats, bookmarks and shortcut identifiers remain compatible. The sample upgrade opens encrypted records, restores pins and reloads settings in temporary storage. It uses no existing user vault.

The app presents GPL v3 or later and includes both MIT notices. The earlier license grants remain intact. Website and Source keep their existing repository destinations. All 17 files in the [accepted reference manifest](../ui/frost/reference.sha256) are checked separately. The [frozen concept sources](../ui/frost/README.md#sources) preserve the HTML, JavaScript and CSS used in this review. A concurrent change to the standalone concept introduces a 560 ms Fox bow for Capture. The native app and interactive design retain the 350 ms Capture required by this brief. The concurrent concept and its separate stylesheet remain untouched.

## What changed

**CF1. Product identity.** App menus, permission explanations, alerts, Help, updates, search results, accessibility copy, example input, default export names, bundle metadata and signed build paths use CopyFrost. The Base64 example now decodes to the same name as its matching encode example.

**CF2. Artwork and appearance.** Both built asset catalogs contain the ten 1× and 2× Finder renditions from 16 to 512 points, plus both Ice Fold and both Paper Fox images. Xcode emits a four-rendition compatibility `.icns` alongside the complete catalog. The packaged Finder icon is light. The running app requests the matching variant from AppKit. Finder refresh, runtime Dock caching and differences across macOS versions remain manual checks.

CopyFrost follows [AppKit’s application appearance model](https://developer.apple.com/documentation/appkit/nsapplication/appearance). The application retains the desktop appearance while explicit Light and Dark choices apply to its windows. Setup and What’s New can therefore preview System correctly while a fixed appearance remains active. All 24 prior window-protection calls use the shared preparation path, which applies capture policy before appearance. Four additional window presentations use it as well. The Paper Fox layer is decorative. Increased contrast and reduced transparency suppress it. The simulated desktop never changes the owner’s wallpaper.

**CF3. Menu bar icons and feedback.** General and the Layout step share the same Fox, Paws and Clipboard setting and drawing policy. Only Finish commits setup choices. Reset, later changes back to the original choice, interruptions and stale pulse completions have regression coverage. Copy and Capture use 350 ms. Other transient actions use 520 ms. The menu-size player returns to the current resting state. The enlarged mark stays visible. Preview actions are synthetic. Restricted menu previews and an explicitly locked session have distinct descriptions. Paste feedback and logs describe sending the command without asserting that another app accepted the paste.

**Owner correction. Pin a photo.** The previous row used `pin.circle` for both states. The corrected [History example](../ui/compare.html#compare/dark-history-after) follows the original 39° path. The pin head fills amber in the same 22 × 23 point target. The photo keeps number 4, moves under the first pinned record and returns to its former position after unpinning. The native regression measured 82 amber pixels in the ring region on the old build, above the allowed single edge pixel. The new button passed the same test in Light and Dark. The row action and Settings preview now use the same path. The blue menu bar pulse stays separate. The focused report at `reports/2026-12-23-pin-photo.html` includes both builds and all four appearance combinations.

**CF4. Comparisons.** The current design and both comparison pages use matched synthetic examples. The [coverage guide](../ui/design-comparison.md) explains the screen counts and links. The [pin check](../ui/compare.html#compare/dark-history-after) compares the selected photo and its unchanged number. The dated [Paper Nest design comparison](../ui/design-compare-2026-12-23.html), [Paper Nest desktop comparison](../ui/compare-2026-12-23.html) and [December 20 reference](../ui/compare-2026-12-20.html) retain their earlier artwork and names.

## Verification sequence

The first selection deliberately exercised the new requirements against the previous design. The existing identity, seven-step guide and keyboard behavior provided positive controls. Counts below are test methods. One method can contain several failing assertions.

| Earlier test pass | Passed | Failed | Finding |
|---|---:|---:|---|
| Package baseline | 26 | 13 | Missing name, icon assets, About sizing, preset support and search |
| Native baseline | 1 | 3 | Original name and missing choices in both pickers |
| Review corrections, first pass | 49 | 5 | Storage-full resume, paste feedback, lock semantics, live choice propagation and unbundled artwork |
| Review corrections, second pass | 100 | 3 | Popover state, review illustration and encoded sample |
| Review corrections, third pass | 108 | 4 | Live Layout display preferences, Skip hint and event wording |
| Review corrections, fourth pass | 129 | 2 | System preview, retained tour and renewal guidance |
| Original photo pin, Swift | 88 | 1 | Circle used for both pin states |
| Original photo pin, desktop | 2 | 1 | Unwanted circular ink around the tilted pin |

The manager used one isolated `copynest-mac-test` guest, started headless. It ran macOS 15.7.7 (24G720) on Apple silicon with Xcode 26.3, the 26.2 SDK, Swift 6.2.4 and XcodeGen 2.46.0. Both network families had no route, clipboard sharing and host mounts were absent, and the fixture had a separate identity. Free space was 7.6 GiB at startup. The manager checked package pins and guest space before staging the artwork. Only verified temporary copies and the job’s regenerable object cache were cleared to recover space.

| Final check | Passed | Failed | Skipped |
|---|---:|---:|---:|
| Targeted Swift regression selection | 376 | 0 | 0 |
| Full Swift Debug | 2,193 | 0 | 0 |
| Full Swift Release | 2,163 | 0 | 0 |
| Native result checker | 9 | 0 | 0 |
| Bundle and service checker | 19 | 0 | 0 |
| Xcode keyboard smoke | 1 | 0 | 0 |
| Targeted native controls | 3 | 0 | 0 |
| Extended desktop suite | 97 | 0 | 0 |
| Design desktop suite | 70 | 0 | 0 |
| System appearance, audio selection | 1 | 0 | 0 |
| System appearance, remaining selection | 44 | 0 | 0 |

The Debug suite covers 1,275 Core and 918 UI-package methods. Release covers 1,262 Core and 901 UI-package methods. Targeted selections overlap the full suites. The Xcode smoke check and focused desktop cases also repeat covered methods. Both Xcode builds contain arm64 and x86_64 app and helper executables. Runtime execution used Apple silicon. The builds are unsigned.

The two desktop suites cover 167 distinct methods. Their 152 named Light and Dark attachments came from one verified fixture bundle and executable. The two successful, disjoint System selections repeated 45 of these methods. They provided another 152 attachments on the same input. The first selection supplied all six detail windows. The second supplied the other 146. No frames from failed tests are used.

The isolated host bundle has SHA-256 `696372e6446a7fba7c0ab34d254c4fa8198ca4e050db1aff55dc6ec39948a662`. Its executable has SHA-256 `91c4e43350aa2fe232af012b14cb8c5426a0eed44f9a4643d5ec672364894157`. All 18 new CopyFrost cases passed. The General and Layout tests select Fox, Paws and Clipboard and click each of the eleven examples in each appearance. Other tests cover the smaller Settings window, keyboard search, the hidden menu, History resize and search, empty History and the seven About actions.

### Intermittent System audio result

Two additional 45-case runs under System each finished with 44 passes, one failure and no skips. Both failures occurred before opening Item details. The test did not find the audio waveform within 25 seconds. The same test passed in the regular desktop suite and when run alone under System. The isolated run returned six verified original windows for text, audio and image-proxy details across both System appearances.

Two sets of eight diagnostic reads exercised the app’s media preparation with the synthetic eight-second waveform. All 16 returned 96 nonzero bins in 6–184 ms. The video control also decoded normally. Those results do not identify what prevented the window from showing the waveform in the long test sequence. The prior failures are retained in the local report. This remains a reliability concern for this build.

A later video preflight took 30,102 ms to decode the same six-second movie in AVFoundation, after a 77 ms result. The manager paused before capturing the affected windows, restarted only the isolated guest, verified the inputs and fixture bundle again, and measured 103 ms for the same poster frame. The app’s inline thumbnail path also succeeded. That independent video slowdown does not establish a cause for the earlier waveform timeouts.

The extended suite checked the paused audio waveform and its removal on selection changes, one header More button in full preview versus one footer More action in Space peek, and the media details window in Light and Dark. Its earlier checks waited for the window and record fields. They did not require all the media measurements to be present in the screenshot. These assertions run in `HistoryPanelSmokeTests`. Native comparisons use actual windows from the synthetic Debug fixture. They do not prove signed deployment, OS permission grants or recorder-specific exclusion.

### Interactive checks

WebKit captured 1,576 design images in 40 groups. All 288 measured setup states fit their available space without a control extending below the wizard body. The earlier capture found Restore and Clear partly behind the footer and a clipped appearance hint. The updated layout retains those controls and the caption below the preview.

A background page could leave the menu bar pin visible indefinitely while animation frames were suspended. The replacement ends the temporary state on a separate timer. Checks with frame delivery suspended, repeated clicks and both System appearances passed. One subsequent Light run saw a small Clipboard capture marker at the first check. An unchanged repeat passed. A separate instrumented pass measured all 33 combinations. The six timers scheduled for 350 ms returned in 352–354 ms, and the 27 scheduled for 520 ms returned in 521–526 ms. Every callback restored the correct small icon and held the enlarged example. The cause of the one transient Light result was not established.

### Image and navigation evidence

The [interactive design](../ui/activities.html) and [gallery](../ui/gallery.html) link to both comparisons. The [design comparison](../ui/design-compare.html#diff/dark/frost/cf-history) passed 3,201 navigation and display checks. The [native comparison](../ui/compare.html#compare/dark-cf-history) passed 1,328, including all 208 positions in Dark, Light, System dark and System light. These totals count individual page states and interactions. They do not add to the Swift or Xcode test counts.

The navigation driver first read a newly requested image before WebKit finished decoding it. The revised check waits for decoded pixels within a fixed timeout. It then verifies the requested screen, image hashes, selected appearance and positive rendered dimensions. All 6,643 WebKit states in 80 groups passed with 1,715 screenshots in the complete web record. Reconstructing the 44 current image packs from the PNG originals reproduced 2,062 display copies exactly.

The [native pair list](../ui/native-pairs.csv) includes 186 entries. Another 118 entries remain design only. The first 28 focused entries cover 112 comparisons across the four appearances. 109 window dimensions match exactly. Three setup windows in System light measured 984 × 649 points in Swift and 984 × 647 in the design. Across the entire collection, 198 dimensions match exactly, 76 more differ by at most one point and 558 differ by more. The gallery preserves natural aspect ratios and identifies differences in samples. The measurements do not establish perceptual equivalence.

The independent visual reviewer checked the source manifest, the original pin geometry and four sampled PNG hashes, plus the 56 icon comparisons and 132 measured motion rows. The first build used 27 closed Herdr assignments. Reviewers checked the visual evidence, Swift behavior, clipboard privacy and English separately. The local report at `reports/2026-12-23-copyfrost/README.md` links to screenshots, the review verdicts, the action timing record, earlier failures, translation inventories and the checkout receipt. The exact pages are retained locally under `reports/2026-12-23-copyfrost-pages/docs/ui/`.

## Corrections requested during this run

The owner identified differences in View options, Space peek, preview actions, image metadata, unavailable proxies, the capture summary, Quick strip and Settings. The original tilted pin is part of this build. The remaining items are tracked against this snapshot so that the comparison can distinguish the earlier controls from their replacements. For example, the Settings test suite could reach a control by scrolling without checking whether it appeared in the correct subsection. Those test results confirm the exercised actions, without establishing complete visual agreement.

## Independent review and outstanding device checks

The manager used isolated worktrees and unfocused Herdr tabs in the CopyNest workspace. The initial seven curators covered identity, artwork and surfaces, settings persistence, drawing, status behavior, controls and desktop regressions. A separate prototype assignment supplied the shared SVG renderer. GPT-6.3 Astra ran these assignments and independent correctness and English reviews at high effort. The clipboard privacy review used extra-high effort. All three source verdicts passed on the tested revision and independently recomputed its 510-file manifest. The manager rejected one review dispatch as evidence for the newer revision after the reviewers identified a stale hash. Its records remain separate. All three reviewers rechecked the four-file photo-pin change against the previous approval and independently confirmed the final revision.

The signed migration still needs the real application entitlements, Keychain and Secure Enclave continuity, protected data migration, previously granted folders and live sandboxed XPC operation. VoiceOver pronunciation, real hardware, Intel execution, recording tools and third-party paste recipients also require separate verification. The local suite uses simulated authorization and synthetic records. Do not infer publication or signing authority from this report.

## Language status

The owner selected English only. The existing wizard prototype retains English, German, Japanese, French, Spanish, Simplified Chinese, Korean and Russian. Its 609 source phrases and each of the seven existing translations are checked against the archive with only the product name updated. The native app still uses English source text. German, Japanese, French, Spanish, Simplified Chinese, Korean, Russian, Italian, Traditional Chinese, Portuguese and Dutch are deferred for the new controls and their spoken text.

The element inventory covers product and window names, permission explanations, notices, About and licenses, setup, Skip, Review, What’s New, menu bar icons, all eleven action labels and hints, search aliases, recording and lock messages, paste feedback, default export wording and accessibility labels. The product name remains CopyFrost in each language. The local report lists 207 native source occurrences and 171 distinct English strings in `language-coverage.csv`. The separate `wizard-language-coverage.csv` records each prototype phrase and locale, including 211 cases with updated product references. These translations still require linguistic review.

The fallback check used English, the eleven planned non-English languages and Polish as an unsupported preference. Each of the 13 runs checked 171 strings against four bundles and 83 compiled labels against explicit English expectations. This produced 8,892 bundle checks and 1,079 label checks. The four bundles declared English. Text recognition found the icon options in General, the first setup question and the local encryption and Keychain explanation in all 39 corresponding desktop samples. The native verification covers English fallback. It does not certify translations or VoiceOver pronunciation.

# Paper Nest verification

[Compare the design with Swift](../ui/compare.html) · [What changed](paper-nest-results.md) · [Delivery plan](paper-nest-plan.md) · [Gallery](../ui/gallery.html) · [Previous comparison](../ui/compare-2026-12-20.html)

## Candidate

22–23 December 2026. The Swift changes are in the local `codex/swift-delivery` working tree. Verification used the same 489 inputs as the delivered build, including the owner’s existing local edits. No change was pushed or merged into a publication branch.

| Identity | Value |
| --- | --- |
| Input manifest SHA-256 | `d93332d905f2c92b51c09f6b9229cc2c7efaea6e8794a641e9de49b252e3ef86` |
| Build environment | macOS 15.7.7, Xcode 26.3, Swift 6.2.4, SDK 26.2 |
| Deployment floor | macOS 15.0 |
| Headless guest | `copyfrost-mac-test`, Apple silicon, 1024 × 768 points at 2× |
| Shutdown | Verified stopped at 04:56 UTC on 23 December. App and fixture processes exited, the guest job was removed and no persistent capture override remained. See `guest-shutdown.json`. |
| Release executable SHA-256 | `05314b4916e5bec0b62d62f31c28bd9eebe2b6ed7e27925a2f301a84483e25be` |
| Release helper SHA-256 | `26e446c3cacd05050ad5b69508184e1ca1880d1295843ebb3e5cf3a04a58cc08` |

## Results

| Check | Evidence |
| --- | --- |
| Debug package | 2,128 passed across 220 suites. 1,270 Core tests and 858 UI library tests. Zero failures or skips. |
| Release package | 2,098 passed across 217 suites. 1,257 Core tests and 841 UI library tests. Zero failures or skips. |
| Build and bundle | The offline Swift build passed. Debug and Release each contain arm64 and x86_64 versions of the app and embedded transform service. Compilation and checks used signing disabled. Both versions passed the architecture, helper, license, privacy manifest, app icon and test-fixture exclusion checks. Release checks verified the absence of the Debug usage implementation and capture overrides. |
| Test tools | Nine desktop result reader tests and eleven bundle tests passed. Bundle tests use temporary files and simulated signer responses. |
| Desktop smoke | The keyboard, search and Escape smoke case passed during full verification. It is also part of the extended suite. |
| Paper Nest desktop | All 52 cases passed, with 66 retained screenshots. This includes applying a two-week deadline to one link, filtering by date range and type, and choosing a row limit directly from the Quick strip menu. |
| Extended desktop | All 97 regression cases passed, with 38 retained screenshots. Together the two suites have 149 distinct cases. |
| System preference | All 33 selected cases passed again. 104 captures have a separate System preference and matching effective desktop appearance. |
| Focused media | 26 package tests and two desktop cases passed on the updated movie reader before the guest was restarted. The full suites include these tests. |
| Offline review | 1,429 WebKit checks across 23 groups, including 24 navigation and layout checks. All 716 pairs and 476 design-only displays loaded with the expected images in each tested appearance. |

Debug and Release exercise overlapping functionality. Smoke, focused and System checks repeat selected actions. The desktop result checker verifies the exact test identifiers, counts, failures and skips. The staging manifest was verified before and after the run. Only synthetic fixture windows and menus were collected.

### What these results cover

The tests run production Core and SwiftUI code in a dedicated guest. The desktop host uses the production views, a synthetic store and test-only callbacks for sensitive side effects. An available local fixture can be opened in its normal preview. No host clipboard, personal vault, signed identity, external target application or cloud account is used. The screenshots show the selected window states. The manager used automated layout, control, pixel and text checks without opening a local image viewer. The named input and action tests verify behavior that cannot be established from a screenshot.

The guest build checks the code paths and resources used by the app. A successful unsigned bundle check cannot establish that the isolated transform worker will run under an Apple signature. [Signed build](signed-build.md) and [device checklist](copyfrost-device-checks.md) cover genuine XPC authorization, Keychain access across upgrades, Touch ID, OS permission prompts, live Finder and folder monitoring, external paste and capture behavior. Intel code was verified in the universal bundle. This guest executed arm64 code. The tests use macOS accessibility information to find controls. Live VoiceOver navigation needs a separate check.

## Comparison coverage

The [native page](../ui/compare.html) starts in Dark. Choose Light or System to change both panes. In System, select the simulated desktop appearance or follow the current Mac. Switch between side-by-side and slider views. Match scale treats one design CSS pixel as one native point. Turn it off to fit each picture separately. Clicking a picture opens a larger view with controls to switch sides or appearance. The simulated appearance carries between the live design and the two comparisons. Bracket keys move both panels through a long Settings page. Arrow keys move between screens.

**158 screens and 179 paired states** are shown at each of four appearances. The 716 native images include 508 independent fixture-window captures and 208 captures taken during desktop tests. The same fixture bundle and executable hashes were recorded for all batches. A further 76 WebKit captures aligned selections such as the active wizard step with the actual desktop selections.

Choose **Coverage → Design only** for the 119 additional examples without an exact screenshot. Each entry explains the gap and links to a related verified view where one exists. There are also two aliases. The Swift snippet and YAML sample have identical selected records and image hashes in all four appearances to their category examples. The board accounts for all 300 current design identifiers.

Each image was checked for size, source digest, visible content and loading indicators with local macOS text recognition. An additional 96 checks measure the rendered preview areas for the known media samples, including video posters, audio waveforms and the movie card in nine Quick strip layouts. These checks complement the action tests. They do not grade visual quality or promise pixel-perfect correspondence.

| Section | Comparisons | Matched states per appearance |
| --- | ---: | ---: |
| History | 19 | 20 |
| Menu | 6 | 6 |
| Quick strip | 9 | 9 |
| Media & files | 15 | 15 |
| File proxies | 10 | 10 |
| Activity filters | 10 | 10 |
| Code, links & Markdown | 12 | 12 |
| Transforms | 12 | 12 |
| Protection | 17 | 17 |
| Cleanup & wildcards | 11 | 11 |
| Settings | 21 | 41 |
| Setup & What’s New | 16 | 16 |
| **Total** | **158** | **179** |

### Matching and visible differences

- A window is paired by task, selection and availability. The [reviewed pair list](../ui/native-pairs.csv) records the expected design and guest capture for every part. Negative checks exchanged four sets of intact images. The validator rejected text versus proxy details, deleted versus trashed files, Markdown versus raw source and filter versus transform code. Source checks distinguish an image from a document, including the reference states for available, trashed, deleted and missing originals. Where examples differ in wording, media metadata or counts, the page identifies the difference. Approval dialogs and failure examples have separate captures.
- History, menu and Quick strip keep the trailing pin and numbered shortcuts. Native tests check real button frames, visible amber pin pixels, masked commands, order, keyboard navigation and pointer resizing. Two rows of cards at the tested width leave part of the next row visible on overflow.
- Native popovers are captured separately from History. The checker rejects a parent-window screenshot for Item details. The test verifies Save to File, Done, Pinned and Expiry all fit on the display. Across all twelve text, audio and image-proxy popovers, the visible Done button measured 72 × 28 points with 29 points of space to the right and below. The menu and countdown tests check the actual Quick strip options and the selected record’s two-week expiration. The date-range example combines Text, Files and Data. Reset restores the default cleanup selection.
- The eight long Settings panes use 28 measured positions per appearance. The captured scroll rectangle, document height and final offset establish coverage from top to bottom. The View pane has five positions. The activity panes have independent lists that scroll within their window.
- Seven setup pages and six update slides have separately selected examples in the design. Code, JSON, Quick strip and the capture choice follow the corresponding test sequence. All seven setup steps and six update slides measured 984 × 647 points in every appearance. The live design still supports changing these choices.
- Swift uses AppKit windows, fonts, menus, focus behavior and system popovers. The web design uses CSS and sample controls. The app preserves working platform controls where a fixed drawing would change keyboard behavior or system access. A compare slider is useful for alignment, but titlebar heights and line wrapping can differ. The app’s protected export warning is captured separately from the macOS save panel to avoid including file browser contents.
- Release keeps ordinary filter conditions and transform steps. User code editing and testing are Debug-only. The sample filter code editor does not install code into History. The Blocked operation and Loop limit templates are checked as editable drafts on the desktop. Package tests cover their line-specific messages. Their completed error states are shown as design examples because this guest has no signing identity. Debug telemetry remains off by default.

### Measured layout differences

The page displays measured design dimensions in CSS pixels and native dimensions in points. The overlay uses the same scale by default. Some fixtures intentionally resize the production window to put the relevant controls on the test display.

| Window | Design | Native sample | What to compare |
| --- | ---: | ---: | --- |
| Full history | 721 × 560 | 720 × 560 | The web border contributes one pixel. |
| Resized history | 841 × 620 | 840 × 620 | The list and preview resize independently. |
| List only | 521 × 560 | 520 × 670 | The guest allows additional height for rows and the footer. |
| Keyboard peek | 521 × 560 | 520 × 670 | Use Space with the side pane off. The footer stays below the inline view. |
| Status menu | 380 × 562 | 406 × 606 | The native measurement includes the macOS popover frame and its pointer. |
| Image preview | 721 × 560 | 720 × 560 | Both show the photo selected in unfiltered History at the default width. |
| Video | 721 × 560 | 860 × 630 | The guest uses a wider preview fixture with system playback controls. |
| Image proxy details | 334 × 555 | 346 × 349 | The popover uses verified media metadata. File names, available fields and dates can differ. |
| Original in the Bin | 721 × 560 | 860 × 630 | The banner and actions belong to the same file type and availability state. |
| Item expiration | 360 × 195 | 297 × 176 | The native sheet uses its existing date formatter and Apply label. Both forms use the same one-year maximum. |
| One-row Quick strip | 1,010 × 174 | 1,010 × 174 | A four-row limit gives the same height when nine cards fit. |
| Quick strip options | 225 × 229 | 169 × 208 | macOS supplies menu insets. All seven choices are available without opening a submenu. |
| Two-row Quick strip | 1,010 × 320 | 1,010 × 322 | The native height includes a partial next row and an overflow cue. |
| Quick strip with text peek | 1,010 × 432 | 1,010 × 382 | The native peek expands by 208 points. |
| Restore terminal layout | 568 × 639 | 680 × 541 | The native review keeps lines wider and stacks the result below the original. |
| Settings | 908 × 644 | 720 × 508 | The desktop window is more compact. Its sections are shown in sequence. |
| Setup | 894 × 691 | 984 × 647 | The desktop guide is wider and shorter. It keeps its size as the selection changes. |
| About | 380 × 513 | 380 × 507 | The native system controls and title spacing differ slightly. |

These measurements describe the displayed test states. They do not prescribe a single size for a resizable window. The evidence includes `window-sizes.json` for every comparison.

### Appearance measurements

The table uses the median background pixels in two matched regions of Full History. These are rendered colors from the display files. The app’s materials, system window chrome, font antialiasing and recording color profile can change individual pixels.

| Preference | Design list | Swift list | Design preview | Swift preview |
| --- | --- | --- | --- | --- |
| Dark | `#201F27` | `#232227` | `#1C1C25` | `#1B1A1F` |
| System on dark macOS | `#2A2B32` | `#292B31` | `#2D2E35` | `#29282F` |
| Light | `#F5F7FD` | `#F6F8FC` | `#F9FAFE` | `#FCFBFE` |
| System on light macOS | `#F5F7FD` | `#F6F8FC` | `#F9FAFE` | `#FCFBFE` |

Fixed Dark uses the original color choices. System on dark macOS uses the newer Paper Nest palette. The two Light settings share one palette. The same separation of the two dark preferences and agreement of the light backgrounds were checked on the list, keyboard peek and status menu. The full values are in `theme-measurements.json`.

## Review and fixes

Eight scoped writers used isolated Herdr tabs and separate checkouts. Two additional curators covered revocation and output integrity after review. Two more handled the video reader and preview model when the extended capture run revealed a slow decoder. Work stayed within the eight-tab ceiling. The manager owned shared wiring, design assets, integration and the single guest queue. Handoffs used the local Codex API.

Four independent reviewers rechecked their assigned findings. After testing exposed the nested Quick strip menu, three independent reviewers checked the menu correction and the later test and bundle changes. Another three reviewed the movie reader, playback states and privacy. The final source, privacy and UI reviews all accepted their scope. Each of the 22 task tabs was closed after the pane, working directory, final handoff, file receipt and idle state matched. The pre-existing user tabs stayed open.

| Role | Model and effort | Scope |
| --- | --- | --- |
| Eight implementation curators | GPT-6.3 Astra, high | Rows, preview, transforms, search, capture, cleanup, export, setup |
| Two follow-up curators | GPT-6.3 Astra, high | Selection across async actions, stable export and menu authorization |
| Two independent behavior reviewers | GPT-6.3 Astra, high | Application behavior and output safeguards |
| Independent privacy review | GPT-6.3 Astra, extra high | Protection, consent, cleanup, recovery and pending configuration |
| Independent UI review | GPT-6.1 Terra, high | Fixture selection, layout assertions and capture coverage |
| Video reader and playback curators | GPT-6.3 Astra, high | Separate loading deadlines, playable selection, revocation and regression checks |
| Follow-up reviews | GPT-6.3 Astra high for behavior, extra high for privacy and GPT-6.1 Terra high for UI | Compact row menu, desktop test coverage, disabled controls and bundle verification |
| Video follow-up reviews | GPT-6.3 Astra high for behavior, extra high for privacy and GPT-6.1 Terra high for UI | Metadata timeout, frame generation, source lifetime and stale results |

The independent verdicts cover source. The manager checked the final manifest in the guest.

| Reproduced issue | Verified correction |
| --- | --- |
| Resizing the original gallery while Swift review was open raised a WebKit error. | Example sizing now runs on the next animation frame. A narrow-window check, a return-to-home check and both appearance sequences passed. The two comparison badges both show 158 screens. |
| Quick strip’s four row choices were nested inside a second menu. The accessibility frames were empty until that submenu opened. | A single menu now shows every row choice, the two switches and Settings. The test checks the order, reachability and effect of changing rows. |
| A masked preview could start delivery, and changing the selection during a transform or export could revive an old request. | Actions are gated before starting and through the final output decision. A normal dismissal transfers permission once. A changed row, revision or policy cancels it. |
| A source file could change while a destination was being confirmed or copied. | Tests edit an original in place, keeping size and modification time. The prepared identity, held file and staged bytes must still agree. Existing output survives a rejected copy. |
| Cleanup retained old text while review or authentication was open. | Reclassification, deletion, expiration, lock or masking clear the displayed selection. The database rejects stale or partial changes. A nondestructive storage probe permits recovery after space is freed elsewhere. |
| Setup could restore the wrong consent or close before a change was approved. | Existing consent survives Skip and pending setup. Failed changes retain the draft. Binding changes during a confirmed capacity write use the pending library value until the receipt returns. |
| Settings could discard an editor or select a hidden pane. | Open drafts survive library changes. Search opens the correct section. The strip editor returns to the selected view after saving. |
| Tests could measure an empty button frame, miss an asynchronously decoded waveform or crop a floating panel. | The fixture waits for layout and actual audio readiness. Photo checks require the bounded popover with both buttons and reject an image of the surrounding window. |
| The bundle check rejected the same GPL file that it required. | The original condition failed against a correct fixture. The corrected verifier checks the GPL resource against LICENSE, includes both MIT notices and rejects a stale or duplicate app license. |

### Slow movie reproduction

A six-second sample exposed a difference between metadata access and first-frame decoding. On a long-running guest macOS took 30.128 seconds to produce its first frame, even when called directly outside CopyFrost. The original implementation left its 12-second metadata timeout active during that operation. It returned a valid poster with a closed playback reader. The added test failed on the original reader after 30.708 seconds. The desktop case also failed to find the movie controls in time. The metadata-only and PDF controls passed.

The updated reader disarms its metadata deadline when metadata becomes available. Poster generation has its own 60-second limit and can be cancelled separately. The preview publishes metadata and controls while waiting for the frame. Play cancels a pending poster request. Reselection, closure and access loss discard late results and close the old reader. The private 16 MiB limit before playback remains in effect.

| Measured action | Result |
| --- | --- |
| Same direct reader check before and after the patch | The original reader rejected playback at 30.191 seconds. The updated reader accepted it at 30.182 seconds. Both had returned the full 960 × 540 sample poster. |
| Added real-movie test on the slow guest | The same regression passed in 30.260 seconds. It checks a 720 × 405 image, playback eligibility and rejection after closure. |
| Native Swift view in the slow guest | The desktop case opened Item details, checked the media summary and exercised Play and Pause in 22.161 seconds while the separate decoder was still slow. |
| Muted player inspection on the updated build | Metadata was ready at 12 ms with a pending poster. The player reached ready status at 15.165 seconds, advanced 199 ms and paused. Closing the preview revoked its reader. A second check confirmed that a second click paused a pending start. |
| Same guest after a headless restart | macOS decoded a frame in 86 ms. The muted player reached ready status in 277 ms, advanced 170 ms and paused. The executable and source hashes stayed unchanged across the restart. |

These observations apply to the bundled movie and this guest. The cause of the operating system slowdown is unknown. The earlier capture set included missing video thumbnails and was excluded. The comparison uses a fresh capture run on the updated build. Before each batch, the guest decoded the six-second sample independently. A response slower than three seconds paused the capture run for inspection. This check is specific to the gallery. The app’s playback and poster deadlines remain independent. The local `video-readiness.json` contains the separate reproduction and fixed-input identities, timings and test names.

## Language coverage

The owner chose English for the new work and retained the eight-language HTML guide. The native source contains no app-owned translation catalogs. The item-by-item list in [language-coverage.csv](../../reports/2026-12-22-paper-nest/language-coverage.csv) records 1,386 source occurrences including reused labels and peer controls. These are source-review candidates. Some are dynamic fragments or repeated titles. The list identifies the surface, path, source line, label or accessibility role, build condition and disposition for each locale. Candidate counts do not represent unique user-facing controls.

| Scope | Coverage and remaining work |
| --- | --- |
| Native English | The app’s source of truth. 62 compiled display values were checked against independent English expectations under 13 preferences, including unsupported Polish. The two known sample screens are covered in `english-observations.json` and `english-native/`. |
| Native translation gaps | German (de), Japanese (ja), French (fr), Spanish (es), Simplified Chinese (zh-Hans), Korean (ko), Russian (ru), Italian (it), Traditional Chinese (zh-Hant), Portuguese (pt) and Dutch (nl) all remain deferred for the new controls. No stale app-owned translated catalog was found. Other system or dependency resources are outside that count. |
| English fallback | The standard macOS bundle lookup was checked with an explicit English default for 1,010 distinct source candidates in the app, Core resources, helper and test host. This exercises the missing-resource behavior. It does not show that every control or every format variation was rendered. Portuguese used pt-PT for a fallback check only. No Portuguese translation variant was chosen. |
| HTML setup guide | 609 source entries retained their seven existing translations in German, Japanese, French, Spanish, Simplified Chinese, Korean and Russian. The other four targets are absent from this prototype. The [wizard inventory](../../reports/2026-12-22-paper-nest/wizard-language-coverage.csv) records each source entry and target status. |
| Language review | No translations were added. Native localized interactions, font fit in translated app views, placeholders in all dynamic combinations, region-specific wording, VoiceOver and human linguistic review remain open. The language files above are local evidence and are excluded from Git. |

The native spot checks used English, the eleven deferred languages and unsupported Polish with process-only overrides. The native harness reported the requested language in all 13 launches of the label check. In each language, separate Light screenshots showed the same English controls in View settings (720 × 508 points) and the first setup step (984 × 649 points). Recognized text included “Row buttons”, “Move to Secrets”, “Go to Folder”, “Paste on click”, “Set Up CopyFrost”, “What do you use CopyFrost for?”, “Skip setup” and “Continue”. These are the observed on-screen examples. Other rows in the source inventory remain unverified individually on screen.

WebKit ran all seven steps of the prototype in each of its eight languages. A regression check of its message resolver initially failed on ten cases with invalid or unavailable translations, unsupported locales or malformed placeholder lists. The corrected resolver falls back to one complete English message and preserves the translated neighbor. All 15 resolver assertions passed, including German positive controls and a Traditional Chinese request that must not borrow Simplified Chinese. No glossary entries changed.

## Local evidence and reruns

The local evidence directory is `reports/2026-12-22-paper-nest/`. It contains `verification.json`, `inputs.sha256`, `package.json`, per-suite test names, the checked window PNGs, `windows.sha256`, `popover-buttons.json`, `media-regions.json`, `controls-reading.json`, `decoder-checks.json`, `screen-ledger.csv`, `design-only.csv` and the WebKit results. `files.csv` lists the 206 implementation, test and tooling changes relative to the pre-existing working tree. `reviews.json` records the 22 completed assignments, including 10 independent source reviews, with model and effort. The language inventory separates display candidates from excluded syntax and sample records. The local files are ignored by Git.

For a new run follow [the guest runbook](copyfrost-tart.md) with the staged lockfile and isolated dependencies. In the verified guest work directory, run the following with the job root in `G` and the CopyFrost guest opt-in set. Use one job at a time.

```sh
python3 -I -B scripts/verify-guest.py "$G" --full
./scripts/test-native-ui.sh "$G" --extended
./scripts/test-native-ui.sh "$G" --paper
```

For named synthetic attachments, enable `TEST_RUNNER_COPYFROST_NATIVE_REVIEW=1` for the desktop test command. Set `TEST_RUNNER_COPYFROST_UI_SYSTEM=1` to leave the app preference on System while the host selects the effective light or dark appearance. These flags only affect the test target. The optional gallery verification reads local evidence without starting CopyFrost.

```sh
python3 -I -B docs/ui/verify-comparison.py \
  --evidence reports/2026-12-20-controls \
  --native-evidence reports/2026-12-22-paper-nest
```

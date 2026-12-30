# CopyFrost localization checklist

Use with [the owner question and review forms](../prompts/localization.md), [language guide](language-guide.md), [English audit](english-copy-audit.md) and [Swift delivery process](copyfrost-delivery.md). The checklist applies to the app, native fixtures and any separately assigned design translations. It defines acceptance criteria for future changes. See the audit for what currently exists.

## Before editing

- [ ] Start with English (`en`). Use the [project languages](language-guide.md#project-languages) to distinguish the launch plan from the full set. Record the exact language, script and any requested region from the approved release manifest or direct request. Distinguish languages planned, available in the prototype, bundled and verified.
- [ ] Inventory additions, renames, moved labels with a new meaning, icon-only actions, shortcuts, dynamic states, help, announcements and spoken labels. Include new occurrences of existing labels. Trace each to its screen, stable ID or source location, action, result and peer family. Record old → proposed English and where it appears. Keep data and product examples synthetic.
- [ ] The lead asks once through the [interactive question](../prompts/localization.md) **before changing any affected tests, mockups, sources or catalogs**. Honor a decision already made for those exact elements and languages. If a new element emerges later, ask about the delta before implementing it. A reviewer can report a suggested edit without launching a translation task.
- [ ] Translation starts only for an assigned product release with its scope or a direct request, including an affirmative UI answer. A build configuration, test run, tag inspection, release discussion or skill invocation alone grants no translation scope. A direct request for French Settings covers only that scope. Routine English work may proceed once the owner chooses deferral. If interaction is unavailable or a decision is pending, continue independent work and hold affected edits. Silence is never permission.
- [ ] For an authorized release, start from the last approved release tag and cover the whole requested product, including old omissions. For a feature, compare against the task's base and initial working tree. Inspect staged, unstaged and untracked files, preserving unrelated work. Use the actual diff at close to catch missed strings and deleted keys.

From the repository root, use these read-only inventory aids with the actual base in `base`. Review dynamic builders and indirect callers by hand. A string search alone misses state changes.

```sh
git diff --name-status "$base" -- Sources Tests UITests UITestHost Package.swift project.yml
git ls-files --others --exclude-standard -- Sources Tests UITests UITestHost
rg --files Sources | rg 'xcstrings$|strings(dict)?$|\.lproj/|Info.plist|release-notes.json'
rg -n 'Text\(|Button\(|Label\(|Toggle\(|Picker\(|Menu\(|\.help\(|accessibility(Label|Hint|Value)|String\(localized:|NSAlert|NSMenuItem|authenticate\(reason:|errorDescription|messageText|informativeText' Sources
```

## English and meaning

- [ ] Check the actual Swift call site, role, keyboard equivalent, success, refusal, cancellation and pending states. State what changes, what survives, whether another step is required and whether the action is reversible. Resolve ambiguous English before translating it. When scope is limited, report the ambiguity and hold only that wording.
- [ ] Apply the [language guide](language-guide.md). Review whole messages and their surrounding labels at actual size. Verify permission names on the target macOS and compare equivalent native controls. Include an accessible label and hint when meaning depends on an icon or a shortened label. Record source, version and reason for product-specific exceptions.
- [ ] For every affected language, read the finished screen without English and predict what the action will do. Then compare with the handler, English and tests. Require human language review for claims of native-speaker approval. Flag unreviewed wording, literal phrasing and unsupported claims.

## Implementation and fallback contract

- [ ] Use stable semantic keys and translator comments with the surface, role, effect, placeholder types and layout constraints. Distinguish identical English words with different meanings, such as capture Pause and media Pause. Keep key identity independent of displayed text. Treat a renamed or repurposed source as requiring review in every dependent language. Suppress stale values until reviewed. Preserve deliberate deferrals in the handoff.
- [ ] Keep a complete English entry or explicit English default for each element. For an unsupported language, resolve to English. For a missing, blank, stale or invalid localized message or variant, render that element's complete English message. Keep valid neighboring translations. Do not mix languages within a sentence, display a raw key, borrow an unrelated locale, or substitute an empty control. Fail the release check if English itself is missing. Verify the real resolver in each target and bundle. Development region alone does not establish per-key fallback.
- [ ] Prefer String Catalogs for native resources. Verify the resource belongs to the calling bundle. SwiftPM targets need their own declared resources for `Bundle.module`. Verify the app target in XcodeGen, app-owned `InfoPlist` purpose strings, AppKit menus and alerts, SwiftUI strings, Core display values and signed helper errors. Keep Core free of UI dependencies. Use localizable message templates for runtime strings passed to custom controls. Resolve the localized display only at the presentation boundary where possible.
- [ ] Use whole messages for plurals, optional source names, countdowns and destructive confirmations. Compare argument count, semantic position, type, repeated arguments, format specifiers, escaped percent signs and plural selectors. Allow correct reordering. Validate every required variation and substitution. Format values for the active region. Never localize parsing, wire formats, ISO or code syntax, keys, raw enum values, shortcuts, bundle IDs, log tokens, storage fields or recipe instructions.
- [ ] Preserve product names, file names, user-created labels and payloads verbatim. Keep content out of localization keys, prompts, screenshots, logs and fixtures. Use synthetic stand-ins for dynamic arguments. Never send actual clipboard data to translation services. No safety claims beyond the tested behavior. Keep the three community exclusion markers, protected write metadata, masking and redaction rules for all renderers including VoiceOver.
- [ ] Check navigation and Settings search by stable destination IDs. Include localized search terms and synonyms. Check previously stored logs and settings after changing language. Review user-facing defaults, help, expiry, date and file-size formatting, menu and keyboard shortcut names, accessibility values, permission strings, status notices, signed-service failures, About and release notes. Keep authoritative third-party licenses intact.

## Texts in the Swift code
All translations are in one String Catalog, `Sources/CopyFrostApp/Resources/Localizable.xcstrings`. It belongs to the app bundle, where SwiftUI and `String(localized:)` look by default, so every module can use it without naming a bundle. The English text stands in the code and is the key. A text without a translation shows its English, and a changed English text loses its old translations by itself. People choose the language in Settings, and [the settings page](../components/ui-settings-arch.md) says how that works.

| Case | Write |
|---|---|
| A literal in `Text`, `Button`, `Toggle`, `.help` or `.accessibilityLabel` | `Text("Open history")`. SwiftUI looks it up. |
| Text that is passed on as a `String`: a parameter of our own view, a model, a menu item, an alert, an error | `String(localized: "Open history")` |
| One English word with two meanings, such as Pause for saving and Pause for a video | A key with a dot for each meaning: `String(localized: "media.pause", defaultValue: "Pause", comment: "Button that pauses a video")` |
| A number and a noun | Keep the English choice and pass the number as an `Int`: `count == 1 ? String(localized: "1 item") : String(localized: "\(count) items")`. The catalog has the plural forms of each language. Only one number in a text can have plural forms, so pass a second one as `total.formatted()`. |
| A sentence with a value | One whole message: `String(localized: "Removed from \(app)")`. Never join parts of a sentence with `+`. |
| Two complete sentences in a row | `[first, second].asSentences`, because Japanese and Chinese have no space there. `asSpokenParts` does the same for parts of a VoiceOver label. |
| Separate facts in a row, such as `Safari · 2 min ago` | Translate each fact and join them with the separator |
| A short or unclear label | Add `comment:` with the place and what it does |
| What a person copied, named or chose, file names, app names | `Text(verbatim:)` or the plain value |
| Saved values, raw values of an enum, identifiers, SQL, log lines, keys, code, units in a format | Stay as they are. Give an enum a property for its shown name and never show or compare the shown name as data. |

macOS shows a blank, unreviewed or outdated entry of the catalog as it is, so none may be in there.

The widths in the design were measured with English labels. Never give a control with text a plain `.frame(width:)`:

| Control | Write | What a longer label does |
|---|---|---|
| A button | `ReviewButtonStyle(width: 104)` | The button keeps its width while the label leaves 8 points on each side, 5 in a compact one. Then it grows and gets the usual padding |
| A popup | `.popupWidth(150)` | It grows to its longest choice |
| Another control with one label | `DesignWidth(120) { … }` | The same as a button |
| A segmented control | `.frame(minWidth: 181).fixedSize(horizontal: true, vertical: false)` | It grows with its words |
| Two groups of controls in one row | `SplitRow { … }` | The second group goes under the first |
| Another row that can't grow any more | `ViewThatFits` with a second arrangement | The row wraps, and no label is cut |

The root view of a popover needs `.fixedSize(horizontal: false, vertical: true)`. Without it the popover keeps its height when a text starts to wrap, and the last rows are cut.

An `HStack` that gets exactly its ideal width still offers each part an equal share, so a text beside a wide part can be cut. Give the text that must stay whole, such as a remaining time, `.layoutPriority(1)`. Buttons that grow in one row need `.fixedSize()` on the row, and a test that the longest translation still fits, as in `testAboutRowsGiveEveryTranslatedButtonItsRoom`.

The left column of the setup window scrolls, so a text that no longer fits is below the edge and nothing looks cut. In pictures of steps 4 and 5, check that the last line is there: the hint under Appearance and the one about large files.

`ViewThatFits` makes a copy of its content for each arrangement. Keep a control with keyboard focus out of it, and a text that changes by itself, such as a countdown: the row would keep the size of the old text.

## Update the translations
Xcode doesn't collect the texts of the package's own modules for the app's catalog, so two scripts do it. Only `guest_check.py` builds the app, in the guest. The full check compares the texts of the app with the catalog too.

| Step | Command |
|---|---|
| Find texts that no translation can reach | `python3 -B scripts/check_translations.py code PATH` |
| List every text of the app | `python3 -B scripts/guest_check.py texts --tree DIR` |
| Add the new texts to the catalog and take out the old ones | `python3 -B scripts/check_translations.py sync texts.json` |
| See the difference without a change | `python3 -B scripts/check_translations.py sync --check texts.json` |
| Check the work of a translator | `python3 -B scripts/check_translations.py try de FILE` |
| Put reviewed translations in | `python3 -B scripts/check_translations.py add de FILE` |
| Check the whole catalog and see what is missing | `python3 -B scripts/check_translations.py catalog` |
| Take screenshots in a language | `python3 -B scripts/guest_check.py shots --tree DIR --language de light:history:before:n` |
| Find English and cut-off texts in them | `python3 -B scripts/check_translations.py screens de FOLDER` |

`FILE` is JSON with the English key and the translation. A text with a number has its plural forms instead: `{"%lld items": {"one": "…", "other": "…"}}`. The clipboard permission text of macOS is in `InfoPlist.xcstrings`. The texts of What's New come from `release-notes.json`, where they stay in English.

A translator and a reviewer are never the same person or agent. The person who puts the texts into the catalog is the only one who edits it.

When they disagree about a word that macOS uses too, such as the name of a key, count it in the texts of macOS. They are in the `.loctable` files below `/System/Library` and `/System/Applications`, property lists with one part per language (`zh_TW`, `pt_BR`). In Taiwan, for example, macOS writes 空白鍵 for the Space key and never 空格鍵.

## Native layout and correction loop

Use the [guest runbook](copyfrost-tart.md) with the manager's single queue and the [native fixture guide](copyfrost-tests.md). Compare English, each requested locale and the widest state in every affected control family. A prototype or a passing view-model assertion supplies no native fit verdict.

- [ ] Record design anchor, screen, appearance, window dimensions in points, scale, text setting, language, region, control role, state and shared style. Capture the approved English baseline and same-scene localized evidence with reviewed synthetic data. Exercise light and dark, minimum and normal width, divider extremes, compact and expanded layouts and large supported text. Include the 680 × 460 Settings fixture where relevant. Check focus, hover, pressed and disabled states. Test actual keyboard and pointer actions.
- [ ] Inspect glyphs and focus rings at display scale. Measure the rendered text, reserved icon, shortcut and indicator space, and the remaining content rectangle. Compare left/right and top/bottom insets with the approved style or equivalent English peer. On custom fixed-width controls reserve the same interior breathing room as flexible peers. Record the tightest inset, expected peer inset and screenshot. A text frame fitting inside its parent is insufficient if glyphs touch a border. Reject clipped accents, missing glyphs, overlaps, hidden verbs, unwanted ellipses, squeezed baselines, orphan punctuation and inaccessible actions. Preserve intentional shortening of user content only where the design allows it.
- [ ] Fix the cause. First try shorter idiomatic wording that preserves the action and warnings. Then adjust the shared group's intrinsic width, spacing budget or flexible layout. Allow descriptions to wrap with enough height, and reflow a whole action row if necessary. Preserve the approved hierarchy, order, minimum hit areas, keyboard focus and neighboring controls. Reconcile equal-width groups across their states and all languages. Avoid locale-specific offsets.
- [ ] Use one typography definition per semantic role and size class. Inspect every consumer before a style change. Keep the same point size, weight, baseline treatment and padding rules for peers. If a 14 pt row has one long label, keep 14 pt and enlarge or reflow the group. Reject a lone 12 pt exception, per-label scaling, compressed tracking and font substitutions used to force a fit. If a size change is essential, evaluate readability, update the shared style and all equivalent peers together, and verify across languages. Preserve intentional differences between captions, standard and compact components. Escalate a required redesign through the interactive UI.
- [ ] Retest every affected peer, including screens sharing the changed style and the English baseline. Include a layout regression test for the original failure. Record before/after evidence and the smallest width that works. A screenshot cannot prove an operation, spoken result or safety property.

## Required tests for a translation change

Write or update tests in the same assignment. First reproduce the gap with a failing behavior or resource assertion and a known-good control. Verify the expected failure, then run the same selection on the corrected candidate.

| Case | Required assertions |
|---|---|
| Resources and language selection | Enumerate requested keys × locales × variants from the built resources. Test one translated key, adjacent missing/empty/invalid/stale keys, unsupported locale, English and relaunch. Check explicit English fallbacks and missing coverage separately. Verify a known localized sentinel on screen so a launch that silently stayed English cannot pass. |
| Script and region | For Chinese, use distinct expected terms in each assigned script. Omit a key in one script and verify English fallback even when the other script has the key. For Portuguese, test the assigned wording and regional formatting separately. If both variants are assigned, verify each against its own approved examples. |
| Formatting | Exercise 0, 1, 2, 5, 11, 21, 22, 25, 101 and a large count where valid. Add fractions for supported units. Test a missing optional source, reordered arguments, long names, non-Latin text, emoji, percent signs and accented characters. Keep English time-boundary and safety assertions. |
| Interaction | Use stable nonlocalized accessibility identifiers to locate controls, then assert independently approved text and the actual result. Test cancel and failure. For example, Copy produces only a clipboard write, Paste may also deliver, and clearing unpinned history preserves pins. Verify current state, focus, shortcuts, denial and recovery in each locale. |
| Search and privacy | Verify native queries reach the intended group and label, and translation does not change action IDs or log replay. Assert synthetic protected values remain absent from previews, spoken text, logs and search until deliberately permitted. Test a protected write's metadata and excluded item handling where affected. |
| Geometry and legibility | Measure text and available content with actual font metrics. Assert shared styles and visible, hittable controls at narrow widths. Use a long pseudo-language and doubled labels for early stress tests. Check actual languages, input methods, wrapping and VoiceOver separately. |
| Regression | Keep test discovery and expected names/counts synchronized with the guest runner. Run relevant Core/UI families, integrated Debug and Release suites, then matched native checks. Recheck compiled app resources separately from the fixture. Document signed, hardware or platform holds. |

Reject tests that compare the app to its own lookup output, accept English for every locale, silently skip missing keys, or prove only that text is nonempty. Use reviewed expectations independent of the resolver. Retain the old behavior assertions when updating strings. Verify that a wrong label, wrong action or missing resource fails its own check.

### Worked regression case for the first native assignment

Use the existing Settings → View → Row buttons grid. Run the same case in English, each authorized locale and one unsupported language. In a separate synthetic test fixture omit just the heading for one supported locale. Keep a second approved translation present as a positive control.

1. Launch the fixture under the selected language and region. Verify the effective UI language with the positive control. Exercise a nonmatching region once to catch locale-dependent selection. Never change host preferences.
2. Locate the Restore action by `view.row-buttons.restore`. Check the rendered label and its longer accessibility label independently. Exercise an individual checkbox in each column. Confirm the named list changes and the other list keeps its previous selection.
3. Use Restore and verify that both lists return to their expected defaults. Verify the missing heading renders “Row buttons” in the mixed fixture and the other translated control stays localized. Confirm the unsupported-language launch uses English throughout the app-owned grid.
4. Compare both header frames with their corresponding checkbox centers. Measure the longest row label with its actual font. Inspect narrow and normal windows, both appearances and the insets around Restore. Report the exact scene, bounds and before/after screenshots.

Use [the Swift grid](../../Sources/CopyFrostUI/Settings/ViewRowButtonControls.swift) and [fixture launch path](../../UITests/HistoryPanelSmokeTests.swift) to identify current IDs. The mixed fixture and language matrix are test requirements to add during localization.

## Close every assignment

- [ ] Reconcile the original list with all final changes. For each element report locale status and evidence using the [handoff form](../prompts/localization.md). Include untranslated items even if intentionally deferred to release, approved exceptions, stale entries and missing native evidence. If nothing is missing, state the scope actually checked.
- [ ] For a release, surface unresolved gaps before recommending readiness. An English fallback keeps a control usable. It still counts as a missing translation. Claims of complete coverage require the matching linguistic, functional and desktop checks.

Reference material includes [Apple String Catalogs](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog), [Xcode localization testing](https://developer.apple.com/documentation/xcode/testing-localizations-when-running-your-app) and [Unicode plural rules](https://www.unicode.org/cldr/charts/latest/supplemental/language_plural_rules.html).

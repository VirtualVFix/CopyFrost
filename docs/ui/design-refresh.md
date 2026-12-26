# CopyFrost design update

[CopyFrost changes](copyfrost-notes.md) · [Verified build](../engineering/copyfrost-verification.md) · [Interactive design](activities.html) · [Design changes](design-compare.html)

## Previous CopyFrost design update

22 December 2026 · English changes · [Compare the design with Swift](compare.html)

[Open the gallery](gallery.html#home) · [Compare the designs](design-compare.html#diff/dark/swift/history) · [Try cleanup](activities.html?appearance=dark&app=dark#history-full) · [Search History](activities.html?appearance=dark&app=dark#filter-wildcards)

The Swift design is the baseline for existing tasks. Paper Nest adds setup, activity sets, new file actions and the changes below. The interactive page uses sample records in memory. Reloading it restores the examples. This review changes no Swift behavior, macOS setting, clipboard, file or database.

## Corrections approved for Swift

The delivery plan in `docs/engineering/paper-nest-plan.md` names the native checks. The design comparison opens in the original Dark palette. Select System to follow macOS. The earlier mismatch came from the desktop showing through the translucent History, menu and strip. Manual Dark now uses the original background behind the panel and the same blur. The thumbnail gallery also follows the app setting.

| Change | Behavior to check |
| --- | --- |
| [List only](activities.html#match-list) and [keyboard Peek](activities.html#match-peek) | Pin stays in the last action cluster. A filled amber pin is clickable and titled Unpin. The first nine clipboard shortcuts keep their assigned digits on pin and unpin. |
| [Layout](activities.html#record-options) | The four layout choices are 68 points high. More when masked starts off for History only. The status menu and previously selected choices stay independent. |
| [Wrapped filters](activities.html#list-wrap) | One horizontal line is the default. Choose Wrap filters in View options or View settings to fit the filters on several lines. |
| [Status menu](activities.html#match-menu) and [pinned first](activities.html#match-menu-pinned) | The button has its own Pin or Unpin label and remains enabled. It no longer takes the clip ID as its tooltip. |
| [Quick strip with two rows](activities.html#match-strip-multi) | Keep both full rows and show the top of the next row under a shadow. Remove the cue when all items fit. |
| [Link](activities.html#match-link) | The visible URL is the action. Remove the duplicate action in the preview. The review stays local. |
| [Markdown](activities.html#match-markdown) | Copied Markdown and Markdown files use the same heading, emphasis, quotation, list and code rendering. Raw preserves the source. |
| [Proxy policy](activities.html#preferences-capture-proxies) | Default to references for all supported media with reliable original files. Keep clipboard-only media usable. Preserve saved opt-outs. |
| [Text file](activities.html#match-document) and [revealed secret](activities.html#match-secret-visible) | Transform uses the verified text of an editable file and cannot replace the original. A revealed secret can be moved out of Secrets with confirmation. |
| [Terminal](activities.html#match-terminal), [JSON](activities.html#match-pretty), [text cleanup](activities.html#match-quotes) and [color format](activities.html#match-color-format) | Stack Input and Result vertically. Keep the new replacement confirmation and the relevant format controls. |
| [Transform steps](activities.html#transform-builder) and [Code](activities.html#transform-code) | Restore the editor header, name, template, working area and sample/result pair. Blocked requests and the loop limit keep an inline error. |
| [Filter rules](activities.html#filter-builder) and [Code](activities.html#filter-code) | Keep the ordinary editor in Release. Code editing and code tests have a Debug badge and require Debug preview. The preview uses sample values only. |

## What to inspect

| View | Decision and reason | Try it |
| --- | --- | --- |
| Row menu | Keep the grouped menu. Make links blue and underlined in the text preview so they remain recognizable with the menu open. Dismiss the menu and choose the URL to review the address locally. | [Row menu](activities.html?appearance=dark&app=dark#match-actions) |
| Item details | Restore the compact icon, title and two-column list. Keep the captured date, source, type, formats, size, pin, expiration and relevant file or media fields. Add **Save to File…** beside Done for eligible items. A protected item cannot be exported through a shortcut around the reveal checks. | [Text](activities.html#match-details) · [Image](activities.html#match-image-detail) · [Proxy](activities.html#match-proxy-details) |
| Status menu | Restore the compact recent rows, boxed actions, Pause, Lock and Settings tiles, status line and grouped commands. Keep setup and What’s New. No Logs command. One **Capture media** switch controls the sources selected in Settings. | [Menu](activities.html#match-menu) · [Media settings](activities.html#preferences-capture-media) |
| Media sources | Images and video share a clipboard choice and watched folders. Audio has its own setting. Turning the master off preserves each choice. The summary opens Capture → Media. With no source selected, the switch leads to those choices. Saving new copies, lock and pause still govern capture. | [Menu with a chosen set](activities.html#record-menu) |
| Row buttons and masking | Restore the original button positions, icon-only Reveal and redaction. History and menu retain independent choices. The masked example shows Reveal, Paste and More. Paste is disabled while masked. Revealing one record keeps its neighbors covered. | [History](activities.html#match-history-buttons) · [Menu](activities.html#match-menu-buttons) · [Masked](activities.html#match-mask-buttons) |
| Quick strip | Restore compact cards and the edge fade. Every card is 100 × 114 points at design scale. Only the left and right edges resize. Width determines how many columns fit. **One row** scrolls horizontally. **Up to 2, 3 or 4 rows** wraps and scrolls inside the limit. Sparse lists use only occupied rows. Resizing keeps the chosen limit and card dimensions. Keep Space peek and icon visibility choices. | [One row](activities.html#match-strip) · [Four rows](activities.html#match-strip-four) · [Sparse](activities.html#match-strip-sparse) · [Peek](activities.html#strip-peek) |
| File proxies | Use the original strip treatment for a ZIP archive, image, movie and audio file. Preserve previews, location actions, type and status. Missing originals remain in History. Show In the Bin, deleted and unavailable states separately. Never deliver a missing file as though it were available. | [Available](activities.html#match-proxy-strip) · [Changed originals](activities.html#match-proxy-state-strip) · [Menu](activities.html#match-proxy-state-menu) |
| Color | Return to a large swatch with five value rows. HEX, RGB, HSL, HSV and CMYK each open conversion review. Keep the separate decision to replace an editable stored item. | [Color](activities.html#match-color) · [Review](activities.html#match-color-format) |
| Other previews | Restore the sample selection and media controls for mixed text and image, image, PDF, video and audio. Keep syntax highlighting, Markdown source and rendered states, editor formatting and Undo. Keep the newer **Replace stored item** confirmation. | [Mixed](activities.html#match-mixed) · [PDF](activities.html#match-pdf) · [Markdown](activities.html#match-markdown-source) · [Replace](activities.html#match-replace-item) |
| View options and Settings | Keep the newer History layout popover, Settings tabs, source configuration, activity lists, custom editors, setup, What’s New and Save to File. Settings comparisons select the corresponding section on both sides. | [History layout](activities.html#record-options) · [Settings](activities.html#view-layout) |
| Keyboard and retention | Keep the previous fixes for no matches and empty History, the lower-right ⌘. shortcut, Peek hint, group order, expiration presets and separate Custom form. Match the app’s one-year maximum for individual records and new-item defaults. The separate 5–5,000 range is for History size. Pinning keeps stable shortcut digits. | [No matches](activities.html#match-no-match) · [Expiration](activities.html#match-ttl) · [Custom](activities.html#sample-custom-expiration) |

## Full storage and cleanup

**History is full** means the store cannot accept a new copy. Keep saved items readable. Pause new saves, preserve the current capture settings and offer **Clean Up History…**. The design includes the warning in [History](activities.html#history-full), the [status menu](activities.html#menu-full) and Quick strip. Users can also start cleanup from File or [Capture → History & limits](activities.html#preferences-capture-limits). The normal item-count policy and file-size thresholds remain separate.

### Try a safe cleanup

1. Open [the warning](activities.html#history-full) and choose **Clean Up History…**. The full-store example contains 25 invented entries. The initial result excludes two pinned and two protected entries. Opening cleanup from the regular app uses the current sample list.
2. Keep **All time**, choose **Older than** or **Within the last**, or enter a [date range](activities.html#cleanup-range). Day, week, month and custom periods are available. Custom accepts 1–5,000 whole days, weeks or months. A range includes both dates. Relative dates use the local calendar and a fixed reference time during review.
3. Choose one or several record types, including Proxies. A selected type can match any of those choices. Each additional search field must match. A record counts only once even if it matches several choices.
4. Try [App name `Note*` and Text `*review*`](activities.html#cleanup-wildcards) directly in the search fields. Three notes match. Uncheck one and choose **Review selection…**. Selecting all matching rows and **Select all records…** are different actions. The latter clears the restrictions and includes pinned and protected entries.
5. The [confirmation](activities.html#cleanup-confirm) shows the selected and total counts, time rule, actual capture dates, record types, query fields, match mode and numbers of pins, protected records and proxies. Expand the list to check each chosen record. Short lists start expanded. Cancel has initial focus. Return alone cannot confirm deletion. Cancel keeps the selection.
6. Only the red count-labeled **Delete** button removes rows. [Delete everything](activities.html#cleanup-all) still requires confirmation. Empty selections, [no matches](activities.html#cleanup-empty) and invalid dates cannot advance. A changed selection requires another review. The [finished example](activities.html#cleanup-done) illustrates the receipt. Opening that example directly performs no deletion.

**Protection.** Pinned and protected records start excluded. Separate switches can include them. Secrets and personal items retain generic labels. The app, file name and copied text of those records cannot be queried in cleanup. A locked or masked History cannot be reviewed or cleared through this flow. Removal affects selected saved records only. Leave the current clipboard, original files, referenced files, watched folders, settings and other records unchanged.

**Native cleanup safeguards.** The app checks History membership, item revisions, pin and protection status, and access again before committing the exact selection. A change during review clears stale excerpts and requires a fresh selection. A failed operation leaves the storage warning active. A database write probe checks recovery while respecting deliberate pause, capture consent and lock. The interactive design simulates recovery without measuring disk space.

## Wildcard behavior

| Surface | How to use it |
| --- | --- |
| [Cleanup](activities.html#cleanup-wildcards) | Use **App name**, **Text** and **File name**. Plain terms match a substring. A star or question mark starts a whole-field pattern. |
| [Filters](activities.html#filter-builder) | Type directly in an ordinary condition for text, app, file name or extension. Test matching and nonmatching samples before saving. |
| [Settings](activities.html#settings-wildcards) | Search by title, section or alias. Try a prefix such as `text*`. A pattern must match one complete field. |
| [History](activities.html#filter-wildcards) | `text*` finds `text1` and `text2`. Removing the star also finds `2text` and `2 text`. |

Match case-insensitively. A wildcard pattern covers the whole field. A star matches zero or more characters, a question mark matches one, and `\*` or `\?` represents the literal sign. Use `*draft*` for a word inside a longer value, `Note*` for an app prefix or `*.pdf` for a file suffix. Other punctuation is literal. These rules do not execute code. A pattern is applied only to the fields the user is allowed to see.

## Comparison and language scope

[Compare the designs](design-compare.html) starts in the app’s original **Dark** palette. **System** follows the desktop and uses the newer dark palette when the desktop is dark. **Light** shares Paper Nest’s light colors with a light desktop in System mode. The comparison preserves the same record, proxy status, action or section wherever a counterpart exists. New and removed screens have a single pane. [Coverage notes](design-comparison.md) explain the sets. [Earlier decisions](design-changes.html) preserve the historical screenshots.

The existing setup wizard retains English, German, Japanese, French, Spanish, Simplified Chinese, Korean and Russian. As requested, new controls and their accessibility labels are English only. Translation is deferred in all seven other languages for the highlighted link and review, details export, Capture media and source summary, full-store warning, cleanup form, status and confirmation, wildcard help and test conditions, and new gallery navigation. The review does not certify translations, VoiceOver or the native macOS app.

A missing or blank wizard translation, an unsupported language or a malformed placeholder list uses the complete English message. Valid neighboring controls stay in the selected language. [Language coverage](../engineering/paper-nest-verification.md#language-coverage) distinguishes these prototype checks from the English-only native build.

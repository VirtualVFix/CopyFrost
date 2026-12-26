# CopyFrost setup and activity sets

[Current design and behavior](copyfrost-notes.md) · [Interactive design](activities.html) · [Native verification](../engineering/copyfrost-verification.md)

## Earlier Paper Nest notes · December 22

22 December 2026 · [Swift changes](../engineering/paper-nest-results.md) · [Verification report](../engineering/paper-nest-verification.md) · [Design vs. native app](compare.html)

[Latest corrections](design-refresh.md) · [Earlier review](design-changes.html) · [Open the interactive proposal](activities.html) · [Current design vs. updated design](design-compare.html) · [Feature map](design-compare.html#diff/dark/swift/history/1/1/audit) · [Approved Swift review](initial-design.html#swift-review/latest) · [Current native comparison](compare.html) · [Icon masters](paper-nest/prompts.md)

The owner selected **Paper Nest**. These notes describe the interactive design. See [the implementation report](../engineering/paper-nest-results.md) for what the Swift candidate supports and the [earlier Swift acceptance notes](swift-review-notes.md) for its baseline. The review runs locally, uses invented records and forgets changes when reloaded. Screens marked as native references are earlier, sanitized desktop captures. The gallery includes 138 proposed screens in each appearance. There are also 14 labeled native references per appearance. Select a thumbnail to enlarge it, or use its arrow to try the interaction.

## Compare the designs

The [design comparison](design-compare.html) pairs the Swift design with Paper Nest. Choose **Earlier Paper Nest** to inspect the previous proposal or [jump to the wizard changes](design-compare.html#diff/dark/paper/setup-4). Use the [coverage notes](design-comparison.md) to distinguish updated layouts from retained examples. The [native comparison](compare.html) remains a separate record of the tested app.

## Changes to try first

- Start from the [full History alert](activities.html?appearance=dark&app=dark#history-full) or [the status menu](activities.html?appearance=dark&app=dark#menu-full). Try [three matching notes](activities.html#cleanup-wildcards), [review the selection](activities.html#cleanup-confirm) and [search History with a wildcard](activities.html#filter-wildcards).
- Use the [seven-step guide](activities.html#setup) and open **How it works** on any step. See [a matching copy](activities.html#guide-1) or [a transform before and after](activities.html#guide-2) without changing your pins.
- Visit [Capture and delivery](activities.html#setup-4). **Save new copies to History** starts off. Normal copy and paste still work. Compare [saving on with manual ⌘V](activities.html#setup-delivery) and [a separate lock when macOS locks](activities.html#setup-locked).
- Compare [multiple matches](activities.html#multi-match) with [one best match](activities.html#only-best) using the same sample video. You can also switch modes in [Filters](activities.html#filters).
- Change pins or their order in [Filters](activities.html#filters) or [Transforms](activities.html#transforms). Each section has one independent Custom list. Combine Code and AI without naming another activity.
- Try the [updated History controls](#history-quick-strip-and-the-keyboard). Drag an outside edge, use ↑ ↓ and Return, toggle a preview with Space and check that editing returns to your layout. Open [compact Quick strip options](activities.html#strip-options) from the row button.
- Choose a [default folder](activities.html#folder-default) for Save to File in [General](activities.html#settings). Try a [destination with no access](activities.html#folder-unavailable) and choose a different folder for just one copy.
- Check the [Settings comparison audit](#settings-comparison-audit) for the controls retained from the desktop build and the conditional actions restored in this revision.

## Review of the earlier design

The revised [proposal](activities.html) keeps the [approved gallery](initial-design.html#swift-review/all) intact and incorporates its 178 interactive scenarios in [All features](activities.html#features). Search by title, action, format or screen. Each of these scenarios starts independently of the current wizard draft.

| Area | Restored or changed | Where to try it |
| --- | --- | --- |
| About | Paper Nest, version, privacy copy, the CopyFrost promise, Website, Source, License, What’s New and Acknowledgements. Setup and Settings remain available. | [About](activities.html#about) · [Local license reader](activities.html#acknowledgements) |
| App menus | CopyFrost, File, Edit, View, Window and Help. Save to File is distinct from Save Changes. | [History](activities.html#history) · [Edit](activities.html#feature-mac-edit) · [Window](activities.html#feature-mac-window) |
| History | Reordering, item lifetime, details, inline editing, moving a record into or out of Secrets, independent row actions, stable shortcut numbers and the adjustable split. | [Item menu](activities.html#record-more) · [Expiration](activities.html#record-ttl) · [Restore a protected record](activities.html#feature-move-secret) |
| Preview | PDF pagination, zoom and fit, image details, movie and audio controls, Markdown formatting, undo, redo and replace review. | [PDF](activities.html#record-pdf) · [Image](activities.html#record-detail) · [Video](activities.html#record-movie) · [Audio](activities.html#record-sound) · [Editor](activities.html#record-editor) · [File editing](activities.html#feature-edit-file) |
| Menu and protection | Recent list, proxy location, one Capture media switch, masking, lock, Settings, setup, What’s New, About and Quit. The source summary opens Capture → Media. Use the recording simulator outside the app window. | [Status menu](activities.html#record-menu) · [Multiple alerts](activities.html#feature-alerts-menu) · [Screen recording](activities.html#feature-record-menu) · [Lock](activities.html#feature-locked) |
| General | Setup, release tour and file defaults alongside startup, animation previews, recent count, paste delivery, reuse, muted notices and Reset All Settings. | [Setup & files](activities.html#settings) · [Startup & icons](activities.html#preferences-settings-startup) · [Menu & paste](activities.html#preferences-settings-delivery) · [Updates & reset](activities.html#preferences-settings-reset) |
| View | Existing choices are grouped under the four layout cards and four other visible tabs. Both lists have nine configurable row actions. Restore font, buttons and geometry independently. | [Layout](activities.html#view-layout) · [Row actions](activities.html#view-rows) · [Content](activities.html#view-content) · [Quick strip](activities.html#view-strip) · [Font & window](activities.html#view-font) · [History layout](activities.html#record-options) |
| Capture | Full history range and limit review, media limits, original file references, shared watched folders, OCR, proxy thresholds, tracking, cleanup and ignored applications. | [History & limits](activities.html#preferences-capture-limits) · [Media](activities.html#preferences-capture-media) · [Proxies](activities.html#preferences-capture-proxies) · [Ignored apps](activities.html#preferences-capture-excluded) |
| Security | Recording policies, auto-lock, lock on screen lock, first or every reveal, authentication, masking, retention per type including secrets, and confirmation before clearing history. | [Recording](activities.html#preferences-security-recording) · [Lock & secrets](activities.html#preferences-security-lock) · [Expiration](activities.html#preferences-security-expiration) · [Masks & history](activities.html#preferences-security-history) |
| Transforms | Pinned actions coexist with personal recipes, tests, built-in examples, terminal settings, color preferences, source app rules and enablement. | [Pins](activities.html#transforms) · [Recipes](activities.html#preferences-transforms-recipes) · [Terminal & color](activities.html#preferences-transforms-format) · [App rules](activities.html#preferences-transforms-rules) · [Built-ins](activities.html#preferences-transforms-builtins) |
| Keyboard | Global shortcuts, numbered paste modifiers, conflict review, panel shortcuts, editor controls and defaults. | [Global and numbered](activities.html#preferences-keyboard-keys) · [History and editor](activities.html#preferences-keyboard-panel) · [Rebind](activities.html#feature-bind-key) |
| Permissions | Separate macOS and CopyFrost controls, folder and clipboard recovery, paste access and storage protections. | [macOS](activities.html#preferences-permissions-macos) · [CopyFrost](activities.html#preferences-permissions-app) · [App protections](activities.html#preferences-permissions-protection) |
| Logs and notices | Access from Settings, search, source and level, build badge, resolution actions, export review and Clear All. | [Logs](activities.html#logs) · [Alert review](activities.html#feature-alerts-review) |
| Debug | Usage, unused options and the sharing disclosure remain confined to labeled examples. Keep them out of Release. | [Debug-only usage](activities.html#feature-telemetry-types) · [Sharing](activities.html#feature-telemetry-share) |

Settings search includes the new setup, matching, theme and export entries and the approved names and aliases. Select a result to open the corresponding group. The examples catalog is separate from changing preferences. Its folders, video player, log export, authentication and recording outcomes use sample data. The main review retains the new actions. A scenario that specifically illustrates the approved interface can retain its original controls and fixture values.

**About links.** The current Swift targets are the project README for Website and the repository root for Source. These actions open the external project only when clicked. The License button starts on CopyFrost’s bundled GNU GPL v3 or later text. Acknowledgements also includes the existing GRDB.swift and KeyboardShortcuts MIT notices. The version line is the sample shown in the approved native capture.

## App appearance

Open [Settings → View → Layout](activities.html?appearance=dark#view-layout), [Setup → Layout](activities.html?appearance=dark#setup-3) or the [History layout menu](activities.html?appearance=dark#record-options). The app has three choices. **System** is the default.

| App setting | macOS is light | macOS is dark |
| --- | --- | --- |
| System | [Paper Nest light](activities.html?appearance=light#layout-side) | [Paper Nest dark](activities.html?appearance=dark#layout-side) |
| Light | [Paper Nest light](activities.html?appearance=light&app=light#layout-side) | [Paper Nest light](activities.html?appearance=dark&app=light#layout-side) |
| Dark | [Original Swift dark](activities.html?appearance=light&app=dark#layout-side) | [Original Swift dark](activities.html?appearance=dark&app=dark#layout-side) |

The macOS control above the sample desktop simulates the system. Auto listens to the browser’s appearance preference. The app setting controls its windows, panels, sheets, popovers and live previews. The menu bar and review page follow the simulated Mac. Paper Nest’s icon defaults to Match app, with an independent override.

**For implementation.** Keep the selected setting separate from the resolved light or dark appearance. Two dark settings can share a dark icon and still need different materials. Manual Dark uses the approved Swift review’s window (`#222228`), title bar (`#2D2D33`), translucent panels (`rgba(32,32,38,.78)`) and blue selection. System in dark mode retains Paper Nest’s window (`#28292E`), title bar (`#353538`) and panels (`rgba(41,42,49,.97)`). Both light paths use the existing Paper Nest light palette. Keep the system’s contrast and transparency accommodations. These values describe the visual targets in the HTML review.

[Compare app colors](design-compare.html#diff/dark/colors/layout-side) on 24 matching screens. **Light** shows the two light paths. The screen gallery follows the app choice. The macOS control changes the simulated desktop. In System mode it also changes the app. Review links can use `appearance=dark` to simulate macOS and `app=dark` to select manual Dark independently.

## Five ways to review this design

1. [Start setup](activities.html#setup). Combine Code with AI & prompts, unpin an action, compare layouts, review capture and finish. Reopen setup from Settings and cancel. Check that the first configuration remains intact.
2. [Skip the guide](activities.html#skipped). Resume from History or the [status menu](activities.html#reminder-menu). Choose Later and use Next launch to see the reminder return.
3. [Compare activity sets](activities.html#sets). Pair Documents filters with Code transforms. Preview a set before applying it, then switch either list back to Custom.
4. [Build a filter](activities.html#filter-builder). Test a condition, try another sample and switch to Code. Compare the same workflow in the [transform editor](activities.html#transform-code). Open a record to see the [pinned actions](activities.html#tools-code).
5. [Save a verified proxy](activities.html#save). Try a missing file, a changed source, an existing destination, a mixed image and text copy and a secret. Walk through [What’s New](activities.html#updates) and apply a single change from a slide.

The outer navigation, example selector, simulated failures, Next launch, appearance switch and Reset belong to this review. Keep these out of the shipped Swift windows. The real app should retain its existing capture, lock, search, editing, accessibility, logging and retention controls. All features provides the approved interactive examples and the main preview includes the proposed changes.

## Navigation and defaults

| Entry | Proposed destination |
| --- | --- |
| First install | Set Up CopyFrost once, starting with Basic. Allow Skip setup. |
| Existing installation | Keep preferences, custom transforms, app-specific rules and history. Offer What’s New for an unseen release if enabled. |
| Settings → General | Set Up CopyFrost, What’s New, Show after updates, active lists and the default folder and text format for Save to File. |
| Settings → Activity sets | Preview and apply both suggested lists together or either list alone. Personal choices stay in the corresponding Custom list. |
| Settings → Filters and Transforms | Search, test, create and edit individual filters or transforms. Changing pins or order updates that library’s Custom list. Filters also controls how overlapping matches appear. |
| About CopyFrost, CopyFrost menu, Help and status menu | Reopen setup and What’s New. Closing a guide returns to the originating surface. |
| History | Switch filter lists beside the chips. Open All filters for the complete library. Transform opens the compatible pins, All transforms, Edit pins and Switch set. |
| Side preview, row menu, Space peek, Quick strip, status menu and File menu | Save to File… uses ⇧⌘S for the selected item. Keep ⌘S for saving editor changes. |
| What’s New | Run setup at any time. Each slide can apply one change without leaving the tour. |

Use **Activity sets** for work presets. Reserve *appearance* for System, Light and Dark. A set contains an ordered list of filter identifiers and an ordered list of transform identifiers. A person can switch both lists together, or mix them. A set changes which commands are within reach. Switching one leaves the clipboard, retention, pins on records, shortcut numbers, capture permissions, auto-transform rules and original files untouched.

## History, Quick strip and the keyboard

Use the working windows in the [History example](activities.html#history). The miniature screens in Setup illustrate the draft. The gallery thumbnails enlarge to show the captured design.

| Layout | Selection and preview | Resize |
| --- | --- | --- |
| [Side preview](activities.html#layout-side) | Click or use ↑ and ↓ to select. The pane updates alongside the list. Space never adds a second preview. | Drag any outside edge or corner. Drag anywhere on the divider to adjust the preview. Focus the divider and use the arrow keys to make smaller adjustments. |
| [List only](activities.html#layout-list) | Navigate without expanding a row. Press Space to [peek at the selection](activities.html#list-peek), and press it again or Esc to close. | All four edges and corners work even when no preview is visible. |
| [Space peek](activities.html#layout-peek) | Clicking or pressing ↑ or ↓ opens that item inline and closes the previous one. Space toggles the current preview. Esc closes it. | Drag the same outside edges or corners. |
| [Quick strip](activities.html#layout-strip) | Use ← and → for neighboring cards. ↑ and ↓ move between rows, or between neighboring cards when there is one row. [Space previews one card](activities.html#strip-peek). | Drag the left or right edge only. The height follows occupied rows up to the [row limit](activities.html#strip-two). [Narrow the window](activities.html#strip-narrow) to see cards wrap. |

- **Keyboard.** The status bar shows ↑ ↓ Select, ↩ Paste or Copy and the plain text shortcut. Select the numbered-paste hint to open Keyboard settings. History keeps the pin shortcut, and Side preview includes the delete shortcut. In the status menu, ↑ ↓ and Return operate on recent items.
- **[Row actions](activities.html#record-more).** Keep the assigned **⌘. More** key hint at the lower right when a selection has a menu. It opens the same actions as right-click and the ellipsis. Use the same key binding in History, List only and Space peek. The hint is separate from the preview action buttons. Omit it while editing, when locked or without a target.
- **[No matches](activities.html#sample-no-match) and [empty History](activities.html#sample-empty).** Both use the reference’s 42 px icon, 17 px heading and 12 px explanation. A failed search offers a blue **Clear search and filters** button. With no saved records show capture guidance and no actions that require a selection.
- **Menu order.** Begin with the applicable Paste or Copy actions and Save to File. Group pinning, file location, editing, expiration and protection next. Separate transforms from source exclusion and details. Leave Delete on its own in red. Keep protected or unavailable actions gated. In a text preview, URLs stay blue and underlined. The separate [status menu](activities.html#match-menu) restores the original action tiles.
- **[Set expiration](activities.html#record-ttl).** Select 1 hour, 24 hours, 7 days, 30 days or Never directly. A revealed secret also offers 60 seconds, 5 minutes and 10 minutes. Only [Custom…](activities.html#sample-custom-expiration) opens a duration dialog for minutes through months. Display the current choice, preserve the deadline under a pin and keep per-item changes separate from Settings.
- **[Peek shortcut](activities.html?appearance=dark&app=dark#layout-peek).** Show the assigned keycap and the word **Peek** together in the History status bar when inline preview is available and in the [Quick strip header](activities.html#strip-peek). Space is the default. Keep the label visible while open, highlight the key, expose the expanded state and offer Collapse as the tooltip. Clicking the hint and pressing the key have the same effect. A [shortcut change](activities.html#preferences-keyboard-panel) updates both locations. Omit the hint in Side preview, in an editor, while locked and when there is no selection. Preserve normal text entry in search and editing fields. Masked content still requires Reveal.
- **Paste on click.** Available in all four layouts, independently of Space peek. It changes what a mouse click does. Arrow navigation alone never sends an item. With the switch off, click to select and press Return to use the item. With it on, a click can expand a row and use it in one action. [Try Space peek and click-to-copy together](activities.html#peek-click-copy). The status menu retains its separate row action.
- **Delivery.** Return and click follow Capture → Delivery. Paste sends the item to the last app with the necessary permission. Copy puts it on the clipboard for ⌘V. Preserve protections for locked, masked, unavailable or protected items regardless of the shortcut.
- **Quick strip options.** Its [compact button](activities.html#strip-options) reads One row or Up to N rows. Open it for the row limit, item icons, Paste on click and the link to Quick strip settings. The header leaves room for cards. Each card stays 100 × 114 points, including cards for unavailable proxies. The selected row limit survives width changes. Restore sizes returns all four layouts and the preview split to their initial sizes.
- **Editing.** Try [editing from an expanded row](activities.html#edit-from-peek). Save changes, Cancel and confirmed Discard return to the opening layout, scroll position, search, active filter and selection. Restore the original inline expansion if the item is still visible. If an edit removes a match, keep the query and explain why the item left the results. Only an expanded Space peek uses the labeled **… More** action. Rows and the top of the side preview use an ellipsis icon. The status bar contains no duplicate action.
- **Layout memory.** Keep independent sizes for Side preview, List only, Space peek and Quick strip. A dragged border follows the pointer while its opposite stays in place. Esc cancels the drag. The browser review stores this geometry until you reset it or reload the page.

## History cleanup and wildcard matching

**When the database is full**, keep existing items available. Show a warning in [History](activities.html#history-full), the status menu and Quick strip. Pause new saves without changing the user’s capture choice. The item count limit, file-size policy and a failed storage write need distinct messages. Offer **Clean Up History…** from the warning, File and [Capture → History & limits](activities.html#preferences-capture-limits).

1. Choose All time, Older than, Within the last or an inclusive [date range](activities.html#cleanup-range). Relative periods include one day, week, month or a custom number of days, weeks or months.
2. Select [one or more types](activities.html#cleanup) and optionally narrow the results by app name, copied text or file name. Pinned, secret and personal items start excluded. **Select all records…** resets restrictions and explicitly includes them. It still requires review.
3. Check or uncheck rows. Invalid dates and [empty results](activities.html#cleanup-empty) disable review. Protected contents and sources stay hidden and do not participate in queries.
4. [Review the selection](activities.html#cleanup-confirm), including the exact list, capture dates, applied rules, selected count, breakdown by type and pinned, protected and proxy counts. Cancel returns to the selection. Only a separate destructive action removes those sample rows. Recheck the selection before deletion. Leave original files and the current clipboard alone.
5. The [result](activities.html#cleanup-done) reports how many records were removed and how many remain. Confirm available space in the native implementation before resuming eligible saves. The prototype simulates successful recovery.

**Search patterns.** Type patterns directly in [History](activities.html#filter-wildcards), [Settings](activities.html#settings-wildcards), [Filters](activities.html#filters) or [cleanup](activities.html#cleanup-wildcards). A star matches zero or more characters and a question mark matches one. For example, combine `Note*` and `*review*`. Escape a literal mark with `\*` or `\?`. History recognizes these patterns directly. [Custom filter conditions](activities.html#filter-builder) support text, source app, file name and extension. Existing multiple-match and best-match rules still apply. The [implementation notes](design-refresh.md) describe scope, safety checks and limitations.

## Suggested activity sets

**Basic** is the default for new and existing users. Keep All fixed at the front. Show pinned filter chips only when they have matches. Every filter remains available in the searchable All filters chooser, even when it has zero matches. Selecting an unpinned filter adds a temporary chip. Pinning makes it a regular shortcut. Use the horizontal scroll affordance for overflow.

| Activity | History filters after All | Ordered Transform shortcuts |
| --- | --- | --- |
| [Basic](activities.html#set-basic) | Proxies, Text, Links, Images, Code, Data, Secrets, Personal, Files, Colors, Video, Music | [Current menu](activities.html#tools-basic) with Restore terminal layout, Color format, Trim & collapse whitespace, Strip rich text, Smart → straight quotes, JSON pretty-print, JSON minify, Base64 encode, Base64 decode and URL decode |
| [Code](activities.html#set-code) | Code, JSON, Data, Terminal, Errors & traces, Diffs, Links | [Code actions](activities.html#tools-code) with JSON pretty-print, JSON minify, Restore terminal layout, Wrap as a code block, Remove terminal colors and URL decode |
| [AI & prompts](activities.html#set-ai) | Prompts, AI replies, Code blocks, Markdown, JSON, Links | [AI & writing actions](activities.html#tools-ai) with Prepare a prompt, Wrap as context, Extract code blocks, Markdown to plain text, JSON pretty-print and Strip rich text |
| [Documents](activities.html#set-docs) | Documents, PDFs, Word processing, Presentations, Spreadsheets, Markdown, Files | [Document actions](activities.html#tools-docs) with File name only, Format citation, Join wrapped lines, Repair split words, Strip rich text and Make a bullet list |
| [Writing](activities.html#set-writing) | Notes, Markdown, Links, Quotes, To-dos, Personal | [Writing actions](activities.html#tools-writing) with Trim & collapse whitespace, Smart → straight quotes, Join wrapped lines, Make a bullet list, Quote as Markdown and Link as Markdown |
| [Data](activities.html#set-data) | Data, JSON, Tables, YAML, XML, Spreadsheets | [Data actions](activities.html#tools-data) with JSON pretty-print, JSON minify, Remove duplicate lines, Table to CSV, Table to Markdown and Sort lines |
| [Design](activities.html#set-design) | Images, Screenshots, Colors, SVG, PDFs, Hex colors | [Design actions](activities.html#tools-design) with Color format, Make CSS variable, Image dimensions, Image as Markdown and File name only |
| [Video](activities.html#set-video) | Video, Recordings, Captions, Timecodes, Proxies, Missing originals | [Video actions](activities.html#tools-video) with Save frame as PNG, Media summary, Timecode to seconds, SRT to WebVTT and File name only |
| [Audio](activities.html#set-audio) | Audio, Lossless audio, Transcripts, Timecodes, Proxies | [Audio actions](activities.html#tools-audio) with Duration as timecode, Media summary, Remove timestamps, Create cue list and File name only |
| [Media](activities.html#set-media) | Media, Video, Audio, Captions, Timecodes, Proxies, Missing originals | [Media actions](activities.html#tools-media) with Media summary, Duration as timecode, File name only, Save frame as PNG and Remove timestamps |

### Catalog behavior

- **43 filters and a fixed All entry.** There are 12 existing shortcuts and 31 proposals, including Pinned and Last hour in the full library. Music and Audio share one identifier. Media means video or audio. By default a single item can match several filters. Their counts may add up to more than All.
- **37 built-in transform choices in the design.** Ten carry forward and 27 are proposals. The original Basic menu keeps familiar labels, ordering and availability. Other sets show compatible pins in order. All transforms also lists unavailable commands with a reason. Text-only recipes never receive media bytes.
- Screenshots and recordings use capture metadata. Structured formats use type information or a bounded parser. Treat prompt labels, known source apps, fenced blocks, patches, task markers and timestamps as local hints. Use a user-visible definition for every match. AI & prompts makes no AI calls. A false match never changes classification or weakens protection.
- **Use both lists** applies the selected pair. **Use filters only** and **Use transforms only** preserve the other list. Preview in History leaves both lists unchanged. Setup combines activities in selection order and keeps the first occurrence of each shortcut.
- Use stable identifiers for built-ins and personal rules. Changing activity preserves your individual filters and recipes. Deleting a custom rule requires confirmation and removes all references to it. Keep All reachable even with no pins.
- **Pin all** is available independently in the filter and transform libraries. The transform menu scrolls. A missing or incompatible entry cannot block unrelated entries. The transform and item pin states are independent.

### Filter matching

**Allow multiple matches** starts on. Find it at [Settings → Filters](activities.html#filters) or [Setup → History filters](activities.html#multi-match). Both change the same setting. The wizard stages it until Finish setup or Apply changes. Reopening setup reads the current value. Switching lists leaves this preference alone. Reset All Settings restores it to on.

| Example | Multiple matches on | [One best match](activities.html#only-best) |
| --- | --- | --- |
| Harbor cut.mp4 in Media | All, Media, Video and Proxies | All and Video |
| The same file in Video | All, Video, Recordings and Proxies | All and Recordings |
| Service response in Data | All, Data and JSON | All and JSON |
| Two equally specific custom filters match a note | All and every eligible matching filter | All and the earlier matching custom filter |

**All contains each record once** in either mode, even with no visible chips. Filter counts and search results use the same assignment. In single-match mode, a temporary filter from All filters cannot repeat a record already assigned elsewhere. If a preference change empties the selected chip, follow its selected item to the winning active filter when possible, otherwise show All. Sorting records, shortcut numbers, export, storage, classification, privacy and transform eligibility stay independent of this preference.

**Proposed tie rules for review.** Rank eligible matches within the active list. Protect Secrets first. Limit protected items to Secrets and All and hide filter details while masked or locked. Prefer personal content classification and unavailable originals when relevant. For ordinary items prefer a user rule, then a specific format or tag such as JSON or Recordings, then a type such as Video, then broader groups such as Media, Proxies or Pinned. Equal scores use the order in the filter list. If the active list has no eligible match, the same ranking over the full catalog gives one destination in All filters. Selecting a different preset recalculates the display. This is a way of organizing the same record without creating copies or writing new tags to storage.

### One Custom list in each library

1. **[Filters](activities.html#filters)** and **[Transforms](activities.html#transforms)** each have one independent Custom list alongside Basic and the nine activities. Pinning, unpinning, moving an entry or choosing Pin all updates that list immediately in Settings. Built-in activities keep their original definitions. Empty lists are valid.
2. **[History → Custom](activities.html#history-custom)** restores your last filter order. Before the first manual choice, it keeps the current filter, query and selection. Intentionally clearing every filter leaves only All. Use Transform → Switch set → Custom for your last transform order.
3. **Setup** offers Suggested and Custom in both steps. Use as Custom or Update Custom stages the chosen order. Finish setup or Apply changes commits the draft. Changing only one list leaves the other one intact. Combining activities uses their ordered, deduplicated suggestions for the two Custom lists. There is no name field, extra activity or collection of saved lists.
4. **Built-in and pinned describe different things.** Built-in means the app supplies the action. A pin puts that action, or one you created, at the top of Transform when compatible. Unpinning [JSON pretty-print](activities.html#guide-2) leaves it in All transforms. Disabling an action under [Built-ins](activities.html#preferences-transforms-builtins) makes it unavailable even when pinned. Pins never execute an action automatically.

The review keeps these choices in memory until reload. Native persistence, migration, access checks and automatic source rules require separate implementation and testing.

## Shared filter and transform editors

Keep a single editing window with name, example, segmented controls, editable sample, Run test, outcome and Limits & errors. Retain the approved Raw / Preview control dimensions for Rules / Code and Steps / Code. A change to the test input, source or condition invalidates the result. Command-Return or Control-Enter runs the test. Show any error in context and keep the draft. Enable Save & pin only after a valid test and a unique name. For an unpinned new transform, turn off Enable in menu and choose Save transform. Editing an existing rule retains its pin state.

| Editor | Authoring and outcome |
| --- | --- |
| [Filter · Rules](activities.html#filter-builder) | Match all or any conditions. Combine text contains, starts with or ends with, record type, filename extension, source application, pinned and proxy status. Match and No match are both valid results. |
| [Filter · Code](activities.html#filter-code) | A predicate receives one eligible text value and returns True or False. Examples include TODO, a JSON-like prefix, Markdown links and a review-tag loop. The app and extension tests are available in Rules. |
| [Transform · Steps](activities.html#transform-builder) | Run ordered operations such as Trim, Uppercase, Replace and Add prefix. Review the resulting text. |
| [Transform · Code](activities.html#transform-code) | A text function returns one string. Include example variables, conditions, bounded loops and the existing restricted regex operations. Keep line-specific diagnostics and execution limits with the test. |

Open [All filters](activities.html#all-filters), [All transforms](activities.html#all-transforms) or a [failed test](activities.html#filter-limit) to review chooser and diagnostic states.

The shared editor models predefined conditions and steps, with fixed code examples and limited literal edits. The approved recipe examples use a restricted demonstration language. The page never runs submitted code as JavaScript or a shell command. **Code tests in the design do not demonstrate native isolation.** In Swift, build on the signed helper and the [existing recipe boundaries](swift-review-notes.md). A boolean predicate is an extension to the current text-result contract. Never coerce arbitrary strings to booleans. Do not silently run code inside the app when the helper is unavailable.

Offer explicit failure states for invalid return types, unsupported operations, a missing helper, cancellation, timeout, invalid patterns, empty output and oversized input. The design budgets are 16 steps, 4 KiB of code, 100 lines, 64 KiB per text value, 1,000 loop iterations and 150 ms per test. Validate native limits separately. No shell, network, file paths, history, secrets or clipboard bridges. Keep metadata conditions separate from the text-only code input.

Evaluate user filters on demand. Cancel stale work on lock, mask, deletion, edit, query change or expiration. Avoid running one user script per row while typing, especially with a 5,000-record history. Cache a current result only in memory by record and rule revision. Distinguish incomplete evaluation from no matches. Exclude protected, masked and personal content from custom code. A filter must never move, reveal, retag or delete a record.

For transforms show Original and Result with explicit **Use result**. Keep **Replace stored item** behind a second confirmation for editable text. Preserve independent representations, disposition and retention. Keep source files unchanged. File, frame and media conversions create independent results. Existing dedicated configuration for Color format, Restore terminal layout and app-specific rules stays available. A shortcut to a transform must not run it automatically.

## Save to File…

**Default folder.** The proposed initial folder is Downloads. The owner requested a configurable folder and left the initial location open. Choose a folder in [General → Setup & files](activities.html#settings) or Save options. Both change the same setting. Other… opens the [folder chooser](activities.html#folder-default). In the save dialog, Where overrides the location for just this copy. Use default folder restores the shared choice. Reset returns the initial folder to Downloads. These rules also apply to verified proxies and authorized secret exports. An [unavailable destination](activities.html#folder-unavailable) offers Choose folder… and retry. Never silently send a file to a fallback location. Keep the saved choice until the user changes it. Native folder access, revocation and relaunch need separate verification. The page uses synthetic folders only.

[Open the export review](activities.html#save) · [More menu](activities.html#save-menu) · [Unavailable original](activities.html#proxy-missing) · [Verify identity](activities.html#save-verify) · [Saved copy](activities.html#save-success) · [Protected copy](activities.html#save-secret)

Start with the selected record, a user-editable base name, destination and compatible formats. Pick a safe filename based on the display name or type. Keep a single extension under format control. Do not derive a sensitive filename from the first line of content. Reuse the system save panel and native file chooser for the destination and original-file access. Keep the existing Edit and Save Changes commands distinct.

| Record | Suggested export |
| --- | --- |
| Text, rich text and Markdown | Prefer the stored representation, with UTF-8 text, RTF or Markdown where applicable. Offer Match content, Plain text or Markdown as the text default. |
| Link | Internet location or text containing the URL. No link fetch. |
| Code, data, subtitles and color | Recognized source or data extension, plain text fallback, CSS value for color. |
| Image, mixed image and text | Original image, PNG or JPEG as available. Caption only is an explicit choice on mixed records. Show any lossy conversion before saving. |
| PDF, stored file, video and audio | Preserve the stored bytes, type and filename by default. A derived frame uses a separate PNG. |
| File reference or proxy | Resolve and verify the original. Copy the full file to the selected destination. A path, bookmark, thumbnail or stale cache cannot substitute for unavailable bytes. |
| Other supported clipboard data | Offer the stored payload with a known extension or .dat and a compatibility note. Never include CopyFrost’s private metadata, exclusion markers or internal envelopes. |
| Personal or protected | Use a neutral name and warn about access after saving. For a secret require normal reveal authorization and an explicit warning for every unprotected export, even within an authenticated session. |

### Recovery and privacy

- The status selector in the review models available, in the Bin, missing, changed, denied and offline. Provide the appropriate Restore in Finder, Locate original, Choose file or reconnect action. Recheck identity after selection. Reject a different file even if its name matches. Keep the history entry and source intact. Explicitly choosing a changed version belongs to a separate capture.
- Reject overwriting the source itself, including alternate paths to the same file. For a destination collision offer Cancel, Replace and Keep Both. Prefer Keep Both. Handle denied access, full disk, expired item, lock, unavailable volume and a source that changes during copying.
- Recheck access, identity, record revision, lock, masking and expiration immediately before committing. Cancel cleanly, discard partial files and preserve any previous destination if a check fails. For large files use cancellable copying with progress. Do not load an entire movie into memory.
- A saved file is an independent copy. Expiration, lock or deletion in CopyFrost will not remove it. Saving must not paste, refresh the deadline, bump the item, change pin order, reveal another record, enable capture, or start a clipboard loop. Preserve the existing exclusion policy and avoid recapturing exports in watched folders.
- Disable export while locked or masked. A saved secret exits vault protection only after a separate export warning. Never include content, paths, source names, rule text or test input in telemetry, logs or crash messages.

## Setup languages

[English](activities.html?lang=en#setup) · [Deutsch](activities.html?lang=de#setup) · [日本語](activities.html?lang=ja#setup) · [Français](activities.html?lang=fr#setup) · [Español](activities.html?lang=es#setup) · [简体中文](activities.html?lang=zh-Hans#setup) · [한국어](activities.html?lang=ko#setup) · [Русский](activities.html?lang=ru#setup)

Use the language picker in the wizard title bar on any of the seven steps. The wizard opens in English when there is no language in the link. Changing language keeps the current step, activity choices, order, matching mode, layout, capture, delivery and privacy draft. The link can include a language, for example [Capture and delivery in Russian](activities.html?lang=ru#setup-4). The comparison also offers a [wizard language selector](design-compare.html#diff/light/paper/setup-0/1/1/pair/ja).

The current corrections, media switch, file actions, cleanup and wildcard controls are English only. The translated scope includes setup controls, per-item descriptions, help panels, list searches and labels inside the live previews. Filenames, code and copied content keep their original text. The gallery, standalone windows outside setup and product documentation remain English. These are design examples. The native app still needs a separate localization pass if requested.

**Development rule.** Follow the [project localization workflow](../engineering/localization.md). English is the default and fallback. Ask about new or renamed elements before implementation and report gaps at handoff. The wizard illustrates language choices for setup only.

## Set Up CopyFrost

Open the [seven-step guide](activities.html#setup) on first install. Each point on the [progress line](activities.html#setup-steps) is a button. Select any step to revisit it with its choices intact. Arrow keys move focus. Home and End focus the first and last steps. The window shows the current step and count. Back, Continue and the standalone **Skip setup** action keep consistent positions. A draft takes effect only at Finish setup or Apply changes.

**How it works** is available on every step. The visible description explains the decision before you touch the control. Open an info button in the Filters or Transforms list to see that specific example. Choosing another example leaves the draft unchanged. Built-in illustrations cover 43 filters and 37 transforms. Personal code stays in the editor and never runs in setup.

1. **[Activities](activities.html#setup-0)** offers nine combinable activities. No selection means Basic. A separate Use Basic action is reversible with Restore choices. A selected activity immediately highlights a relevant filter and shows matching results. For example, Video shows Video, Audio shows Audio, and Media shows both. The explanation and [combined example](activities.html#setup-mix) follow the most recently selected activity. Deselect it to describe the last remaining choice. Switch the previewed activity without changing the selections. [How activities shape setup](activities.html#guide-0)
2. **[History filters](activities.html#setup-1)** initially lists only the recommendations for the chosen activities. Shared filters appear once in the order chosen. All filters allows additions. **[Custom](activities.html#setup-custom)** restores a saved selection and ordering. The wizard keeps the draft separate from applied settings. Restore suggestions, Restore Custom and Clear selection have different scopes. Allow multiple matches starts on. Switching it off updates the example, winning chip, counts and review summary. [How filters work](activities.html#guide-1)
3. **[Transforms](activities.html#setup-2)** explains that a transform makes a version of a copy for reuse. Every action has an explanation. The info button shows sample input and the resulting output. Only compatible pins appear first. Choose [Custom transforms](activities.html#setup-custom-transforms) separately from filters. [How transforms work](activities.html#guide-2)
4. **[Layout](activities.html#setup-3)** shows how to select, preview and use a saved item. Paste on click works with all four choices. System follows macOS. Light and Dark keep the chosen appearance. Adjust Quick strip rows and icons without reserving empty rows. [Choosing a History layout](activities.html#guide-3)
5. **[Capture and delivery](activities.html#setup-4)** uses the label **Save new copies to History**. It starts off. Normal copy and paste continue. Enabling it and completing setup allows eligible new clipboard items to enter History on this Mac after permission. Pausing or locking stops collection. Media switches decide which kinds to include when saving is on. Keep 15 unpinned items by default, plus pins. A proxy keeps a link to the original for files at or above 10 MB by default. Choose automatic paste into the last app or [copy for manual ⌘V](activities.html#setup-delivery). [Saving and reusing copies](activities.html#guide-4)
6. **[Privacy and locking](activities.html#setup-5)** shares **Lock CopyFrost when macOS locks** with [Security → Lock & secrets](activities.html#preferences-security-lock). It defaults to off and works independently of the inactivity timer, including Never. Use [Test Mac lock](activities.html#setup-locked) to see the result of returning to your Mac. When enabled, CopyFrost still needs its own unlock. No real lock or authentication runs in the review. New secrets expire after 10 minutes by default. Verify once after unlocking or for each reveal. Screen recording exclusion depends on the recorder. Manual masking works without detection. [Exclude and mask on detection](activities.html#setup-recording) adds masking when a recording is detected. [Protecting your History](activities.html#guide-5)
7. **[Review](activities.html#setup-6)** shows your choices and direct Edit links. Delivery goes back to Capture. Lock, secret expiration and recording go back to Privacy. Preview History, Transforms, Capture and Privacy before applying. Reducing lock or reveal protection presents a simulated confirmation. Cancel preserves the current settings. [What finishing does](activities.html#guide-6)

All seven previews use the same frame and positioning. The page renders each preview from the live draft and the same component used for the corresponding example. Single activities, combined activities and custom pins use one scaling rule. A list-only window or Quick strip retains its own shape within the frame. The enlarged view uses the same content.

**Skip setup** on the first run keeps Basic with capture off. Retain the unfinished draft and show the same nonblocking reminder in History and the status menu. Resume continues at the last step and respects intervening settings changes. Later defers the reminder until the next simulated launch. Dismiss removes both alerts. Skip on a reopened guide returns to the previous surface and preserves prior choices. Existing installations retain their configuration.

## What’s New

Show one slide at a time for an eligible update, with a large matching screenshot or paired artwork, slide number, Back and Next, dots, arrow keys and a persistent Set Up CopyFrost action. Track whether the release has been seen independently of setup completion. Show after updates is a separate opt-out. Reopening the slides manually always works. Advancing, closing or zooming should never apply a proposed value.

Every slide uses selectable cards like those on the first setup step. The illustration and description follow the selection. Only the slide’s apply action changes the corresponding setting. A pending choice is discarded on leaving the slide. Show after updates is a separate preference.

| Slide | In-place action |
| --- | --- |
| [Activity sets](activities.html#slide-0) | Pick a built-in activity or combine [multiple activities](activities.html#updates-mix) to update the two Custom lists. Apply explicitly. |
| [Your own filters](activities.html#slide-1) | Pin a single shortcut or open the editor. |
| [Favorite transforms](activities.html#slide-2) | Switch only the transform list. |
| [Save to File](activities.html#slide-3) | Set a preferred text format. |
| [Choose your view](activities.html#slide-4) | Select and apply one layout with any interaction constraint visible. |
| [Paper Nest](activities.html#slide-5) | Set System, Light or Dark for the app. Preview both icons at different sizes. |

## Settings comparison audit

Reviewed the 24 Settings and related entries in the [native comparison](compare.html#compare/light-settings-general-before). Eight entries span more than one capture. Together they cover 42 views in each appearance, including 18 continuations. The comparison links open the first view. Use its part selector for the other captures and its appearance control for Dark. The earlier desktop captures remain the reference for the Swift build. Entries marked Example open a separate, preconfigured scenario using synthetic records. These include the earlier image-only profile, the unavailable helper and Debug-only settings.

| Comparison | Views | Where to try it in the proposal | What to check |
| --- | ---: | --- | --- |
| [General settings](compare.html#compare/light-settings-general-before) | 3 | [General](activities.html#settings) · [Startup & icons](activities.html#preferences-settings-startup) · [Menu & paste](activities.html#preferences-settings-delivery) · [Updates & reset](activities.html#preferences-settings-reset) | General has tabs for setup and files, startup and icons, menu and paste, and updates and reset. It retains login, menu visibility, action animations, recent count, paste delivery, reuse, muted notices and Reset All Settings. |
| [Search settings](compare.html#compare/light-settings-search) | 1 | [General](activities.html#settings) · [Example](activities.html#feature-search-options) | Search Settings with ⌘F or the sidebar. Try “paste on click”, “multiple matches” and “default folder”. Choose a result to open its group. |
| [Menu bar animation hints](compare.html#compare/light-animation-hints) | 1 | [Startup & icons](activities.html#preferences-settings-startup) · [Example](activities.html#feature-animation-hints) | Open Menu bar animations to replay 11 actions at the two sample sizes. |
| [View settings](compare.html#compare/light-settings-view-before) | 4 | [Layout](activities.html#view-layout) · [Row actions](activities.html#view-rows) · [Content](activities.html#view-content) · [Quick strip](activities.html#view-strip) · [Font & window](activities.html#view-font) · [History layout](activities.html#record-options) | Five tabs keep the layout, behavior, content, strip, font and window controls. The History toolbar opens layout controls directly. |
| [Choose buttons for History and menu](compare.html#compare/light-settings-view-buttons) | 1 | [Row actions](activities.html#view-rows) | Nine separate button choices for each of History and the menu. Paste on click and masking constrain eligible actions. |
| [Font and size](compare.html#compare/light-font-large) | 1 | [Font & window](activities.html#view-font) | Live sample, family, 11–20 pt, font reset and window size reset. The initial setting is System at 13 pt. |
| [Capture settings](compare.html#compare/light-settings-capture-before) | 4 | [Limits](activities.html#preferences-capture-limits) · [Media](activities.html#preferences-capture-media) · [Proxies](activities.html#preferences-capture-proxies) · [Ignored apps](activities.html#preferences-capture-excluded) | Keep the 15-item default, 10–256 slider, 5–5,000 field, file and media limits, OCR, ignored apps, proxy tracking and cleanup. A changed proxy threshold has Apply and Return. |
| [Shared watched folders](compare.html#compare/light-capture-folders) | 1 | [Media](activities.html#preferences-capture-media) · [Example](activities.html#feature-capture-folders) | One clipboard switch and watched-folder list for images and video. Configure audio separately here. The menu switches all chosen sources together. The example Desktop folder exposes Grant Access until it has access. |
| [Earlier media preferences](compare.html#compare/light-capture-legacy) | 1 | [Example](activities.html#feature-capture-legacy) | Keep earlier image-only choices until the user upgrades clipboard or watched-folder coverage. The legacy example shows both decisions. |
| [Security settings](compare.html#compare/light-settings-security-before) | 4 | [Recording](activities.html#preferences-security-recording) · [Lock & secrets](activities.html#preferences-security-lock) · [Expiration](activities.html#preferences-security-expiration) · [Masks & history](activities.html#preferences-security-history) | Three recording policies, conditional Mask records, unlock rules, protected actions, per-type expiration, history clearing and protected export warnings. |
| [Custom secret expiration](compare.html#compare/light-expiration-custom) | 1 | [Expiration](activities.html#preferences-security-expiration) · [Example](activities.html#feature-secret-custom) | Secrets default to 10 minutes. Custom durations support minutes, hours, days, weeks and months. Cancel keeps the old choice. |
| [Transform settings](compare.html#compare/light-settings-transforms-before) | 4 | [Pins](activities.html#transforms) · [Recipes](activities.html#preferences-transforms-recipes) · [Terminal & color](activities.html#preferences-transforms-format) · [Rules](activities.html#preferences-transforms-rules) · [Builtins](activities.html#preferences-transforms-builtins) | Keep personal recipes, tests, built-in examples, terminal and color formats, source app rules, built-in toggles and reset. Pins add a separate tab. |
| [Create a transform with steps](compare.html#compare/light-editor-steps) | 1 | [Steps](activities.html#transform-builder) · [Example](activities.html#feature-new-transform) | Use ordered steps, sample input and a required successful test. A new transform with Enable in menu off saves without pinning. |
| [Create a transform with code](compare.html#compare/light-editor-code) | 1 | [Code](activities.html#transform-code) · [Example](activities.html#feature-program) | Switch modes in the editor. Sample code and diagnostics are illustrative. |
| [Transform limits and help](compare.html#compare/light-editor-limits) | 1 | [Code](activities.html#transform-code) · [Example](activities.html#feature-recipe-limits) | Expand Limits & errors in the draft. The approved example also shows the earlier guide. |
| [Create a color transform](compare.html#compare/light-editor-color) | 1 | [Terminal & color](activities.html#preferences-transforms-format) · [Example](activities.html#feature-color-recipe) | Open a color recipe with a sample from Terminal & color. Test it before saving. |
| [Testing without the signed helper](compare.html#compare/light-editor-error) | 1 | [Example](activities.html#feature-service-error) | The unavailable service example keeps the draft open and Save unavailable. A signed helper still requires native testing. |
| [Keyboard settings](compare.html#compare/light-settings-keyboard-before) | 3 | [Global & numbered](activities.html#preferences-keyboard-keys) · [History & editor](activities.html#preferences-keyboard-panel) | Global, numbered, History and editor shortcuts with restore, conflicts and rebinding. File export uses ⇧⌘S. |
| [Rebind numbered paste](compare.html#compare/light-keyboard-binding) | 1 | [Global & numbered](activities.html#preferences-keyboard-keys) · [Example](activities.html#feature-bind-key) | Change modifiers for slots 1–9 without changing the order of records. |
| [Permissions](compare.html#compare/light-settings-permissions-before) | 2 | [macOS](activities.html#preferences-permissions-macos) · [CopyFrost](activities.html#preferences-permissions-app) · [App protections](activities.html#preferences-permissions-protection) | Review clipboard access. Request or review Accessibility and Screen Recording. Manage watched folders and edit ignored apps in their respective Capture tabs. Review app protections. |
| [Logs](compare.html#compare/light-settings-logs-before) | 2 | [Logs](activities.html#logs) · [Example](activities.html#feature-settings-logs) | Keep Logs in Settings. Search, filter by source and level, review alerts, export and clear. The Release example has 500 entries for 30 days. Debug adds a level and shows 2,000 entries for 90 days. |
| [Telemetry · Debug only](compare.html#compare/light-settings-telemetry-before) | 1 | [Example](activities.html#feature-settings-telemetry) · [Report](activities.html#feature-telemetry-share) | Debug examples only, disabled initially. Enable illustrative counters and review the sample report separately. The Release sidebar omits Telemetry. |
| [About CopyFrost](compare.html#compare/light-about-before) | 1 | [About](activities.html#about) · [Licenses](activities.html#acknowledgements) | Keep version, project links and three local license texts. Setup and the update tour remain accessible. |
| [What’s New](compare.html#compare/light-updates-open) | 1 | [Slides](activities.html#updates) · [Mix](activities.html#updates-mix) | The new slides extend the earlier highlights with selectable cards, a matching preview and an explicit apply action. |

The layouts group longer forms into visible tabs. Compare the controls and their effects across tabs. Native typography, account state, sample values and the original vertical scroll positions can differ. The app’s menu has no Logs shortcut. Open Logs from Settings. The earlier standalone Swift comparison keeps the historical controls exactly as captured.

## Selected icon and remaining checks

[Review Paper Nest](activities.html#icon) at 16, 32 and 64 px and in an adjustable Dock. The [light](paper-nest/paper-nest-light.png) and [dark](paper-nest/paper-nest-dark.png) 1,254 × 1,254 RGBA proposals use [the selected original](icon-options/paper-nest.png). Compare the white slips, blue dash and two overlapping blue ribbons on light porcelain and graphite. The two generated drawings have small differences in geometry. Align them on a shared grid and tune the smallest sizes before asset compilation. System appearance support, fallback behavior on macOS 15, signing and Dock refresh require native verification. The page’s icon controls are a preview.

### After approval

1. Confirm artwork, catalog, naming, permissions and shortcut conflicts. Define stable IDs and an additive migration that preserves existing choices. Keep behavior in CopyFrostCore, native views in CopyFrostUI and app entry points in CopyFrostApp.
2. Test combinations, empty selections versus absent selections, the two independent Custom lists, deletion, restore, tie order, custom-rule edits and classification overlap with existing histories. Verify Basic with multiple matches enabled on fresh and upgraded profiles.
3. Test the signed helper separately for bounded predicate results, plain steps, cancellation, unavailable-service recovery and isolation. Verify protected-data exclusions independently of the visible UI.
4. Exercise export for every stored representation, proxy failures, self-copy, destination collisions, expiry or lock during save, and persistence after cancellation. Verify existing record order, original file bytes, retention and privacy metadata.
5. Capture both themes in the project’s headless Tart guest. Compare full windows, long names, narrow widths, keyboard navigation, VoiceOver labels, reduced motion, every setup step, skipped and resumed guides, update replay and all six slides. Record actual Swift test counts and desktop evidence before making any native claim.

No Swift source, package target, production icon, signing configuration, runtime preference or installer changes belong to this design pass.

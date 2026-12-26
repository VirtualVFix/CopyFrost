# Settings and History corrections

[Interactive design](activities.html) · [Design changes](design-compare.html) · [Design vs. native app](compare.html) · [Verification](../engineering/copyfrost-verification.md)

The original Swift and Paper Nest designs remain the references for established controls. Ice Fold, Paper Fox and the three menu symbols are described in [CopyFrost changes](copyfrost-notes.md).

## What to compare

| Screen | Correction | Interaction to check |
|---|---|---|
| [View options](compare.html#compare/dark-history-layout) | Centered layout icons above their titles, equal 141-point density and type pickers, and 184-point Font and Appearance groups. | Change density, font size and appearance. Restore the font and window independently. |
| [Pin a photo](compare.html#compare/dark-history-after) | The tilted pushpin fills amber inside the original trailing button. | Pin and unpin the photo. Its number stays 4 as it moves below the first pin and back. |
| [Full History](compare.html#compare/dark-history-before) | The Save to File button sits beside Info and More. | Check the selected item before saving. Save is unavailable while masked or editing. |
| [Space peek](compare.html#compare/dark-peek-keyboard) | The actions follow the content. The short preview has no extra metadata row or duplicate header actions. | With the side pane off, press Space to expand or collapse. Tab to a control and activate that control independently. |
| [Status menu](compare.html#compare/dark-media-menu-before) | The row pin matches History. Capture media names the selected kinds, such as “Images, video and audio” or “Images and audio”. | Turn the master switch off and on. Review the same choices in Capture settings. |
| [Quick strip](compare.html#compare/dark-strip-one) | Return and its Paste or Copy hint describe a shortcut. They no longer form a clickable button. | Select a new card with the arrows and press Return. Tab focus on the prior card should not activate its Pin. |
| [Row options](compare.html#compare/dark-strip-options) | A compact popover holds the four row limits, icon and click options, and a Settings link. | Switch between [one row without icons](compare.html#compare/dark-strip-noicons) and multiple rows. Check the horizontal resize and hidden-card cue. |
| [Quick strip peek](compare.html#compare/dark-strip-peek) | The fourth item is the same captioned photograph in both samples. Longer content can use up to 270 points. | Expand the photo, compare its actions, then expand a short note. Cards keep their dimensions. |
| [Compact images](compare.html#compare/dark-image-compact-before) | The header and action group remain available at compact density. | Change the density and try the same action on the same image. |
| [Image details](compare.html#compare/dark-image-info) | A centered badge, title and storage explanation sit above the verified fields. Save to File and Done share the available width. Pixel dimensions and print resolution are distinct. | Check format, byte count and dimensions. Print resolution appears only when the file supplies it. |
| [Video preview](compare.html#compare/dark-video-preview-before) | Save and the applicable Transform choices are reachable even with no matching pinned action. | Review a media summary or frame and cancel. Check audio, PDF and file previews as well. |
| [Original in Bin](compare.html#compare/dark-proxy-history-bin) and [deleted original](compare.html#compare/dark-proxy-history-deleted) | Recovery stays in the main view. The metadata line can show the known type and name without repeating the Proxy button. | Check Locate original. A missing file has no live dimensions or readable original bytes. |

The comparison now uses the app’s standard 720 × 560 point History window for images, video, audio, PDF, files and code. List only and Space peek use 520 × 560 points. Earlier samples used taller windows. The initial divider gives the list 45% of the standard window. An existing divider position stays where you put it. Only synthetic tests reset their own window size.

Available media actions use the current verified source. A source change, expired selection, lock or changed preview can invalidate a pending request. Keyboard labels and accessible actions reflect the selected delivery behavior. Copy puts the selection on the clipboard. Paste asks the active application to insert it.

## Settings

At regular size the revised Settings form gives descriptive rows more room and uses a denser layout for keyboard shortcuts. The same Paper Fox background appears behind the controls and is suppressed when stronger contrast or reduced transparency is selected. Embedded controls and compact widths retain their own sizing.

Choose a sidebar section, then a subsection. A normal Settings window uses the larger design size. Compact layouts give long control names more room. Direct links and search take priority over a previously visited subsection.

The original Transform page moved the tabs 16 points when you left Pinned. It also offered New transform twice in Recipes & examples. In the updated design the tabs stay in one place. Pinned puts its explanation and New transform below them. Recipes & examples keeps the button beside the recipe controls. The other panes have one New transform button each.

The Activity sets, Filters and Pinned comparisons all open with Basic selected. The two library examples show All categories. The design history keeps its separate Media, AI and Video demonstrations.

Click a subsection, then use Left and Right Arrow to move between adjacent subsections. Tab takes focus on to the next control. Search accepts plain text and whole-field patterns with `*` and `?`. Searching for “privacy” keeps Security and Permissions available. “Assistant” finds General. “Library” shows Filters and Transforms. With only section matches, use Down and Return to open a section or Tab to move focus to its button.

| Section | Subsections or controls |
|---|---|
| [General](compare.html#compare/dark-settings-general-before) | Setup & files, Startup & icons, Menu & paste, Updates & reset. About CopyFrost is accessible from the heading. |
| [View](compare.html#compare/dark-settings-view-before) | Layout, Row actions, Content, Quick strip, Font & window. The descriptive cards here are distinct from the compact History popover. |
| [Activity sets](compare.html#compare/dark-activities) and [Filters](compare.html#compare/dark-filter-settings) | Preview a set before applying it, inspect matching, and use the saved Custom list. |
| [Transforms](compare.html#compare/dark-settings-transforms-before) | [Pinned](compare.html#compare/dark-transform-pins), Recipes & examples, Terminal & color, App rules, Built-ins. |
| [Capture](compare.html#compare/dark-settings-capture-before) | History & limits, Images, video & audio, Proxies, Ignored apps. |
| [Security](compare.html#compare/dark-settings-security-before) | Recording, Lock & secrets, Expiration, Masks & history. |
| [Keyboard](compare.html#compare/dark-settings-keyboard-before) | Global and numbered shortcuts share a pane. At regular size, History & editor fits its heading and Restore default shortcuts without scrolling. Compact windows keep scrolling available. The keyboard shortcut can peek in List only even when click-to-peek is off. |
| [Permissions](compare.html#compare/dark-settings-permissions-before) | macOS, CopyFrost, App protections. |
| [Debug usage](compare.html#compare/dark-settings-telemetry-before) | Optional local counts with sample charts. Telemetry and sharing remain outside Release. |
| [Logs](compare.html#compare/dark-settings-logs-before) | One heading, the timeline, filters and export actions. |

In Transforms, **Preview in History** opens the menu for the current eligible selection. The app preserves the chosen layout and never applies a transform automatically. The interactive page uses sample content. **Restore defaults** explains that it affects source app rules, built-ins, active recipes and format settings. Cancel leaves the configuration intact. Deleting a recipe removes its saved pin while disabling it preserves the pin.

History and Quick strip share **Select on click**. Return uses the configured delivery mode after you select an item. Clicking can also send the item immediately if enabled. The menu has its own setting. When the menu delivery button is hidden, the choice is **Select on click** there too.

## Details that affect the outcome

- **Original content.** The primary action honors source-app rules. **Copy original** bypasses those rules and keeps the original formats in manual mode. With automatic paste enabled the same command is **Copy without pasting**. Both use the current item and its authorization requirements.
- **Media and text.** A caption remains readable if image decoding fails and the caption is still authorized. File name, image and duration actions require the corresponding verified source. A source change while a menu is open invalidates the action. Ineligible choices do not run on the caption.
- **Filter previews.** A filter row opens the matching History results and clears the previous search. A request that becomes invalid while authentication is pending must close without showing unrelated records. A transform recipe opens its own editor for testing. Opening it does not run code or save changes.
- **Custom lists.** Editing each list remembers its source preset. After a confirmation, **Restore Code**, for example, returns to that preset’s ordering. Choosing **Custom** restores the edited list. Filter and transform selections stay independent.
- **Capture.** Folder watching with no folders and no clipboard source leaves the master unavailable in Settings. The menu takes you to the source choices. A configured source can be paused and resumed without losing the selection.
- **History footer.** The empty state links to Capture. The numbered shortcut opens Keyboard on the first click, including when a search has focus. While you type a search phrase, Space inserts a space and the Peek hint stays hidden. Its space stays reserved so Pin, Delete, More and the numbered shortcut stay under the pointer when focus moves. The selected row’s actions retain the same restrictions as the row menu. Delete requires confirmation. Cancel preserves the selected row. Move selection with the arrows before using Space or Return.
- **Keyboard.** The shortcut editor uses Copy or Paste according to your delivery setting. Keyboard navigation keeps the pending choice visible if the pointer moves. Search for **Open History in** to reach the Layout picker or **Show What’s New after updates** for the update preference.

### Audio details and waveform

The earlier build could show the playback button and duration while leaving the waveform blank. For eligible short 16-bit PCM WAV files, CopyFrost now reads the verified samples in chunks and draws 96 bars from their measured peaks. The two channels of a stereo frame contribute to the same bar. Files with additional chunks or different encoding still use AVFoundation. Opening a preview never starts playback.

Check a silent clip, then a clip with changing volume. The second waveform should follow the recording, and choosing a different item must remove it. In Item details, check the sample rate, channel count and duration separately.

## Evidence boundaries

The photo in the current comparison uses the same 960 × 540 JPEG as the Swift sample. The earlier illustrative PNG remains part of the archived design. The two History alert examples show the folder-access notice first, use a single line of filters and distinguish an advisory from an issue that needs attention.

The browser prototype supplies the design images. On the Swift side, CopyFrostUITestHost displays the app’s production views with synthetic records in an isolated macOS desktop. The test host uses its own app identity and storage. The images establish how these views render for the chosen samples. First-launch consent and installed-app behavior require a separate CopyFrost.app run.

Compare corresponding records, appearance and position. A difference in generated file metadata, native window chrome or sample data is identified in the comparison. A **Design only** entry has no equivalent native image. Real file writes, an existing personal vault, signed permissions and third-party paste recipients are outside the synthetic desktop demonstration.

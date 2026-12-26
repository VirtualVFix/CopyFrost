# Paper Nest in the Swift app

[Open the gallery](../ui/gallery.html) · [Compare design and app](../ui/compare.html) · [Compare both designs](../ui/design-compare.html) · [Verification report](paper-nest-verification.md) · [Accepted scope](paper-nest-plan.md)

This update keeps the native Swift application, macOS 15 minimum and existing History store. The desktop comparison pairs the interactive Paper Nest design with the production views hosted by CopyFrost’s test application on a headless Mac. It also labels states with no exact native capture. The [December 20 comparison](../ui/compare-2026-12-20.html) remains available separately.

## Changes in everyday use

| Area | Behavior | Inspect |
| --- | --- | --- |
| Appearance | Dark uses the original colors. System follows the Mac and uses Paper Nest colors when the Mac is dark. Light and System in light mode share one palette. The Paper Nest Dock icon can follow the app or use a fixed appearance. | [View settings](../ui/compare.html#compare/dark-settings-view-before) |
| History | Pin and unpin with the trailing button. Pinned records stay first without changing their numbered paste slots. Select one line of filters or turn on Wrap filters. The four layout choices are 68 points high. The extra History button for masked rows starts off and can be restored. | [Layout](../ui/compare.html#compare/dark-history-layout) · [Wrapping](../ui/compare.html#compare/dark-list-wrap) · [Item expiration](../ui/compare.html#compare/dark-item-expiration) |
| Space peek | With the side pane off, Space opens and closes one inline preview. The optional click behavior and arrow navigation follow the current selection. Activating Paste on click switches off automatic click expansion. Space still works outside search and editing fields. | [Keyboard](../ui/compare.html#compare/dark-peek-keyboard) · [Click](../ui/compare.html#compare/dark-peek-after) |
| Quick strip | Cards stay 100 × 114 points while the window resizes horizontally. Only occupied rows consume space. A shaded edge, navigation control and partial row indicate additional cards. Scrolling past the first nine never adds more numbers. Editing returns to the chosen view. | [Row options](../ui/compare.html#compare/dark-strip-options) · [Two rows](../ui/compare.html#compare/dark-media-strip-two) · [Last row](../ui/compare.html#compare/dark-strip-four) |
| Status menu | Capture media turns the configured sources on or off together. The underlying choices and watched folders survive. Select History and menu row buttons independently. The Logs pane remains in Settings. | [Menu](../ui/compare.html#compare/dark-media-menu-before) · [Chosen buttons](../ui/compare.html#compare/dark-menu-buttons) |
| Previews | Click the displayed URL to review it. Markdown displays formatted content or its original source. Editable text files have Transform. Image, video, audio, PDF, editor and metadata controls keep their functions together. | [Link](../ui/compare.html#compare/dark-link) · [Markdown](../ui/compare.html#compare/dark-markdown-preview-before) · [TXT](../ui/compare.html#compare/dark-text-file) |
| Proxies | New preferences favor a reference for media with a verified original. Clipboard-only media remains usable. Explicit opt-outs survive. A missing, deleted or trashed original keeps its row unless a cleanup preference says otherwise. Location and availability are separate from delivery. | [Proxies](../ui/compare.html#compare/dark-proxy-history-before) · [Bin](../ui/compare.html#compare/dark-proxy-history-bin) · [Deleted](../ui/compare.html#compare/dark-proxy-history-deleted) |
| Protection | A recording warning does not lock History. Manual masking works without detection. Reveal exposes only the chosen item. Recording masking keeps delivery unavailable even when a row is revealed. A manually marked secret can be moved back to an eligible category. | [Masked menu](../ui/compare.html#compare/dark-menu-masked) · [Reclassification](../ui/compare.html#compare/dark-move-secret) |
| Transform review | The original is above the result for terminal, JSON, text and color. Replace stored item takes a separate decision and does not paste. The editor keeps limits and errors with the sample. | [Terminal](../ui/compare.html#compare/dark-terminal-review-before) · [Text](../ui/compare.html#compare/dark-text-cleanup) · [Replace](../ui/compare.html#compare/dark-replace-item) |
| Settings | Search takes you to the matching control and opens Recipes & options when needed. The comparison shows overlapping positions down to the bottom of long panes. The shorter activity forms keep their own independently scrollable lists. | [Settings search](../ui/compare.html#compare/dark-settings-search) · [Transform settings](../ui/compare.html#compare/dark-settings-transforms-before) |

## New workflows

### Setup and What’s New

The [seven-step guide](../ui/compare.html#compare/dark-setup-0) starts with the activities the user chooses. It suggests filters and transforms, then walks through layout, capture and delivery, privacy, and review. Fresh installs start with saving off. A preview or a skipped guide does not turn on capture. Existing installations retain their choices. During a session the guide can resume its skipped draft. After relaunch, a missing draft starts from current preferences, including existing consent.

Settings, About and What’s New offer a way back to setup. The [six update slides](../ui/compare.html#compare/dark-slide-0) let the user apply individual changes. A failed or cancelled submission leaves its controls available. Locking or masking clears the editable guide surfaces so user-defined names do not remain visible.

### Activity filters and transforms

Basic keeps the usual categories. Code, AI & prompts, Documents, Writing, Data, Design, Video, Audio and Media each offer a starting list. The [activity page](../ui/compare.html#compare/dark-activities) applies both libraries or just one. Editing a list changes its single Custom selection. Re-selecting Custom restores that list. With no saved selection, History keeps the current list. Paused transforms can retain their place without being available to run.

Allow multiple matches starts on. With it off, a record belongs to its best applicable category and All. Ordinary text finds a substring. A pattern with `*` or `?` matches the entire field. For example, `text*` finds `text1` and `text2`, while `text` also finds `2text` and `2 text`. These rules apply in existing search fields and filter conditions. There is no separate wildcard dialog.

The Transform menu gives compatible pins priority and keeps the full library reachable. Built-ins include text cleanup, code and prompt formatting, document and subtitle tools, tables, color formats, image dimensions, media details and saving an approved video frame. Media actions depend on a compatible selection and a readable original.

### Save to File

Choose Save to File from an eligible record, the details view or the File menu. The shortcut is ⇧⌘S. Existing shortcuts that conflict with it are remapped without resetting the rest of the profile. General settings holds the default folder and text preference. The system save panel chooses the destination and representation.

An exported file is independent of History. Expiring or deleting the record does not delete the exported copy. Protected exports require an explicit warning. For file-backed records CopyFrost checks the original at preparation, during copying and at commit. A changed source, cancellation or revoked selection prevents replacement of the existing destination. The gallery captures the [warning for an unprotected copy](../ui/compare.html#compare/dark-export-warning) and keeps the system file browser out of screenshots.

### Clean Up History

When the database reports full storage, new capture pauses. Existing records stay readable. The [cleanup window](../ui/compare.html#compare/dark-cleanup) filters by [date range and type](../ui/compare.html#compare/dark-cleanup-range), age, application, text and filename. Pinned and protected records start excluded. Review shows the exact checked selection, counts and criteria. Protected deletion requires an additional choice. Changes to a candidate, loss of eligibility and partial deletion invalidate the operation. Cleanup does not delete original files.

Freeing space elsewhere can recover capture. The app probes the same database on activation, wake and periodically while full. Success still respects capture consent, deliberate pause and lock. Reducing the History limit during setup requires its own confirmation when records would be removed.

### When a video takes time to load

Video controls and metadata now appear independently of the first frame. Play remains available while macOS decodes the poster. Starting playback cancels pending poster work. Changing records or losing access to an original prevents a delayed image from appearing on a different item. The [slow movie check](paper-nest-verification.md#slow-movie-reproduction) includes a real sample, a delayed first frame and a muted player that advanced and paused.

## Build and verification boundaries

- Release keeps ordinary filter conditions and transform steps. User code editing and testing carry a Debug badge and stay out of Release. The Debug filter code editor evaluates a sample only. It cannot save a program that would run on clipboard contents. Debug telemetry starts off and stays out of Release.
- The [interactive wizard](../ui/activities.html#setup) retains English, German, Japanese, French, Spanish, Simplified Chinese, Korean and Russian. New native work is in English. The design’s language menu covers those eight languages. Translation and validation of the new controls are deferred for the seven non-English wizard locales and the four additional [project languages](language-guide.md#project-languages).
- The current working tree retains the owner’s pending GPL v3 or later notices and the two MIT dependency notices. The bundle check rejects a stale or duplicate CopyFrost license resource.
- The test guest uses synthetic data. Native captures are evidence of the rendered controls and the tested actions. [Signing and device checks](signed-build.md) remain necessary for real helper execution, system grants and vault continuity.

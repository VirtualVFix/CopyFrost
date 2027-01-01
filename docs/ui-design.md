# CopyFrost interface

Use the [design studio](ui/studio.html), [design decisions](ui/studio/updates.md) and [native comparison](ui/compare.html) for the current Swift candidate. The [verification record](engineering/copyfrost-verification.md) lists the build, controls, screenshots and remaining device checks. [Design](design.md) owns platform, security and storage.

The earlier screen inventory and its sketches are in the [archive](archive/ui-design-before-2026-12.md). The sections below keep their old numbers.

## Current implementation

Use [local history](engineering/local-history.md) for the current behavior. Keep the existing layout and native materials. The sketches of earlier versions are in the [archive](archive/ui-design-before-2026-12.md). Authentication always belongs to macOS.

## Current surfaces

This section describes the app as built. Where a numbered section below differs, this section wins. The [studio](ui/studio.html) holds the approved screens.

### History rows and menu
- A masked or protected row shows the lock tile in the duller red of hidden content until Reveal, and in the full red after it. The preview and the Quick strip card do the same.
- Rows show up to two lines of a copy at Comfortable density. Code and data stay on one line. Link rows read as links.
- Ages are short on screen ("2 min ago", "1 hr ago"). VoiceOver reads whole words. A narrow line cuts the age at its end and keeps the app name.
- Rich rows add a third line with the type and size. A thumbnail in a Rich row is 50 by 44 points. VoiceOver reads the line too. A masked, protected, legacy or unreadable record gets neither, and nothing does while records are masked.
- Without a side preview, the chosen open row ends with **More**, which opens the row menu. Masked and protected rows get no such button.
- A color swatch appears in the type tile for open color rows only.
- A masked History row reads "Masked record" under the dots at the two-line densities. Masked and protected rows lay out the same for every type.
- An open proxy or Finder reference row shows the source app and the size of the original. A missing original has one badge that names its state, then the app and age, and no size. A masked, locked or protected row shows none of these, and so does a legacy one.
- The row menu keeps Pin, Go to Folder or Edit, Set expiration and Move to Secrets together. A pinned record's expiration menu says that a pin keeps it past its deadline.

### Filters, search and states
- The filter bar draws the set button, its chips and the scroll arrows. The **All filters** popover closes when History is masked, locked or hidden.
- When the chips overflow, the arrow to earlier filters takes room only once the list is scrolled. Paged back to the start with the pointer on it, it stays, transparent and disabled, until the pointer leaves. The arrow to later filters keeps its place and is disabled at the end. An arrow with nowhere to go passes keyboard focus to the active chip.
- Open menus close when History is masked or locked, because an open menu is its own window and can show app, filter and transform names. Hiding History closes only its own menus.
- Empty, no-match and load-failure states share one layout with a symbol, a title and one action.
- Recording notices sit above the filters. Setup, storage and recording notices share one outlined style. The status menu boxes its notices, and History keeps a flat band.
- A locked panel shows a closed lock, the unlock instructions and **Unlock…**. Only a locked session says that nothing is saved.
- After a skipped setup the reminder reads "Your earlier choices are ready to review."

### Preview and Peek
- Peek shows pictures with their size centered under them. A pinned item does not repeat that it is pinned.
- A plain text file reads like copied text, with no source block. A Markdown file keeps the block in Raw. A file record has no Paste as text, because its text is never delivered from the file.
- A PDF page lies on a soft ground inside a thin frame, with the page controls below it.
- The History preview starts a video under the header. A Peek keeps it at the foot.
- A picture's caption sits right under it. The header keeps its thumbnail when rows show none. A link is titled Web link and stands in a filled box.
- A missing original offers one plain button, **Locate original…**. The line under it names the file with its size and expiry. The CMYK row of the color table says in its tooltip that the value is approximate.
- A protected preview shows a lock and "Protected item", never the mask with its head or tail. A record masked for recording shows one fixed text and offers no Paste until Reveal. Outside Peek it has no action bar either.
- The text editor uses the face the preview reads in, so code stays fixed pitch. In Dark the field is sunk below the window, and keyboard focus draws a ring around it. Its footer offers Save changes, Undo and Cancel.

### Quick strip
- Cards are tiles with a number badge, a pin ring and a text mark on pictures that hold text. The mark says nothing about the text.
- **More** appears on pointer hover and keyboard focus, and stays available to VoiceOver. A masked card has no menu.
- A picture or video card takes the picture form only once its thumbnail is there, and shows its tile and name until then. A color card shows its color.
- Music, video and file cards have their own forms. A card covered for recording shows eight dots.
- A wide strip states a detected recording in a notice above the cards and grows by its height, and its header leaves out "Masked". A narrow strip keeps the header symbol.
- A missing original still offers Peek, which shows its status and **Locate original**. Nothing is read and nothing can be delivered.

### Status menu
The popover holds, in order: the setup, storage and recording notices, **Capture paused** with its own Resume button while capture is paused and nothing is locked, other notices, recent records or one locked callout, Pause, Lock and Settings (Settings and About while locked), **Capture media**, **Mask records** when manual masking is offered, a status line ("CopyFrost" and the state), Open history, What's New, Set Up CopyFrost, About and Quit. A locked callout shows a closed lock and an Unlock or Open History button. While locked, the media and masking rows, Open history and the About command are hidden. While an alert or a file panel is open, only Lock works. It closes the dialog and locks.

### Setup
- Seven steps: Activities, Filters, Transforms, Layout, Capture, Privacy and Review. The step count is in the title bar. The first step has no Back button.
- Next to the choices is a sample History built from fixed made-up records. It reads no store, runs no rule and takes no focus or clicks. VoiceOver hears one label for the whole picture, and hidden names stay hidden.
- **Enlarge** opens the sample in a larger sheet. Capture and Privacy draw their own window. Privacy can test a Mac lock and simulate recording detection.
- Filter rows and the All sheet describe each filter in plain words. Settings keeps the exact rule.
- Review says when saving several activities will replace a Custom list built earlier.
- Turning on images, videos or audio while Capture media is off also turns that switch on.
- VoiceOver hears the current step as selected and an earlier one as "Finished".
- Closing or locking a first run keeps the draft in memory and leaves setup unfinished.

### Settings
The sidebar lists General, View, Activity sets, Filters, Transforms, Capture, Clean Up History, Security, Keyboard, Permissions and Logs. Debug builds with telemetry add Telemetry above Logs.

- Settings and Setup stand on one opaque window surface. The sidebar shows a focus ring for keyboard focus only. Outside a search the open section is its only Tab stop.
- A raised keycap can be changed. A small flat one is fixed.
- General holds Save to File: the default folder with **Choose…** and **Reset**, the default format for text, and the **⇧⌘S** link to Keyboard.
- Capture's list of ignored apps shows one row for each app. An app on the default list has its name even when it is not installed, and another missing app is marked "Not installed". Removing a row removes every identifier of that app, and Permissions counts apps.
- View keeps the row-button **Restore defaults** on the heading line of that table.
- View previews are drawn from the Setup sample records and read no store or file. **Row preview** shows the photo and the movie as History rows without row buttons, with **See Markdown** beside the heading. **Quick strip preview** is a small strip window with its header over sample cards, the one Setup draws. Clicking it enlarges it, and **Open Quick strip** opens the real one.
- Transforms names the repeat shortcut in the built-ins note only while that shortcut works.
- Permissions has Managed by macOS, Managed by CopyFrost and App protections. A watched-folder badge appears only when the folders need attention. An unverified sandbox is labeled "Unverified". Launch at login adds a label only when the login item needs attention.
- Logs filters by source and level with the same segments as the other panes.
- Reset All Settings says that History, pins, existing deadlines, logs and macOS permissions stay unchanged.
- When History opens locked, History size shows no record counts and no receipt, and the limit review authenticates before it lists records.

### Clean Up History and reviews
- One search field, the time period, type chips in History's filter order and the list of matches. **Other** appears after Proxies only when it has something to filter.
- A row shows the day. Its help text and accessibility label keep the exact time. A protected record has the same tile whatever its kind, in the duller red of hidden content.
- A record that cannot be read is titled "Can't read this item" and shows its date and pin only, with no tile, type, app or proxy mark. The summary counts it as "Unreadable item".

### About, help forms and What's New
These windows stand on the same opaque plate as Settings, with a line under the title bar. About shows the mark, product name, version, one-line description, the encryption statement, Website, Source and License, What's New and Acknowledgements, Set Up CopyFrost and Settings, and the license line. Acknowledgements has a tab for each license, and **Done** and Escape close it. These windows and Setup open centered and whole inside the visible part of the screen.

What's New opens as a tour of five slides:

| Slide | Choice | Apply button | Link |
| --- | --- | --- | --- |
| Favorite filters | An activity, whose filters go to the History bar, or the saved Custom list | Use these pins | Filter settings |
| Favorite transforms | An activity, whose transforms are pinned, or the saved Custom list | Use these pins | **Edit pins…** |
| Save any record to a file | Default format for text | Apply format | |
| Choose your view | How History opens | Use this view | **Open History** |
| CopyFrost in Light and Dark | System, Light or Dark | Apply appearance | |

- Beside the choices is a preview of the choice before it is applied: the sample History on the filter, transform and layout slides, a sample Save to File window, or the icon in Light and Dark. A preview can be enlarged.
- The arrows and dots under the slide and the Left and Right keys move between slides. Moving drops a choice that was not applied.
- A choice is saved only when its Apply button is pressed. The **Show after updates** checkbox takes effect at once.
- The tour reads the current settings and never History, files or folders. The sample Save window opens no panel.
- The footer holds **Show after updates**, **Release notes** with the version, **Set Up CopyFrost…** and **Next** or **Done**.
- While History is masked or locked, What's New opens without the tour, as a window with the release notes. An open What's New window closes when History becomes masked or locked.

## 3. Interaction model & smart-paste

History works with the keyboard and with the mouse: open it with ⌥⌘V, then pick an item
with a click and its Copy button, with the arrows and Return, or with ⌘1 to ⌘9. In Quick strip
a click or a plain 1 to 9 is enough. Typing searches, and is never needed to pick something.
Using an item puts it on the system clipboard. If you turn on **Paste into active app**,
CopyFrost also pastes it for you (smart-paste). Separately, **Copy on click** or
**Paste on click** makes one click on a History row enough.

When the user invokes ⌥⌘V and chooses an entry:

1. The app writes that entry's payload back to `NSPasteboard.general`. A
   **subsequent ⌘V will paste the same item**, matching Windows 11 behavior.
2. **Auto-paste** (**Paste into active app** in setup and Settings): off by default. The app
   sends a ⌘V keystroke to the previously focused application. It needs the **Accessibility**
   permission, and macOS asks for it only after the person turns the switch on: right away in
   Settings, after Finish in setup. While the switch is off or the permission is missing, step 1
   still happens, the user presses ⌘V, and every label, icon and hint says Copy. With the switch on
   and no permission the panel also shows "Allow Accessibility to paste".
3. **Format preservation**: when the row is selected with Return, all original
   UTIs are restored to the pasteboard (RTF, HTML, plain text, image). With
   ⌥Return, only `public.utf8-plain-text` is written.
4. **Originating-app focus**: the panel records the previously active app when
   ⌥⌘V is pressed and restores focus to it before posting the synthesized ⌘V.
   Without this, the synthesized ⌘V would land in the panel itself.

## 8. Settings window

The Settings part of Current surfaces lists the sections.

### 8.1 Settings → Capture

The Capture tab has the groups Images, Videos and Audio. **Save copied images** (`captureClipboardImages`) and **Save copied videos** (`captureVideo`) are on by default and need no folder access. **Watch folders for images** (`screenshotAutoCaptureEnabled`) and **Watch folders for videos** (`watchFolderVideos`) are off by default, so launch never probes a TCC-protected folder. Each has its own folder list and grant. The status menu switch **Capture media** turns the chosen sources on or off together and never changes the choices below it. The **Never capture from these apps** section lists ignored apps by name, with the bundle IDs in the tooltip. Apps on the default list have fixed names, other apps show their installed name or the ID with "Not installed". The IDs of one app on the default list make one row. The section has an empty-state hint and an **Add app…** picker, plus the per-row "Never capture from X" menu action. New installs and Reset ignore 1Password, Apple Passwords, Bitwarden, Dashlane, KeePassXC, Keychain Access and LastPass. A stored list stays as it is.

### 8.5 Settings → Permissions

**Status: SHIPPED** (ui-13). The single home for every grant CopyFrost depends on,
grouped by who controls it. A headless `PermissionsViewModel` reads the live probes and
builds the row sets; `PermissionsTab` renders them. The pane carries metadata only (a label,
a status, and a deep-link or a count per row). Detail: [ui-settings-arch](components/ui-settings-arch.md).

| Group | Rows |
|---|---|
| Managed by macOS | Accessibility, Clipboard |
| Managed by CopyFrost | Launch at login, Paste into active app, Save copied images, Save copied videos, Watched folders, Authenticate for protected items, Ignored apps |
| App protections | App Sandbox, History encryption |

**Managed by CopyFrost** rows are bound to the existing settings, so a change flows through the
same persist path. The watched-folder and ignored-apps rows show counts and lead to Capture.
**Managed by macOS** rows show the live status and open System Settings. Accessibility also
offers a request. The clipboard row maps `NSPasteboard.accessBehavior` on macOS 15.4+ and reads
"Managed by macOS 15.4+" below it, never denied. **App protections** rows are read-only. The
encryption row says that some metadata remains readable.

`launchAtLogin` reads the live OS login-item state, not `settings.launchAtLogin`,
so it can't claim a registration the OS doesn't have. Only a new install that has not ended
setup shows its saved choice instead, on by default. The pane writes two
metadata-only activity-log lines (a deep-link open, and a detected grant/revoke on
refresh; the first read is the baseline and logs nothing). The `selectedSection`
deep-link seam is shared so a future permission notice (ui-12) lands here via
`openSettings(to: .permissions)` (ui-15).

### 8.6 Pinned order and source app rules

**Status: SHIPPED** (`Settings/PinnedOrderList.swift`, `Transforms/SourceAppRules.swift`).

The pinned column in Filters and Transforms is where their order changes:

- Drag a row by any part of it except its unpin button. Escape cancels the drag.
- Or select a row and press ↑ or ↓. VoiceOver offers Move up and Move down.
- All stays first among filters. Changes save to the Custom set.

A rule in Transforms > Rules by source app shows the app's installed name. When the app
is not installed it shows the name saved with the rule, and without one the bundle
identifier. Rules sort by that name, ignoring case. One app has one rule. Add rule
accepts any identifier up to 255 bytes without control characters.

---

## 9. Lock & Touch ID reveal

The lock screen uses macOS authentication. A cancelled attempt cannot authorize a later session. Protected text, including a revealed value in the pane or Space peek, has no native selection Copy action. An explicit lock cancels pending operations and stops capture across launches. A cancelled prompt leaves History locked. Both the reveal action and credential restore check the current authentication policy. macOS owns the authentication prompt.

When `requireTouchIDOnOpen` is on, the panel opens locked. A session locked by hand reads "CopyFrost is locked" and adds that nothing is saved.

## 16. User notifications

Notices show in the status menu, as a banner in History and as a badge on the menu bar icon. They carry metadata only. See [notifications](components/notifications-arch.md) for kinds, actions and muting, and [logging](components/logging-arch.md) for Settings → Logs.

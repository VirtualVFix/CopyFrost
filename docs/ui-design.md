# CopyFrost interface and earlier screen inventory

Use the [interactive design](ui/activities.html), [design changes](ui/design-compare.html) and [native comparison](ui/compare.html) for the current Swift candidate. The [verification record](engineering/copyfrost-verification.md) lists the build, controls, screenshots and remaining device checks.

The older [Swift interaction notes](ui/swift-review-notes.md) and [acceptance map](engineering/design-acceptance.md) accompany the original CopyNest name and artwork.

## Earlier screen inventory

This is the UI design spec for CopyNest. It covers the screen inventory, the
interaction / smart-paste model, and ASCII mockups for every surface, with a
**shipped vs. planned** marker on each one.

It is the UI companion to [`design.md`](design.md). That document owns the rest:
platform targeting, security architecture, storage, sync, the technical stack,
and the build/distribution plan. When a UI question touches those areas, the
detail lives there; this doc links to it.

Two sibling documents go further:

- [`docs/ui/ux-design.html`](ui/ux-design.html) is the **rendered** UX demo: every
  surface and variant from this spec, in real pixels with switchable options. Open
  it in a browser. When a mockup here and the HTML disagree, the HTML is newer.
- [`docs/feature-implementation.md`](feature-implementation.md) is the **build
  sheet**: per-feature implementation requirements, the permission each needs on
  macOS 15 / 26, App Store risks, and current status with code locations. It is the
  source of truth for "what is built and what is left".

> All mockups are not-to-scale ASCII sketches. Final visual design (typography,
> spacing, colors, shadow elevations, motion) is deferred to the design phase;
> these are *layout and information-architecture* mockups only.

---

## Current implementation

Use [local history](engineering/local-history.md) for the current behavior. Keep the existing layout and native materials. The remaining mockups are historical where they show cloud UI, a launch wizard, a password field, unavailable actions or guaranteed capture exclusion. Authentication always belongs to macOS.

## Current surfaces

This section describes the app as built. Where a later sketch or note differs, this section wins. The [studio](ui/studio.html) holds the approved screens.

### History rows and menu
- Rows show up to two lines of a copy at Comfortable density. Code and data stay on one line. Link rows read as links.
- Ages are short on screen ("2 min ago", "1 hr ago"). VoiceOver reads whole words.
- Without a side preview, the chosen open row ends with **More**, which opens the row menu. Masked and protected rows get no such button.
- A color swatch appears in the type tile for open color rows only.
- A masked History row reads "Masked record" under the dots at the two-line densities. Masked and protected rows lay out the same for every type.
- An open proxy or Finder reference row shows the source app and the size of the original. A masked, locked or protected row shows neither, and so does a reference that cannot be opened or a legacy one.
- The row menu keeps Pin, Go to Folder or Edit, Set expiration and Move to Secrets together. A pinned record's expiration menu says that a pin keeps it past its deadline.

### Filters, search and states
- The filter bar draws the set button, its chips and the scroll arrows. The **All filters** popover closes when History is masked, locked or hidden.
- When the chips overflow, both arrows keep their place. At an end, the arrow with nowhere to go is transparent and disabled, and passes keyboard focus to the active chip.
- Open menus close when History is masked or locked, because an open menu is its own window and can show app, filter and transform names. Hiding History closes only its own menus.
- Empty, no-match and load-failure states share one layout with a symbol, a title and one action.
- Recording notices sit above the filters. Setup, storage and recording notices share one outlined style.
- A locked panel shows a closed lock, the unlock instructions and **Unlock…**. Only a locked session says that nothing is saved.
- After a skipped setup the reminder reads "Your earlier choices are ready to review."

### Preview and Peek
- Peek shows pictures with their size centered under them. A pinned item does not repeat that it is pinned.
- A protected preview shows a lock and "Protected item", never the mask with its head or tail. A record masked for recording shows one fixed text.
- The text editor uses the face the preview reads in, so code stays fixed pitch. In Dark the field is sunk below the window, and keyboard focus draws a ring around it. Its footer offers Save changes, Undo and Cancel.

### Quick strip
- Cards are tiles with a number badge, a pin ring and a text mark on pictures that hold text. The mark says nothing about the text.
- **More** appears on pointer hover and keyboard focus, and stays available to VoiceOver. A masked card has no menu.
- Music, video and file cards have their own forms. A card covered for recording shows eight dots.
- A wide strip states a detected recording in a notice above the cards and grows by its height. A narrow strip keeps the header symbol.
- A missing original still offers Peek, which shows its status and **Locate original**. Nothing is read and nothing can be delivered.

### Status menu
The popover holds, in order: the setup, storage, recording and other notices, recent records or one locked callout, Pause, Lock and Settings (Settings and About while locked), **Capture media**, **Mask records** when manual masking is offered, a status line ("CopyFrost" and the state), Open history, What's New, Set Up CopyFrost, About and Quit. A locked callout shows a closed lock and an Unlock or Open History button. While locked, the media and masking rows, Open history and the About command are hidden.

### Setup
- Seven steps: Activities, Filters, Transforms, Layout, Capture, Privacy and Review. The step count is in the title bar. The first step has no Back button.
- Next to the choices is a sample History built from fixed made-up records. It reads no store, runs no rule and takes no focus or clicks. VoiceOver hears one label for the whole picture, and hidden names stay hidden.
- **Enlarge** opens the sample in a larger sheet. Capture and Privacy draw their own window. Privacy can test a Mac lock and simulate recording detection.
- Filter rows and the All sheet describe each filter in plain words. Settings keeps the exact rule.
- Review says when saving several activities will replace a Custom list built earlier.
- Turning on images, videos or audio while Capture media is off also turns that switch on.
- Closing or locking a first run keeps the draft in memory and leaves setup unfinished.

### Settings
The sidebar lists General, View, Activity sets, Filters, Transforms, Capture, Clean Up History, Security, Keyboard, Permissions and Logs. Debug builds with telemetry add Telemetry above Logs.

- Settings and Setup stand on one opaque window surface. The sidebar shows a focus ring for keyboard focus only.
- A raised keycap can be changed. A small flat one is fixed.
- General holds Save to File: the default folder with **Choose…** and **Reset**, the default format for text, and the **⇧⌘S** link to Keyboard.
- View keeps the row-button **Restore defaults** on the heading line of that table.
- View previews are drawn from the Setup sample records and read no store or file. **Row preview** shows the photo and the movie as History rows without row buttons, with **See Markdown** beside the heading. **Quick strip preview** is a small strip window with its header over sample cards, the one Setup draws. Clicking it enlarges it, and **Open Quick strip** opens the real one.
- Transforms names the repeat shortcut in the built-ins note only while that shortcut works.
- Permissions has Managed by macOS, Managed by CopyFrost and App protections. A watched-folder badge appears only when the folders need attention. An unverified sandbox is labeled "Unverified". Launch at login adds a label only when the login item needs attention.
- Logs filters by source and level with the same segments as the other panes.
- Reset All Settings says that History, pins, existing deadlines, logs and macOS permissions stay unchanged.
- When History opens locked, History size shows no record counts and no receipt, and the limit review authenticates before it lists records.

### Clean Up History and reviews
- One search field, the time period, type chips in History's filter order and the list of matches. **Other** appears after Proxies only when it has something to filter.
- A row shows the day. Its help text and accessibility label keep the exact time. A protected record has the same red tile whatever its kind.
- A record that cannot be read is titled "Can't read this item" and shows its date and pin only, with no tile, type, app or proxy mark. The summary counts it as "Unreadable item".

### About, help forms and What's New
These windows stand on the same opaque plate as Settings, with a line under the title bar. About shows the mark, product name, version, one-line description, the encryption statement, Website, Source and License, What's New and Acknowledgements, Set Up CopyFrost and Settings, and the license line.

What's New opens as a tour of six slides:

| Slide | Choice | Apply button | Link |
| --- | --- | --- | --- |
| Activity sets | Basic or one or more activities | Use both lists | |
| Your own filters | One filter for the History bar | Pin filter | Filter settings |
| Favorite transforms | One set of pinned transforms, or the saved Custom one | Use these pins | **Edit pins…** |
| Save any record to a file | Default format for text | Apply format | |
| Choose your view | How History opens | Use this view | **Open History** |
| CopyFrost in Light and Dark | System, Light or Dark | Apply appearance | |

- Beside the choices is a preview of the choice before it is applied: the sample History on the filter, transform, activity and layout slides, a sample Save to File window, or the icon in Light and Dark. A preview can be enlarged.
- The arrows and dots under the slide and the Left and Right keys move between slides. Moving drops a choice that was not applied.
- A choice is saved only when its Apply button is pressed. The **Show after updates** checkbox takes effect at once.
- The tour reads the current settings and never History, files or folders. The sample Save window opens no panel.
- The footer holds **Show after updates**, **Release notes** with the version, **Set Up CopyFrost…** and **Next** or **Done**.
- While History is masked or locked, What's New opens without the tour, as a window with the release notes. An open What's New window closes when History becomes masked or locked.

## 1. Status legend

Each surface below is tagged with one of:

- **SHIPPED** — implemented and wired in the v0.1 code.
- **PARTIAL** — present but incomplete (a stub path, a missing data source, or UI without its backing logic).
- **PLANNED** — designed here, not yet built.

`design.md` §0.5 ("Implementation Status") is the authoritative source-of-truth
table; **when this doc and the code disagree, the code wins** and both should be
updated. The status notes here were checked against `Sources/CopyNestUI/` and
`Sources/CopyNestCore/`.

**⌥⌘V is a true system-wide hotkey** (feature-02): `KeyboardShortcuts` drives it
and it's rebindable in Settings ▸ Keyboard. A `SMAppService` login item ships
alongside it (consent-first, default off). Note the global hotkey needs the
signed `.app` bundle; under an unbundled `swift run` it only fires as a menu
key-equivalent.

## 2. Surface inventory

The numbering follows the 15 surfaces in [`ux-design.html`](ui/ux-design.html).
For permissions and full build requirements per row, see
[`feature-implementation.md`](feature-implementation.md).

| # | Surface | Opens via | Status | Source |
|---|---|---|---|---|
| 0 | View settings (preview, density, indicator, inline/strip, paste-on-select) | View tab + panel popover | **SHIPPED** (preview-pane + paste-on-select toggles enable with ui-05) | `Settings/SettingsView.swift`, `Panel/HistoryPanelView.swift` |
| 1 | Menu-bar icon state overlays | (automatic) | **SHIPPED (partial)** (ui-08): idle / capturing pulse / locked wired; sync-busy + update sparkle modeled but never set (feature-12 / ui-10 stubs) | `MenuBar/MenuBarIconState.swift`, `MenuBar/MenuBarController.swift` |
| 1 | Rich popover (recent clips + quick row) | Left-click menu-bar icon | **SHIPPED** (ui-08): replaces the `NSMenu`; right-click keeps a minimal fallback menu | `MenuBar/MenuBarPopoverContent.swift`, `MenuBar/MenuBarController.swift` |
| 2 | History panel — default view | ⌥⌘V | **SHIPPED** | `Panel/HistoryPanelView.swift`, `Panel/PanelWindow.swift`, `Panel/HistoryPanelViewModel.swift`, `Panel/HistoryRowView.swift` |
| 2 | Category pills + filtering | (in panel) | **SHIPPED** | `Components/CategoryPill.swift`, `Panel/HistoryPanelViewModel.swift` |
| 2 | Paste on select (preview off) | Click a row | **SHIPPED** (logic; the toggle enables with ui-05) | `Panel/HistoryPanelViewModel.swift` (`tapAction`) |
| 3 | Fast access: quick numbers 1–9 | (in panel) | **SHIPPED** | `Panel/HistoryRowView.swift`, `Panel/HistoryPanelView.swift` (key monitor) |
| 3 | Fast access: inline actions / quick strip | View setting | **SHIPPED** | `Panel/HistoryRowView.swift`, `Panel/QuickStripView.swift` |
| 4 | Search | Type in the panel | **SHIPPED** | Paged results, separate empty, no-match and retry states. |
| 5 | Preview pane / Space peek | Preview on, or Space on a row | **SHIPPED** (ui-05) | `Panel/DetailPaneView.swift`, `HistoryPanelViewModel` (`togglePeek`, `fullPreview`) |
| 6 | Row action menu | ⌃click / ⌘. | **SHIPPED** (partial, ui-07; Move to Secure surfaces ui-17) | §6.4 |
| 7 | Screen-recording masked mode | (automatic) | **SHIPPED** (feature-04) | `Security/ScreenRecordingDetector.swift` heuristic wired to the mask across rows/strip/pane/peek; SCStream deliberately not used (TCC); Touch ID reveal is feature-05 |
| 8 | Credential masking + inline reveal | (in panel) | **SHIPPED** (feature-05) | `Panel/HistoryRowView.swift` mask + the eye/⌘R reveal gated by `Security/AuthGate.swift` |
| 9 | Lock / Touch-ID-to-open / panic | (automatic, ⌃⌥⌘L) | **SHIPPED** (feature-05) | `Panel/LockView.swift`, `AppDelegate.lockNow` wipes + re-auths; idle timer + panic hotkey |
| 10 | First use | Setup guide and status menu | **SHIPPED** | Saving starts when setup is finished or skipped. The menu has Pause, Resume and the setup reminder. The four-step wizard was removed. |
| 11 | Settings window | Status menu | **SHIPPED** | Eleven sections, see Current surfaces. Clean Up History can remove unpinned records. |
| 11 | Settings: View tab + sidebar nav | ⌘, | **SHIPPED** (ui-01 View tab, ui-09 sidebar) | `NavigationSplitView` sidebar, `Settings/SettingsView.swift` |
| 12 | Paste transforms | Row menu | **SHIPPED** | Built-ins plus Debug-only scripts. |
| 13 | Scrollable update notes | About or launch after version change | **SHIPPED** | `Updates/WhatsNewView.swift` |
| 14 | About and Acknowledgements | About CopyNest | **SHIPPED** | GNU GPL v3 or later and both dependency notices. |
| 15 | User notifications (advisory size-cap skip / permission folder access) | (automatic) + menu rows | **SHIPPED** (ui-12 + feature-15 engine + ui-18 rendering + ui-19 Settings ▸ Logs) | popover + panel banner + fallback menu; `Notifications/UserNoticeView.swift`, `MenuBar/MenuBarPopoverContent.swift`, `Panel/HistoryPanelView.swift`, `CopyNestCore/Notifications/`, `Settings/{LogsViewModel,LogsTab}.swift`; detail `components/notifications-arch.md`, `components/logging-arch.md` |
| — | Screenshot relay (watched folders) | Settings → Capture | **SHIPPED** | `Capture/ScreenshotWatcher.swift`, `Security/FolderAccess.swift`, `Settings/WatchedFoldersList.swift` |
| — | iOS companion | — | **PLANNED** | (no iOS code in repo) |

## 3. Interaction model & smart-paste

CopyNest is keyboard-first: open with ⌥⌘V, move with arrows, act with a single
key. The defining behavior is **smart-paste** — picking an item both updates the
system clipboard and pastes it for you.

When the user invokes ⌥⌘V and chooses an entry:

1. The app writes that entry's payload back to `NSPasteboard.general`. A
   **subsequent ⌘V will paste the same item**, matching Windows 11 behavior.
2. **Auto-paste (Settings toggle, on by default)**: the app **synthesizes a ⌘V
   keystroke** into the previously focused application via `CGEventPost`, so the
   paste happens automatically without the user pressing ⌘V again. Requires the
   **Accessibility runtime permission** (gated by `AXIsProcessTrusted()`; not a
   sandbox entitlement). Onboarding requests it on first launch. If not granted,
   step 1 still happens and the user presses ⌘V manually; the app surfaces a
   non-blocking "Enable one-key paste" hint in the panel footer (only while
   automatic paste is on) and in Settings → General.
3. The "previous active clipboard item" is **preserved as the new top-of-history
   entry**, so the user never loses anything; it becomes the first row in ⌥⌘V
   again.
4. **Format preservation**: when the row is selected with Return, all original
   UTIs are restored to the pasteboard (RTF, HTML, plain text, image). With
   ⌥Return, only `public.utf8-plain-text` is written.
5. **Originating-app focus**: the panel records the previously active app when
   ⌥⌘V is pressed and restores focus to it before posting the synthesized ⌘V.
   Without this, the synthesized ⌘V would land in the panel itself.

The auto-paste keystroke synthesis (`AutoPaster`, `PasteCoordinator`) is
SHIPPED. Format-preservation and "preserve previous clipboard as new top entry"
are part of the target behavior; see `design.md` §0.5 for the current state of
content decryption.

## 4. Mockup conventions

Conventions used in the sketches below:

- `█` = filled accent / selection highlight.
- `░` = secondary surface.
- `•` = bullet / separator dot.
- `␥` = panic hotkey-style glyph (placeholder).

---

## 5. Menu bar

### 5.1 Icon states

**Status: SHIPPED (partial)** (ui-08, `MenuBar/MenuBarIconState.swift` +
`MenuBar/MenuBarController.swift`). The icon is a pure `MenuBarIconState` mapped to
a layered SF Symbol (base `doc.on.clipboard` template glyph + an optional tinted
corner badge). Precedence, highest first: **locked > capturing > permissionNotice >
syncBusy > advisoryNotice > updateAvailable > idle** (locked must show even mid-capture;
capturing is the only real transient today; the two notice badges are planned, ui-12).
The pure `resolve()` + `symbol` mapping is unit-tested; the NSImage composition and the
`button.image` assignment are the impure edge.

Wired today: **idle** (no badge), **capturing** (a ~350 ms transient, 560 ms for the Fox bow, on a real
capture commit: the base swaps to the filled `doc.on.clipboard.fill` glyph plus a
green dot, with a short scale pop on the button so it reads as motion, not a glyph
nobody notices. Driven by an EXPLICIT capture-commit signal: `CaptureCoordinator`'s
`onCapture` hook fires on a fresh insert AND a dedup-bump (re-copying the same thing),
from every path (poll, clipboard image, folder-watch screenshot); `AppDelegate`'s
`handleCaptureCommitted` pulses the icon. This replaced the older "count grew between
feeds" heuristic, which missed folder-watch captures and dedup-bumps. A skipped/dropped
copy does not pulse. Two gates decide whether the pulse fires (ui-14): the master "Animate
menu-bar icon on copy" toggle (General, `captureAnimationEnabled`) and a per-category checklist
under it (`captureAnimationCategories`, every category on by default). The pure
`AppSettings.shouldAnimateCapture(for:)` predicate is the rule (master on AND the captured
category still checked); muting a category, or the master, stops the pulse for those copies
while the count + open panel still refresh. **SECURITY: the pulse is ONE fixed visual for every
category.** The captured category is consumed at the `AppDelegate` gate and never reaches
`MenuBarController` (`pulseCapture()` takes no argument, and `MenuBarIconState.capturing` has no
category input), so a distinct "credential captured" pulse that a shoulder-surfer could read is
structurally impossible: ui-14 changes only WHETHER the pulse fires, never HOW it looks. The
category that drives the gate is the ESCALATED committed type, the same value the stored row gets,
so a re-copied password counts as `.credential`, not `.text`, and the per-category mute is honest
on both the fresh-insert and dedup-bump paths. The filled glyph is the one
deliberate break from the otherwise-stable base, since a corner dot alone was too easy to
miss), **locked** (a gray lock badge from the
fed `isLocked`; fix-10 unified this with the popover's own lock check, one `PopoverLockPolicy`
predicate in `CopyNestCore/Security` that ORs a locked panel VM, a pending re-auth, and
`requireTouchIDOnOpen` itself, so the badge no longer misses the Touch-ID-on-open case; while
"Require Touch ID on open" is enabled, the badge stays lit even through an authenticated
session, since the popover feed itself stays locked by policy), and
**updateAvailable** (ui-10: an indigo sparkle when there are
bundled release notes the user hasn't seen; `updateState(updateAvailable:)` carries
the flag, computed from `UpdateNotesDecision`, and it clears the moment the notes are
viewed). Stub (modeled + mapped, never set true in v1): **syncBusy** (accent rotating
arrow; feature-12 CloudKit is blocked). Pause has no icon badge: it shows in the
popover quick row's Pause/Resume label.

```
Idle:        ┌─────────────────┐
             │ … ⌘ 100% [bat] [CN] │   ← [CN] is the clipboard glyph, template-tinted
             └─────────────────┘

Capturing:   [CN]·   (filled glyph + green dot + scale pop, ~350 ms, 560 ms for the Fox bow, on every committed copy)

Locked:      [CN]L   (gray lock badge; shown whenever isLocked is fed true)

Sync busy:   [CN]↻   (accent rotating arrow; STUB, never set in v1 - feature-12)

Update:      [CN]✦   (indigo sparkle; SHIPPED ui-10 - lit while there are unseen notes)

Advisory:    [CN]!   (amber dot; PLANNED ui-12 - a clip was skipped, e.g. a >10 MB image)
Action:      [CN]!   (red dot; PLANNED ui-12 - a permission is missing, e.g. folder access)
```

### 5.2 Popover

**Status: SHIPPED** (ui-08, `MenuBar/MenuBarPopoverContent.swift` +
`MenuBar/MenuBarController.swift`). **Left-click** the icon opens a rich
**popover** (replacing the old `NSMenu`); **right-click** pops a minimal fallback
menu (Open history · Settings · Quit) for the "just get me out" case. The status
item moved off `statusItem.menu` to a `button.action` with `sendAction(on:
[.leftMouseUp, .rightMouseUp])`, sidestepping the during-menu-tracking action
firing fix-01 removed. The popover is rebuilt from the live `paused`/`isLocked` on
every open, so the quick-row label and lock state are never stale. Unlocked, the quick
row has Pause or Resume, Lock and Settings. Locked, it has Settings and About, and the locked
callout carries **Unlock…** or **Open History…**, which sends `.openHistory` and lands on the
panel's auth prompt. The panel itself still uses ⌥⌘V.

**Security:** the popover lists the most recent clips (clipboard content on a new
on-screen surface), so its backing window is screen-capture-excluded exactly like
the panel, through the one `ScreenCaptureExclusion` choke point (`CopyNestUI`,
fix-22): a hosting-controller `viewWillAppear` override applies it as soon as the
popover's window exists, ahead of the `popoverDidShow` notification that used to be
the only application point (still fires too, as a harmless backstop). Both derive
from `ScreenCapturePolicy.allowsCaptureOfProtectedWindows` (release `.none`, the
only flip is the `#if DEBUG` automation opt-in), never a hard-coded literal. Detail:
[[screen-capture-exclusion-arch]]. Each row's
preview routes through the shared `maskedDisplay` gate (a credential or a live
recording masks to `•` bullets, no new decrypt path); fix-10 made this mask
trustworthy in a popover-only session too: `AppDelegate` calls the detector's
one-shot `probeNow()` right before the popover shows, so a recording is caught
without ever opening the history panel. **Popover parity (feature-17 R7,
2026-07-05 revision):** the popover now renders through the exact same
`maskedDisplay` shim as the panel, fragments included:
`SecretMaskPolicy.renderFragments` derives head/tail from the row's own stored
`mask_head`/`mask_tail` columns, so a partial style shows identically in the
popover and the panel list. This is safe precisely
because fragments are stored row metadata now, not a decrypt result: the
popover stays zero-decrypt at render time either way. Its
zero-decrypt-when-locked posture (below) is untouched: a locked feed fetches
`LIMIT 0` rows via `PopoverLockPolicy`, so there are no columns to render in
the first place, and the recording-masked branch still ignores fragments
entirely (constant 16 bullets, same as the panel). Clicking a row
drives the panel VM's
gated `pasteRow` by id (`.pasteClip(id)` → reload → deliverGated → onPaste →
PasteCoordinator), so a credential demands Touch ID and re-places ConcealedType; a
paste closes the popover. How many rows show is the `menuRecentItemCount` user
setting (General ▸ Menu bar, range 0-25, default 5; 0 hides the list).

**Closed = zero-decrypt (fix-11).** Before this fix, `refreshMenuBarCount` re-fed
decrypted previews into the popover model on every capture whether or not the
popover was open, so closing it hid the view but kept the data. The recent-clips
fetch now also collapses to `LIMIT 0` whenever the popover isn't visible, through
`PopoverLockPolicy.recentFetchLimit(isLocked:popoverVisible:configured:)` (locked
still wins). Visibility comes from `MenuBarController.isPopoverShown` plus a
one-shot `popoverOpening` override the will-show callback passes, since
`popover.isShown` is still false at that instant. `popoverDidClose` also empties
`popoverModel.recentClips` and nils the popover's `contentViewController`,
dropping the retained hosting-view tree; the next open's recent block appears one
async hop after the popover itself, covered by the existing `.hidden` empty-frame
state.

**Locked (fix-10):** the recent-clips block honors the same lock model as the
panel, through one pure predicate, `PopoverLockPolicy.isLocked` in
`CopyNestCore/Security`: locked whenever the panel VM is locked, a re-auth is
pending (`mustAuthenticateOnOpen`), or `requireTouchIDOnOpen` is on (that last
term is the raw setting, not a per-session flag, since `openPanel` re-locks on
every open while it's set). While it holds, `refreshMenuBarCount` collapses the
recent-clips fetch to `LIMIT 0`, zero preview decrypts, not masked-and-hidden
ones, and the block renders ONE locked placeholder row ("Locked, open history to
unlock") instead of the clip list; tapping it sends `.openHistory`, the same
route "Open history…" uses. This distinguishes a locked popover from "no clips
yet," which still hides the block entirely. Click-to-paste on a real row checks
the identical predicate: while locked, `pasteClip` never builds an unlocked VM,
it opens the real panel (where the auth gate applies) instead of pasting. A
freshly built panel view model is seeded locked whenever either auth setting is
on, so no caller can ever reach a born-unlocked VM. This also fixed the
menu-bar badge (§5.1), which previously ignored `requireTouchIDOnOpen`.

**Count is live:** the status line at the bottom is fed by the metadata-only
`HistoryQuery.count(now:)` (carries `notExpiredCondition`, no decrypt) on launch,
after every capture, and on popover-open. While locked, paused, masked, full or in
unfinished setup the line names that state instead of the count.

**Capture media** turns the chosen image, video and audio sources on or off together and
keeps every choice below it. The row is hidden while locked. The popover never writes the
setting itself; the change goes through `AppDelegate`'s settings path.

```
┌────────────────────────────────────────┐
│  notices (setup, storage, recording)   │
│  [icon] most recent clip…              │  ← click a row to use it
│  [icon] previous clip…                 │  ← masked if credential / recording
│  ────────────────────────────────────  │
│  [Pause]     [Lock]     [Settings]     │
│  Capture media                    (●)  │
│  Mask records                     (○)  │  ← only with manual masking
│  ────────────────────────────────────  │
│  CopyFrost · 25 items     On this Mac  │
│  Open history…                         │
│  What's New                            │
│  Set Up CopyFrost…                     │
│  About CopyFrost                       │
│  Quit CopyFrost                        │
└────────────────────────────────────────┘
```

**Locked** (fix-10): the recent records collapse to one callout with a closed lock, "History is
locked" or "Menu previews locked", a short explanation and an **Unlock…** or **Open History…**
button. No previews and no rows. The quick row then holds Settings and About. The media and
masking rows and Open history are hidden.

---

## 6. The ⌥⌘V panel

Floating borderless `NSPanel`, ~520 × 560 pt, opens centered above the active
app, follows the active screen on multi-monitor setups. Vibrancy material behind
translucent surfaces.

### 6.1 Default view

**Status: SHIPPED** (`Panel/*`). The panel renders the search header, category
pills, a scrollable row list, and the contextual footer.

**Reality:** text rows show a decrypted, length-capped preview snippet; image rows
show a decoded thumbnail (≤96 pt, loaded lazily and cached, decrypted through the same
mask + expiry gates as text); a credential/redacted/recording-masked row shows blocks.
The TTL countdown renders from the stored expiry.

```
┌──────────────────────────────────────────────────────────┐
│  [search]  Search history…                       ⌥⌘V X   │  ← header, focus on open
├──────────────────────────────────────────────────────────┤
│  All  ·  Text  ·  Links  ·  Images  ·  Code  ·  Secrets  │  ← category pills
├──────────────────────────────────────────────────────────┤
│ [T]  "Hey team. Pushed the fix for the rate-limiter…"    │  ← SELECTED (background tint)
│      Slack          ·  2m ago           ·  324 B  ·  ↩ │
├──────────────────────────────────────────────────────────┤
│ [L]  https://github.com/virtualvfix/CopyNest/pull/42     │
│      Firefox        ·  4m ago           ·  48 B          │
├──────────────────────────────────────────────────────────┤
│ [I]  ┌──────┐                                            │
│      │░░░░░░│  IMG_2841.png · 1024 × 768 · 412 KB        │
│      │░░░░░░│  Screenshot     ·  11m ago                 │
│      └──────┘                                            │
├──────────────────────────────────────────────────────────┤
│ [S]  ••••••••••••••••                                    │
│      1Password      ·  18m ago  ·  324 B  ·  ⏱ 42s      │
├──────────────────────────────────────────────────────────┤
│ [pin] [C]  `git rebase -i HEAD~5`                        │
│            Terminal       ·  1d ago       ·  pinned      │
├──────────────────────────────────────────────────────────┤
│ [#]  #FF6B35                                             │
│      Figma          ·  2d ago           ·  swatch        │
└──────────────────────────────────────────────────────────┘
│  ↩ paste  ·  ⌥↩ paste as text  ·  ⌘P pin  ·  ⌫ delete    │  ← footer, contextual help
│                              25 items · 1.2 MB · Synced  │
└──────────────────────────────────────────────────────────┘
```

**Notes on the row design:**
- Left column: type tag. `[T]` text, `[L]` link, `[I]` image, `[S]` secret/credential, `[C]` code, `[#]` color, `[F]` file.
- Pinned items get an extra `[pin]` tag before the type tag.
- Second line shows source app name, age and, when the item has one, the TTL countdown. Age is keyed on `last_seen_at`, not first capture (fix-16 C): re-copying a live row bumps it, so it reads "now" and sorts back to the top. The detail pane's "Captured" field (§6.3) stays the first-copy time. Ages are short on screen ("sec", "min", "hr", "day") with whole words for VoiceOver.
- The selected row is marked by a faint accent background tint, not a left-edge bar.
- The credential row shows **only metadata** by default. To reveal: focus the row and press `⌘R` → Touch ID sheet → contents shown until panel closes. Any hide of the panel (Esc, the global hotkey, or a click-away) or a lock wipes the revealed value; the one exception is a click-away while the Touch ID/password prompt itself is in flight (fix-09), which is suppressed so the sheet taking key doesn't read as a click-away and cancel the reveal. Revealing another row re-masks this one, only one secret is ever shown at a time. Pressing the eye (show or hide) also moves the selection to that row, immediately on press, so the row the auth sheet is about is the highlighted one. **Hide's wipe is broader than just the reveal (fix-11):** the shared `wipeTransientContent()` also drops the open detail body, the peek, the search needle, and the thumbnail cache, and cancels any in-flight detail/search/reveal load so a late decrypt can't land into a hidden panel. It deliberately keeps the row list itself, which holds only mask-gated preview strings, so a hide doesn't blank the list on every reopen; a lock is the structural wipe for the rows, and the idle-lock timer is the backstop that turns a hidden-and-forgotten panel into a locked one.
- **Secret display (feature-17, 2026-07-05 revision: fragments as stored metadata; fix-25, 2026-07-22, removed the real-size disclosure).** The masked bullets default to 16 (not the old effective 8), for every masked-shape row (credential, redacted, or PII-adjacent secret) across the list, strip, and popover (the preview shows the words "Protected item" and no bullets); the old fixed 28-glyph cap is gone. One opt-in disclosure lives in Settings ▸ Security ▸ "Secret display" (§8.2): a mask-style picker (hide all, default; show tail `•••••••••••••456`; show head `1234••••••••••••`; show both ends `1234••••••••3456`). The partial-style head/tail fragments come from plaintext metadata columns (`mask_head`, `mask_tail`) written at CAPTURE time, from the plaintext already in hand, not from a display-time decrypt. A short-secret guard (at least 4 characters stay masked, at most half ever visible) is enforced when those columns are written and re-checked defensively when they render. The rendered run is ALWAYS the constant 16 minus the visible fragment width, on every surface, for every style, locked or recording or not; a secret's real character count is metadata the app stores and reads internally (`char_count` still feeds the render guard) but fix-25 removed every path that displayed it, including the old detail-pane "N characters" caption. Every surface (list, strip, detail, and the popover) renders identically through the one shared shim, fragments included: there is no fragment-free carve-out left anywhere (§5.2). While screen recording, every masked row renders the constant 16 bullets regardless of style. This is identification, not reveal: the auth-gated `⌘R` full reveal above is unchanged.
- **Unreadable row (fix-21).** A row whose stored ciphertext fails to decrypt (sealed under a
  foreign key, tampered, or structurally corrupt) renders inline as a neutral caption, "Can't
  read this item," in place of the preview -- across the list, the quick strip, and the
  menu-bar popover's last-clip line. This is a fourth row state distinct from normal, masked,
  and recording-masked: **listed**, because dropping it from the panel entirely would hide the
  failure, exactly what this state exists to surface; **never masked**, because bullets assert
  "this is a secret," which a plain broken row is not, and the masked UI affords a reveal that
  cannot work; **never blank**, because that reads identically to a genuinely empty copy. Paste
  on an unreadable row is already a no-op (nothing new); pin and delete keep working, since
  both are metadata operations that never touch ciphertext. The row's other metadata (type,
  source app, age, formats) stays visible and honest -- only the content is unreadable. The
  detail pane, for now, still shows an empty body rather than its own caption (an accepted
  residual; a dedicated treatment is later UI polish). Detail: [[storage-arch]].
- Image rows show an inline decoded thumbnail (aspect-fit, ≤96 pt) in place of the
  preview text, loaded lazily off the encrypted payload and cached (NSCache) so scrolling
  doesn't re-decrypt; the detail pane shows the full image (with the image's name above it).
  The quick-strip cells show the SAME gated thumbnail (via the shared `thumbnail(for:)`). A
  masked/recording-hidden image shows blocks, never a thumbnail. (EXIF stripping is a follow-up,
  not done in v1.)
- Image/file clips carry a display name with extension (`HistoryRow.fileName`): a watched-folder
  screenshot keeps its real filename; a clipboard image with no name gets a synthesized
  "Image.png" from its best image UTI. It shows in the detail-pane header, the row/strip thumbnail
  fallback, and the menu-bar popover's last-clip line (which now shows ONE type icon + the name,
  not a duplicate photo glyph). Plaintext metadata, never clipboard content.
- Times are dimmed (`.tertiary`) so the preview text stays the focus.
- **Type indicator** has three modes (`Settings.TypeIndicator`): `chip` (icon), `bar` (color
  capsule), and `none` (a plain list with no icon and no color bar; the pin still shows).
- The selected/hovered row reveals the **inline action cluster** (ui-03): **Move to Secure**
  (shield) · Paste · Pin · Delete. Move to Secure reclassifies the row to a secret in
  place (§6.4). On a row that's already secret, the leading slot is the reveal eye instead
  of the shield, never both. fix-09 fixed the two into the same slot so the control no
  longer jumps position as a row's secret shape changes (it used to render the eye first
  and the shield third, after Paste and Pin).

The **category pills** (All / Text / Links / Images / Code / Secrets) are
**SHIPPED** and wired to filtering: tapping a pill sets `activeFilter` on the
view model and triggers `refilter()` to narrow rows by `PrimaryType`
(`Components/CategoryPill.swift`).

### 6.2 Search-active state

**Status: PARTIAL.** Typing updates `searchText` and (debounced) re-filters.
Search is **substring only**, matching the source app name (SQL `LIKE`) and the
decrypted in-memory preview snippet (view-model filter, feature-01) — so short
content matches, but only what fits the preview. FTS5 over full decrypted
content + OCR text is PLANNED (feature-03; see `design.md` §0.5).

```
┌──────────────────────────────────────────────────────────┐
│  [search]  rate-limit|                            ⌥⌘V X  │  ← user typing, cursor at |
├──────────────────────────────────────────────────────────┤
│  All (3)  ·  Text (2)  ·  Code (1)                       │  ← live counts
├──────────────────────────────────────────────────────────┤
│ [T]  "pushed the fix for the **rate-limit**er retry…"    │  ← match highlighted **bold**
│      Slack          ·  2m ago                            │
├──────────────────────────────────────────────────────────┤
│ [C]  `RATE_LIMIT_PER_MIN = 60`                           │
│      VS Code        ·  3h ago                            │
├──────────────────────────────────────────────────────────┤
│ [T]  "ratelimiter.go: drop the leaky-bucket, use…"       │
│      VS Code        ·  1d ago                            │
└──────────────────────────────────────────────────────────┘
│  ↩ paste  ·  ⌘F clear search  ·  ⎋ close panel           │
└──────────────────────────────────────────────────────────┘
```

Target behavior: search is **substring + token + fuzzy**, running against FTS5
over decrypted text + OCR'd image text + source app name + tags, subsecond on
5000 items.

### 6.3 Preview pane (peek)

**Status: SHIPPED** (ui-05). See Current surfaces for what Peek shows. The sketch below is
an early layout.

Press **Space** on any row to expand a preview without leaving the panel:

```
┌──────────────────────────────────────────────────────────┐
│  [search]  Search history…                       ⌥⌘V X   │
├──────────────────────────────────────────────────────────┤
│ [T]  "Hey team. Pushed the fix for the rate-limiter…"    │
├──────────────────────────────────────────────────────────┤
│  ┌────────────────────────────────────────────────────┐  │
│  │  Hey team. Pushed the fix for the rate-limiter     │  │
│  │  retry storm. PR is up:                            │  │
│  │  https://github.com/virtualvfix/CopyNest/pull/42   │  │
│  │  Reviews welcome before EOD.                       │  │
│  │                                                    │  │
│  │  Maxim                                             │  │
│  │                                                    │  │
│  │  ─────                                             │  │
│  │  324 bytes · UTF-8 plain text + RTF                │  │
│  │  Source: Slack (com.tinyspeck.slackmacgap)         │  │
│  │  Captured: 2026-05-16 14:32:08                     │  │
│  │  TTL: 7 days (default)                             │  │
│  └────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────┘
│  ↩ paste  ·  ⌥↩ paste as text  ·  Space close preview    │
└──────────────────────────────────────────────────────────┘
```

### 6.4 Row action menu (right-click / ⌃click / `⌘.`)

**Status: SHIPPED (partial)** as of ui-07. The ⌃click / right-click `.contextMenu`
and the ⌘. key binding both open the menu (one shared `RowMenuModel`, so the two
surfaces can't drift). Wired entries: Paste, Paste as plain text, Copy without
pasting, Pin/Unpin, Set expiration (a preset or Custom, counted from now), Open
URL (link rows only, http/https only), Never capture from this app, Show details,
Delete. All paste/copy entries route through the feature-05 gated funnel, so a
credential still demands Touch ID. **Pending entries are hidden, not disabled**
(macOS menus reserve disabled for "not applicable now"): Add tag, Edit before paste,
and Save to file land with their owning plans. Paste with transform is shipped
(feature-06); its submenu shows only when at least one transform is enabled and the
row is not a secret. **Move to Secure** is shipped: the engine is feature-14, the
surfaces are ui-17. It reclassifies the row to the Secrets category in place, so the
row keeps its position, the content masks, and it keeps its original expiry (fix-09):
it no longer gets cut down to the 60-second credential-category default the moment it's
secured. The move is one-way (escalate-only) and the entry is offered only on rows that
are not already secret; it sits after Set expiration in the Pin section. ui-17 also adds an
inline `checkmark.shield` button to the row-action cluster (Secure · Paste · Pin · Delete),
with the same non-secret gate, and a Secrets-filter follow: securing a row while a specific
category is filtered switches the active filter to Secrets so the just-secured row
stays on screen, while All and Secrets are left alone (no-op escalations never move the
filter). The row interactions folded into ui-02/ui-03/infra-02 remain shipped (body
tap, inline cluster, the key monitor); both surfaces reuse the one
`HistoryPanelViewModel.moveToSecure` intent.

```
                          ┌──────────────────────────────────┐
                          │  Paste                       ↩   │
                          │  Paste as plain text         ⌥↩   │
                          │  Copy to clipboard (don't paste)  │
                          │  ─────────────────────────────── │
                          │  Pin                         ⌘P   │
                          │  Add tag…                         │
                          │  Set TTL…                         │
                          │  Move to Secure                   │
                          │  ─────────────────────────────── │
                          │  Edit before paste…          ⌘E   │
                          │  Save to file…                    │
                          │  Open URL                    ⌘↩   │
                          │  ─────────────────────────────── │
                          │  Never capture from "Slack"       │
                          │  Show details                     │
                          │  ─────────────────────────────── │
                          │  Delete from history         ⌫    │
                          └──────────────────────────────────┘
```

### 6.5 Screen-recording masked mode

**Status: SHIPPED** (feature-04). `ScreenRecordingDetector`'s heuristic
`isRecording` flag is bound to the panel view model's `isMaskedForRecording`, so
rows, strip cells, the preview pane, and the peek all mask and the
`MaskedRecordingBanner` shows while a recording is detected. The detector reads
`CGWindowList` owner names only by design (no `SCStream`/`CGDisplayStream`, which
would trip the Screen Recording TCC prompt; see `feature-implementation.md` for the
known heuristic blind spots). The Touch-ID per-item re-reveal shipped separately in
feature-05 (the eye affordance / ⌘R), and the recording mask deliberately beats a
reveal, so a revealed credential re-masks the instant a recording starts. fix-11
made this a memory fact, not just a render one: the flip to masked clears the
already-revealed plaintext and cancels an in-flight reveal, and any reveal that
begins while a recording is active is refused before it decrypts, so the secret
cannot resurface the instant the recording stops.

When `SCStream`/`CGDisplayStream` is detected as active, the panel switches to
masked mode automatically:

```
┌──────────────────────────────────────────────────────────┐
│  [search]  Search history…                       ⌥⌘V X   │
├──────────────────────────────────────────────────────────┤
│  Screen recording detected.                   [Privacy]  │
├──────────────────────────────────────────────────────────┤
│ [T]  •••••••••••••••••••••••••••••••••• (text · 324 B)  │
│      Slack          ·  2m ago                            │
├──────────────────────────────────────────────────────────┤
│ [L]  •••••••••••••••••••••••••• (link)                  │
│      Firefox        ·  4m ago                            │
├──────────────────────────────────────────────────────────┤
│ [I]  ┌──────┐                                            │
│      │ •••• │  Hidden while recording                    │
│      └──────┘  Screenshot   ·  11m ago                   │
└──────────────────────────────────────────────────────────┘
│  Press Touch ID to reveal an item                        │
└──────────────────────────────────────────────────────────┘
```

This is independent of `NSWindow.sharingType = .none` (which **is** shipped on
the panel). The panel itself does not appear in the recording, but if the user
deliberately shares their screen and brings the panel up, masked mode protects
them from accidentally leaking history.

---

## 7. Onboarding flow

**Status: REMOVED (superseded by ui-15).** The four-screen launch walkthrough
(`Onboarding/OnboardingView.swift`, `OnboardingViewModel`, `OnboardingStep`) was
deleted in ui-15. It was dead UI (never wired onto the launch path) and its model
was exactly the launch-time, permission-demanding flow ui-15 exists to replace.

A new install saves nothing until setup is finished or skipped. The item on the clipboard at that time is skipped. An older install that had saving off, or never chose, starts Paused. When the OS requires a decision, the notice links to permission guidance without sampling the clipboard. The screens below record the retired flow.

### 7.1 Screen 1: Welcome

```
┌──────────────────────────────────────────────────────────┐
│                                                          │
│                      [CN]                                │
│                                                          │
│             Welcome to CopyNest                          │
│                                                          │
│   A private clipboard history for your Mac.              │
│   Press ⌥⌘V anywhere to open it.                         │
│                                                          │
│   • Encrypted on disk with a key only your Mac holds     │
│   • Credentials are masked or skipped automatically      │
│   • Syncs end-to-end encrypted to iPhone and iPad        │
│                                                          │
│                                                          │
│                              ┌───────────────┐           │
│                              │   Continue →  │           │
│                              └───────────────┘           │
│                                                          │
│                   Step 1 of 4 · ● ○ ○ ○                  │
└──────────────────────────────────────────────────────────┘
```

### 7.2 Screen 2: Pasteboard Permission (mandatory)

```
┌──────────────────────────────────────────────────────────┐
│                                                          │
│                      [CN]+OK                             │
│                                                          │
│         Allow CopyNest to read your clipboard            │
│                                                          │
│   macOS will ask for permission to read the clipboard.   │
│   This is the only way a clipboard manager can work.     │
│                                                          │
│   Choose **Always Allow** in the prompt that             │
│   appears next.                                          │
│                                                          │
│   CopyNest does not read the clipboard unless you        │
│   copy something. The OS enforces this.                  │
│                                                          │
│                              ┌───────────────┐           │
│                              │ Show prompt → │           │
│                              └───────────────┘           │
│                                                          │
│                   Step 2 of 4 · ● ● ○ ○                  │
└──────────────────────────────────────────────────────────┘
```

After "Show prompt", macOS itself draws the system alert. On dismissal the app
reads `accessBehavior` and either continues or shows an "Always Allow required,
try again" re-prompt screen.

### 7.3 Screen 3: Accessibility / One-Key Paste (recommended)

```
┌──────────────────────────────────────────────────────────┐
│                                                          │
│                  [keyboard] [bolt]                       │
│                                                          │
│         Enable one-key paste                             │
│         (recommended)                                    │
│                                                          │
│   Pick an item from CopyNest and it pastes into the     │
│   active app, matching Windows ⊞-V behavior.            │
│                                                          │
│   Requires the **Accessibility** permission in System    │
│   Settings, because it sends a ⌘V keystroke to the app   │
│   you were just typing in.                               │
│                                                          │
│   That keystroke is the only thing it uses.              │
│                                                          │
│              ┌───────────────┐ ┌───────────────┐         │
│              │ Skip for now  │ │  Open System… │         │
│              └───────────────┘ └───────────────┘         │
│                                                          │
│                   Step 3 of 4 · ● ● ● ○                  │
└──────────────────────────────────────────────────────────┘
```

"Open System…" triggers `NSWorkspace.shared.open(URL("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"))`
*after* a `AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt: true])`
call so the user only sees one redirect.

"Skip for now" is plain text styled, not a button. The **primary CTA stays "Open
System…"** to follow the on-by-default decision. A skipped onboarding shows a
one-time hint in the panel footer the next time it opens: "Enable one-key paste
in Settings".

### 7.4 Screen 4: iCloud Sync (recommended, fully skippable)

```
┌──────────────────────────────────────────────────────────┐
│                                                          │
│                  [cloud] [lock]                          │
│                                                          │
│           Sync to iPhone, iPad, and other Macs           │
│                                                          │
│   End-to-end encrypted through your iCloud account.      │
│   The contents are unreadable to CopyNest, to Apple,     │
│   and to anyone but you.                                 │
│                                                          │
│   A sync passphrase is set next, which never leaves      │
│   your device unwrapped.                                 │
│                                                          │
│              ┌───────────────┐ ┌───────────────┐         │
│              │ Not now       │ │  Set up Sync  │         │
│              └───────────────┘ └───────────────┘         │
│                                                          │
│                   Step 4 of 4 · ● ● ● ●                  │
└──────────────────────────────────────────────────────────┘
```

---

## 8. Settings window

**Status: SHIPPED** (`Settings/SettingsView.swift`, sidebar nav as of ui-09).
A sidebar `NavigationSplitView` (~720 pt wide, non-resizable): a left list of
sections drives a detail pane that renders the matching section's grouped `Form`.
The selected section persists across opens via `@AppStorage` (key
`SettingsSection.selectionDefaultsKey` = `"settings.selectedSection"`, exposed as
one constant so the ui-13 deep-link helper writes the same string), defaulting to
General. Built on a pure `SettingsSection` enum (the testable seam); the section
bodies reuse the structs the old `TabView` used.

The current sections are listed under Current surfaces. Older Sync selections resolve to General. Permission notices can open the corresponding pane. The original sketches below retain the previous options for reference.

The General section also holds the capture-animation controls (ui-14): the master "Animate
menu-bar icon on copy" toggle and, under it, a "Pulse for these categories" checklist (one
Toggle per `PrimaryType`, every category on by default). The whole checklist greys out when the
master is off (`CaptureAnimationCategoryList.controlsEnabled`), but the checked state still reads
set membership directly so the user's choices stay visible while greyed. Muting a category only
stops the icon pulse for that kind; the clip is still captured, counted, and shown. The pulse
itself looks identical for every category (see §5.1) - the checklist chooses which categories
pulse, never how the pulse looks. See [[ui-settings-arch]] for the predicate and the capture-hook
seam.

```
┌──────────────────────────────────────────────────────────┐
│  Gen.  Cap.  Sec.  Sync  Keys  Appr.  About              │
├──────────────────────────────────────────────────────────┤
│                                                          │
│   General                                                │
│                                                          │
│   ☑  Launch CopyNest at login                            │
│   ☑  Show menu-bar icon                                  │
│   ☑  Start panel in search-focused mode                  │
│                                                          │
│   ─────────────────────────────────────────              │
│                                                          │
│   When I pick an item:                                   │
│   ●  Auto-paste into the active app                      │
│   ○  Copy to clipboard, I'll press ⌘V                    │
│                                                          │
│   Auto-paste requires the Accessibility permission.      │
│      Status: Granted    [ Open System Settings… ]        │
│                                                          │
│   ─────────────────────────────────────────              │
│                                                          │
│   Default category for unrecognized copies:              │
│   [ Text  ▾ ]                                            │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

### 8.1 Settings → Capture

```
┌──────────────────────────────────────────────────────────┐
│   Capture                                                │
│                                                          │
│   History size:                                          │
│   ├─●──────────────────────────────────┤  25 items       │
│   25                                  5000               │
│   Pinned items don't count toward this limit.            │
│                                                          │
│   Maximum image size:  [ 10 ▾ ] MB                       │
│   Larger images will be skipped with a brief notice.     │
│                                                          │
│   Auto-capture screenshots saved to disk         (●)     │
│   Watches your screenshot folder; also in the menu bar.  │
│                                                          │
│   ─────────────────────────────────────────              │
│                                                          │
│   Never capture from these apps:                         │
│   ┌────────────────────────────────────────┐             │
│   │  1Password                           ⊖ │             │
│   │  Bitwarden                           ⊖ │             │
│   │  Loom (screen recorder)              ⊖ │             │
│   └────────────────────────────────────────┘             │
│   [ + Add app… ]                                         │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

The Capture tab has the groups Images, Videos and Audio. **Save copied images** (`captureClipboardImages`) and **Save copied videos** (`captureVideo`) are on by default and need no folder access. **Watch folders for images** (`screenshotAutoCaptureEnabled`) and **Watch folders for videos** (`watchFolderVideos`) are off by default, so launch never probes a TCC-protected folder. Each has its own folder list and grant. The menu-bar switch **Capture media** (§5.2) turns the chosen sources on or off together and never changes the choices below it. The **Never capture from these apps** section lists ignored bundle IDs (friendly names when the app is installed) with an empty-state hint and an **Add app…** picker, plus the per-row "Never capture from X" menu action.

### 8.2 Settings → Security

```
┌──────────────────────────────────────────────────────────┐
│   Security                                               │
│                                                          │
│   Auto-lock after:  [ 5 minutes ▾ ]   idle               │
│                                                          │
│   ☑  Require Touch ID to open the panel                  │
│   ☑  Require Touch ID to reveal credential rows          │
│   ☑  Mask history while screen recording is active       │
│                                                          │
│   Panic hotkey:  [ ⌃⌥⌘L ]   [ Change… ]                  │
│   Instantly wipes in-memory contents and re-locks.       │
│                                                          │
│   ─────────────────────────────────────────              │
│                                                          │
│   Secret display:                                        │
│   Secret mask style: [ Hide all      ▾ ]                 │
│     Hide all    ••••••••••••••••                         │
│     Show tail   ••••••••••••• 456                        │
│     Show head   1234 ••••••••••••                        │
│     Show ends   1234 •••••••• 3456                       │
│                                                          │
│   ─────────────────────────────────────────              │
│                                                          │
│   Per-category retention (TTL):                          │
│                                                          │
│   Text          [ 7 days   ▾ ]                           │
│   Links         [ 30 days  ▾ ]                           │
│   Images        [ 24 hours ▾ ]                           │
│   Code          [ 7 days   ▾ ]                           │
│   Credentials   [ 60 sec   ▾ ]      (masked in list)     │
│   Colors        [ Forever  ▾ ]                           │
│                                                          │
│   [ Rotate encryption key… ]   [ Wipe all history… ]     │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

> The Touch-ID toggles and "Mask history while recording" render here but are
> **not yet enforced** by the panel (see §6.5 and §9).

**Secret display (feature-17, shipped, 2026-07-05 revision; fix-25, 2026-07-22,
removed the real-size toggle shown in earlier revisions of this mockup).** The
style picker's four rows are STATIC samples built from one hard-coded 16-digit
literal, but they run the exact same pipeline a real captured secret would:
`SecretMaskPolicy.storedFragments` (the capture-time write policy) into
`renderFragments` (the display-time derive) into `secretMaskSpec` (the
bullet-count math), so the preview can never drift from what a masked row will
actually show. The picker never decrypts or displays a real clip; the literal
only stands in for plaintext that at capture time would have already been in
hand. The default is hide-all (CLAUDE.md §6 concealed-by-default); an older
settings blob decodes to the same default, and an unrecognized future style
value degrades to hide-all rather than resetting the rest of the settings blob.

### 8.3 Settings → Sync (retired sketch)

```
┌──────────────────────────────────────────────────────────┐
│   iCloud Sync                                            │
│                                                          │
│   ●  Sync is ON                                          │
│                                                          │
│   This Mac:        MacBook Pro 16″ (you, primary)        │
│   Other devices:   iPhone 17 Pro          (5 min ago)    │
│                    iPad Air M4            (yesterday)    │
│                                                          │
│   [ Add another device… ]    [ Remove a device… ]        │
│                                                          │
│   ─────────────────────────────────────────              │
│                                                          │
│   Categories to sync:                                    │
│   ☑  Text   ☑  Links   ☑  Images                         │
│   ☑  Code   ☐  Credentials   ☑  Colors                   │
│                                                          │
│   ─────────────────────────────────────────              │
│                                                          │
│   Sync passphrase:  •••••••••••••   [ Change… ]          │
│   Last sync: 12 seconds ago                              │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

> The Sync tab's toggle and category checkboxes are wired, but `CloudSyncService`
> is a no-op placeholder — flipping them sets flags without moving data yet.

### 8.4 Settings → Keyboard

```
┌──────────────────────────────────────────────────────────┐
│   Keyboard                                               │
│                                                          │
│   Open history panel       [ ⌥⌘V ]    [ Record new… ]    │
│   Lock now (panic)         [ ⌃⌥⌘L ]   [ Record new… ]    │
│   Pause capture            [ —    ]   [ Record new… ]    │
│   Toggle plain-text mode   [ ⌥⌘T ]    [ Record new… ]    │
│                                                          │
│   ─────────────────────────────────────────              │
│                                                          │
│   In the panel:                                          │
│   ↩         Paste selected item                          │
│   ⌥↩        Paste as plain text                          │
│   Space     Show preview                                 │
│   ⌘P        Pin / unpin                                  │
│   ⌫         Delete                                       │
│   ⌘R        Reveal credential                            │
│   ⌘F        Focus search                                 │
│   ⌘1-9      Paste Nth item                               │
│   ⎋         Close panel                                  │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

> The Keyboard tab is a **read-only reference** today. The "Record new…"
> rebinding controls and the system-wide shortcut registration are PLANNED
> (`KeyboardShortcuts` is declared but unused). Several in-panel actions in the
> list (Space preview, ⌘P pin, ⌫ delete, ⌘R reveal) are not yet wired — see §6.

### 8.5 Settings → Permissions

**Status: SHIPPED** (ui-13). The single home for every grant CopyFrost depends on,
grouped by who controls it. A headless `PermissionsViewModel` reads the live probes and
builds the row sets; `PermissionsTab` renders them. The pane carries metadata only (a label,
a status, and a deep-link or a count per row). Detail: [[ui-settings-arch]].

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
so it can't claim a registration the OS doesn't have. The pane writes two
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

**Implemented.** The lock screen uses macOS authentication. A cancelled attempt cannot authorize a later session. Protected text, including a revealed value in the pane or Space peek, has no native selection Copy action. An explicit lock cancels pending operations and stops capture across launches. A cancelled prompt leaves history locked. Both the reveal action and credential restore check the current authentication policy. The sketches below show the intended interaction. macOS owns the authentication prompt.

When `requireTouchIDOnOpen` is on, the panel opens locked. A session locked by hand reads
"CopyFrost is locked" and adds that nothing is saved.

```
┌──────────────────────────────────────────────────────────┐
│                         [lock]                           │
│                      Unlock history                      │
│     Use Touch ID or your Mac password to unlock history. │
│                        [ Unlock… ]                       │
└──────────────────────────────────────────────────────────┘
```

Inline reveal for a single credential row (panel itself stays unlocked):

```
┌──────────────────────────────────────────────────────────┐
│ [S]  ••••••••••••••••                                    │
│      1Password      ·  18m ago  ·  ⏱ 42s                │
│      ┌────────────────────────────────────────────────┐  │
│      │  Touch ID to reveal this item                  │  │
│      │  [ Cancel ]                        [ Reveal ]  │  │
│      └────────────────────────────────────────────────┘  │
├──────────────────────────────────────────────────────────┤
```

---

## 10. iOS companion (sketch)

**Status: PLANNED.** No iOS code exists in the repo; the only targets are
`CopyNestApp`, `CopyNestCore`, `CopyNestUI` (all AppKit/SwiftUI).

iPhone, portrait, share-sheet-style modal launched from the keyboard extension
or from the app icon:

```
┌────────────────────────┐
│ ▔▔▔▔▔                  │   ← handle
│                        │
│  CopyNest              │
│  ──────────────        │
│  Search…               │
│  ──────────────        │
│  [T] "Hey team. pus…"  │
│  ──────────────        │
│  [L] github.com/…/42   │
│  ──────────────        │
│  [I] ░░ IMG_2841.png  │
│  ──────────────        │
│  [S] ••• (credential)  │
│      expires 42 s      │
│  ──────────────        │
│  [pin] [C] `git reb…`  │
│  ──────────────        │
│                        │
│  Synced                │
│                        │
│  [ Paste into app ]    │
└────────────────────────┘
```

Selecting a row writes it to `UIPasteboard.general` and dismisses the sheet —
the focused field in the underlying app then accepts a normal long-press paste.
iOS does not allow synthesized paste keystrokes.

---

## 11. View settings (cross-cutting, ux-design.html #0)

**Status: SHIPPED** (ui-01 foundation; consumers in ui-03/ui-04/ui-06). The View
tab and the panel popover render the same shared `ViewSettingsControls`, both
write `AppSettings`, and the open panel re-renders live. The preview-pane and
paste-on-select toggles stay disabled until ui-05 makes preview-off reachable.

Five controls, surfaced both as a new **View** tab in Settings and as a light
popover pulled from the panel itself. Both write the same `AppSettings` state and
the open panel re-renders live, no relaunch.

```
┌──────────────────────────────────────────────────────────┐
│   View                                                   │
│                                                          │
│   Preview pane          [ On  ·  master-detail   ▾ ]     │
│   Row density           [ Comfortable            ▾ ]     │
│   Type indicator        [ Icon chip              ▾ ]     │
│   ☑  Inline row actions     Show Paste · Pin · Delete    │
│   ☐  Quick-strip mode       Open as a compact clip bar   │
│   ☐  Paste on select        (disabled while preview on)  │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

New `AppSettings` fields: `previewPaneEnabled` (default true), `rowDensity`
(`compact`/`comfortable`/`rich`, default comfortable), `typeIndicator`
(`chip`/`bar`/`none`, default chip), `inlineActions` (default true), `quickStripMode`
(default false), `pasteOnSelect` (default false). The "Animate menu-bar icon on copy"
toggle (`captureAnimationEnabled`, default true) and its per-category checklist
(`captureAnimationCategories`, every category on by default; ui-14) live in **General**, not
here, since they're a menu-bar behavior, not a panel-view option.

**Paste on select** is DISABLED in the UI while the preview pane is on (and inert even if a
saved blob has it true): a body click can't both paste and drive a master-detail preview, so
`tapAction()` selects in that combination.

**Paste on select**: with the preview pane off and this on, a click on the row body
pastes the item and closes the panel. Pin and Delete inline buttons stay exceptions;
the inline Paste button also pastes and closes. While the preview pane is on, a
click only selects. See [`feature-implementation.md`](feature-implementation.md) §7.

## 12. Fast access & quick numbers (ux-design.html #3)

**Status: SHIPPED** (ui-02 quick numbers, ui-03 inline actions, ui-06 quick
strip). Quick-number badges sit on the first nine rows; the panel key monitor
binds ⌘1-9 always and bare 1-9 when search is empty; the quick strip opens as a
horizontal 9-cell bar and ⌥⌘V expands it to the full panel.

```
┌──────────────────────────────────────────────────────────┐
│  [search]  Search history…                       ⌥⌘V X   │
├──────────────────────────────────────────────────────────┤
│ 1  [T]  "Hey team. Pushed the fix for the rate-limiter…" │  ← 1–9 index on first nine rows
│ 2  [L]  github.com/virtualvfix/CopyNest/pull/42          │
│ 3  [C]  `git rebase -i HEAD~5`                           │
└──────────────────────────────────────────────────────────┘
│  ↩ paste · ⌘1-9 paste Nth                    ⌘. more     │
└──────────────────────────────────────────────────────────┘
```

A local key monitor (while the panel is key) binds ⌘1–9, and bare 1–9 when search
is empty, to paste that row. The **quick-strip** alternative opens an ultra-compact
horizontal bar of the last N clips; ⌥⌘V again expands to the full panel.

## 13. Paste transform (ux-design.html #12)

**Built-in actions are available.** Only Debug supports developer scripts. Failed conversions cancel delivery. The earlier script authoring concepts below are outside this build.

```
   Original (in editor)          Clipboard (from console)        After transform
   ┌────────────────────┐        ┌────────────────────┐        ┌────────────────────┐
   │ const x = run();   │   →    │ const  x  =  run();│   →    │ const x = run();   │
   │   return x + 1;    │        │     return  x + 1; │        │   return x + 1;    │
   └────────────────────┘        └────────────────────┘        └────────────────────┘
```

Triggered from a `Transform ▾` button in the preview pane, an inline wand on the
selected row, the `⌥⌘↩` hotkey, or a "Paste with transform" row-menu item. Scripts
run in JavaScriptCore in-process, with no file, network, or process access, so
**no new permission** is needed and nothing leaves the sandbox. A rule can
auto-apply by source app (the Claude-console rule). History always keeps the
**original**; a transform only changes what gets pasted. Credential and concealed
items are skipped. Build detail and the App Store note (guideline 2.5.2) are in
[`feature-implementation.md`](feature-implementation.md) §8.

## 14. Update notes (ux-design.html #13)

**Status: SHIPPED (window form; ui-10).** After an update the user sees what changed:
new features first, then fixes. On launch the app compares a stored `lastSeenVersion`
(its own `UpdateNotesStore`, key `ai.copynest.lastSeenVersion.v1`) to
`CFBundleShortVersionString`; if it advanced and the auto-popup is on, the notes show
once. A pure `UpdateNotesDecision` answers "auto-show?" / "badge?" / "store silently?",
and a fresh install (`lastSeenVersion == nil`) is NOT greeted with a changelog (it just
records the marker). Notes ship in the CopyNestCore bundle (`release-notes.json`, read
via an injectable `ReleaseNotesLoader`). The window (form A) is reused as both the launch
auto-popup and the menu's What's New target; the in-popover card (B) and the panel banner
(C) are deferred.

```
┌──────────────────────────────────────────────────────────┐
│  ✦  What's New          Version 0.3 · June 2026           │
│                                                          │
│  New features                                            │
│   ✦  Paste transform   Clean a clip before it pastes.    │
│   ↩  Paste on select   Click to paste when preview off.  │
│   ⚡  Quick-strip mode  Compact last-clips bar.           │
│                                                          │
│  Fixes & improvements                                    │
│   ✓  Screenshot relay no longer double-captures.         │
│   ✓  Lower idle CPU while polling the pasteboard.        │
│                                                          │
│  ☐ Never show update notes again         [ Continue ]    │
└──────────────────────────────────────────────────────────┘
```

Three forms were specced: a window (A, **shipped** as both the auto-popup and the
menu-triggered surface), a popover under the menu-bar icon (B, deferred), and a slim
dismissible panel banner (C, deferred). The `showUpdateNotesOnLaunch` setting (General ▸
Updates) plus the "Never show update notes again" checkbox suppress only the auto-popup:
the **What's New** popover entry and the indigo sparkle badge stay until the current notes
are viewed, so the notes are never lost (viewing writes `lastSeenVersion = current` on
show). The window shows only bundled release-note strings, no clipboard content, so it
needs no screen-capture exclusion. Notes ship in the app bundle, so there is no fetch and
no new permission.

## 15. About (ux-design.html #14)

**Status: SHIPPED (ui-11).** `AppDelegate.showAbout` builds a custom SwiftUI About
window (`CopyNestUI/About/AboutView.swift`) instead of `orderFrontStandardAboutPanel`.
It mirrors the What's New window (a retained `NSWindow`, `.regular` while up) with its own
`aboutCloseObserver`.

```
┌────────────────────────────────────┐
│               [mark]               │
│              CopyFrost             │
│       Version 0.3 (build 42)       │
│ Private clipboard history for your │
│                Mac.                │
│  Saved content is encrypted on ... │
│  [ Website ] [ Source ] [ License ]│
│    What's New · Acknowledgements   │
│ [ Set Up CopyFrost… ] [ Settings… ]│
│ © 2026 CopyFrost · GNU GPL v3 or later │
└────────────────────────────────────┘
```

Buttons link out to the site and source (`NSWorkspace.open` on the `AboutLinks`
constants, still placeholders pending the real public repo/site), and into the
License + Acknowledgements reader and What's New (§14). The mockup's "Check for
Updates…" button is intentionally dropped: there is no network/Sparkle updater, so a
button faking one would be dishonest; **What's New** carries the changelog need
instead. An
**Acknowledgements** window (`AcknowledgementsView`) lists the app's own GNU GPL v3 or later first,
then the SPM dependencies (GRDB, KeyboardShortcuts, both MIT), and shows each full
license text scrollably. The texts ride `Bundle.module` on CopyNestCore (`.process`
resources), read through an injectable `LicenseTextLoader`; a real-bundle canary test
proves all three ship (the license guarantee).

## 16. User notifications (ux-design.html #15)

**Status: SHIPPED.** The notice surfaces are SHIPPED (ui-12 forms, feature-15 engine,
ui-18 cross-surface rendering), the activity-log store is SHIPPED (feature-16), and the
Settings ▸ Logs Timeline that reads it is SHIPPED (ui-19, the single `app_log` table). In-app notices that tell the user when CopyNest skipped
something or needs a decision, without ever showing clipboard content. Two kinds, one
visual language (the What's New card from §14). An **advisory** is informational and
suppressible; a **permission** notice is action-required and never suppressible. The
chosen forms are the **popover** (a card under the menu-bar icon) and the **panel
banner** (a slim bar at the top of the history panel); the window form explored in
`gallery.html` is dropped. Both kinds also surface as a menu-bar icon badge and a menu
row, so a notice is always reachable.

**Advisory: the 10 MB image skip.** This is the notification design.md §4 already
promised for oversized images. When `CaptureCoordinator` skips an image over
`maxImageBytes` (10 MB; the `.oversizedImage` `SkipReason`), or `ScreenshotWatcher`
drops an oversized watched screenshot, the notice posts. It carries metadata only
(byte size + source app), never the image.

```
┌──────────────────────────────────────────────┐
│  ⚠  Screenshot not saved                      │
│     Over the 10 MB capture limit              │
│                                              │
│  An image from Shottr was over the 10 MB      │
│  capture limit and wasn't saved. Raise it in  │
│  Settings ▸ Capture.                          │
│                                              │
│  ☐ Don't show this again          [ Got it ]  │
└──────────────────────────────────────────────┘
Panel banner:  ⚠ Screenshot not saved — over the 10 MB cap   Details  ✕
```

**Permission: watched-folder access lost.** The screenshot relay watches user-granted
folders via security-scoped bookmarks. When a bookmark goes stale or access is denied,
`ScreenshotWatcher` today swallows the failure in an empty `catch` ("the UI surfaces the
failure", but nothing does). This notice is that surface. No **Don't show this again**:
muting it would silently disable a feature the user turned on.

```
┌──────────────────────────────────────────────┐
│  📁  Folder access needed                     │
│      Screenshot relay paused                  │
│                                              │
│  CopyNest can't read ~/Pictures/Screenshots,  │
│  so new screenshots there aren't captured.    │
│                                              │
│  [ Later ]        Stop watching  Grant Access…│
└──────────────────────────────────────────────┘
Panel banner:  📁 Grant access to Screenshots to resume capture   Grant…  Stop watching
```

**Advisory: some settings were reset (fix-17).** Settings decode is per-field tolerant,
not whole-blob-or-default: a corrupt or unreadable saved blob degrades only the fields
that actually fail, and if any of those are security-relevant (an auth gate, a category
TTL, the deny list, notice suppression), this notice fires once at launch. A
cosmetic-only fallback (row density, say) stays silent: no notice, no log line.

```
┌──────────────────────────────────────────────┐
│  ↺  Some settings were reset                  │
│                                                │
│  CopyNest couldn't read part of your saved    │
│  settings and reset those to safe defaults.   │
│  Check Settings to confirm your preferences.  │
│                                                │
│  ☐ Don't show this again          [ Later ]   │
└──────────────────────────────────────────────┘
```

Unlike the two permission kinds, this one IS suppressible: muting "some settings were
reset" only silences the one-time nudge to check Settings, it doesn't hide a denied
capability. Decode/report detail: [[settings-arch]].

**Advisory: oversized text skip (fix-19).** The non-image twin of the 10 MB image skip
above. A copy can advertise several non-image representations at once (plain text, HTML,
RTF); capture keeps whatever fits `maxInlineTextBytes` and drops an oversized sibling on
its own, so a fitting plain text next to a huge inline-data-URI HTML still captures. This
notice fires only when NOTHING at all fits (no fitting image either -- when an image
representation is in play, the image advisory above wins instead). Metadata only (byte
cap + source app), never the text.

```
┌──────────────────────────────────────────────┐
│  ⚠  Copy not saved                            │
│     Over the 4 MB capture limit               │
│                                              │
│  A copy from Notes was over the 4 MB capture  │
│  limit and wasn't saved. Raise it in          │
│  Settings ▸ Capture.                          │
│                                              │
│  ☐ Don't show this again          [ Got it ]  │
└──────────────────────────────────────────────┘
Panel banner:  ⚠ Copy not saved — over the 4 MB cap   Details  ✕
```

Unlike the image advisory, there is no "Disable capture" action: there is no
text-capture toggle to turn off, so Raise limit and Don't show again are the only
affirmative moves. Detail: [[notifications-arch]], [[capture-arch]].

**Advisory: some history items can't be decrypted (fix-21).** A read that fails to open (sealed
under a foreign key, tampered, or structurally corrupt) is signaled once per broken item per
app session, coalesced into a single running count -- one growing number, not a card per row.
No affirmative remedy is offered: repair/re-key flows for a broken row don't exist yet. The
row itself lists inline as "Can't read this item" (§6.1) rather than disappearing.

```
┌──────────────────────────────────────────────┐
│  🔒  3 items can't be read                    │
│                                                │
│  Some history items could not be decrypted.   │
│  They may have been saved under a different   │
│  encryption key.                              │
│                                                │
│  ☐ Don't show this again          [ Later ]   │
└──────────────────────────────────────────────┘
Panel banner:  🔒 3 items can't be read   Details  ✕
```

**Advisory, never suppressible: history encryption downgraded (fix-21).** Posted at most once
per launch when the master key had to fall back from the Secure Enclave to software wrapping
(a signing/entitlement gap, not a user action). Advisory SEVERITY -- it must not outrank a real
permission notice on the menu-bar badge -- but the ONE exception to "advisory means mutable":
there is no "Don't show this again" checkbox here at all, because a standing downgrade of the
at-rest key protection is exactly what that control should not be able to bury. `swift test`
and `make run` never show this card (the permanent Secure Enclave key always reports the
fallback shape there); it is provable only from a release-configured build.

```
┌──────────────────────────────────────────────┐
│  🔓  History encryption downgraded            │
│                                                │
│  CopyNest could not use this Mac's Secure     │
│  Enclave to protect your clipboard history    │
│  and fell back to software encryption. Verify │
│  the app is signed and installed normally to  │
│  restore hardware protection.                 │
│                                                │
│                                    [ Later ]   │
└──────────────────────────────────────────────┘
Panel banner:  🔓 History encryption downgraded   Details  ✕
```

Detail: [[notifications-arch]], [[security-arch]].

**Suppression and the invariant.** Advisory "Don't show this again" writes the notice's
kind into `AppSettings.suppressedNotices: Set<NoticeKind>`; a General-tab "Show all
notifications again" reset clears it. **Only `isSuppressible` kinds may enter the set**: a
permission kind is guard-rejected, so a missing-access prompt can never be silenced into
a broken feature, and (fix-21) `secureEnclaveFallback` is guard-rejected the same way despite
being advisory SEVERITY -- `isSuppressible` is a per-kind override, not a pure function of
severity, so a standing security downgrade can share the badge precedence of an ordinary
advisory while staying just as impossible to mute as a permission notice. A pure `NoticeDecision` answers "present this kind?" and sets the badge
precedence (permission outranks advisory), mirroring `UpdateNotesDecision`. A live
`@MainActor NoticeCenter` holds the state the menu bar, popover, and banner observe.
Notices carry metadata only, so they need no screen-capture exclusion. Re-granting folder
access reuses the existing bookmark flow (`FolderAccess.presentPicker()`); no new
permission, no network, nothing logged with content. Full build detail:
`feature-implementation.md` §10 and `docs/plan/ui-12-user-notifications-detailed.md`.

**Rebuild (engine + rendering + log store + logs view all shipped: feature-15 engine,
ui-18 rendering, feature-16 store, ui-19 Settings ▸ Logs).** ui-12 shipped the two-kind
system above with the action buttons hardcoded per kind in the view. feature-15 rebuilt the
Core engine and the model (the action-as-data model, the four-state lifecycle, the three
slices, and the Active-only badge described below); ui-18 shipped the cross-surface
rendering; feature-16 shipped the metadata-only store; ui-19 shipped the Settings ▸ Logs
Timeline that reads it. Engine detail: [[notifications-arch]]; store + Logs-view detail:
[[logging-arch]]. Spec: the owner's notes "Notification rebuild".

- **Actions as data (feature-15 engine, ui-18 rendering, shipped).** Each kind declares its
  actions (`id`, title, role) on the model (`UserNotice.actions`); adding a kind = a
  title/message + an action list, no model switch in a view. ui-18 deleted the per-kind
  switch in `NoticeActionButtons` for one `ForEach(notice.actions)` loop styled by a pure
  `noticeActionStyle(for:)` role map, so a permission kind renders no "Don't show again"
  button automatically (the data omits it).
- **Same actions everywhere, truncated (ui-18, shipped).** The action buttons render in
  the menu row and the history banner too, not just the popover; on a compact surface the
  labels truncate (`Stop watching Screensh…`) with the full label in a `.help` tooltip,
  never dropped or wrapped.
- **Click opens, "Later" snoozes, ✕ closes (engine: feature-15; rendering: ui-18; both
  shipped).** The lifecycle is in the engine: **"Later"** (`snooze`) clears the icon badge
  but keeps the notice in the menu and history (it stops nagging the icon without hiding);
  **✕** (`dismiss`) removes it from the menu and history but keeps it in the popover inbox
  this session; both re-trigger to Active when their trigger fires again; "Don't show again"
  stays the advisory-only `suppress`. The icon badge derives from the Active slice only; the
  menu and history show Active + Snoozed; the popover holds the inbox. ui-18 wired the click
  that opens a notice without dismissing it (the `.opened` transition, fired by
  `NoticeCenter.noteOpened`), the per-notice dispatch (so two listed notices act on their own
  folder/state), and the inbox UI. What the click opens splits by surface (fix-08): from the
  **history-panel banner** it now shows the notice card in a local popover anchored to the
  banner (it rides the panel's child window, so the floating panel stays put), and the panel's
  open callback only logs the open; from the **fallback-menu row** or the **menu-bar icon
  popover** the click still opens the menu-bar popover focused on the notice. Every gesture
  fires the metadata-only `onLog` event the log store (feature-16) will record.
- **Settings ▸ Logs (ui-19, shipped; layout: Timeline).** A new Settings section,
  last in the sidebar: a newest-first **Timeline** of the important app actions and
  notices, backed by the metadata-only `LogStore` (feature-16, the single `app_log`
  table). App rows are one line (timestamp, level badge, category, message): captures
  and pastes (`Copied 4 bytes from VS Code · text`, `Detected new screenshot
  image.png in ~/Desktop`), expiries, security events, behavior-changing settings,
  and startup with version. A notice row groups one notice's transitions by
  `LogEntry.noticeID` and stays interactive: the same action buttons as the live
  notification, with the action already taken disabled (a check + a spelled-out
  past-tense label + its time) and a four-state lifecycle pill (Active / Snoozed /
  Closed / Resolved) read from the newest recorded transition. A still-live
  Active/Snoozed notice's button still dispatches the LIVE notice; a reconstructed
  historical notice never dispatches. Filters by level (Info/Warning/Error, plus
  Debug in DEBUG builds) and source (notice/app), search, Clear all (confirm), and
  Export… (NSSavePanel, metadata JSON). The level filter can't drop below the build
  floor. A footer build chip (`DEBUG`/`RELEASE`) + retention line read
  `LogRetentionPolicy.current`: DEBUG keeps more and logs every level (~2,000 / 90
  days); RELEASE keeps less and floors at Info (~500 / 30 days). It holds no clipboard
  content (a capture line names only the source, type, size, and filenames, never the
  payload) and the export is metadata only, so it needs no screen-capture exclusion.
  View detail: [[logging-arch]]. Visual: `ux-design.html` §16; all three layout
  options in `gallery.html` (`#logs`).

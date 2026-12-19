# CopyNest Swift implementation notes

Updated 19 December 2026. The owner approved this design for Swift implementation. These decisions are acceptance criteria. The [interactive page](gallery.html#swift-review/latest) uses synthetic clips. It does not write files, request macOS permissions, register system shortcuts, send telemetry or change the real clipboard.

Use the [change list](gallery.html#swift-review/changes) and [native comparison](gallery.html#swift-review/compare) with these notes. Newer owner choices here supersede older mockup values. Keep Swift on the main lineage, macOS 15 compatibility, GPL-3.0-or-later for original work and the existing MIT notices. The Terminal sample is user-supplied prose. Its mention of another branch has no architectural significance.

## Current decisions

| Area | Requested behavior | Check in the design |
|---|---|---|
| History size | Default **15 unpinned records**. The slider covers **10–256** in single steps. The number field accepts **5–5,000**. Keep the actual saved number outside the slider range. Preview the removal count, require Apply, preserve pins and do nothing destructive on cancel. | [Capture](gallery.html#swift-review/settings-capture) and [5,000 example](gallery.html#swift-review/legacy) |
| Menu | The recent-item limit is independent of History, with a maximum of 15. Pinning moves the row into the top group. Unpinning returns it to regular order. Show the same fixed-position pin and other relevant actions as History. Avoid an extra leading pin. | [Pin or unpin item 4](gallery.html#swift-review/menu-pinned) |
| Paste | Configure Menu and History independently. With a Paste button, a row click selects. In Paste on click mode, the row delivers and the duplicate Paste button disappears. Pin, edit, reveal and drag gestures must not paste. Keep the copy-only fallback when auto-paste is unavailable. | [View settings](gallery.html#swift-review/settings-view) |
| After pasting | Optional promotion of the used item below the leading pins and renewal of its stored lifetime. Use the first free unpinned slot. Hold all pin positions, including separated pins. Do not refresh for preview, cancellation, failure or copy-only delivery. | [Before](gallery.html#swift-review/paste-refresh) and [after](gallery.html#swift-review/pasted) |
| Numbers | Only clips bound to shortcuts 1–9 show a number. Show the digit alone on the clip. Match the same item in Menu, History and Quick strip, even after filtering or scrolling. Preserve pinned numbers unless the owner explicitly reorders. Include a rebinding UI, conflict detection and reset. | [Numbered paste](gallery.html#swift-review/bind-key) |
| Reordering | Drag the whole row or card. Remove dedicated handles and their space. Mark the insertion position, scroll near the edge, cancel with Esc and prevent a paste after dropping. Drag data must never include clip content. | [History](gallery.html#swift-review/history) and [Quick strip](gallery.html#swift-review/strip) |
| Window | Allow resizing History from its edges and corners. Resize the preview along the entire shared one-pixel border, with no center grip or extra gutter. Remember geometry and offer reset. | [Resize](gallery.html#swift-review/resize) |
| Space peek | With the side pane off, Space toggles a preview below the selected row. In History → View options or Settings → View, enable **Space peek** for click expansion with **Paste button** selected. Clicking the same row collapses it. Clicking another row transfers the preview. Only one opens. Esc collapses it, and search retains Space while typing. Masking and authentication still apply. | [Keyboard](gallery.html#swift-review/peek) and [one click](gallery.html#swift-review/peek-click) |
| Quick strip | Choose one row or a two-, three- or four-row limit. Scroll sideways in one row and vertically in wrapped layouts. No persistent scrollbar. Fade and show a chevron only on overflowing edges. Allow type icons to be hidden independently of shortcut numbers, media previews, Pin and Reveal. | [No icons](gallery.html#swift-review/strip-text), [two](gallery.html#swift-review/strip-multi), [three](gallery.html#swift-review/strip-three) and [four rows](gallery.html#swift-review/strip-four) |
| Expiration | All categories, including Secrets, share **Expiration by type** in Security. New secrets default to **10 minutes**. All no-expiry choices read **Never**. Support custom minutes, hours, days, weeks and calendar months. Existing deadlines survive preference changes. Pinned items do not expire while pinned. | [Expiration by type](gallery.html#swift-review/expiration) and [custom duration](gallery.html#swift-review/custom-time) |
| Time labels | Show one whole unit at a time, for example “left 1 day”, “left 2 hours”, “left 5 min”, “left 2 min” or “left 39 sec”. Never show a less-than placeholder. Use gray, yellow, orange and red as expiry approaches. | [Countdown](gallery.html#swift-review/countdown) |
| Automatic locking | **Auto-lock after** defaults to **Never**. Provide a separate switch to lock when the Mac screen locks. Inactivity, screen lock, explicit lock, capture pause and recording detection are independent. | [Lock settings](gallery.html#swift-review/lock-settings) |
| Secret reveals | Ask once, on the first successful reveal after launch or lock. Allow **Every reveal** instead. Never persist the grant or infer it from cancellation, denial or a different protected action. Only the chosen item becomes visible. Lock or quit clears the grant. | [Reveal settings](gallery.html#swift-review/reveal-settings) and [two-secret test](gallery.html#swift-review/reveal) |
| Correct a secret | Expose Move out of Secrets, especially for manually marked clips. Remember the original compatible category and origin. Authenticate changes, preserve pin and deadline, and explain automatic and legacy detections separately. | [Move a secret](gallery.html#swift-review/move-secret) |
| Settings | Restore all defaults with an impact preview. Preserve history, pins, existing expirations and OS permissions. Do not silently prune an oversized history. | [Reset](gallery.html#swift-review/reset-all) |

## Recording, notices and menus

1. Default to requesting exclusion of all CopyNest windows, menus, popovers and sheets from compatible recorders. Keep the local UI interactive. A visible warning in Menu and History must survive detection. Do not claim that exclusion works with every recorder.
2. Manual masking starts on even without detection, including external-camera scenarios. Put **Mask records** directly below **Image capture**. Keep it accessible when switched off. When masking is unavailable, omit the switch.
3. Combined mode requests exclusion and starts masking on each detection. Keep recording warnings distinct from masking status. Detection alone must never lock, pause or dismiss the app.
4. Use the same icon-only eye control in masked History, preview, menu and Quick strip, with a helpful tooltip and accessibility label. Suppress content, thumbnails, syntax, media playback, identifying metadata and accessible payloads until explicit reveal. Hide the previous item when selection changes.
5. For several unresolved issues, show one summary with the leading issue and count. Review all in a single sheet. Group duplicates, update both surfaces on resolution and keep a separate recording warning. Preserve the Logs timeline, severity, state, actions, filters, privacy redaction and non-suppressible warnings.

See [manual masking](gallery.html#swift-review/mask-menu), [combined mode](gallery.html#swift-review/record-menu), [alerts in Menu](gallery.html#swift-review/alerts-menu), [alerts in History](gallery.html#swift-review/alerts-history), [review alerts](gallery.html#swift-review/alerts-review) and [Logs](gallery.html#swift-review/settings-logs). Demonstrate menu bar icon animations for each action and respect reduced motion.

## Preview and editing

- Keep the working preview spacious with primary actions at the bottom, details under Info and transforms within reach. Image thumbnails are optional in Compact, Comfortable and Rich History. Quick strip retains its own previews.
- Separate **Code** (Swift, Python, HTML) and **Data** (JSON, YAML, XML). Highlight syntax in snippets, the preview and transform comparisons. Keep source bytes unchanged during rendering. Escape markup. Search highlights must work across token boundaries.
- Provide [images](gallery.html#swift-review/image-detail), [video](gallery.html#swift-review/video-detail), [PDF pages](gallery.html#swift-review/pdf), [text files](gallery.html#swift-review/document) and [music](gallery.html#swift-review/music). Show only available details, including dimensions, DPI, FPS, duration, page count and audio format as applicable. Never autoplay. Stop playback on concealment or closure.
- Edit supported values in place with a pencil. Preserve identity, order, pin, expiration and attached media. Validate links and colors, reclassify safely before commit and preserve protection. Require an explicit reveal before editing protected text. Save does not paste.
- Use **Raw | Preview** in both the Markdown viewer and the editor. Default to formatted Markdown. Do not load remote content, interpret raw HTML or execute source. Support Ctrl+Z and Command+Z, with Shift to redo. Keep undo local to the open draft and discard it on commit, cancel or lock.
- Support [TXT editing](gallery.html#swift-review/edit-file) and [Markdown files](gallery.html#swift-review/markdown-file). Distinguish the referenced file from a text clip. Review the filename before saving. For Swift, obtain explicit write access to that file, check identity and revision, preserve encoding and line endings, save atomically and leave the clipboard reference intact. Keep watched folders read-only. Report conflicts, permission loss and unsupported formats without overwriting anything. The current read-only entitlement alone is insufficient for file writes.

## Proxy copy

The owner requested **path-only references** for large files and optionally all media, with clear markers, a configurable size limit and no duplicate file copy. The prototype proposes a **10 MB** inclusive threshold for large files, enabled on a fresh install. The media rule starts off and can cover all images, videos and audio regardless of size, or just selected media types.

- Use [Capture → Proxy copy](gallery.html#swift-review/proxy-settings). Each rule works alone. When both are enabled, a match on either selects a proxy. Check capture exclusions first. Read only the metadata needed to make this decision before opening payloads. Changes apply to future copies.
- Keep the authorized local file reference encrypted, with only necessary reference, type, history and lifecycle metadata. Never persist a proxy's file bytes, extracted text, preview, poster, waveform or OCR data. Do not fetch a remote resource or create a temporary full copy to manufacture a path.
- If an eligible item has no usable source path, skip it and show a content-free advisory. In-memory screenshots are a concrete example. If neither rule applies, ordinary capture limits and policies still apply.
- Mark visible proxies in [History](gallery.html#swift-review/proxy-history), the [menu](gallery.html#swift-review/proxy-menu), [Quick strip](gallery.html#swift-review/proxy-strip), preview and [details](gallery.html#swift-review/proxy-details). Keep clip-specific labels and file details out of concealed or locked views. Never include a path in telemetry, logs or diagnostic output.
- Recheck scope, file identity, availability and revision before preview and paste. Limit decoding and release file access when the preview closes or protection changes. Make pasting pass the authorized reference. When the [original is unavailable](gallery.html#swift-review/proxy-missing), block delivery by click and shortcut. Offer to locate and verify the original. Relinking must not paste it automatically.
- Pinning keeps the reference. Expiration, unpinning, eviction and deletion never remove the underlying file. File editing still requires specific write access and confirmation. A clip that points to a file is not permission to change that file.
- Native acceptance should cover below, equal to and above the threshold, the media-only rule, both rules together, every supported type, missing or replaced originals, revoked access, cloud placeholders, raw media without a file URL, app restart and the absence of a full duplicate in storage or caches.

### Finding and tracking originals

- Add a separate [Proxies filter](gallery.html#swift-review/proxy-filter) immediately after All when references are available. Show only the label and count, without an icon. Search within the filter. Keep ordinary type membership and the same shortcut number. Do not double-count All or change expiration. Suppress the filter and identifying information when concealed.
- Click **Proxy** in the side preview or Space peek, the folder icon on the [clipboard menu row](gallery.html#swift-review/proxy-menu), **Go to Folder** in item actions or **File → Show in Finder**. Check selection, protection, access and file identity, then use [NSWorkspace.activateFileViewerSelecting](https://developer.apple.com/documentation/appkit/nsworkspace/activatefileviewerselecting%28_%3A%29) with the original file URL. The [Finder handoff](gallery.html#swift-review/proxy-folder) illustrates a separate macOS window with the original selected. CopyNest must not present a folder browser, enumerate siblings, open the file, paste, reorder or renew it. Finder controls its own recording visibility.
- Track the original while access is authorized and reconcile changes at launch, on foregrounding and before use. Display **In Bin**, **Deleted** or **Unavailable** on [History](gallery.html#swift-review/proxy-tracking), [Menu](gallery.html#swift-review/proxy-state-menu), [Quick strip](gallery.html#swift-review/proxy-state-strip) and in details. Keep affected references by default. Suppress stale previews, playback, Finder actions and paste until verified restoration or relinking. Never infer confirmed deletion from a missing path alone, lost permission, provider failure, volume ejection, offline storage or a changed identity.
- [Proxy cleanup](gallery.html#swift-review/proxy-cleanup) in Capture has two independent, default-off switches for new moves to Bin and confirmed deletion. Proposed safeguards preserve pins and temporarily unavailable records, apply cleanup only to future confirmed events, and remove only the reference. Ordinary History retention and explicit user deletion remain independent. Check the original's identity before clearing a marker. A file under the old name is insufficient. Verify cancel, restore, delete, restart and all four combinations of switches.

## macOS application menus

Follow the [macOS menu bar conventions](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar). When a normal CopyNest window is active, provide the following menus. The nonactivating shortcut palette and Quick strip keep the previous app in control. Preserve the prior paste destination. Keep the status item available independently.

| Menu | Expected behavior |
|---|---|
| [CopyNest](gallery.html#swift-review/mac-menu) | About CopyNest, Settings, What’s New, Hide and Quit. |
| [File](gallery.html#swift-review/mac-file) | History, Quick Strip, Show in Finder, Item Details, Save Changes or Save File and Close Window. Confirm file changes. |
| [Edit](gallery.html#swift-review/mac-edit) | Undo and Redo for the active draft, Edit Item, Transform Text, Copy Without Pasting and Find in History. Preserve normal text editing commands. |
| [View](gallery.html#swift-review/mac-view) | Preview Pane, Space Peek on Click, Image Thumbnails, Proxies Only and View Options. Show current checks. |
| [Window](gallery.html#swift-review/mac-window) | Full History, Quick Strip, Settings, Logs and Restore History Size. |
| [Help](gallery.html#swift-review/mac-help) | CopyNest Help, Keyboard Shortcuts, Privacy and Recording, What’s New, Acknowledgements and About. |

Use the same commands and user-configured shortcuts throughout. Revalidate availability at invocation and disable irrelevant operations, including file actions on a covered item. Preserve a dirty draft and existing authorization checks. Test keyboard operation, menu switching, Escape, activation and focus restoration. Menu overflow in a narrow browser is only a way to exercise the design.

## Transform workflow

- Use **Settings → Transforms → New transform** with **Steps | Code** in one editor. Include templates, enablement, source-app rules, JSON indentation, whitespace options, color configuration and a reset. Keep the eight existing conversions. Offer explicit transforms before source rules.
- Use **Run test**, Command+Return or Ctrl+Enter on the supplied sample. Display output, errors, failing lines and limits inside the editor. A changed input or program invalidates its result. Only save a named transform after a pass. Never persist samples, test output or undo snapshots with the transform. Reopen saved entries through Edit & test.
- Preview a result before using it. Pasting retains the original. **Replace stored item** requires a separate confirmation comparing both values. Preserve pin, order, lifetime and non-text media. Invalid output, a changed source, cancellation or a failed write must leave storage and pasteboard untouched. Never silently replace an existing record from a rule.
- [Restore terminal layout](gallery.html#swift-review/terminal) recovers likely list boundaries and wraps paragraphs without cutting words or URLs. Include presets, **Custom…** and Keep paragraphs. Allow a per-result width without changing the saved default. Make [restoration on copy](gallery.html#swift-review/terminal-settings) opt-in for new eligible Terminal text. Skip protected data, commands and structured code. Missing line endings can only be estimated. Keep [replacement](gallery.html#swift-review/terminal-replace) available for existing text.
- Support [color conversion](gallery.html#swift-review/color-format) and named presets for HEX, RGB, HSL, HSV and CMYK. Retain alpha. Label profile-free CMYK as an estimate. See the [W3C uncalibrated conversion guidance](https://www.w3.org/TR/css-color-5/#naive-conversion).

### Proposed native execution boundary

The [editor](gallery.html#swift-review/program) demonstrates a restricted interpreter. No native sandbox has been implemented by this review. A bounded [Starlark-style subset](https://github.com/bazelbuild/starlark/blob/master/spec.md) supports variables, expressions, lists, conditionals, bounded loops and regex operations. A general Lua runtime would need explicit [library controls](https://www.lua.org/manual/5.5/manual.html#6) and [execution limits](https://www.lua.org/manual/5.5/manual.html#lua_sethook).

For Swift, use a small typed interpreter in a separately sandboxed [XPC service](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingXPCServices.html), with a restricted [RE2](https://github.com/google/re2) interface. Pass only reviewed instructions and one eligible text value. Deny imports, recursion, dynamic loading, shell execution and host bridges to the pasteboard, history, file system, key material, UI and networking. Return one bounded string or a structured error. Recheck lock, record identity, revision and protection after the reply.

Prototype budgets are proposals. They include 4 KiB of source, 64 KiB of UTF-8 per text value, 16 simple steps or 100 code lines, eight nested blocks, 160-byte patterns, 1,000 loop iterations, 10,000 execution steps and a 150 ms execution budget. A native worker needs independent time and memory enforcement, cancellation, late-result rejection and clean restart. Test the signed entitlements, worker isolation and distribution constraints separately. No absolute safety guarantee follows from choosing a language.

## Telemetry and sharing are Debug only

**Release must contain neither telemetry nor report sharing.** The owner reserved both for debugging and possible future consideration. The eight Release Settings panes remain General, View, Capture, Security, Transforms, Keyboard, Permissions and Logs. Merely hiding a toggle or leaving a runtime flag off is insufficient.

For Swift, use a Debug-only target or build configuration and compile-time guards at the call sites. Exclude the collector, instrumentation calls, registration, preferences, storage, charts, report builder, export and sharing paths, dependencies and related resources from Release. Never add a reporting endpoint or network entitlement to Release. Test the archived Release app with prior Debug preferences present. Verify there is no pane or route, no counter store or report queue, and no outbound activity. Promoting this concept into Release would be a separate product decision.

The shared HTML review contains labeled Debug examples so the owner can inspect this concept. Its ordinary app simulation omits the pane. **Collect nothing when disabled, even in Debug.** The following contract is only for the Debug prototype.

| State | Behavior to implement and test |
|---|---|
| [Off](gallery.html#swift-review/settings-telemetry) | The initial state has no usage store, event rows, timestamps, report, identifier, background worker, pending upload or network request. Guard collection before reading any data. Never populate statistics from clipboard history or Logs. |
| Enabled locally | Start from zero. Keep daily aggregate counters on the Mac for up to 90 days. Expose Clear data. Turning collection off stops it immediately, clears local counters and pending report data, and disables sharing. Reset All Settings does the same. |
| [Copy types](gallery.html#swift-review/telemetry-types) | Use Today, Last 7 days, Last 30 days or Last 90 days. Count eligible successful captures once by primary type, independent of how many representations they carry. Show totals, ranked bars, percentages and most-copied type. |
| [Features](gallery.html#swift-review/telemetry-features) | Show use counts and All, Used and [Unused](gallery.html#swift-review/telemetry-unused) filters. Unused means zero recorded uses in the period. Never infer usage before consent. |
| [Review report](gallery.html#swift-review/telemetry-share) | Local collection grants no permission to transmit. Show the exact report before a separate Share once action. Cancel sends nothing. No recurring uploads. Hide usage details when locked and reject stale sharing after opt-out. The browser demo never sends a report. |

Use only a closed list of numeric counters. The draft report has three fields.

- `period_days` is one of 1, 7, 30 and 90. The report has no event timestamps.
- `copies_by_type` permits `text`, `link`, `image`, `code`, `data`, `file`, `color`, `video` and `music`. Exclude Secret and Personal records, including protected versions of another type.
- `feature_uses` permits `history`, `menu`, `strip`, `filter`, `search`, `paste`, `plain`, `copy`, `pin`, `move`, `peek`, `edit`, `markdown`, `transform` and `media`. These count completed actions. Never record the values typed, the active tab’s contents, or the user's configuration.

No clipboard data, fingerprints, byte lengths, previews, queries, file or folder names, paths, URLs, source apps, rule names, transform source, results, shortcuts, identity, device or installation identifiers. Keep operational logs and usage measurement separate. No analytics SDK is needed.

In Debug tests, insert synthetic markers into each prohibited field and ensure they never appear in the local counter store or the report. With collection off, exercise the same operations and assert zero counter writes and zero outgoing requests. Verify cancel, clear, lock, reset, day rollover and removal of expired buckets. The preview uses fictional aggregates and never transmits. The current project has no network-client entitlement. Review the destination, metadata, consent and [privacy disclosures](https://developer.apple.com/app-store/review/guidelines/#privacy) before considering any future transmission.

## About and menu paths

- [Clipboard status icon](gallery.html#swift-review/status-about) → About CopyNest, near the bottom of the menu. Keep this available when another Mac app owns the application menu.
- With Settings in front, [CopyNest → About CopyNest](gallery.html#swift-review/mac-menu) opens the [same About window](gallery.html#swift-review/about). Check the activation policy when the last regular window closes. The normal clipboard utility remains a menu bar app.
- Read the icon and version/build from the actual bundle. Keep the brand line, website, source, update notes, GNU GPL v3 or later license and acknowledgements for both MIT dependencies. Do not copy the demo’s fixed version string into production.

## Assumptions to verify during implementation

These are design choices where the owner did not prescribe exact mechanics.

- Within the pinned and regular menu groups preserve the existing order. Group before applying the recent limit, which starts at five. An explicit drag across groups wins until the next pin change. Option and the arrows move a focused item.
- Click-to-expand starts off and uses the inline layout instead of duplicating a preview in two panes. Choosing the side pane or Paste on click switches off click expansion. Keyboard peek remains available in list-only History.
- The screen-lock switch and after-paste renewal start off. Renewal includes explicitly authorized secret pastes. The inactivity timer is independent of screen locking. In combined recording mode a manual override is scoped to the current recording.
- Gray applies from one hour, yellow below one hour, orange below five minutes and red below one minute. Use actual remaining whole units. Calculate month durations from calendar dates.
- Audio, file, lock, capture, sharing and permission examples are synthetic. Busy strip examples use a higher history setting than the fresh default. Prototype data never establishes native behavior.

## Swift handoff and checks

- Treat 15, the 10–256 slider, the typed range of 5–5,000, Never for no expiry, and Never for idle lock as the latest defaults and ranges. Migrate stored values without changing existing choices or shortening deadlines. Preserve the older dated audit and comparison as historical evidence.
- Start the UI work in `CopyNestUI/Panel`, `MenuBar`, `Settings`, `About` and `Notifications`. Review the corresponding `CopyNestCore/Models/Settings.swift`, `Security/HistorySession.swift`, `Security/AuthGate.swift`, `Security/PasteCoordinator.swift`, storage and transform code. Use `CopyNestApp/AppDelegate.swift` for macOS lifecycle and window ownership. The native telemetry store and transform worker are proposed components.
- Start with the [Swift delivery guide](../engineering/copynest-delivery.md), [task brief](../prompts/copynest-delivery.md) and [headless Tart procedure](../engineering/copynest-tart.md). Use the authorized manager and curator process for implementation work. The manager owns integration, evidence and the guest queue.
- Place capture, retention, authorization, script limits and aggregate-count policies in CopyNestCore. Keep presentation in CopyNestUI and lifecycle, status item, hotkeys and XPC wiring in CopyNestApp. Preserve all three community exclusion markers, protected metadata and current-device-only writes. Never log clipboard contents.
- Use focused tests for unpin-at-capacity, shortcut identities, stale delivery, hidden previews, editable-file changes, expiration migration, lock and failed authentication, script limits and consent. Test upgrades from older limits and verify that cancelled actions cause no loss.
- Check the real app in a headless CopyNest guest in light and dark modes. Use synthetic data, compare with the gallery and record package test counts and desktop evidence for the same candidate. Verify signed access, hardware-backed keys, accessibility, clipboard scope and actual recording exclusions separately. The browser evidence is design evidence only.

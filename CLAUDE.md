# CLAUDE.md

Guidance for AI assistants (Claude Code and others) working in this repository.
Read [AGENTS.md](AGENTS.md) too: it holds the rules shared with other tools.

> **Read this first.** This file describes both the **current state** of the
> repository and the **agreed conventions** the project is built around. Sections
> are explicitly labelled. Do not invent build commands, files, or APIs that are
> not present — if something is described as *planned* or *convention*, treat it
> as the target to build toward, not as existing behaviour.

---

## 1. What CopyFrost is

**CopyFrost** is a **secure clipboard manager for macOS**.

It is a menu-bar utility that keeps a searchable history of what the
user copies, lets them paste any earlier item, and treats clipboard contents as
**sensitive data by default** — never silently leaking passwords, tokens, or
other secrets.

Security and trust are not features bolted on later; they are the reason the
product exists. Every design decision should be evaluated against "does this
keep the user's clipboard private and under their control?"

---

### UI languages

English is the default, canonical copy and per-element fallback. Use `copyfrost-localize` and [the localization checklist](docs/engineering/localization.md). Before implementing any new or renamed UI element or change in meaning, ask the owner through the interactive UI which changes and languages to translate. Include hidden states, hints and accessibility labels. Reuse an explicit decision already given for this scope. Translation runs only during an assigned release or on direct request. A Release build alone does not trigger it.

At handoff, report missing, stale and unverified translations per element and language, including intentional deferrals. Keep normal English development possible with fallback. The design stays in English. See [project languages](docs/engineering/language-guide.md#project-languages) for the launch plan, additional translation targets and regional guidance.

## 2. Current repository state (factual)

A **Swift Package** (`Package.swift`, swift-tools 6.0) targeting macOS 15. The
app (`CopyFrost.app`), the repository, the modules and the identifiers all have the
CopyFrost name.

```
.
|-- Package.swift            # libraries, app, transform runtime, package tests
|-- project.yml              # XcodeGen spec: app, XPC service, UI test host, native UI tests
|-- Makefile                 # build / test / run / project shortcuts
|-- scripts/                 # guest, staging, verification and spec check tools
|-- Sources/                 # CopyFrostCore, CopyFrostUI, CopyFrostApp, CopyFrostTransformService
|-- Tests/                   # CopyFrostCoreTests, CopyFrostUITests (package tests)
|-- UITestHost/              # synthetic host app for native UI tests
|-- UITests/                 # XCUITest cases
|-- website/                 # source of the website: webpage, opening, films, songs
|-- docs/
|   |-- README.md            # index of all documents
|   |-- features-copyfrost.md # features with their code and build flags
|   |-- release/             # readme, tutorial, answers and screenshots of main
|   |-- components/          # one doc per component
|   |-- engineering/         # delivery, guest, localization and verification records
|   |-- specs/               # app and UI records (JSON)
|   |-- plan/                # plan files and PROGRESS.md ledger
|   |-- prompts/             # orchestration and role prompts
|   `-- ui/                  # studio.html + studio/ (current design), older galleries
|-- .claude/                 # Claude agents and skills
|-- .agents/                 # skills shared with Codex (single source)
|-- .codex/                  # Codex agents, rules and hooks
`-- LICENSE                  # GNU GPL v3 or later
```

- Dependencies: **GRDB** (SQLite store) and **KeyboardShortcuts** (global hotkey).
- Branches: `dev` holds all current work, `main` the released app. See §8.

---

## 3. Technology stack (actual)

CopyFrost is a native macOS clipboard utility. The stack in use:

| Concern            | Choice                                  | Why |
|--------------------|-----------------------------------------|-----|
| Language           | **Swift 6** (strict concurrency)        | First-class access to AppKit clipboard APIs; native, no runtime to ship. |
| UI                 | **SwiftUI** + `NSStatusItem`            | Menu bar via an `NSStatusItem` controller (`MenuBarController`), not `MenuBarExtra`. |
| Clipboard access   | **AppKit `NSPasteboard`**               | The only supported clipboard API on macOS; SwiftUI has no equivalent. |
| Build / project    | **Swift Package** + XcodeGen            | SPM owns the libraries and tests; `project.yml` (XcodeGen) wraps the app into a signable `.app`. |
| Persistence        | **GRDB** (SQLite)                       | Local history store via `ClipStore`. Payloads encrypted at rest (see §6). |
| Secrets            | **Keychain Services**                   | Master encryption key in the Keychain (`MasterKeyStore`), never in plist or UserDefaults. |
| Global hotkey      | **KeyboardShortcuts** package           | Sindre Sorhus's package; drives the ⌥⌘V "show history" shortcut. Sandbox-friendly. |
| Tests              | **XCTest** (+ Swift Testing)            | Unit-test the pasteboard-filtering, storage, and crypto logic. |

> If the project owner has already chosen a different stack, the actual code
> wins — update this section to match reality rather than forcing the above.

---

## 4. Module map

| Module | Holds |
|---|---|
| `CopyFrostCore` | Capture, classifier, storage, security, files, logging, notifications, transforms, updates. No UI imports. |
| `CopyFrostUI` | SwiftUI and AppKit views: panel, menu bar, settings, setup, preview, media, transforms. |
| `CopyFrostApp` | `@main`, `AppDelegate` and its extensions, menus, assets and entitlements. |
| `CopyFrostTransformService` | Sandboxed XPC service that runs restricted transform recipes. |

Keep capture, storage and security policy in `CopyFrostCore` so it stays testable
and auditable.

---

## 5. Supported macOS versions (important — read carefully)

Clipboard APIs and the menu-bar UI surface differ across releases, so the
**deployment target is a deliberate, security-relevant choice.**

### macOS landscape as of mid-2026
- **macOS 26 "Tahoe"** — current major release (announced Jun 2025, shipped
  Sep 2025). Introduces the "Liquid Glass" design language. **This is the last
  macOS release to support Intel Macs**; future releases are Apple-silicon only.
- **macOS 15 "Sequoia"** — previous release, still receiving security updates.
- **macOS 14 "Sonoma"** — receives security updates (Apple supports current + 2
  prior majors).

### Deployment target (actual)
- **The project targets macOS 15 (Sequoia).** This is pinned in two places that
  must stay in sync: `Package.swift` declares `.macOS(.v15)`, and `project.yml`
  sets `deploymentTarget.macOS: "15.0"`. macOS 15 is one major below the current
  release (macOS 26 "Tahoe", shipped Sep 2025), so it still covers the realistic
  install base while giving access to `MenuBarExtra` (13+), SwiftData (14+), and
  the macOS 15.4+ pasteboard-privacy detect APIs that are central to this app
  (see the warning below).
- **Raising the floor to macOS 26** would make the Tahoe pasteboard-privacy APIs
  unconditionally available, but drops every Sequoia/Sonoma user. Treat it as a
  deliberate product decision, not a default.
- **Lowering for a wider base**: macOS 14 (Sonoma) still has SwiftData; macOS 13
  (Ventura) is the practical floor for `MenuBarExtra` but loses SwiftData. Either
  requires changing both `Package.swift` and `project.yml`.

### ⚠️ Pasteboard privacy protection (macOS 15.4+ / 26 Tahoe) — critical
This is the single most important platform change for a clipboard manager:

- Starting with the preview in **macOS 15.4** and rolling out in **macOS 26
  Tahoe**, **reading the general pasteboard programmatically can trigger a user
  permission prompt**. Users control access **per app** via
  `NSPasteboard.accessBehavior` (always allow / ask / never).
- Apple added **detect APIs** (`detectPatterns`, `detectValues`, and type
  detection on `NSPasteboard`/`NSPasteboardItem`) that let you inspect **what
  kinds of data** are present **without reading contents** and without tripping
  the alert. **Always detect first; only read contents when you actually intend
  to store/show an item the user wants.**
- Combine detection with the sensitivity markers in §6: detect types, skip
  concealed/transient items, and only then read.
- Adopt early for testing via:
  `defaults write <bundle-id> EnablePasteboardPrivacyDeveloperPreview -bool yes`.
- A clipboard manager that naively polls and reads on every `changeCount` tick
  will spam permission prompts on modern macOS — design around detect-then-read
  from day one.
- **Status in this codebase:** `CaptureCoordinator` checks the type list first
  (markers, the frontmost-sampled denied-source arm, and the classifier all run on
  types), then, on a path that proceeds past the `.ask` defer, reads one more piece of
  metadata: the pasteboard-declared `org.nspasteboard.source` value, ORed into the deny
  check and preferred for attribution when present (fix-14) -- a live pasteboard value
  read, metadata by convention rather than clip content. Only after that does it read contents, once per real
  `changeCount` change — so a normal copy triggers at most the expected one-time
  per-app prompt. The `types()` funnel is the no-read shape-learning channel.
  `accessBehavior` is now reflected through the `pasteboardAccess` member on
  `PasteboardSnapshotting` (gated `15.4+` in `SystemPasteboardSnapshot`, `.unknown`
  below), and a `.alwaysDeny` choice short-circuits capture as the `accessDenied` skip
  before any byte read (feature-07). The async `detectPatterns`/`detectMetadata`/
  `detectValues` APIs remain deferred (feature-07b).

### Version-specific aspects to keep in mind
- **`MenuBarExtra`** requires macOS 13+. Below that you must fall back to
  `NSStatusItem` directly — avoid unless a lower target is a hard requirement.
- **SwiftData** requires macOS 14+. If you must support macOS 13, use SQLite or
  Core Data for the history store instead.
- **Liquid Glass (macOS 26)**: validate that any custom menu-bar / popover
  styling reads correctly under the new material; don't hard-code colours that
  assume the pre-Tahoe appearance. Always respect Dark Mode and Increase
  Contrast.
- **Apple-silicon vs Intel**: until you drop macOS 26 support you still run on
  Intel; build/test **Universal (arm64 + x86_64)**. Plan for an
  Apple-silicon-only future once Intel support is dropped upstream.
- **Always pin and document the `MACOSX_DEPLOYMENT_TARGET`** in the build
  settings, and gate any newer-than-target API behind `if #available(...)`.

---

## 6. Clipboard & security conventions (the core of the product)

Use [Swift local history](docs/engineering/local-history.md) for the current
behavior. A new install starts saving when setup is finished or skipped, never
before. An install that had capture off, or never chose, becomes Paused and
resumes only from the menu. Nothing copied before that moment or while paused or
locked is imported. (Approved rule; the local history guide changes with the
code.) Lock and pause are independent. Explicit lock blocks both
capture paths across launches until successful authentication. Recheck active
authorization, target, clipboard revision, row eligibility and expiry at delivery.
Schema v7 seals optional mask fragments and authenticates policy metadata.
Never create a fresh key to repair an unreadable populated history.

This is the most important section. Get this wrong and the app leaks secrets.

### Respect the community pasteboard conventions ([nspasteboard.org](https://nspasteboard.org))
Before storing **any** clipboard item in history, check for these marker types
on the `NSPasteboard` and **skip the item entirely** if present:

- `org.nspasteboard.ConcealedType` — sensitive content (passwords from password
  managers, etc.). **Never store.**
- `org.nspasteboard.TransientType` — temporary content not meant to persist.
- `org.nspasteboard.AutoGeneratedType` — machine-generated, not a user copy.

> **No native transient constant at this target.** macOS exposes no
> `NSPasteboard.PasteboardType` constant for transient content on macOS 15
> (compile-verified: `NSPasteboard.PasteboardType.transient` does not exist in the
> SDK at the `arm64-apple-macos15.0` target). The community
> `org.nspasteboard.TransientType` marker above is the only transient signal
> CopyFrost honors.

```swift
let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

func shouldStore(_ pasteboard: NSPasteboard) -> Bool {
    let types = pasteboard.types ?? []
    if types.contains(concealed) { return false }
    if types.contains(transient) { return false }
    return true
}
```

When CopyFrost *itself* puts sensitive data back on the pasteboard (e.g. a pinned
secret), it should also set `org.nspasteboard.ConcealedType` so other clipboard
managers don't capture it.

### Additional security rules
- **Encrypt history at rest.** Payload contents are sealed with AES-256-GCM
  (`CryptoBox`); the master key lives in the **Keychain** (this-device-only), never in
  UserDefaults/plist. The dedupe fingerprint is a keyed HMAC, not a bare hash, so the
  store can't be used to confirm guessed values. On Apple-silicon / T2 hardware the
  master key is **hardware-wrapped (feature-11):** it is ECIES-wrapped under a permanent,
  non-extractable Secure Enclave P-256 key (`.privateKeyUsage` only — silent unwrap on
  launch, NOT the Touch-ID lock, which is feature-05), and only the wrapped blob + `keyID`
  persist (`SecureEnclaveMasterKeyStore` via `MasterKeyStoreFactory`); older Intel without
  an SE uses the software `KeychainMasterKeyStore` (raw key, unchanged). The one-time
  migration preserves the `keyID` byte-for-byte, so `CryptoBox`'s AAD and every existing
  sealed row are unchanged. The permanent SE key only succeeds in the signed sandboxed
  `.app`; under `swift test`/`make run` the store falls back to software, so the SE path is
  verified manually in the signed app. **fix-20 hardened the Keychain access itself:** both
  stores now read/write through a shared `KeychainItemEngine` that prefers the
  data-protection keychain (where `ThisDeviceOnly` is actually enforced) and migrates a
  legacy-file item into it lazily (add → byte-verify read-back → delete legacy last → write
  a `<service>.dpMigrated` tombstone), so a later unsigned run that can't reach DP fails
  loud instead of minting a duplicate key over migrated history. The tombstone is consulted
  whenever DP fails to answer `.present`, not only on a DP `.error`: an empirical audit
  (ad-hoc-signed probe binary) found an unsigned process's DP presence/fetch reads return
  `errSecItemNotFound` (mapped to `.absent`), only a DP ADD returns `errSecMissingEntitlement`
  (-34018), so the `.absent` arm needed the same tombstone check as `.error` (dated correction,
  2026-07-25; the shipped mechanism at first only checked `.error`). `MasterKeyStoreFactory`
  now picks the store from COMMITTED Keychain state before consulting the SE probe, so a
  transient probe blip can never orphan SE-wrapped history; key creation is add-only with
  duplicate-refetch convergence, and `rotate()` is gone (an unconditional delete-then-add
  could destroy a key another process just committed; the planned re-key feature needs its
  own re-encrypting two-phase API). A present-but-unparseable Keychain item now throws
  `corruptItem` naming the field shape and is never treated as absent, never minted over.
  Detail: `docs/components/security-arch.md`. Full-database encryption (SQLCipher), which
  would also cover the metadata columns, is a tracked follow-up.
- **Decrypt failures surface, never leak (fix-21).** A read that fails to open stays
  fail-soft (the row lists, paste no-ops) but is no longer silent: `DecryptFailureClass
  .classify` names it `keyMismatch`/`authFailure`/`corruptPayload`. The two channels carry
  different amounts of the same metadata, by design: the log line (`appLog.error`,
  unmuteable, the audit trail) carries the class counts, up to 5 item ids, and the distinct
  mismatch `key_id`s involved; the notice (`NoticeKind.decryptFailure`, suppressible)
  carries the count alone, no ids and no `key_id`s. Neither channel ever carries plaintext,
  ciphertext, or a length. A broken row renders inline as "Can't read this item," never
  masked, never silently absent. The Secure Enclave software-fallback advisory
  (`NoticeKind.secureEnclaveFallback`) is the first notice kind that can never be muted
  (`isSuppressible == false`, a per-kind override on an otherwise-advisory kind), because a
  standing at-rest-key downgrade must stay visible. A tombstoned (already-migrated-elsewhere)
  Keychain item now throws a dedicated error instead of a synthesized OSStatus. Detail:
  `docs/components/security-arch.md`, `docs/components/storage-arch.md`.
- **Concealed-by-default mindset.** Provide a per-app/per-source ignore list and
  auto-expiry for stored items; default to conservative retention.
- **PII tagging is tag-only, never redaction (feature-08, shipped).** The classifier's
  NaturalLanguage layer (`Classifier/PIITagging.swift`: `NLTagger` person names EN-gated,
  `NSDataDetector` phone/address) tags a clip as `PrimaryType.personalInfo` so the user can
  filter it and set its category TTL. It emits rule `.tag` only: a PII row is a normal,
  previewable, pasteable row, never auto-dropped, never masked, and never promotes a row to
  `.credential` (PII labels are `isCredentialShape == false`). On-device, no permission/
  entitlement; the detection text is never logged. Names are EN-only in v1 (RU/ES/DE/FR is a
  v1.1 follow-on); email stays the format layer's. Behind the injectable `PIITagging` seam so
  the classifier stays headless-unit-testable, mirroring `ScreenRecordingDetector`.
- **Auto-clear and auto-expiry.** History can be cleared, and per-category TTLs
  are enforced: expired unpinned items are hidden at query time and purged
  (ciphertext included) on every capture and panel open. Pinning is the explicit
  "keep past TTL" override. Never retain secrets indefinitely without user intent.
- **Images and notices.** Clipboard images and watched-folder screenshots
  are separately configurable. No folder is enabled by default. Check file
  identity, active scope and stability before ingesting. Apply aggregate text
  and image byte budgets and decoded image limits. One oversized representation
  must not suppress a supported sibling within budget. A disabled feature reads
  no content. Notices carry only operational metadata. Permission, action-needed
  and Secure Enclave downgrade notices cannot be permanently suppressed.
- **Local history.** Never upload history, telemetry containing clipboard data or
  key material. There is no active sync service. Respect system clipboard controls.
  Protected writes require the concealed marker and current-device-only publication.
- **Sandbox + least privilege.** Keep app sandbox, app-scoped bookmarks and the
  original Keychain group. The user-selected files entitlement is read-write, only to
  save changes to a file the user granted. Folder and proxy bookmarks stay read-only.
  Verify the signed app separately. No reserved cloud, network or App Group entitlements.
- **Polling note:** `NSPasteboard` has no change notification; managers poll
  `changeCount`. Poll on a timer, run the **detect** APIs and the sensitivity
  check **first** (see §5 — avoids the macOS 15.4+/Tahoe access prompt), and only
  then read contents.
- **Set `org.nspasteboard.source`** to the originating app when re-placing data,
  per the nspasteboard.org convention. CopyFrost also honors it on capture (fix-14):
  the declared value, when present, is OR'd into the deny-list check and preferred
  over the frontmost-sampled app for attribution.
- **Recording is best effort.** Use `ScreenCaptureExclusion` for windows holding
  clipboard content. AppKit's `.none` is a hint that some capture APIs ignore.
  The recorder heuristic can miss sessions. Do not promise invisibility.
  The user's Manual mask recording mode turns exclusion off. Debug also has a
  temporary override, for synthetic guest tests only.
- **No debug-only capability may reach a release build.** Any developer/diagnostic
  escape hatch that weakens a security guarantee (capture bypass, plaintext dumps,
  disabled markers, test-only stores) must be gated behind `#if DEBUG` *and*
  off by default, with no release code path that can enable it. Treat a
  debug-weakening that isn't `#if DEBUG`-gated as a release blocker.

### Reference implementations to learn from
- **Maccy** (open source, GPL) — a good, well-respected model for pasteboard
  polling and sensitivity handling: <https://github.com/p0deje/Maccy>.

---

## 7. Build & development workflow (actual)

Swift builds, tests, app launches and UI interaction run only in the CopyFrost
Tart guest, never on the host. `scripts/guest_check.py` is the normal entry point
and queues for the single VM: `unit --tree DIR --filter REGEX`, `build --tree DIR`,
`ui --tree DIR --only Class[/test]`, `full --tree DIR`, `status`. Manual steps and
limits are in [the guest runbook](docs/engineering/copyfrost-tart.md).

Inside the guest the package commands are `swift build` and `swift test`
(`make build|test|run|project|open` wraps them and XcodeGen). The pinned
dependency graph requires Swift tools 6.1 or later. Keep the 15.0 deployment
target in SwiftPM and XcodeGen.

For a signable, archivable `.app` (sandbox + entitlements), generate the Xcode
project from `project.yml` and use the **CopyFrost** scheme; set
`DEVELOPMENT_TEAM` first. The scheme's native test uses a separate guest-only
fixture. Follow [the test procedure](docs/engineering/copyfrost-tests.md) and
verify the named test passed without skips. The unsigned app cannot verify signed
behavior.

**Feature flags:** `.env` holds one `COPYFROST_` line per optional feature. `debug`
puts it in Debug builds only, `1` also in Release, `0` in neither. make reads the file
for every build and names the features inside the app. Xcode and plain `swift build` do
not read it, so release with `make archive`. A new optional feature gets a flag in the
same change in `Package.swift`, `project.yml`, `Makefile`, `.env.example`,
`scripts/check-build-flags.py`, `docs/ui/studio/build-flags.json` and
[build features](docs/engineering/build-features.md); `scripts/test_build_flags.py`
checks that the lists agree. Never commit, print or send `.env`. Debug-only features
also stay behind `#if DEBUG`. Before a release, compare the feature line that make
prints with what the owner wants to ship. (Owner, 2026-12-25.)

**Code style:**
- Follow standard Swift API Design Guidelines and idiomatic SwiftUI/AppKit.
- If `swiftformat`/`swiftlint` configs are added, run them before committing and
  document the commands here.
- Match the style of surrounding code once code exists.

**Comments — minimal, and only where they earn their place:**
- Don't narrate what the code already says. A comment that restates the next line
  is noise; delete it. Names and types should carry the *what*.
- Keep a comment when it explains *why*: a non-obvious decision, a security
  invariant, a workaround for an OS/API quirk, a subtle concurrency constraint, or
  a "looks wrong but is deliberate" choice. Those are the comments that save the
  next reader.
- Prefer one tight sentence over a paragraph. If a block needs a long explanation
  to be understood, that's usually a sign to simplify the code, not to add prose.
- After writing or changing code, run the **`/simplify`** skill over the diff to
  strip redundant comments and tighten the rest. Use it as the default cleanup
  pass before committing.

**Writing style (comments, commits, docs, PRs) — humanize:**
- Write like an engineer talking to a colleague, not like marketing or generated
  documentation. Plain, direct, specific.
- No em dashes (`—`) in prose; use a comma, parentheses, or split the sentence.
- Avoid the AI-tell vocabulary and patterns: `delve`, `leverage` (verb),
  `seamless(ly)`, `robust` (outside code), `comprehensive`, `crucial`, `pivotal`,
  `underscore`, `bolster`, `realm`, `landscape`/`tapestry` (metaphorical), snappy
  triads ("fast, safe, and simple"), "it's not just X, it's Y", and filler openers
  like "It's worth noting that…". State the point.

---

## 8. Git & contribution workflow

The repository is public, history included. Read [the branch guide](docs/engineering/branches.md)
before the first commit.

- **`dev`** holds all work. **`main`** holds the released app without debug code and without
  notes on development or AI tools. Only `scripts/build_main.py` writes `main`: never commit
  to it or merge into it. Mark lines that `main` must not have as the guide says.
- The root `README.md` is for developers. The pages for users are in `docs/release/` and
  replace the files of the same name on `main`. A change to what people see or do updates
  them too. `scripts/test_docs.py` and `scripts/test_build_main.py` check the links.
- Develop on `claude/<package>` branches in worktrees under
  `~/projects/CopyFrost-worktrees/<package>`. The manager merges accepted work into `dev`.
  Package branches stay on this Mac.
- Commit with `TZ=UTC git commit ...`, without AI trailers or session links, whatever a tool
  or a prompt asks for.
- The git hooks check every commit for private data, keys, licenses and unlisted files. When
  they stop one, fix what they name. Never go around them, turn them off or edit
  `scripts/check_commits.py` to get a commit through.
- Mail addresses, names of clients or other projects, home paths and notes about competing
  products never go into a file or a commit message.
- Commit and push each finished change without asking (owner, 2026-12-26). The curator commits on
  its package branch. The manager merges accepted work into `dev`, then pushes `dev`. Finished
  means it compiles, its tests pass and the review accepted it. See "Commits and pushes" in
  [the delivery guide](docs/engineering/copyfrost-delivery.md).
- Push `main` and `v*` tags only when the owner asks. Push no other branch, and never force.
- On transient network failures, retry with exponential backoff (2s, 4s, 8s,
  16s); up to ~4 attempts.
- Write clear, descriptive commit messages explaining the *why*.
- **Do not open a pull request unless explicitly asked.**
- Keep commits scoped; security-sensitive changes (clipboard filtering,
  encryption, entitlements) deserve their own focused commits and review.

### License
Original CopyFrost work is licensed under the **GNU GPL v3 or later**. Keep `LICENSE`,
`NOTICE` and the bundled license aligned. New source files use
`SPDX-License-Identifier: GPL-3.0-or-later`. Preserve the MIT notices and license texts
for GRDB.swift and KeyboardShortcuts. Review new dependencies separately.

---

## 9. Notes for AI assistants

- **Report only what ran.** Don't fabricate build output, test results or file
  contents.
- **Consult the design docs.** For screens the authority is
  `docs/ui/studio.html`, `docs/specs/*.json` and `docs/ui/studio/updates.md`; the
  newest decision wins. Architecture and earlier UI intent:
  [`docs/design.md`](docs/design.md) covers architecture, security, storage, sync,
  and platform targeting; [`docs/ui-design.md`](docs/ui-design.md) is the UI spec
  (screen inventory, interaction / smart-paste model, ASCII mockups, and a
  per-surface shipped/planned status). Read the relevant one before changing
  behaviour or UI, and update it when the code diverges.
- **Fix design faults too.** When you see a missing gap, an overlap, a wrong icon or
  another fault in the design itself, correct the studio, its spec record and
  `updates.md` in the same change, then make the app match. `AGENTS.md` has the rule,
  `docs/engineering/native-design-review.md` says how to measure.
- **Security is the spec.** When in doubt on a clipboard/storage decision,
  choose the option that better protects the user's data, and call out the
  trade-off.
- **Respect the macOS version matrix** in §5 before using an API; gate
  newer-than-target APIs with `if #available`.
- **Keep this file current.** When you add the build system, real schemes,
  linters, or a chosen persistence layer, replace the corresponding *convention*
  text with the *actual* state so future sessions can trust it.
- **Minimal, faithful changes.** Match existing patterns once code exists; avoid
  large speculative refactors without being asked.

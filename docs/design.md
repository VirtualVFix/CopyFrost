# Clipboard Manager for macOS: Conceptual Design & Technical Stack (v4)

The current build is a local Swift macOS clipboard manager. The [approved Swift design](ui/initial-design.html#swift-review/latest) and [native acceptance map](engineering/design-acceptance.md) cover the December 2026 implementation. [Local history](engineering/local-history.md) records shipped behavior and limits. The concept of earlier versions is in the [archive](archive/design-before-2026-12.md). The sections below keep their old numbers.

## 0. macOS Version Targeting

| macOS | Code name | Released | Pasteboard privacy alert? |
|---|---|---|---|
| 15.0 – 15.3 | Sequoia | Sept 2024 | No alert (legacy behavior) |
| 15.4 – 15.x | Sequoia | Mar 2025+ | **Developer preview only**, opt-in via `defaults write <bundle> EnablePasteboardPrivacyDeveloperPreview -bool yes`. Not shown to end users by default. |
| **26.x** | **Tahoe** | Sept 2025 | **Enforced for end users.** Detect APIs and `accessBehavior` are the supported path. Last release supporting Intel Macs. |
| 27.x | (TBD) | Sept 2026 | Apple silicon only. Expect continued tightening. |

> Apple skipped numbering 16–25 to align macOS naming with iOS year-based versions (iOS 26, macOS 26, etc.). There is no macOS 16, 17, 18, 19, 20, 21, 22, 23, 24, or 25.

**Implication:** the app must run cleanly on Sequoia without triggering the dev-preview alert, and should use the new detect/`accessBehavior` APIs on Tahoe and forward. Deployment floors today: both the SwiftPM libraries (`Package.swift`, `.macOS(.v15)`) and the shipping `.app` target with its `Info.plist` (`project.yml`) are pinned at **macOS 15**; CLAUDE.md §5 requires the two to stay in sync. `accessBehavior` is reflected behind `if #available(macOS 15.4, *)` (the version that ships the API; `.unknown` below, and 26 Tahoe enforces the prompt on the same code); a `.alwaysDeny` choice short-circuits capture (feature-07, see §0.5). The async detect APIs are deferred (feature-07b).

---

## 0.5 Implementation Status (v0.1)

The current Swift tree keeps the menu-bar app, history, preview, quick strip, configurable shortcuts, per-category retention, on-device classification, opt-in OCR and watched folders. It adds saving that starts only after setup, durable panic lock, bounded admission, guarded delivery, paged search and a confirmed clear of unpinned history.

See [current behavior](engineering/local-history.md) for the actual protection, retention and recovery contracts. The store uses GRDB and AES-GCM for inline data. Schema v7 authenticates retention and protection metadata and encrypts the optional mask fragments. Schema v8 reassesses existing representations and preserves duplicate protection across older pasteboard format orders. Schema v9 preserves earlier deadlines and tracks revisions, stable ordering, retention rules, Secret origin and reference availability. Plaintext metadata still exists. Do not describe this as whole-database encryption.

Custom text recipes use a separate sandboxed Swift XPC service. A restricted grammar and bounded execution replace the old JavaScriptCore approach. Unavailable or untrusted workers leave the recipe inactive. See the [service and device checks](engineering/copyfrost-device-checks.md) for pending signed evidence.

Settings has eleven sections: General, View, Activity sets, Filters, Transforms, Capture, Clean Up History, Security, Keyboard, Permissions and Logs. Debug builds with telemetry add Telemetry. The earlier Sync page and onboarding wizard are absent. A seven-step setup guide replaced the wizard. Sync, cloud account setup, JavaScript transforms and key rotation are outside the current application. Logs can export metadata. Release leaves out the ways to start a new filter or transform unless its [build condition](engineering/build-features.md) is set. About and Acknowledgements display GNU GPL v3 or later plus both MIT notices.

The [acceptance record](engineering/delivery-results.md) distinguishes the tested candidate from the remaining device checks. The [guest guide](engineering/copyfrost-tart.md) covers offline verification and UI acceptance. The [native fixture](engineering/copyfrost-tests.md) has a distinct target, bundle and data. A signed sandbox and permanent Secure Enclave migration need separate evidence.

## 2. Platform behavior

### 2.3 The macOS 26 Pasteboard Privacy Model

- **`NSPasteboard.accessBehavior`** (read-only, `API_AVAILABLE(macos(15.4))`): the SDK cases are `default` / `ask` / `alwaysAllow` / `alwaysDeny`. Reflects the user's choice for our app; the OS owns it and CopyFrost never sets it. CopyFrost maps it to its own `PasteboardAccess` (`allow` / `ask` / `deny` / `systemDefault` / `unknown`) at the seam edge: `.alwaysAllow` maps to `allow`, `.alwaysDeny` maps to `deny` (the hardest stop, checked before any read), `.ask` maps to `ask`, and `.default` (no per-app choice recorded yet) maps to `systemDefault` (fix-12; before fix-12 it wrongly mapped to `ask`, which left capture dead behind a stuck notice on a fresh, non-enforcement 15.4+ install). The capture path **defers** only on `ask` rather than reading: it would trip the per-app prompt, so the coordinator reads nothing and surfaces an in-app notice instead (ui-15; see §5.4). `systemDefault` proceeds like `allow`, the OS owns any first-read alert and flips the state to `ask` itself if it decides to prompt. Content is read under `allow`, `systemDefault`, or `unknown`.
- **Detect APIs** examine the pasteboard without reading bytes (the synchronous `types()` UTI list today; the async `detectPatterns`/`detectMetadata` are no-read/no-alert and deferred to feature-07b). Asking for types **does not** trigger the alert.
- **Reading bytes** outside a user-recognized paste gesture **may** trigger the alert if `accessBehavior` ≠ `alwaysAllow`; an `alwaysDeny` choice is honored before any read, and an `ask` choice defers (ui-15) so first launch pops no dialog.
- Reset via `tccutil reset Pasteboard <bundle-id>`.
- Apple has not (as of writing) finalized the public Info.plist key for the usage string. Treat as emerging API.

### 2.4 Standardized Sensitive-Content Markers

| Marker UTI | Meaning | Action |
|---|---|---|
| `org.nspasteboard.ConcealedType` | Confidential (passwords) | **Never store**; visually mask if briefly shown |
| `org.nspasteboard.TransientType` | Will be replaced shortly | **Never store** |
| `org.nspasteboard.AutoGeneratedType` | Programmatic, not a user copy | **Never store** |
| `org.nspasteboard.source` | Originating app bundle id | Attribute (preferred over the frontmost sample when present) and deny-check (fix-14) |

---

## 5. Capture

### 5.2 Capacity & Size Defaults

| Setting | Default | Range / behavior |
|---|---|---|
| Max items in history | **25** | The slider covers 10 to 512 and the field accepts 5 to 5,000. Pinned items don't count toward the cap. |
| Max image size per item | **10 MB** (5/10/25/50 in Settings) | A clipboard image often carries several representations (a huge `public.tiff` and a smaller `public.png`); capture stores the ones that FIT and drops oversized siblings, so a screenshot with a fitting PNG still captures (`CaptureCoordinator.handle()`). Only when NO representation fits does it skip and post the one-line, suppressible advisory ("Screenshot not saved, over the cap"; ui-12), carrying size + source only, never the image. Clipboard image capture is itself an opt-out toggle (`captureClipboardImages`, default on, gates before the size check). A non-size capture failure (store-write error, unreadable image) posts the action-needed `clipboardCaptureFailed` notice (req-4). TIFF→PNG transcoding for the only-an-oversized-TIFF case is a tracked follow-up. |
| Max inline text size per representation | 4 MB (`maxInlineTextBytes`) | A copy often advertises several non-image representations at once (plain text, HTML, RTF); capture stores the ones that FIT and drops oversized siblings, the same accumulate-and-continue policy the image row above uses (fix-19). Only when NO representation at all fits (no fitting image, no fitting text) does it skip and post the one-line, suppressible `oversizedTextSkipped` advisory ("Copy not saved, over the cap"), carrying the cap + source only, never the content. There is no overflow blob store for text; an oversized representation is dropped, not spilled to a second tier. |
| Max file-reference size | unlimited (we only store the URL/path bookmark, not the file content) | The referenced file is opened lazily on paste. |
| Eviction policy | **LRU on last_seen_at for unpinned** when the cap is reached | Pinned items are immune to LRU eviction and to expiry; only an explicit delete or an unpin past the deadline removes them. A re-copied (bumped) row moves `last_seen_at` forward, so it is never evicted as "oldest" even if its original `capturedAt` is old (fix-16 C). |

### 5.4 Capture Pipeline

```
Poll timer  (1 Hz default, adaptive)
        │
        ▼
NSPasteboard.changeCount changed?  ── no ──► sleep
        │ yes
        ▼
detect(types:)  ──► known sensitive marker?
   │                    │
   │ ConcealedType  ────┼──► drop, log "skipped: concealed", no byte read
   │ TransientType  ────┤
   │ AutoGeneratedType ─┘
   │
   ▼
read NSPasteboardItem(s)  (one access, all needed UTIs at once)
        │
        ▼
Size check  ─► image > 10 MB? ─► skip + notify user briefly
        │
        ▼
Classifier  ─► sensitive shape detected? ─► apply RedactionRule
        │                                   (drop / store-masked / short-TTL)
        ▼
Fingerprint (v2 framed HMAC)  ─► live twin (unexpired/pinned)? ─► bump in place, done
        │ no live twin
        ▼
expired-unpinned twin? ─► purge twin, forward id to index ─┐
        │ no twin                                          │
        ▼                                                  ▼
Encrypt(payload, masterKey)  ─► persist ClipItem  ◄─────────┘
        │
        ▼
Cap enforcement  ─► count > maxItems(unpinned)? ─► evict LRU unpinned
        │
        ▼
Notify the UI
```

Two design points:

- The `detect` step happens **before** any byte read. Asking for types is free (no privacy alert) on the privacy-aware releases (the API ships on 15.4 and 26 Tahoe enforces the prompt); reading bytes is the gated action. Marker-tagged items are filtered without ever reading their content. Before even that, `CaptureCoordinator.handle` reflects the user's `accessBehavior` via `pasteboardAccess` (gated `15.4+`): an `.alwaysDeny` choice short-circuits as the `accessDenied` skip with no read at all (feature-07).
- **Consent-gated read (ui-15).** Between the type-only checks and the first content read there is one more gate: on `.ask` (the user has been asked and the per-app choice is still undecided) the coordinator reads nothing and skips as the content-free `.accessUndecided`, posting a `clipboardAccessNeeded` notice instead of tripping the OS prompt. A fresh install that has never triggered the alert reports `.default`, which maps to the internal `systemDefault` state and proceeds like `.allow` (fix-12): the OS owns any first-read alert and flips the state to `.ask` itself if it decides to prompt. Content is read under `.allow`, `systemDefault`, or pre-15.4 `.unknown`. The gate sits AFTER the marker/denied-source checks, so a concealed copy under `.ask` still skips for its precise marker with no spurious permission nag. This is the no-launch-prompt invariant: a fresh launch reads no clipboard content and the recording detector is not started, so first start pops no dialog. Detail: [permission-deferral-arch](components/permission-deferral-arch.md).
- **Adaptive polling**: 1 Hz at idle, 4 Hz briefly after focused-app change (`NSWorkspace.didActivateApplicationNotification`), back to 1 Hz after 5 s of no copy activity. CPU and battery cost is negligible; perceived latency stays under 250 ms.
- **Single-read snapshot, changeCount-rechecked (fix-13).** `CaptureCoordinator.handle` pins the pasteboard's `changeCount` as its first statement, gates everything above on that one `types()` list, then reads each advertised payload exactly once into local variables that feed both the classifier and the stored `ContentRef`s (the bytes a clip is judged by and the bytes it is stored as are the same read). Immediately after the read phase, and before the first `await`, it rereads the live `changeCount` and compares it back to the pinned value; a mismatch discards the whole capture as `SkipReason.staleRead` (no store, no index entry, no notice), so a pasteboard mutation mid-capture (a marker-bearing secret arriving between the type check and the byte read included) can never land in history half-classified. The self-write path is closed the same way: `PasteCoordinator` calls `PasteboardPoller.beginSelfWrite()` BEFORE its synchronous pasteboard write and `endSelfWrite(_:)` after, so the poller refuses to tick while a self-write is in flight and never re-captures CopyFrost's own re-placed clip. Detail: [paste-delivery-arch](components/paste-delivery-arch.md).
- **Declared-source deny check and attribution (fix-14).** The frontmost-sampled bundle id (passed into `handle` from `AppDelegate`'s `NSWorkspace` sample) is checked against `deniedBundleIDs` early, alongside the marker check, both before the `.ask` gate. A second signal, the pasteboard-declared `org.nspasteboard.source` value, is read once from the snapshot right after the `.ask` gate and before the first content read, so nothing is read at all on the `.deny`/`.ask` paths (preserving ui-15's no-read-under-ask guarantee). That declared value is ORed into the same deny check, catching a deny-listed app that copies from the background while an allowed app stays frontmost (the frontmost-only check above misses this case). When present and non-empty, the declared source also wins attribution over the frontmost sample for the stored row's `sourceBundleID`; a differing declared source drops the app name rather than mislabel it, since there is no headless-derivable display name for a bare bundle id, and the same attributed name feeds the activity-log line so a misattributed row never names the wrong frontmost app. Residual limit: an app that declares no source at all and copies from the background is still attributed to, and evades the deny check under, whichever app is frontmost; there is no third signal `NSPasteboard` offers here, and closing it needs the copying app to cooperate. Both deny-check arms compare `deniedBundleIDs` (a `Set<String>`) with exact, case-sensitive equality; a case-differing bundle id matches neither arm.
- **Pause is a consent boundary, not a delay (fix-15).** Before the `changeCount` diamond above even runs, a paused poller has already stopped ticking: `PasteboardPoller.setPaused(true)` leaves the loop `Task` running (there is nothing to restart) but gates every tick out, and freezes `lastChangeCount` so nothing accumulates while paused. `setPaused(false)` re-syncs `lastChangeCount` to the live `changeCount` before ticking resumes, so the item on the pasteboard when the user hits Resume is treated exactly like whatever was on the pasteboard at launch: never captured. `ScreenshotWatcher.setPaused` gates the folder-watch entry point the same way: `handleEvent` (and the mid-flight `ingest` recheck right after `awaitStableSize`, before any read or store) no-ops while paused, and resume re-baselines every watched folder's `lastSeen` set to the files present right now, so a screenshot that landed mid-pause reads as already-seen rather than queued for capture. `CaptureTransitions` now owns lock, unlock, pause and the end of setup, and applies them to both capture paths one after another. Awaiting both `setPaused` calls in one `Task` closed a race in the earlier stop()/start() Task pair where a resume's `start()` could land before a pending pause's `stop()`, get no-op'd by the live task, and then be killed by the late `stop()` anyway ("pause can't be resumed"). See `docs/plan/fix-15-pause-semantics.md`.
- **Dedupe correctness: framed fingerprint, bump not replace (fix-16).** The dedupe MAC now
  runs over a framed v2 input, a fixed domain tag then each advertised `uti`/payload pair
  length-prefixed, so neither a split-boundary concatenation collision nor a same-bytes-
  different-UTI collision can MAC-collide. One-time dedupe amnesty: a pre-fix row's unframed
  digest can never equal a v2 digest, so its first re-copy after upgrade simply inserts a
  fresh row beside it rather than matching; the old row ages out through its own TTL,
  eviction, or manual delete. `insertOrBump` replaces the former single-row `recentHash`
  check and `INSERT OR REPLACE`: a re-copy of any live (unexpired or pinned) row bumps it in
  place, and a re-copy of an expired unpinned row purges that row (forwarding its id to the
  search index) before inserting fresh, so no path deletes a row as a side effect of insert.
  Detail: [storage-arch](components/storage-arch.md), [capture-arch](components/capture-arch.md).
- **Credential TTL is one number everywhere (fix-17).** The `.shortTTL` branch reads
  `settings.categoryTTLs[.credential]` at capture time instead of a hardcoded 60 s constant, so
  a user who raised (or set to forever) the credential retention gets that value the moment a
  secret is captured. The 60 s constant survives only as the
  fallback for a genuinely absent map entry, which the categoryTTLs backfill above makes
  unreachable in practice. Detail: [settings-arch](components/settings-arch.md), [capture-arch](components/capture-arch.md).
- **Uniform oversized-sibling policy (fix-19).** The phase-2 payload loop no longer aborts the
  whole capture on the first oversized NON-image representation; it accumulates it into its own
  tracking list and continues, mirroring the image-representation handling above, so a browser
  image copy carrying a small text, a fitting PNG, and a huge inline-data-URI `public.html` keeps
  the fitting siblings instead of losing the whole clip to the one oversized one. Only when
  nothing at all fits does the empty-refs branch report a skip or failure, in a fixed arm order:
  `.oversizedImage` (an image rep was in play) outranks `.unreadableImage` (an advertised image
  produced no bytes, the louder never-suppressible failure) outranks the new `.oversizedText`
  advisory outranks a true `.empty`. The pre-existing fix-13 D3 changeCount recheck still runs
  before this whole block, so a stale read is discarded before any of these arms are reached.
  Detail: [capture-arch](components/capture-arch.md), [notifications-arch](components/notifications-arch.md) (`oversizedTextSkipped`).

---

## 6. Security Architecture

### 6.1 Threat Model

| Adversary | In scope? | Mitigation |
|---|---|---|
| Brief unsupervised access to unlocked Mac | Yes | Panic hotkey ⌃⌥⌘L, Touch ID reveal, idle auto-lock (off by default) |
| Forensic recovery of disk after theft (FileVault on) | Yes | Payloads encrypted independently of FileVault, some metadata stays readable; key bound to this device; Secure Enclave wrap on Apple silicon |
| Malware running with same UID | Partial | Sandbox + Keychain ACLs limit reach. Honest limitation: a same-UID keylogger sees what we capture too. |
| Apple, the project itself, any vendor | Yes | No telemetry by default; nothing is uploaded; keys never leave the device |
| Co-resident apps reading the pasteboard | Out of scope | OS-level alert handles this; the app does not duplicate that work |
| **Screen capture / screen recording / screen sharing** | Yes | **Layered defense, see §6.5** |

### 6.2 Cryptography

- **Items at rest**: AES-256-GCM, a unique nonce per payload, AAD = item id + format.

**Implementation status (v0.1).** Live today: per-item **AES-256-GCM** (`CryptoBox`, key in the Keychain), a **keyed-HMAC dedupe fingerprint** so the on-disk `content_hash` cannot be used to confirm guessed values, and the **Secure Enclave key wrap** on Apple-silicon / T2 hardware (feature-11). With the SE wrap shipped the master key no longer sits in the Keychain as plaintext: a permanent, non-extractable SE P-256 key (`.privateKeyUsage` only — silent unwrap, never the Touch-ID lock) ECIES-wraps the 256-bit master key (`SecKeyCreateEncryptedData`/`SecKeyCreateDecryptedData`, `.eciesEncryptionCofactorVariableIVX963SHA256AESGCM`), and only the 113-byte wrapped blob + the `keyID` persist (`service = ai.copyfrost.MasterKey.wrapped`). A `MasterKeyStoreFactory` picks `SecureEnclaveMasterKeyStore` on SE hardware and the software `KeychainMasterKeyStore` (raw key, unchanged) on older Intel. A one-time idempotent migration lifts any existing raw Keychain key, re-wraps it under the SE key **preserving the `keyID`** (so `CryptoBox`'s AAD is unchanged and every existing sealed row still opens), writes the wrapped blob durably, then deletes the raw item last (crash-safe). The permanent SE key only succeeds in the properly-signed, sandboxed `.app`; under `swift test`/`make run` the create returns `-34018` and the store falls back to the software path, so the SE path requires manual verification in a signed app (the unsigned smoke run keeps using the raw key). **fix-20 hardened store selection and Keychain access.** Both stores now drive their Keychain item through a shared `KeychainItemEngine` sitting on the narrow `KeychainItemClient` seam (`SystemKeychainItemClient` is the only file that spells `kSecUseDataProtectionKeychain`); the engine reads the **data-protection keychain first**, where `ThisDeviceOnly` is actually enforced, and falls back to the legacy file keychain (today's unconditional store) only where DP is unreachable. `MasterKeyStoreFactory.make()` now inspects COMMITTED Keychain state (wrapped/raw item presence, checked across both domains) BEFORE consulting the SE capability probe: a durable committed choice always outranks a live probe that can blip, closing a defect where a transient probe failure routed to the software store and silently orphaned SE-wrapped history. The probe is consulted only in the genuinely fresh cell, where neither item is committed anywhere. Key creation is add-only with duplicate-refetch convergence on `errSecDuplicateItem` (first writer wins, safe against a cross-process creation race); `rotate()` is removed from `MasterKeyStoring` and both stores, since an unconditional delete-then-add could destroy a key another process just committed. A legacy-only item migrates into the data-protection keychain lazily, inside the normal load path: add, read back and byte-verify, delete the legacy copy last, then write a `<service>.dpMigrated` tombstone, so a later unsigned run that cannot reach DP sees the tombstone, fails loud, and never mints a duplicate key over already-migrated history. Dated correction (2026-07-25): an empirical audit (ad-hoc-signed probe binary) found `errSecMissingEntitlement` (-34018) only on a DP ADD; an unsigned process's DP presence/fetch reads instead return `errSecItemNotFound`, mapped to `.absent`. The tombstone check now fires whenever DP fails to answer `.present` (both the `.absent` and `.error` shapes), not only on an explicit DP error. A present item whose value or keyID fails to parse now throws `corruptItem(KeyItemCorruption)` naming the field shape, never the old `keychainFailure(errSecSuccess)`, and is never treated as absent, the same never-mint invariant extended one layer down from a failed unwrap. Detail: [security-arch](components/security-arch.md); plan: `docs/plan/fix-20-master-key-store-hardening-detailed.md`. **fix-21 makes a decrypt read's failure visible without changing its fail-soft behavior.** Every `CryptoBox.open` failure a read path hits (a foreign `key_id`, ciphertext/tag tamper, or a structurally invalid blob) is classified by the pure `DecryptFailureClass.classify` into `keyMismatch` / `authFailure` / `corruptPayload`; the row's stored `key_id` (now read back on every content SELECT, previously write-only) only REFINES the class after the failure, never gates whether the open is attempted, so visibility can never become data loss. `HistoryQuery` debounces per `(itemID, class)` for the app session and delivers exactly one metadata-only summary per query pass through a data-out sink, which `AppDelegate` turns into one unmuteable `security` log line plus a suppressible, count-coalescing `decryptFailure` advisory. A broken row lists inline as "Can't read this item," never masked (it isn't a secret) and never silently blank or missing (the defect this closes). Separately, `AppDelegate` now logs which store arm actually unwrapped the master key from truthful `KeyProvenance` (`loadOrCreateReporting()`) instead of inferring it from the store's concrete type, which used to log "(Secure Enclave)" even on a launch that had silently degraded to software wrapping. A release build (never DEBUG, so `swift test`/`make run` stay quiet) additionally posts a non-suppressible `secureEnclaveFallback` advisory when that degrade happens, via a per-kind `isSuppressible` override on the notice engine (the first advisory severity that can never be muted). A tombstoned (already-migrated-elsewhere) Keychain item now throws a dedicated error case instead of a synthesized `errSecMissingEntitlement`. Detail: [security-arch](components/security-arch.md), [storage-arch](components/storage-arch.md), [notifications-arch](components/notifications-arch.md); plan: `docs/plan/fix-21-decrypt-failure-surfacing-detailed.md`. Not yet wired: **SQLCipher** DB-file encryption (which would also encrypt the metadata columns); acceptance test: copy `clipboard.sqlite` off-device and confirm it is unreadable (no metadata, no hashes) without the Keychain key. **Binding constraint on any future sync:** `char_count`, `mask_head`, and `mask_tail` are device-local metadata and MUST be excluded from any future sync payload; a syncing device re-derives them locally from its own plaintext rather than receiving them over the wire.

### 6.3 Sensitive-Content Detection (layered, all on-device)

1. **Marker layer (cheapest, runs on detect-types result)**: nspasteboard.org markers → never store.
2. **Source layer**: the default ignore list (1Password, Bitwarden, Dashlane, KeePassXC, Passwords, Keychain Access and LastPass) → copies from these apps are not captured, marked or not.
3. **Format layer (regex)**: API keys, JWTs, AWS keys (AKIA…), GCP service account JSON, SSH private blocks, credit cards (Luhn-validated), IBAN, US SSN, GitHub PATs (`ghp_…`), Slack tokens (`xox[baprs]-…`), `.env` lines, `Authorization: Bearer …`.
4. **Entropy layer**: Shannon entropy ≥ **4.0 bits/char** on tokens of length ≥ 20 and no whitespace → classify as **high-entropy secret**. Tuned to fire on random tokens (`A8f...`) and not on natural-language prose. Skipped when the format layer already labeled the item. The flat 4.0 threshold is the theoretical maximum for a 16-symbol alphabet, so on its own it structurally can't catch a real hex token (a 64-char random hex secret measures roughly 3.79 bits/char, always under the bar no matter how random the bytes are), so **fix-18** adds a dedicated alphabet-aware rule beside it: a trimmed, single-case hex-only candidate (all `0-9a-f` or all `0-9A-F`) of at least 32 characters that isn't a pure digit run classifies as a hex secret regardless of its measured entropy. Digits-only strings stay excluded (Luhn / the PII phone detector keep owning them); any dash already fails "hex-only," so canonical dashed UUIDs need no separate exclusion. One precedence exception: when the format layer's only hit is IBAN and the hex rule also fires (an uppercase 32-34-char hex token whose first four characters happen to look like an IBAN's country-code-plus-checksum prefix), the hex-secret read wins, since a genuine hex-only IBAN tops out around 24 characters and can never reach the 32-char floor. Accepted false positives, all masked rather than missed since a credential-shaped row is maskable/revealable, never dropped: 40-hex git SHAs, un-dashed 32-hex UUIDs, an all-same-character hex run, and fullwidth Unicode hex letters (the SDK's `isHexDigit` accepts the fullwidth forms). Full rule detail, the precedence table, and the collision-probability estimate: [classifier-arch](components/classifier-arch.md).
5. **Natural-language layer** (shipped, feature-08): person names via `NLTagger` `.nameType` (EN-gated through `NLLanguageRecognizer`); phone numbers and postal addresses via Foundation's `NSDataDetector` (language-agnostic). A hit is **not** auto-redacted but tagged (`.personName` / `.phoneNumber` / `.postalAddress`, rule `Tag`) and files the clip under `PrimaryType.personalInfo` so the user can filter it ("Personal" pill) or set its category TTL (default 7 days). The stage runs behind an injectable `PIITagging` seam (`Classifier/PIITagging.swift`, mirroring `ScreenRecordingDetector`'s live-edge/pure-decision split) and is skipped when the format or entropy layer already claimed the item (they return first). v1 scope: person names are **EN only** (RU/ES/DE/FR is feature-08b); `NLTagger`'s `.placeName` / `.organizationName` are **out of scope** (noisy, not a personal contact detail); email stays the format layer's (no double-emit). On-device, no permission, no entitlement.

Each layer's outcome maps to a **RedactionRule**. `Drop` never stores the copy (markers, ignored apps are not read at all). `ShortTTL` stores it encrypted and masked with the Secrets lifetime, 10 minutes by default. `StoreMasked` stores it masked and out of search: text over the 64 KB analysis limit, and links the classifier cannot clear. `Tag` stores it normally with a label for filtering. Detail: [classifier-arch](components/classifier-arch.md).

**Move to Secrets** lets the user protect a record the layers missed. See [move-to-secure-arch](components/move-to-secure-arch.md).

### 6.4 Auth, Lock, and In-Memory Hygiene

- **Idle auto-lock**: an optional timeout (never by default) wipes the in-memory plaintext LRU and the in-memory FTS5 index; re-opening the panel always asks for Touch ID or the password, whether or not "Require Touch ID" is on.
- **Panic hotkey** (default ⌃⌥⌘L): immediately wipes in-memory state, re-locks Touch-ID-gated reveals, and dismisses the panel.
- **Re-key on demand**: Settings → Security → "Rotate encryption key" generates a new master key, lazily re-encrypts items in the background, and zeroes the prior key. Planned, unbuilt. fix-20 removed the `rotate()` primitive this would have leaned on: it minted a new key and overwrote the committed Keychain item with no re-encryption, a data-loss footgun once any production path could reach it. This feature needs its own two-phase re-encrypt-then-retire API against the `KeychainItemEngine` seam.
- **No plaintext logging, ever.** OSLog messages carry only item IDs, sizes, and category labels — never content. Crash reports go through Apple's first-party reporter (opt-in) and contain no payload data.
- **Historical plaintext memory hygiene (fix-11, superseded by transient row clearing on hide).** Swift `String`/`Data` are immutable copy-on-write values that also transit NSString bridges, the classifier's tokenizer buffers, SQLite statement memory, and JavaScriptCore internals, so deterministic byte-zeroing is not achievable from application code. CopyFrost binds scope and triggers instead: which named property may hold plaintext, and the exact call that drops it. Any `memset`-style erasure of a Swift `String` is security theater and is not attempted anywhere in this codebase. Hiding the panel runs a shared `wipeTransientContent()`: it cancels the detail/search/reveal/openURL/gated-paste tasks first, so no in-flight decrypt can land into a wiped slot, then clears the detail body, peek, revealed plaintext, the search needle, and the thumbnail cache. It deliberately keeps the row list, which holds only mask-gated preview strings, the same exposure class the popover carries. Locking is a strict superset of the hide wipe, additionally dropping the row arrays, the search index, the selection, and the last-used transform, so the idle-lock timer converts "hidden and idle" into "locked and wiped." Starting a screen recording clears any already-revealed plaintext and cancels an in-flight reveal, and a reveal that begins while a recording is active is refused before it decrypts, closing a gap where a reveal in flight at recording-start could otherwise land fresh plaintext into the slot after the mask engaged; recording end resurrects nothing, the user re-reveals with fresh consent. One piece of residue is accepted rather than chased: SwiftUI `@State` thumbnails in the panel's retained, `orderOut`-hidden view hierarchy survive a plain hide, because a hidden retained hierarchy never fires `onDisappear`. Locking clears them structurally instead, by destroying the row identities (`rows = []`).
- **Settings ▸ Permissions makes the grant state visible (ui-13).** A read-only Permissions pane shows the live state of every grant the app relies on, grouped by who controls it (app-managed toggles, the OS-managed Accessibility / clipboard-access grants, the always-on guarantees from this section, and the not-in-use iCloud set). The OS owns the TCC grants, so the pane never claims to grant them in process: it reflects the live status and deep-links to System Settings. The launch-at-login row reads the live OS login-item state rather than the stored flag, the pre-15.4 clipboard state reads "Managed by macOS 15.4+" (never "denied"), and the pane carries metadata only (counts and status pips, never a folder name, a bundle id, or clipboard content). No new entitlement. Detail: [ui-settings-arch](components/ui-settings-arch.md).

### 6.5 Screen-Capture / Screen-Recording Protection

Apply `ScreenCaptureExclusion` to windows containing history. It sets the sharing type to `.none`, except in the **Manual mask** recording mode, which leaves the windows visible to capture in Release too. A Debug process can also opt into visual test capture. [Apple cautions against relying on this legacy window setting](https://developer.apple.com/documentation/appkit/nswindow/sharingtype-swift.enum/none) to hide a window.

Recording detection is optional and heuristic. It needs the user's grant. Monitor while either the panel or menu popover is visible and invalidate pending previews on detection. Lock history before sharing a screen. Never guarantee invisibility across recording tools.

## 7. Build, testing and logs

### 7.5 Build, Packaging, Distribution

The Swift package targets macOS 15.0. XcodeGen wraps the app with hardened runtime. Keep the platform floor in `Package.swift`, `project.yml` and `Info.plist` aligned. Pin dependencies with `Package.resolved`. The current graph needs a Swift 6.1 or later toolchain.

| Declared entitlement | Purpose |
|---|---|
| `com.apple.security.app-sandbox` | App Sandbox |
| `com.apple.security.files.user-selected.read-write` | Save a file the user chose and replace an original while editing. Folder and file bookmarks are read-only |
| `com.apple.security.files.bookmarks.app-scope` | Reopen a security-scoped folder bookmark |
| `keychain-access-groups` | Access the existing application Keychain namespace |

The app has no CloudKit, cloud container, outgoing network or App Group entitlements. Automatic delivery uses the Accessibility runtime grant. Production signing and distribution require the owner's identity, channel decision and separate acceptance. The first-party privacy manifest is part of the application bundle.

### 7.6 Testing

Run SwiftPM unit tests in both configurations and the [isolated native test](engineering/copyfrost-tests.md). Check the actual menu app with synthetic data separately. Use the [headless Tart runbook](engineering/copyfrost-tart.md) for launches, evidence and teardown.

### 7.7 Observability

- **No telemetry by default.**
- Local rotating OSLog logs scrubbed of payload content (IDs + sizes only).
- **In-app activity log.** A metadata-only `LogStore` in the history database backs Settings → Logs. It holds no clipboard content and no file or folder names. See [logging-arch](components/logging-arch.md).
- Crash reporting: Apple's first-party reporter only, opt-in, no payload symbolication.

---

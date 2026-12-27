# CopyFrost component docs

**Overview**:

> [Documentation index](../README.md): every guide, sorted by topic  
> [Code structure](../engineering/code-structure.md): modules, folders and the way of a copy through the app

Per-component architecture docs for CopyFrost, one doc per `Sources/` component. Each covers
the component's purpose, its key types, the data flow, the security invariants it upholds,
its public seams, and the plans and tests that own it. The two big docs stay the overview:
[design](../design.md) for architecture / security / storage / platform, and [ui-design](../ui-design.md) for the UI
spec. These component docs are the detail.

## Components

> [notifications-arch](notifications-arch.md): the notice engine (actions as data, the Active/Snoozed/Closed/Resolved lifecycle, the slices + Active-only badge, the onLog seam) and the ui-18 cross-surface rendering (the data-driven button loop, slice→surface routing, click→popover); fix-19 added the `oversizedTextSkipped` advisory  
> [logging-arch](logging-arch.md): the metadata-only activity log store (feature-16) and the Settings ▸ Logs Timeline view (ui-19): the `app_log` table + v3 migration, build-keyed retention + level-floor-at-write, the AppLog shim + onLog ingress, the no-content invariant, and the `LogsViewModel`/`LogsTab` read surface (noticeID grouping, the four-state pill, the ui-18 action loop + `actionState` overlay)  
> [ui-settings-arch](ui-settings-arch.md): the Settings sidebar shell (`SettingsSection` enum + the `selectionDefaultsKey` deep-link seam), the Permissions pane (ui-13): the headless `PermissionsViewModel` (probes → published → pure section builders), the four permission groups and who controls each grant, the status-pip map, and the two metadata-only log lines; plus the ui-14 capture-animation category checklist (the `shouldAnimateCapture` predicate, the `onCapture` escalated-type seam, and the same-visual security rule)  
> [permission-deferral-arch](permission-deferral-arch.md): the ui-15 no-launch-prompt flow: the `.accessUndecided` clipboard defer gate in `CaptureCoordinator`, the `ScreenRecordingDetector` preflight seam that moves the detector off the launch path to first panel open, the two never-suppressible `.permission` notice kinds, and the notice → deep-link → resolve loop  
> [move-to-secure-arch](move-to-secure-arch.md): the feature-14 in-place reclassify (Move to Secrets): the VM intent → `onMoveToSecure` closure → AppDelegate → `ClipStore.reclassifyAsCredential` seam, the no-re-encrypt rationale (AAD/HMAC/keyID byte-identical), the search-index drop, cutting the remaining lifetime to the Secrets duration, Move out of Secrets, and the one metadata-only `security` log line (ui-17 is the UI consumer)  
> [paste-delivery-arch](paste-delivery-arch.md): the paste delivery pipeline: `PasteRequest` → `PasteCoordinator` (markers, poller self-write skip, target remembering) → `AutoPaster` ⌘V, and the fix-09 S2 ordering rule (grant checked upfront, the panel hidden via `onBeforeKeystroke` BEFORE the keystroke, `.notPermitted` ends like a copy)  
> [storage-arch](storage-arch.md): `ClipStore`/`HistoryQuery`: the schema and its migrations through v9, the fix-16 bump-based dedupe (`insertOrBump`, no more `OR REPLACE`), the v2 framed fingerprint and its one-time amnesty, the `last_seen_at` recency sort key, the search-index ghost audit, and the fix-22 `LIKE` needle escaping (`escapeLikeNeedle`, `ESCAPE '\'`) that closes the metadata-search wildcard probe  
> [capture-arch](capture-arch.md): `CaptureCoordinator`: the `handle()` detect-before-read gate pipeline, the fix-16 v2 fingerprint framing and `insertOrBump` commit, the `ClipStoring` protocol seam, the F2b suspension-window tightening, the fix-19 accumulate-and-continue oversized-sibling policy, and fix-22's os_log UTI allowlist (count + known-only) plus `ScreenshotWatcher`'s attribute-size-before-read gate and level-triggered disable recheck  
> [classifier-arch](classifier-arch.md): `Classifier`: the format/entropy/PII rule stages in call order, the fix-18 alphabet-aware `.hexSecret` shape rule and its guards/accepted false positives, the narrow IBAN-precedence exception, and the `RedactionRule`/`PrimaryType` mapping downstream code depends on  
> [settings-arch](settings-arch.md): `AppSettings`/`SettingsStore`: the fix-17 per-field tolerant decode replacing whole-blob-or-default, the `categoryTTLs` backfill-vs-report distinction, the metadata-only `SettingsFallbackReport`, the `settingsReset` advisory, and the credential-TTL unification at capture  
> [security-arch](security-arch.md): the fix-20 `KeychainItemClient`/`KeychainItemEngine` seam behind both master-key stores: the factory's committed-state-first precedence table, race-safe add-only key creation (no more `rotate()`), the data-protection-keychain migration with its legacy-tombstone guard, and the `corruptItem` error that replaced a lying `errSecSuccess`  
> [screen-capture-exclusion-arch](screen-capture-exclusion-arch.md): the fix-22 `ScreenCaptureExclusion` choke point every capture-protected window (panel, popover) derives its `sharingType` from, and the popover's `viewWillAppear`-timed application ahead of `popoverDidShow`

# Device checks for a distribution candidate

These are the remaining checks that an offline unsigned guest cannot establish. Use a disposable macOS account, a reviewed build identity and synthetic records. Do not copy a personal history, Apple ID, private key or signing identity to a test guest. A test account, provisioning and any permission changes need separate authority.

## Upgrade without losing access

1. Record the source revision, app identifier, signing team, effective entitlements, Keychain access group, OS and hardware. Keep a recoverable copy of the synthetic profile and a record of the fixture IDs, pin state and deadlines. Do not record the keys or payload values.
2. With the previous Swift build, create an ordinary note, a pinned image, a manually protected link with two representations and a protected item with an optional mask style. Include a watched folder chosen through the system picker. Quit normally.
3. Launch the new build under the **same identity**. Verify that the expected history opens. Check the original IDs, software or hardware key provenance, pin state, deadlines, encrypted fragments and upgrade result. The first compatible launch can migrate. Two further launches must open without repeating the migration or creating another key.
4. Confirm that an unbookmarked Desktop entry stays inactive. Grant a synthetic folder, add one new image, relaunch and revoke the grant. Observe an actionable notice and no further ingestion. Restoring access must skip old files.
5. In a separate disposable profile, deny key access. Check that the status item still offers Retry and Quit and that no history or key is replaced. Restore authorized access and retry. Stop on any unexpected credential prompt. Do not try to repair an inaccessible vault by creating a key.

## Permissions and device behavior

| Surface | Exercise | Expected result |
|---|---|---|
| Clipboard | First enable, denied, undecided, allowed and revoked during a copy | Skip pre-existing, excluded and unauthorized data. Settings guidance never reads a sample. |
| Automatic paste | On a new profile check that nothing asks for Accessibility until Paste into active app is turned on: once in Settings, once after Finish in setup, never after Skip. Note which list in System Settings shows CopyFrost, and that a grant from an older build still counts. Deny Accessibility, then use an authorized test grant. Change focus, close the target and replace the clipboard during delivery. | Manual restore works independently. A synthetic key event reaches only the original, still-valid target. |
| Lock | Cancel and retry an unlock, overlap with panic, sleep and wake, quit while locked and relaunch. Successfully authenticate with the device. | No stale authorization, reveal or capture during explicit lock. Prior pause survives a successful unlock. |
| Recording | Exercise all three modes with a real recorder, including detection while viewing a transform or the clipboard menu. Then deny detection. | Detection keeps the app interactive and shows warnings. Confirm whether each supported recorder excludes each window. Manual masking works without detection. Only combined mode starts masking on detection. Lock stays independent. |
| File grants | Save an explicitly selected text file, replace the original during editing, revoke access, unmount the source and restore a file from Bin. | Stale identity or access cannot write or paste. Watcher bookmarks are read-only. Finder selects an original without opening it. A missing path never triggers automatic deletion. |
| Transform service | Follow the [signed build guide](signed-build.md). Inspect the signed service inside the app, check both peers and exercise ordinary execution, timeout, cancellation and recovery. | The embedded service has its own sandbox without network, file or Keychain groups. Failures leave history and the clipboard untouched. |
| Debug and Release | Enable usage in an isolated Debug profile. Lock and opt out while the report is open. Launch the Release archive with earlier Debug preferences. | Debug starts off and sends nothing automatically. Release has eleven visible Settings panes and contains no usage collector or sharing path. |
| Protected copy | Inspect the synthetic pasteboard on first publication. Try native selection Copy after reveal in both previews. Test an authorized second device if available. | Protected writes contain the concealed marker and device restriction. Native selection cannot bypass the protected action. |
| Other macOS versions | On a pre-15.4 system and macOS 26, repeat consent, status item, search, folder scope, lock, login item and relaunch. Launch the x86_64 build on compatible hardware. | The deployment floor stays at 15.0. Both slices launch. Permission and visual differences are documented per system. |
| Accessibility | VoiceOver, keyboard-only navigation, contrast, zoom, both appearances and two display sizes | Each row has a coherent safe label. Focus and selection stay visible. Notices, empty-state recovery and critical actions are usable without a mouse. |

## Record the decision

Use the [receipt](../prompts/copyfrost-delivery.md#integration-handoff) with the actual signed archive identity, product checks and device matrix. Review the generated privacy report and each effective entitlement. Keep unavailable cells open. Distinguish an internal candidate from permission to publish it.

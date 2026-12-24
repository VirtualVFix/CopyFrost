---
name: copynest-ui-automation
description: Drive the real CopyFrost (CopyNest) status item, history panel, shortcuts and Settings on a private macOS Tart desktop. Use for live UI, visual checks and launch regressions.
---

# Check the native desktop

Read `docs/engineering/copynest-tart.md` and the installed `macos-sandbox` skill. Guest runs go through `scripts/guest_check.py`, which queues for the single VM. Keep application launches, keystrokes, clipboard writes, AppleScript, screenshot capture and permission dialogs inside the authorized CopyNest guest. The user's desktop is outside the test.

1. Choose `copynest-mac-test` for the package, native fixture or an upgrade. For a fresh product profile use `copynest-mac-ui` if provisioned. The launcher defaults to headless. Check the console account, isolation, lack of host mounts and both default routes before staging. Never use a template as a test VM.
2. Stage the reviewed Swift snapshot, pinned offline dependencies and matching XcodeGen presets. Follow the guest runbook for the unsigned app build. Keep the product app closed when using the separate native fixture from `docs/engineering/copynest-tests.md`.
3. For product checks, launch the guest build from the guest job directory. The product is `CopyFrost.app` (bundle ID `ai.copynest.CopyNest`). Verify the identifier and build path. It uses an NSStatusItem. An empty desktop with a new status item is expected. For screenshots of synthetic history only, use the temporary Debug argument below.

```sh
app="$G/dd/Build/Products/Debug/CopyFrost.app"
open -n "$app" --args -CopyNestDebugAllowScreenCapture YES
```

4. Observe the actual menu and window bounds. Check foreground identity before sending input. Use an accessibility identifier or named action where possible. See [guest recipes](references/applescript-recipes.md). Recheck the state after every action. Inspect the saved image before claiming a visual result. A missing image, permission error or blind click is inconclusive.
5. On first launch, prove that nothing is saved before setup is finished or skipped and that the pre-existing board stays out. On an upgrade with capture off or never chosen, prove it starts Paused. Where the candidate predates that rule, follow `docs/engineering/local-history.md` and say so. Use only synthetic text, links and generated images. Include the exclusion markers, unavailable text conversion on images, search recovery, keyboard pinning, quick strip, pause, lock and restart. For settings changes verify both the control and resulting behavior. Use only disposable test records for clear and delete checks.
6. Compare against `docs/ui/studio.html`, `docs/specs/*.json` and `docs/ui/studio/updates.md` (newest wins), with current behavior from `docs/engineering/local-history.md`. Check light and dark appearances, keyboard focus, readable labels, clipping at the actual guest size and accessibility output. Check that the open menu never exposes a locked preview. Record missing device, permission and signing coverage explicitly.

## Limits and cleanup

- Check permission dialogs by owner and text. A grant to Tart's guest agent does not authorize CopyNest or the host. Ask through the interactive UI for a genuinely necessary new grant. No credentials, real clipboard content, signing identities or Keychain deletion. If key access fails, preserve the vault and check Retry and Quit.
- The sharing policy is a best-effort OS hint. Debug accepts a temporary opt-in. The Release app omits the override. Do not persist a bypass or assume a window is invisible.
- Quit only the instance started for this test. Restore changed appearance and synthetic fixtures where appropriate. Stop the job's own guest via the launcher. Store only reviewed app-window evidence with the candidate identifier, observed result and remaining checks.

---
name: copyfrost-tart
description: Verify a reviewed Swift CopyFrost candidate in its dedicated headless Tart guest, including offline dependency checks, native keyboard and pointer flows, synthetic screenshots and shutdown evidence.
---

# Verify CopyFrost in Tart

Use the installed `macos-sandbox` helper through `scripts/copyfrost-vm`. Read `docs/engineering/copyfrost-tart.md` for the handoff contract, tested commands and UI scenarios. An inventory request only needs status. Start a guest for an authorized test after matching the candidate to its brief.

- Reserve one job with the manager. Use `copyfrost-mac-test` for the package, native fixture and upgrade checks. The disposable `copyfrost-mac-ui` is normally absent. Recreate it only for an authorized first-launch check of the actual app using the instructions in `docs/engineering/copyfrost-tart.md`. Use the default guest for UI tests and screenshots. Never run both guests at once. The launcher passes `--headless`. Keep the shared base and the other-project project VM untouched. Busy exit 75 means defer this job. Preserve an existing session and do not change another project’s lock or guest.
- Verify guest readiness, console, usable disk, no host shares and no usable IPv4 or IPv6 default route. Reject credentials, real clipboard inputs, signing identities, host configuration, private home files and any unreviewed archive. Use the guest agent to transfer only reviewed inputs. Check digests and selected file modes before running.
- Use one heavy build, two Swift jobs and reusable verified offline dependency snapshots. Record selected test names and real result counts. Check the Release product separately from a SwiftPM test or unsigned Debug app. Do not claim desktop coverage from a view-model test.
- For UI, verify the actual display size, app identity and guest permissions. Use guest-only synthetic input. Check before and after each interaction. Pause at a new consent prompt unless covered by the current authorization. Use a Debug-only process argument for synthetic visual evidence and a separate launch without it for capture-policy checks.
- On completion or failure, quit instances you launched, restore transient appearance settings and verify the debug override is absent. Export only approved screenshots and metadata. Never execute guest-returned files on the host. Stop the guest if this job started it and verify the final status. Preserve unrelated work and report an unconfirmed shutdown.

Return the receipt specified by `docs/prompts/copyfrost-delivery.md`. Separate observed results, unverified devices and testing limits.

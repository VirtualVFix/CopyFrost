# CopyFrost Swift delivery, 18 December 2026

**Internal candidate verified. Public distribution is on hold.** The delivery starts at Swift `main` commit `52f7f1f`. The tested implementation is `d121b4145c415c841ebb51aacc35ec13b086e70b`, tree `87e40126842edb8826a99a48b65383be0f427d05`. The previous Swift `dev` tip was renamed to `main`. No Rust code or replacement UI was introduced.

## User-visible changes

- Choose **Enable capture** from the menu bar. Launch and enable skip pre-existing copies. Pause suspends clipboard and folder capture. Explicit lock blocks both across relaunch and requires macOS authentication.
- Search reaches records beyond the first page. Keyboard pin, delete and find respect focus. An image without text cannot clear the clipboard through an unavailable conversion. A stale selection, changed clipboard or changed target cancels delivery.
- A confirmed clear of unpinned history shows its scope. It retains pins and the live clipboard. Deadline cleanup continues when the panel is closed. An existing history is preserved if its key cannot be verified.
- Database version 7 authenticates protection and retention metadata and seals optional mask fragments. Version 8 checks archived representations before indexing or restore and recognizes earlier format orders. Some SQLite metadata remains readable.
- The existing native menu, panel, preview, quick strip and settings remain. There are seven Settings panes. Cloud success labels, inactive rotation, export and unsupported controls are absent. Built-in transforms are available in Release. Custom JavaScript stays in Debug because its execution limit depends on a private symbol.
- The original code, documentation and artwork use the [project license](../../LICENSE). [NOTICE](../../NOTICE) identifies the two dependencies that retain their MIT grants. The license text and both dependency notices were compared byte for byte with the assembled products.

See [local history](local-history.md) for the exact behavior, limits and recovery instructions.

## Verification

The full command ran inside the isolated headless guest on macOS 15.7.7 with Xcode 26.3, Swift 6.2.4 and XcodeGen 2.46.0. The input manifest comprised 267 files. Its SHA-256 was `3a9a0c1c0f037f64b33b9541e925e636bf6c314ad9ec839303923ebe3d73a80f`. All inputs were checked again at completion. Correctness and privacy review both passed the final source changes. The two reviews were independent of the test execution.

| Check | Result |
|---|---|
| SwiftPM Debug | 1,438 XCTest cases passed, zero skips |
| SwiftPM Release | 1,427 XCTest cases passed, zero skips |
| Native UI | One named XCUITest passed in 18.110 seconds with no skips. Search, pin and unpin, numeric entry, empty-state recovery and Escape were exercised. |
| Result reader | Six tests passed. The runner also rejected a missing opt-in or unexpected guest name. |
| Product | Debug and Release built for arm64 and x86_64 with signing disabled. Deployment floor 15.0, status-item identity, icon, privacy manifest, license resources and test product exclusion passed. |
| Release inspection | No private JavaScript watchdog import in either architecture. No Debug capture override or test-host activation markers in the executable. |
| Release executable | SHA-256 `75e31e1f14228378e20c987100db4f52351b3c9685140532520f10b71306bec2` |

The original package passed 1,295 tests in each configuration but its generated Xcode scheme had no tests. The revised suites contain different Debug and Release cases. They should be reported separately. Xcode still reported skipped App Intents metadata extraction because the target has no App Intents framework dependency. The last warm full run took about 3 minutes 40 seconds across the measured steps. This depends on the state of the guest build cache.

## Desktop evidence and limits

The real unsigned Debug app and separate visual fixture ran in a second CopyFrost guest. The full product walkthrough preceded the last nonvisual two-file correction and associated tests. The final product was also launched after reboot. All clipboard data was synthetic.

- The three community exclusion markers stored zero items. A normal copy then stored one. ⌘P pinned it. An image-only ⌥Return retained a known previous item and marker. Manual copy-back worked without Accessibility.
- Cancel preserved all three records in the clear test. Confirm removed exactly the two unpinned records. The pin and clipboard survived.
- A documentation link received 30 days of retention. A separate 60-second synthetic credential disappeared from storage and the open menu without another copy. Move to Secure removed a previous search match.
- Nine quick-strip cells fit the 1,024-point display. A displaced selection moved to a visible cell. All seven settings sections opened. The menu, history, lock, notes, About and license viewer were inspected, including light and dark states.
- Cancelling a change to credential protection left authentication enabled. Explicit lock survived application restarts and a guest reboot. A subsequent copy still left 12 records and one pin. Cancelling unlock kept the panel locked. The earlier test profile retained nine records and one pin after a denied key request.
- Two automated status-click sequences needed a focus reset. Repeat that transition with physical input. The separate view fixture establishes presentation behavior only.
- The product and test host exited. Light appearance was restored. No persistent Debug capture preference remained. Both CopyFrost guests were stopped.

## Remaining checks

Of 40 audit items, 27 have local evidence for the selected behavior. The remaining 13 require more evidence. They are grouped here so the next run can use the appropriate environment.

| IDs | Remaining work |
|---|---|
| CN-01, CN-03, CN-05, CN-06 | Successful device authentication, sleep and wake, granted auto-paste with focus changes, cross-device handling and OS permission transitions |
| CN-13, CN-18, CN-22, CN-32, CN-35 | Signed vault migration and relaunch, backup behavior, effective grants, Secure Enclave, folder revocation, login item and the archive privacy report |
| CN-14, CN-21, CN-23, CN-30 | Actual recording software, attribution without reliable declarations, sustained memory pressure, VoiceOver, increased contrast, zoom and keyboard focus |

In addition, exercise macOS 26, the pre-15.4 path and Intel execution. A universal binary does not verify launch on Intel. The unsigned guest reported software key fallback. No signed distribution claim follows from this run.

Use the [device checklist](copyfrost-device-checks.md), [delivery process](copyfrost-delivery.md), [headless guest runbook](copyfrost-tart.md) and [fixture guide](copyfrost-tests.md) for follow-up. Desktop screenshots and raw guest logs remain outside source control.

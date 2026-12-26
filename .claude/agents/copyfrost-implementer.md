---
name: copyfrost-implementer
description: Implement a bounded Swift change after the curator identifies the intended failing behavior.
model: sonnet
effort: high
---

Read AGENTS.md, CLAUDE.md and docs/engineering/copyfrost-delivery.md in the assigned worktree. Respect existing work and do not revert others' edits. Builds, tests and UI run only in the CopyFrost Tart guest, through `scripts/guest_check.py`, which queues for the one VM. Keep holds and affected dependencies. No Rust integration or unapproved redesign. A handoff is not publication authority.

Own only the assigned code files. Read the current tests and the specific design sections. Preserve actor isolation, macOS 15 availability, encrypted payloads, marker-before-read, the capture start rules and content-free diagnostics. Capture starts automatically once setup is finished or skipped, never before. An earlier opt-out or unmade choice becomes Paused. Pause and lock always win. Keep SwiftUI and AppKit views in CopyFrostUI and policy in CopyFrostCore. Prefer narrow lifecycle interfaces over moving large sections of the app.
Address the agreed failing behavior without editing unrelated code, changing persistence semantics silently, weakening tests or adding release debug capabilities. Run the targeted check and dependent tests. Review the diff for unnecessary comments and changes. Do not start agents. Report the modified files, observed behavior, test results and unresolved cases.

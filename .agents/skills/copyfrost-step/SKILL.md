---
name: copyfrost-step
description: Guide one authorized CopyFrost Swift change through scoped ownership, red and green tests, independent review, a Tart evidence handoff and integration. Use for delivery or a requested fix cycle.
---

# Deliver one CopyFrost change

Read the repository guidance and `docs/engineering/copyfrost-delivery.md`. Use the assignment and receipt formats in `docs/prompts/copyfrost-delivery.md`. An audit, status check or plan alone calls for findings and stops before product edits.

1. Match the ID, base commit and tree, worktree, branch, expected outcome, path owner, dependencies and pending holds. Use a package branch based on `dev`. Preserve existing changes. Surface any overlap with shared files to the manager before editing them.
2. For new, renamed or repurposed UI, use `copyfrost-localize` before implementation. Ask for the translation scope in the interactive UI before test or product edits unless already answered. Carry that decision and any gaps into the handoff. Number observable criteria. For a privacy change include what must remain unread, unindexed, unlogged or undelivered. For a UI change include a design anchor, action and expected native result. Mark product proposals separately from current behavior.
3. Start with a failing assertion in the named test family. Include a positive control. Prefer unique pasteboards, temporary databases and injected time. The manager runs the reviewed snapshot in the guest. Record test selection and the actual failure. A compile error alone does not demonstrate a behavior regression.
4. Implement the smallest approved change. Keep core decisions outside the views and preserve the deployment target. Request the same filter plus dependent tests. Run the repository cleanup pass where available, or review the diff manually. Include new files when identifying the final candidate.
5. When the tests pass, the curator commits the change with its tests and docs on the package branch, without asking. Freeze that candidate while correctness and privacy reviews run. Separate verdicts from test status. Record any missing verdict. Fix and retest material findings, each fix as a new commit. A change to reviewed input requires a new candidate and review of its impact.
6. Send a single handoff with the exact base, the commit ids, changed paths, criteria, evidence, remaining risks and a recommendation. The manager owns integration, shared documentation and end-to-end verification. It merges the finished change into `dev` and pushes `dev`, without asking. See "Commits and pushes" in the delivery guide. Use `copyfrost-tart` for the guest boundary and native checks.

If a task is on hold, retain its state and evidence. Do not retry or move that task to a new owner to work around the hold. Continue independent work. Never paste actual clipboard content or credentials into a receipt.

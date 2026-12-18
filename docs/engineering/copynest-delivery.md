# CopyNest delivery process

Use the [brief and receipt formats](../prompts/copynest-delivery.md) and [Tart runbook](copynest-tart.md). These instructions support authorized implementation. A request to review, plan or report leaves product files, licensing and publication untouched.

The [Swift delivery record](delivery-results.md) lists the last tested product, test counts, guest checks and outstanding device evidence.

## Ownership

The lead is the **manager** and integrating curator. The manager owns integration, shared files, the issue ledger, the guest queue and the release recommendation. A **curator** owns one scoped outcome in a worktree based on the verified Swift branch. A role is a responsibility. It need not be a continuously running agent. Delegate only when authorized by the current task and runtime. If a distinct review cannot be obtained, mark it pending.

- Reserve an integration branch and feature branches off the current Swift `main`. Inspect existing worktrees and local changes first. Avoid the unrelated Rust worktree, the ignored sandbox repository and existing user branches.
- Give simultaneous writers disjoint paths. Keep one named owner for `AppDelegate.swift`, one for `HistoryPanelViewModel.swift` and one for any schema migration at a time. Coordinate their contracts before coding. The manager can reserve shared wiring and apply small reviewed integration changes with their own tests.
- Use four isolated curator worktrees when assigned the full delivery. Capture owns pasteboard admission, classification and delivery. History owns storage, indexing and panel state. UI owns the other views. Verification owns native testing and packaging. Smaller tasks can use fewer curators. Count held assignments as occupied and stagger specialists according to actual capacity.
- The manager opens unfocused tabs in the verified CopyNest Herdr workspace. Match the Codex thread, model, effort and worktree before dispatch. Send work and collect replies through the Codex app-server API. Close only the specific task tab after accepting the final report and verifying that it is idle. Leave other sessions and worktrees intact.
- Use GPT-6.3 Astra high for curators, integration and correctness review, xhigh for independent privacy review, medium for test writing and routine implementation, and high for sensitive changes. Use GPT-6.1 Terra high for visual verification. Use GPT-6.2 Sol for build troubleshooting and cleanup at high effort or documentation at medium effort. Record the actual runtime settings. Do not silently substitute models or skip unavailable reviews.
- Specialists own only their explicit stage and files. Test writers add assertions. Implementers preserve those assertions. Independent correctness and privacy reviewers inspect an immutable candidate. A UI verifier compares actual windows and state. Curators consolidate reports, cleanup and task-specific documentation. Only the manager accepts an integration.
- Keep a private ledger outside the checkout for machine paths, session references and raw evidence locations. Project reports should contain only sanitized IDs, decisions, checks and links. Never attach actual copied content, credentials, Keychain material, raw logs, local accounts or unrestricted screenshots.

## Herdr and Codex handoff

For a new, authorized assignment, read the current workspace and tab inventory through the Herdr API. Check the CopyNest label and working directory. Inherited pane variables can point at another project. Save a private mapping from assignment to the new tab, pane, worktree and Codex thread. Never use a workspace ID from a prior run without checking it again.

- Create the tab with `herdr tab create --workspace "$workspace" --cwd "$tree" --label "$name" --no-focus`. Start Codex through `herdr agent start` in that new pane with the selected model, effort, isolated worktree and ordinary permission checks. Connect to the local app-server. Do not send the brief through terminal keystrokes.
- Match the thread through the Codex API by absolute directory, runtime identity, model, effort and idle state. Use `turn/start` or the Codex thread messaging tool for assignments and follow-ups. Read the resulting turns, preserve the verdict and compare the reported paths and input identity. A waiting prompt is a hold.
- After handoff, recheck the same workspace, task name, single assigned pane, worktree and idle thread. Close only that task tab with `herdr tab close "$tab"`. If the mapping has changed, preserve the session. Confirm the pre-existing tabs remain. No server shutdown, terminal prompt injection or background dispatcher is needed.

## One change

1. **Brief.** List user-visible behavior and exclusions. Identify the comparison commit/tree, ownership, dependent files, prior decisions, user holds, tests and acceptance evidence. A hold pauses the affected operation and dependents. Do not retry or delegate around it.
2. **Red.** Write a narrowly failing assertion before the change. Establish a positive control. For an existing audit case, reproduce it on the target baseline and align it to the agreed contract. Record the exact tested snapshot and intended failure.
3. **Green.** Implement the scoped fix. Test the same condition and affected callers. Use the existing cleanup skill if available, otherwise manually simplify the diff. Preserve meaningful comments about privacy boundaries or OS behavior. Keep the candidate frozen during tests.
4. **Review.** Reviewers independently check the whole change, new files, settings, dependencies, tests and failure paths. These reviews can overlap named tests on the same frozen tree. Each result names the candidate. A different tree, a textual “done”, a missing verdict or zero tests cannot close a task.
5. **Resolve.** Fix findings against a numbered criterion. Preserve reasoned disagreements. Ask the curator to resolve a repeated disagreement after two unsuccessful passes. Review changed behavior again. Defer optional refinements explicitly. Never close with unresolved data loss, privacy failure, broken required behavior or a missing required check.
6. **Integrate.** The manager reviews the complete delta and combines only accepted work. If the integrated tree differs, verify the impact again. Run `swift build` and `swift test` in the guest on each integrated candidate. Require affected desktop checks for changes to user-facing behavior. At a phase close verify Release tests, app builds and relevant cross-feature paths. Final gates include the agreed signing and device matrix.
7. **Record.** Retain per-criterion evidence and proposed doc updates. Keep the current feature sheet, design status and ledger consistent. Keep old evidence dated. Preserve ownership until a successful handoff. No automatic push, external message, PR, publication, credential installation, migration of a real vault or deletion of a worktree.

## Routing

| Change | Minimum named tests or evidence before the full run |
|---|---|
| Capture eligibility, types or policy | `CaptureCoordinatorTests`, `CaptureCoordinatorLogRedactionTests`, `PasteboardPollerTests`, classifier and settings families, ordinary copy plus all three excluded markers |
| Lock and delivery | `HistoryPanelLockTests`, `PopoverLockPolicyTests`, `PasteCoordinatorTests`, `HistoryQueryPasteRequestTests`, delayed completion and cancellation, foreground switch and keyboard fallback |
| Storage, lifetime and search | `ClipStoreInsertOrBumpTests`, `ClipStoreExpiryTests`, `HistoryQueryExpiryTests`, `SearchIndexTests`, `HistoryPanelSearchTests` and callers, large history, OCR ordering and restart |
| Keys and migration | `KeychainItemEngineUnitTests`, `MasterKeyDataProtectionMigrationTests`, `MasterKeyCreationRaceTests`, `SecureEnclaveFallbackMatrixTests`, failure states and signed relaunch evidence |
| Settings and UI | Affected settings, view-model and notice suites plus actual app windows in both appearances. A privacy-related label also requires checking the underlying operation. |
| Licensing or build graph | `AcknowledgementsTests`, full Debug/Release, actual resources and dependency notices, License selected from About, effective entitlements and symbol inspection |

Validate current test names with `swift test list` in the guest. Test names are starting points. Include new regression cases and dependent features. A skip needs a reason and a compensating check.

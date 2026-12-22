# CopyNest delivery process

Use the [brief and receipt formats](../prompts/copynest-delivery.md) and [Tart runbook](copynest-tart.md). These instructions support authorized implementation. A request to review, plan or report leaves product files, licensing and publication untouched.

The [native Swift verification record](native-verification.md) lists the current local candidate, test counts and device holds. The [earlier Swift delivery](delivery-results.md) documents the previous application walkthrough.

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

## Monitoring and recovery

Check the assigned Codex turn as well as Herdr's pane state. A tab can be idle or done after a failed turn. Match the workspace, worktree, tab, single pane, Codex thread, model and current turn before dispatch, recovery or closure. Retain the last accepted snapshot independently of the session.

- For an ordinary process or connection failure, check whether the original thread is still running. Reconnect to that thread when possible. A lost response is insufficient evidence to repeat a mutation. Check the files, last completion and tests first. If the process has exited, restart it in its own tab with the same model and permission profile. Send a scoped continuation through Codex only after confirming the prior attempt stopped.
- For a provider policy rejection, preserve the affected turn and mark its verdict missing. Record the reported category and the last confirmed operation without speculating about which line caused it. Restarting a process does not grant authorization. Keep the affected operation on hold. Separate permitted assignments can continue in the same session.
- For an approval dialog, leave the original decision attached to the exact action. Never forward a terminal keystroke as approval. Ask the owner in the interactive UI only for a concrete missing decision.
- For peer review, split authorship explicitly. Keep an initial finding open until its corrective change has an identified test or manual check. Cite the tested and reviewed input manifests separately. A pass covering one finding cannot establish a full product pass.
- After collecting each handoff, recheck the worktree and idle thread. Close only the matching assigned tab. Verify all original user tabs remain and retain unresolved evidence for the manager.

The [Swift design acceptance map](design-acceptance.md) links each approved change to implementation paths, test files and an observable check.

## One change

Before the first implementation or test edit, check the brief for new or renamed UI and changes to existing meanings. Use [the localization workflow](localization.md) and its [interactive question and handoff](../prompts/localization.md). The manager collects one decision for the team and reports uncovered elements at close. An English-only change still needs this check.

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
| Translation and English copy | [Language acceptance checklist](localization.md), affected functional tests, explicit English and fallback tests, each requested locale and matched native evidence for changed controls and their peers. |
| Licensing or build graph | `AcknowledgementsTests`, full Debug/Release, actual resources and dependency notices, License selected from About, effective entitlements and symbol inspection |

Validate current test names with `swift test list` in the guest. Test names are starting points. Include new regression cases and dependent features. A skip needs a reason and a compensating check.

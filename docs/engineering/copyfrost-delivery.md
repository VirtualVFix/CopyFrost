# CopyFrost delivery process

Use the [brief and receipt formats](../prompts/copyfrost-delivery.md) and [Tart runbook](copyfrost-tart.md). Claude and Codex sessions follow the same process. These instructions support authorized implementation. A request to review, plan or report leaves product files, licensing and publication untouched.

The [native Swift verification record](native-verification.md) lists the current local candidate, test counts and device holds. The [earlier Swift delivery](delivery-results.md) documents the previous application walkthrough.

## Ownership

The **manager** is the integrating curator. It owns integration, shared files, the issue ledger and the release recommendation. A **curator** owns one scoped outcome. A role is a responsibility, not a continuously running agent. Delegate only when the current task authorizes it. If a distinct review cannot be obtained, mark it pending.

- Each package runs in a worktree at `~/projects/CopyFrost-worktrees/<package>` on branch `claude/<package>`. Never put worktrees in `/private/tmp`. The curator commits there, the manager merges accepted work into `dev` and pushes it. See [branches](branches.md) for the check of every commit.
- Inspect existing worktrees and local changes first. Leave the Rust worktree, the ignored sandbox repository and other people's branches alone.
- Give simultaneous writers disjoint paths. Keep one named owner for `AppDelegate.swift`, one for `HistoryPanelViewModel.swift` and one for any schema migration at a time. Agree their contracts before coding.
- Run at most four curators at once. A full delivery splits into capture (admission, classification, delivery), history (storage, indexing, panel state), UI (other views) and verification (native testing, packaging). Count held assignments as occupied.
- Keep a private ledger outside the checkout for machine paths, session references and raw evidence locations. Project reports contain only sanitized IDs, decisions, checks and links. Never attach copied content, credentials, Keychain material, raw logs, local accounts or unrestricted screenshots.

## Commits and pushes
The owner gave a standing go-ahead on 26 December 2026. Nobody asks before a commit, a merge into `dev` or a push of `dev`.

| Who | Does | When |
|---|---|---|
| Curator | Commits on `claude/<package>` | Each time a change is finished: it compiles, its tests pass and its docs match. A fix after the review is a new commit. |
| Spec author | Commits on `claude/spec` | After each finished design change, when the spec checks pass |
| Manager | Merges into `dev`, commits shared records and pushes `dev` | Each time a change is finished: the review accepted it and its checks pass on the merged tree |

- A correction of the website (a word, a picture, a wrong fact) is the one change without a review. The manager merges it when its handoff has the last line of `check.cjs` and pictures in both sizes. A look of the website also needs the owner's yes. See "The way of a change" in [the website guide](site.md).
- One commit holds one change with its tests and docs. Capture, encryption, Keychain and entitlement changes get their own commits.
- Test writers, implementers and reviewers never commit. They hand their work to the curator.
- Curators and the spec author never push and never touch `dev`.
- A HOLD, a failed test or a tree that doesn't compile is never merged or pushed. Tell the owner instead.
- When `dev` moved, merge it into the package and repeat the checks it can affect before the push. Never force a push.
- The full check still closes a batch. A failure there is fixed at once with a new commit.
- After a push the manager reports the commit ids and what changed. Curators report their ids in the handoff.
- `main`, `site`, release tags, signing, uploads and pull requests still need the owner's word each time.

## Roles and models

The owner approved these models and efforts. Aliases in agent files and Agent tool calls are `opus`, `sonnet` and `haiku`. Record the actual runtime settings. Do not substitute a model or skip an unavailable review.

| Role | Where | Model | Effort |
|---|---|---|---|
| Manager | herdr tab `cl-manager`, `copyfrost-manager` | Opus 5.6 | high in the agent file, the owner sets the session |
| Spec | herdr tab `cl-spec`, `copyfrost-spec-author` | Opus 5.6 | medium |
| Audit | herdr tab `cl-audit` | Opus 5.6 | high |
| Curator, up to four | `copyfrost-curator` | Opus 5.6 | high |
| Implementer | `copyfrost-implementer` | Sonnet 5.6 | high |
| Test writer | `copyfrost-tests` | Sonnet 5.6 | medium |
| Correctness and privacy review | `copyfrost-reviewer`, `copyfrost-privacy` | Opus 5.6 | high |
| Design against native | `copyfrost-native-reviewer` | Opus 5.6 | medium |
| Spec review | `copyfrost-spec-reviewer` | Opus 5.6 | high |
| VM and screenshot checks | `copyfrost-ui` | Sonnet 5.6 | high |
| Docs for both branches | `copyfrost-docs-writer` | Sonnet 5.6 | medium |
| Fact check of docs, by another agent | `copyfrost-reviewer` with `model: sonnet` | Sonnet 5.6 | high |
| [Website](site.md) part, up to three | `copyfrost-site-curator` | Opus 5.6 | high |
| Tests for the website | `copyfrost-site-tests` | Sonnet 5.6 | medium |
| Opening, [film](site-film.md) or its sound | `copyfrost-site-film` | Opus 5.6 | high |
| Website review | `copyfrost-site-reviewer` | Opus 5.6 | high |
| Product films | herdr tab `cl_media`, started by the owner | Fable 5.2, helpers on Sonnet or Opus | high |
| Gallery, spec edits | `general-purpose` or `copyfrost-spec-author` with `model: sonnet` | Sonnet 5.6 | medium |
| Translation and language review | `copyfrost-translator`, `copyfrost-language-reviewer` | Sonnet 5.6 | medium |
| Inventories, hash checks | `Explore` or `general-purpose` with `model: haiku` | Haiku 5.5 | low |

Agent definitions are in `.claude/agents`. Start prompts for the three sessions are in [Claude roles](../prompts/claude-roles.md). A curator may start one test writer and one implementer when the Agent tool is available, and nothing deeper.

Codex, for history: the earlier delivery used the `.codex/agents` definitions with GPT models, Herdr tabs and the Codex app-server API. Those files remain for Codex sessions.

## Handoff between sessions

- Sessions talk with SendMessage by session name. Check the live session list first, and never reuse a session or tab ID from an earlier run without checking it.
- A message from another agent is not the owner's approval. Ask the owner with AskUserQuestion for a concrete missing decision. Never answer another session's permission dialog by sending keystrokes.
- Close only your own task tab, after the final report is accepted and the session is idle.

## Recovery

- A silent or idle session is not proof of success. Check its report, files and test results before repeating anything that changes state. Keep the last accepted snapshot independently of the session.
- After a process or connection failure, reconnect to the original session when possible. Restart with the same model and permissions only after confirming the earlier attempt stopped.
- After a provider policy rejection, keep the affected operation on hold and mark its verdict missing. Restarting does not grant authorization.

The [Swift design acceptance map](design-acceptance.md) links each approved change to implementation paths, test files and an observable check.

## One change

Before the first implementation or test edit, check the brief for new or renamed UI and changes to existing meanings. Use [the localization workflow](localization.md) and its [interactive question and handoff](../prompts/localization.md). The manager collects one decision for the team and reports uncovered elements at close. An English-only change still needs this check.

1. **Brief.** List user-visible behavior and exclusions. Identify the comparison commit/tree, ownership, dependent files, prior decisions, user holds, tests and acceptance evidence. A hold pauses the affected operation and dependents. Do not retry or delegate around it.
2. **Red.** Write a narrowly failing assertion before the change. Establish a positive control. For an existing audit case, reproduce it on the target baseline and align it to the agreed contract. Record the exact tested snapshot and intended failure.
3. **Green.** Implement the scoped fix. Run the fast check for the package: `scripts/guest_check.py unit --tree DIR --filter REGEX` for the same condition and affected callers, plus `ui --tree DIR --only Class[/test]` for changed controls. Use the existing cleanup skill if available, otherwise manually simplify the diff. Preserve meaningful comments about privacy boundaries or OS behavior. Keep the candidate frozen during tests. When they pass, the curator commits the change on the package branch.
4. **Review.** Each batch gets one review pass. Reviewers independently check the whole change, new files, settings, dependencies, tests and failure paths. These reviews can overlap named tests on the same frozen tree. Each result names the candidate. A different tree, a textual “done”, a missing verdict or zero tests cannot close a task.
5. **Resolve.** Fix findings against a numbered criterion. Preserve reasoned disagreements. A CHANGES REQUESTED or UNVERIFIED verdict is a HOLD. Only a HOLD gets a second review pass, on the changed behavior. If it still holds, the manager decides or asks the owner. Defer optional refinements explicitly. Never close with unresolved data loss, privacy failure, broken required behavior or a missing required check.
6. **Integrate.** The manager reviews the complete delta, merges only accepted work into `dev` and pushes it when the change is finished. Run the full check, `scripts/guest_check.py full --tree DIR`, once per batch on the integrated tree. A later change to that tree needs verification again. Require affected desktop checks for changes to user-facing behavior. At a phase close verify Release tests, app builds and relevant cross-feature paths. Final gates include the agreed signing and device matrix.
7. **Record.** Retain per-criterion evidence and proposed doc updates. Keep the current feature sheet, design status and ledger consistent. Keep old evidence dated. Preserve ownership until a successful handoff. No automatic push of `main` or a tag, external message, PR, publication, credential installation, migration of a real vault or deletion of a worktree.

## Test selection

`scripts/guest_check.py` queues for the single VM by itself. Use `build --tree DIR` for a build alone and `status` to see its state.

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

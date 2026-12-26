# CopyFrost assignments and receipts

Use [delivery rules](../engineering/copyfrost-delivery.md) and [guest checks](../engineering/copyfrost-tart.md). Square brackets denote fields filled from the current assignment. The manager checks the source of each claimed result. A prompt does not authorize an external action.

## Manager briefing

For user-facing additions or renames, include the [language decision](localization.md) before implementation. Attach the locale coverage and missing-element report from that form to the integration handoff.

> Reconcile the current Swift main, integration base and tree, dirty files, prior evidence and owner decisions for [milestone]. Preserve local work. Return the ordered dependency list, owned paths and independent assignments within available capacity. Respect [hold or missing decision]. Keep the existing Swift design, macOS 15 floor and current history compatible. Schedule only authorized work. Reserve one guest job at a time. Record observed and missing gates separately.

## Curator assignment

> Own [ID and user outcome] from [full base commit, tree] in [worktree/branch]. You own [paths]. [shared files] belong to [manager or named owner]. Preserve all other edits. Criteria are [AC1…], including [negative condition] and [unchanged behavior]. Exclude [out of scope]. Read [specific design anchors and prior decisions]. Send the manager the proposed failing assertion, filter, candidate identity and required UI checks. Commit each finished change on the package branch. Return one reviewed handoff with the commit ids. Do not push.

## Test writer and implementation handoff

> Test writer, own [test files]. Demonstrate [observable rule] with synthetic input and a positive control. Exercise [delay, cancellation, denial or stale state]. Ensure the test fails for the agreed reason. Return its actual name and requested guest selection. Do not modify the implementation.

> Implementer, work from [verified red snapshot]. Fix [criteria] in [allowed paths]. Preserve the assertions, other owners' work, sensitive-data rules and existing UI. Return the diff, updated candidate identity, focused retests and any user-visible change. Explain any unresolved criterion.

## Independent reviews

> Correctness reviewer, compare [base] with [candidate] including new files, tests and build inputs. Trace [ACs] and affected callers. Check the real failure path and counterexample. Return severity, file and line, impact, missing evidence and a verdict. Do not edit the candidate.

> Privacy reviewer, independently trace [candidate] from capture through every access and restore path affected by [criteria]. Check protection on lock, denial, sensitive markers, retention, storage, notices, display and release configuration. Call out assumptions requiring signed or device evidence. Return an explicit verdict and the smallest verification needed. Do not edit the candidate.

## Desktop request

> Verify [candidate, digest, scheme/configuration] in the CopyFrost clone against [HTML anchors]. Perform [interactions and negative controls] on fresh synthetic data. Report UI and resulting state separately. Capture only approved windows. Check keyboard, appearance and permissions, restore temporary test state, quit and report guest ownership and shutdown. Never grant a new system permission implicitly.

## Integration handoff

Use one row per gate. Required fields follow.

```text
Task and acceptance criteria
Owner and owned paths
Base commit and tree
Candidate commits and tree or immutable snapshot digest
Inputs changed after review
Guest, OS, SDK, configuration and architectures
Red assertion and positive control
Green command, selected, passed, failed, skipped, exit and evidence
Correctness and privacy verdicts with reviewed identity
Desktop action, before, expected, actual and sanitized evidence
Integration tree, full tests and unsigned or signed build result
Outstanding holds, limitations and release consequence
App quit, debug override absent, guest ownership and final state
Next owner and proposed documentation changes
```

## Worked assignment for the first bug

> CN-04. With an image-only row selected, a plain-text action must leave a pre-existing guest clipboard item unchanged. Check ⌥Return and the row menu. Verify no synthetic paste event on failure and a normal text copy with Accessibility denied. Own `Sources/CopyFrostCore/Security/PasteCoordinator.swift` and `Tests/CopyFrostCoreTests/PasteCoordinatorTests.swift`. Coordinate row eligibility and app error handling with the UI and integration owners. Use the existing design sections 2 and 6. Start with `PasteCoordinatorTests|HistoryQueryPasteRequestTests` and the new regression. Record a missing or skipped focus test separately. The audit's verified base is `52f7f1f3e8adb48fee08310139b704d45adc9fa9`, tree `6f4451a49b04e5d7cc095d046cef24e06bbab703`. Reconcile a newer base before starting. This example is not an active assignment.

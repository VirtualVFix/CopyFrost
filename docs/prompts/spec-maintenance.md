# CopyFrost specification prompts

Use the [maintenance guide](../engineering/spec-maintenance.md). Replace bracketed details with the assignment. The author role is `copyfrost-spec-author`. The independent read-only role is `copyfrost-spec-reviewer`. These prompts confer no publication, execution or delegation authority.

### Create a screen or control

Use $copyfrost-ui-spec for [screen, state or task]. Trace [control] from [entry points] through success, cancellation, failure and recovery. Compare the latest owner direction [decision] with the gallery, Swift and available evidence. Preserve the approved visual baseline. Add a live example, element description, parent path, accessibility behavior, workflow and matching checks in [owned files]. Link the underlying app policy. Report any difference between the target and current app.

### Create an app specification

Use $copyfrost-app-spec for [whole app or subsystem] on [candidate]. Inventory targets and public entry points. Follow one synthetic event from admission through state, persistence and visible output. Trace alternate paths, privacy boundaries, timing, rollback and recovery. Diagram each material state transition. Link Swift predicates, tests, relevant UI records and component documents. Identify missing or outdated evidence. Deliver a coverage table and list areas that have only historical documentation.

### Update an existing spec

Use [skill] to update [IDs] for [change]. Compare [old evidence] and [new candidate]. Keep stable IDs. Trace dependencies in both directions, including shared controls, defaults and fixtures. Update only affected records and diagrams in [paths]. Test a changed path and an unchanged neighbor. Rebuild the generated snapshot if its inputs changed. Report differences and verification gaps.

### Correct a contradiction

Use [skill] to investigate [claim] against [counterexample]. Establish the owner’s intended behavior separately from today’s implementation. Identify which source is stale. Reproduce the smallest failure with synthetic data. Correct [authorized artifacts], retain dated historical evidence and add a check that distinguishes the old and new outcomes. Keep product changes outside this assignment.

### Audit independently

Review [IDs and candidate] read-only using [skill]. Start from the owner’s decision and reconstruct the behavior without relying on the author’s summary. Check state transitions, inputs, current handlers, nearby paths, diagram destinations and negative cases. Test whether a privacy or data-loss claim is supported. Rank discrepancies by effect, cite the controlling evidence and name the smallest correction. Separate missing evidence from demonstrated errors.

### Handoff

- Candidate, changed inputs, stable IDs and exact scope
- Owner decision, current behavior and remaining differences
- Entry → action → result, cancellation, counterexample and recovery
- Sources, test references, actual checks run and outcomes
- Missing coverage, unresolved native or platform checks and language gaps
- Generated artifacts and any shared integration work left to the manager

# Maintaining CopyFrost specifications

Open the [design studio](../ui/studio.html#match-history) directly in a browser. Use the screen list for a fresh fixture. Follow controls inside the desktop to retain sample state across actions. **Try** runs the example. **Inspect** selects without activating. Use **Tree** for nested or disabled controls, **Workflow** for paths and the last ten interactions, **Notes** for design decisions, app behavior and test references. Fit scales a desktop canvas. Measurements are CSS pixels before zoom. Reload resets the examples.

## Choose the task

| Request | Starting point | Output |
| --- | --- | --- |
| Create a UI spec | `$copyfrost-ui-spec` | Screen, element, state transitions, inspectable example, test |
| Create an app or component spec | `$copyfrost-app-spec` | Capability, call chain, data ownership, invariants, lifecycle, evidence |
| Update | Retain existing IDs and identify changed dependencies | Affected records, diagrams, scenarios and evidence |
| Correct | Reproduce the discrepancy and identify the authoritative decision or behavior | Before and after with a counterexample and regression check |
| Audit | Read the exact candidate and check the relevant paths | Findings only, with missing evidence separated from defects |

[Assignment and review prompts](../prompts/spec-maintenance.md) can be used by a single author. When delegation is authorized, assign narrow inputs to `copyfrost-spec-author` and give `copyfrost-spec-reviewer` the same frozen candidate independently. One owner rebuilds the shared snapshot. Project agent and skill definitions are discoverable in a new session. Existing native verification roles retain their responsibilities.

## Establish evidence

Use the latest explicit owner decision for the intended outcome. Identify older designs it supersedes. For the live baseline compare [approved decisions](design-acceptance.md), [Paper Nest checks](paper-nest-plan.md), [corrections](../ui/design-refresh.md), [walkthrough](../ui/swift-review-notes.md) and [CopyFrost](../ui/copyfrost.html). Retain historical screenshots as dated evidence. The [current studio updates](../ui/studio/updates.md) supersede earlier choices. CopyFrost is the name of the design, the Swift package and the repository.

For actual behavior follow the current Swift implementation. Record the branch, revision and relevant local differences in the handoff. Compare [architecture](../design.md), [component docs](../components/README.md), [UI spec](../ui-design.md), [control mapping](../ui/ui-tech-spec.md) and [feature status](../feature-implementation.md) against the source before reusing them. Keep intended behavior, observed code paths, executed tests and desktop evidence separate. Report conflicts with stable IDs. Do not copy raw sessions, personal paths or clipboard values into specs.

## Maintain the inputs

- Place connected records in `docs/specs/<area>.json`. Use the [history example](../specs/history.json). Keep a stable `app.<area>.<behavior>` or `ui.<area>.<surface>` ID, title, current behavior, design target, invariant and an observable example. Provide arrays of related IDs, scene IDs, source and test references. Each reference is a pair of repository path and distinctive source fragment. Prefer symbols and decision predicates over line numbers. With no test, use an empty tests array and a specific `testGap`. A background capability can have an empty scenes array.
- For a whole-app pass, reconcile the inventory with Package.swift and packaging, including the transform service. Trace first launch, settings changes, input admission, classification, privacy, retention, search, preview, delivery, export, logs, updates and shutdown. Mark disabled or speculative paths. For each boundary document owner, input, output, authorization, data lifetime and failure. Update the corresponding component detail where in scope. Count capabilities separately from the file inventory.
- For a UI pass name the route, surface, container, element, binding, target, visible and spoken labels, dimensions, typography, keyboard operation and empty, selected, disabled, locked and failure states as relevant. Check focus after cancellation and changes to adjacent surfaces. Follow [localization](localization.md) before changing any UI. English is the fallback for each element.
- Edit `docs/ui/studio/adapter.js` and `desktop.css` for the integrated desktop, `spec.js` for action explanations and diagrams, `studio.html`, `studio.js` and `studio.css` for the inspector. A flow node uses `label|scene`, with a leading `?` for a branch. Order specific matches before general patterns. The live tree traverses open shadow roots. Check the same action on different surfaces before sharing wording.
- The builder reads `docs/ui/studio/base.html`, the interactive page of 23 December without its older screenshots. It is in git, so a fresh clone or worktree can build the studio. Change it through the studio modules and leave the file itself alone. The full page `docs/ui/activities.html` stays out of git, and the studio no longer needs it.
- The [builder](../ui/studio/build.py) imports the working galleries and applies the studio-specific changes. Keep legacy pages available. Update a changed hook against the new source and verify the resulting action. Apply scoped changes in the studio modules for strip layout, Custom lists, cleanup and identity. Add each change with a live route to `updates.md`. Edit the inputs and regenerate `snapshot.js`. This generated resource keeps local file access working without a server or network request.

## Example across layers

[Storage warning](../ui/studio.html#menu-full) → [Cleanup](../ui/studio.html#cleanup) → [Review](../ui/studio.html#cleanup-confirm).

```mermaid
flowchart TD
  A[Distinct capture] --> B{Write succeeded?}
  B -->|Yes| C[Purge expired unpinned records]
  C --> D{Above unpinned limit?}
  D -->|Yes| E[Remove least recently seen unpinned records]
  D -->|No| F[Refresh History]
  E --> F
  B -->|Out of space| G[Pause new saves]
  B -->|Other error| H[Handle write failure]
  G --> I[Retry storage probe]
  I -->|Still full| G
  I -->|Writable| J[Recheck setup state, lock and pause]
  G -->|Optional| K[Settings / Clean Up History]
  K --> L[Review exact selection]
  L -->|Cancel| K
  L -->|Protected| M[Confirm protected removal]
  M -->|Cancel| K
  M -->|Confirm| N[Recheck access and membership]
  L -->|Ordinary confirmation| N
  N -->|Stale| K
  N -->|Current| O[Commit exact selection and show receipt popup]
  O --> I
```

The Settings placement is the proposed UI. Swift shows Clean Up History as a Settings pane. The fixture simulates storage recovery. Source anchors and sample decisions are in the [history records](../specs/history.json).

## Verify and hand off

Run from the root with Python 3.10+ and Node with jsdom 26.1.0 available. A temporary install keeps dependencies outside the project.

```sh
python3 scripts/check_specs.py --inventory
# After authorized changes to studio inputs or specification records
python3 docs/ui/studio/build.py
python3 scripts/check_specs.py
test_tools=$(mktemp -d)
npm install --prefix "$test_tools" --ignore-scripts --no-audit jsdom@26.1.0
NODE_PATH="$test_tools/node_modules" node docs/ui/studio/test.cjs --all
```

The Python check detects missing anchors, duplicate IDs, broken record links and a stale snapshot. A matching string cannot establish that its behavior is unchanged. Read changed handlers and tests. The inventory counts direct references in the new records only. DOM checks exercise navigation, inspection and cleanup with synthetic records, check diagram and record destinations, and open the catalog. Omit `--all` for focused checks. Inspect real rendering, scrolling, focus, appearance, scale and keyboard access separately. Follow [Tart guidance](copyfrost-tart.md) for authorized native checks. Report exact test counts only for a matching run and keep hardware, signing, accessibility, localization and device gaps explicit.

## Review policy and coverage

After updating specifications, use the [interactive owner choice](../prompts/spec-review.md) once for the completed batch. An app review automatically includes a specification review. [Real-app UI comparison](native-design-review.md) is a separate requested operation. The project skills are `copyfrost-spec-review` and `copyfrost-native-review`.

With jsdom on NODE_PATH, run `python3 -B scripts/check_specs.py --coverage` for a read-only inventory of scene links and stated test gaps. Run `python3 -B scripts/check_specs.py --review` to include all studio regressions and reject unlinked scenes. Run `python3 -B scripts/test_review_tools.py` for negative controls. Check the command exit status including teardown. If the builder fails, a previous snapshot can be tested independently but it cannot certify new inputs.

Interpret coverage at three levels. A scene link identifies its owning capability. A source anchor names supporting code. A recorded test result describes behavior on a specific candidate. None of these alone establishes complete control coverage or native parity. Report proposed migrations, missing native evidence and verified defects separately.

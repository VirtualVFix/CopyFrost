---
name: copynest-ui-spec
description: Create, update, correct or audit CopyNest screen and element specifications, live design studio examples, control trees and workflow diagrams. Use for design documentation and prototype work, including differences from Swift.
---

Read the checkout’s AGENTS.md and CLAUDE.md, then docs/engineering/spec-maintenance.md. The task determines whether to edit or report. Use the UI brief in docs/prompts/spec-maintenance.md when useful.

1. Identify the screen ID in docs/ui/studio.html and the actual control binding in Inspect. Record the parent path, trigger, target value and state. A label shared between History, Quick strip and the status menu can have different handlers. Follow keyboard and menu entry points as well as clicks.
2. Resolve intent with the owner’s latest correction, design-refresh.md, the approved decisions and the live gallery. Use CopyFrost as the current design identity and check docs/ui/studio/updates.md for corrections that supersede older examples. Preserve the Swift project name and license references. Trace current behavior through CopyNestUI → CopyNestApp → CopyNestCore. Record conflicts explicitly. Never infer native verification from a rendered sample.
3. For changed visible or spoken UI follow copynest-localize before mockup changes. Preserve any exact owner decision. For controls specify geometry, appearance, accessibility, input, conditions, focus, cancellation, failure, recovery and observable results. Use the linked app record for policy. State what remains unchanged.
4. Edit the maintainable inputs listed in the maintenance guide. Update the action description and workflow together. Keep the tree derived from the live DOM, including nested components. For corrections exercise the counterexample and adjacent controls. Rebuild and run the relevant checks. Report exact scope, English fallback, translations deferred by element and locale, unmeasured visuals and unresolved native differences.

A studio change is finished only when the specs say the same thing. Every change to what the studio shows or does, down to a color or an icon, needs all of these in the same commit:

- The `docs/specs/*.json` record that owns the behavior. State the rule for every screen and state it covers, not only the example scene. Put the new design in `target` and what Swift does today in `current`.
- The notes in `docs/ui/studio/spec.js`: the screen rule and the action description.
- A row in `docs/ui/studio/updates.md` with a live route.
- A studio test, linked from the record's `tests`.
- The rebuilt `docs/ui/studio/snapshot.js`.

Check every scene that shows the changed element, not just the one named in the request. A change that only repairs the studio page itself, such as its encoding, needs no record. Say so in the handoff.

After completing a spec update, use the interactive review choice in docs/prompts/spec-review.md once for the whole change. Every app review includes copynest-spec-review automatically. Only an explicit real-app comparison calls for copynest-native-review and the separate guest procedure.

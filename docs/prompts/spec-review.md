# Specification and native UI review prompts

## Owner choice after updates

Use the interactive question UI once after a batch of specification edits. Summarize changed areas and checks already completed. Do not infer approval from a default answer. An earlier explicit request to review this same update counts. Do not ask again as part of applying review fixes.

> The updated [areas] specifications are ready. Which additional review should I run?
>
> 1. Review the changed specifications and connected workflows
> 2. Review all application and UI specifications
> 3. Skip the additional review this time

An unanswered question leaves the additional review optional. Complete the authorized work and note what remains unreviewed. A request to review the app automatically includes review of its specifications. Do not ask this question before that review. A real-app comparison requires a separate explicit request. An app review alone does not start a VM.

## Specification reviewer

Use `$copyfrost-spec-review` for [candidate and scope]. Reconstruct user intent from the latest decisions. Compare exact specification records, studio controls, workflows, Swift handlers and tests. Check whether current behavior is represented accurately even when the target differs. Follow linked settings into Setup, Reset, cancellation and re-entry. Use synthetic data for adverse cases. Report findings without editing files.

## Real-app comparison

Use `$copyfrost-native-review` to [prepare a comparison / inspect supplied evidence / run the actual product in the dedicated guest] for [candidate, scene IDs, macOS, appearance and language]. Follow the [product review guide](../engineering/native-design-review.md). Record the same starting state and the actual keyboard or pointer action on each side. Compare resulting content, geometry, focus and privacy. Report mismatches and evidence gaps separately. Include specification review automatically when reviewing the app.

## Review result

- Input identity, scope, latest decision and evidence type
- Each finding with severity, ID, affected state, steps, expected behavior, observed result, impact and source location
- Suggested correction, adjacent states at risk and missing regression checks
- Actual checks and counts, linked scene coverage and outstanding gaps
- Native app versus test-host evidence, exposure controls, accessibility, English fallback, translations and device holds

Keep personal paths, real clipboard content, raw session logs and private screenshots out of project reports. Delegate the independent read-only passes to `copyfrost-spec-reviewer` and `copyfrost-native-reviewer` only when authorized. Never claim independence for a self-review.

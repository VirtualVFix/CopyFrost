# CopyFrost localization prompts and handoff

Use with [the checklist](../engineering/localization.md) and [language guide](../engineering/language-guide.md). Fill in the bracketed fields from the actual assignment. Only the lead asks the owner. These prompts do not grant delegation, publishing, testing or translation authority.

## Interactive decision before implementation

Use `functions.request_user_input_async` or the available interactive question UI. Include added and renamed elements even if the implementation reuses an existing string. State the surface, before/after, effect and the exact language set. If different controls need different decisions, group them by surface in one call. Do not send a terminal prompt. Never assume a preselected option was submitted.

Build the options from the [project languages](../engineering/language-guide.md#project-languages). Keep the launch plan and full list separate. Include any relevant regional choice in the same interactive question when the request leaves it open.

Example for an ordinary feature request, using a hypothetical edit:

> I’m adding “Copy link” to Preview and renaming “Remove” to “Remove from History” in the row menu. The second action keeps the original file. English is the default. Which of these should I translate as part of this change?
>
> 1. English only now, list both for the next release
> 2. Translate both into German, Japanese, French, Spanish, Simplified Chinese and Korean
> 3. Translate both into those six plus Russian, Italian, Traditional Chinese, Portuguese and Dutch
> 4. Choose specific elements and languages

Use the answer as the scope. A custom answer such as “German for Copy link only” authorizes that exact pair. If the owner selects the last option without specifying details, collect the missing selection interactively. During release preparation offer the approved release languages first. If the owner already explicitly covered these elements and languages in the request, use that answer once. Ask for uncovered additions, including any found mid-task. Hold only undecided work.

## Brief for a source audit

> Read the current Swift checkout, English baseline, release scope and [audit](../engineering/english-copy-audit.md). For [screen and states], follow each label to the action and each notice to its cause. Compare inputs, visible and spoken results, cancellation and related control families. Flag grammar, boilerplate, mistranslation risks, conflicting terms, inaccessible text, hard-coded strings and tests that lock in mistakes. Return ranked findings with path, suggested copy and test impact. Keep this pass read-only.

## Brief for copyfrost-translator

> Work only on [locale, surface, stable IDs, assigned paths] at [base and snapshot]. The owner selected [scope] for [release or explicit request]. Review the relevant language guide with [design and native references]. For each control, verify the actual action, object, state, alternative outcomes and placement. Draft the phrase a native Mac user would expect, then check it against the English contract, other occurrences and known constraints. Preserve approved placeholders, shortcuts and privacy boundaries. Submit the proposed strings or edit only the assigned resources, as specified by [assignment]. Surface any ambiguity before committing to a meaning. Include singular/plural and failure examples with synthetic arguments and expected spoken text. Report missing keys, fallback and peer fit risks. Keep all other changes intact.

For parallel language work on one catalog, each translator returns proposals and a single assigned integrator edits the file. Recheck the integrated result for lost translations and stale values.

## Brief for copyfrost-language-reviewer

> Read [locale and screen] in [immutable candidate] in context, first without the source text. Predict the result of each action. Then compare with the current English, actual handler, tests and a matching localized Mac control. Check punctuation, grammar, register, natural wording, action versus state, quantities, shortcuts, accessible names, clipped qualifiers and repeated boilerplate. Test ambiguous pairs such as Copy/Paste and Lock/Mask. Supply a correction and the reason for each finding. Report the exact terms compared, language confidence, unresolved native-speaker questions and evidence gaps. Keep this pass read-only.

## Brief for existing test and UI roles

> Tests: for [IDs and languages], add independent expectations for English, each authorized locale and missing-key behavior. Reproduce [gap] with a positive control before product edits. Show that the wrong action or fallback fails the relevant test. Keep behavioral and privacy coverage. Update the guest test selection and validator when adding or renaming native cases. Return named selections and expected results to the manager.

> UI: use [candidate, authorized guest evidence, design anchor] to compare [states, widths, appearances, locales] across the shared style family. Record actual font, inset budget, alignment, truncation, wrapping, keyboard focus, accessibility text and resulting action. For each issue specify the smallest shared correction and all affected peers. Repeat the comparisons on the fixed candidate. Keep keyboard, pointer, spoken and signed evidence distinct.

## Acceptance examples for the lead

| Request or event | Expected handling |
|---|---|
| “Add an icon-only action to Preview.” | Ask about its English tooltip and accessible label before editing. |
| “Translate only the existing General pane into German.” | Use that decision. Check reused controls without expanding translation scope. |
| “Build Release to reproduce a crash.” | Run only the authorized verification. No translation starts. |
| “Prepare the launch release in the selected languages.” | Inventory the approved release languages, include earlier gaps, ask about any uncovered new or renamed UI, and report findings by language. |
| “Translate this pane into all project languages.” | Keep English as the source. Cover all eleven targets, including both Chinese scripts. Use the specified Portuguese variant or resolve any regional choice that affects the wording. |
| “Translate this pane into Traditional Chinese only.” | Assign `zh-Hant`. Verify missing messages fall back to English even if a Simplified Chinese translation exists. |
| The owner chooses English only for a renamed action. | Keep the current English fallback and record the old translation as stale. Verify the outdated action no longer appears. |
| The longest button clips in Korean. | Compare peer bounds, adjust the shared layout and rerun English and affected locales. Reject shrinking only this label. |

## Handoff

Attach to the [delivery receipt](copyfrost-delivery.md). Group identical cases when the keys and language sets are explicit.

```text
Base and candidate identity
Owner decision, trigger, surfaces and locale set including scripts and assigned regions
Element ID | screen and state | previous → current English | effect | peer style
Language | element ID | approved wording | comparable native path and version | reviewer
Language | element ID | translated / English fallback / stale / deferred | remaining action
Language | element ID | functional / visual / spoken evidence | pass / fail / pending
Narrowest layout | expected and observed padding | shared correction | peers retested
Named tests, actual counts, failures, skips, desktop evidence and open device checks
```

Include the gaps in the owner-facing closing message. Example: “Preview → Copy link is verified in English and German. Japanese, French, Spanish, Simplified Chinese and Korean still use English by request. The German VoiceOver check is pending.” If the list is long, summarize it and link the complete per-element table. Always name the actual scope and distinguish fallback observed from fallback expected.

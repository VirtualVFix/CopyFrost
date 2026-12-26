---
name: copyfrost-localize
description: Review CopyFrost English copy, ask about new or renamed UI before implementation, or prepare and verify an authorized native localization or release. Includes fallback, terminology, layout and regression checks.
---

# CopyFrost language work

Use repository-relative paths from the assigned Swift checkout. Read `docs/engineering/localization.md` and use the relevant forms in `docs/prompts/localization.md`. Follow current owner instructions and preserve the existing design.

1. Choose the scope. A planning, copy audit or prototype review yields findings only. On any UI change inventory additions, renames and changed meanings, even if a string already exists. Before editing tests or implementation the lead uses the interactive question in the prompt pack. Record decisions once. Only an assigned product release or a direct request authorizes translations. An ordinary Release test run is routine development.
2. Trace the English wording to the actual handler, state, alternative result and matching tests. See `docs/engineering/english-copy-audit.md` for starting points. Fix English first within authorized scope. Report conflicts with design or implementation.
3. Use “Project languages” in `docs/engineering/language-guide.md` for the launch plan and full project list. For each authorized language read its section and the common checks. Preserve Chinese script tags and record the requested Portuguese variant. Prepare contextual messages, compare native controls and record exceptions. Follow the checklist for review, privacy, missing keys and format safety. Use current English whenever a localized element is unavailable.
4. For implementation use `copyfrost-step`. Add or update tests as part of the change. Route Swift and desktop runs through the manager and `copyfrost-tart`. Validate the same candidate in English and each requested language. Retest the full control family after layout changes.
5. For delegated work only when authorized, `copyfrost-translator` owns the assigned strings, `copyfrost-language-reviewer` reviews their meaning and register independently, and existing tests, UI and privacy roles cover behavior and native evidence. With one author, record self-review and any missing independent verification.
6. Close with the coverage form, including specific English fallbacks, stale entries and missing tests. A missing locale, an unverified screenshot and a failed operation are separate findings. Surface gaps even on English-only work.

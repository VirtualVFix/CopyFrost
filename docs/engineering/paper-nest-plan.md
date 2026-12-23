# Paper Nest implementation plan

22 December 2026 · Swift on macOS 15 and later

This pass implements the approved Paper Nest changes, updates [the design comparison](../ui/design-compare.html) and refreshes [the native comparison](../ui/compare.html) from a verified Swift build. The [Swift reference](../ui/gallery.html#swift-review/all) still defines unchanged controls. The [interactive proposal](../ui/activities.html) documents new behavior. The owner decisions below supersede earlier previews.

[Implementation record](paper-nest-results.md) · [Verification report](paper-nest-verification.md)

## Decisions and acceptance checks

| ID | Area | Required behavior | Evidence |
| --- | --- | --- | --- |
| CN81 | History and Quick strip | Show the same trailing pin in List only, Space peek, History and the menu. Keep the original amber pinned state, stable digits and pin order. Keep filters on one line unless Wrap filters is selected. Double the four layout choices to 68 points. Turn off More when masked for fresh History preferences only. Keep the item menu accessible. In multirow Quick strip show part of the next row with a shadow only on overflow. Keep fixed card sizes and horizontal-only resizing. | Saved and explicit choices, masked actions, keyboard, sparse and overflow cases, pointer resizing and desktop captures. |
| CN82 | Previews | Make the shown URL actionable. Remove the duplicate action. Parse text Markdown as formatted content, preserve source and file rendering, offer Transform for editable text files, expose Move out of Secrets on the revealed target and add Save to File in details. | Normal text, Markdown file and copy, URL, revision, unavailable file, masked and revealed controls. |
| CN83 | Transform review and editing | Stack original and result vertically for terminal, text cleanup, color and general previews. Preserve the newer replacement decision. Use the original editor arrangement and inline errors. Show Code editing and testing with a Debug badge in Debug only. Retain ordinary steps in Release. | Editor states, result and replacement review, blocked and exhausted tests, separate Release checks. |
| CN84 | History, filters and Settings search | Match ordinary text anywhere. A pattern such as `text*` matches the entire field from its beginning. Support `?`, literal escapes and case folding. Use existing search fields and preserve protection and paging. | Prefix, infix, Unicode, wildcards, protected fields, paging and Settings destinations. |
| CN85 | Media and status menu | Use references by default for media with a verified original. Keep ordinary clipboard bytes usable. Preserve explicit opt-outs. A single Capture media master controls selected sources and watched folders. Restore menu actions and pin state, including masked controls. | Source gating, explicit settings, files and inline data, masks, clicks and numbered shortcuts. |
| CN86 | History cleanup | Warn on full storage and keep existing rows readable. Filter the selection by age, dates, types, app, text and file name. Protect pins and sensitive rows by default. Review exact counts and records. Reject stale or incomplete selections atomically. Remove the selected saved records only. | Temporary stores with stale IDs, duplicates, changed revision, cancellation, lock, redaction and proxy retention. |
| CN87 | Save to File | Offer export from the active item with representation choice, a default folder and an explicit destination. Validate proxy identity and protect the source. Require current eligibility and confirmation for protected material. | Temporary destinations, stale reference, unsafe destination, cancellation, mixed data and export actions. |
| CN88 | Setup and What’s New | Seven guided steps with contextual illustrations, descriptions, back navigation and Skip. Keep choices staged until committed. Resume setup, allow configuration from the tour and keep established installations intact. | First launch, upgrade, skip, resume, cancel, configuration and slide actions. |
| CN89 | Integration | Supply persisted appearance, settings, activity sets, independent Custom lists, filtering and transform pins, menus, alerts and command routing. Keep the original Dark appearance. System resolves to the newer dark palette when macOS is dark. Both light paths use the shared light palette. | Defaults and migration, window updates, sample matching, protected states, complete Debug and Release checks. |
| CN90 | Comparison and verification | Compare the same item, layout, state and theme. Keep new examples on their own if no equivalent exists. Record the full Settings surface and every missing native case. | Matched guest images, actual native actions, test counts, checked file manifests and offline links. |

## Follow-up from the movie captures

A long sequence of guest launches exposed a real timing problem. On the same six-second MP4 the operating system took about 30 seconds to produce its first frame. The old 12-second metadata timeout closed a reader that could still return a valid image. The visible Play control then had no usable reader. The original guest reproduced both the failed playback authorization and the late appearance of play controls. The metadata-only and PDF controls passed.

| ID | Area | Required behavior | Evidence |
| --- | --- | --- | --- |
| CN92 | Video reader lifetime | End the metadata deadline when metadata becomes ready. A slow optional frame must not revoke the movie. Keep the read limit, source checks, task cancellation and deadline for a nonresponding decoder. | Check the real local MP4 before and after the change. Simulate cancellation, the deadline racing metadata and the poster limit independently. Require playback eligibility to end on close. |
| CN93 | Selected video | Show playback controls and metadata while the poster loads. Drop late results when an item changes, an original becomes unavailable or playback starts. Keep audio and other previews unchanged. | Use a controlled late completion and the same desktop playback test in the slow guest. Verify complete posters and thumbnails in the gallery before delivery. |

## Sequence

1. Freeze the reviewed Swift baseline and the owner’s existing work. Record an independent failing example and a positive control before changing each area.
2. Run the tests on the dedicated headless guest. Eight isolated curator tabs can work concurrently. The integration manager owns shared models, application wiring, docs, guest jobs and the comparison pages.
3. Integrate the source changes in dependency order. Recheck focused failures and dependent tests, then run Debug, Release, bundle and desktop verification on the combined candidate.
4. Update the interactive design and the two comparisons. Record any missing platform, signer, review or translation checks. Preserve the owner’s work, close only the completed curator tabs and release the owned guest.

## Follow-up from review

Keep the current GPL v3 or later resources, including the owner’s local changes to the About window. Compare the packaged application license byte-for-byte with LICENSE. Include the two original dependency notices and reject duplicate or stale application license files.

Keep an edit in progress when another window changes an activity. Keep the initiating selection through file export and transform review. Check original file consistency even if the user edits it during a save confirmation. During cleanup, release excerpts when History changes. Handle revocation before commit and reconcile changes that finish while setup is waiting for its confirmation result.

## Boundaries

Preserve the three pasteboard exclusion markers, metadata on protected writes and existing capture consent. Use only synthetic records and temporary test stores. No production clipboard or account data, external publication or signing credentials enter this run.

English is the source and fallback for new text. The existing eight-language setup mockup stays available. Native translation of additions is deferred in German, Japanese, French, Spanish, Simplified Chinese, Korean and Russian. Code-based custom filters and transforms are marked Debug. Ordinary filter rules and transform steps remain available in Release.

# Current design vs. updated design

[Compare the designs](design-compare.html) · [Latest corrections](design-refresh.md) · [Earlier review](design-changes.html) · [Interactive proposal](activities.html?appearance=dark&app=dark#history) · [Native comparison](compare.html)

This page covers the design revisions. The [native comparison](compare.html) pairs Paper Nest with current Swift windows. It includes a coverage view and separate entries for designs without a matching desktop capture. The [December 20 comparison](compare-2026-12-20.html) preserves the earlier build.

## Review a change

- Start in **Swift design** to inspect the approved reference against the proposal. [Row menu](design-compare.html#diff/dark/swift/actions), [Item details](design-compare.html#diff/dark/swift/details), [Status menu](design-compare.html#diff/dark/swift/menu), [Chosen buttons with masking](design-compare.html#diff/dark/swift/mask-buttons), [Quick strip](design-compare.html#diff/dark/swift/strip), [Color](design-compare.html#diff/dark/swift/color) and [Replace stored item](design-compare.html#diff/dark/swift/replace-item) have direct comparisons.
- Check [the image proxy](design-compare.html#diff/dark/swift/proxy-history), [details](design-compare.html#diff/dark/swift/proxy-details), [strip](design-compare.html#diff/dark/swift/proxy-strip), [an archive in the Bin](design-compare.html#diff/dark/swift/proxy-tracking), [a deleted image](design-compare.html#diff/dark/swift/proxy-deleted) or [an unavailable archive](design-compare.html#diff/dark/swift/proxy-missing). Each pair keeps the same subject and file status. The strip and menu use the same set of four files.
- Choose a part in either pane of [View](design-compare.html#diff/dark/swift/settings-view), [Capture](design-compare.html#diff/dark/swift/settings-capture), [Security](design-compare.html#diff/dark/swift/settings-security) or another long section. Both sides advance to the corresponding topic together. Use **Earlier Paper Nest** or the [live Settings](activities.html#view-layout) for additional tabs without a direct Swift equivalent.
- Choose **Earlier Paper Nest** to inspect the prior proposal. [Custom expiration](design-compare.html#diff/dark/paper/earlier-custom-time) pairs the two custom forms. [Set expiration](design-compare.html#diff/dark/swift/ttl) pairs the two preset menus. Use the language control on [a setup step](design-compare.html#diff/dark/paper/setup-0/1/1/pair/ja) to change the updated wizard language.
- Select **Cleanup & wildcards** for the [full-store warning](design-compare.html#diff/dark/swift/added-history-full), [selection](design-compare.html#diff/dark/swift/added-cleanup), [confirmation](design-compare.html#diff/dark/swift/added-cleanup-confirm) or [History pattern search](design-compare.html#diff/dark/swift/added-filter-wildcards) or [Settings pattern search](design-compare.html#diff/dark/swift/added-settings-wildcards). New views have just the updated pane. A retired view has just the original pane. The slider is available only for pairs.
- Click a screenshot to enlarge it, or use its link to try the example where available. The [feature map](design-compare.html#diff/dark/swift/history/1/1/audit) lists the destinations and decisions. Use **/** to search, the arrow keys to browse, **T** to cycle appearances, **M** for the map, **S** for the slider and **?** for shortcuts. The address retains the selection, appearance, part and mode.

## Appearance

**Dark** is the initial comparison appearance. It uses the original Swift dark colors in the updated app. **Light** uses the shared Paper Nest light palette. **System** follows changes to the desktop appearance, using the new dark colors on a dark desktop and the same light colors on a light desktop. The archived design keeps its original Light and Dark screenshots.

[App colors](design-compare.html#diff/dark/colors/layout-side) deliberately compares the **same screen** under two settings. The left pane uses System. The right uses the matching fixed Light or Dark choice. Select Dark or Light to simulate that macOS appearance, or System to follow this desktop. The four light views with an appearance selector can have different selected labels. The light colors still agree.

## What is covered

| Collection | Coverage |
| --- | --- |
| Swift design | 178 original tasks. 197 paired views include the extra Settings and unresolved-alert states. The 79 entries in the native comparison supply 97 original design images per appearance. The other 100 use the Swift gallery. |
| Updated side of Swift design | 96 live routes use the reference record set and selection. 55 use the existing examples, including five Debug-only telemetry views and two code-error examples. The remaining 27 match the corresponding Settings, setup, menu or contextual view. There are also 58 stand-alone additions. |
| Earlier Paper Nest | All 113 earlier screens are accounted for. There are 111 pairs, 28 new views and two retired named-preset forms. The extra custom-expiration form is paired separately. The current gallery contains 138 screens per appearance. |
| App colors | 24 paired examples, including both storage warnings, result selection and deletion review. |
| Wizard | Seven steps in eight languages. These revisions leave the translated wizard in place. The other new labels remain English. |

In Swift design, **Updated** and **Moved** describe the destination. **In examples** identifies a retained demonstration of the original behavior. **Debug only** marks telemetry and the custom code tools. Preserving an example does not establish that it ships. A task may have different window sizes or control placement on the two sides. Additional functionality does not justify pairing a different record or task.

## Verification and files

Keep `design-frames/` beside `design-compare.html`. The 17 local packs contain 1,674 distinct WebP display images. The comparison loads them on demand, works offline and stores no user preferences. The [earlier change list](design-changes.html) retains its dated 61 entries and 44 original review pictures. Its **Compare** links lead to the current page. **As reviewed** is historical.

Run `python3 -I -B docs/ui/verify-comparison.py` to validate the catalogs, the ordered counterpart of each Swift case, key proxy and selection states, theme choices, wizard terms, English-only additions, local image digests, gallery links and references. With the earlier capture folder available, `--evidence` also verifies the sanitized desktop originals and their manifest. These checks complement the separate headless WebKit interaction and layout measurements. They cannot certify pixel identity, native app behavior, accessibility or safe database operations. See [the implementation notes](activity-design.md).

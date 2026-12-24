# CopyFrost design comparison

[Design changes](design-compare.html#diff/dark/frost/cf-history) · [Design vs. native app](compare.html#compare/dark-cf-history) · [Interactive design](activities.html) · [Verification](../engineering/copyfrost-verification.md)

## Review a change

[Pin a photo](compare.html#compare/dark-history-after) shows the same selected picture and note on both sides. The photo keeps number 4, moves just below the pinned note and shows a filled amber pin in its original button. Use the [interactive example](activities.html?appearance=dark&app=dark#match-pinned) to unpin it. The [original Swift reference](design-compare.html#diff/dark/swift/pinned) shows the source of the button design.

Try [Settings with Paws](compare.html#compare/dark-cf-general-paws), [setup with Clipboard](compare.html#compare/dark-cf-setup-clipboard) or [Fox in motion](compare.html#compare/dark-cf-motion-fox). The motion sheets show the menu-size icon and the enlarged example at peak, during return and at rest. The live preview lets you replay any of the eleven actions. The blue menu bar pin signals a recent action. The amber row pin indicates the item is still pinned.

## Appearance and navigation

Dark opens with the original Swift palette. Light uses the shared light colors. System follows the desktop and offers Light and Dark previews without changing macOS. [App colors](design-compare.html#diff/dark/colors/layout-side) shows the same example under System and a fixed appearance. The two light palettes agree. The selected setting can differ between otherwise identical views.

Use the arrows to browse, **T** to cycle appearances, **M** for the map, **S** for the slider and **?** for shortcuts. An address retains the selection, appearance, position and mode. Select a picture to enlarge it. In [General](compare.html#compare/dark-settings-general-before) the four positions show the four separate panes. The two sides move together.

## What is covered

| Collection | Coverage |
|---|---|
| Paper Nest | 300 earlier design examples paired with CopyFrost and 23 additions with no earlier counterpart. The 28 focused examples include five of those pairs. |
| Swift | 178 original tasks with a counterpart and 58 additional views. |
| Earlier | 111 pairs, 28 additions and two retired named-preset forms. |
| App colors | 24 views compared under System and a fixed appearance. |
| Setup | Seven steps in eight prototype languages. New labels use English. |
| Desktop | 186 matched views with 208 positions per appearance. The four appearance combinations use 832 native images. |

See [Settings and History corrections](copyfrost-corrections.md) for a guide to all 27 Settings panes.

The desktop comparison starts with **Matched views**. The map separates 164 captured screens, one scrolling view, five Debug examples and 16 labeled **Sample differs**. The latter cover the same task with a different window size, system popover frame, sample name, metadata, date or count. The note under each pair identifies the difference. All 28 new focused examples have their own native counterparts.

Use **All states** or the map to inspect 118 **Design only** entries. These identify the missing counterpart or the difference in state. A link to a related example is provided where useful. Screens can have different dimensions. A missing capture does not establish whether an operation works.

## Verification and files

Keep the local screenshot folders alongside both HTML pages. The [builder and verification instructions](frost/README.md) explain the frozen inputs, original PNGs, local display copies and integrity checks. The [change notes](copyfrost-notes.md) describe appearance, motion, privacy and setup.

The [previous comparison](design-compare-2026-12-23.html), [previous coverage report](design-comparison-2026-12-23.md), [Paper Nest desktop comparison](compare-2026-12-23.html) and [December 20 desktop comparison](compare-2026-12-20.html) retain their original evidence. Counts on those pages refer to their respective builds.

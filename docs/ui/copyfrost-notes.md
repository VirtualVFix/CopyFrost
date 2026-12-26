# CopyFrost design and Swift changes

[Interactive design](activities.html) · [Design changes](design-compare.html#diff/dark/frost/cf-history) · [Design vs. native app](compare.html#compare/dark-cf-history) · [Verification](../engineering/copyfrost-verification.md)

## Current review

[Settings and History corrections](copyfrost-corrections.md) includes the row controls, photo peek, measured media details, available actions and Settings destinations.

## Product and artwork

CopyFrost uses the Ice Fold app icon. **View → Icon appearance** offers Match app, Light and Dark. Match app follows the app’s appearance, including a System choice in setup. The light icon is the packaged Finder image. A running app requests the chosen icon from AppKit. A Dock or Finder refresh depends on macOS and its caches.

The [reference gallery](copyfrost.html) keeps the artwork studies for comparison. Paper Fox is the selected background. It uses the two folded-tail images with 5.5% opacity inside the window and 13% on the simulated desktop. Increased contrast and reduced transparency suppress the decoration. No wallpaper, desktop or system preference is changed.

[Pin a photo](activities.html#match-pinned) keeps the original tilted pushpin in its trailing 22 × 23 point button. The 13-point outline fills amber when pinned. The photo keeps number 4 as it moves below the pinned note. Clicking the same button unpins it. The separate menu bar animation retains its blue mark.

The [History search header](activities.html#cf-history-search) remains free of an app icon. With side preview on, [empty History](activities.html#cf-history-empty) shows Ice Fold and explains where the first record will appear. After a search with no results, the action clears search and filters. The divider remains available. The [About window](activities.html#cf-about) uses the current name and version, explains local encryption and Keychain protection and keeps all seven actions. Website and Source still lead to the CopyFrost repository.

## Menu bar symbols

Use [General](activities.html#cf-general-fox) or [Setup → Layout](activities.html#cf-setup-fox). The choice is shared. New installs and unrecognized values use Fox. Existing app appearance, icon appearance, capture consent and animation categories are independent.

| Symbol | Capture | Other actions |
|---|---|---|
| [Fox](activities.html#cf-motion-fox) | The eye turns green. | Marks appear at the lower right. |
| [Paws](activities.html#cf-motion-paws) | Four toes turn green. The large pad stays neutral. | A 28% mark stays inside the pad, centered at 50% across and 67% down. |
| [Clipboard](activities.html#cf-motion-clipboard) | A green dot appears near the top. | A separate badge indicates the action. |

Choose **Preview animations** to try Capture, Paste, Copy, Pin, Unpin, Delete, Lock, Unlock, Pause, Resume and Warning. Capture and Copy last 350 ms. Other actions last 520 ms. The menu-size player returns to rest. Lock and Pause persist while their respective states are active. The enlarged example holds its mark so you can inspect it after replay. Reduce Motion keeps the visual signal stationary. Replaying a sample does not copy, paste, delete or change what will be saved.

The motion sheets show 22-point and 46-point renderings side by side for each action. They use deterministic phases so the comparisons are repeatable. The popovers show the full 82-point player. The native sheets and popovers share the same drawing code as the real menu bar. The status renderer reserves the full motion envelope inside its fixed bounds. Badge opacity starts at 75% so even the earliest frame remains visible. macOS can tint a status item differently from an app window.

The [protected menu](activities.html#cf-menu-auth) distinguishes an explicit lock from a policy that requires authentication on every open. The latter keeps the menu previews hidden and permits capture to continue when otherwise eligible. Paste feedback means the Paste command was sent. The destination app can still reject the paste.

## Setup and updates

The seven steps remain Activities, Filters, Transforms, Layout, Capture, Privacy and Review. Previewing a symbol only changes the draft. Back and forward navigation preserve the choice. Skip keeps the current settings and offers a reminder on first run. A skipped draft is available during the current app session. Relaunch uses the persisted choice. An intervening selection in Settings or Reset All supersedes an older draft choice, including a change back to Fox.

Review, its sample and Enlarge use the same effective choices as Finish. Changes made in Settings refresh icon and animation preferences while the guide is open. What’s New refreshes its artwork without discarding a pending slide choice. The setup prototype retains English and seven existing translations. New CopyFrost controls use English. The language inventory in the verification report distinguishes native fallback from translated prototype text.

## How to compare

- Start with **Paper Nest** to see the preceding design next to CopyFrost. **Swift** and **Earlier** retain the original review routes. A new view without an earlier counterpart appears on its own.
- Choose Dark, Light or System. The System control lets you simulate either desktop appearance without changing macOS. Fixed Dark keeps the original dark palette. System on a dark desktop uses the alternate dark palette. The two light modes use the same colors.
- In the [desktop comparison](compare.html), choose a section to see the corresponding position in long windows. General has four native panes, and the same selector opens the matching pane on both sides. **Design only** indicates a missing native counterpart. Such entries do not count as desktop coverage.
- [Rebuild the pages or verify them locally](frost/README.md). The display copies retain the screenshot dimensions and link to their matching states.
- The [earlier proposal](activities-2026-12-23.html), [earlier design comparison](design-compare-2026-12-23.html) and [earlier desktop evidence](compare-2026-12-23.html) retain the names and artwork of the builds shown. Their navigation links may lead to the current review.

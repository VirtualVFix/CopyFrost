# Current design vs. updated design

[Compare the Swift design with Paper Nest](design-compare.html#diff/dark/swift/history) · [Earlier Paper Nest](design-compare.html#diff/dark/paper/setup-4) · [Feature map](design-compare.html#diff/dark/swift/history/1/1/audit) · [Live proposal](activities.html) · [Native comparison](compare.html)

This is a design review using synthetic data. The older [native comparison](compare.html) is still available separately. Its Swift desktop evidence predates the proposed changes.

## How to compare

- Choose **Swift design** for the approved reference or **Earlier Paper Nest** for the previous proposal. The right side always shows the updated design. When a screen has no direct predecessor, the left side is labeled Related earlier view.
- Choose Light or Dark for both sides. Search for a feature, filter by section or type of change, or open Feature map. The two numbers in the sidebar indicate the number of views on each side.
- In Settings, use the numbered parts on the left and named tabs on the right. [View settings](design-compare.html#diff/light/swift/settings-view) has four earlier parts and six updated destinations, including the direct History layout menu. [Capture](design-compare.html#diff/light/swift/settings-capture) and [Security](design-compare.html#diff/light/swift/settings-security) each have four earlier parts and five destinations.
- Click an image to enlarge it. Use Actual size for details, the arrow keys to swap sides, or Slider to move the dividing line. Use the sidebar button for more space. The address identifies the row, theme, selected views and comparison mode.
- The images are snapshots. Use **Open updated view** for working controls, **Open retained example** for a particular state, or **Matching example** to inspect the existing sample with the same record or alert.

## Wizard languages

Choose **Wizard languages** in the sidebar. On each of the seven setup steps, change the language above the updated screenshot. The earlier capture stays in its original language. Open the updated view to interact with that localized step. Try [German](design-compare.html#diff/light/paper/setup-4/1/1/pair/de), [Japanese](design-compare.html#diff/dark/paper/setup-1/1/1/pair/ja), [Simplified Chinese](design-compare.html#diff/light/paper/setup-5/1/1/pair/zh-Hans) or [Russian](design-compare.html#diff/dark/paper/setup-2/1/1/pair/ru). English is the default.

## Coverage

| Inventory | What is included |
| --- | --- |
| Approved Swift design | All 178 example IDs. The 79 entries in the desktop comparison contribute 97 original design views in each appearance, including all 18 Settings continuations. The remaining examples use captures of the live gallery. |
| Updated Paper Nest | 126 proposal screens per appearance, plus 63 prepared main-interface states for direct comparisons. There are 46 additional comparison rows for updated screens without a dedicated Swift row. |
| Where to find a feature | 108 Swift rows open on a main-layout design. Another 65 start with a matching example. The last five show Debug-only telemetry states. These links preserve access to specific scenarios, including failure and migration cases, without implying they are all implemented in a release build. |
| Previous Paper Nest | All 113 earlier screens are accounted for. There are 111 corresponding screens, 15 additions and two retired named-preset forms. Repeated screenshots are labeled Same view. |
| Themes | All comparisons have a Light and Dark version. The native reference, earlier proposal and new design sometimes use different sample contents and window dimensions. |

## Intentional changes and recovered controls

| Area | How to check it |
| --- | --- |
| Keyboard access | The inventory exposed a lost link to numbered paste settings. Select **⌘1–9** in the [History footer](activities.html#layout-side). It opens Keyboard settings. History keeps visible arrows, Return, pin and the appropriate delivery hints. |
| Item actions | [List only](activities.html#layout-list) keeps an icon-only menu. The duplicate footer action is gone. **… More** appears only inside a [Space peek](activities.html#layout-peek). |
| Menu | The status menu and Window menu intentionally omit Logs. Open [Settings → Logs](activities.html#logs). The control comparison found the shortcut in 23 earlier status-menu states and in one Window menu. |
| Saved selections | The [filter preset dialog](design-compare.html#diff/light/paper/preset-filters) and [transform preset dialog](design-compare.html#diff/light/paper/preset-transforms) were removed. The independent Custom lists keep pin order. Individual filters and transforms can still be authored and tested. |
| Layout | [Side preview](activities.html#layout-side), [List only](activities.html#layout-list) and [Space peek](activities.html#layout-peek) resize from any edge or corner. [Quick strip](activities.html#strip-narrow) resizes horizontally and its height follows the occupied rows. Edits return to the opening layout. |
| Permissions | In [Permissions](activities.html#permissions), Request and Review are separate. A watched Desktop folder with missing authorization has a Grant Access action. |
| First use | [Saving clipboard history](activities.html#setup-4) is off by default. Delivery is in Capture. Privacy controls the independent [lock with macOS](activities.html#setup-locked), secret expiration, verification and recording policy. |

## Verification boundaries

The feature check compares distinct rendered control bindings, including the action and target, in each approved Swift example and its matching embedded Paper Nest example. It counts an identical repeated action once per example. Scrollable controls remain in the inventory. This detects missing shortcuts and targets. It cannot certify native behavior, execution of custom code, permissions or pixel identity. A dedicated interaction check is still needed for each implemented Swift flow.

The comparison page loads lossless WebP display copies from the adjacent `design-frames` folder. Keep the folder beside `design-compare.html` when copying the review. The page loads only local files and uses no persistent storage. The existing native comparison and this design comparison have independent routes.

Run `python3 -I -B docs/ui/verify-comparison.py` to validate the catalogs, referenced screens, image hashes, gallery links and missing-control checks. The [implementation notes](activity-design.md) record the scope and the remaining native checks.

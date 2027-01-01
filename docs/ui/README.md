# Design

**Related pages**:

> [Specifications](../specs): what each screen and each part has to do, as JSON records  
> [Design decisions](studio/updates.md): what changed in the design, and why  
> [Changing the design](../engineering/spec-maintenance.md): how to edit the studio and the specifications together  
> [Reviewing the app against the design](../engineering/native-design-review.md): how to check a real window  
> [Changing the gallery](gallery-guide.md): the form of its blocks and pages, and how to add a style or a kind of ice  
> [Making the pictures](frost/README.md): the scripts behind the comparison page and all screenshots

Every screen of CopyFrost exists as a working page before it's built in Swift. The pages are in this folder. They hold made-up data only, never read your clipboard and need no server and no network.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/studio/studio-dark.webp">
    <img src="assets/studio/studio-light.webp" alt="The design studio: a list of screens on the left, the History window on a desktop in the middle with its Transform button selected, and the workflow of that button on the right, step by step">
  </picture>
</p>

## Open it
GitHub shows HTML files as text. Clone the `dev` branch and open the gallery in a browser:

```sh
git clone --branch dev https://github.com/VirtualVFix/CopyFrost.git
open CopyFrost/docs/ui/gallery.html
```

Without Git, choose **Code → Download ZIP** on GitHub and open the same file.

## The gallery
`gallery.html` is the way in. It has five blocks, and each page links back to it. [Changing the gallery](gallery-guide.md) says how a block is built and what goes into it.

| Block | Page | What you see |
|---|---|---|
| Design studio and specification | `studio.html` | The current design of every screen, to click through, with the rules behind each control |
| Design vs. native app | `compare.html` | Each screen of the design next to the same window of the real app, in Light and Dark. General, the status menu, History and the Quick strip are there in all eleven other languages too, next to the English design. This page is too large for the repository. [Its guide](frost/README.md) shows how to make it. |
| Artwork and icons | `copyfrost.html` | The four app icons, the three wallpapers and the animated menu bar symbols |
| Initial design | `initial-design.html`, `icons.html` | The first screens and icon ideas, from before the app was called CopyFrost. For reference only. |
| Webpage design and animations | `website.html` | Every animation of the small fox with a button for each, the line of the tour, the rows of "How long a copy stays on ice" and the buttons in each style, and all kinds of ice. All of it is live. Only the parts are there, not the webpage. |

<p align="center">
  <img src="assets/gallery/compare.webp" width="49%" alt="The comparison page: the History window as a design on the left and as a real app window on the right">
  <img src="assets/gallery/artwork.webp" width="49%" alt="The artwork page: four fox icons in Light and Dark, and the animations of the menu bar symbol">
</p>

## The studio
The list on the left has about 380 screens and states. **Start here** holds the main ones, and the search field finds the rest. The window in the middle works: type in the search, open menus, press Space for a preview, drag the divider.

| Control | What it does |
|---|---|
| **Try** | Uses the screen like the app |
| **Inspect** | Selects a control instead of pressing it, and shows what is behind it |
| **Debug** or **Release** | Shows the app with the features of that build. You can switch each [build flag](../engineering/build-features.md). |
| Icon, wallpaper, appearance | Changes the look of the whole prototype |
| **Reset** | Starts the example again |

The right side explains the screen or the control you selected:

| Tab | Shows |
|---|---|
| **Specification** | What it does, its size, type and colors, and the specification records with links to the code and the tests |
| **Workflow** | The steps before and after it, and a trace of what you just clicked |
| **Tree** | Every element on the screen, nested ones included |
| **Notes** | All design changes, specification records and decisions, with a search |

## Design examples
Each screen has an address of its own, so you can link to it. Add the part in the last line of each cell to `studio.html`.

| | |
|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="assets/studio/history-dark.webp"><img src="assets/studio/history-light.webp" alt="History with a list of items and a preview"></picture><br>**History**, the list with a preview<br>`#match-history` | <picture><source media="(prefers-color-scheme: dark)" srcset="assets/studio/strip-dark.webp"><img src="assets/studio/strip-light.webp" alt="The Quick strip with nine cards in a row"></picture><br>**Quick strip**, one row of cards<br>`#match-strip` |
| <picture><source media="(prefers-color-scheme: dark)" srcset="assets/studio/menu-dark.webp"><img src="assets/studio/menu-light.webp" alt="The menu with five recent items"></picture><br>**Status menu**, the recent items<br>`#match-menu` | <picture><source media="(prefers-color-scheme: dark)" srcset="assets/studio/transform-dark.webp"><img src="assets/studio/transform-light.webp" alt="History with the Transform menu open"></picture><br>**Transform**, a copy in another format<br>`#match-transform` |
| <picture><source media="(prefers-color-scheme: dark)" srcset="assets/studio/settings-dark.webp"><img src="assets/studio/settings-light.webp" alt="The General page of Settings"></picture><br>**Settings**, the General page<br>`#settings` | <picture><source media="(prefers-color-scheme: dark)" srcset="assets/studio/setup-dark.webp"><img src="assets/studio/setup-light.webp" alt="The second step of the setup, with a list of filters"></picture><br>**Setup**, the step for filters<br>`#setup-1` |

These pictures come from the studio, not from the app. The [readme on main](https://github.com/VirtualVFix/CopyFrost/blob/main/README.md) shows the real app.

## From a design to the app
```mermaid
flowchart TD
    Idea[A new screen or a design fault] --> Studio[Example in the studio]
    Studio --> Record[Record in docs/specs and a line in updates.md]
    Record --> Owner{Approved?}
    Owner -->|No| Studio
    Owner -->|Yes| App[Swift code with tests]
    App --> Compare[Screenshot next to the design]
    Compare -->|They differ| Fix[Correct the one that is wrong]
    Fix --> Compare
```

The newest decision in [updates.md](studio/updates.md) wins over older pages and pictures. `python3 -B scripts/check_specs.py` checks that the records name screens, code and tests that exist. [Changing the design](../engineering/spec-maintenance.md) has the steps and what the check needs.

## Files
| Path | Holds |
|---|---|
| `studio.html`, `studio/` | The studio. `studio/build.py` takes `studio/base.html`, the page the prototype started from, applies the changes of the other modules and writes `studio/snapshot.js`. |
| `gallery.html`, `assets/` | The gallery, and the pictures of this page |
| `copyfrost.html`, `copyfrost/` | The artwork: app icons and wallpapers in Light and Dark |
| `website.html`, `website/` | The design and the animations of the webpage. `stage.js` runs the scripts of `website/page/`, so a change of the page is seen here at once. `pale.js` and `old/` draw the kinds of ice that aren't on the webpage, `kinds.js` lets each of them wear every style, `ice/` has a picture of each kind, and `pictures.cjs` makes these pictures. |
| `frost/` | The list of compared screens and the scripts that take the pictures |
| Other pages and notes | Earlier designs. They aren't updated. |

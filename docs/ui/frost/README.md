# Maintaining the CopyFrost review

[Gallery](../gallery.html) · [Studio](../studio.html) · [Design changes](../design-compare.html) · [Native app](../compare.html) · [Test record](../../engineering/copyfrost-verification.md)

## Sources

The dated Paper Nest files retain the earlier interaction model, pictures, review notes and case identifiers. Keep those bytes and the 17 items in [reference.sha256](reference.sha256) intact. The current [page builder](../build-copyfrost.py) inserts the CopyFrost controls and artwork into that model, including its seven-step guide and existing translations. It checks the source hash and each specific replacement. Edit the modules and generator for a new design change.

The [original HTML](accepted/copyfrost.html.txt), [stylesheet](accepted/brand-preview.css.txt) and [symbol behavior](accepted/brand-preview.js.txt) hold the exact text supplied for this build. The validator reads them and all fourteen original PNGs against the accepted hashes. It checks the links on the [live concept page](../copyfrost.html) separately so work on other animation ideas can continue without changing an earlier test record.

| File | Role |
|---|---|
| `product.js` and `product.css` | Menu and setup state, sample actions, Paper Fox layers, About and empty preview |
| `symbols.js` and `symbols.css` | Side-profile Fox, Paws and Clipboard, both preview sizes and the eleven-action motion sheets |
| `examples.json` | Stable links for the 28 additional CopyFrost examples |
| `compare.*` and `design-compare.*` | Page templates, CSS and controllers. Each board loads only the local packs listed in its index. |
| `test_gallery.py` | Checks the gallery blocks, their dates and links, the way back from every page, and that the page about the website shows every style, act of the fox and kind of ice |
| `repack.py` and `verify.py` | Reconstruct the display files from the original screenshots and check the coverage |

## Refresh design vs native

[scenes.csv](scenes.csv) lists every screen of the comparison page: its studio example, any clicks needed to reach the state, the `shots.sh` scene, and the reason when there is no native scene. [refresh.py](refresh.py) renders the design with the installed headless Chromium, takes the native pictures in the VM, and writes `compare.html` with its picture packs.

```sh
python3 -B docs/ui/frost/refresh.py design
python3 -B docs/ui/frost/refresh.py shots
python3 -B docs/ui/frost/refresh.py page
python3 -B docs/ui/frost/refresh.py gallery
```

`all` runs the four steps. `--ids a,b` limits `design` and `shots`, and `--dry-run` prints the VM jobs. The screens in `LANGUAGE_SCREENS` of the script also appear in each language of the app, next to the English design, because the design isn't translated. Each language is a VM job of its own. Take only these with `shots --ids languages`, or one with `--ids de-history`. A new language of the app needs a line in `LANGUAGES`, and `test_refresh.py` compares that list with the catalog. Images and caches go to `reports/gallery/`, which git ignores. `page` uses every result folder there, newer images first, so a failed scene can be rerun alone. The page names the app commit, the design commit and the date, and `native-frames/frost/now-index.json` records the run behind each picture. Run `gallery` after a full run only.

## Pictures of the user guide

`readme` puts the pictures for the readme of `main` together: the menu, and one picture with History beside its preview, Space peek and the Quick strip. `readme-shots` takes the native pictures for it, in Light and Dark and from one commit. The scenes are in `README` in the script. `readme` changes nothing inside a window and writes to `docs/release/docs/images/`.

```sh
python3 -B docs/ui/frost/refresh.py readme-shots
python3 -B docs/ui/frost/refresh.py readme
```

## Pictures of the studio

`studio` takes the pictures of [the design page](../README.md): the studio with a control selected, and the screens listed in `STUDIO` in the script. It needs no test Mac and writes to `docs/ui/assets/studio/`. Run it after a visible change to one of these screens.

```sh
python3 -B docs/ui/frost/refresh.py studio
```

## The gallery page

[gallery.html](../gallery.html) is written by hand. Its section for the app has four blocks: the design studio with the specification, the design vs. native comparison, the CopyFrost artwork and icons, and the initial design. Its section for the website has five more, about the fox, the line of the tour, the time rows, the buttons and the ice. They lead to [website.html](../website.html). Each block has a date, a short description and a picture from `docs/ui/assets/gallery/`. `refresh.py gallery` fills in the comparison counts and the dates of the blocks from the comparison page and from git. The first CopyFrost screens and the Swift design of 20 December are in [initial-design.html](../initial-design.html), and their old gallery addresses still open there. A new page needs a link back to the gallery. Run `python3 -B docs/ui/frost/test_gallery.py` after a change.

`compare.html` no longer holds the index that `build-copyfrost.py` reads to put thumbnails into `activities.html`. Rebuild that file with `--capture-source`. The studio doesn't read it: its source is `docs/ui/studio/base.html`. The `--check` commands and `verify-comparison.py` below describe the archived comparison. They need both `activities` pages in `docs/ui`, which git doesn't hold.

## Rebuild or verify

Use the repository root for these commands. The first one checks both archived and current links and images. Supplying the local report also checks the tested source files, test method lists and original PNGs.

```sh
python3 -I -B docs/ui/verify-comparison.py
python3 -I -B docs/ui/verify-comparison.py --native-evidence reports/2026-12-23-copyfrost-corrections
python3 -I -B docs/ui/build-copyfrost.py --boards --check
python3 -I -B docs/ui/build-copyfrost.py --check
```

Omit `--check` to rebuild those pages in the same order. By default the board builder retains the verified indexes embedded in the current HTML. To restore the exact indexes from local evidence, add `--indexes reports/2026-12-23-copyfrost-corrections/indexes` to `--boards`. The optional command below checks all new display copies against the original PNGs. Use `cwebp` 1.6.0 with libsharpyuv 0.4.2. Add `--write` only when intentionally restoring the verified packs.

```sh
python3 -I -B docs/ui/frost/repack.py reports/2026-12-23-copyfrost-corrections
```

For new screenshots, use a separate worktree. `python3 -I -B docs/ui/build-copyfrost.py --capture-source` emits the working prototype without its screenshot atlas. The final generator checks that this interaction model matches the capture source. The photo pass adds the same verified WebP bytes that the boards use. Do not deliver a capture-source page as the final prototype.

## Desktop test receipts

A long Xcode run can time out while macOS synthesizes a click. For a busy test machine, use shorter groups on the same frozen build. Before running, list the registered methods with `scripts/native_ui_result.py --list-extended` and `--list-paper` in the guest. Partition by class or workflow. Pass each selection to Xcode with parallel testing disabled. Keep the 45 System repetitions separate.

Retain the original Xcode summaries, test trees and action logs privately. The comparison checker reads the sanitized case lists and their checksums. Every accepted group must use the same test host, executable, source manifest and appearance policy. The groups must cover every required test exactly once with zero failures, skips or expected failures. For a failed group, preserve the attempt, investigate the cause and rerun the complete group. Bind each image to the successful run that produced it.

The registered lists currently contain 97 extended and 129 design tests. Verify the combined test nodes with `native_ui_result.passed` for each complete suite. Run `python3 -I -B docs/ui/frost/test_selection.py` on the test Mac to exercise the receipt checker. Its six cases check missing tests, swapped evidence, overlapping methods, incorrect builds and incomplete repeats.

The comparison checks the same Basic selection in Activity sets, Filters and Pinned. Its other board preserves the Media, AI and Video demonstrations. The Transform tests visit Pinned, Recipes & examples, Terminal & color, App rules and Built-ins, then return to Pinned. Check the tab position and confirm each pane offers one New transform action. Open the editor and cancel an unsaved draft before checking the next pane.

For each screenshot of Settings, retain the document height, viewport height, offset and maximum scroll position in backing pixels. A short timeline has zero scroll range. A long timeline needs coverage from its first row through its last. The regular 908 × 644 settings window leaves at least 15 points above and 18 points below the form. History & editor must show both its heading and the Restore default shortcuts button at the initial position. Compare the selected layout and the visibility of the Appearance controls before scrolling in View options.

## New evidence

Follow the [headless guest procedure](../../engineering/copyfrost-tart.md) and [suite selection](../../engineering/copyfrost-tests.md). Use one frozen Swift manifest and only reviewed synthetic fixture windows. Collect the four appearance states, record frame bounds and verify the actual selected record. The two sides of every pair must show the same task. The [pair list](../native-pairs.csv) assigns each position in a scrolling view. New states without a reliable counterpart remain labeled **Design only**.

Keep a local report with the input manifest, bundle and executable hashes, case receipts, per-window digests, original PNGs, WebKit configuration and measurements. Store the new board indexes with those receipts. Each frame has a SHA-256 digest for its original and a display key derived from the first twenty hexadecimal characters of its WebP digest. Preserve the older dated pages and raw evidence when refreshing a snapshot.

The desktop host is a separate Debug target. Raw test inputs, AppKit fixture flags, WebKit automation and sample media stay outside the signed app. The command-line preview does not exercise a signed migration or third-party paste recipient.

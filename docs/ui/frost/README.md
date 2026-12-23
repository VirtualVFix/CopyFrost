# Maintaining the CopyFrost review

[Current gallery](../gallery.html#home) · [Prototype](../activities.html) · [Design changes](../design-compare.html) · [Native app](../compare.html) · [Test record](../../engineering/copyfrost-verification.md)

## Sources

The dated Paper Nest files retain the earlier interaction model, pictures, review notes and case identifiers. Keep those bytes and the 17 items in [reference.sha256](reference.sha256) intact. The current [page builder](../build-copyfrost.py) inserts the CopyFrost controls and artwork into that model, including its seven-step guide and existing translations. It checks the source hash and each specific replacement. Edit the modules and generator for a new design change.

The [original HTML](accepted/copyfrost.html.txt), [stylesheet](accepted/brand-preview.css.txt) and [symbol behavior](accepted/brand-preview.js.txt) hold the exact text supplied for this build. The validator reads them and all fourteen original PNGs against the accepted hashes. It checks the links on the [live concept page](../copyfrost.html) separately so work on other animation ideas can continue without changing an earlier test record.

| File | Role |
|---|---|
| `product.js` and `product.css` | Menu and setup state, sample actions, Paper Fox layers, About and empty preview |
| `symbols.js` and `symbols.css` | Side-profile Fox, Paws and Clipboard, both preview sizes and the eleven-action motion sheets |
| `examples.json` | Stable links for the 28 additional CopyFrost examples |
| `compare.*` and `design-compare.*` | Page templates, CSS and controllers. Each board loads only the local packs listed in its index. |
| `gallery.py` | Gallery entry, links, history and live coverage counts |
| `repack.py` and `verify.py` | Reconstruct the display files from the original screenshots and check the coverage |

## Rebuild or verify

Use the repository root for these commands. The first one checks both archived and current links and images. Supplying the local report also checks the tested source files, test method lists and original PNGs.

```sh
python3 -I -B docs/ui/verify-comparison.py
python3 -I -B docs/ui/verify-comparison.py --native-evidence reports/2026-12-23-copyfrost
python3 -I -B docs/ui/build-copyfrost.py --boards --check
python3 -I -B docs/ui/build-copyfrost.py --check
python3 -I -B docs/ui/build-copyfrost.py --gallery --check
```

Omit `--check` to rebuild those pages in the same order. By default the board builder retains the verified indexes embedded in the current HTML. To restore the exact indexes from local evidence, add `--indexes reports/2026-12-23-copyfrost/indexes` to `--boards`. The optional command below checks all new display copies against the original PNGs. Use `cwebp` 1.6.0 with libsharpyuv 0.4.2. Add `--write` only when intentionally restoring the verified packs.

```sh
python3 -I -B docs/ui/frost/repack.py reports/2026-12-23-copyfrost
```

For new screenshots, use a separate worktree. `python3 -I -B docs/ui/build-copyfrost.py --capture-source` emits the working prototype without its screenshot atlas. The final generator checks that this interaction model matches the capture source. The photo pass adds the same verified WebP bytes that the boards use. Do not deliver a capture-source page as the final prototype.

## New evidence

Follow the [headless guest procedure](../../engineering/copynest-tart.md) and [suite selection](../../engineering/copynest-tests.md). Use one frozen Swift manifest and only reviewed synthetic fixture windows. Collect the four appearance states, record frame bounds and verify the actual selected record. The two sides of every pair must show the same task. The [pair list](../native-pairs.csv) assigns each position in a scrolling view. New states without a reliable counterpart remain labeled **Design only**.

Keep a local report with the input manifest, bundle and executable hashes, case receipts, per-window digests, original PNGs, WebKit configuration and measurements. Store the new board indexes with those receipts. Each frame has a SHA-256 digest for its original and a display key derived from the first twenty hexadecimal characters of its WebP digest. Preserve the older dated pages and raw evidence when refreshing a snapshot.

The desktop host is a separate Debug target. Raw test inputs, AppKit fixture flags, WebKit automation and sample media stay outside the signed app. The command-line preview does not exercise a signed migration or third-party paste recipient.

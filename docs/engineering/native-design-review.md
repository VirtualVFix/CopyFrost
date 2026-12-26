# Review the real CopyFrost app against the design

Use the [review prompt](../prompts/spec-review.md). Specify whether the assignment covers saved evidence, planning or a new guest run. A spec update, ordinary app review or fixture check alone leaves the guest stopped.

## Choose a baseline

- Use [Design Studio](../ui/studio.html), the [latest updates](../ui/studio/updates.md) and the associated capability record. Identify the owner decision that applies. Preserve the difference between approved behavior, proposed behavior and an earlier build.
- The [comparison gallery](../ui/compare.html) contains dated desktop evidence. It does not prove a new product run. To check a saved receipt against the comparison page and staged Swift input without running an app, use `python3 -B scripts/review_native_ui.py --archive reports/2026-12-23-copyfrost` when that private report is available. The [archive validator](../ui/verify-comparison.py) separately checks the complete archive.
- Review actual CopyFrost.app windows for product claims. Label UI test-host views, design renders and real product evidence separately. A fixture result cannot establish an installed app's permissions, login behavior or signing.

## Prepare a private packet

Use the jsdom setup from [spec maintenance](spec-maintenance.md). The following commands inspect files only. Run from the repository root. Keep the temporary directory private.

```sh
umask 077
review_dir=$(mktemp -d)
python3 -B scripts/review_native_ui.py --prepare cf-history cf-setup-fox cleanup > "$review_dir/review.json"
```

The packet binds the staged source manifest and the current studio digest. It begins with Light and Dark cases. Add System Light and System Dark when appearance matters. Use a separate case for each starting state, action and observed result, including alternative outcomes. Supply a short action description and expected state before capturing. Use matching screen, route, visible rows, selection, zoom, window extent, locale and data. For differences in the proposed design, state the anticipated gap.

## Authorized capture

1. The manager owns the guest queue. Use `copyfrost-tart`, [Tart instructions](copyfrost-tart.md) and [native tests](copyfrost-tests.md). Check isolation, guest identity, no host shares, no network routes, manifest, build and synthetic account. Do not launch the product on the host. A clean-install test requires the separately authorized clean guest procedure.
2. Launch the reviewed CopyFrost.app in the guest. Verify the actual running executable and window. Record version and build, guest macOS and SHA-256 of the product executable. Collect only synthetic windows with approved test data. Exercise real controls using both mouse and keyboard. Include Escape, focus restoration, repeated actions, narrow and wide layouts, empty and full data, mixed permissions and recovery where applicable.
3. For synthetic layout captures only, use the project-approved Debug override if needed. Separately test protection with all overrides absent and a fresh process. Do not capture genuine protected material or use real personal data. Record blocked capture, permission prompts and hardware limitations separately. Clean up the guest using the runbook.
4. Manually screen every exported image and packet text before use. Store the sanitized PNGs next to the packet with plain filenames. Identify the sources and scale on each side. Use the same logical frame and 100% reference zoom. Keep original proportions and do not conceal extra controls or crop away discrepancies. Set `appExecutable`, `appVersion`, `macOS`, `designSHA256`, `nativeSHA256`, `designScale`, `nativeScale` and `syntheticReviewed`. Compute file digests from the reviewed inputs using `shasum -a 256`. Record capture provenance in the private job receipt.

## Compare

```sh
python3 -B scripts/review_native_ui.py --render "$review_dir/review.json" --output "$review_dir/board.html"
```

The board embeds each pair locally at its logical dimensions. It displays the recorded result. It never grants an automatic visual pass. Review alignment, typography, wrapping, materials, icon state, accessibility text, contrast, keyboard focus, scroll boundaries and resulting behavior. Use multiple phases for motion, including rest and Reduce Motion. Identify design omissions separately from implementation differences. Treat changed digests as new evidence.

Measure, do not judge by eye. For every screen list the window size, the gaps between blocks, row heights, insets, control sizes, text size, weight, color and alignment, icon and icon color, wording, and controls that exist on one side only. Read design values from the studio DOM and app values from the picture at its scale. A difference above 1 pt, another weight or color, another word, or a missing or extra control is a `difference`. An older layout that holds the same information is a `difference` too. Accept a deviation only with an owner decision or a macOS limit, and name it.

A pair without a native picture, with a picture of the test host itself, or with a dialog open on one side only is `blocked`, never `match`. When the design is the side at fault, correct the design as `AGENTS.md` says.

Record `pending`, `match`, `difference` or `blocked` per case. Provide observations for completed cases and reasons for differences or blockers. A blocked case can omit images. Re-render to a new filename to retain the original. Report omissions, matched counts, failed checks, uncertainty and applicable hardware or localization gaps. Never commit the private packet or board.

Run `python3 -B scripts/test_review_tools.py` to exercise the packet checks and board with synthetic swatches. This does not launch a guest or establish product parity.

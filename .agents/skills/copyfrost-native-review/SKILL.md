---
name: copyfrost-native-review
description: Review the real CopyFrost macOS app against an approved design. Use for explicit native UI comparisons, screenshot evidence review, or planning a product desktop walkthrough.
---

Read AGENTS.md, CLAUDE.md, docs/engineering/native-design-review.md and docs/prompts/spec-review.md. Include copyfrost-spec-review for the app. Identify whether the assignment is planning, existing evidence inspection or live execution.

1. Name the app input digest, exact design and state. Check studio freshness. Old gallery receipts and CopyFrostUITestHost captures can support historical comparison only. Distinguish missing, stale and unmatched evidence from a visual defect.
2. Prepare a private packet with scripts/review_native_ui.py --prepare. Review both appearance modes, required states, synthetic inputs, permissions and expected action results before collecting evidence.
3. For an authorized live run use copyfrost-tart and docs/engineering/copyfrost-tart.md. Coordinate one guest with the manager. Verify the running CopyFrost.app identity, build and window, not just an XCTest host. Never run the product on the host. A planning or saved-evidence review starts no guest.
4. Match the same state and viewport on each side. Compare actual content, layout, controls, typography, keyboard, scrolling, focus, cancellation, privacy and outcome. Check recording protection separately with overrides removed. Use only manually screened synthetic evidence. Keep private artifacts outside the checkout.
5. Render a local board using the packet tool. Verify matched pairs visually and document each discrepancy with reproducible steps. The tool checks evidence consistency and cannot decide visual parity. Report tested versions, actual counts, gaps, unverified devices, signing and locale limits. Restore and stop only resources this job started.

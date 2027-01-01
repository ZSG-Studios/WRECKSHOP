# WS-197 — Report an unreadable manifest once

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

`discovery/unreadable-manifest` emitted the same reader error twice, alongside the separate missing-package diagnostic. The scanner parsed the top-level manifest to index its identity, then parsed it again to compare fields.

## Repair and review

Test Infrastructure reused the first parse and recorded a failed parse distinctly from an unchecked manifest. Addons independently reviewed `0BC92615` and confirmed the separate missing-identity and sibling checks remained. Inventory successor `C6176708` retained the correction while adding the separate duplicate-path fix.

## Verification

The supplemental unreadable-manifest control `B4A8763A` passed. Ordinary Windows run `B96332E5` on `EE35FC36` later completed 300/300 with native and wrapper exit 0, master `8D9C3B24`, including the exact passing `unreadable-manifest` leaf `3EA7AA9F`.

## History

- 2026-12-30. Retained the original failed leaf `1A33D8AA` from master `B9EE59F3`. The supplemental pass did not close the ordinary requirement. Warden closed the issue at 19:07 UTC after the full P1 result.

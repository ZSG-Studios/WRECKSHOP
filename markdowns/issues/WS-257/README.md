# WS-257 — Killed client capture ends in a partial row

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Client, with Shared review
**Next** After MAIN releases a credited Windows crash variant, verify both readers consumed the same original killed B capture.

## Finding

When a client is killed, its capture file ends in the middle of a row: `game/shared/diagnostics/mod.rs` writes rows in pieces through an 8 KiB buffer (8 of 8 retained unfinished B captures, Client). The original rejoin readers (`gameplay/session/rejoin_collection.lua` and `sources.lua`) decoded every row, so both crash-rejoin variants could fail after a good run.

## Repair and review

The checked public readers retain the digest of the full original bytes and consider only complete rows plus a bounded, valid partial suffix of the actual killed B:1. They preserve exact role and terminal identity, prefix order and accounting, and refuse unbound, malformed or post-footer data. A partial row contributes no event. Shared and Networking reviewed the frame and link forms against the client and shared writer. Installed source parser `6ED53DB8`, collector `9FFDCAC2` and controls `7D3082CC` are the current comparison inputs.

## Verification

G2C B18 (`7A17859B-4ACE-46F1-8EC5-37AF46B72356`) passed all 44 gameplay-rejoin cases, including `killed-b-capture-partial-tail` (`3C7BCE2A`). Its 218 direct source hashes still match the G2D checkout. The fixture exercises both collection and independent comparison on the same killed-B prefix and refuses malformed or wrongly attributed tails. The remaining proof is one credited Windows inside-timeout or moving-owner original in which both readers consume the actual killed B capture, with identical full-byte digest, genuine exit and closed role accounting, under the variant's own deadlines.

## History

- 2026-12-31. MAIN confirmed the interrupted-capture defect. Closure requires the new case and a credited crash-rejoin run that reads the killed client's capture.
- 2027-01-01. G2C B18 passed the registered two-reader partial-tail regression. The original Windows interrupted capture is still required.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

# WS-032 — Recover the Windows Zig fixture after a cache write failure

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Addons

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The Windows offline guest check failed while compiling the Zig Movement guest because a compiler cache write failed. Eight of nine guest cases passed and the warm ABI check never started. The sole cause of the cache failure is Unknown.

## Repair and review

Addons reran the ordinary Windows fixture in an approved execution context without resetting or editing the cache. The later run succeeded. The change in outcome did not isolate the root cause.

## Verification

Native Guests independently verified the paired closed records. The Windows fixture passed 9/9 with 11 exports, the warm ABI passed 494/494, and a separate native test set passed 77/77. Zig check and warm receipts were C949381B and 25C50A73 with matching export identity. Closure applies to those original Windows fixtures and ABI inputs.

## History

2026-12-28 — Retained the failed original Zig receipt BD81DB87 and its eight passing siblings. MAIN accepted the later Windows fixture evidence by 23:28 UTC. No live or stage acceptance was recorded.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

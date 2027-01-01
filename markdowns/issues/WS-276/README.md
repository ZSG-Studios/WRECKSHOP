# WS-276 — H12 pre-arm fixture path

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** J32, with Testing & Validation review

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The WS-063 H12 combined pre-arm fixture failed before its first assertion. ScriptBlock.Create evaluated the extracted constructor without the originating script context, leaving its root empty for the first path join. The native child exited 1 even though the supervising shell exited zero.

## Repair and review

J32 prepared driver D86DD6B1, explicitly passing the file-backed script root after matching the constructor declaration and three path anchors. Both the corrected driver and generated constructor passed syntax review. J33's independent parser record is F6C7F306 and generated constructor is 432E747C.

## Verification

Closed at the inert combined pre-arm fixture scope. Terminal 6154F0F6 signed zero, drained both streams, matched all nine post-pins and reached one prebound positive and six refusals. Preserve original 148DBCE4 before any assertions. WS-063 live proof is separate.

## History

- 2027-01-01 · Warden verified the accepted closure for this issue.
- 2027-01-01 · Preserved the original exit 1 with zero assertions.
- 2027-01-01 · Verified the released corrected fixture run, with no new closure recorded in this checkpoint.

2027-01-01 · J33 parser readback F6C7F306 matched D86DD6B1, generated constructor 432E747C and the unchanged imports. J01 matched the native terminal, exact stdout and empty stderr. This closes the evidence gap for the inert fixture only; Warden disposition remains separate.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

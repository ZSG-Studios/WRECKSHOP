# WS-052 — Changed-evidence audit misses a named release

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Warden

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The NET59-to-EV49 handoff was missed because the changed-evidence audit depended on a handoff keyword instead of the named upcoming owner record. The elapsed time through first independent readback and comparison was 319.0447482 seconds.

## Repair and review

Voice corrected the governing workflow rule. Warden changed the existing audit to hash the named upcoming owner record without relying on a keyword or adding a schedule. A changed record remains evidence for review. Activation requires separate authority.

## Verification

Warden replayed the original NET59 release against its retained receipt and checked duplicate and missing-record controls. The genuine changed ST23 owner digest was also matched to its original exit-zero receipt with 40 cases at 01:06:59.304 UTC. The exact control artifact digest is Unknown.

## History

- 2026-12-29 01:06:55 UTC audit follow-up. Warden recorded closure for the named-release audit. The ST23 terminal timestamp is retained separately from the audit entry.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

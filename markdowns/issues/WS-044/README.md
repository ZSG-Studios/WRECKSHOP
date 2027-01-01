# WS-044 — Supplemental reader refuses a valid dictionary shape

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Evidence

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

After the supplemental reader’s trace dependency was refreshed, the first composed replay refused a valid Trial source and admitted-A peer join. The pinned JSON loader returned case-sensitive ordered dictionaries, while the typed reader looked up fields through ordinary case-insensitive maps.

## Repair and review

Evidence changed bridge `B2B7BB4CA8D1083B54B6C02E30F861D44B3716417FE6466A1A92607BFD530C7A` to normalize the dictionary shape after checking original file bytes. Ambiguous case aliases refuse. Scalars, arrays, names, and coordinate values retain their original meaning. The bridge used reviewed reader `666F8AA4C0F351D19E31A098DBD5DFCDE6A770F27074295095C594A264C2A9AD`. Warden independently checked the exact reader and bridge.

## Verification

The integrated inert result `2DAFAA393A13DDC15FAD12AB9B4B64293CACDA9042C7842C0C027C34B6C03F51` passed both complete synthetic legs, with four and five effects respectively and 58 samples per Host, A, and B per leg. A substituted worker ordinal, missing final B sample, and case-aliased object each refused. Original live Zero and Impaired producer and capture proof remained separate.

## History

- 2026-12-29 00:44:15 UTC. Warden recorded closure for the dictionary-shape refusal. Retained the predecessor stale-trace failure and the first composed peer refusal. The integrated verdict took 522.10 seconds from the earliest retained refusal, 402.10 seconds over target.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

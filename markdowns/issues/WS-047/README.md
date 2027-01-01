# WS-047 — Full reader rejects the public receipt namespace

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** QA Evidence and Daybreak

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

During the retained Full7 normalization, the reader rejected a valid public control receipt because it expected an older fixed directory spelling. The original released evidence used a namespaced receipt location.

## Repair and review

Daybreak supplied the reviewed public receipt-pointer correction. QA Evidence composed it with the separately reviewed schema and lineage fix in [WS-046](../WS-046/README.md). Independent RP37R checked the exact public hunk composition in reader `0D270C13CEE18589A31608BDAB498A518E58C8C8DF6BB3D24BF6B7E2C39AB0F6`. This review covered public receipt binding.

## Verification

The installed reader passed both positive receipt-pointer cases and eleven refusals. The retained control result was `638CB9DB7450CC48B86B2973B2AA70686A88D4D279633BDEFDC1765229E1A4E3`. The archived Full7 input then passed the former receipt-pointer gate and stopped at the independent interrupted-worker partial line. No full normalization or product acceptance was recorded.

## History

- 2026-12-29 01:01:58 UTC. Installed pointer verification completed. At 02:12 UTC Warden closed the public receipt-reader issue together with the separate WS-046 repair at its own scope.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

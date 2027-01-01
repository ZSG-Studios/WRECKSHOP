# WS-142 — Full display stopped at the addon-disabled gate

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Daybreak

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The original Full10 run prepared and started its roles, then stopped at step 15 while waiting for the addon-disabled observation. The original terminal remains a failed run.

## Repair and review

Daybreak found that the affected request used a writer for a different request type. The correction routed it through the existing writer for its own type. The focused checks reproduced the original refusal and exercised the corrected route, with 8/8 passing on `D356E130`. Engine Suites and Warden independently reviewed the subsequent original run's step-15 evidence.

## Verification

Full11 advanced the original step 15 with an addon-disabled observation at tick 4619. Result `1F5461A4` and launcher receipt `BD5EF1C8` identify that run. It later exited 1 at step 29, a separate finding under [WS-144](../WS-144/README.md). Warden closed this issue at the original step-15 gate. Complete Full termination and same-run cleanup remain separate evidence under [WS-133](../WS-133/README.md).

## History

- 2026-12-29 10:50:49 UTC — Full10 failed at step 15.
- 2026-12-29 10:54:30 UTC — Daybreak released the focused correction.
- 2026-12-29 11:01:22 UTC — Warden recorded the original-gate closure after Full11 advanced step 15. The later stop remains in the same original receipt.
- 2026-12-30 — Preparation readback retained the distinct Full9, Full10 and Full11 stops and kept the wider Full proof under WS-133.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

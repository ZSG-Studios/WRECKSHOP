# WS-151 — Movement source coverage missing from consumer inventory

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling Integration and Testing & Validation

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

Public movement source outside the engine matched consumer discovery rules but had neither exact entries nor declared parent coverage. Examples included the D29 and Full plans, Full display review and H11 native startup.

## Repair and review

Tooling Integration added exact entries and updated the required consumer range. MAIN reviewed the portable inventory through D425 and the corresponding pre-dispatch pin rule. The final independent C82 review matched all 119 entries D338–D456, including the required contact Host revalidation case at D456. Existing discovery exclusions and earlier live-route and layout checks were retained.

## Verification

Original ordinary Windows C82 `E84C81C4-8E7F-4CC2-81FD-248DF0F052B9` exited 0. Its registered `consumer-row-removed` observation `82BEA1F5` confirmed that removing D456 exposed the unlisted case. Master `5B224549` and the C82 source review bind the historical closure. The earlier 115R and L11 checks do not replace this direct removal control.

## History

- 2026-12-29 12:25:41 UTC — MAIN confirmed the original coverage gap.
- 2026-12-29 — Tooling Integration released the initial rows and later portable coverage through D425.
- 2026-12-30 16:52:52 UTC — The C82 checkoff recorded the passing removal control and independent inventory match and closed the issue.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
